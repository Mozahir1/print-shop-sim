# Print Shop Sim

A chill pixel-art game about running a little print and ship shop. Customers walk in and you do their jobs by
hand: drag the cutter down a poster, staple handouts, set grommets in a banner, press T-shirts, snap passport
photos, feed the shredder, roll up large prints, pack and tape boxes. Good work earns tips. What you
sell buys machines and equipment and hires people to help, and experience levels up your skills. The jobs are never
hard, but the shop gets busier every day, so keep up: three strikes from corporate and you lose it. Save up enough and you can
buy it from them.

Built in Godot 4.8. Mac and Windows first, mobile later.

## Play

Install Godot 4.8 (`brew install --cask godot` on a Mac, or from godotengine.org), then from `godot/`:

```bash
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

Or open `godot/project.godot` in the Godot editor and press F5.

Click or tap to walk; click a station to use it (or stand at it and press E). The glowing station with the arrow
is what to do next. Space stops the clock, 1 to 3 set the speed, Esc steps back or opens the menu (sound, music, full screen), G goes home after 5 PM.

## The jobs

| Order | What you do |
|---|---|
| Copies, handouts, brochures | Type the order into the computer, collect the stack, staple, cut or laminate, bag it |
| Posters and large prints | Trim them, roll them up (slowly, or they crease) |
| Vinyl banners | Trim, set four grommets, roll |
| Custom T-shirts | Print the transfer, then the heat press: let go in the green |
| Business cards | The card machine makes them; you collect and bag them |
| Stickers | Rub the scrap off the sheet, all in one go if you can |
| Booklets | Turn the crank to wind the coil on, not too fast |
| Passport photos | Snap them with the face in the oval and eyes open, trim them |
| Shipping | At the register: pick a box, pack it, tape it, weigh it, pick the service they asked for, print the label. They pay, then it goes in the bin for the truck |
| Shredding | Feed the bundles in without overheating the motor |
| Drop-offs, pickups | Quick ones |
| Self-serve | Send simple copy jobs to the copier: most people are happy to save the money, and nearly all of them manage alone. "Hands-off" people never will |

## The shop computer

Click an app: **Orders** (every open order, and a form where you tap pictures of the paper and finishing), **Email**
(web orders come in here), **Web** (what customers say about your shop, in stars), **Devices** (reset the card reader or
the Wi-Fi).

## Progress

Days are short, and new kinds of jobs start as you go. Some need a machine first (a camera, a shredder, a heat press,
a card machine, a sticker cutter, a wide-format printer, a coil binder). Corporate sets a sales goal for each day. Miss it, or let people walk out, and
the meter fills up; end a day in the red and that's a strike. Three good days in a row take one back.

Some days are special: rain keeps people home, travel season means passport photos, the big game means T-shirts. The
report tells you what's coming tomorrow. Good reviews bring more people in. Do great work several times in a row and the
tips grow. Every customer is made up as they walk in: why they came,
how they look and talk, how cheap or patient or picky they are, and what went wrong at the bake sale. Say something back if you like. Get on with someone and they'll wait
longer and tip more, and they might come back to tell you how it went. A few customers are regulars: help them well and they'll tell you how things are going, and friends bring
presents.

Save $12,000 and you can buy the shop from corporate. No more goals, no more strikes, and you can keep playing.

Hire people and they do everything you do, right beside you. They aren't cheap, and more hands bring in more customers, so
there's always plenty for you too. Each starts at their own level, from trainee to expert, and training makes them
faster and better. The shop starts with two registers, so your first
hire fits right in. Past that you start waiting on each other for the computer, the worktable or a register: the People
tab says how crowded it is, and Extra spots sells more of each. Once the shop is really yours you can knock through the wall and fill a whole back
room, with room for two more people.

Between days you can also buy equipment (a faster printer, a straight-edge cutter, an electric stapler, a
heat press with a timer, a heavy-duty shredder, a photo light, a reliable card reader, comfy shoes) and spend skill
points (orders and labels that fill themselves in, quick hands, more patient customers, bigger tips, steadier
timing).

Make it yours, too: pick your look (skin, hair, clothes, a cap or shades), name the shop, and buy new floors,
counters, chairs, rugs, walls and decorations to put around the place (there's a cat).

## For developers

`CLAUDE.md` explains how it's built; `ART_DIRECTION.md` is the art style guide. Tests run headless:

```bash
cd godot && /Applications/Godot.app/Contents/MacOS/Godot --headless --script res://tests/run_tests.gd
```
