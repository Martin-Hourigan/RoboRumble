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
