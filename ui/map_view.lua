-- Which map the Manage Plots view shows: the universe map while picking a gate or beacon and briefly after placing
-- from a plot pick, the plot map otherwise.
-- Needs PrecisePlotPlacer.engine.
local PPP = _G.PrecisePlotPlacer or {}
_G.PrecisePlotPlacer = PPP

-- How long the universe map stays after a plot is placed from a plot pick, before the plot map comes back and draws it.
local UNIVERSE_SECONDS = 0.5

function PPP.newMapView(menu)
	local engine = PPP.engine
	local self = {}
	-- True while the universe pick map is shown instead of the plot map.
	local pickMap = false
	-- Plot map waiting to come back after the universe map: { holomap, sector, mapstate, due, onShown }.
	local pending = nil

	function self.reset()
		pickMap = false
		pending = nil
	end

	-- The universe map can pick a gate or beacon. The plot map cannot, and it does not draw them as targets.
	-- Arming a pick here ends a pending return to the plot map.
	function self.showPickMap()
		pending = nil
		local mapstate = engine.mapState(menu.holomap)
		engine.showUniverseMap(menu.holomap)
		engine.setMapState(menu.holomap, mapstate)
		menu.applyFilterSettings()
		pickMap = true
	end

	-- Back to the plot map after gate picking. Does nothing when the plot map is already shown, or while the plot map
	-- is about to come back by itself after placing (the panel rebuilds at once after Place plot).
	function self.showPlotMap()
		if not pickMap or pending then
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

	-- Shows a newly placed plot. The switch from the universe map to the plot map draws it (the path a gate pick
	-- takes, since gates are picked on the universe map). The plot map itself does not draw a plot placed while it
	-- is shown, so after a plot pick the view goes to the universe map first and comes back. onShown runs once the
	-- plot map is back.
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
		local mapstate = engine.mapState(menu.holomap)
		self.showPickMap()
		pending = { holomap = menu.holomap, sector = sector, mapstate = mapstate, due = engine.now() + UNIVERSE_SECONDS, onShown = onShown }
	end

	-- Call once per frame.
	function self.tick()
		local job = pending
		if not (job and engine.now() > job.due) then
			return
		end
		pending = nil
		-- The map may have closed or left plot mode while the universe map was shown.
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
