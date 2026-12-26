# Precise Plot Placer

An X4: Foundations mod. Place station plots exactly where you want them: create a 20 x 20 x 20 km
plot lined up with a gate, a navigation beacon or another plot, set its position and rotation with sliders, or move
one of your own plots, built station included, within its sector.

## How to use it

**Install:** subscribe to Precise Plot Placer on the
[Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3855430884), or without Steam download
[precise_plot_placer.zip](https://github.com/vanillax-dev/precise-plot-placer/releases/latest/download/precise_plot_placer.zip)
and extract it into the X4 `extensions` folder, so that you get
`extensions/precise_plot_placer/content.xml`. Use one or the other, not both.

**Place a plot:** open the map, go to **Manage Plots** and select **Create new plot**. Click
**Select gate/beacon** or **Select plot**, then click the gate, beacon or plot on the map. Set the position and
rotation sliders, then click **Place plot**. The new plot opens in move mode: adjust it if
needed and click **Done**.

**Move a plot:** select one of your plots in the Manage Plots list and click **Move plot**. The
sliders move and turn it from where it stands. **Snap to gate/beacon** and **Snap to plot** put it
onto a gate, a navigation beacon or another plot. **Done** keeps the new position; **Cancel** and **Undo move** take
it back.

Station design and construction then go on through the game's normal station building. The
full guide is in [PLAYER_MANUAL.md](PLAYER_MANUAL.md).

## Requirements

- **Required:** X4: Foundations and a current version of kuertee UI Extensions and HUD. Older
  versions lack the two Manage Plots hooks this mod needs, and the controls do not appear.

## Notes

- Licence fees work as in vanilla: in NPC space, buy the licence with **Buy licence** after
  placing or moving. In your own space there is no fee.
- A new plot is always a 20 km cube. Use the game's size sliders afterwards to change it.
- Moves stay inside the plot's sector and need discovered space.
- While you move a plot, clicks on your other plots on the map do nothing. Use the Manage Plots
  list to switch plots.
- Safe to add to or remove from an existing save; plots you placed or moved stay where they are.

## Known issues

- In a few sectors with a dense nebula, such as Heretic's End, the map may show the plot
  jittering or leave ghost icons after a fast drag. The plot itself stays exactly where you put
  it, and the ghosts are gone after you save and reload. Drag slowly there to avoid it.
- The map shows no preview of a new plot before you press **Place plot**. The plot appears as soon
  as you place it and opens in move mode, so you can still adjust it there.

## Part of Vanilla X

- [Documentation on vanillax.dev](https://vanillax.dev/precise-plot-placer/)
- [Vanilla X Discord](https://discord.gg/xQAZjBNrJg) for questions and bug reports
- Made by GamingShane. MIT licence, see [LICENSE](LICENSE).

Originally created by GoAhead (Critical_Orbit).

Parts of this mod are developed with AI assistance.
