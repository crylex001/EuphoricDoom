-- launcher.ex : a DOS-style front end for Euphoria DOOM
--   eui launcher.ex            (or bind it: eubind launcher.ex -> launcher.exe)
--   eui launcher.ex -dryrun    show the command instead of running it
-- Finds the WADs next to the game (and in a "wads" folder), lets you pick the game, add-on WADs,
-- skill, starting map and a few options, then runs doom.exe, eudoom or eui doom.ex.
include std/io.e
include std/filesys.e
include std/text.e
include std/sort.e
include std/console.e
include std/graphics.e
include std/serialize.e
include std/os.e
include std/sequence.e
include std/math.e

constant K_UP = 1001, K_DOWN = 1002, K_LEFT = 1003, K_RIGHT = 1004, K_ENTER = 1005, K_ESC = 1006,
    K_SPACE = 1007, K_PGUP = 1008, K_PGDN = 1009, K_HOME = 1010, K_END = 1011

sequence cl = command_line()
integer dryrun = 0
for i = 3 to length(cl) do
    if equal(lower(cl[i]), "-dryrun") then dryrun = 1 end if
end for

------------------------------------------------------------------ where am I
function basename(sequence p)
    for i = length(p) to 1 by -1 do
        if p[i] = '/' or p[i] = '\\' then return p[i+1..$] end if
    end for
    return p
end function

function is_interpreter(sequence p)
    sequence b = lower(basename(p))
    return find(b, {"eui", "eui.exe", "euiw", "euiw.exe", "exu", "exw", "exwc", "exwc.exe", "exw.exe", "ex.exe"})
end function

sequence prog = cl[2]
if length(dirname(prog)) = 0 then prog = current_dir() & SLASH & prog end if
sequence here = dirname(canonical_path(prog))
if length(here) = 0 then here = current_dir() end if

------------------------------------------------------------------ reading WADs
-- {path, name, is_iwad, title, maps, mapstyle (0 ExMy, 1 MAPxx), supported, heretic}
function wad_info(sequence path)
    integer fh = open(path, "rb")
    if fh = -1 then return 0 end if
    sequence hd = get_bytes(fh, 12)
    if length(hd) < 12 then close(fh) return 0 end if
    sequence magic = hd[1..4]
    if not equal(magic, "IWAD") and not equal(magic, "PWAD") then close(fh) return 0 end if
    integer n = hd[5] + hd[6]*256 + hd[7]*65536 + hd[8]*16777216
    atom dirofs = hd[9] + hd[10]*256 + hd[11]*65536 + hd[12]*16777216
    if n <= 0 or n > 100000 or seek(fh, dirofs) != 0 then close(fh) return 0 end if
    sequence d = get_bytes(fh, n*16)
    close(fh)
    sequence names = {}
    for i = 0 to floor(length(d)/16) - 1 do
        sequence nm = d[i*16+9 .. i*16+16]
        integer z = find(0, nm)
        if z then nm = nm[1..z-1] end if
        names = append(names, upper(nm))
    end for
    sequence maps = {}
    integer style = 0
    for i = 1 to length(names) - 1 do
        sequence nm = names[i]
        if not equal(names[i+1], "THINGS") then continue end if
        if length(nm) = 4 and nm[1] = 'E' and nm[3] = 'M' and t_digit(nm[2]) and t_digit(nm[4]) then
            maps = append(maps, nm)
        elsif length(nm) = 5 and equal(nm[1..3], "MAP") and t_digit(nm[4]) and t_digit(nm[5]) then
            maps = append(maps, nm)
            style = 1
        end if
    end for
    integer iwad = equal(magic, "IWAD")
    integer has_e1 = find("E1M1", maps), heretic = 0, supported = 1
    sequence fname = lower(basename(path)), title = basename(path)
    if iwad then
        if find("BEHAVIOR", names) then
            title = "Hexen (not supported)"
            supported = 0
        elsif has_e1 and (find("M_HTIC", names) or find("BARBACK", names)) then
            heretic = 1
            if find("BLASPHEM", names) then title = "Blasphemer (free Heretic)"
            elsif find("E5M1", maps) then title = "Heretic: Shadow of the Serpent Riders"
            elsif find("E2M1", maps) then title = "Heretic"
            else title = "Heretic (shareware)" end if
        elsif style = 1 then
            if find("FREEDOOM", names) then title = "Freedoom: Phase 2"
            elsif match("plutonia", fname) then title = "Final Doom: The Plutonia Experiment"
            elsif match("tnt", fname) then title = "Final Doom: TNT Evilution"
            else title = "DOOM II: Hell on Earth" end if
        elsif has_e1 then
            if find("FREEDOOM", names) then title = "Freedoom: Phase 1"
            elsif find("E4M1", maps) then title = "The Ultimate DOOM"
            elsif find("E2M1", maps) then title = "DOOM (registered)"
            else title = "DOOM (shareware)" end if
        else
            supported = 0
            title &= " (no maps)"
        end if
    else
        title = basename(path)
        if length(maps) then
            if length(maps) = 1 then title &= "  (" & maps[1] & ")"
            else title &= sprintf("  (%d maps)", length(maps)) end if
        end if
    end if
    return {path, basename(path), iwad, title, maps, style, supported, heretic}
