# Euphoria DOOM

**Can Euphoria run DOOM? Yes.** This is a DOOM engine written in [Euphoria 4.1](https://openeuphoria.org)
(about 6,000 lines, no C except the SDL2 library it loads at runtime). It doesn't imitate Doom with
look-alike art: it reads an original **IWAD** (`doom1.wad`, `doom.wad`, `doom2.wad`, Freedoom) and draws
the real maps, textures, sprites, palettes and sounds the way the 1993 renderer did. It also plays
**Heretic** (see below).

Note the freedoom wads aren't included, they're ove 25 Mb which exceeds Githubs uplad limit - they are freely available elsewhere.

## Run it

```sh
# 1. Install OpenEuphoria 4.1 (https://github.com/OpenEuphoria/euphoria/releases) and SDL2
#    (Debian/Ubuntu: apt install libsdl2-2.0-0   macOS: brew install sdl2   Windows: SDL2.dll next to the game)
# 2. Play (interpreted - already ~55 fps of rendering, Doom itself is capped at 35):
eui doom.ex                       # uses doom1.wad from this folder
eui doom.ex -iwad doom2.wad -warp 7
eui doom.ex -warp 1 3 -skill 4
eui doom.ex -iwad doom.wad -file mymod.wad    # custom WADs on top of an IWAD

# Optional: translate to C for a native binary (~80 fps)
./build.sh && ./eudoom
```

**Launcher:** `eui launcher.ex` opens a DOS-style menu that finds the WADs next to the game (and in a
`wads` folder), and lets you pick the game, add-on WADs (in load order), skill, starting map, fullscreen
or window, and sound. It then runs `doom.exe`, the compiled `eudoom` or `eui doom.ex`, whichever you
choose, and comes back to the menu when you quit. It shows the exact command line it will use and
remembers your choices in `launcher.cfg`. Keys: arrows (or W/S/A/D), Enter, Space, Esc. If your console's arrow keys aren't recognised, press K and then each arrow once; the launcher learns them and keeps them in `launcher.keys`. `eubind launcher.ex` makes a
`launcher.exe` too. Hexen IWADs are listed but marked as not playable.

Options: `-iwad FILE`, `-file PWAD...`, `-warp E M` (or `-warp N` for Doom II, skips the title), `-skill 1-5`, `-nosound`, `-nomusic`, `-god`, `-fullscreen`, `-window`, `-debug`, `-softrender`.

Every way of starting it gets the same options: `eui doom.ex ...`, plain `doom.ex ...` through a file
association or a `#!` line, full paths to either, the compiled `eudoom ...`, or a bound executable
(`eubind doom.ex` makes a single `doom.exe`, under any name). A bound executable runs at interpreter speed and
contains a copy of the source, so bind it again after updating the `.e` files. `euc` (see `build.sh`)
gives the faster native build.

On Windows, if `doom.ex -iwad doom2.wad` still ignores everything after `doom.ex`, the `.ex` file association
isn't passing arguments on. Fix it once from an administrator prompt (use your own eui.exe path):

```
ftype EuphoriaFile="C:\euphoria\bin\eui.exe" "%1" %*
```

(`assoc .ex` shows the file type's name if it isn't `EuphoriaFile`.)

## If it crashes or won't start

```sh
eui doom.ex -debug                 # trace every start-up step and the first frames
eui doom.ex -debug -nosound        # also skip SDL's audio subsystem
eui doom.ex -debug -softrender     # also use SDL's software renderer instead of the GPU
```

With `-debug` (or the environment variable `EUDOOM_DEBUG=1`) every step is printed and appended to
`eudoom_debug.log` in the current folder. The file is closed after each line, so it survives a hard
crash inside a DLL, where Euphoria can't write `ex.err`. The last line of the log is the last step that
finished. The log also says which SDL2 library was found (it tries `SDL2.dll` next to `doom.ex` first),
whether your Euphoria is 32- or 64-bit, and SDL's own error text whenever a call fails.

On Windows, put the `SDL2.dll` that matches your Euphoria next to `doom.ex`: the 32-bit DLL for 32-bit
Euphoria, the 64-bit DLL for 64-bit Euphoria. A mismatched DLL won't load.

## Controls

| Action | Keys |
|---|---|
| Move / turn | Arrow keys, or WASD + mouse |
| Look up / down | Mouse (mouse look on), or PgUp / PgDn; End re-centres |
| Fullscreen | Alt+Enter |
| Run | Shift |
| Strafe | A / D, `,` `.`, or Alt + arrows |
| Fire | Ctrl or left mouse |
| Use (doors, switches) | Space, E, Enter or right mouse |
| Weapons | 1-7 (1 toggles fist / chainsaw) |
| Automap | Tab |
| Menu | Esc (arrows, Enter, Backspace to go back, letter hotkeys) |
| Help / Save / Load / Sound volume | F1 / F2 / F3 / F4 |
| Detail / Quicksave / End game / Messages | F5 / F6 / F7 / F8 |
| Quickload / Quit / Gamma | F9 / F10 / F11 |
| Screen size | `-` / `=` |
| Pause | Pause |

The classic cheats work: `iddqd`, `idkfa`, `idfa`, `idclip`, `iddt`.

## Full games and custom WADs

Choose the game with `-iwad doom2.wad`. A WAD named on its own (`eui doom.ex doom2.wad`), or given with
`-file`, is also recognised as the game if its header says IWAD. Without any of these, the first of
doom1.wad, doom.wad, doomu.wad, doom2.wad, freedoom1.wad, freedoom2.wad, heretic.wad, heretic1.wad and blasphem.wad found next to `doom.ex` is
used. The first line printed at start-up says which IWAD and game are running.

**IWADs:** shareware `doom1.wad`, registered `doom.wad`, Ultimate Doom `doomu.wad` (episode 4), `doom2.wad`,
`plutonia.wad` and `tnt.wad`, plus the free Freedoom Phase 1 and Phase 2. The episode menu offers every
episode the WAD contains, and Doom II-format WADs skip straight to the skill menu.

Monsters and weapons cover the whole of Doom and Doom II:

- **Doom:** the Cyberdemon and Spider Mastermind (splash-immune, full-volume sounds), and the boss-death
  triggers for E1M8, E2M8, E3M8, E4M6 and E4M8.
- **Doom II:** chaingunner, Wolfenstein SS, Hell Knight, Revenant (punch and homing rockets with smoke
  trails), Mancubus (spread fireballs), Arachnotron (plasma), Pain Elemental (spits lost souls),
  Arch-vile (raises corpses; its fire attack throws you upward), Commander Keen (opens door 666), and the
  Icon of Sin (spawn cubes that teleport in random monsters; killing the brain ends the game). Also the
  MAP07 Mancubus and Arachnotron triggers.
- **Items:** the super shotgun (key 3 toggles shotguns), the megasphere, and Doom II's decorations.
- **Map specials:** crushing ceilings, ceiling lowers and raises, perpetual lifts, timed doors (sector
  types 10 and 14), donuts, raise-to-texture and crushing floors, turbo stairs, light strobes, and
  monster teleporters (including the monster-only lines 125 and 126); monsters also trigger the walk-over
  lines Doom lets them use.
- **Finales:** end-of-episode text, then the episode's end picture (including the bunny scroll and THE END
  animation), and Doom II's text screens between chapters.

