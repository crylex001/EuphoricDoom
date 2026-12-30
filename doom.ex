-- doom.ex : Euphoria DOOM -- a DOOM engine written in Euphoria 4.1
--
--   eui doom.ex [-iwad doom1.wad] [-file pwad1.wad ...] [-warp E M] [-skill 1-5] [-nosound] [-nomusic]
--   headless: eui doom.ex -script moves.txt [-frames outdir] [-wav out.wav] [-shot final.ppm]
--
include std/io.e
include std/get.e
include std/text.e
include std/filesys.e
include std/rand.e
include std/math.e
include std/os.e
include std/convert.e
include debug.e
include wad.e
include gfx.e
include level.e
include render.e
include music.e
include sound.e
include game.e
include menu.e
include sdl2.e

-- Euphoria normally gives {interpreter, script, arguments...}, but depending on how the program is
-- started (eui doom.ex, a Windows file association, a shell #! line, the compiled eudoom) the first
-- entries can differ. So drop every leading entry that is the interpreter or this program, and
-- treat the rest as arguments.
function base_name(sequence a)
    sequence b = lower(a)
    for i = length(b) to 1 by -1 do
        if b[i] = '/' or b[i] = '\\' then return b[i+1..$] end if
    end for
    return b
end function

-- bump this with every release so it's obvious which copy (e.g. an old bound .exe) is running
constant EUDOOM_VERSION = "1.8.1 (2026-12-11, teleporter fix)"

sequence raw_args = command_line()

-- the interpreter, this script, or this program under whatever name it was bound / compiled / renamed to
function is_launcher(sequence a)
    sequence b = base_name(a)
    if find(b, {"eui", "eui.exe", "euiw", "euiw.exe", "exu", "exw", "exwc", "ex.exe", "eudoom", "eudoom.exe",
                 "doom.ex", "doom.exw", "doom", "doom.exe"}) then return 1 end if
    -- a bound or compiled program reports its own name in the first two slots
    if length(raw_args) >= 1 and equal(b, base_name(raw_args[1])) then return 1 end if
    if length(raw_args) >= 2 and equal(b, base_name(raw_args[2])) and not equal(b, "") then
        integer dot = find('.', b)
        if dot = 0 or not equal(b[dot..$], ".wad") then return 1 end if
    end if
    return 0
end function

sequence args = raw_args[1..2]
integer first_arg = 1
while first_arg <= length(raw_args) and is_launcher(raw_args[first_arg]) do first_arg += 1 end while
args &= raw_args[first_arg..$]
sequence pwads = {}
sequence wadfile = "", scriptfile = "", framedir = "", shotfile = "", wavfile = ""
integer warp_e = 1, warp_m = 1, every = 1, dosound = 1, domusic = 1, god = 0, warped = 0, bench = 0, softrender = 0, force_fs = -1
integer headless = 0, wavfh = -1, wavbytes = 0, tic_count = 0, frame_count = 0
sequence lastfb = repeat(0, 64000)

function num(sequence s)
    sequence v = value(s)
    if v[1] = GET_SUCCESS and atom(v[2]) then return v[2] end if
    return 0
end function

integer ai = 3
while ai <= length(args) do
    sequence a = lower(args[ai])
    if equal(a, "-iwad") and ai < length(args) then
        ai += 1  wadfile = args[ai]
    elsif equal(a, "-file") then
        -- every argument up to the next option is a PWAD
        while ai < length(args) and args[ai+1][1] != '-' do
            ai += 1
            pwads = append(pwads, args[ai])
        end while
    elsif equal(a, "-warp") and ai < length(args) then
        ai += 1  warp_e = num(args[ai])  warped = 1
        if ai < length(args) and num(args[ai+1]) > 0 then ai += 1  warp_m = num(args[ai]) else warp_m = warp_e  warp_e = 1 end if
    elsif equal(a, "-skill") and ai < length(args) then
        ai += 1  skill = num(args[ai])
    elsif equal(a, "-script") and ai < length(args) then
        ai += 1  scriptfile = args[ai]
    elsif equal(a, "-frames") and ai < length(args) then
        ai += 1  framedir = args[ai]
    elsif equal(a, "-every") and ai < length(args) then
        ai += 1  every = num(args[ai])
    elsif equal(a, "-shot") and ai < length(args) then
        ai += 1  shotfile = args[ai]
    elsif equal(a, "-wav") and ai < length(args) then
        ai += 1  wavfile = args[ai]
    elsif equal(a, "-bench") and ai < length(args) then
        ai += 1  bench = num(args[ai])
    elsif equal(a, "-nosound") then
        dosound = 0
    elsif equal(a, "-fullscreen") then
        force_fs = 1
    elsif equal(a, "-window") then
        force_fs = 0
    elsif equal(a, "-softrender") then
        softrender = 1
    elsif equal(a, "-nomusic") then
        domusic = 0
    elsif equal(a, "-god") then
        god = 1
    elsif length(a) > 4 and equal(a[$-3..$], ".wad") then
        -- a WAD named without -iwad / -file: sorted out below by its header
        pwads = append(pwads, args[ai])
    end if
    ai += 1
end while

-- "IWAD" or "PWAD" from a file's header ("" if unreadable)
function wad_magic(sequence fname)
    integer fh = open(fname, "rb")
    if fh = -1 then return "" end if
    sequence m = ""
    for i = 1 to 4 do
        integer c = getc(fh)
        if c = -1 then exit end if
        m &= c
    end for
    close(fh)
    return m
end function

-- an IWAD given with -file (or bare) is the game to play, not a mod
if length(wadfile) = 0 then
    for i = 1 to length(pwads) do
        if equal(wad_magic(pwads[i]), "IWAD") then
            wadfile = pwads[i]
            pwads = pwads[1..i-1] & pwads[i+1..$]
            exit
        end if
    end for
end if
for i = 1 to length(pwads) do
    if length(wad_magic(pwads[i])) = 0 then
        puts(2, "Cannot open WAD file: " & pwads[i] & "\n")
        abort(1)
    end if
end for
headless = length(scriptfile) or length(shotfile) or bench

-- find a WAD
if length(wadfile) = 0 then
    sequence here = program_dir()
    sequence cands = {"doom1.wad", "doom.wad", "doomu.wad", "doom2.wad", "freedoom1.wad", "freedoom2.wad", "heretic.wad", "heretic1.wad", "blasphem.wad"}
    for i = 1 to length(cands) do
        if file_exists(cands[i]) then wadfile = cands[i] exit end if
        if file_exists(here & SLASH & cands[i]) then wadfile = here & SLASH & cands[i] exit end if
    end for
end if
if length(wadfile) and length(wad_magic(wadfile)) = 0 then
    puts(2, "Cannot open IWAD: " & wadfile & "\n")
    abort(1)
end if
if length(wadfile) = 0 then
    puts(2, "No IWAD found. Put doom1.wad (shareware) next to doom.ex or use -iwad <file>.\n")
    abort(1)
end if

dbg("WAD: opening " & wadfile)
wad_open(wadfile)
for i = 1 to length(pwads) do
    dbg("WAD: adding " & pwads[i])
    if not wad_add(pwads[i]) then
        puts(2, "Cannot read WAD file: " & pwads[i] & "\n")
        abort(1)
    end if
    printf(1, " adding %s\n", {pwads[i]})
end for
dbg(sprintf("WAD: %d lumps", length(lump_name)))
load_palettes()
dbg("loaded PLAYPAL/COLORMAP")
load_textures()
dbg(sprintf("loaded %d textures", length(tex_name)))
load_flats()
setup_anims()
dbg(sprintf("loaded %d flats", length(flat_name)))
load_sprites()
load_font()
dbg("loaded sprites and font")
music_init()
dbg(sprintf("music initialised (GENMIDI found: %d)", music_available))
-- decide the game from the IWAD alone, so a PWAD can't change it
integer iw_e1 = 0, iw_e2 = 0, iw_e3 = 0, iw_e4 = 0, iw_e5 = 0, iw_map01 = 0, iw_htic = 0
for i = 1 to length(lump_name) do
    if lump_file[i] != 1 then exit end if
    sequence nm = lump_name[i]
    if equal(nm, "E1M1") then iw_e1 = 1
    elsif equal(nm, "E2M1") then iw_e2 = 1
    elsif equal(nm, "E3M1") then iw_e3 = 1
    elsif equal(nm, "E4M1") then iw_e4 = 1
    elsif equal(nm, "E5M1") then iw_e5 = 1
    elsif equal(nm, "MAP01") then iw_map01 = 1
    elsif equal(nm, "M_HTIC") or equal(nm, "BARBACK") then iw_htic = 1 end if
end for
sequence gamename
if iw_htic and iw_e1 then
    -- Heretic (or Blasphemer, its free replacement)
    game_use_heretic()
    snd_heretic = 1
    SBTOP = 158
    translucent_fuzz = 1
    load_tinttab()
    border_lumps = {"BORDT", "BORDB", "BORDL", "BORDR", "BORDTL", "BORDTR", "BORDBL", "BORDBR", 4}
    set_view_size(screenblocks, detail_low)
    sequence hname = "Heretic"
    if lump_find("BLASPHEM") then hname = "Blasphemer (free Heretic)" end if
    if iw_e5 then
        gamename = hname & " (5 episodes)"
    elsif iw_e2 then
        gamename = hname & " (3 episodes)"
    else
        gamename = hname & " shareware (episode 1)"
    end if
elsif iw_map01 and not iw_e1 then
    commercial = 1
    if not warped then warp_m = 1 end if
    gamename = "DOOM II-format (MAPxx)"
elsif iw_e4 then
    gamename = "Ultimate DOOM (4 episodes)"
elsif iw_e3 then
    gamename = "DOOM registered (3 episodes)"
else
    gamename = "DOOM shareware (episode 1)"
end if
printf(1, "Euphoria DOOM %s -- running %s\n", {EUDOOM_VERSION, raw_args[2]})
printf(1, "IWAD: %s -- %s\n", {wadfile, gamename})
dbg("game: " & gamename)
if skill < 1 or skill > 5 then skill = 3 end if
menu_init()
dbg("menus initialised")
-- one set of save slots per IWAD + PWAD combination
-- the folder this program lives in, even when it was started by bare name through PATH
function program_dir()
    sequence p = raw_args[2]
    if length(dirname(p)) then return dirname(canonical_path(p)) end if
    if file_exists(p) then return current_dir() end if
    object path = getenv("PATH")
    if atom(path) then return current_dir() end if
    integer sep = ':'
    ifdef WINDOWS then
        sep = ';'
    end ifdef
    sequence dir = ""
    path &= sep
    for i = 1 to length(path) do
        if path[i] = sep then
            if length(dir) then
                sequence cand = dir & SLASH & p
                if file_exists(cand) or file_exists(cand & ".exe") then return dir end if
            end if
            dir = ""
        else
            dir &= path[i]
        end if
    end for
    return current_dir()
end function

sequence progdir = program_dir()
sequence savewarn = set_save_dir(progdir, wad_names)
if length(savewarn) then
    puts(2, "Warning: " & savewarn & "\n")
    dbg("save folder warning: " & savewarn)
end if
printf(1, "Saves: %s\n", {save_dir})
dbg("save games in " & save_dir)
if headless then
    set_view_size(10, 0)
    freeaim = 0            -- scripted runs (autopilot demos) use classic Doom aiming
else
    load_config()
end if
if force_fs != -1 then want_fullscreen = force_fs end if
dbg(sprintf("config: screenblocks=%d detail=%d sfx=%d music=%d", {screenblocks, detail_low, sfx_volume, mus_volume}))
if not domusic then mus_volume = 0 end if

------------------------------------------------------------------ output helpers
procedure write_ppm(sequence fname)
    integer fh = open(fname, "wb")
    if fh = -1 then return end if
    puts(fh, "P6\n320 200\n255\n")
    sequence pal = gamma_palette(palettes[current_palette()])
    sequence out = repeat(0, 192000)
    for i = 1 to 64000 do
        integer c = pal[fb[i]+1]
        out[i*3-2] = floor(c/65536)
        out[i*3-1] = and_bits(floor(c/256), 255)
        out[i*3] = and_bits(c, 255)
    end for
    puts(fh, out)
    close(fh)
end procedure

procedure wav_tic()
    if wavfh != -1 then
        sequence s = and_bits(sound_mix(630), #FFFF)
        sequence b = repeat(0, 1260)
        for i = 1 to 630 do
            b[i*2-1] = and_bits(s[i], 255)
            b[i*2] = floor(s[i]/256)
        end for
        puts(wavfh, b)
        wavbytes += 1260
    end if
end procedure

procedure pump_audio()
    if snd_enabled then
        while sdl_audio_queued() < 4000 do sdl_audio_queue(sound_mix(630)) end while
    end if
end procedure

-- show the current framebuffer
procedure present()
    if headless then
        if length(framedir) then
            frame_count += 1
            write_ppm(sprintf("%s/f%05d.ppm", {framedir, frame_count}))
        end if
    else
        sdl_present(fb, gamma_palette(palettes[current_palette()]))
    end if
end procedure

procedure draw_frame()
    game_render()
    menu_draw()
end procedure

-- Doom's screen melt (f_wipe.c): columns of the old screen slide down revealing the new one
procedure run_wipe(sequence oldfb)
    sequence newfb = fb
    sequence ys = repeat(0, 160)
    ys[1] = -remainder(rand(256) - 1, 16)
    for i = 2 to 160 do
        integer r = remainder(rand(256) - 1, 3) - 1
        ys[i] = ys[i-1] + r
        if ys[i] > 0 then ys[i] = 0 elsif ys[i] = -16 then ys[i] = -15 end if
    end for
    atom t0 = 0
    if not headless then t0 = sdl_ticks() end if
    integer done = 0, tics = 0
    while not done do
        -- advance one tic
        if headless then
            wav_tic()
        else
            while floor((sdl_ticks() - t0)*TICRATE/1000) <= tics do
                pump_audio()
                sdl_delay(1)
            end while
            sequence ev = sdl_poll()
            if ev[1] then quit_requested = 1 exit end if
        end if
        tics += 1
        done = 1
        for i = 1 to 160 do
            if ys[i] < 0 then
                ys[i] += 1
                done = 0
            elsif ys[i] < 200 then
                integer dy = 8
                if ys[i] < 16 then dy = ys[i] + 1 end if
                if ys[i] + dy >= 200 then dy = 200 - ys[i] end if
                ys[i] += dy
                done = 0
            end if
        end for
        for i = 1 to 160 do
            integer y0 = ys[i]
            if y0 < 0 then y0 = 0 end if
            for x = (i-1)*2 to (i-1)*2 + 1 do
                for y = 0 to 199 do
                    integer p = y*320 + x + 1
                    if y < y0 then fb[p] = newfb[p] else fb[p] = oldfb[p - y0*320] end if
                end for
            end for
        end for
        present()
        if not headless then pump_audio() end if
    end while
    fb = newfb
end procedure

-- render + present one frame, melting if the game asked for a screen wipe
procedure frame_out()
    draw_frame()
    if wipe_request then
        wipe_request = 0
        run_wipe(lastfb)
    else
        present()
    end if
    lastfb = fb
end procedure

------------------------------------------------------------------ keys
function key_char(integer sc)
    if sc >= 4 and sc <= 29 then return 'a' + sc - 4 end if
    if sc >= 30 and sc <= 38 then return '1' + sc - 30 end if
    if sc = 39 then return '0' end if
    if sc = 44 then return ' ' end if
    if sc = 45 then return '-' end if
    if sc = 46 then return '=' end if
    if sc = 54 then return ',' end if
    if sc = 55 then return '.' end if
    return 0
end function

integer pending_slot = 0

procedure handle_key(integer sc, integer rep)
    integer ch = key_char(sc)
    if quit_requested then return end if
    if menu_key(sc, ch) then return end if
    if rep then return end if
    integer fkey = (sc >= SC_F1 and sc <= SC_F12)
    if gamestate != GS_LEVEL and not fkey then
        -- any other key on the title / attract screens brings up the menu
        if gamestate = GS_TITLE or sc = SC_ESCAPE then menu_open() end if
        return
    end if
    switch sc do
        case SC_ESCAPE then menu_open()
        case 58 then menu_help()
        case 59 then menu_savegame()
        case 60 then menu_loadgame()
        case 61 then menu_soundvol()
        case 62 then toggle_detail()
        case 63 then menu_quicksave()
        case 64 then menu_endgame()
        case 65 then toggle_messages()
        case 66 then menu_quickload()
        case 67 then menu_quit()
        case 68 then cycle_gamma()
        case SC_PAUSE then
            paused = not paused
            music_paused = paused
        case 45, 86 then if not automap then change_screen_size(-1) end if
        case 46, 87 then if not automap then change_screen_size(1) end if
        case SC_TAB then game_key(9)
        case 47 then inv_next(-1)       -- [  previous artifact (Heretic)
        case 48 then inv_next(1)        -- ]  next artifact
        case 40, 88 then inv_use()      -- Enter  use artifact
        case else
            if sc >= SC_1 and sc <= SC_1 + 7 then pending_slot = sc - SC_1 + 1 end if
            if ch >= 'a' and ch <= 'z' then game_key(ch) end if
    end switch
end procedure

function game_running()
    return gamestate = GS_TITLE or not (menu_active or paused)
end function

------------------------------------------------------------------ headless mode
procedure htic(sequence cmd)
    if game_running() then game_tic(cmd) end if
    menu_tic()
    wav_tic()
    tic_count += 1
    if length(framedir) and remainder(tic_count, every) = 0 then
        frame_out()
    elsif wipe_request then
        wipe_request = 0
    end if
end procedure

-- turn toward an angle at Doom's fast keyboard turn rate; returns turn amount
function steer(atom want)
    atom d = angle_diff(want, pl_ang)
    atom maxt = 1280*2*PI/65536
    if d > maxt then d = maxt elsif d < -maxt then d = -maxt end if
    return d
end function

constant KEYNAMES = {{"up", 82}, {"down", 81}, {"left", 80}, {"right", 79}, {"enter", 40}, {"esc", 41},
    {"back", 42}, {"y", 28}, {"n", 17}, {"f1", 58}, {"f2", 59}, {"f3", 60}, {"f4", 61}, {"pause", 72},
    {"f5", 62}, {"f6", 63}, {"f7", 64}, {"f8", 65}, {"f9", 66}, {"f10", 67}, {"f11", 68}, {"minus", 45}, {"equals", 46}, {"tab", 43},
    {"lbracket", 47}, {"rbracket", 48}}

-- scripted commands: goto X Y [maxtics [stop]] | fight TICS | use | wait TICS | face DEG | weapon N |
--                    key CHEAT | setpos X Y DEG | press KEYNAME [KEYNAME...] | type TEXT | newgame E M
procedure autopilot(sequence f)
    sequence c = lower(f[1])
    if equal(c, "goto") then
        atom tx = num(f[2]), ty = num(f[3])
        integer maxt = 2000, final = 0, t = 0
        if length(f) >= 4 then maxt = num(f[4]) end if
        if length(f) >= 5 then final = 1 end if
        atom lastx = pl_x, lasty = pl_y
        integer stuck = 0, tries = 0
        while t < maxt and gamestate = GS_LEVEL and not pl_dead do
            atom dx = tx - pl_x, dy = ty - pl_y
            if dx*dx + dy*dy < 24*24 then exit end if
            if abs(pl_x - lastx) + abs(pl_y - lasty) < 0.5 then stuck += 1 else stuck = 0 end if
            lastx = pl_x  lasty = pl_y
            if stuck > 6 then
                -- blocked: first try opening whatever is in front of us, then sidestep
                tries += 1
                if remainder(tries, 2) = 1 then
                    htic({0, 0, 0, 0, 1, 0})
                    htic({0, 0, 0, 0, 0, 0})
                    t += 2
                else
                    integer sd = 40
                    if remainder(tries, 4) = 0 then sd = -40 end if
                    for k = 1 to 10 do htic({10, sd, 0, 0, 0, 0}) end for
                    t += 10
                end if
                stuck = -20
                continue
            end if
            sequence en = nearest_enemy(900)
            sequence cmd
            if en[1] then
                atom d = angle_diff(en[2], pl_ang)
                cmd = {0, 0, steer(en[2]), abs(d) < 0.06, 0, 0}
            else
                atom want = atan2(dy, dx)
                atom d = angle_diff(want, pl_ang)
                integer fw = 50
                atom dd = sqrt(dx*dx + dy*dy)
                if dd < 150 and final then fw = floor(dd/6) + 2 end if
                if abs(d) > 0.6 then fw = 0 elsif abs(d) > 0.25 and fw > 25 then fw = 25 end if
                cmd = {fw, 0, steer(want), 0, 0, 0}
            end if
            htic(cmd)
            t += 1
        end while
    elsif equal(c, "fight") then
        for k = 1 to num(f[2]) do
            sequence en = nearest_enemy(1500)
            sequence cmd = {0, 0, 0, 0, 0, 0}
            if en[1] then cmd = {0, 0, steer(en[2]), abs(angle_diff(en[2], pl_ang)) < 0.06, 0, 0} end if
            htic(cmd)
        end for
    elsif equal(c, "use") then
        htic({0, 0, 0, 0, 1, 0})
        htic({0, 0, 0, 0, 0, 0})
    elsif equal(c, "wait") then
        for k = 1 to num(f[2]) do htic({0, 0, 0, 0, 0, 0}) end for
    elsif equal(c, "face") then
        atom want = num(f[2])*PI/180
        integer t = 0
        while abs(angle_diff(want, pl_ang)) > 0.01 and t < 100 do
            htic({0, 0, steer(want), 0, 0, 0})
            t += 1
        end while
    elsif equal(c, "weapon") then
        htic({0, 0, 0, 0, 0, num(f[2])})
    elsif equal(c, "setpos") then
        set_player_pos(num(f[2]), num(f[3]), num(f[4]))
    elsif equal(c, "key") then
        for k = 1 to length(f[2]) do game_key(f[2][k]) end for
    elsif equal(c, "press") then
        -- simulate key presses (menus etc.), 6 tics apart like a human
        for k = 2 to length(f) do
            sequence kn = lower(f[k])
            integer sc = 0
            for j = 1 to length(KEYNAMES) do
                if equal(KEYNAMES[j][1], kn) then sc = KEYNAMES[j][2] end if
            end for
            if sc = 0 and length(kn) = 1 and kn[1] >= 'a' and kn[1] <= 'z' then sc = kn[1] - 'a' + 4 end if
            if sc then handle_key(sc, 0) end if
            for t = 1 to 6 do htic({0, 0, 0, 0, 0, 0}) end for
        end for
    elsif equal(c, "type") then
        for k = 1 to length(f[2]) do
            integer ch = lower(f[2][k])
            if ch >= 'a' and ch <= 'z' then handle_key(ch - 'a' + 4, 0) end if
            for t = 1 to 3 do htic({0, 0, 0, 0, 0, 0}) end for
        end for
    elsif equal(c, "look") then
        -- enable free look and set the view pitch in degrees (positive = up)
        freeaim = 1
        crosshair = 1
        pl_pitch = num(f[2])*PI/180
    elsif equal(c, "spawn") then
        if debug_spawn(num(f[2]), num(f[3]), num(f[4])) then end if
    elsif equal(c, "alive") then
        printf(1, "alive monsters: %d\n", debug_alive())
    elsif equal(c, "wake") then
        debug_wake()
    elsif equal(c, "exitlevel") then
        debug_exit(num(f[2]))
    elsif equal(c, "render") then
        draw_frame()
    elsif equal(c, "kill") then
        debug_kill(num(f[2]))
    elsif equal(c, "floors") then
        printf(1, "tag %d floors/ceilings: %s\n", {num(f[2]), sprint(debug_tag_floors(num(f[2])))})
    elsif equal(c, "count") then
        printf(1, "type %d things: %d\n", {num(f[2]), debug_count(num(f[2]))})
    elsif equal(c, "aimfree") then
        freeaim = num(f[2])
    elsif equal(c, "newgame") then
        game_start_new(num(f[2]), num(f[3]))
    elsif equal(c, "give") then
        -- give ARTIFACT_NUMBER [COUNT]  (Heretic inventory)
        integer a = num(f[2]), n = 1
        if length(f) >= 3 then n = num(f[3]) end if
        if a >= 1 and a <= length(pl_inv) then pl_inv[a] += n  pl_invsel = a end if
    elsif equal(c, "invuse") then
        inv_use()
        htic({0, 0, 0, 0, 0, 0})
    elsif equal(c, "fly") then
        -- fly TICS DIR (Wings of Wrath): DIR 1 up, -1 down
        for k = 1 to num(f[2]) do htic({0, 0, 0, 0, 0, 0, 0, 0, num(f[3])}) end for
    end if
end procedure

function split_words(sequence s)
    sequence r = {}, w = ""
    for i = 1 to length(s) do
        if s[i] = ' ' or s[i] = '\t' then
            if length(w) then r = append(r, w) w = "" end if
        else
            w &= s[i]
        end if
    end for
    if length(w) then r = append(r, w) end if
    return r
end function

if headless then
    set_rand(12345)
    if length(wavfile) then
        wavfh = open(wavfile, "wb")
        puts(wavfh, repeat(0, 44))
        snd_enabled = 1
    end if
    -- scripts start at the title screen if they begin with "title", otherwise in the warped level
    sequence lines = {}
    if length(scriptfile) then
        object rl = read_lines(scriptfile)
        if sequence(rl) then lines = rl end if
    end if
    if length(lines) and equal(trim(lines[1]), "title") then
        start_title()
        wipe_request = 0
    else
        game_start_new(warp_e, warp_m)
        wipe_request = 0
    end if
    if god then godmode = 1 end if
    for li = 1 to length(lines) do
        sequence ln = trim(lines[li])
        if length(ln) = 0 or ln[1] = '#' or equal(ln, "title") then continue end if
        sequence f = split_words(ln)
        integer t0 = tic_count
        if not equal(f[1], "0") and num(f[1]) = 0 then
            autopilot(f)
        else
            -- raw tics: count fwd side turn(deg/tic) fire use weapon
            sequence cmd = {0, 0, 0, 0, 0, 0}
            for k = 2 to 7 do
                if k <= length(f) then cmd[k-1] = num(f[k]) end if
            end for
            cmd[3] = cmd[3]*PI/180
            for t = 1 to num(f[1]) do htic(cmd) end for
        end if
        if sequence(getenv("APDEBUG")) then
            printf(1, "%-28s t=%5d pos=(%.0f,%.0f,%.0f) hp=%d state=%d\n", {ln, tic_count - t0, pl_x, pl_y, pl_z, pl_health, gamestate})
        end if
    end for
    if bench then
        atom t0 = time()
        for b = 1 to bench do
            pl_ang += 0.01
            game_render()
        end for
        printf(1, "render: %.1f fps\n", bench/(time() - t0))
    end if
    if length(shotfile) then
        draw_frame()
        write_ppm(shotfile)
    end if
    if wavfh != -1 then
        seek(wavfh, 0)
        puts(wavfh, "RIFF" & int_to_bytes(36 + wavbytes) & "WAVEfmt " & int_to_bytes(16) & {1,0,1,0} &
                    int_to_bytes(22050) & int_to_bytes(44100) & {2,0,16,0} & "data" & int_to_bytes(wavbytes))
        close(wavfh)
    end if
    printf(1, "tics=%d frames=%d pos=(%.1f,%.1f,%.1f) ang=%.1f health=%d kills=%d/%d items=%d/%d state=%d\n",
        {tic_count, frame_count, pl_x, pl_y, pl_z, remainder(pl_ang*180/PI + 3600, 360), pl_health, kills,
         total_kills, items, total_items, gamestate})
    abort(0)
end if

------------------------------------------------------------------ interactive mode
dbg("starting SDL")
if not sdl_init("Euphoria DOOM", 960, 720, dosound, softrender) then
    dbg("SDL start-up failed: " & sdl_error())
    puts(2, "Could not start SDL2. Install SDL2 (e.g. apt install libsdl2-2.0-0, brew install sdl2),\n" &
            "or run headless with -script/-shot.\n")
    abort(1)
end if
snd_enabled = dosound and sdl_audio_ok
if want_fullscreen then sdl_set_fullscreen(1) end if
integer fs_applied = want_fullscreen
dbg(sprintf("SDL ready, sound enabled: %d", snd_enabled))
if god then godmode = 1 end if
if warped then
    dbg("starting the warped level")
    game_start_new(warp_e, warp_m)
else
    dbg("starting the title screen")
    start_title()
end if
dbg("entering main loop")
integer loops_traced = 0

atom start_ms = sdl_ticks()
integer tics_done = 0, running = 1, turnheld = 0, grabbed = 0
atom mouse_acc = 0, mouse_accy = 0

while running do
    integer tr = (loops_traced < 5)
    if tr then dbg(sprintf("main loop iteration %d", loops_traced + 1)) end if
    loops_traced += 1
    sequence ev = sdl_poll()
    if ev[1] then running = 0 end if
    sequence keys = ev[2]
    for k = 1 to length(keys) do
        integer sc = keys[k], rep = 0
        integer alt = 0
        if sc >= 100000 then sc -= 100000  alt = 1 end if
        if sc >= 10000 then sc -= 10000  rep = 1 end if
        if (sc = SC_RETURN or sc = 88) and alt then
            -- Alt+Enter: fullscreen toggle
            if not rep then
                want_fullscreen = not want_fullscreen
                save_config()
            end if
            continue
        end if
        if sc >= 1000 and sc < 10000 then
            -- mouse button: in a level it doubles as fire/use, elsewhere it opens the menu
            if gamestate = GS_TITLE and not menu_active then menu_open() end if
            continue
        end if
        handle_key(sc, rep)
    end for
    if quit_requested then
        dbg("quit requested")
        -- let the quit sound play, like Doom does
        atom tq = sdl_ticks()
        while sdl_ticks() - tq < 1200 do
            pump_audio()
            sdl_delay(10)
        end while
        exit
    end if

    if want_fullscreen != fs_applied then
        sdl_set_fullscreen(want_fullscreen)
        fs_applied = want_fullscreen
    end if
    integer want_grab = (gamestate = GS_LEVEL and not menu_active and not paused)
    if want_grab != grabbed then
        sdl_grab(want_grab)
        grabbed = want_grab
    end if
    sequence ms = sdl_mouse()
    if grabbed then
        mouse_acc += ms[1]
        if freeaim then mouse_accy += ms[2] end if
    end if

    integer now_tics = floor((sdl_ticks() - start_ms)*TICRATE/1000)
    if now_tics - tics_done > 10 then tics_done = now_tics - 1 end if
    integer ran = 0
    while tics_done < now_tics do
        sequence cmd = {0, 0, 0, 0, 0, 0}
        if grabbed then
            integer run = sdl_key(SC_LSHIFT) or sdl_key(SC_RSHIFT)
            if always_run then run = not run end if
            integer strafe = sdl_key(SC_LALT) or sdl_key(SC_RALT)
            integer fwd = 0, side = 0
            atom turn = 0
            integer fspeed = 25, sspeed = 24
            if run then fspeed = 50  sspeed = 40 end if
            if sdl_key(SC_UP) or sdl_key(SC_W) then fwd += fspeed end if
            if sdl_key(SC_DOWN) or sdl_key(SC_S) then fwd -= fspeed end if
            if sdl_key(SC_D) or sdl_key(SC_PERIOD) then side += sspeed end if
            if sdl_key(SC_A) or sdl_key(SC_COMMA) then side -= sspeed end if
            integer l = sdl_key(SC_LEFT), r = sdl_key(SC_RIGHT)
            if l or r then turnheld += 1 else turnheld = 0 end if
            integer tspeed = 640
            if run then tspeed = 1280 end if
            if turnheld < 6 then tspeed = 320 end if
            if strafe then
                if r then side += sspeed end if
                if l then side -= sspeed end if
            else
                if r then turn -= tspeed end if
                if l then turn += tspeed end if
            end if
            turn -= mouse_acc*(mouse_sens + 5)*2.4
            mouse_acc = 0
            -- mouse look (and PgUp / PgDn / End like ZDoom)
            atom look = -mouse_accy*(mouse_sens + 5)*2.4*2*PI/65536
            if invert_mouse then look = -look end if
            mouse_accy = 0
            if sdl_key(SC_PAGEUP) then look += 0.025 end if
            if sdl_key(SC_PAGEDOWN) then look -= 0.025 end if
            integer centre = sdl_key(SC_END)
            integer fire = sdl_key(SC_LCTRL) or sdl_key(SC_RCTRL) or and_bits(ms[3], 1)
            integer use = sdl_key(SC_SPACE) or sdl_key(SC_E) or (sdl_key(SC_RETURN) and not heretic) or and_bits(ms[3], 4)
            -- Heretic flight: Home/Q up, Insert/Z down
            integer fly = 0
            if heretic then
                if sdl_key(74) or sdl_key(20) then fly = 1 elsif sdl_key(73) or sdl_key(29) then fly = -1 end if
            end if
            cmd = {fwd, side, turn*2*PI/65536, fire, use, pending_slot, look, centre, fly}
            pending_slot = 0
        elsif gamestate = GS_INTER or gamestate = GS_FINALE then
            -- let any of the action keys advance the intermission / finale
            integer go = sdl_key(SC_SPACE) or sdl_key(SC_RETURN) or sdl_key(SC_E) or sdl_key(SC_LCTRL) or and_bits(ms[3], 1)
            if menu_active then go = 0 end if
            cmd = {0, 0, 0, go, go, 0}
        end if
        if game_running() then game_tic(cmd) end if
        menu_tic()
        tics_done += 1
        ran = 1
        if wipe_request then exit end if
    end while
    if tr then dbg("pumping audio") end if
    pump_audio()
    if ran then
        integer wiping = wipe_request
        if tr then dbg("rendering a frame") end if
        frame_out()
        if tr then dbg("frame shown") end if
        if wiping then
            start_ms = sdl_ticks()
            tics_done = 0
        end if
    else
        sdl_delay(2)
    end if
end while
dbg("leaving main loop")
save_config()
sdl_quit()
dbg("clean exit")
