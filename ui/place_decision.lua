local SIDE_KM = 10
local AXIS_METRES = (SIDE_KM + SIDE_KM) * 1000
local SEED_KM = 1
local SEED_METRES = (SEED_KM + SEED_KM) * 1000
local EXTEND_METRES = 9000

local function reserve_action(facts)
	return {
		kind = "reserve",
		sideKm = {
			posX = SIDE_KM,
			negX = SIDE_KM,
			posY = SIDE_KM,
			negY = SIDE_KM,
			posZ = SIDE_KM,
			negZ = SIDE_KM,
		},
		metres = { x = AXIS_METRES, y = AXIS_METRES, z = AXIS_METRES },
		location = {
			x = facts.x,
			y = facts.y,
			z = facts.z,
			yaw = facts.yaw,
			pitch = facts.pitch,
			roll = facts.roll,
		},
		faction = "player",
		set = facts.set,
	}
end

local function seed_reserve_action(facts)
	return {
		kind = "reserve",
		sideKm = {
			posX = SEED_KM,
			negX = SEED_KM,
			posY = SEED_KM,
			negY = SEED_KM,
			posZ = SEED_KM,
			negZ = SEED_KM,
		},
		metres = { x = SEED_METRES, y = SEED_METRES, z = SEED_METRES },
		location = {
			x = facts.x,
			y = facts.y,
			z = facts.z,
			yaw = facts.yaw,
			pitch = facts.pitch,
			roll = facts.roll,
		},
		faction = "player",
		set = facts.set,
	}
end

local function extend_action()
	return {
		kind = "extend",
		posMetres = { x = EXTEND_METRES, y = EXTEND_METRES, z = EXTEND_METRES },
		negMetres = { x = EXTEND_METRES, y = EXTEND_METRES, z = EXTEND_METRES },
	}
end

local atan2 = math.atan2 or math.atan

-- Local +Z is the gate forward used by GetPositionBetweenObjects. Roll turns +X and +Y around that axis.
local function basis(yaw, pitch, roll)
	local cy, sy = math.cos(yaw), math.sin(yaw)
	local cp, sp = math.cos(pitch), math.sin(pitch)
	local cr, sr = math.cos(roll), math.sin(roll)
	return {
		right = { x = cy * cr - sy * sp * sr, y = cp * sr, z = -sy * cr - cy * sp * sr },
		up = { x = -cy * sr - sy * sp * cr, y = cp * cr, z = sy * sr - cy * sp * cr },
		forward = { x = sy * cp, y = sp, z = cy * cp },
	}
end

local function shift(x, y, z, yaw, pitch, roll, ox, oy, oz)
	local axes = basis(yaw, pitch, roll)
	return {
		x = x + ox * axes.right.x + oy * axes.up.x + oz * axes.forward.x,
		y = y + ox * axes.right.y + oy * axes.up.y + oz * axes.forward.y,
		z = z + ox * axes.right.z + oy * axes.up.z + oz * axes.forward.z,
	}
end

local function unshift(x, y, z, yaw, pitch, roll, px, py, pz)
	local axes = basis(yaw, pitch, roll)
	local dx, dy, dz = px - x, py - y, pz - z
	return {
		x = dx * axes.right.x + dy * axes.right.y + dz * axes.right.z,
		y = dx * axes.up.x + dy * axes.up.y + dz * axes.up.z,
		z = dx * axes.forward.x + dy * axes.forward.y + dz * axes.forward.z,
	}
end

local function apply(axes, v)
	return {
		x = v.x * axes.right.x + v.y * axes.up.x + v.z * axes.forward.x,
		y = v.x * axes.right.y + v.y * axes.up.y + v.z * axes.forward.y,
		z = v.x * axes.right.z + v.y * axes.up.z + v.z * axes.forward.z,
	}
end

local function orientation_of(axes)
	local pitch = math.asin(math.max(-1, math.min(1, axes.forward.y)))
	if math.abs(math.cos(pitch)) < 1e-9 then
		-- Facing straight up or down, yaw and roll turn the same axis, so all of it goes into yaw.
		return { yaw = atan2(-axes.right.z, axes.right.x), pitch = pitch, roll = 0 }
	end
	return {
		yaw = atan2(axes.forward.x, axes.forward.z),
		pitch = pitch,
		roll = atan2(axes.right.y, axes.up.y),
	}
end

-- Turns a pose by rx, ry, rz radians: X is pitch, Y is yaw, Z is roll.
-- "target" turns around the pose's own axes, "world" around the sector axes. A zero turn keeps the pose in both.
local function rotate(yaw, pitch, roll, rx, ry, rz, frame)
	local base = basis(yaw, pitch, roll)
	local turn = basis(ry, rx, rz)
	local outer, inner = base, turn
	if frame == "world" then
		outer, inner = turn, base
	end
	return orientation_of({
		right = apply(outer, inner.right),
		up = apply(outer, inner.up),
		forward = apply(outer, inner.forward),
	})
