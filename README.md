# Attack On Planets (Godot 4)

A slow, strategic space-builder for up to 8 players, online with friends or offline against bots. Every
action goes through `act()`, and each planet is controlled by `"human"` (you), `"remote"` (another
player online) or `"bot"`.

Every planet circles the sun on its own **orbit lane**. There is one lane per player.
Your aliens fly ships out to mine space rocks, grind the ore into energy, grow food, build
machines and loot old satellites. When other planets come within range, you can shoot them.
Every hit leaves dents and cracks, and enough hits break a planet apart. The killer gets
part of its energy and tech.

A match lasts 20, 30 or 45 minutes. You win by being the last planet standing. When time
runs out the solar system collapses: the rings blink red and break apart one by one, from the outside in. You have
5 seconds to go down a ring (free) or you go down with it. The innermost ring stays, so the last players must fight.
The numbers are `COLLAPSE_TIME` and `COLLAPSE_GAP` in `config.gd`.

When a match is decided, a short film plays: the last blast in slow motion, then the winner with fireworks and a victory lap
of ships in the winner's own trail. A click skips to the results. It is in `scripts/hud/ending.gd`; the camera and timing are in
`update_ending` and `ending_camera` in `simulation.gd`.

## Main menu
- **Play** opens the list of online games on the lobby server. Every game shows its name, host,
  players (for example 3/6), match length and bots. Press **Join** on one, **Host game** to make
  your own, or **Practice** to play offline against bots (the old New Match page).
- **Hosting** opens the lobby. At the top are the game's settings: number of players (2–8), match
  length, whether empty seats get bots, and how strong they are. The host clicks them to change them
  and can rename the game. Below that is a seat for every player with their name, planet and
  Ready check. The host can remove players and presses **Start match** once everyone is ready.
  If the host leaves, the player who has waited longest becomes host.
  After a match, **Back to lobby** takes everyone back to the same lobby to play again.
- **Account**: your player name (click to type a new one), your player ID, and your score points. Here you
  also customize your planet, with a live preview: **Planet** (one of the eight, your name and color in a match), **Surface**
  (16 looks), **Rings** (6 kinds, 12 colors), **Moons** (up to 3, each with its own look and size) and **Trails** (7 kinds of engine
  blast, 12 colors). You start with the classic ones; achievements unlock the rest (point at a padlock to see which one). Other players see your look in the lobby and in matches. It never changes how a match plays.
  The glow around a planet always keeps its color. The lists are in `scripts/drawing/looks.gd`. It is saved on this computer.
- **Achievements** (in the Account menu): 60 of them, and each unlocks one surface, ring, moon, trail or color. The 8 secret ones and 11 easter eggs show "???"
  until you get them. Matches against bots count too, except where another player is needed. The list is `LIST` in
  `scripts/game/achievements.gd`; they are saved in `achievements.cfg` in the user folder. That file only watches the match, so it must
  never change anything in it.
- **Leaderboard** (in the Account menu): the 10 players with the most score points, and your own place.
- **Settings** has tabs: **Graphics** (quality: Low for old computers, Medium or High, fullscreen, V-Sync, frame limit, FPS counter, with a preview),
  **Audio** (master, music and effects volume), **Gameplay** (screen shake, starting hints, menu tips),
  **Controls** (click a key, then press the one you want; Reset to default puts them back), **Online** (the server address) and **Tutorial** (opens How to play; it also opens by itself the first time you start the game, and you go through all 4 pages before the menu).
- **Records** and **Quit**.

The music is a slow space tune made by code when the game starts (`scripts/audio/sound.gd`), so
there are no sound files.

## Online matches
Every computer runs the same match from the same seed, and only what players do is sent
(`scripts/game/netplay.gd`). The host collects everyone's actions into a turn, ten times a second,
and the server passes it on, so an action takes a moment before it happens.

- If a player leaves, a bot takes over their planet. If the host leaves, everyone else carries on
  alone against bots.
- Pausing doesn't stop an online match.
- **Everyone needs the same version of the game.** When you change the match rules or the messages,
  raise `VERSION` in both `server/lobby_server.gd` and `scripts/net/lobby_client.gd`. The server
  then tells players with another version to update.
- Code that runs inside a match step must be the same on every computer: use `rng` there, and
  `vrng` for anything only you see. Drawing code must never use `rng`, not even through a helper.