end function

function t_digit(integer c)
    return c >= '0' and c <= '9'
end function

sequence iwads = {}, pwads = {}

procedure scan_folder(sequence folder, sequence seen)
    object ents = dir(folder)
    if atom(ents) then return end if
    for i = 1 to length(ents) do
        sequence nm = ents[i][D_NAME]
        if find('d', ents[i][D_ATTRIBUTES]) then continue end if
        if length(nm) < 5 or not equal(lower(nm[$-3..$]), ".wad") then continue end if
        sequence p = folder & SLASH & nm
        sequence key = lower(canonical_path(p))
        if find(key, seen) then continue end if
        seen = append(seen, key)
        object wi = wad_info(p)
        if atom(wi) then continue end if
        if wi[3] then iwads = append(iwads, wi) else pwads = append(pwads, wi) end if
    end for
end procedure

procedure scan_all()
    iwads = {}  pwads = {}
    sequence seen = {}
    sequence folders = {here, here & SLASH & "wads", current_dir(), current_dir() & SLASH & "wads"}
    sequence done = {}
    for i = 1 to length(folders) do
        sequence f = lower(canonical_path(folders[i]))
        if find(f, done) then continue end if
        done = append(done, f)
        scan_folder(folders[i], seen)
    end for
    -- the dir() listing is not sorted on every system
    sequence ki = {}, kp = {}
    for i = 1 to length(iwads) do ki = append(ki, {lower(iwads[i][2]), i}) end for
    for i = 1 to length(pwads) do kp = append(kp, {lower(pwads[i][2]), i}) end for
    ki = sort(ki)  kp = sort(kp)
    sequence a = {}, b = {}
    for i = 1 to length(ki) do a = append(a, iwads[ki[i][2]]) end for
    for i = 1 to length(kp) do b = append(b, pwads[kp[i][2]]) end for
    iwads = a  pwads = b
end procedure

------------------------------------------------------------------ engines
-- {label, command prefix}
sequence engines = {}

function q(sequence s)
    if find(' ', s) then return '"' & s & '"' end if
    return s
end function

procedure find_engines()
    engines = {}
    ifdef WINDOWS then
        if file_exists(here & SLASH & "doom.exe") then engines = append(engines, {"doom.exe", q(here & SLASH & "doom.exe")}) end if
        if file_exists(here & SLASH & "eudoom.exe") then engines = append(engines, {"eudoom.exe (native)", q(here & SLASH & "eudoom.exe")}) end if
    elsedef
        if file_exists(here & SLASH & "eudoom") then engines = append(engines, {"eudoom (native)", q(here & SLASH & "eudoom")}) end if
        if file_exists(here & SLASH & "doom") then engines = append(engines, {"doom (bound)", q(here & SLASH & "doom")}) end if
    end ifdef
    if file_exists(here & SLASH & "doom.ex") then
        sequence interp = "eui"
        if is_interpreter(cl[1]) then interp = cl[1] end if
        engines = append(engines, {"eui doom.ex", q(interp) & " " & q(here & SLASH & "doom.ex")})
    end if
end procedure

------------------------------------------------------------------ settings
constant DOOM_SKILLS = {"I'm too young to die", "Hey, not too rough", "Hurt me plenty", "Ultra-Violence", "Nightmare!"}
constant HERETIC_SKILLS = {"Thou needeth a wet-nurse", "Yellowbellies-r-us", "Bringest them oneth",
    "Thou art a smite-meister", "Black plague possesses thee"}
