-- Manage Plots rows of Precise Plot Placer. Only view state and rows live here; the work is in the modules:
--   place_decision.lua  pure placement, pose and licence decisions
--   plot_mover.lua      moving and turning the selected placed plot
--   engine.lua          every FFI call
--   plot_picker.lua     map click to gate (or navigation beacon) or plot
--   map_view.lua        pick map, plot map, and the redraw after placing
--   plot_placer.lua     placing the 20 km cube
local menu = Helper.getMenu("MapMenu")
if not (menu and menu.registerCallback) then
	return
end

local PPP = _G.PrecisePlotPlacer
if not (PPP and PPP.decision and PPP.engine and PPP.newMover and PPP.newPicker and PPP.newMapView and PPP.newPlacer) then
	DebugError("precise_plot_placer: a module failed to load; check ui.xml and the debug log above.")
	return
end

local engine = PPP.engine
local decision = PPP.decision
local mover = PPP.newMover(engine.moverPort(menu), decision)
local picker = PPP.newPicker(menu)
local mapView = PPP.newMapView(menu)
local placer = PPP.newPlacer(menu)

local TEXT_PAGE = 78200
-- Visible rows of the vanilla plot list (config.plots.maxPlotRows, local to menu_map).
local PLOT_LIST_ROWS = 10
local TEXT = {
	selectGate = 1,
	selectPlot = 2,
	cancel = 3,
	placePlot = 4,
	axesTarget = 5,
	axesWorld = 6,
	movePlot = 10,
	undoMove = 11,
	refused = 12,
	undiscovered = 14,
	done = 15,
	snapGate = 16,
	snapPlot = 17,
}
local PROBLEM_TEXT = { refused = TEXT.refused, undiscovered = TEXT.undiscovered }

local TRANSFORM_SLIDERS = {
	{ part = "offset", key = "x", text = "X", min = -100, max = 100 },
	{ part = "offset", key = "y", text = "Y", min = -100, max = 100 },
	{ part = "offset", key = "z", text = "Z", min = -100, max = 100 },
	{ part = "rot", key = "x", textId = 7, min = -90, max = 90 },
	{ part = "rot", key = "y", textId = 8, min = -90, max = 90 },
	{ part = "rot", key = "z", textId = 9, min = -90, max = 90 },
}

-- "gate" or "plot" while a pick button is armed.
local pickMode = nil
-- The picked gate or plot the new cube is placed from, and its kind. A navigation beacon is picked as a gate.
local selected = nil
local selectedKind = nil
-- Offset in km and turn in degrees of the new cube from the picked object.
local preview = nil
-- "target" moves and turns along the picked object's own axes, "world" along the sector axes.
local axesFrame = "target"
-- The player's plot in move mode, which is then also vanilla's selected plot, else nil.
local moving = nil
local feeTable = nil
local feeRow = nil
local sessionHolomap = nil
local hookedUpdate = nil

local function text(id)
	return ReadText(TEXT_PAGE, id)
end

local function zeroTransform()
	return { offset = { x = 0, y = 0, z = 0 }, rot = { x = 0, y = 0, z = 0 } }
end

preview = zeroTransform()

-- Pick state lives in one map session. A new holomap means the map was closed and opened again.
local function syncSession()
	if menu.holomap == sessionHolomap then
		return
	end
	if engine.TRACE and moving ~= nil then
		engine.trace("new map session: move mode on " .. engine.key(moving) .. " ends")
	end
	sessionHolomap = menu.holomap
	pickMode = nil
	selected = nil
	selectedKind = nil
	preview = zeroTransform()
	feeTable = nil
	feeRow = nil
	moving = nil
	mover.reset()
	mapView.reset()
end

-- New cube -------------------------------------------------------------------------------------------------------

