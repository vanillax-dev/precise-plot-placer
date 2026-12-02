-- Which map the Manage Plots view shows: the universe map while picking a gate, the plot map otherwise.
-- Needs PrecisePlotPlacer.engine.
local PPP = _G.PrecisePlotPlacer or {}
_G.PrecisePlotPlacer = PPP

-- How long the plot map stays on another sector before it comes back, to force a full redraw of new plots.
local BOUNCE_SECONDS = 0.5

function PPP.newMapView(menu)
	local engine = PPP.engine
	local self = {}
	-- True while the universe pick map is shown instead of the plot map.
	local pickMap = false
	-- Plot map waiting to come back after the bounce: { holomap, sector, mapstate, due }.
	local pending = nil

	function self.reset()
		pickMap = false
		pending = nil
	end

	-- The universe map can pick a gate. The plot map cannot, and it does not draw gates as targets.
	function self.showPickMap()
		local mapstate = engine.mapState(menu.holomap)
		engine.showUniverseMap(menu.holomap)
		engine.setMapState(menu.holomap, mapstate)
		menu.applyFilterSettings()
		pickMap = true
	end

	-- Back to the plot map after gate picking. Does nothing when the plot map is already shown.
	function self.showPlotMap()
		if not pickMap then
			return
		end
		engine.showPlotMap(menu.holomap, menu.currentsector)
		menu.applyFilterSettings()
		pickMap = false
	end

	local function showPlotMapIn(sector)
		engine.showPlotMap(menu.holomap, sector)
		menu.applyFilterSettings()
		engine.redrawPlot(menu.holomap)
		pickMap = false
	end

	-- Prefer a sector of the same cluster so the forced redraw does not jump across the galaxy.
	local function anotherSector(sector)
		local current = engine.key(sector)
		local function otherIn(sectors)
			for _, candidate in ipairs(sectors or {}) do
				local id = ConvertIDTo64Bit(candidate)
				if id ~= 0 and tostring(id) ~= current then
					return id
				end
			end
		end
		local cluster = engine.context(sector, "cluster", false)
		if cluster ~= 0 then
			local id = otherIn(GetSectors(ConvertStringToLuaID(tostring(cluster))))
			if id then
				return id
			end
		end
		for _, candidate in ipairs(GetClusters(true) or {}) do
			local id = otherIn(GetSectors(candidate))
			if id then
				return id
			end
		end
	end

	-- Shows a newly placed plot. From the universe map one switch to the plot map draws it. On the plot map
	-- itself a new plot is drawn only after the map has shown another sector, so it bounces through one.
	-- onShown runs once the plot map is back.
	function self.presentPlaced(sector, onShown)
		if menu.holomap == 0 or sector == 0 then
			pickMap = false
			return onShown()
		end
		menu.currentsector = sector
		if pickMap then
			showPlotMapIn(sector)
			return onShown()
		end
		local other = anotherSector(sector)
		if other == nil then
			showPlotMapIn(sector)
			return onShown()
		end
		local mapstate = engine.mapState(menu.holomap)
		engine.showPlotMap(menu.holomap, other)
		menu.applyFilterSettings()
		pending = { holomap = menu.holomap, sector = sector, mapstate = mapstate, due = engine.now() + BOUNCE_SECONDS, onShown = onShown }
	end

	-- Call once per frame.
	function self.tick()
		local job = pending
		if not (job and engine.now() > job.due) then
			return
		end
		pending = nil
		-- The map may have closed or left plot mode while the bounce waited.
		if menu.holomap == 0 or job.holomap ~= menu.holomap or menu.mode ~= "selectbuildlocation" then
			return
		end
		showPlotMapIn(job.sector)
		engine.setMapState(job.holomap, job.mapstate)
		engine.redrawPlot(job.holomap)
		job.onShown()
	end

	return self
end
