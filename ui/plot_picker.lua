-- Turns a map click into a gate (or navigation beacon) or a plot. Needs PrecisePlotPlacer.engine and .decision.
local PPP = _G.PrecisePlotPlacer or {}
_G.PrecisePlotPlacer = PPP

-- Height of the second plane the cursor ray is cut with. Two cuts give the ray's direction.
local RAY_PLANE_METRES = 20000

function PPP.newPicker(menu)
	local engine = PPP.engine
	local decision = PPP.decision
	local self = {}

	-- A cursor hit is relative to the component it returns. A zone hit needs moving into sector space.
	local function inSectorSpace(hit, sector, point)
		if hit == sector then
			return point
		end
		local base = engine.pose(hit)
		return decision.shift(base.x, base.y, base.z, base.yaw, base.pitch, base.roll, point.x, point.y, point.z)
	end

	-- A second point on the cursor ray, from a plane RAY_PLANE_METRES above or below the sector ecliptic.
	local function secondRayPoint(sector, first)
		for _, height in ipairs({ RAY_PLANE_METRES, -RAY_PLANE_METRES }) do
			local hit, point = engine.eclipticHit(menu.holomap, sector, height)
			if hit ~= 0 and engine.context(hit, "sector", true) == sector then
				local second = inSectorSpace(hit, sector, point)
				local dx, dy, dz = second.x - first.x, second.y - first.y, second.z - first.z
				if dx * dx + dy * dy + dz * dz > 1 then
					return second
				end
			end
		end
	end

	-- Every plot in the sector: stations, plus empty player plots, which only the map's own plot list has.
	local function plotsIn(sector)
		local stations = {}
		local seen = {}
		local function add(station)
			local key = engine.key(station)
			if not seen[key] then
				seen[key] = true
				table.insert(stations, engine.id64(station))
			end
		end
		for _, station in ipairs(engine.stationsIn(sector)) do
			add(station)
		end
		local sectorKey = engine.key(sector)
		for _, plot in ipairs(menu.plots or {}) do
			if plot.station and not plot.removed and engine.key(engine.sectorOf(plot.station)) == sectorKey then
				add(plot.station)
			end
		end
		return stations
	end

	-- GetBuildMapStationLocation2 only reports a point while a plot ghost is active, so aim with the cursor ray instead.
	-- current is the plot already selected; another click on the same spot moves on to the next plot there.
	local function plotUnderCursor(current)
		local hit, point = engine.eclipticHit(menu.holomap)
		if hit == 0 then
			return nil
		end
		-- The plot map shows the whole cluster, so the click can land outside menu.currentsector. Search the sector that was hit.
		local sector = engine.context(hit, "sector", true)
		if sector == 0 then
			return nil
		end
		local first = inSectorSpace(hit, sector, point)
		-- The view ray runs through both cuts. Without a second cut, fall back to a vertical line through the first.
		local direction = { x = 0, y = 1, z = 0 }
		local second = secondRayPoint(sector, first)
		if second then
			direction = { x = second.x - first.x, y = second.y - first.y, z = second.z - first.z }
		end
		local candidates = {}
		for _, id in ipairs(plotsIn(sector)) do
			-- A plot counts when the view ray passes through its box, at any camera angle.
			local distance = decision.lineMeetsPlot(first, direction, engine.pose(id), engine.plotCenter(id), engine.plotSize(id), 1)
			if distance then
				table.insert(candidates, {
					id = id,
					key = engine.key(id),
					-- 100 m buckets, so plots placed on the same center count as a tie.
					bucket = math.floor(math.sqrt(distance) / 100),
					playerOwned = engine.isPlayerOwned(id),
				})
			end
		end
		if #candidates == 0 then
			return nil
		end
		-- Center nearest the ray first. An empty player plot has no clickable icon, so it competes here on equal terms; on a tie a faction plot comes first.
		table.sort(candidates, function (a, b)
			if a.bucket ~= b.bucket then
				return a.bucket < b.bucket
			end
			if a.playerOwned ~= b.playerOwned then
				return not a.playerOwned
			end
			return a.key < b.key
		end)
		local currentKey = current and engine.key(current)
		for i, candidate in ipairs(candidates) do
			if candidate.key == currentKey then
				return candidates[i % #candidates + 1].id
			end
		end
		return candidates[1].id
	end

	-- A jump gate, an inactive gate, an accelerator or a navigation beacon under the click, else nil. Every beacon
	-- macro is class navbeacon, so the player's launched beacons and beacons placed by scripts or mods count alike.
	function self.gate()
		local picked = engine.picked(menu.holomap)
		if picked == 0 then
			return nil
		end
		local gate = engine.context(picked, "gate", true)
		if gate ~= 0 then
			return gate
		end
		local beacon = engine.context(picked, "navbeacon", true)
		if beacon ~= 0 then
			return beacon
		end
	end

	-- A plot under the click, else nil. A ship, docked or not, is never a plot, even over one.
	function self.plot(current)
		local picked = engine.picked(menu.holomap)
		if engine.isClass(picked, "ship") then
			return nil
		end
		if engine.isClass(picked, "station") then
			return picked
		end
		return plotUnderCursor(current)
	end

	return self
end