-- Pose of the new cube: the picked object's pose, or a plot's center, shifted and turned by the preview sliders.
local function previewPose(object)
	local center = { x = 0, y = 0, z = 0 }
	if engine.isClass(object, "station") then
		center = engine.plotCenter(object)
	end
	local offset = preview.offset
	local rot = preview.rot
	return decision.pose(
		engine.pose(object),
		center,
		{ x = offset.x * 1000, y = offset.y * 1000, z = offset.z * 1000 },
		{ x = math.rad(rot.x), y = math.rad(rot.y), z = math.rad(rot.z) },
		axesFrame
	)
end

-- Where a gate or beacon stands, or a plot's center, with the object's own rotation.
local function objectPose(object)
	local center = { x = 0, y = 0, z = 0 }
	if engine.isClass(object, "station") then
		center = engine.plotCenter(object)
	end
	local none = { x = 0, y = 0, z = 0 }
	return decision.pose(engine.pose(object), center, none, none, "target")
end

local function selectionText()
	-- A beacon can be destroyed or collected while it is picked; the panel drops it on its next rebuild.
	if selected == nil or not engine.exists(menu, selected) then
		return ""
	end
	local name = engine.name(selected)
	local fee = placer.fee(engine.sectorOf(selected), previewPose(selected))
	if not fee then
		return name
	end
	return name .. " " .. ConvertMoneyString(tostring(fee), false, true, 0, true) .. " " .. ReadText(1001, 101)
end

local function clearSelection()
	pickMode = nil
	selected = nil
	selectedKind = nil
end

local function armPick(mode)
	if pickMode == mode then
		-- Cancel drops the picked object too, so Place plot and Move plot go inactive.
		clearSelection()
	else
		pickMode = mode
		engine.clearGhost(menu.holomap)
		menu.plotData.active = nil
		SetMouseOverOverride(menu.map, nil)
	end
	menu.refreshInfoFrame()
	if pickMode == "gate" then
		mapView.showPickMap()
	else
		mapView.showPlotMap()
	end
end

-- A placed plot opens in move mode, so the offset and rotation sliders stay and shift it from where it landed.
local function placeSelected()
	-- The pick can be gone since the panel was built: a beacon destroyed or collected, a plot removed.
	if selected == nil or not engine.exists(menu, selected) then
		clearSelection()
		PlaySound("ui_target_set_fail")
		menu.refreshInfoFrame()
		return
	end
	local pose = previewPose(selected)
	local station = placer.place(engine.sectorOf(selected), pose, menu.plotData.set)
	if not station then
		return
	end
	clearSelection()
	moving = station
	-- The new plot's rotation lands next frame, so the mover starts from the pose it was placed at.
	mover.begin(station, pose)
	menu.updatePlotData(station, true)
	mapView.presentPlaced(engine.sectorOf(station), function()
		menu.refreshInfoFrame()
	end)
end

-- Selects a row of vanilla's plot list, the steps vanilla runs when the player clicks a station or the list.
local function selectListRow(matches, rowdata)
	for _, row in ipairs((menu.table_plotlist and menu.table_plotlist.rows) or {}) do
		if matches(row.rowdata) then
			menu.setplotrow = row.index
			menu.setplottoprow = math.max(1, row.index - PLOT_LIST_ROWS + 1)
			break
		end
	end
	menu.updatePlotData(rowdata, true)
	menu.refreshInfoFrame()
end

local function isMoving(component)
	return moving ~= nil and component ~= nil and engine.key(component) == engine.key(moving)
end

-- Move plot: the plot becomes vanilla's selected plot, since the map redraws only that one, and the sliders move it
-- from where it stands. The picked plot stays picked for when the move ends.
local function startMove(station)
	pickMode = nil
	mapView.showPlotMap()
	moving = station
	mover.begin(station)
	local key = engine.key(station)
	selectListRow(function(rowdata)
		return type(rowdata) ~= "string" and rowdata ~= nil and engine.key(rowdata) == key
	end, station)
end

