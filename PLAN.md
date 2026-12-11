# BOT BATTLE (placeholder name) - DRAFT PLAN, not agreed

Martin (2026-12-08), after shelving the jousting and the spinning tops:
"The most fun idea I had with the spinning tops is actually adding the weapons onto them... why don't I just make little battle bots instead? ... different parts and swap them out, and then they'll fight each other... 3D would work fine, because all the shapes will be pretty angular. That could suit duel or a free-for-all or a team battle... make a new project for that."

An original game; no names, looks or parts lifted from any existing robot-battle game or show.

## Recommendation: 3D
- Low-poly, angular, flat-coloured bots. Simple shapes, no limb animation.
- Weapons work in depth: spinners, flippers, hammers, saws, rams.
- One arena, seen from a raised camera, suits duels, free-for-alls and team battles.
- Real physics, as in Spintop's 3D: bots are bodies driven by their own wheels or treads. A flipper flips; a spinner's energy throws things.
- Phone, landscape (like Tourney), Godot 4.5. Own repo and releases, with the in-game UPDATE button.

## Bots are made of parts (draft)
- **Chassis:** shape and size. It sets weight, armour and the number of slots.
- **Drive:** 2 wheels, 4 wheels, treads; later perhaps hover or legs.
- **Weapons:** vertical spinner, horizontal spinner, flipper, hammer, saw, ram or wedge, lifter; later perhaps a flamethrower.
- **Armour:** plates on each face. Damage knocks bits off and wrecks parts (a weapon stops, a wheel falls off).
- A bot is out when it's flipped and can't right itself, shoved out of the arena or into a pit, or wrecked.

## Questions for Martin (my recommendation in brackets)
1. **Your role:**
   - (a) build your own bot and watch it fight (it drives itself);
   - (b) bet on other people's bots, like SPIN CITY;
   - (c) drive it yourself.
   [(a) first: you build, they fight on their own. Betting and driving could come later.]
