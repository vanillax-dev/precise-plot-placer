-- Moves and turns one placed plot, built station included: the plot vanilla has selected in Manage Plots.
-- UpdateMapBuildPlot redraws only that selected plot, so moving any other plot cannot be drawn reliably.
--
-- Pure state machine. Everything it needs from the game goes through a port table, so tests drive it with a fake:
--   now()                       real time in seconds
--   key(component)              stable id string
--   pose(component)             sector pose, angles in radians
--   center(component)           plot center offset on the plot's own axes, metres
--   discovered(component, pose) whether the plot may stand at pose
--   setPose(component, pose)    move the station; it lands one or more frames later
--   redraw()                    redraw the selected plot on the map
--   settle(component)           after the last move landed: record the plot where it stands, as vanilla does in
--                               player-owned space; a licence difference is left to vanilla Buy licence
--   fail()                      the vanilla fail sound
--   log(text)                   debug log line
--   trace(text), zone(component)  optional, for the debug trace
--
-- A transform is { offset = { x, y, z } in km, rot = { x, y, z } in degrees } from the anchor, the pose the plot
-- had when it was selected. Each move is sent only after the previous one has landed, and the plot is settled
-- once the last move of a drag has landed.

local PPP = _G.PrecisePlotPlacer or {}
_G.PrecisePlotPlacer = PPP

-- A move counts as refused when the station has not changed at all after this many seconds.
local LAND_TIMEOUT = 2
-- How often a move that lands off target is sent again before it counts as failed.
local MAX_RESENDS = 3

local function zeroTransform()
	return { offset = { x = 0, y = 0, z = 0 }, rot = { x = 0, y = 0, z = 0 } }
end

local function copyTransform(t)
	return {
		offset = { x = t.offset.x, y = t.offset.y, z = t.offset.z },
		rot = { x = t.rot.x, y = t.rot.y, z = t.rot.z },
	}
end

-- cos of about 0.1 degree: two axes closer than this count as the same.
local SAME_AXIS = math.cos(0.002)