-- Ends move mode and goes back to the new-plot entry, with the moved plot still picked or with nothing picked.
local function leaveMove(keepPicked)
	local station = moving
	moving = nil
	pickMode = nil
	mapView.showPlotMap()
	if keepPicked then
		selected = station
		selectedKind = "plot"
	else
		clearSelection()
	end
	selectListRow(function(rowdata)
		return rowdata == "plots_new"
	end, "plots_new")
end

-- Done: the plot stays where it is. Move mode ends once the last move has landed and settled, and the new-plot
-- entry starts over with nothing picked.
local function finishMove()
	mover.release(function()
		leaveMove(false)
	end)
end

-- Cancel: the plot goes back to where it stood when move mode began, then move mode ends with the plot still picked.
local function cancelMove()
	mover.revert(function()
		leaveMove(true)
	end)
end

-- After a move in move mode settled: reload the plot's data so vanilla's licence row is current, and rebuild.
local function afterMoveOf(component)
	return function()
		-- The player may have selected another plot while the move settled.
		if menu.plotData.component and engine.key(menu.plotData.component) == engine.key(component) then
			menu.updatePlotData(component, true)
			menu.plotModeUpdatePrice()
			engine.trace(string.format("panel licence: price %s, fullypaid %s, paid %s, isinownedspace %s",
				tostring(menu.plotData.price), tostring(menu.plotData.fullypaid), tostring(menu.plotData.paid),
				tostring(menu.plotData.isinownedspace)))
		end
		menu.refreshInfoFrame()
	end
end

-- Snap to gate (or beacon) and Snap to plot in move mode: arm picking a new anchor. The moved plot stays picked.
local function armSnap(mode)
	pickMode = (pickMode ~= mode) and mode or nil
	menu.refreshInfoFrame()
	if pickMode == "gate" then
		mapView.showPickMap()
	else
		mapView.showPlotMap()
	end
end

-- A click while snapping: the moved plot jumps onto the gate, beacon or plot, which becomes its anchor.
local function snapPick()
	local found
	if pickMode == "gate" then
		found = picker.gate()
	else
		-- Starting from the moved plot, so a click on it moves on to the next plot under the cursor.
		found = picker.plot(moving)
	end
	if not found or engine.key(found) == engine.key(moving) then
		return
	end
	-- Moves stay inside the plot's own sector, so a gate, beacon or plot elsewhere is refused.
	if engine.key(engine.sectorOf(found)) ~= engine.key(engine.sectorOf(moving)) then
		PlaySound("ui_target_set_fail")
		return
	end
	pickMode = nil
	mapView.showPlotMap()
	mover.snapTo(objectPose(found), afterMoveOf(moving))
	menu.refreshInfoFrame()
end

-- Rows -----------------------------------------------------------------------------------------------------------

local function button(cell, label, active, onClick)
	cell:createButton({ active = active }):setText(label, { halign = "center", fontsize = Helper.standardFontSize })
	cell.handlers.onClick = onClick
end

local function addAxesToggle(sizeRowGroup, onToggle)
	local row = sizeRowGroup:addRow(true, {})
	row[1]:setColSpan(3)
	button(row[1], text(axesFrame == "world" and TEXT.axesWorld or TEXT.axesTarget), true, function()
		axesFrame = (axesFrame == "world") and "target" or "world"
		onToggle()
	end)
end

-- Six sliders showing values; onChanged(part, key, value) on every step, onConfirm() when a slider is let go.
-- readOnly shows them without letting them be dragged.
local function addTransformSliders(sizeRowGroup, values, onChanged, onConfirm, readOnly)
	for _, spec in ipairs(TRANSFORM_SLIDERS) do
		local part = spec.part
		local key = spec.key
		local sliderRow = sizeRowGroup:addRow(true, {})
		sliderRow[1]:setColSpan(3):createSliderCell({
			height = Helper.standardTextHeight,
			min = spec.min,
			max = spec.max,
			start = values[part][key],
			step = 1,
			fromCenter = true,
			readOnly = readOnly and true or false,
			suffix = (part == "offset") and ReadText(1001, 108) or "\194\176",
		}):setText(spec.textId and text(spec.textId) or spec.text, { fontsize = Helper.standardFontSize })
		sliderRow[1].handlers.onSliderCellChanged = function(_, value)
			onChanged(part, key, value)
		end
		sliderRow[1].handlers.onSliderCellConfirm = function()
			onConfirm()
		end
		sliderRow[1].handlers.onSliderCellActivated = function()
			menu.noupdate = true
		end
		sliderRow[1].handlers.onSliderCellDeactivated = function()
			menu.noupdate = false
		end
	end