constant DISPLAY = {"Saved setting", "Fullscreen", "Window"}
constant SOUND = {"Sound and music", "No music", "No sound at all"}
constant CFGFILE = "launcher.cfg"

integer sel_iwad = 1, sel_skill = 3, sel_map = 1, sel_display = 1, sel_sound = 1, sel_engine = 1
sequence sel_pwads = {}     -- file names, in load order
integer extra_god = 0

procedure load_settings()
    object c = load(here & SLASH & CFGFILE)
    if atom(c) or c[1] != 1 or atom(c[2]) or length(c[2]) < 8 then return end if
    sequence v = c[2]
    for i = 1 to length(iwads) do
        if equal(iwads[i][2], v[1]) then sel_iwad = i end if
    end for
    sel_pwads = {}
    for i = 1 to length(v[2]) do
        for k = 1 to length(pwads) do
            if equal(pwads[k][2], v[2][i]) then sel_pwads = append(sel_pwads, v[2][i]) end if
        end for
    end for
    sel_skill = v[3]  sel_map = v[4]  sel_display = v[5]  sel_sound = v[6]
    for i = 1 to length(engines) do
        if equal(engines[i][1], v[7]) then sel_engine = i end if
    end for
    extra_god = v[8]
end procedure

procedure save_settings()
    sequence iw = "", en = ""
    if length(iwads) then iw = iwads[sel_iwad][2] end if
    if length(engines) then en = engines[sel_engine][1] end if
    if dump({iw, sel_pwads, sel_skill, sel_map, sel_display, sel_sound, en, extra_god}, here & SLASH & CFGFILE) then end if
end procedure

-- the starting-map choices: the title screen, then every map in the game and chosen add-ons
function map_choices()
    sequence m = {}
    if length(iwads) = 0 then return {"Title screen"} end if
    m = iwads[sel_iwad][5]
    for i = 1 to length(sel_pwads) do
        for k = 1 to length(pwads) do
            if equal(pwads[k][2], sel_pwads[i]) then
                for j = 1 to length(pwads[k][5]) do
                    sequence pm = pwads[k][5][j]
                    -- only maps the game can name: ExMy for Doom/Heretic, MAPxx for Doom II
                    if (pm[1] = 'M') != (iwads[sel_iwad][6] = 1) then continue end if
                    if not find(pm, m) then m = append(m, pm) end if
                end for
            end if
        end for
    end for
    return prepend(sort(m), "Title screen")
end function

function pwad_path(sequence name)
    for k = 1 to length(pwads) do
        if equal(pwads[k][2], name) then return pwads[k][1] end if
    end for
    return name
end function

function build_command()
    if length(engines) = 0 or length(iwads) = 0 then return "" end if
    sequence c = engines[sel_engine][2] & " -iwad " & q(iwads[sel_iwad][1])
    if length(sel_pwads) then
        c &= " -file"
        for i = 1 to length(sel_pwads) do c &= " " & q(pwad_path(sel_pwads[i])) end for
    end if
    c &= sprintf(" -skill %d", sel_skill)
    sequence mc = map_choices()
    if sel_map > 1 and sel_map <= length(mc) then
        sequence m = mc[sel_map]
        if m[1] = 'E' then c &= sprintf(" -warp %s %s", {m[2..2], m[4..4]})
        else c &= " -warp " & sprintf("%d", to_number(m[4..5])) end if
    end if
    if sel_display = 2 then c &= " -fullscreen" elsif sel_display = 3 then c &= " -window" end if
    if sel_sound = 2 then c &= " -nomusic" elsif sel_sound = 3 then c &= " -nosound" end if
    if extra_god then c &= " -god" end if
    return c
end function

function to_number(sequence s)
    integer n = 0
    for i = 1 to length(s) do
        if t_digit(s[i]) then n = n*10 + s[i] - '0' end if
    end for
    return n
end function

------------------------------------------------------------------ keyboard
-- the raw codes of the last key press, shown on the bottom line for feedback
sequence last_codes = {}

function next_code(atom wait)
    -- the next code if one arrives within `wait` seconds, else -1
    atom t = time() + wait
    while 1 do
        integer k = get_key()
        if k != -1 then
            last_codes &= k
            return k
        end if
        if time() > t then return -1 end if
        sleep(0.005)
    end while
end function

