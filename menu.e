-- menu.e : Doom's menu system (after m_menu.c), drawn with the WAD's own menu graphics
include std/text.e
include std/filesys.e
include std/serialize.e
include std/get.e
include std/math.e
include wad.e
include gfx.e
include render.e
include sound.e
include music.e
include game.e

global integer menu_active = 0, paused = 0, gamma_level = 0, mouse_sens = 5, quit_requested = 0
global integer want_fullscreen = 0, invert_mouse = 0, always_run = 0

-- scancodes used here (same values as sdl2.e)
constant K_UP = 82, K_DOWN = 81, K_LEFT = 80, K_RIGHT = 79, K_ENTER = 40, K_KPENTER = 88, K_ESC = 41,
    K_BACK = 42, K_Y = 28, K_N = 17, K_MINUS = 45, K_EQUALS = 46, K_SPACE = 44

constant M_MAIN = 1, M_EPISODE = 2, M_SKILL = 3, M_OPTIONS = 4, M_SOUND = 5, M_LOAD = 6, M_SAVE = 7,
    M_READ1 = 8, M_READ2 = 9, M_EXTRA = 10
-- item kinds
constant IT_SPACE = 0, IT_ACTION = 1, IT_SLIDER = 2

-- menu: {title, titlex, titley, x, y, items, prev}; item: {patch, hotkey, kind}
sequence menus = repeat(0, 10)
sequence last_on = repeat(1, 10)
integer menu_id = M_MAIN, item_on = 1, skull_tics = 8, skull_frame = 0
integer chosen_episode = 1, has_readthis = 1, quickslot = 0

-- message box
sequence msg_box = ""
integer msg_needs_yn = 0, msg_action = 0
constant MA_NONE = 0, MA_NIGHTMARE = 1, MA_ENDGAME = 2, MA_QUIT = 3, MA_QUICKLOAD = 4

-- save slots
sequence slot_desc = repeat("", 6)
integer save_editing = 0
sequence save_text = "", save_old = ""

constant QUIT_MESSAGES = {
    "Are you sure you want to\nleave the demons unattended?",
    "The imps will throw a party\nthe moment you leave.",
    "Leaving already? The Hangar\nwill miss you.",
    "Don't go now, there's a\nbarrel with your name on it.",
    "Quit, and the zombiemen win.\nIs that what you want?",
    "Euphoria is fleeting.\nDOOM is forever.",
    "Go on then. The Cacodemons\ndidn't like you anyway."}
constant QUIT_SOUNDS = {"pldeth", "dmpain", "popain", "slop", "telept", "posit1", "posit3", "sgtatk"}
constant H_QUIT_MESSAGES = {"ARE YOU SURE YOU WANT TO QUIT?", "THE SERPENT RIDERS WILL STILL\nBE HERE WHEN YOU GET BACK.",
    "D'SPARIL WILL BE SO PLEASED.", "LEAVING SO SOON, HERETIC?"}

