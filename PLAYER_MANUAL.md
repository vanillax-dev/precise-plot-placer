# Precise Plot Placer - Player Manual

For X4: Foundations · Mod version 1.0.2

Precise Plot Placer adds precise station-plot placement to **Manage Plots**. Create a **20 x 20 x 20 km** plot aligned with a gate, a navigation beacon or an existing plot, adjust its position and rotation, or move one of your own plots with its built station.

The mod places plots. Design and construction continue through X4's normal station-building interface.

## 1. Installation and requirements

You need X4: Foundations and **kuertee UI Extensions and HUD**. The mod declares X4 7.00 as its minimum game version; your UI Extensions installation must also match your game version. Galaxy Trader is not required.

For a manual installation, put the `precise_plot_placer` folder inside your game's `extensions` folder. The resulting path should be:

```text
X4 Foundations/extensions/precise_plot_placer/content.xml
```

For Vortex, use an archive containing the `precise_plot_placer` folder. Enable the mod and its dependency in the game's Extensions menu, then restart the game.

### Map-menu support

The placement controls need two Manage Plots hooks in UI Extensions (`createPlotMode_after_size_sliders` and `onRenderTargetSelect_on_plot_pick`). Current versions of kuertee UI Extensions and HUD include them; older versions do not, and then the controls do not appear. Update UI Extensions if you do not see them.

To check the installation, open **Manage Plots** and select **Create new plot**. Below the standard size sliders, you should see the axes toggle, position and rotation sliders, and **Select gate/beacon**, **Select plot**, and **Place plot** controls.

## 2. Quick start: place a plot on a gate

1. Open the map and **Manage Plots** in the sector you want to build in.
2. Select **Create new plot**.
3. Click **Select gate/beacon**, then click the gate's map icon. The button changes to **Cancel** while picking is active.
4. Set **X**, **Y**, **Z**, and all three **Rotate** sliders to **0** for a plot centred directly on the gate. On **Create new plot** these sliders can be changed only once a gate or plot is selected.
5. Check the selected object's name and displayed licence fee.
6. Click **Place plot**. The mod creates the cube and immediately opens it in move mode.
7. Adjust its position or rotation if needed, then click **Done** to keep it.
8. Select the new plot in the Manage Plots list. In NPC-owned space, use **Buy licence** to pay the fee, then use **Continue** to proceed with station planning.

With all transforms at zero, the cube uses the gate's position, including its height, and its orientation. The gate's ring plane is parallel to a face of the cube.

**Place plot creates the plot immediately.** Done finishes the subsequent move session. Cancel in that session returns the new plot to its initial placement; it does not delete it.

## 3. Choose a reference

### Select gate/beacon

Click **Select gate/beacon**, then select a jump gate, inactive jump gate, transorbital accelerator, or navigation beacon by its map icon. Navigation beacons count whether you launched them or a mission or another mod placed them. Clicking another valid target replaces the selection.

A beacon is a small icon; if it is hard to click, zoom in on its sector. A beacon's own axes may not line up with anything useful: if the cube comes out tilted, use **Axes: World** (section 4). If a selected beacon is destroyed or collected, the selection is dropped and **Place plot** becomes inactive.

Ships, stations, satellites, empty space, highway tubes, anomalies, and wormholes are not targets here. An invalid click leaves picking active and preserves any existing selection.

### Select plot

Click **Select plot**, then click a station or a plot box. This uses the existing plot's **centre and orientation** as the reference for a new cube. Empty player plots can be selected through their boxes even when they have no station icon.

Both player and NPC plots can serve as placement references. Only player-owned plots can be moved.

Where plot boxes overlap, click the same area repeatedly to cycle through the candidates. Clicking a station icon selects that station directly, so use the box area away from icons when cycling. Check the selected name before placing or moving. A ship icon does not select the plot beneath it.

Selecting a plot and pressing **Place plot** creates a new 20 km cube relative to it. It does not copy the station's modules, construction plan, or original plot dimensions.

### Cancel a selection

While a pick button reads **Cancel**, clicking it stops picking and clears the selected reference. **Place plot** becomes inactive until you select another target.

Switching directly between **Select gate/beacon** and **Select plot** keeps the previous selection until you pick a new valid target. Confirm the name before using **Place plot**.

## 4. Position, rotation, and plot size

### Position sliders

The added **X**, **Y**, and **Z** sliders move the centre relative to the reference. Each runs from **-100 to +100 km**, in **1 km** steps. They are separate from X4's six plot-size sliders.

For a new plot, the reference is the selected gate or plot, and the sliders stay locked until one is selected. In move mode, the reference is where your plot stood when that move session began.

A value of 10 means 10 km from the reference. Changing it to 15 means 15 km from the reference, rather than adding another 15 km.

### Rotation sliders

**Rotate X**, **Rotate Y**, and **Rotate Z** run from **-90 to +90 degrees**, in **1 degree** steps:

- **Rotate X:** pitch.
- **Rotate Y:** yaw.
- **Rotate Z:** roll.

A placed plot rotates around its plot centre. If it contains a built station, the station moves and turns with the plot.

### Axes: Target and Axes: World

Click the axes button to switch coordinate systems.

- **Axes: Target** applies offsets and turns along the reference object's own axes. For a gate, Z follows the axis through the ring; X and Y run across its plane.
- **Axes: World** applies offsets and turns along the sector axes. World Y changes sector height.

In move mode, Target uses the plot's orientation at the start of that move session.

At zero offset and rotation, both modes preserve the reference's position and orientation. World mode does not automatically straighten a tilted gate-aligned plot.

**Switching axes preserves the slider numbers and reinterprets them.** With nonzero values, this can change the destination or orientation. In move mode, it moves the actual plot.

### Cube size