end

local function addTextRow(sizeRowGroup, value, color)
	local row = sizeRowGroup:addRow(false, { bgColor = Color["row_background_unselectable"] })
	row[1]:setColSpan(3):createText(value, { fontsize = Helper.standardFontSize, color = color, wordwrap = true })
	return row
end

-- The command rows of both panels:
--   Select gate | Select plot | Place plot     (Snap to gate | Snap to plot in move mode)
--   Move plot               | Undo move     (outside move mode)
--   Done | Cancel           | Undo move     (in move mode)
-- buttons holds, per button, false for inactive or the click handler; gateText and plotText rename the pick buttons.
-- An armed pick button reads Cancel, and the other pick button is inactive until it is cancelled.
local function addCommandRows(sizeRowGroup, buttons)
	local row = sizeRowGroup:addRow(true, {})
	button(row[1], text(pickMode == "gate" and TEXT.cancel or buttons.gateText or TEXT.selectGate),
		buttons.selectGate ~= false and pickMode ~= "plot", buttons.selectGate or nil)
	button(row[2], text(pickMode == "plot" and TEXT.cancel or buttons.plotText or TEXT.selectPlot),
		buttons.selectPlot ~= false and pickMode ~= "gate", buttons.selectPlot or nil)
	button(row[3], text(TEXT.placePlot), buttons.place ~= false, buttons.place or nil)
	local moveRow = sizeRowGroup:addRow(true, {})
	if buttons.moving then
		button(moveRow[1], text(TEXT.done), buttons.done ~= false, buttons.done or nil)
		button(moveRow[2], text(TEXT.cancel), buttons.cancel ~= false, buttons.cancel or nil)
	else
		moveRow[1]:setColSpan(2)
		button(moveRow[1], text(TEXT.movePlot), buttons.move ~= false, buttons.move or nil)
	end
	button(moveRow[3], text(TEXT.undoMove), buttons.undo ~= false, buttons.undo or nil)
end

-- Move mode on a placed plot: the sliders move and turn it from its anchor, where it stood when Move plot was
-- pressed or the gate or plot it was last snapped to.
local function addMovingRows(sizeRowGroup, component)
	local afterMove = afterMoveOf(component)
	addAxesToggle(sizeRowGroup, function()
		-- The slider values stay; the plot is placed again under the other axes.
		mover.request(mover.transform(), axesFrame)
		mover.release(afterMove)
	end)
	addTransformSliders(sizeRowGroup, mover.transform(), function(part, key, value)
		-- A refresh replays the slider start; only a drag moves the plot.
		if not menu.noupdate then
			return
		end
		local wanted = mover.transform()
		wanted[part][key] = value
		mover.request(wanted, axesFrame)
	end, function()
		mover.release(afterMove)
	end)
	addCommandRows(sizeRowGroup, {
		selectGate = function() return armSnap("gate") end,
		selectPlot = function() return armSnap("plot") end,
		gateText = TEXT.snapGate,
		plotText = TEXT.snapPlot,
		place = false,
		moving = true,
		done = finishMove,
		cancel = cancelMove,
		undo = (mover.canUndo() and not mover.busy()) and function() mover.undo(afterMove) end or false,
	})
	local problem = mover.problem()
	if problem and PROBLEM_TEXT[problem] then
		addTextRow(sizeRowGroup, text(PROBLEM_TEXT[problem]), Color["text_error"])
	end
	addTextRow(sizeRowGroup, engine.name(component))