global procedure menu_init()
    sequence main = {{"M_NGAME", 'n', IT_ACTION}, {"M_OPTION", 'o', IT_ACTION}, {"M_LOADG", 'l', IT_ACTION},
                     {"M_SAVEG", 's', IT_ACTION}, {"M_RDTHIS", 'r', IT_ACTION}, {"M_QUITG", 'q', IT_ACTION}}
    integer my = 64
    if commercial or lump_find("M_RDTHIS") = 0 then
        main = main[1..4] & main[6..6]
        my = 72
        has_readthis = 0
    end if
    menus[M_MAIN] = {"M_DOOM", 94, 2, 97, my, main, 0}
    sequence eps = {{"M_EPI1", 'k', IT_ACTION}, {"M_EPI2", 't', IT_ACTION}, {"M_EPI3", 'i', IT_ACTION}}
    if lump_find("M_EPI4") then eps = append(eps, {"M_EPI4", 't', IT_ACTION}) end if
    menus[M_EPISODE] = {"M_EPISOD", 54, 38, 48, 63, eps, M_MAIN}
    menus[M_SKILL] = {"M_NEWG", 96, 14, 48, 63, {{"M_JKILL", 'i', IT_ACTION}, {"M_ROUGH", 'h', IT_ACTION},
        {"M_HURT", 'h', IT_ACTION}, {"M_ULTRA", 'u', IT_ACTION}, {"M_NMARE", 'n', IT_ACTION}}, M_EPISODE}
    if commercial then menus[M_SKILL][7] = M_MAIN end if
    menus[M_OPTIONS] = {"M_OPTTTL", 108, 15, 60, 37, {{"M_ENDGAM", 'e', IT_ACTION}, {"M_MESSG", 'm', IT_ACTION},
        {"M_DETAIL", 'g', IT_ACTION}, {"M_SCRNSZ", 's', IT_SLIDER}, {"", 0, IT_SPACE}, {"M_MSENS", 'm', IT_SLIDER},
        {"", 0, IT_SPACE}, {"M_SVOL", 's', IT_ACTION}, {"", 'x', IT_ACTION, "More options..."}}, M_MAIN}
    -- extra (ZDoom-style) options: text items drawn with the HUD font
    menus[M_EXTRA] = {"M_OPTTTL", 108, 15, 60, 40, {{"", 'f', IT_ACTION, "Fullscreen"}, {"", 'm', IT_ACTION, "Mouse look"},
        {"", 'i', IT_ACTION, "Invert mouse"}, {"", 'a', IT_ACTION, "Autoaim"}, {"", 'c', IT_ACTION, "Crosshair"},
        {"", 'r', IT_ACTION, "Always run"}}, M_OPTIONS}
    menus[M_SOUND] = {"M_SVOL", 60, 38, 80, 64, {{"M_SFXVOL", 's', IT_SLIDER}, {"", 0, IT_SPACE},
        {"M_MUSVOL", 'm', IT_SLIDER}, {"", 0, IT_SPACE}}, M_OPTIONS}
    sequence slots = {}
    for i = 1 to 6 do slots = append(slots, {"", '0' + i, IT_ACTION}) end for
    menus[M_LOAD] = {"M_LOADG", 72, 28, 80, 54, slots, M_MAIN}
    menus[M_SAVE] = {"M_SAVEG", 72, 28, 80, 54, slots, M_MAIN}
    menus[M_READ1] = {"", 0, 0, 280, 185, {{"", 0, IT_ACTION}}, M_MAIN}
    menus[M_READ2] = {"", 0, 0, 330, 175, {{"", 0, IT_ACTION}}, M_READ1}
    last_on[M_SKILL] = 3
    if heretic then heretic_menus() end if
end procedure

-- Heretic's menus: the same structure, drawn as text in the big font (after mn_menu.c)
constant H_LABELS = {
    {"M_NGAME", "NEW GAME"}, {"M_OPTION", "OPTIONS"}, {"M_LOADG", "LOAD GAME"}, {"M_SAVEG", "SAVE GAME"},
    {"M_RDTHIS", "INFO"}, {"M_QUITG", "QUIT GAME"},
    {"M_EPI1", "CITY OF THE DAMNED"}, {"M_EPI2", "HELL'S MAW"}, {"M_EPI3", "THE DOME OF D'SPARIL"},
    {"M_EPI4", "THE OSSUARY"}, {"M_EPI5", "THE STAGNANT DEMESNE"},
    {"M_JKILL", "THOU NEEDETH A WET-NURSE"}, {"M_ROUGH", "YELLOWBELLIES-R-US"}, {"M_HURT", "BRINGEST THEM ONETH"},
    {"M_ULTRA", "THOU ART A SMITE-MEISTER"}, {"M_NMARE", "BLACK PLAGUE POSSESSES THEE"},
    {"M_ENDGAM", "END GAME"}, {"M_MESSG", "MESSAGES"}, {"M_DETAIL", "DETAIL"}, {"M_SCRNSZ", "SCREEN SIZE"},
    {"M_MSENS", "MOUSE SENSITIVITY"}, {"M_SVOL", "SOUND VOLUME"}, {"M_SFXVOL", "SFX VOLUME"}, {"M_MUSVOL", "MUSIC VOLUME"}}