-- Euphoria 4.1 on Windows returns its own codes for the special keys (e.g. 1016384 for Left);
-- key_codes() gives the table it uses, so ask it instead of guessing
sequence win_codes = {}, win_keys = {}
ifdef WINDOWS then
    object kct = key_codes()
    if sequence(kct) then
        sequence want = {{KC_UP, K_UP}, {KC_DOWN, K_DOWN}, {KC_LEFT, K_LEFT}, {KC_RIGHT, K_RIGHT},
                         {KC_PRIOR, K_PGUP}, {KC_NEXT, K_PGDN}, {KC_HOME, K_HOME}, {KC_END, K_END}}
        for i = 1 to length(want) do
            if want[i][1] <= length(kct) and integer(kct[want[i][1]]) and kct[want[i][1]] > 255 then
                win_codes &= kct[want[i][1]]
                win_keys &= want[i][2]
            end if
        end for
    end if
end ifdef

-- keys taught with the K command, kept in launcher.keys: {codes, keys}
sequence taught_codes = {}, taught_keys = {}
constant KEYFILE = "launcher.keys"

function read_key()
    integer k = wait_key()
    last_codes = {k}
    integer tk = find(k, taught_codes)
    if tk then return taught_keys[tk] end if
    integer wk = find(k, win_codes)
    if wk then return win_keys[wk] end if
    -- DOS/Windows style: 0 or 224 followed by a scan code
    if k = 0 or k = 224 then
        integer s = next_code(0.3)
        switch s do
            case 72 then return K_UP
            case 80 then return K_DOWN
            case 75 then return K_LEFT
            case 77 then return K_RIGHT
            case 73 then return K_PGUP
            case 81 then return K_PGDN
            case 71 then return K_HOME
            case 79 then return K_END
            case 28 then return K_ENTER
        end switch
        return 0
    end if
    if k = 27 then
        -- a lone Esc, or a terminal escape sequence (ESC [ A, ESC O A, ESC [ 1 ; 5 A ...)
        integer k2 = next_code(0.25)
        if k2 = -1 then return K_ESC end if
        if k2 != '[' and k2 != 'O' then return 0 end if
        integer k3 = next_code(0.25)
        -- skip parameters such as "1;5"
        while (k3 >= '0' and k3 <= '9') or k3 = ';' do
            integer kk = next_code(0.25)
            if kk = '~' then
                if k3 = '5' then return K_PGUP elsif k3 = '6' then return K_PGDN
                elsif k3 = '1' or k3 = '7' then return K_HOME elsif k3 = '4' or k3 = '8' then return K_END end if
                return 0
            end if
            if kk = -1 then return 0 end if
            k3 = kk
        end while
        switch k3 do
            case 'A' then return K_UP
            case 'B' then return K_DOWN
            case 'C' then return K_RIGHT
            case 'D' then return K_LEFT
            case 'H' then return K_HOME
            case 'F' then return K_END
        end switch
        return 0
    end if
    switch k do
        -- Euphoria's Windows console codes (256 + scan code)
        case 328 then return K_UP
        case 336 then return K_DOWN
        case 331 then return K_LEFT
        case 333 then return K_RIGHT
        case 329 then return K_PGUP
        case 337 then return K_PGDN
        case 327 then return K_HOME
        case 335 then return K_END
        -- other consoles report virtual-key codes above 255
        case 294 then return K_UP        -- 256 + VK_UP (38)
        case 296 then return K_DOWN      -- 256 + VK_DOWN (40)
        case 293 then return K_LEFT      -- 256 + VK_LEFT (37)
        case 295 then return K_RIGHT     -- 256 + VK_RIGHT (39)
        -- Euphoria 4.1 on a Windows console: 1016384 + 16 * (virtual key - VK_LEFT)
        case 1016384 then return K_LEFT
        case 1016400 then return K_UP
        case 1016416 then return K_RIGHT
        case 1016432 then return K_DOWN
        case 1016320 then return K_PGUP
        case 1016336 then return K_PGDN
        case 1016352 then return K_END
        case 1016368 then return K_HOME
        case 13, 10 then return K_ENTER
        case 32 then return K_SPACE
        -- keys that always work, whatever the console does with arrows
        case 'w', 'W', '8' then return K_UP
        case 's', 'S', '2' then return K_DOWN
        case 'a', 'A', '4', '-', '<', ',' then return K_LEFT
        case 'd', 'D', '6', '+', '=', '>', '.' then return K_RIGHT
    end switch
    return k
end function

------------------------------------------------------------------ screen
constant W = 78
integer scr_bg = BLUE

procedure at(integer row, integer col, sequence s, integer fg, integer bg)
    position(row, col)
    text_color(fg)
    bk_color(bg)
    puts(1, s)
end procedure

function pad(sequence s, integer n)
    if length(s) > n then return s[1..n] end if
    return s & repeat(' ', n - length(s))
end function

sequence shown_title = ""
procedure frame(sequence title)
    -- the box is drawn once per screen; after that only the changing lines are redrawn (no flicker)
    if equal(title, shown_title) then return end if
    shown_title = title
    bk_color(scr_bg)
    text_color(WHITE)
    clear_screen()
    for r = 1 to 24 do at(r, 1, repeat(' ', 80), WHITE, scr_bg) end for
    at(1, 2, "+" & repeat('=', W - 2) & "+", BRIGHT_WHITE, scr_bg)
    sequence t = " " & title & " "
    at(1, floor((80 - length(t))/2), t, YELLOW, scr_bg)
    for r = 2 to 22 do
        at(r, 2, "|", BRIGHT_WHITE, scr_bg)
        at(r, W + 1, "|", BRIGHT_WHITE, scr_bg)
    end for
    at(23, 2, "+" & repeat('=', W - 2) & "+", BRIGHT_WHITE, scr_bg)
end procedure

-- the help line, with the codes of the last key pressed at the right-hand end
procedure status_line(sequence help)
    sequence kc = ""
    if length(last_codes) then
        kc = "key:"
        for i = 1 to length(last_codes) do kc &= sprintf(" %d", last_codes[i]) end for
    end if
    at(24, 2, pad(help, W - 18), YELLOW, scr_bg)
    at(24, W - 16, pad(kc, 18), CYAN, scr_bg)
    position(24, 80)
end procedure

procedure message_box(sequence lines)
    integer w = 10
    for i = 1 to length(lines) do if length(lines[i]) > w then w = length(lines[i]) end if end for
    w += 4
    integer col = floor((80 - w)/2), row = 9
    at(row, col, "+" & repeat('-', w - 2) & "+", BRIGHT_WHITE, RED)
    for i = 1 to length(lines) do
        at(row + i, col, "| " & pad(lines[i], w - 4) & " |", BRIGHT_WHITE, RED)
    end for
    at(row + length(lines) + 1, col, "+" & repeat('-', w - 2) & "+", BRIGHT_WHITE, RED)
    status_line("Press any key.")
    integer k = read_key()
    shown_title = ""
end procedure

------------------------------------------------------------------ the add-on picker
constant ROWS = 15
procedure pick_addons()
    integer cur = 1, top = 1
    while 1 do
        frame("ADD-ON WADS")
        at(3, 5, "Space or Enter turns a WAD on or off; numbers show the load order.", WHITE, scr_bg)
        at(4, 5, "Esc returns to the main menu.", WHITE, scr_bg)
        if length(pwads) = 0 then
            at(7, 5, "No PWADs found. Put them next to the game or in a \"wads\" folder.", YELLOW, scr_bg)
        end if
        if cur < top then top = cur end if
        if cur >= top + ROWS then top = cur - ROWS + 1 end if
        for i = top to top + ROWS - 1 do
            if i > length(pwads) then exit end if
            integer r = 6 + i - top
            integer on = find(pwads[i][2], sel_pwads)
            sequence mark = "[ ]"
            if on then mark = sprintf("[%d]", on) end if
            if on > 9 then mark = "[*]" end if
            integer fg = WHITE, bg = scr_bg
            if i = cur then fg = BLUE  bg = WHITE end if
            at(r, 5, pad(" " & mark & " " & pwads[i][4], W - 6), fg, bg)
        end for
        if length(pwads) > ROWS then
            at(22, 5, sprintf("%d-%d of %d", {top, min({top + ROWS - 1, length(pwads)}), length(pwads)}), CYAN, scr_bg)
        end if
        status_line("Up/Down: move   Space/Enter: on/off   Esc: back")
        integer k = read_key()
        switch k do
            case K_UP then if cur > 1 then cur -= 1 end if
            case K_DOWN then if cur < length(pwads) then cur += 1 end if
            case K_PGUP then cur = max({1, cur - ROWS})
            case K_PGDN then cur = min({length(pwads), cur + ROWS})
            case K_HOME then cur = 1
            case K_END then cur = length(pwads)
            case K_SPACE, K_ENTER then
                if length(pwads) then
                    integer on = find(pwads[cur][2], sel_pwads)
                    if on then sel_pwads = remove(sel_pwads, on) else sel_pwads = append(sel_pwads, pwads[cur][2]) end if
                end if
            case K_ESC, 'q', 'Q' then return
        end switch
    end while
end procedure

------------------------------------------------------------------ main menu
constant ITEMS = {"Game", "Add-on WADs", "Skill", "Start at", "Display", "Sound", "Run with", "", "LAUNCH", "Rescan folders", "Quit"}
constant I_GAME = 1, I_ADDONS = 2, I_SKILL = 3, I_MAP = 4, I_DISPLAY = 5, I_SOUND = 6, I_ENGINE = 7,
    I_LAUNCH = 9, I_RESCAN = 10, I_QUIT = 11

function item_value(integer i)
    switch i do
        case I_GAME then
            if length(iwads) = 0 then return "(no IWAD found)" end if
            return iwads[sel_iwad][4] & "  [" & iwads[sel_iwad][2] & "]"
        case I_ADDONS then
            if length(sel_pwads) = 0 then return "none" end if
            return join(sel_pwads, ", ")
        case I_SKILL then
            if length(iwads) and iwads[sel_iwad][8] then return HERETIC_SKILLS[sel_skill] end if
            return DOOM_SKILLS[sel_skill]
        case I_MAP then
            sequence mc = map_choices()
            if sel_map > length(mc) then sel_map = 1 end if
            return mc[sel_map]
        case I_DISPLAY then return DISPLAY[sel_display]
        case I_SOUND then return SOUND[sel_sound]
        case I_ENGINE then
            if length(engines) = 0 then return "(no doom.exe, eudoom or doom.ex found)" end if
            return engines[sel_engine][1]
    end switch
    return ""
end function

function cycle(integer v, integer n, integer d)
    if n = 0 then return 1 end if
    v += d
    if v < 1 then v = n elsif v > n then v = 1 end if
    return v
end function

procedure change(integer i, integer d)
    switch i do
        case I_GAME then
            sel_iwad = cycle(sel_iwad, length(iwads), d)
            sel_map = 1
        case I_SKILL then sel_skill = cycle(sel_skill, 5, d)
        case I_MAP then sel_map = cycle(sel_map, length(map_choices()), d)
        case I_DISPLAY then sel_display = cycle(sel_display, 3, d)
        case I_SOUND then sel_sound = cycle(sel_sound, 3, d)
        case I_ENGINE then sel_engine = cycle(sel_engine, length(engines), d)
    end switch
end procedure

procedure draw_main(integer cur)
    frame("EUPHORIA DOOM LAUNCHER")
    at(3, 5, "Choose a game and press Enter on LAUNCH.", WHITE, scr_bg)
    for i = 1 to length(ITEMS) do
        if length(ITEMS[i]) = 0 then continue end if
        integer r = 3 + i*2
        integer fg = BRIGHT_WHITE, bg = scr_bg
        if i = cur then fg = BLUE  bg = WHITE end if
        if i < I_LAUNCH then
            at(r, 5, pad(" " & ITEMS[i], 14), fg, bg)
            sequence v = item_value(i)
            sequence arrows = "< " & v & " >"
            if i = I_ADDONS then arrows = v & "   (Enter to choose)" end if
            integer vfg = YELLOW
            if i = I_GAME and length(iwads) and not iwads[sel_iwad][7] then vfg = BRIGHT_RED end if
            at(r, 20, pad(arrows, W - 20), vfg, scr_bg)
        else
            -- the three buttons share one row
            at(19, 12 + (i - I_LAUNCH)*22, pad("  " & ITEMS[i], 18), fg, bg)
        end if
    end for
    sequence c = build_command()
    at(21, 4, "Command:", CYAN, scr_bg)
    if length(c) > 2*(W - 14) then c = c[1 .. 2*(W - 14) - 3] & "..." end if
    at(21, 13, pad(c, W - 13), WHITE, scr_bg)
    if length(c) > W - 13 then at(22, 13, pad(c[W - 12 .. $], W - 13), WHITE, scr_bg) end if
    status_line("Arrows/WASD: choose, change  Enter: launch  K: teach keys")
end procedure

procedure launch()
    if length(iwads) = 0 then
        message_box({"No IWAD found.", "", "Put doom1.wad, doom.wad, doom2.wad, freedoom1.wad, heretic.wad,",
                     "blasphem.wad... next to the game or in a \"wads\" folder, then Rescan."})
        return
    end if
    if not iwads[sel_iwad][7] then
        message_box({iwads[sel_iwad][4], "", "Euphoria DOOM can't play this one."})
        return
    end if
    if length(engines) = 0 then
        message_box({"Can't find the game.", "", "Put launcher.ex next to doom.ex (or doom.exe / eudoom)."})
        return
    end if
    sequence c = build_command()
    save_settings()
    shown_title = ""
    bk_color(BLACK)
    text_color(WHITE)
    clear_screen()
    if dryrun then
        puts(1, "Would run:\n" & c & "\n")
        abort(0)
    end if
    puts(1, "Starting: " & c & "\n\n")
    integer rc = system_exec(c, 2)
    if rc != 0 then
        puts(1, sprintf("\nThe game exited with code %d. Press any key to return to the menu.\n", rc))
        integer k = read_key()
    end if
end procedure

-- K: press each arrow key once so the launcher learns what your console sends
procedure teach_keys()
    sequence names = {"UP", "DOWN", "LEFT", "RIGHT"}, ks = {K_UP, K_DOWN, K_LEFT, K_RIGHT}
    sequence codes = {}
    shown_title = ""
    frame("TEACH THE ARROW KEYS")
    for i = 1 to 4 do
        at(6 + i*2, 10, pad("Press the " & names[i] & " arrow key...", 50), BRIGHT_WHITE, scr_bg)
        integer k = wait_key()
        -- swallow the rest of a multi-code key
        while get_key() != -1 do end while
        codes &= k
        at(6 + i*2, 45, sprintf("code %d", k), YELLOW, scr_bg)
    end for
    taught_codes = codes
    taught_keys = ks
    if dump({codes, ks}, here & SLASH & KEYFILE) then end if
    at(18, 10, "Saved. Press any key.", YELLOW, scr_bg)
    integer k = wait_key()
    shown_title = ""
end procedure

------------------------------------------------------------------ main
object tkf = load(here & SLASH & KEYFILE)
if sequence(tkf) and tkf[1] = 1 and sequence(tkf[2]) and length(tkf[2]) = 2 then
    taught_codes = tkf[2][1]
    taught_keys = tkf[2][2]
end if
scan_all()
find_engines()
-- default game: the first one Euphoria DOOM can play
for i = 1 to length(iwads) do
    if iwads[i][7] then sel_iwad = i exit end if
end for
load_settings()
if sel_iwad > length(iwads) then sel_iwad = 1 end if
if sel_engine > length(engines) then sel_engine = 1 end if

cursor(NO_CURSOR)
integer cur = I_GAME
if length(iwads) and iwads[sel_iwad][7] then cur = I_LAUNCH end if
while 1 do
    draw_main(cur)
    integer k = read_key()
    switch k do
        case K_UP then
            cur -= 1
            if cur = 8 then cur = 7 end if
            if cur < 1 then cur = length(ITEMS) end if
        case K_DOWN then
            cur += 1
            if cur = 8 then cur = 9 end if
            if cur > length(ITEMS) then cur = 1 end if
        case K_LEFT then
            if cur > I_LAUNCH then cur -= 1 else change(cur, -1) end if
        case K_RIGHT, K_SPACE then
            if cur = I_ADDONS then pick_addons()
            elsif cur >= I_LAUNCH then
                if cur < I_QUIT and k = K_RIGHT then cur += 1 end if
            else change(cur, 1) end if
        case K_ENTER then
            switch cur do
                case I_ADDONS then pick_addons()
                case I_LAUNCH then launch()
                case I_RESCAN then
                    scan_all()
                    find_engines()
                    if sel_iwad > length(iwads) then sel_iwad = 1 end if
                    if sel_engine > length(engines) then sel_engine = 1 end if
                case I_QUIT then exit
                case else change(cur, 1)
            end switch
        case K_ESC, 'q', 'Q' then exit
        case 'l', 'L' then launch()
        case 'k', 'K' then teach_keys()
    end switch
end while
save_settings()
cursor(UNDERLINE_CURSOR)
bk_color(BLACK)
text_color(WHITE)
clear_screen()