## Leaderboard
Only online matches that start with at least one other real player count; matches against only bots go to your Records but give no
points. Score points: 10 for each match, 100 for each win, 25 for each planet destroyed, 20 for each planet in your
best match and 5 for each satellite. The numbers are in `server/score.gd`, which the game and the server share.
The game sends your stats when it connects, and the server works out the points itself. Each place is locked with a secret key
made on your computer, so nobody else can change it. The server can't check that the stats are real, only that they are possible.

The board is kept in a Supabase database, in the project "Bumpath Project" under its own schema `aop` (it shares nothing with Bumpath). The
server reaches it with the public key through two functions, `aop_score_put` and `aop_score_top`; the table itself is closed. The points are
also worked out there, so **when you change the numbers in `server/score.gd`, change the `score` column of `aop.scores` too**.
If the database does not answer, the server uses its own copy (`leaderboard.json`, or the file in `LEADERBOARD_FILE`), which free Render
forgets when it sleeps. Set `LEADERBOARD_DB=off` when testing, so test players don't end up on the real board.

## Online lobby server (Render)
`server/lobby_server.gd` is the lobby server. It is a small Godot script that runs without a
window and keeps the list of games and who is in each one. Players connect to it with a WebSocket.

**Try it on this computer:** start the server, then in the game go to Settings, Online and press
*Use this computer (testing)*. Start a second copy of the game to join your own game.
```
godot --headless --path . --script res://server/lobby_server.gd
```
**Put it on Render** (free plan):
1. Put this project in a GitHub (or GitLab) repository.
2. On render.com choose **New > Blueprint** and pick that repository. Render reads `render.yaml`
   and builds `server/Dockerfile`, which downloads Godot 4.7.2 and runs the lobby script.
3. When it is live, copy its address (like `attack-on-planets-lobby.onrender.com`). If it is not the
   one in `DEFAULT_SERVER` in `scripts/game/config.gd`, change it there, or type it in
   Settings > Online as `wss://` followed by the address.

Free Render servers go to sleep after 15 minutes without visitors. The first player to open
Play wakes it up, which can take up to a minute; the game shows "Waking up the server".

## Controls
These are the starting keys. Every keyboard key can be changed in Settings > Controls (saved in `settings.cfg`
under `[keys]`). The arrow keys, Tab and Esc always work as well.

| Key | What it does |
|---|---|
| W / Up | Move one lane **out** (away from the sun). Costs 40 energy. |
| S / Down | Move one lane **in** (toward the sun). Costs 40 energy. |
| Hold A or D (or Left / Right) for 2 seconds | Boost **left** or **right** along your lane. Costs 50 energy. |
| B / Tab | Open or close the shop (the button in the bottom-right corner). |
| Q / E (or Left / Right) | In the shop: previous or next tab. |
| 1 2 3 4 5 | In the shop: buy item 1 to 5 of the open tab. |
| Click a planet or its edge arrow | Target that planet. |
| T | Target the next planet in range. |
| F | Start or stop firing at your target. |
| R | Repair your planet. Costs energy. Not possible while you are under fire. |
| Click a floating rock | Mine it by hand (it must be inside the dashed circle). 3 clicks break off a chunk. |
| Click your planet | Grind ore by hand (you need a Grinder Mill). 4 clicks turn one ore into energy. |
| Click a satellite or its tag (also on the round map) | Open the explore window. Its < and > buttons step through the satellites. |
| Mouse wheel / + / − | Zoom in or out. |
| Hold the middle mouse button | Move the camera around. Space goes back to your planet. |
| Esc | Pause, or close the shop. |

In the menu, Up/Down and Enter pick a button, Esc goes back. On the Practice page you pick your planet,
the number of players (2–8, also Left/Right), the match length and how strong the bots are.
Settings (fullscreen, V-Sync, FPS counter, screen shake) and your records are saved in the user folder.
A lane change always finishes: your planet flies to the next lane and snaps onto it.
You can't move to a lane if another planet blocks the way.

## Getting started
You start with little energy and no pilots or grinders. Click rocks near your planet to break off
chunks, then click your planet to turn the ore into energy. Buy a Pilot and a Grinder as
soon as you can, and they take over the work. At first they are the only two things the shop sells:
once you have bought one of each, everything else unlocks for the rest of the match.