**Place plot** always creates a **20 x 20 x 20 km** cube: 10 km on each positive and negative side of every axis. The standard size sliders do not choose the initial size for this command. Use X4's normal plot-size controls afterward if you want to resize it.

Moving an existing plot preserves its dimensions; it does not convert it into a 20 km cube.

## 5. Move an existing plot or station

1. Select one of your own plots in the Manage Plots list and click **Move plot**. Alternatively, use **Select plot** from the new-plot entry to pick your own plot, then click **Move plot**.
2. The transform sliders start at zero relative to its current position and orientation.
3. Set the axes mode, then adjust the position and rotation sliders. Changes move the plot as you adjust them.
4. Finish with **Done**, **Cancel**, or **Undo move** as described below.

Both empty plots and plots containing built stations can be moved. Movement stays within the plot's sector and requires a discovered destination.

While move mode is active, **Place plot** is disabled, and **Select gate/beacon** and **Select plot** become **Snap to gate/beacon** and **Snap to plot**.

### Snap to gate/beacon and Snap to plot

Click **Snap to gate/beacon** or **Snap to plot**, then click a gate, a navigation beacon or another plot in the same sector. The plot's centre jumps onto that object, with its rotation. The sliders read zero there and move from it, and **Axes: Target** follows that object's axes. **Snap to plot** takes any plot, other factions' included. An object in another sector is refused. **Undo move** and **Cancel** still return to where the plot stood when the move session began.

### Done

Keeps the current position and orientation, ends move mode, and returns to the new-plot entry with no reference selected. Done waits for the final move to settle.

### Undo move

Returns the plot to where it stood when the current move session began, resets the transform sliders to zero, and keeps move mode open. This reverses the session's movement, rather than just the last slider adjustment.

Undo move is available after the plot has moved and the movement has settled. Starting another move session establishes a new starting position.

### Cancel

Returns the plot to the start of the current move session and exits move mode. The plot remains picked as a reference on the new-plot entry, so you can move it again or place a new cube relative to it.

For a newly created plot, the starting position is where **Place plot** created it. Cancel keeps that plot.

Selecting another plot in the list also leaves move mode and keeps the moved plot's position. Clicking another of your plots on the map does nothing while move mode is active, so a click near a neighbouring plot cannot end the move by accident. Use **Done** or **Cancel** explicitly to finish a move before switching plots or closing the map. Reopening the map clears the temporary selection and move-session history.

## 6. Licence fees and placement limits

The fee beside the selected reference is for the finished **20 km cube** at the requested position. Offsets can change the requested position, so check the fee after adjusting them.

In **player-owned space**, no fee is displayed and the plot is recorded as paid automatically. In **NPC-owned space**, placement does not purchase a licence: select the placed plot and use X4's **Buy licence** control.

After moving an existing plot, X4 compares the fee at its new location with the amount already paid. Any positive difference remains payable through **Buy licence**. A lower fee does not produce a refund.

### Overlap and failed placement

If the full cube cannot be placed directly, the mod automatically tries a **2 x 2 x 2 km** seed at the same location and expands it to the final size. You do not need to perform this step yourself.

This can allow placement where a full-size reservation was refused, including overlapping plots, but it does not guarantee every location will work. The destination must be discovered. If the fallback cannot finish correctly, its temporary seed is removed. Existing plots are not removed by this placement process.

## 7. Practical examples

### Place beside a gate

Select the gate and choose **Axes: Target**. Set all rotations and offsets to zero, then set **Z** to **15 km**. Click **Place plot** to create the cube 15 km along the axis through the ring, with the gate's orientation. Use a negative Z value for the opposite direction.

### Create a neighbouring plot

Use **Select plot** to choose the reference plot. Set **Axes: Target**, zero all transforms, and set **X** to **25 km**. Click **Place plot**. The new cube's centre is 25 km along the reference plot's X axis. The reference remains where it is. Clearance depends on its size and your rotation settings.

### Raise an existing station

Select your station's plot and click **Move plot**. Choose **Axes: World**, then set **Y** to **10 km**. The plot and station move 10 km upward in sector coordinates. Click **Done** to keep the move, or **Cancel** to return to the session's starting position.

## 8. Troubleshooting

### The Precise Plot Placer controls are missing

Check that the mod and kuertee UI Extensions and HUD are enabled. Select **Create new plot** to see the placement controls; an existing player plot initially offers **Move plot** instead. If the added controls are still absent, check the map-menu support described in section 1 and restart the game after correcting the installation.

### Place plot is greyed out

Select a valid gate, beacon or plot and check that its name appears. A selected beacon that was destroyed or collected is dropped. Place plot is also disabled during move mode; finish that session first.

### Move plot is greyed out

The selected reference must be one of your own plots. Gates and NPC plots cannot be moved. You can also select your plot directly from the Manage Plots list.

### The wrong plot is selected

Click the overlapping plot-box area again to cycle through candidates. Avoid station and ship icons, and check the displayed name.

### Placing plays a failure sound and creates no plot

Check that the destination is discovered. Try a different offset or location. Automatic seed placement cannot overcome every engine refusal.

### "That position is not discovered."

The requested move was not sent. Explore the destination or choose an offset inside discovered space.

### "The plot could not be moved there."

The plot did not reach the requested position. The sliders reset to zero at its actual location. Check where it stands, then try a smaller adjustment or use **Undo move** or **Cancel** to request a return to the session's starting position.

### The cube moves differently after switching axes

The numbers stayed the same but now use different axes. Choose the intended axes mode and review the offsets and rotations. For a fresh placement directly on a reference, set all six transform sliders to zero.

---

This manual describes the local version 1.0.2 implementation and its English control labels. Other language versions translate the controls. It was checked against the mod's source; it is not a claim of testing every operation in a live game.