procedure heretic_menus()
    sequence main = {{"M_NGAME", 'n', IT_ACTION}, {"M_OPTION", 'o', IT_ACTION}, {"M_LOADG", 'l', IT_ACTION},
                     {"M_SAVEG", 's', IT_ACTION}, {"M_RDTHIS", 'i', IT_ACTION}, {"M_QUITG", 'q', IT_ACTION}}
    has_readthis = 1
    menus[M_MAIN] = {"", 0, 0, 110, 56, main, 0}
    sequence eps = {{"M_EPI1", 'c', IT_ACTION}, {"M_EPI2", 'h', IT_ACTION}, {"M_EPI3", 't', IT_ACTION}}
    if lump_find("E4M1") then eps = append(eps, {"M_EPI4", 'o', IT_ACTION}) end if
    if lump_find("E5M1") then eps = append(eps, {"M_EPI5", 's', IT_ACTION}) end if
    menus[M_EPISODE] = {"", 0, 0, 80, 50, eps, M_MAIN}
    menus[M_SKILL][1] = ""  menus[M_SKILL][4] = 38  menus[M_SKILL][5] = 30
    menus[M_OPTIONS][1] = ""  menus[M_OPTIONS][4] = 88  menus[M_OPTIONS][5] = 12
    menus[M_EXTRA][1] = ""  menus[M_EXTRA][4] = 70  menus[M_EXTRA][5] = 40
    menus[M_SOUND][1] = ""  menus[M_SOUND][4] = 80  menus[M_SOUND][5] = 50
    menus[M_LOAD][1] = ""  menus[M_LOAD][4] = 70  menus[M_LOAD][5] = 30
    menus[M_SAVE][1] = ""  menus[M_SAVE][4] = 70  menus[M_SAVE][5] = 30
    for m = 1 to length(menus) do
        for i = 1 to length(menus[m][6]) do
            sequence it = menus[m][6][i]
            if length(it) < 4 then
                sequence t = ""
                for k = 1 to length(H_LABELS) do
                    if equal(H_LABELS[k][1], it[1]) then t = H_LABELS[k][2] exit end if
                end for
                it = append(it, t)
            end if
            it[4] = upper(it[4])
            menus[m][6][i] = it
        end for
    end for
end procedure

------------------------------------------------------------------ config file
constant CFGFILE = "eudoom.cfg"

global procedure load_config()
    object c = load(CFGFILE)
    if sequence(c) and c[1] = 1 and sequence(c[2]) and length(c[2]) >= 7 then
        sequence v = c[2]
        screenblocks = v[1]  detail_low = v[2]  sfx_volume = v[3]  mus_volume = v[4]
        mouse_sens = v[5]  show_messages = v[6]  gamma_level = v[7]
        if length(v) >= 13 then
            want_fullscreen = v[8]  freeaim = v[9]  invert_mouse = v[10]  autoaim = v[11]
            crosshair = v[12]  always_run = v[13]
        end if
    end if
    set_view_size(screenblocks, detail_low)
end procedure

global procedure save_config()
    dump({screenblocks, detail_low, sfx_volume, mus_volume, mouse_sens, show_messages, gamma_level,
          want_fullscreen, freeaim, invert_mouse, autoaim, crosshair, always_run}, CFGFILE)
end procedure

------------------------------------------------------------------ gamma
sequence gamma_cache = {}, gamma_src = {}
integer gamma_cache_level = -1
constant GAMMA_EXP = {1.0, 0.85, 0.72, 0.61, 0.52}

global function gamma_palette(sequence pal)
    if gamma_level = 0 then return pal end if
    if gamma_cache_level = gamma_level and equal(gamma_src, pal) then return gamma_cache end if
    sequence out = pal
    atom g = GAMMA_EXP[gamma_level + 1]
    for i = 1 to 256 do
        integer c = pal[i]
        sequence ch = {floor(c/65536), and_bits(floor(c/256), 255), and_bits(c, 255)}
        for k = 1 to 3 do ch[k] = floor(255*power(ch[k]/255, g) + 0.5) end for
        out[i] = ch[1]*65536 + ch[2]*256 + ch[3]
    end for
    gamma_cache = out
    gamma_src = pal
    gamma_cache_level = gamma_level
    return out
end function

------------------------------------------------------------------ helpers
-- save games live in saves/<wad set>/ next to the program; the set is named after the IWAD and any PWADs
global sequence save_dir = "", save_set = ""