## Materials
Rocks can also drop materials: **Metal**, **Copper**, **Crystal**, **Gold** and, from the rich rocks
left by smashed planets, **Alien Alloy**. Iron rocks drop metal and copper, ice drops crystal,
gold rocks drop gold. Most shop items cost materials as well as energy. Satellites hold a lot of them.

## Workers (aliens)
Each worker needs room in its building.
- **Pilot** (Hangar): flies a mining ship to rocks and brings ore home.
- **Grinder** (Grinder Mill): grinds ore into energy.
- **Farmer** (Farm): grows food. Every alien eats. When food runs out, workers slow down,
  and after a while they starve.
- **Engineer** (Workshop): makes cannons reload faster and repairs cheaper.
- **Explorer** (Scout Pad): searches satellites for loot and rare tech.

Workers are not drawn walking around on the planet. Instead a planet shows homes, flats, radio masts and
garden domes, and gets more of them as its crew grows (`planet_homes` in `draw_world.gd`, only for looks).

## Shop
- **Workers**: Pilot, Grinder, Farmer, Engineer, Explorer.
- **Buildings**: Hangar, Grinder Mill, Farm, Workshop, Scout Pad.
- **Defense**: Laser Cannon (each shot costs energy), Shield Generator (soaks hits, then recharges),
  Long-Range Barrels (shoot farther: 1.9k at first, +0.38k per level, 5 levels).
- **Upgrades**: Ship Engines, Crust Armor (more health), Laser Power (stronger shots),
  Rock Grabber (click rocks farther away: 1.15k at first, +0.25k per level, 4 levels).

Rocks: stone 6 energy, iron 9, ice 12, gold 26. Smashed planets leave behind rich rocks.
Rocks are drawn in one batch, and far away planets draw buildings as blocks, so zooming out stays smooth.

## Broken satellites
Hire an **Explorer** (every planet starts with a Scout Pad that has room for 2), click a satellite and
press SEND. Every satellite is Easy, Medium or Hard, picked at random when it appears; its tag shows which. Explorers have no distance limit. Flying there and back takes time too.

| Satellite | How often | Search | Energy | Materials | Rare tech |
| --- | --- | --- | --- | --- | --- |
| Easy | 45% | 0:15 | 30-60 | a little metal and copper | none |
| Medium | 35% | 0:40 | 90-150 | more, plus crystal and maybe gold | 30% |
| Hard | 20% | 1:20 | 220-350 | the most, plus gold and Alien Alloy | 80% |

The numbers are in `EXPLORE_MODES` in `config.gd`. Each satellite can be searched once, by whoever sends an
Explorer first. Bots send Explorers too. The rare tech is:
Plasma Core, Quantum Drill, Ion Thrusters, Hydroponics Kit, Nano Hull, Shield Capacitor,
Auto-Grinder or Targeting AI.

## Damage and repair
Cannons shoot straight through their own planet (and any other), so all of them can fire at a target in range.
Each hit dents the planet's surface and adds cracks. A hit can also wreck a building or kill
an alien. Shots never take energy from the planet they hit; only destroying it gives loot. When the planet's health reaches 0, it breaks apart.
If you survive, repairing fixes health and slowly smooths out the dents and cracks.

## Graphics
The space background (nebula clouds and three layers of twinkling stars), the sun (boiling surface,
sunspots, flares and corona) and every planet globe (oceans with sun glint, land in the planet's color,
mountains and snow, a polar ice cap, drifting clouds with shadows, a day and night side with city
lights, an atmosphere glow, and scorched ground with glowing lava cracks as it gets damaged) are
painted by shaders in `shaders/`. The planet shader is drawn inside the planet's dented outline,
so hits still change the planet's shape.

Aliens (with role outfits: pilot goggles and scarf, grinder hard hat and vest, farmer straw hat and
overalls, engineer welding goggles and wrench), mining and scout ships, rocks (frost, rust, gold veins)
and broken satellites are drawn in `scripts/drawing/art.gd`. Buildings get extra moving details from
`building_extras` in `draw_world.gd`: smoke, sparks, conveyor belts, sprinklers, landing lights,
charging cannon coils and shield lightning. The material icons (metal, copper, crystal, gold, alloy)
shine and sparkle.