**Custom WADs (PWADs):** `-file a.wad b.wad ...` loads any number of them, later ones overriding earlier
ones, like Doom. As in modern ports, the merging needs no DeuTex tricks:

- New or replaced maps, music, menus, graphics and sounds all work.
- Sprites and flats merge from `S_START`/`SS_START` and `F_START`/`FF_START` blocks.
- Every WAD's `TEXTURE1`/`TEXTURE2` is read with its own `PNAMES`.
- Music may be MUS or **MIDI**; MIDI files are played on the same OPL synthesizer with Doom's
  instrument bank.

What isn't supported: Boom/MBF extended line types and sectors, DeHackEd patches, ZDoom/UDMF-format maps,
and maps without vanilla node data. Those maps load, but their extended specials do nothing. Plain
"vanilla" or "limit-removing" PWADs (the large majority on idgames) work.

## Heretic

Give it a Heretic IWAD and it plays Heretic instead:

```sh
eui doom.ex -iwad heretic.wad          # registered Heretic, or Shadow of the Serpent Riders (5 episodes)
eui doom.ex -iwad heretic1.wad         # the shareware episode
eui doom.ex -iwad blasphem.wad         # Blasphemer, the free (BSD-licensed) Heretic replacement
```

`blasphem.wad` is included so you can try Heretic mode straight away. It's Blasphemer 0.1.8, built from
the project's sources (github.com/Blasphemer/blasphemer), and its licence is in `BLASPHEMER-LICENSE.md`.
Blasphemer is unfinished and has its own maps and art, so Heretic itself looks and plays closer to the
original than Blasphemer does.