end

-- A placed plot of the player's, chosen in the plot list: it can be moved from here.
local function addMoveOfferRows(sizeRowGroup, component)
	addCommandRows(sizeRowGroup, {
		selectGate = false,
		selectPlot = false,
		place = false,
		move = function() return startMove(component) end,
		undo = false,
	})
end

-- New-plot entry: pick a gate or plot, shift and turn the cube from it, and place it, or move the picked plot.
local function addNewPlotRows(detailsTable, sizeRowGroup)
	addAxesToggle(sizeRowGroup, function()
		menu.refreshInfoFrame()
	end)
	-- The sliders shift and turn the cube from the picked gate or plot, so they stay read-only until one is picked.
	addTransformSliders(sizeRowGroup, preview, function(part, key, value)
		preview[part][key] = value
	end, function()
		-- While plot picking is armed only the fee text changes, so a rebuild cannot drop the armed pick.
		if pickMode == "plot" and feeTable and feeTable.id and feeRow then
			Helper.updateCellText(feeTable.id, feeRow, 1, selectionText())
			return
		end
		menu.refreshInfoFrame()
	end, selected == nil)
	local ownPlot = selectedKind == "plot" and selected ~= nil and engine.isPlayerOwned(selected)
	addCommandRows(sizeRowGroup, {
		selectGate = function() return armPick("gate") end,
		selectPlot = function() return armPick("plot") end,
		place = selected ~= nil and function() return placeSelected() end or false,
		move = ownPlot and function() return startMove(selected) end or false,
		undo = false,
	})
	local nameRow = addTextRow(sizeRowGroup, selectionText())
	feeTable = detailsTable
	feeRow = nameRow.index
end

-- Hooks ----------------------------------------------------------------------------------------------------------