## Testing flags
Pass these after `--`, for example `godot --path . -- --demo --fast`:
- `--demo`: bots only, so you can watch.
- `--fast`: runs at 12× speed.
- `--report`: prints a status line every game minute and quits at the end. Use it together with `--headless`.
- `--players=N`: the number of planets (2–8).
- `--play`: skip the menu.
- `--hits=N`: start your planet already damaged by N hits.
- `--zoom=Z`: set the starting camera zoom.
- `--shop`: open the shop at start.
- `--shot=FILE.png`: save a screenshot after 4 seconds, then quit.
- `--bench`: fixed seed, no V-Sync; prints a BENCH line with frame times and draw calls.
- `--quality=N`: graphics quality for this run (0 low, 1 medium, 2 high).
- `--sat`: start with the explore window open.
- `--menu=PAGE`: open a menu page (play, account, leaders, how, settings, records; `how,2` opens a how-to-play tab).

## Tweaking
All the tuning numbers (match length, lanes, orbit speed, costs, damage, food) are
constants at the top of `scripts/game/config.gd`.

## How the code is organized
```
scenes/
  main.tscn                 the game (scripts/main.gd), with the menu scene inside it
  menu/main_menu.tscn       the main menu: the sun, the planets, the pages and the tutorial clips
  hud/hud.tscn              what is on the screen during a match, in layers (labels, panels, shop, front)
  hud/shop.tscn             the shop, a part of the HUD
shaders/                    space background, sun, planet, ring and moon shaders
scripts/
  main.gd                   startup, test flags, keyboard and mouse input
  view.gd                   tiny node that asks the game to draw a layer
  entities/                 the things in space: planet, worker, ship, rock, satellite
  game/
    config.gd               tuning numbers, shop and tech lists, shared state, helpers
    effects.gd              sparks, smoke, floating text, news feed
    setup.gd                starting a match, building planets, adding/removing workers
    actions.gd              do_buy, do_lane, do_target, do_attack, do_repair, do_explore
    combat.gd               shots, dents, cracks, wrecking buildings, destroying planets
    bots.gd                 how bots decide what to buy, fight and where to move
    simulation.gd           the per-frame update: camera, planets, workers, ships
    netplay.gd              online matches: turns, players leaving, keeping everyone the same
  drawing/
    draw_helpers.gd         small shared drawing functions and material icons
    art.gd                  detailed drawings: aliens, ships, rocks, satellites, small icons
    prim.gd                 circles and polygons that are cheap to redraw every frame (use these, not draw_circle)
    looks.gd                the surfaces, rings, moons and trails you can pick
    planet_extras.gd        draws the rings and moons around a planet
    low_paint.gd            Low quality: paints the planets, sun and sky once, then only shows the pictures
    draw_world.gd           stars, sun, planets, buildings, aliens, ships, rocks, satellites
  hud/                      the screen during a match (it reaches the match through `game`)
    hud.gd                  stats, minimap, lane and target panels, explore window, pause, results
    ending.gd               the end of a match: the victory film and the results
    shop.gd                 the shop button and panel, and what its buttons and keys do
    hud_view.gd             tiny node that draws one layer of the HUD
  menu/                     the main menu (it only reaches the match through `game`)
    menu_scene.gd           the space scene, main buttons, practice match, how to play, records
    menu_pages.gd           server list, lobby, account, leaderboard and settings pages
    planet_pics.gd          the small planet pictures on the menu pages
    main_menu.gd            what the menu's buttons and keys do
    menu_view.gd            tiny node that asks the menu to draw a layer
  net/lobby_client.gd       talks to the lobby server
  audio/sound.gd            music and button sounds, made by code
server/
  lobby_server.gd           the online lobby server (runs on Render)
  leaderboard.gd            the top players, saved in the database
  score.gd                  how score points are worked out
  Dockerfile                how Render builds it (see also render.yaml)
```
The game scripts are layers: each one `extends` the one before it, in the order
config → effects → setup → actions → combat → bots → simulation → netplay → draw_helpers →
draw_world → main. The menu has its own short chain (menu_scene → menu_pages → main_menu), and the HUD and the shop stand on their own. A file can use anything from the files before
it, so if you add a function that an earlier file needs, put it in that earlier file
(or in `config.gd`).
