-- The only file of this mod that talks to the game through FFI. Everything else goes through PrecisePlotPlacer.engine.
-- Poses are Lua tables { x, y, z, yaw, pitch, roll } in metres and radians, vectors are { x, y, z } in metres.
local ffi = require("ffi")
local C = ffi.C
pcall(ffi.cdef, [[
	typedef uint64_t UniverseID;
	typedef struct {
		float x;
		float y;
		float z;
		float yaw;
		float pitch;
		float roll;
	} UIPosRot;
	typedef struct {
		float x;
		float y;
		float z;
	} Coord3D;
	UniverseID ReserveBuildPlot(UniverseID sectorid, const char* factionid, const char* set, UIPosRot location, float x, float y, float z);
	bool ExtendBuildPlot(UniverseID stationid, Coord3D poschange, Coord3D negchange, bool allowreduction);
	Coord3D GetBuildPlotCenterOffset(UniverseID stationid);
	bool RemoveBuildPlot2(UniverseID stationid, bool removebuildstoragecargo);
	void PayBuildPlotSize(UniverseID stationid, Coord3D plotsize, Coord3D plotcenter);
	int64_t GetBuildPlotPrice(UniverseID sectorid, UIPosRot location, float x, float y, float z, const char* factionid);
	bool IsCurrentBuildMapPlotPositionDiscovered(UniverseID sectorid, UIPosRot location, float x, float y, float z);
	UIPosRot GetObjectPositionInSector(UniverseID objectid);
	Coord3D GetBuildPlotSize(UniverseID stationid);
	UniverseID GetMapPositionOnEcliptic2(UniverseID holomapid, UIPosRot* position, bool adaptiveecliptic, UniverseID eclipticsectorid, UIPosRot eclipticoffset);
	UniverseID GetContextByClass(UniverseID componentid, const char* classname, bool includeself);
	UniverseID GetPickedMapComponent(UniverseID holomapid);
	void ClearMapBuildPlot(UniverseID holomapid);
	void SetObjectSectorPos(UniverseID objectid, UniverseID sectorid, UIPosRot offset);
	const char* GetComponentName(UniverseID componentid);
	typedef struct {
		UIPosRot offset;
		float cameradistance;
	} HoloMapState;
	void GetMapState(UniverseID holomapid, HoloMapState* state);
	void SetMapState(UniverseID holomapid, HoloMapState state);
	void ShowBuildPlotPlacementMap(UniverseID holomapid, UniverseID sectorid);
	void ShowUniverseMap2(UniverseID holomapid, bool setoffset, bool showzone, bool forcebuildershipicons, UniverseID startsectorid, UIPosRot startpos);
	void UpdateMapBuildPlot(UniverseID holomapid);
]])

local PPP = _G.PrecisePlotPlacer or {}
_G.PrecisePlotPlacer = PPP
local engine = {}
PPP.engine = engine

engine.MOD_ID = "precise_plot_placer"
-- true writes a timed line for every step of a plot move to the debug log, each starting "precise_plot_placer: trace".
-- For finding out what the engine does; false for a release.
engine.TRACE = false

function engine.log(text)
	DebugError(engine.MOD_ID .. ": " .. text)
end

function engine.trace(text)
	if engine.TRACE then
		DebugError(string.format("%s: trace %.3f %s", engine.MOD_ID, GetCurRealTime(), text))
	end
end

function engine.now()
	return GetCurRealTime()
end

-- Lua side of a component id, the form GetComponentData and the plot list use.
function engine.id64(component)
	return ConvertStringTo64Bit(tostring(component))
end

function engine.key(component)
	return tostring(engine.id64(component))
end

local function vector(v)
	return { x = v.x, y = v.y, z = v.z }
end

local function poseOf(location)
	return { x = location.x, y = location.y, z = location.z, yaw = location.yaw, pitch = location.pitch, roll = location.roll }
end

-- Engine location in radians, the form the build-plot calls take.
local function location(pose)
	local result = ffi.new("UIPosRot")
	result.x = pose.x
	result.y = pose.y
	result.z = pose.z
	result.yaw = pose.yaw
	result.pitch = pose.pitch
	result.roll = pose.roll
	return result
end

-- SetObjectSectorPos takes degrees, like the vanilla map editor passes them.
local function sectorPos(pose)
	local result = ffi.new("UIPosRot")
	result.x = pose.x
	result.y = pose.y
	result.z = pose.z
	result.yaw = math.deg(pose.yaw)
	result.pitch = math.deg(pose.pitch)
	result.roll = math.deg(pose.roll)
	return result
end

-- Components and classes ---------------------------------------------------------------------------------------

function engine.name(component)
	return ffi.string(C.GetComponentName(component))
end

-- Vanilla tests realclassid. The plain class check misses a player plot with nothing built on it.
function engine.isClass(component, class)
	if component == nil or component == 0 then
		return false
	end
	local realclassid = GetComponentData(ConvertStringToLuaID(tostring(component)), "realclassid")
	return realclassid ~= nil and Helper.isComponentClass(realclassid, class)
end