function wad_key(sequence path)
    sequence b = lower(path)
    for i = length(b) to 1 by -1 do
        if b[i] = '/' or b[i] = '\\' then b = b[i+1..$] exit end if
    end for
    if length(b) > 4 and equal(b[$-3..$], ".wad") then b = b[1..$-4] end if
    for i = 1 to length(b) do
        integer c = b[i]
        if not ((c >= 'a' and c <= 'z') or (c >= '0' and c <= '9') or c = '-' or c = '_') then b[i] = '_' end if
    end for
    return b
end function

-- returns "" or a warning about where saves had to go
global function set_save_dir(sequence base, sequence wadfiles)
    save_set = ""
    for i = 1 to length(wadfiles) do
        if i > 1 then save_set &= '+' end if
        save_set &= wad_key(wadfiles[i])
    end for
    if length(save_set) > 100 then save_set = save_set[1..100] end if
    if length(base) = 0 then base = current_dir() end if
    sequence warn = ""
    sequence dir = base & SLASH & "saves" & SLASH & save_set
    if not file_exists(dir) then
        if create_directory(dir, 493, 1) = 0 or not file_exists(dir) then
            -- can't write next to the program: try the current folder
            warn = "could not create " & dir
            dir = current_dir() & SLASH & "saves" & SLASH & save_set
            if not file_exists(dir) and (create_directory(dir, 493, 1) = 0 or not file_exists(dir)) then
                warn &= " or " & dir & "; saving in " & current_dir()
                dir = current_dir()
            else
                warn &= "; using " & dir
            end if
        end if
    end if
    save_dir = dir & SLASH
    return warn
end function

function slot_file(integer i)
    return save_dir & sprintf("eudoomsv%d.dsg", i - 1)
end function

procedure read_slots()
    for i = 1 to 6 do
        slot_desc[i] = ""
        object c = load(slot_file(i))
        if sequence(c) and c[1] = 1 and sequence(c[2]) and length(c[2]) >= 2 then slot_desc[i] = c[2][2] end if
    end for
end procedure

procedure start_message(sequence text, integer yn, integer action)
    msg_box = text
    msg_needs_yn = yn
    msg_action = action
end procedure

procedure set_menu(integer id)
    last_on[menu_id] = item_on
    menu_id = id
    item_on = last_on[id]
    if id = M_LOAD or id = M_SAVE then read_slots() end if
end procedure

global procedure menu_open()
    menu_active = 1
    menu_id = M_MAIN
    item_on = last_on[M_MAIN]
    sfx("swtchn")
end procedure

global procedure menu_close()
    last_on[menu_id] = item_on
    menu_active = 0
    save_editing = 0
end procedure

procedure do_save(integer slot, sequence desc)
    if dump(save_game_state(desc), slot_file(slot)) = 0 then
        show_msg("Couldn't save: can't write " & slot_file(slot))
        puts(2, "Couldn't write save file " & slot_file(slot) & "\n")
        return
    end if
    quickslot = slot
    show_msg("Game saved.")
end procedure

procedure do_load(integer slot)
    object c = load(slot_file(slot))
    if sequence(c) and c[1] = 1 and load_game_state(c[2]) then
        quickslot = slot
        show_msg("Game loaded.")
    end if
end procedure

procedure new_game(integer ep, integer sk)
    skill = sk
    menu_close()
    game_start_new(ep, 1)
end procedure

------------------------------------------------------------------ public actions (also bound to F-keys)
global procedure menu_open_at(integer id)
    if not menu_active then
        menu_active = 1
        sfx("swtchn")
    end if
    menu_id = M_MAIN
    set_menu(id)
end procedure

global procedure menu_help()      menu_open_at(M_READ1)  end procedure
global procedure menu_savegame()  
    if not usergame or gamestate != GS_LEVEL then sfx("oof") return end if
    menu_open_at(M_SAVE)
end procedure
global procedure menu_loadgame()  menu_open_at(M_LOAD)   end procedure
global procedure menu_soundvol()  menu_open_at(M_SOUND)  end procedure

global procedure menu_quicksave()
    if not usergame or gamestate != GS_LEVEL then
        sfx("oof")
        return
    end if
    if quickslot = 0 then
        menu_open_at(M_SAVE)
    else
        read_slots()
        sequence d = slot_desc[quickslot]
        if length(d) = 0 then d = "QUICKSAVE" end if
        do_save(quickslot, d)
        sfx("swtchx")
    end if
end procedure