![Heretic mode, running Blasphemer's E1M1](screenshot_heretic.png)

The game is recognised from the IWAD (it has `M_HTIC`/`BARBACK`), and the start-up line says so. Heretic
mode switches over the whole game, not just the art:

- **Screens and menus:** the raw 320x200 title, credit, help and ending pictures; Heretic's menus in its
  big font with the spinning skulls, gem selector and sliders; its episode and skill names; the small
  `FONTA` font for messages.
- **Status bar:** the stone bar with health, armor, ammo and its icon, the three key gems, the
  selected artifact and its count, and the life chain whose gem slides along as your health changes.
  Using the inventory keys brings up the inventory bar for a few seconds.
- **Weapons:** staff, gauntlets of the necromancer, elven wand, ethereal crossbow (three bolts), dragon
  claw, hellstaff, phoenix rod (splash damage and recoil) and firemace (bouncing spheres), with six kinds of
  ammo and the bag of holding. The Tome of Power makes them stronger for 40 seconds (more bolts, more
  damage, life-draining gauntlets).
- **Monsters:** gargoyles (dive at you) and their fireball-throwing leaders, golems and nitrogolems
  (homing skulls) and their ghosts, sabreclaws, undead warriors and their ghosts (axes), disciples of
  D'Sparil, weredragons, ophidians, the iron lich, the maulotaur (charges, fireball fans, floor fire), and
  D'Sparil on his serpent, then on foot, teleporting and summoning disciples. Ghosts are drawn
  translucent through Heretic's `TINTTAB`. The episode bosses kill every other monster and lower tag 666,
  as in Heretic.
- **Inventory:** quartz flask, mystic urn, shadowsphere, ring of invincibility, tome of power, torch,
  time bomb of the ancients, morph ovum (turns monsters into chickens for 20 seconds), wings of wrath
  (flight) and chaos device (back to the start).
- **Maps:** Heretic's door, stair and exit lines (including the secret exit line 105), scrolling walls,
  flowing water and lava that push you along, wind, ice, lava and sludge damage, secret messages, pods
  and pod generators, key statues, the five episodes' map names, secret-level returns, skies, music
  (`MUS_` lumps), the intermission and the episode endings (including the scrolling one for episode 3).

Extra keys in Heretic:

| Action | Keys |
|---|---|
| Previous / next artifact | `[` / `]` |
| Use artifact | Enter |
| Fly up / down (with wings) | Home or Q / Insert or Z |
| Use (doors, switches) | Space, E or right mouse |

Heretic's cheats work too: `quicken` (god mode), `rambo` (weapons and ammo), `skel` (keys), `kitty`
(no clipping), `ravmap` (map), `ponce` (health), and `gimmeall` (16 of every artifact, ours).

Save games go in their own folder per IWAD as before. What's simplified: the powered-up weapons are
stronger versions of the normal ones rather than Heretic's different projectiles, the lich's whirlwind is
left out, the volcano doesn't erupt, and the player can't be turned into a chicken.

Hexen is a different map format (with scripts and hubs) and isn't supported.

## ZDoom-style extras

**Options → More options...** has text-menu toggles, saved in `eudoom.cfg`:

- **Fullscreen**: uses the desktop resolution and keeps Doom's 4:3 picture, with black bars on wide screens.
  Alt+Enter also toggles it, and `-fullscreen` / `-window` override the saved setting.
- **Mouse look** (on by default): look up and down with the mouse or PgUp/PgDn. It's done by y-shearing
  (moving the horizon), as in Heretic and software ZDoom, so the picture stays pixel-accurate; the limit
  is about 31 degrees each way. Shots go from eye height along your view, so they land on the crosshair
  and can hit floors and ceilings; rockets and plasma follow the same pitch. With mouse look off you get
  classic Doom: no pitch, and vertical autoaim.
- **Invert mouse**, **Crosshair**, **Always run** (Shift then walks).
- **Autoaim**: with mouse look on, a shot that passes just above or below a monster still hits it
  (about 6 degrees of help, like ZDoom's autoaim).

## What's implemented

- **WAD loader**: directory, PLAYPAL (all 14 palettes, including damage, pickup and radiation-suit tints), COLORMAP,
  PNAMES/TEXTURE1/2 composite textures, flats, sprite rotations and mirroring, the STCFN font, DMX sounds.
- **Renderer**, the same design as Doom's: BSP traversal front to back, per-column clipping, upper/lower/middle
  textures with pegging flags and offsets, perspective-correct floors and ceilings, the mirrored sky
  with Doom's sky hack, Doom's exact light-diminishing tables and fake contrast, rotated sprites,
  fullbright frames, Spectre fuzz, transparent middle textures, animated flats and walls, 320x200 output
  shown at 4:3.
- **Game**: Doom movement physics (thrust, friction, momentum, step-up and view bob), collision, gravity
  and falling, sector damage (nukage), secrets, the player weapons (fist, chainsaw, pistol, shotgun, chaingun,
  rocket launcher, plasma, BFG) with refire, flashes and autoaim, the monsters (zombieman, shotgun guy, imp,
  demon, spectre, lost soul, cacodemon, baron) with Doom's chase/attack/pain logic, sound propagation
  through sectors, infighting, missiles, exploding barrels with splash damage, all the pickups, keys and
  powerups.
- **World specials**: manual, tagged, keyed and blazing doors, lifts, floor movers, stairs, switches
  (button textures and their timers), walk-over and gun triggers, teleporters, light effects
  (flicker, strobe, glow), exits and secret exits.
- **UI**: TITLEPIC, a status bar with Doomguy's face reacting to damage and pickups, pickup messages,
  automap, intermission (WIMAP, level names, kills/items/secrets, time and par), death and restart,
  episode end.
- **Music**: a MUS score player and an FM synthesizer modelled on the OPL2 (AdLib / Sound Blaster) chip, the
  way DOS Doom played its soundtrack. It uses the WAD's own GENMIDI instrument patches: 9 voices, 2
  operators each with phase modulation, the four OPL2 waveforms, feedback, additive or FM connection,
  ADSR envelopes with key scaling, double-voice instruments, pitch bend, DMX's volume curve, and the
  percussion bank. Every level has its own track (D_E1M1 "At Doom's Gate" and the rest), plus D_INTRO on
  the title screen, D_INTER at the intermission and D_VICTOR at the end of an episode. Doom II and
  Freedoom music work too.
- **Sound**: an 8-channel mixer plays the WAD's sound effects with the music, at 22050 Hz 16-bit through SDL2.
- **Menus**: Doom's menu system, drawn with the WAD's own graphics. It has the blinking skull cursor; New Game,
  then episode, then skill (with the Nightmare confirmation); Options (end game, messages on/off, graphic
  detail, screen-size and mouse-sensitivity sliders, sound volume); Sound Volume (effects and music
  sliders); Load and Save with 6 named slots; Read This! (the HELP pages); and Quit with confirmation and
  a quit sound. Each action plays the same menu sound as in Doom. The F-keys, Pause (with M_PAUSE) and
  gamma correction work, and settings are kept in `eudoom.cfg`.
- **Screen**: all nine screen sizes, from the smallest window with Doom's textured border up to full screen
  without the status bar. High and low detail, the screen-melt wipe between screens, and the title attract
  loop (TITLEPIC with its music, CREDIT, HELP).

## Headless mode (no window)

```sh
eui doom.ex -script demo/e1m1_autoplay.txt -frames out/ -wav out.wav   # one PPM per tic + audio
eui doom.ex -script moves.txt -shot final.ppm
eui doom.ex -script demo/e1m1_autoplay.txt -bench 200                  # render benchmark
```

Script lines are raw tics (`tics forward side turn fire use weapon`) or autopilot commands
(`goto X Y`, `fight N`, `use`, `wait N`, `face DEG`, `weapon N`, `key CHEAT`, `setpos X Y DEG`).
`demo/e1m1_autoplay.txt` plays through E1M1 to the exit: it opens the doors, rides the lift and
shoots what it meets. `demo/full_experience.txt` starts at the title screen and goes through the menus first
(`press KEY...` and `type TEXT` simulate key presses).

## Differences from vanilla Doom

- The FM synthesizer is a model of the OPL2, not a cycle-exact emulation, so the instrument sounds are
  close to the originals but not bit-identical. There's no OPL tremolo or vibrato.
- No multiplayer. Nightmare's respawning, fast monsters aren't implemented; Nightmare only doubles ammo.
- The Icon of Sin uses a simpler spawn-cube flight than the original, and the BFG fires a big plasma
  ball without the tracer spray.
- Save files are this engine's own format, not vanilla Doom saves. Each IWAD + PWAD combination has its own six
  slots, in `saves/<set>/` next to the program, e.g. `saves/doom2/` or `saves/doom2+mymod/`.
- Text written by id that Doom keeps in its executable (episode-end stories, quit jokes) isn't copied;
  those screens use new wording.
- The physics and AI follow Doom's rules but use floating point, not Doom's fixed-point maths and RNG
  table, so original `.lmp` demos won't play back in sync.
- Crushing ceilings, perpetual lifts and some Doom II monsters (Arch-vile, Revenant and others) aren't
  implemented.

## Files

`wad.e` WAD reader · `gfx.e` graphics resources · `level.e` map loading · `render.e` BSP renderer ·
`launcher.ex` the front-end menu · `defs.e` thing/weapon tables · `hdefs.e` Heretic's tables · `game.e` game simulation, HUD, automap and intermission · `sound.e` mixer ·
`music.e` MUS player and OPL2 FM synthesizer · `menu.e` menus, settings, save/load ·
`sdl2.e` SDL2 bindings through Euphoria's FFI · `debug.e` start-up trace · `doom.ex` main program, wipe, input.

`doom1.wad` is the DOOM shareware IWAD, © id Software, which id allows to be redistributed unmodified.