local function guarded(name, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then
		engine.log(name .. " failed: " .. tostring(err))
	end
	return ok, err
end

-- Wraps menu.onUpdate. Checked again on every panel build, so a mod that later replaces onUpdate without
-- chaining does not stop moves and redraws; running twice through a chain is harmless.
local function ensureUpdateHook()
	if hookedUpdate and menu.onUpdate == hookedUpdate then
		return
	end
	local inner = menu.onUpdate
	hookedUpdate = function (...)
		if inner then
			inner(...)
		end
		guarded("plot move", mover.tick)
		guarded("plot map", mapView.tick)
	end
	menu.onUpdate = hookedUpdate
end

-- A picked or moved plot can be removed with vanilla Remove plot, and a picked beacon destroyed or collected. Its
-- pick is then dropped, so Place plot and Move plot never act on an object that is gone.
local function dropVanished()
	if selected ~= nil and not engine.exists(menu, selected) then
		selected = nil
		selectedKind = nil
	end
	if moving ~= nil and not engine.exists(menu, moving) then
		engine.trace("moved plot " .. engine.key(moving) .. " is gone: move mode ends")
		moving = nil
		pickMode = nil
		mover.reset()
	end
end

local function createPlotMode_after_size_sliders(detailsTable, sizeRowGroup, plotData)
	syncSession()
	dropVanished()
	ensureUpdateHook()
	feeTable = nil
	feeRow = nil
	if engine.TRACE then
		-- Which plot vanilla selected, as passed and as compared, and the plot in move mode.
		engine.trace(string.format("panel: placed %s, component %s (key %s), moving %s, pick %s",
			tostring(plotData.placed), tostring(plotData.component),
			plotData.component and engine.key(plotData.component) or "none",
			moving and engine.key(moving) or "none", tostring(pickMode)))
	end
	if plotData.placed then
		if isMoving(plotData.component) then
			-- A snap to a gate keeps the universe map until a gate is picked or the snap is cancelled.
			if pickMode ~= "gate" then
				mapView.showPlotMap()
			end
			return addMovingRows(sizeRowGroup, plotData.component)
		end
		-- Picking happens on the new-plot entry and in move mode only.
		pickMode = nil
		mapView.showPlotMap()
		-- Another plot chosen in the list ends move mode.
		if moving ~= nil then
			engine.trace("another plot chosen: move mode on " .. engine.key(moving) .. " ends")
		end
		moving = nil
		if plotData.component and engine.isPlayerOwned(plotData.component) then
			addMoveOfferRows(sizeRowGroup, plotData.component)
		end
		return
	end
	if moving ~= nil then
		engine.trace("new-plot entry chosen: move mode on " .. engine.key(moving) .. " ends")
	end
	moving = nil
	addNewPlotRows(detailsTable, sizeRowGroup)
end

local function pick()
	if menu.plotData and menu.plotData.placed and isMoving(menu.plotData.component) then
		return snapPick()
	end
	local found
	if pickMode == "gate" then
		found = picker.gate()
	else
		-- Another click on the same spot moves on to the next plot there.
		found = picker.plot(selectedKind == "plot" and selected or nil)
	end
	if found then
		selected = found
		selectedKind = pickMode
		menu.refreshInfoFrame()
		menu.applyFilterSettings()
	end
end

-- In move mode a map click on another of the player's plots would make vanilla select it and end the move. Plot
-- boxes near each other make that easy to hit by accident, so such a click is swallowed: other plots are chosen in
-- the list, or after Done. Clicks on the moved plot itself and on anything else go on to vanilla.
local function ignoredInMoveMode()
	if moving == nil or not (menu.plotData and menu.plotData.placed and isMoving(menu.plotData.component)) then
		return false
	end
	local picked = engine.picked(menu.holomap)
	if picked == 0 or engine.key(picked) == engine.key(moving) then
		return false
	end
	if engine.isClass(picked, "station") and engine.isPlayerOwned(picked) then
		engine.trace("map click on plot " .. engine.key(picked) .. " ignored: move mode on " .. engine.key(moving))
		return true
	end
	return false
end

local function onRenderTargetSelect_on_plot_pick()
	syncSession()
	if engine.TRACE then
		-- What a map click hits before vanilla handles it; vanilla selects it if it is a station of the player's.
		local picked = engine.picked(menu.holomap)
		engine.trace(string.format("map click: picked %s (key %s, station %s, player %s), pick %s",
			tostring(picked), picked ~= 0 and engine.key(picked) or "none",
			tostring(engine.isClass(picked, "station")),
			tostring(picked ~= 0 and engine.isPlayerOwned(picked)), tostring(pickMode)))
	end
	if pickMode then
		guarded(pickMode .. " pick", pick)
		return true
	end
	local ok, ignored = guarded("move mode click", ignoredInMoveMode)
	if ok and ignored then
		return true
	end
end

local function installCallback(name, fn)
	if menu.uix_isCallbackSupported and not menu.uix_isCallbackSupported(name) then
		engine.log("UI Extensions has no " .. name .. " callback. Install the patched menu_map.xpl from ui_extension, or Manage Plots shows no Select gate row.")
	end
	menu.registerCallback(name, fn, engine.MOD_ID)
	if menu.uix_callbacks and menu.uix_callbacks[name] then
		menu.uix_callbacks[name][engine.MOD_ID] = fn
	end
end

installCallback("createPlotMode_after_size_sliders", function(...)
	guarded("plot panel", createPlotMode_after_size_sliders, ...)
end)
installCallback("onRenderTargetSelect_on_plot_pick", onRenderTargetSelect_on_plot_pick)
ensureUpdateHook()

-- With engine.TRACE, vanilla's panel rebuilds and plot-data reloads go into the trace too: either may redraw the map.
if engine.TRACE then
	for _, name in ipairs({ "refreshInfoFrame", "updatePlotData", "applyFilterSettings" }) do
		local inner = menu[name]
		if inner then
			menu[name] = function(...)
				engine.trace("vanilla " .. name .. "(" .. tostring((...)) .. ")")
				return inner(...)
			end
		end
	end
end