global procedure menu_quickload()
    if quickslot = 0 then
        menu_open_at(M_LOAD)
    else
        menu_active = 1
        start_message("Quickload the last saved game?\n\nPress Y or N.", 1, MA_QUICKLOAD)
    end if
end procedure

global procedure menu_endgame()
    if not usergame or gamestate = GS_TITLE then
        sfx("oof")
        return
    end if
    menu_active = 1
    start_message("Are you sure you want to\nend the game?\n\nPress Y or N.", 1, MA_ENDGAME)
end procedure

global procedure menu_quit()
    menu_active = 1
    if heretic then
        start_message(H_QUIT_MESSAGES[rand(length(H_QUIT_MESSAGES))] & "\n\n(PRESS Y TO QUIT.)", 1, MA_QUIT)
    else
        start_message(QUIT_MESSAGES[rand(length(QUIT_MESSAGES))] & "\n\n(Press Y to quit.)", 1, MA_QUIT)
    end if
end procedure

global procedure toggle_messages()
    show_messages = not show_messages
    if show_messages then show_msg("Messages ON") else show_msg("Messages OFF") end if
    save_config()
end procedure

global procedure toggle_detail()
    set_view_size(screenblocks, not detail_low)
    if detail_low then show_msg("Low detail") else show_msg("High detail") end if
    save_config()
end procedure

global procedure change_screen_size(integer d)
    integer b = screenblocks + d
    if b < 3 or b > 11 then return end if
    set_view_size(b, detail_low)
    reset_border()
    sfx("stnmov")
    save_config()
end procedure

global procedure cycle_gamma()
    gamma_level = remainder(gamma_level + 1, 5)
    if gamma_level = 0 then show_msg("Gamma correction OFF") else show_msg(sprintf("Gamma correction level %d", gamma_level)) end if
    save_config()
end procedure

------------------------------------------------------------------ activation
procedure slider(integer dir)
    if menu_id = M_OPTIONS then
        if item_on = 4 then
            change_screen_size(dir)
            return
        elsif item_on = 6 then
            mouse_sens += dir
            if mouse_sens < 0 then mouse_sens = 0 elsif mouse_sens > 9 then mouse_sens = 9 end if
        end if
    elsif menu_id = M_SOUND then
        if item_on = 1 then
            sfx_volume += dir
            if sfx_volume < 0 then sfx_volume = 0 elsif sfx_volume > 15 then sfx_volume = 15 end if
        elsif item_on = 3 then
            mus_volume += dir
            if mus_volume < 0 then mus_volume = 0 elsif mus_volume > 15 then mus_volume = 15 end if
        end if
    end if
    sfx("stnmov")
    save_config()
end procedure

procedure activate()
    sequence it = menus[menu_id][6][item_on]
    if it[3] = IT_SLIDER then
        slider(1)
        return
    end if
    switch menu_id do
        case M_MAIN then
            sequence p = it[1]
            sfx("pistol")
            if equal(p, "M_NGAME") then
                if commercial then
                    chosen_episode = 1
                    set_menu(M_SKILL)
                else
                    set_menu(M_EPISODE)
                end if
            elsif equal(p, "M_OPTION") then
                set_menu(M_OPTIONS)
            elsif equal(p, "M_LOADG") then
                set_menu(M_LOAD)
            elsif equal(p, "M_SAVEG") then
                if not usergame or gamestate != GS_LEVEL then
                    start_message("You can't save when you\naren't playing!\n\nPress a key.", 0, MA_NONE)
                    return
                end if
                set_menu(M_SAVE)
            elsif equal(p, "M_RDTHIS") then
                set_menu(M_READ1)
            elsif equal(p, "M_QUITG") then
                menu_quit()
            end if
        case M_EPISODE then
            sfx("pistol")
            if item_on > 1 and lump_find(sprintf("E%dM1", item_on)) = 0 then
                if heretic then
                    start_message("ONLY AVAILABLE IN THE\nREGISTERED VERSION", 0, MA_NONE)
                else
                start_message("This is the shareware version\nof DOOM. You need the full game\nto play this episode.\n\nPress a key.", 0, MA_NONE)
                end if
                return
            end if
            chosen_episode = item_on
            set_menu(M_SKILL)
        case M_SKILL then
            sfx("pistol")
            if item_on = 5 then
                start_message("Are you sure? This skill level\nisn't even remotely fair.\n\nPress Y or N.", 1, MA_NIGHTMARE)
                return
            end if
            new_game(chosen_episode, item_on)
        case M_OPTIONS then
            sfx("pistol")
            switch item_on do
                case 1 then menu_endgame()
                case 2 then toggle_messages()
                case 3 then toggle_detail()
                case 8 then set_menu(M_SOUND)
                case 9 then set_menu(M_EXTRA)
            end switch
        case M_EXTRA then
            sfx("pistol")
            switch item_on do
                case 1 then want_fullscreen = not want_fullscreen
                case 2 then
                    freeaim = not freeaim
                    if freeaim then show_msg("Mouse look ON") else show_msg("Mouse look OFF") end if
                case 3 then invert_mouse = not invert_mouse
                case 4 then autoaim = not autoaim
                case 5 then crosshair = not crosshair
                case 6 then always_run = not always_run
            end switch
            save_config()
        case M_LOAD then
            if length(slot_desc[item_on]) = 0 then return end if
            sfx("pistol")
            menu_close()
            do_load(item_on)
        case M_SAVE then
            sfx("pistol")
            save_editing = 1
            save_old = slot_desc[item_on]
            save_text = slot_desc[item_on]
        case M_READ1 then
            sfx("pistol")
            if lump_find("HELP1") and lump_find("HELP2") then set_menu(M_READ2) else menu_close() end if
        case M_READ2 then
            sfx("pistol")
            menu_close()
    end switch
