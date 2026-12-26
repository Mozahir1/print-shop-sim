# Art direction

Cozy, chunky, readable pixel art of a small-town print and ship shop. Warm wood behind the counter, cool tile out
front, beige machines with one bright accent each, and little people with big heads. It should look like a game
you could play with your brain off: nothing busy, nothing dark, everything readable at a glance.

## The rules

- **Pixel scale: 3x in the shop, 2x elsewhere.** (Sprites are drawn at 2x, then the shop is zoomed 1.5x: `World.ZOOM`.) Always
  nearest-neighbour: no smoothing, no rotation, and an art pixel always lands on whole screen pixels. The shop is about
  326x218 art pixels.
- **Perspective: 3/4 top-down.** You see the top of things and their front (south) face. Tops are lighter, fronts
  are the base color, the bottom edge is darker. Tall things (machines, shelves, people) stick up above their
  footprint, and everything is drawn back to front by where it touches the floor.
- **Light from the top left.** A one-pixel highlight on top edges, shade on the right and bottom.
- **Outlines: 1px, dark plum `#2b2333`,** all the way around every sprite. Inside detail uses darker tones of the
  fill, not black.
- **The palette below and nothing else.** One accent per machine so you can tell them apart at a glance: printer
  blue, card machine purple, wide-format teal, self-serve orange, heat press red, shredder slate.
- **Readable first.** Every station is recognisable from its silhouette. Status shows on the sprite itself (a red
  light, a jammed sheet, an "out of order" sign), not only in text.
- **People: 16x24 art pixels,** big head (8x8), small body, 4 directions (down, up, left, right) and 3 frames
  (stand, step, step). Customers vary by skin, hair, hair style, shirt and pants, drawn from the palette.
  You wear the shop's blue polo and a red apron.
- **Text stays out of the art** (except the logo and the shop's sign). Labels and numbers are drawn by the game, so sprites never need redrawing for a
  wording change.

## Palette (34 colors)

| Use | Colors |
|---|---|
| Ink and greys | `#2b2333` ink, `#3d3447` dark, `#5a4e66` shadow, `#6e6a7c` grey dark, `#9a97a8` grey, `#c8c6d0` grey light, `#f2efe6` white |
| Wood | `#6b4630` dark, `#8f5f3e` mid, `#b5825a` light, `#d6a77a` pale |
| Floor tile | `#e6e1d3`, `#cfc8b6` |
| Blue | `#2e4a7a`, `#4174b8`, `#7fb0e3` |
| Teal | `#23615f`, `#2f9488`, `#6cc9b4` |
| Red | `#8a2f3a`, `#c9474f`, `#ef8a7d` |
| Orange, yellow | `#e07a35`, `#f2a65a`, `#f2cf5b`, `#fbe8a0` |
| Green | `#3a6b3a`, `#5f9e4a`, `#a3d07a` |
| Purple | `#7a52a3`, `#b18bd6` |
| Skin | `#f3c9a5`, `#d9a27a`, `#a86d48`, `#6e452f` |
| Paper and cardboard | `#f7f5ee` paper, `#c79a5f` cardboard, `#9c7442` cardboard dark, `#d1a96f` kraft bag |

## Where the art lives

Every sprite is a PNG in `godot/art/`, made by `godot/tools/make_art.gd` (it draws them in code, from the palette
above). To replace one with hand-drawn art, save a PNG with the same name and size over it and stop regenerating
that file (or remove it from the generator). The game only cares about the file name and size.

| File | Size (art px) | What |
|---|---|---|
| `floor_wood` | 64x16 | Long wood boards behind the counter (tiled) |
| `floor_tile`, `backlot` | 16x16 | Tiles: the customer side, the back lot |
| `counter` | 16x24 | One counter segment, tiled |
| `printer`, `card_machine` | 56x44, 26x30 | Production printer, business card machine |
| `finish_table`, `wide_printer` | 78x34, 36x40 | Finishing table (stapler, cutter, laminator), wide-format printer |
| `ship_bench` | 95x36 | Shipping bench with boxes, scale, tape gun, label printer and the outbound bin |
| `shelf` | 40x60 | Pickup shelf (bags and boxes are drawn on it by the game) |
| `desk` | 60x36 | Computer desk: monitor, keyboard, router, card reader box |
| `register` | 30x22 | The register on the counter |
| `copier` | 56x38 | Self-serve copier |
| `heat_press`, `shredder` | 70x32, 44x30 | Heat press on its table, shredder |
| `backdrop`, `camera` | 40x26, 12x22 | Photo corner |
| `truck`, `truck_top` | 80x18, 80x9 | The carrier truck: side view (title screen) and from above (behind the shop) |
| `chair`, `plant`, `door` | 14x16, 14x22, 50x8 | Waiting-area chair, plant, front door |
| `floor_walnut`, `floor_grey`, `floor_carpet`, `tile_*`, `counter_*`, `chair_*` | as the originals | The other floors, counters and chairs you can pick |
| `rug_*` | 108x66 | Rugs, under the line |
| `decor_*` | up to 34x46 | Decorations for the shop |
| `bag`, `box`, `sign` | 8x10, 10x9, 14x10 | Pickup bag, package, out of order sign |
| `person_player`, `person_0` ... `person_15` | 54x104 sheets | 18x26 cells: 3 frames across, 4 directions down (down, up, left, right) |
| `title_shop`, `title_house_a`, `title_house_b` | 212x162, 132x124, 112x142 | The title screen's street: your shop, and the neighbours |
| `title_skyline`, `title_cloud`, `title_lamp`, `title_tree` | 160x64, 64x22, 20x76, 48x64 | The rest of the street |
| `title_logo` | 300x80 | The logo's letters in white; the game prints them in cyan, magenta, yellow and black |
| `icon_*` | 24x24 | The computer's apps (`orders`, `email`, `web`, `devices`) and the picture tiles: color, sides, paper, finishing, shipping service; `icon_star`, `icon_star_empty`, `icon_done` and `icon_todo` are 12x12 |
| `ui_window`, `ui_wallpaper` | 24x24, 32x32 | The computer's window frame and its desktop |
| `ui_panel`, `ui_button`, `ui_note` | 24x24, 12x12, 16x16 | 9-slice UI frames (buttons are grey and tinted by the game) |

The mini-games draw themselves (shapes in the palette) at half resolution so they come out pixelated too, with
their text drawn sharp on top.
