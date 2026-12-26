# Precise Plot Placer

Design record of the decisions agreed for the new mod `precise_plot_placer`. This is a player-facing map tool: while creating a new station plot, the player picks a gate or transorbital accelerator on the map and places a maximum symmetric plot centered on that object.

The mod is separate from Galaxy Trader. It does not depend on Galaxy Trader. It does depend on kuertee UI Extensions and HUD, the same way Galaxy Trader does, so the plot panel can gain a row without replacing the map script.

## Player flow

The row exists only while the new-plot entry is selected in Manage Plots. It sits under the size sliders:

**Select gate** | selected object name and licence fee | **Place plot**

1. **Select gate** arms map picking. The label switches to **Cancel**. Arming also ends the vanilla cursor-placement ghost, so the next map click cannot drop a second plot under the cursor. The vanilla **Create new plot** control stays.
2. While picking is armed, a click on a jump gate, an inactive jump gate, a transorbital accelerator, or (since 1.1.0) a navigation beacon selects that object. Every beacon macro is class `navbeacon`, so launched, scripted and mod-placed beacons count alike; a beacon is anchored like a gate (its position and rotation, no plot center). A beacon can be destroyed or collected while picked: the panel drops the pick on its next build, and **Place plot** refuses a pick that is gone. A later click on another valid object replaces the selection. A click on a ship, a station, or empty space does nothing and leaves picking armed.
3. **Cancel** ends picking and clears the current selection, so **Place plot** goes inactive. Clicking **Select gate** again re-arms picking. Switching straight to the other pick button keeps the selection until a new valid object is clicked.
4. **Place plot** stays disabled until an object is selected. The middle of the row shows that object's name and the licence fee for a 20 km cube at that object. Player-owned space shows no fee.
5. **Place plot** reserves the plot at the object. On success, picking disarms and the new plot is selected in the list. **Buy licence**, **Reset size**, and **Continue** are the vanilla controls for that plot. Placing another plot starts again at **Select gate**.

## Plot geometry

Vanilla plot creation uses six sliders, in kilometres: +X, -X, +Y, -Y, +Z, -Z. A new plot starts at 2 km on each slider. The two sides of one axis cannot add up to more than 20 km (`maxPlotSize`).

This mod forces 10 km on every slider. The result is a 20 x 20 x 20 km cube, the largest symmetric plot the game will sell.

The cube's center is the selected object's position in the sector, including height. The object's yaw, pitch, and roll are copied into the reserve call, so the cube's axes match the object and the ring plane is parallel to one face.

`ReserveBuildPlot` accepts yaw, pitch, and roll. Vanilla never sets them: the placement ghost follows the cursor and the map has no rotate control. The plot box is stored on the new station, so a rotated station should rotate its plot. The first in-game check is whether a tilted gate actually tilts the cube. If the engine drops the angles, the plot still stands and the center is still the object's position. No second alignment method is built in advance.

Three rotation sliders, Rotate X, Rotate Y, and Rotate Z, run from -90 to +90 degrees in 1 degree steps and start at 0. X is pitch, Y is yaw, Z is roll. An **Axes** toggle above the offset and rotation sliders switches between **Target** and **World**. Target moves and turns the cube along the selected gate's or plot's own axes. World uses the sector axes. With every slider at 0 both give the target's orientation. A placed plot turns around its plot center. The toggle keeps the slider values and places the cube again under the other axes.

An accelerator is a gate with `isaccelerator` set. The highway tube between two accelerators is class `highway` and is not a target. The clickable map icon is the target.

## How a plot is placed

The placement ghost cannot be moved onto a gate. `ChangeMapBuildPlot` only changes size. The confirming map click reads `GetBuildMapStationLocation2` and reserves whatever point is under the cursor. That is why the gate click only selects, and **Place plot** is a separate button that calls `ReserveBuildPlot` with the object's position and rotation.

Sequence:

1. Call `ReserveBuildPlot` for the full cube: 10 km on each side, center and rotation copied from the object, faction `player`, module set taken from the current plot data the same way vanilla does.
2. If that returns a station, the place succeeded.
3. If it returns nothing, place a seed of 1 km on each side at the same position and rotation. The smallest vanilla cube is 1 km per side (2 km along each axis). Then call `ExtendBuildPlot` with +9 km on every side, positive and negative. Equal growth on both sides of an axis keeps the center. Final size is again 10 km per side.
4. If the seed cannot be placed, play the vanilla fail sound and stop.
5. If the seed is placed but the grow fails, or the finished center is not the object's position, remove only that seed (`RemoveBuildPlot2`) and play the fail sound. Plots that were already in the sector stay where they are.

The overlap warning the player sees is `IsCurrentBuildMapPlotValid`, and it runs only on the map click before `ReserveBuildPlot`. The size sliders call `ExtendBuildPlot`, which has no overlap warning. Calling `ReserveBuildPlot` from this mod skips the warning. Whether the engine itself still refuses an overlapping reserve is unproven until a game test. The seed-and-extend path is the fallback the player already uses by hand: place a small plot that fits, then grow it, and the game allows the growth. The finished plot is the 20 km cube even when that cube covers other plots.

An undiscovered position is refused. The overlap path does not apply there. Vanilla uses `IsCurrentBuildMapPlotPositionDiscovered` for the same refusal.

## Moving a placed plot

The player's own placed plots, empty or built, can be moved and turned. Both panels end in the same command rows:

**Select gate** | **Select plot** | **Place plot** (**Snap to gate** | **Snap to plot** | **Place plot** in move mode)
**Move plot** | **Undo move** (outside move mode)
**Done** | **Cancel** | **Undo move** (in move mode)

1. On the new-plot entry, **Move plot** turns active once **Select plot** has picked one of the player's own plots. A plot of the player's chosen in the Manage Plots list offers **Move plot** as well.
2. **Move plot** starts move mode. **Place plot** is inactive. The offset and rotation sliders and the **Axes** toggle start at 0 where the plot stands, and moving them moves and turns that plot.
3. **Snap to gate** and **Snap to plot** pick a new anchor, like **Select gate** and **Select plot**: the armed button reads **Cancel**, and **Snap to plot** takes any plot, other factions' included, but not the moved plot itself. On a click the plot's center jumps onto the gate, or onto the other plot's center, with that object's rotation. The sliders read 0 there and move from it, and **Axes: Target** follows that object's axes. Moves stay in the plot's own sector, so an object in another sector is refused.
4. **Undo move** takes the plot back to where it stood when move mode began, before any snap, with the sliders at 0, and stays in move mode.
5. **Done** keeps the plot where it is, ends move mode, and returns to the new-plot entry with nothing picked, ready to pick another plot or gate.
6. **Cancel** takes the plot back to where it stood when move mode began, ends move mode, and returns to the new-plot entry with the plot still picked, so **Place plot** and **Move plot** work again.
7. **Done** and **Cancel** wait until the last move has landed and settled. Choosing another plot in the list also ends move mode, keeping the position. A map click on another of the player's plots is ignored in move mode (`onRenderTargetSelect_on_plot_pick` returns true before vanilla selects it), since 20 km boxes near each other make that click easy to hit by accident; clicks on the moved plot itself and on anything else go on to vanilla.
8. **Place plot** opens the new plot in move mode too, so the sliders stay and shift it from where it was placed. **Undo move** and **Cancel** then return it there.
9. The plot map does not draw a plot placed while it is shown; switching from the universe map to the plot map does. A gate or beacon is picked on the universe map, so placing switches back and the new plot shows. After a plot pick (on the plot map) the view goes to the universe map for 0.5 s and comes back (`map_view.lua` `presentPlaced`; since 1.1.0, replacing a 0.5 s bounce through another sector). Panel rebuilds in that time leave the map alone.

In move mode the plot is vanilla's selected plot in the Manage Plots list. `UpdateMapBuildPlot` redraws only that plot, so a plot moved while it is not selected flickers, or vanishes until it moves again.