end procedure

procedure message_response(integer yes)
    integer a = msg_action
    msg_box = ""
    msg_action = MA_NONE
    if not yes then
        if a = MA_QUIT or a = MA_ENDGAME or a = MA_QUICKLOAD then menu_close() end if
        return
    end if
    switch a do
        case MA_NIGHTMARE then new_game(chosen_episode, 5)
        case MA_ENDGAME then
            menu_close()
            start_title()
        case MA_QUIT then
            sound_start(QUIT_SOUNDS[rand(length(QUIT_SOUNDS))], 1, 1)
            quit_requested = 1
        case MA_QUICKLOAD then
            menu_close()
            do_load(quickslot)
    end switch
end procedure

-- feed a key-down scancode to the menu; returns 1 if the menu used it
global function menu_key(integer sc, integer ch)
    if length(msg_box) then
        if msg_needs_yn then
            if sc = K_Y then message_response(1)
            elsif sc = K_N or sc = K_ESC then message_response(0)
            else return 1 end if
        else
            msg_box = ""
            if not menu_active then return 1 end if
        end if
        sfx("swtchx")
        return 1
    end if
    if not menu_active then return 0 end if
    if save_editing then
        if sc = K_ESC then
            save_editing = 0
            slot_desc[item_on] = save_old
        elsif sc = K_ENTER or sc = K_KPENTER then
            if length(save_text) then
                save_editing = 0
                do_save(item_on, save_text)
                menu_close()
            end if
        elsif sc = K_BACK then
            if length(save_text) then save_text = save_text[1..$-1] end if
        elsif ch >= 32 and ch < 127 and length(save_text) < 23 then
            sequence t = save_text & upper(ch)
            if text_width(t) < 184 then save_text = t end if
        end if
        return 1
    end if
    sequence items = menus[menu_id][6]
    switch sc do
        case K_DOWN then
            for k = 1 to length(items) do
                item_on = remainder(item_on, length(items)) + 1
                if items[item_on][3] != IT_SPACE then exit end if
            end for
            sfx("pstop")
        case K_UP then
            for k = 1 to length(items) do
                item_on -= 1
                if item_on < 1 then item_on = length(items) end if
                if items[item_on][3] != IT_SPACE then exit end if
            end for
            sfx("pstop")
        case K_LEFT then
            if items[item_on][3] = IT_SLIDER then slider(-1) elsif menu_id = M_EXTRA then activate() end if
        case K_RIGHT then
            if items[item_on][3] = IT_SLIDER then slider(1) elsif menu_id = M_EXTRA then activate() end if
        case K_ENTER, K_KPENTER then
            activate()
        case K_ESC then
            menu_close()
            sfx("swtchx")
        case K_BACK then
            integer prev = menus[menu_id][7]
            if menu_id = M_SKILL and commercial then prev = M_MAIN end if
            if prev then
                set_menu(prev)
                sfx("swtchn")
            end if
        case else
            if (ch >= 'a' and ch <= 'z') or (ch >= '0' and ch <= '9') then
                for k = item_on + 1 to item_on + length(items) do
                    integer i = remainder(k - 1, length(items)) + 1
                    if items[i][2] = ch then
                        item_on = i
                        sfx("pstop")
                        exit
                    end if
                end for
            end if
    end switch
    return 1