end

-- The new plot's pose from a target pose. The target's own center offset (a plot's center) is always on the target axes.
-- The slider offset in metres and the turn in radians follow the frame.
local function place_pose(target, center, offset, turn, frame)
	local origin = shift(
		target.x, target.y, target.z,
		target.yaw, target.pitch, target.roll,
		center.x, center.y, center.z
	)
	local fyaw, fpitch, froll = target.yaw, target.pitch, target.roll
	if frame == "world" then
		fyaw, fpitch, froll = 0, 0, 0
	end
	local position = shift(origin.x, origin.y, origin.z, fyaw, fpitch, froll, offset.x, offset.y, offset.z)
	local turned = rotate(target.yaw, target.pitch, target.roll, turn.x, turn.y, turn.z, frame)
	return {
		x = position.x,
		y = position.y,
		z = position.z,
		yaw = turned.yaw,
		pitch = turned.pitch,
		roll = turned.roll,
	}
end

-- Whether the line through p along d passes a plot box. pose is the plot station, center its plot center offset,
-- size the full box in metres. Returns the squared distance from the plot center to the line, or nil on a miss.
local function line_meets_plot(p, d, pose, center, size, margin)
	local lp = unshift(pose.x, pose.y, pose.z, pose.yaw, pose.pitch, pose.roll, p.x, p.y, p.z)
	lp = { x = lp.x - center.x, y = lp.y - center.y, z = lp.z - center.z }
	local ld = unshift(0, 0, 0, pose.yaw, pose.pitch, pose.roll, d.x, d.y, d.z)
	local length = math.sqrt(ld.x * ld.x + ld.y * ld.y + ld.z * ld.z)
	if length < 1e-9 then
		return nil
	end
	ld = { x = ld.x / length, y = ld.y / length, z = ld.z / length }
	local tmin, tmax = -math.huge, math.huge
	for _, axis in ipairs({ "x", "y", "z" }) do
		local half = size[axis] / 2 + (margin or 0)
		if math.abs(ld[axis]) < 1e-12 then
			if math.abs(lp[axis]) > half then
				return nil
			end
		else
			local t1 = (-half - lp[axis]) / ld[axis]
			local t2 = (half - lp[axis]) / ld[axis]
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tmin = math.max(tmin, t1)
			tmax = math.min(tmax, t2)
			if tmin > tmax then
				return nil
			end
		end
	end
	local along = lp.x * ld.x + lp.y * ld.y + lp.z * ld.z
	return math.max(0, lp.x * lp.x + lp.y * lp.y + lp.z * lp.z - along * along)
end

-- A fresh reserve pays at the sector position, the same as the vanilla map click.
local function pay_action(facts)
	return {
		kind = "pay",
		metres = { x = AXIS_METRES, y = AXIS_METRES, z = AXIS_METRES },
		center = { x = facts.x, y = facts.y, z = facts.z },
	}
end

-- After an extend vanilla pays at the plot's local center offset. Equal growth on both sides keeps that offset at 0.
local function pay_extended_action()
	return {
		kind = "pay",
		metres = { x = AXIS_METRES, y = AXIS_METRES, z = AXIS_METRES },
		center = { x = 0, y = 0, z = 0 },
	}
end

local function decide(facts, answers)
	if not facts.discovered then
		return { { kind = "fail" } }
	end
	local reserve = reserve_action(facts)
	if answers.fullReserve == nil then
		return { reserve }
	end
	if answers.fullReserve and facts.playerOwned then
		return { reserve, pay_action(facts) }
	end
	if answers.fullReserve then
		return { reserve }
	end
	local seed = seed_reserve_action(facts)
	if answers.seedReserve == nil then
		return { reserve, seed }
	end
	if answers.seedReserve == false then
		return { reserve, seed, { kind = "fail" } }
	end
	if answers.extendOk == nil then
		return { reserve, seed, extend_action() }
	end
	if answers.extendOk == true and answers.centerMatches == true then
		if facts.playerOwned then
			return { reserve, seed, extend_action(), pay_extended_action() }
		end
		return { reserve, seed, extend_action() }
	end
	-- A refused extend, a missed center, or any answer this module does not know removes the seed.
	return {
		reserve,
		seed,
		{ kind = "remove", station = answers.seedReserve },
		{ kind = "fail" },
	}
end

-- Every file of this mod shares the one PrecisePlotPlacer table; this file is its pure decision part.
local PPP = _G.PrecisePlotPlacer or {}
_G.PrecisePlotPlacer = PPP
PPP.decision = {
	decide = decide,
	shift = shift,
	unshift = unshift,
	rotate = rotate,
	pose = place_pose,
	lineMeetsPlot = line_meets_plot,
}
return decide