function PPP.newMover(port, decision)
	local self = {}

	local function axis(pose, x, y, z)
		return decision.shift(0, 0, 0, pose.yaw, pose.pitch, pose.roll, x, y, z)
	end

	local function dot(a, b)
		return a.x * b.x + a.y * b.y + a.z * b.z
	end

	-- Same pose within 1 m and about 0.1 degree. Orientation is compared by its axes, not by yaw, pitch and roll,
	-- since the engine may read a turned plot back as another set of angles for the same orientation.
	local function samePose(a, b)
		local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
		return dx * dx + dy * dy + dz * dz <= 1
			and dot(axis(a, 0, 0, 1), axis(b, 0, 0, 1)) >= SAME_AXIS
			and dot(axis(a, 0, 1, 0), axis(b, 0, 1, 0)) >= SAME_AXIS
	end
	-- { component, key, anchor = pose, center = vector }
	local plot = nil
	-- Transform of the last landed move, relative to the anchor.
	local landed = zeroTransform()
	local frame = "target"
	-- Newest wanted move: { transform, frame }. Only the newest is kept, so a fast drag skips steps.
	local pending = nil
	-- Move sent and not yet seen landing: { start, target, transform, frame, since }.
	local inFlight = nil
	-- Settle wanted once everything has landed: { onDone }.
	local job = nil
	-- Moves sent in this session, numbered for the trace.
	local sent = 0
	-- nil, "refused" or "undiscovered": why the last move did not end where it was asked to.
	local problem = nil
	-- Pose of each plot when its move session began, by key, for Undo move.
	local originals = {}
	-- Pose of each plot where it was last settled, by key.
	local settled = {}

	-- port.trace is optional: a trace line per step, for finding out what the engine does.
	local function trace(fmt, ...)
		if port.trace then
			port.trace(string.format(fmt, ...))
		end
	end

	local function where(pose)
		return string.format("(%.0f, %.0f, %.0f | %.1f, %.1f, %.1f)", pose.x, pose.y, pose.z,
			math.deg(pose.yaw), math.deg(pose.pitch), math.deg(pose.roll))
	end

	local function distance(a, b)
		local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
		return math.sqrt(dx * dx + dy * dy + dz * dz)
	end

	local function redraw(reason)
		trace("redraw %s", reason)
		port.redraw()
	end

	-- The plot turns around its center, so the station origin is put back from the turned center.
	local function targetPose(transform, frameName)
		local offset = transform.offset
		local rot = transform.rot
		local center = decision.pose(
			plot.anchor,
			plot.center,
			{ x = offset.x * 1000, y = offset.y * 1000, z = offset.z * 1000 },
			{ x = math.rad(rot.x), y = math.rad(rot.y), z = math.rad(rot.z) },
			frameName
		)
		local origin = decision.shift(
			center.x, center.y, center.z,
			center.yaw, center.pitch, center.roll,
			-plot.center.x, -plot.center.y, -plot.center.z
		)
		return { x = origin.x, y = origin.y, z = origin.z, yaw = center.yaw, pitch = center.pitch, roll = center.roll }
	end

	-- Puts the anchor at pose with nothing applied, and asks the plot to go there.
	local function returnTo(pose)
		plot.anchor = pose
		landed = zeroTransform()
		pending = { transform = zeroTransform(), frame = frame }
	end

	function self.reset()
		plot = nil
		landed = zeroTransform()
		frame = "target"
		pending = nil
		inFlight = nil
		job = nil
		sent = 0
		problem = nil
		originals = {}
		settled = {}
	end

	-- Starts moving a plot: the sliders read 0 where it stands now, and Undo move comes back here.
	-- Starting again on the same plot starts a new session from where it stands.
	-- pose, when given, is where the plot was just put; a move sent this frame has not landed yet to be read back.
	function self.begin(component, pose)
		local key = port.key(component)
		pose = pose or port.pose(component)
		plot = { component = component, key = key, anchor = pose, center = port.center(component) }
		landed = zeroTransform()
		pending = nil
		inFlight = nil
		job = nil
		problem = nil
		sent = 0
		originals[key] = pose
		settled[key] = pose
		trace("begin %s at %s", key, where(pose))
	end

	function self.selectedKey()
		return plot and plot.key
	end

	-- What the sliders show: the newest wanted move, else the one on its way, else the last landed one.
	function self.transform()
		if pending then
			return copyTransform(pending.transform)
		end
		if inFlight then
			return copyTransform(inFlight.transform)
		end
		return copyTransform(landed)
	end

	function self.problem()
		return problem
	end

	function self.busy()
		return pending ~= nil or inFlight ~= nil or job ~= nil
	end

	function self.request(transform, frameName)
		if not plot then
			return
		end
		pending = { transform = copyTransform(transform), frame = frameName or frame }
		problem = nil
	end

	-- After a drag or an axes switch: settle the plot once every move has landed, then call onDone(outcome).
	-- outcome is "moved", "unchanged" or the problem that stopped the move.
	function self.release(onDone)
		if not plot then
			if onDone then
				onDone("unchanged")
			end
			return
		end
		job = { onDone = onDone }
	end

	function self.canUndo()
		if not plot then
			return false
		end
		local original = originals[plot.key]
		return original ~= nil and not samePose(port.pose(plot.component), original)
	end

	-- Takes the plot back to where its move session began, sliders at 0, then settles like a drag. Also when a move
	-- is still on its way, which canUndo cannot see yet. Without a plot onDone runs at once.
	function self.revert(onDone)
		if not plot then
			if onDone then
				onDone("unchanged")
			end
			return
		end
		problem = nil
		returnTo(originals[plot.key])
		job = { onDone = onDone }
	end

	-- Snaps the plot onto another object: its plot center to pose, the object's position and rotation. That becomes
	-- the anchor, so the sliders read 0 there and move from it. Undo move still returns to where the session began.
	function self.snapTo(pose, onDone)
		if not plot then
			if onDone then
				onDone("unchanged")
			end
			return
		end
		local origin = decision.shift(
			pose.x, pose.y, pose.z,
			pose.yaw, pose.pitch, pose.roll,
			-plot.center.x, -plot.center.y, -plot.center.z
		)
		problem = nil
		trace("snap to %s", where(pose))
		returnTo({ x = origin.x, y = origin.y, z = origin.z, yaw = pose.yaw, pitch = pose.pitch, roll = pose.roll })
		job = { onDone = onDone }
	end

	-- Undo move: revert, offered only once the plot stands somewhere else.
	function self.undo(onDone)
		if not self.canUndo() then
			return false
		end
		self.revert(onDone)
		return true
	end

	local function finishJob(outcome)
		local done = job
		job = nil
		trace("settled: %s", outcome)
		if done and done.onDone then
			done.onDone(outcome)
		end
	end

	local function settle()
		local component = plot.component
		local key = plot.key
		local actual = port.pose(component)
		if samePose(actual, settled[key]) then
			return finishJob(problem or "unchanged")
		end
		port.settle(component)
		trace("settle at %s", where(actual))
		settled[key] = actual
		finishJob(problem or "moved")
	end

	-- Waits for the move in flight. Returns true once nothing is in flight any more.
	local function zoneNote()
		return port.zone and (", zone " .. port.zone(plot.component)) or ""
	end

	-- Waits for the move in flight. Returns true once nothing is in flight any more.
	-- A move has landed only at its target, and only then is the plot redrawn. When a move takes a station into
	-- another zone, the engine leaves it at a wrong pose: the trace showed the slider offset applied from the wrong
	-- origin, hundreds of km off. Sending the same target again from inside the new zone lands it, so a move that
	-- holds still off target is sent again.
	local function watch(now)
		local move = inFlight
		if not move then
			return true
		end
		local actual = port.pose(plot.component)
		move.frames = move.frames + 1
		if samePose(actual, move.target) then
			trace("move %d landed after %d frames, %.3f s, %d resent: at %s%s", move.number, move.frames,
				now - move.started, move.resends, where(actual), zoneNote())
			inFlight = nil
			redraw("after move " .. move.number)
			landed = move.transform
			frame = move.frame
			return true
		end
		local moved = not samePose(actual, move.start)
		local holding = move.lastSeen ~= nil and samePose(actual, move.lastSeen)
		move.lastSeen = actual
		-- Off target: it moved somewhere else, which the engine does when a move changes zone, or a resend left it
		-- where it was. Sent again at once, so a wrong pose is on screen for at most one frame.
		local stuck = moved or (move.resends > 0 and holding)
		if stuck and move.resends < MAX_RESENDS then
			move.resends = move.resends + 1
			trace("move %d off target at %s, %.0f m away%s: sent again (%d)", move.number, where(actual),
				distance(actual, move.target), zoneNote(), move.resends)
			move.start = actual
			move.lastSeen = nil
			move.since = now
			port.setPose(plot.component, move.target)
			return false
		end
		if not stuck and now - move.since <= LAND_TIMEOUT then
			trace("move %d frame %d: at %s, %.0f m from target, %s", move.number, move.frames, where(actual),
				distance(actual, move.target), moved and "moving" or "not moved yet")
			return false
		end
		-- Never moved, or still off target after every resend: anchor where the plot really stands, so the sliders
		-- read 0 there, and say so.
		trace("move %d failed after %d frames, %d resent: at %s, %.0f m from target%s", move.number, move.frames,
			move.resends, where(actual), distance(actual, move.target), zoneNote())
		inFlight = nil
		redraw("after failed move " .. move.number)
		problem = "refused"
		port.fail()
		port.log(string.format("plot %s did not reach its target: %.0f m off after %d resends", plot.key,
			distance(actual, move.target), move.resends))
		plot.anchor = actual
		landed = zeroTransform()
		pending = nil
		return true
	end

	local function send(now)
		local move = pending
		pending = nil
		local target = targetPose(move.transform, move.frame)
		if not port.discovered(plot.component, target) then
			problem = "undiscovered"
			trace("not sent, undiscovered: %s", where(target))
			return
		end
		sent = sent + 1
		inFlight = {
			number = sent,
			start = port.pose(plot.component),
			target = target,
			transform = move.transform,
			frame = move.frame,
			started = now,
			since = now,
			frames = 0,
			resends = 0,
		}
		local t = move.transform
		trace("move %d sent: offset (%g, %g, %g) km, rot (%g, %g, %g), %s axes, from %s to %s, %.0f m",
			sent, t.offset.x, t.offset.y, t.offset.z, t.rot.x, t.rot.y, t.rot.z, move.frame,
			where(inFlight.start), where(target), distance(inFlight.start, target))
		port.setPose(plot.component, target)
	end

	-- Call once per frame.
	function self.tick()
		if not plot then
			return
		end
		local now = port.now()
		if not watch(now) then
			return
		end
		if pending then
			return send(now)
		end
		if job then
			settle()
		end
	end

	return self
end