end function

global procedure menu_tic()
    skull_tics -= 1
    if skull_tics <= 0 then
        skull_frame = 1 - skull_frame
        skull_tics = 8
    end if
end procedure

------------------------------------------------------------------ drawing
function onoff(integer v)
    if v then return "ON" end if
    return "OFF"
end function

function item_label(integer id, integer i, sequence txt)
    if id != M_EXTRA then return txt end if
    sequence vals = {want_fullscreen, freeaim, invert_mouse, autoaim, crosshair, always_run}
    return txt & ": " & onoff(vals[i])
end function
procedure draw_thermo(integer x, integer y, integer width, integer dot)
    integer xx = x
    draw_patch(lump_find("M_THERML"), xx, y)
    xx += 8
    for i = 1 to width do
        draw_patch(lump_find("M_THERMM"), xx, y)
        xx += 8
    end for
    draw_patch(lump_find("M_THERMR"), xx, y)
    draw_patch(lump_find("M_THERMO"), x + 8 + dot*8, y)
end procedure

procedure draw_centered_text(sequence s, integer y)
    sequence lines = {}, cur = ""
    for i = 1 to length(s) do
        if s[i] = '\n' then lines = append(lines, cur) cur = "" else cur &= s[i] end if
    end for
    lines = append(lines, cur)
    if y < 0 then y = floor(100 - length(lines)*8/2) end if
    for i = 1 to length(lines) do
        draw_text(lines[i], floor(160 - text_width(lines[i])/2), y)
        y += 8
    end for
end procedure


-- Heretic's slider (mn_menu.c DrawSlider): left end, alternating middles, right end, knob
procedure h_slider(integer x, integer y, integer width, integer slot)
    x += 24
    y += 2
    draw_patch(lump_find("M_SLDLT"), x - 32, y)
    for i = 0 to width - 1 do
        if and_bits(i, 1) then draw_patch(lump_find("M_SLDMD2"), x + i*8, y) else draw_patch(lump_find("M_SLDMD1"), x + i*8, y) end if
    end for
    draw_patch(lump_find("M_SLDRT"), x + width*8, y)
    draw_patch(lump_find("M_SLDKB"), x + 4 + slot*8, y + 7)
end procedure

integer h_menutics = 0
procedure heretic_menu_draw()
    sequence m = menus[menu_id]
    if menu_id = M_READ1 or menu_id = M_READ2 then
        sequence page = "HELP1"
        if menu_id = M_READ2 then page = "HELP2" end if
        draw_screen(lump_find(page))
        return
    end if
    h_menutics += 1
    integer x = m[4], y = m[5]
    sequence items = m[6]
    if menu_id = M_MAIN then
        draw_patch(lump_find("M_HTIC"), 88, 0)
        integer fr = remainder(floor(h_menutics/3), 18)
        draw_patch(lump_find(sprintf("M_SKL%02d", 17 - fr)), 40, 10)
        draw_patch(lump_find(sprintf("M_SKL%02d", fr)), 232, 10)
    end if
    if menu_id = M_LOAD or menu_id = M_SAVE then
        sequence ttl = "LOAD GAME"
        if menu_id = M_SAVE then ttl = "SAVE GAME" end if
        draw_big_text(ttl, floor(160 - big_text_width(ttl)/2), 10)
        for i = 1 to 6 do
            integer yy = y + (i-1)*20
            draw_patch(lump_find("M_FSLOT"), x, yy)
            sequence d = slot_desc[i]
            if save_editing and i = item_on then
                draw_text(save_text & "[", x + 5, yy + 5)
            elsif length(d) then
                draw_text(d, x + 5, yy + 5)
            end if
        end for
    else
        for i = 1 to length(items) do
            if items[i][3] = IT_SPACE then continue end if
            sequence t = items[i][4]
            if menu_id = M_OPTIONS and i = 2 then t &= " : " & onoff(show_messages) end if
            if menu_id = M_OPTIONS and i = 3 then
                if detail_low then t &= " : LOW" else t &= " : HIGH" end if
            end if
            if menu_id = M_EXTRA then t = upper(item_label(menu_id, i, t)) end if
            draw_big_text(t, x, y + (i-1)*20)
        end for
        if menu_id = M_OPTIONS then
            h_slider(x, y + 20*4, 9, screenblocks - 3)
            h_slider(x, y + 20*6, 10, mouse_sens)
        elsif menu_id = M_SOUND then
            h_slider(x, y + 20, 16, sfx_volume)
            h_slider(x, y + 20*3, 16, mus_volume)
        end if
    end if
    -- the selector gem
    if skull_frame then
        draw_patch(lump_find("M_SLCTR2"), x - 28, y - 1 + (item_on - 1)*20)
    else
        draw_patch(lump_find("M_SLCTR1"), x - 28, y - 1 + (item_on - 1)*20)
    end if
