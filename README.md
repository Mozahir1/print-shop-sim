# Print Shop Sim

A chill pixel-art game about running a little print and ship shop. Customers walk in and you do their jobs by
hand: drag the cutter down a poster, staple handouts, set grommets in a banner, press T-shirts, snap passport
photos, feed the shredder, roll up large prints, pack and tape boxes. Good work earns tips. Each day's profit buys
better equipment, and experience levels up your skills. It's never hard: turn your brain off and enjoy the
silly, satisfying jobs.

Built in Godot 4.8. Mac and Windows first, mobile later.

## Play

Install Godot 4.8 (`brew install --cask godot` on a Mac, or from godotengine.org), then from `godot/`:

```bash
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

Or open `godot/project.godot` in the Godot editor and press F5.

Click or tap to walk; click a station to use it (or stand at it and press E). The glowing station with the arrow
is what to do next. Space pauses, 1 to 3 set the speed, Esc steps back, G goes home after 5 PM.

## The jobs

| Order | What you do |
|---|---|
| Copies, handouts, brochures | Type the order into the computer, collect the stack, staple, cut or laminate, bag it |
| Posters and large prints | Trim them, roll them up (slowly, or they crease) |
| Vinyl banners | Trim, set four grommets, roll |
| Custom T-shirts | Print the transfer, then the heat press: let go in the green |
| Business cards | The card machine makes them; you collect and bag them |
| Passport photos | Snap them with the face in the oval and eyes open, trim them |
| Shipping | Pick a box, pack it, tape it, weigh it, print the label, bin it for the truck |
| Shredding | Feed the bundles in without overheating the motor |
| Drop-offs, pickups, self-serve help | Quick ones |

## The shop computer

Click an app: **Orders** (every open order, and a form where you tap pictures of the paper and finishing), **Email**
(web orders come in here), **Web** (what customers say about your shop, in stars), **Devices** (reset the card reader or
the Wi-Fi).

## Progress

Between days: buy equipment with your profit (a faster printer, a straight-edge cutter, an electric stapler, a
heat press with a timer, a heavy-duty shredder, a photo light, a reliable card reader, comfy shoes) and spend skill
points (orders and labels that fill themselves in, quick hands, more patient customers, bigger tips, steadier
timing).

Make it yours, too: pick your look (skin, hair, clothes, a cap or shades), name the shop, choose floors, counters,
chairs, rugs and walls, and buy decorations to put around the place (there's a cat).

## For developers

`CLAUDE.md` explains how it's built; `ART_DIRECTION.md` is the art style guide. Tests run headless:

```bash
cd godot && /Applications/Godot.app/Contents/MacOS/Godot --headless --script res://tests/run_tests.gd
```

`legacy/` holds an earlier TypeScript prototype and its docs, due for deletion.
