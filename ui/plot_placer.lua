-- Places the 20 km cube: runs the engine calls PrecisePlotPlacer.decision.decide asks for, in order.
-- Needs PrecisePlotPlacer.engine and .decision.
local PPP = _G.PrecisePlotPlacer or {}
_G.PrecisePlotPlacer = PPP

local CUBE_METRES = 20000
-- The finished center is rebuilt from float32 engine poses, so it never matches to the bit.
local CENTER_TOLERANCE_METRES = 1

function PPP.newPlacer(menu)
	local engine = PPP.engine
	local decision = PPP.decision
	local self = {}

	self.CUBE = { x = CUBE_METRES, y = CUBE_METRES, z = CUBE_METRES }

	local function reserveAt(sector, pose, action)
		local station = engine.reserve(sector, action.set, pose, action.metres)
		if station ~= 0 then
			-- Vanilla never sets a reserve's rotation, so the pose is applied to the new station as well.
			engine.setPose(station, pose)
		end
		return station
	end

	local function laterReserve(actions)
		local seen = 0
		for _, action in ipairs(actions) do
			if action.kind == "reserve" then
				seen = seen + 1
				if seen > 1 then
					return action
				end
			end
		end
	end

	local function extendAction(actions)
		for _, action in ipairs(actions) do
			if action.kind == "extend" then
				return action
			end
		end
	end

	local function centerMatches(seed, pose)
		local origin = engine.pose(seed)
		local offset = engine.plotCenter(seed)
		local center = decision.shift(origin.x, origin.y, origin.z, origin.yaw, origin.pitch, origin.roll, offset.x, offset.y, offset.z)
		return math.abs(center.x - pose.x) <= CENTER_TOLERANCE_METRES
			and math.abs(center.y - pose.y) <= CENTER_TOLERANCE_METRES
			and math.abs(center.z - pose.z) <= CENTER_TOLERANCE_METRES
	end

	-- Returns the new station, or nil after the fail sound.
	local function apply(actions, station)
		local paid = false
		local failed = false
		for _, action in ipairs(actions) do
			if action.kind == "remove" then
				engine.removePlot(action.station)
			elseif action.kind == "fail" then
				PlaySound("ui_target_set_fail")
				failed = true
			elseif action.kind == "pay" and not paid then
				engine.recordPaid(menu, station, action.metres, action.center)
				paid = true
			end
		end
		if failed or station == nil or station == 0 then
			return nil
		end
		AddUITriggeredEvent(menu.name, "plotplaced")
		return station
	end

	-- Places the cube centered on pose in sector, with the module set of the new-plot entry.
	function self.place(sector, pose, set)
		local facts = {
			x = pose.x,
			y = pose.y,
			z = pose.z,
			yaw = pose.yaw,
			pitch = pose.pitch,
			roll = pose.roll,
			discovered = engine.discovered(sector, pose, self.CUBE),
			playerOwned = engine.isPlayerOwned(sector),
			set = set,
		}
		local actions = decision.decide(facts, { fullReserve = nil })
		if actions[1].kind == "fail" then
			PlaySound("ui_target_set_fail")
			return nil
		end
		local station = reserveAt(sector, pose, actions[1])
		if station ~= 0 then
			return apply(decision.decide(facts, { fullReserve = station }), station)
		end
		local seed = reserveAt(sector, pose, laterReserve(decision.decide(facts, { fullReserve = false })))
		if seed == 0 then
			return apply(decision.decide(facts, { fullReserve = false, seedReserve = false }), nil)
		end
		local grow = extendAction(decision.decide(facts, { fullReserve = false, seedReserve = seed }))
		local answers = {
			fullReserve = false,
			seedReserve = seed,
			extendOk = engine.extend(seed, grow.posMetres, grow.negMetres),
		}
		if answers.extendOk then
			answers.centerMatches = centerMatches(seed, pose)
		end
		return apply(decision.decide(facts, answers), seed)
	end

	-- Licence fee for the cube centered on pose. Player-owned space has none.
	function self.fee(sector, pose)
		if engine.isPlayerOwned(sector) then
			return nil
		end
		return engine.price(sector, pose, self.CUBE)
	end

	return self
end