end procedure

global procedure menu_draw()
    if paused and not menu_active and gamestate = GS_LEVEL then
        if heretic then draw_patch(lump_find("PAUSED"), 160, 70) else draw_patch(lump_find("M_PAUSE"), 126, 4 + VOY) end if
    end if
    if length(msg_box) then
        draw_centered_text(msg_box, -1)
        return
    end if
    if not menu_active then return end if
    if heretic then
        heretic_menu_draw()
        return
    end if
    sequence m = menus[menu_id]
    if menu_id = M_READ1 or menu_id = M_READ2 then
        sequence page = "HELP"
        if lump_find("HELP2") then
            if menu_id = M_READ1 then page = "HELP2" else page = "HELP1" end if
        elsif lump_find("HELP1") then
            page = "HELP1"
        end if
        draw_patch(lump_find(page), 0, 0)
        return
    end if
    if length(m[1]) then draw_patch(lump_find(m[1]), m[2], m[3]) end if
    if menu_id = M_SKILL then draw_patch(lump_find("M_SKILL"), 54, 38) end if
    integer x = m[4], y = m[5]
    sequence items = m[6]
    if menu_id = M_LOAD or menu_id = M_SAVE then
        for i = 1 to 6 do
            integer yy = y + (i-1)*16
            draw_patch(lump_find("M_LSLEFT"), x - 8, yy + 7)
            for k = 0 to 23 do draw_patch(lump_find("M_LSCNTR"), x + k*8, yy + 7) end for
            draw_patch(lump_find("M_LSRGHT"), x + 24*8, yy + 7)
            sequence d = slot_desc[i]
            if save_editing and i = item_on then
                d = save_text
                draw_text(d, x, yy)
                draw_text("_", x + text_width(d), yy)
            elsif length(d) then
                draw_text(d, x, yy)
            elsif menu_id = M_LOAD then
                draw_text("empty slot", x, yy)
            end if
        end for
    else
        for i = 1 to length(items) do
            if length(items[i][1]) then
                draw_patch(lump_find(items[i][1]), x, y + (i-1)*16)
            elsif length(items[i]) >= 4 then
                draw_text(item_label(menu_id, i, items[i][4]), x, y + (i-1)*16 + 4)
            end if
        end for
    end if
    if menu_id = M_OPTIONS then
        if show_messages then draw_patch(lump_find("M_MSGON"), x + 120, y + 16) else draw_patch(lump_find("M_MSGOFF"), x + 120, y + 16) end if
        if detail_low then draw_patch(lump_find("M_GDLOW"), x + 175, y + 32) else draw_patch(lump_find("M_GDHIGH"), x + 175, y + 32) end if
        draw_thermo(x, y + 16*4, 9, screenblocks - 3)
        draw_thermo(x, y + 16*6, 10, mouse_sens)
    elsif menu_id = M_SOUND then
        draw_thermo(x, y + 16, 16, sfx_volume)
        draw_thermo(x, y + 16*3, 16, mus_volume)
    end if
    -- skull cursor
    if skull_frame then
        draw_patch(lump_find("M_SKULL2"), x - 32, y - 5 + (item_on - 1)*16)
    else
        draw_patch(lump_find("M_SKULL1"), x - 32, y - 5 + (item_on - 1)*16)
    end if
end procedure