A station lands a frame or more after `SetObjectSectorPos`. Each move is sent only after the previous one has landed, and a move has landed only at its target; the plot is redrawn only then. A fast drag skips to the newest slider value. When a move takes the station into another zone, the engine leaves it at a wrong pose, hundreds of km off: an in-game trace showed the slider offset applied from the wrong origin, and the next move landing correctly. So every move is sent twice in the same frame, which lands a zone change before the map draws it, and a move seen off target is sent again at once, up to three times, before it counts as failed. A move into undiscovered space is not sent. A move that fails, or that the engine ignores for 2 seconds, is reported, and the sliders go back to 0 where the plot stands. `engine.TRACE` in `engine.lua` writes every step to the debug log.

## Licence fee

The fee is the vanilla real-estate fee for the final 20 km cube, not for the seed.

The row shows that fee before **Place plot**, from `GetBuildPlotPrice` at the object's sector, position, and final size. Player-owned space shows no fee.

After a successful place:

- In player-owned space, call `PayBuildPlotSize` once on the final cube, which is what vanilla does inside the map click. Call it after the grow, never on the seed alone.
- In NPC space, do not pay. The player uses the vanilla **Buy licence** button. The price row is the fee for the finished cube.

A moved plot's licence is left to vanilla. Its plot data prices a plot at the fee where it stands minus what was paid for it (`GetBuildPlotPayment`). Above 0 the plot is not fully paid, and **Buy licence** asks exactly that difference; at or below 0 it counts as paid, so a surplus is never paid back. Player-owned space records the moved plot for free, as vanilla does. In-game traces of moves within one sector found the fee the same at every position, so a move there owes nothing.

## What this mod does not do

- It does not remove or resize a plot that was already in the sector. It moves and turns only the player's own plots, as described under Moving a placed plot.
- It does not place on highway tubes, anomalies, wormholes, ships, or stations.
- It does not place in undiscovered space.
- It does not rotate the plot a second way if the engine ignores yaw, pitch, and roll.
- It does not auto-buy a licence in NPC space.
- It does not replace the vanilla cursor placement flow.
- It does not add a savegame patch. Selection and the armed state live in the map UI session. The placed plot is a normal player plot.

## Code layout

`ui.xml` loads the UI files in this order. Each adds itself to the one `PrecisePlotPlacer` table.

- `place_decision.lua`: pure placement sequence, and pose and ray math. Tested in `tests/test_place_decision.py`.
- `plot_mover.lua`: pure state machine that moves the selected placed plot through a port table. Tested with a fake engine in `tests/test_plot_mover.py`.
- `engine.lua`: every FFI call, and the mover's port.
- `plot_picker.lua`: a map click to a gate, a navigation beacon or a plot.
- `map_view.lua`: the pick map, the plot map, and the redraw after placing.
- `plot_placer.lua`: placing the 20 km cube.
- `precise_plot_placer.lua`: the Manage Plots rows and the map menu hooks.

`tests/test_ui_load.py` loads all of them in that order against stubbed game globals and drives the panel end to end.

## Engine notes used to reach this

- Plot UI: Manage Plots in the map. Six kilometre sliders. `maxPlotSize` is 20 for each axis pair. Default new plot is 2 km per side.
- `buttonNewPlot` calls `ChangeMapBuildPlot` with size only and sets the ghost active.
- The ghost position is read from the cursor via `GetBuildMapStationLocation2`. There is no call that moves the ghost to a component.
- `ReserveBuildPlot(sector, faction, set, UIPosRot, x, y, z)` creates the plot. `UIPosRot` is x, y, z, yaw, pitch, roll.
- `ExtendBuildPlot(station, poschange, negchange, allowreduction)` is the slider path. The UI does not run the overlap check on it.
- `IsCurrentBuildMapPlotValid` gates only the vanilla map click.
- Player-owned sectors call `PayBuildPlotSize` immediately on vanilla place. NPC sectors wait for **Buy licence**.
- `buildplot.center` and `buildplot.max` are vectors. There is no separate build-plot rotation property. Rotation lives on the station created by the reserve.
- Jump-gate traffic is along the gate's local Z (entry connection value `-1`, exit value `1`). Copying the object's full rotation puts local Z through the ring. On a symmetric cube, roll does not change which face the ring is parallel to once yaw and pitch match. All three angles are still copied so the cube matches the object.
- Ancient gate component origins sit at the ring. The object's position is the center used for the plot.