2. **First slice:** duels only, or a free-for-all from the start? [Duels first, to get the physics right, then FFA and teams.]
3. **How do you get parts:** a shop with money, unlocking by winning, or everything available from the start? [Everything available at first, so we can test what's fun, then decide.]
4. **Look:** clean flat-coloured shapes, or scrappy junkyard bots? [Scrappy junkyard, with rivets, dents and mismatched panels.]
5. **Name:** BOT BATTLE is a placeholder.

## AGREED (Martin, 2026-12-08) and v0.1
- **Name:** ROBO RUMBLE. You build your own mech, and it fights simulated duels on its own.
- **Look:** clean, flat, crisp; early or PS1-era mecha and PS1 games (Spyro). Big simple angular shapes, original designs.
- **Weapons:** ranged only for now (lasers, missiles, handheld guns). Melee maybe later.
- **Movement:** boost-skating on pointy feet, tank treads, or a hover base with boosters.
- **v0.1, MY CALLS:**
  - Landscape 960x540, Godot 4.5, 3D, Jolt physics.
  - Garage: cycle LEGS (skate/tread/hover), CORE (light/medium/heavy), HEAD (visor/crest/dome = aim), RIGHT and LEFT HAND (rifle/machine gun/laser), SHOULDER (missile pod/cannon/nothing), PAINT (8 schemes). Stat bars show armour, speed, firepower and aim.
  - FIGHT: vs a random rival in an arena (grid floor, wall, 6 pillars). The AI keeps to its liked range, strafes, skaters dash, and it fires whatever's ready.
  - Shots fly (shells drop; missiles rise then home; lasers are instant beams; cannon rounds splash). Hits shove.
  - HP = (core + legs armour) x 2.5. At 0 it blows apart: every mesh becomes a physics piece.
  - Wins and losses are kept. UPDATE button. Test: tests/robo.gd (parts, fight).

### v0.2 (Martin, 2026-12-08)
- **Skate legs:** slim, tapering to a narrow tip, no foot. Pyramid thrusters with fire jets on the legs, plus two on a backpack.
- **Flight:** skate and hover can fly (lift to a wanted height 3-9 m), coming down when energy runs low. Treads only hop.
- **Dashes:** mechs dodge incoming shots (arena.incoming: a shot heading at them within 1.5 s) or dash now and then.
- **ENERGY (fuel cells):** core-based capacity (light 120, medium 100, heavy 85). Costs: flying 20/s, dash 28, hop 18, laser shot 30. It recharges 16/s (faster on the ground). Bars under the HP bars.
- **Arena:** HALF 63 (3x3 the floor area), with a grid of pillars and some 14 m towers. The start distance is unchanged. The camera pulls in front of pillars.
- **Explosions:** faceted low-poly (6x3) blobs, three per wreck.

### v0.3 (Martin, 2026-12-09)
- **ARMS slot:** SWEPT (shoulder plates angled up and out, arms slanting down and out, a forearm fin; the default), BLOCK (the old square shoulders), LAYERED (three stacked angled shoulder plates).
- **Heads:** the dome is now faceted (a 6-sided prism with a bevelled top). A new WEDGE head has a slanted face and a ridge.
- The garage rows are tighter for 8 slots.

### v0.4 (Martin, 2026-12-09)
- **EYES slot** (any head): VISOR BAR (across), MONO-EYE (one hex eye in a dark track), TWIN EYES (angular eyes under hard angled brows), CLUSTER (a big eye, three small), ODD (a big one and a small one). Drawn on a face node that leans with the wedge head.
- Dev flag --faces: a lineup of every eye type, face on.

### v0.5 (Martin, 2026-12-09)
- **Gliding pose:** skate legs hold one knee up (swaps with strafing), no run cycle; the body leans into the movement.
- **Flying for reasons:** behind cover, heavy fire incoming, the enemy on treads.
- **MELEE:** sword (carried raised), lance (couched, a boosting lunge), HALBERD (two hands across the body; an axe blade, hook and spear point; a forward swipe; flings an energy slash at range).
- **CAMERA setting** (garage and in fights): ORBIT, ISO (orthographic high isometric), BEHIND (over your mech's shoulder). Saved.

### v0.6 (Martin, 2026-12-09)
- **SWING ARCS:** a sword or halberd swing leaves a big glowing translucent arc in its colour (up and over, down through, tilted diagonal per hand). The lance leaves a straight streak. Fades in 0.35 s.
- **Lance:** longer (reach 6.2), a tall 4-sided pyramid; its guard is 4-sided too.
- **Mostly angular:** cylinders default to 4 sides (square), wheels and hover glows are hexagons.
- **JOINT connectors** (small octahedra) at the shoulders, elbows, hips and knees.
- **FRAME + PLATING:** the core size sets an inner dark frame; a new PLATING slot sets the shell: BARE FRAME (x0.8 armour, the frame showing), BLOCK (x1.0, the old slab), FACETED (x1.15, a keel, angled flanks, a sloped collar; the default).

### v0.7 (Martin, 2026-12-09)
- **Dynamic chassis:** lofted tapered chests (chevron, tapered slab, bare), a narrow waist, skirt plates, leg armour.
- **Shadows:** 45 m max distance, 2 splits, blur, 4096 map.
- **Energy shots:** teardrops that emit light with no shadows; lasers light their length.
- **Less plastic:** a painted-metal shader with grime and fake AO, a procedural sky, filmic tonemap, glow.
- **Flat shading** everywhere (no rounding).
- **Physics interpolation,** plus a smoothed, eased behind camera (no judder).

### v0.8 (Martin, 2026-12-09)
- **ISO** closer (size = sep*0.75+5, min 8), still zooming out as they spread apart.
- **PILOT CHIP** (personality): SKIRMISH (in to fire, back out, ~7 s cycle; the default), BRAWLER (range x0.45, charges, dashes a lot, stays grounded), MARKSMAN (x1.35, slow strafing), BULWARK (backs off when hurt), SKY ACE (flies whenever energy > 45%).
- **HANGAR GARAGE** (at GARAGE_AT 400,0,0): hazard-striped bay, panelled walls, gantry and catwalk, a work spotlight. Part tabs on the left, option cards along the bottom, stats on the right. The camera moves to the selected part.

### v0.9 (Martin, 2026-12-10)
- **Cover AI:**
  - Holds fire when the line is blocked (missiles exempt).
  - Ducks behind the far side of the nearest pillar when reloading, low on energy, badly hurt, or under fire after taking damage.
  - Slides out sideways to get a clear shot.
  - Chip cover use: brawler 0, ace 0.3, skirmish 0.6, bulwark 0.8, marksman 1.

### v0.10 (Martin, 2026-12-11)
- **ISO** is the default (saves migrated once). The iso camera is at 45 m with the haze off in iso.
- **Missiles** launch steeply, climb, then turn over and dive.
- **Lasers** charge for 0.65 s (a growing ball of light at the muzzle) before firing.

### v0.11 (Martin, 2026-12-11)
- **PORTRAIT mode** and **SETTINGS** (garage, top) with orientation: AUTO (sensor) / PORTRAIT / LANDSCAPE, saved. On PC, picking portrait or landscape resizes the window.
- The stretch aspect is "expand": the screen is at least 960x540, and wide phones get the extra width, portrait extra height.
- Layout functions use vs() and portrait():
  - Garage portrait: the mech up top, tabs in a 3-column grid, cards below, full-width FIGHT.
  - Fight HUD bars stacked in portrait. The camera keeps width in portrait.

### v0.12 (Martin, 2026-12-11)
- **PIXEL view** (camera mode; everyone switched to it once, cam_v 3).
  - The same fight drawn as 2D isometric pixel art: pixel_view.gd is a SubViewportContainer with integer shrink 3, stepping to 2 when they are far apart. 3D is disabled under it.
  - Sprites are painted from the parts by pixel_mech.gd: front and back views, 3 frames (idle plus 2 strides), flipped for the 4 facings, outlined, with a white hit-flash copy.
  - Mechs face only the 4 iso ways (world axes); shots, beams, blade arcs (projected mesh), flashes, sparks, debris and missile trails go any way.
  - Depth sorted by x+z.
- The garage shows a PIXEL preview of your mech (both views) when the pixel camera is picked.

### v0.13 (Martin, 2026-12-12)
- **SIDE-ON mode** (garage MODE button: SIDE-ON or 3D ARENA; side is the default, switched on once).
  - Its OWN 2D platformer fight in scripts/side.gd (not the 3D sim): gravity, jumps, one-way girders, solid containers and barriers (cover), thrusters (legs.fly, energy), dashes, 90 s limit.
  - AI: chip range, strafe, dash, fly, cover. Holds fire when the line is blocked (missiles exempt).
  - Weapons from the parts: rifle, mg bursts, laser charge then beam, missiles climbing then diving, cannon lob with splash, halberd wave, sword/halberd overhead swing, lance lunge.
  - Stage: a dusk cargo yard (parallax sky and city, cranes and sheds, lamps, girders, containers, hangar doors), painted once.
  - Integer zoom 3x, stepping to 2x when far apart.
- **Art** in scripts/side_art.gd: a FRESH design from Gunpla principles (small head, broad jutting chest, narrow waist, skirt armour, long legs with knee guards and flared shins, big pauldrons, backpack).
  - Bodies in poses; arms painted per aim angle (32 steps, never rotated pixels); flipped to face left.
  - tools/side_sheet.gd makes a sheet.
- **UPDATE** now re-checks for the newest before downloading, and on returning to the app, so it no longer offers stale versions one at a time.