-- Whether a component still exists. A plot vanilla Remove plot has just removed can stay valid until the frame
-- ends, but its entry in the plot list is already marked removed.
function engine.exists(menu, component)
	if component == nil or component == 0 or not IsValidComponent(engine.id64(component)) then
		return false
	end
	local key = engine.key(component)
	for _, plot in ipairs(menu.plots or {}) do
		if plot.removed and plot.station and engine.key(plot.station) == key then
			return false
		end
	end
	return true
end

function engine.context(component, class, includeSelf)
	return C.GetContextByClass(component, class, includeSelf and true or false)
end

function engine.sectorOf(component)
	return C.GetContextByClass(component, "sector", false)
end

function engine.isPlayerOwned(component)
	return GetComponentData(engine.id64(component), "isplayerowned") and true or false
end

function engine.stationsIn(sector)
	return GetContainedStations(engine.id64(sector), false) or {}
end

-- Poses and plots ------------------------------------------------------------------------------------------------

function engine.pose(component)
	return poseOf(C.GetObjectPositionInSector(component))
end

-- Sent twice in the same frame. A move that takes a station into another zone leaves it hundreds of km off, at the
-- target minus the old zone's position (in-game trace); the same call once the station is in the new zone lands it.
-- Within one frame the map never draws the wrong pose. For a move inside one zone the second call changes nothing.
function engine.setPose(component, pose)
	local sector = engine.sectorOf(component)
	local offset = sectorPos(pose)
	C.SetObjectSectorPos(component, sector, offset)
	C.SetObjectSectorPos(component, sector, offset)
end

function engine.plotCenter(component)
	return vector(C.GetBuildPlotCenterOffset(component))
end

function engine.plotSize(component)
	return vector(C.GetBuildPlotSize(component))
end

function engine.discovered(sector, pose, size)
	return C.IsCurrentBuildMapPlotPositionDiscovered(sector, location(pose), size.x, size.y, size.z) and true or false
end

function engine.price(sector, pose, size)
	return tonumber(C.GetBuildPlotPrice(sector, location(pose), size.x, size.y, size.z, "player"))
end

function engine.reserve(sector, set, pose, size)
	return C.ReserveBuildPlot(sector, "player", set, location(pose), size.x, size.y, size.z)
end

function engine.extend(station, grow, shrink)
	return C.ExtendBuildPlot(station, grow, shrink, true) and true or false
end

function engine.removePlot(station)
	C.RemoveBuildPlot2(station, false)
end

-- Records the paid licence box and its center, as vanilla does on Buy licence and in player-owned space.
function engine.recordPaid(menu, station, size, center)
	for _, plot in ipairs(menu.plots or {}) do
		if plot.station == station then
			plot.boughtrawcenteroffset = center
			break
		end
	end
	C.PayBuildPlotSize(station, size, center)
end

-- Map ------------------------------------------------------------------------------------------------------------

function engine.picked(holomap)
	return C.GetPickedMapComponent(holomap)
end

-- Where the cursor ray meets an ecliptic plane. Returns the hit component and the point relative to it.
-- Without a sector it is the map's own ecliptic; with one, the plane planeY metres above that sector's.
function engine.eclipticHit(holomap, sector, planeY)
	local point = ffi.new("UIPosRot")
	local plane = ffi.new("UIPosRot")
	plane.y = planeY or 0
	local hit = C.GetMapPositionOnEcliptic2(holomap, point, sector ~= nil, sector or 0, plane)
	return hit, vector(point)
end

function engine.redrawPlot(holomap)
	if holomap ~= 0 then
		C.UpdateMapBuildPlot(holomap)
	end
end

function engine.clearGhost(holomap)
	C.ClearMapBuildPlot(holomap)
end

function engine.mapState(holomap)
	local state = ffi.new("HoloMapState")
	C.GetMapState(holomap, state)
	return state
end

function engine.setMapState(holomap, state)
	C.SetMapState(holomap, state)
end

function engine.showPlotMap(holomap, sector)
	C.ShowBuildPlotPlacementMap(holomap, sector)
end

function engine.showUniverseMap(holomap)
	C.ShowUniverseMap2(holomap, false, false, false, 0, ffi.new("UIPosRot"))
end

-- Port for PrecisePlotPlacer.newMover --------------------------------------------------------------------------

function engine.moverPort(menu)
	return {
		now = engine.now,
		key = engine.key,
		pose = engine.pose,
		center = engine.plotCenter,
		discovered = function(component, pose)
			return engine.discovered(engine.sectorOf(component), pose, engine.plotSize(component))
		end,
		setPose = engine.setPose,
		redraw = function()
			engine.redrawPlot(menu.holomap)
		end,
		-- Vanilla records a player-owned sector's plot for free wherever it stands; anywhere else a moved plot's
		-- licence difference is the vanilla Buy licence price: the fee where it stands minus what was paid.
		settle = function(component)
			if engine.isPlayerOwned(engine.sectorOf(component)) then
				engine.recordPaid(menu, component, engine.plotSize(component), engine.plotCenter(component))
			end
		end,
		fail = function()
			PlaySound("ui_target_set_fail")
		end,
		log = engine.log,
		trace = engine.TRACE and engine.trace or nil,
		-- The zone the station is in. A station crossing into another zone may be redrawn by the engine itself.
		zone = engine.TRACE and function(component)
			return engine.key(engine.context(component, "zone", false))
		end or nil,
	}
end
