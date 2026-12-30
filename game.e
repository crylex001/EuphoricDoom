-- game.e : Euphoria DOOM game simulation (35 Hz tics)
include std/math.e
include std/sort.e
include std/text.e
include std/map.e
include wad.e
include gfx.e
include level.e
include render.e
include sound.e
include defs.e
include music.e

global constant TICRATE = 35
global constant GS_TITLE = 1, GS_LEVEL = 2, GS_INTER = 3, GS_FINALE = 4

global integer gamestate = GS_TITLE, skill = 3, commercial = 0, episode = 1, gamemap = 1
global integer leveltime = 0, automap = 0, godmode = 0, noclip = 0, allmap = 0
global integer show_messages = 1, wipe_request = 0, usergame = 0
global sequence title_page = "TITLEPIC"
integer title_tics = 0, title_idx = 0
constant AMW = 320, AMCX = 160
integer AMH = 168, AMCY = 84
global sequence msg_text = ""
integer msg_tics = 0, exit_pending = 0, inter_tics = 0, finale_tics = 0, secret_exit = 0
integer finale_stage = 0, finale_mid = 0
sequence finale_text = "", finale_flat = "FLOOR4_8"
constant EP_TEXT = {
    "The Phobos bases are silent at last.\n\nBut the trail of the invasion leads on\nto Deimos -- and whatever is waiting\nthere.",
    "Deimos was only a gateway.\n\nBeyond it the ground burns red and the\nsky is wrong. Hell itself lies ahead.",
    "The great spider is dead and the gate\nis sealed behind you.\n\nFor now, the demons are beaten.",
    "The last of the hellspawn has fallen.\n\nEarth is safe -- this time."}
constant EP_FLAT = {"FLOOR4_8", "SFLR6_1", "MFLR8_4", "MFLR8_3"}
global integer total_kills = 0, total_items = 0, total_secrets = 0, kills = 0, items = 0, secrets = 0
integer next_e = 1, next_m = 1

-- player
global atom pl_x = 0, pl_y = 0, pl_z = 0, pl_ang = 0, pl_viewz = 41, pl_pitch = 0
-- ZDoom-style options: free look/aim with the mouse, autoaim help, crosshair
global integer freeaim = 1, autoaim = 1, crosshair = 1
global constant MAXPITCH = 0.55       -- radians (about 31 degrees), the y-shearing limit
atom pl_momx = 0, pl_momy = 0, pl_momz = 0, pl_viewheight = 41, pl_deltaview = 0, pl_bob = 0
atom pl_floorz = 0, pl_ceilz = 0
global integer pl_health = 100, pl_armor = 0, pl_armortype = 0, pl_dead = 0, pl_weapon = 2
integer pl_pending = 2, pl_refire = 0, pl_usedown = 0, pl_attackdown = 0, pl_damagecount = 0
integer pl_bonuscount = 0, pl_attacker = 0, pl_backpack = 0, pl_reaction = 0, pl_secsound = 0
global sequence pl_ammo = {50, 0, 0, 0}, pl_maxammo = {200, 50, 300, 50}
global sequence pl_weapons = {1, 1, 0, 0, 0, 0, 0, 0, 0}, pl_keys = {0, 0, 0, 0, 0, 0}
sequence pl_powers = {0, 0, 0, 0, 0, 0, 0, 0}
-- Heretic: inventory counts per artifact, selected slot, inventory bar timer, flight control
global sequence pl_inv = repeat(0, 10)
global integer pl_invsel = 1, inv_tics = 0
atom pl_startx = 0, pl_starty = 0, pl_startang = 0
-- effect sprites (Doom's or Heretic's)
sequence puff_spr = "PUFF", puff_seq = SEQ_PUFF, blood_spr = "BLUD", fog_spr = "TFOG", fog_seq = SEQ_TFOG
sequence boss_spots = {}, pod_gens = {}, scroll_lines = {}, scroll_secs = {}

-- player weapon sprite (psprite)
integer psp_state = 0, psp_idx = 0, psp_tics = 0, flash_idx = 0, flash_tics = 0
atom psp_sx = 1, psp_sy = 32
sequence psp_spr = "PISG", flash_seq = {}
integer psp_frame = 'A'

-- status face
integer face_tics = 0, face_count = 0, face_rampage = 0, face_lasthealth = 100, face_grin = 0
sequence face_name = "STFST01"

-- world
global sequence mobjs = {}
sequence spechit = {}
sequence movers = {}, sec_mover = {}, lights = {}, sec_sound = {}, sec_soundtarget = {}
sequence buttons = {}  -- {side, field, tex, tics}
sequence walk_lines = {}

constant MAXRANGE = 2048, MELEERANGE = 64
sequence KEYMSG_DOOR = {"You need a blue key to open this door", "You need a yellow key to open this door",
    "You need a red key to open this door"}
sequence KEYMSG_OBJ = {"You need a blue key to activate this object", "You need a yellow key to activate this object",
    "You need a red key to activate this object"}
sequence BACKPACK_AMMO = {10, 4, 20, 1}
constant SECRET_RETURN = {4, 6, 7, 3}
-- Heretic: where the secret level of each episode returns to
constant H_SECRET_FROM = {6, 4, 4, 4, 3}

-- switch the game rules to Heretic (called once at startup, after the WADs are loaded)
global procedure game_use_heretic()
    use_heretic_defs()
    puff_spr = "PUF2"  puff_seq = HSEQ_PUFF_WAND  blood_spr = "BLOD"  fog_spr = "TELE"  fog_seq = HSEQ_TFOG
    KEYMSG_DOOR = {"YOU NEED A BLUE KEY TO OPEN THIS DOOR", "YOU NEED A YELLOW KEY TO OPEN THIS DOOR",
        "YOU NEED A GREEN KEY TO OPEN THIS DOOR"}
    KEYMSG_OBJ = KEYMSG_DOOR
    BACKPACK_AMMO = H_BAGAMMO
    title_page = "TITLE"
    AMH = 158  AMCY = 79
end procedure


------------------------------------------------------------------- helpers
function prnd()
    return rand(256) - 1
end function

function mx(atom a, atom b)
    if a > b then return a end if
    return b
end function

function mn(atom a, atom b)
    if a < b then return a end if
    return b
end function

function approx_dist(atom dx, atom dy)
    dx = abs(dx)  dy = abs(dy)
    return dx + dy - mn(dx, dy)/2
end function

function norm_ang(atom a)
    while a > PI do a -= 2*PI end while
    while a <= -PI do a += 2*PI end while
    return a
end function

global procedure show_msg(sequence s)
    if not show_messages and not equal(s, "Messages OFF") then return end if
    msg_text = s
    msg_tics = 4*TICRATE
end procedure

global procedure sfx(sequence name)
    sound_start(name, 1, 1)
end procedure

procedure sfx_at(sequence name, atom x, atom y, integer origin)
    atom d = approx_dist(x - pl_x, y - pl_y)
    atom v = 1
    if d > 160 then v = 1 - (d - 160)/1040 end if
    sound_start(name, v, origin)
end procedure

function line_side(integer li, atom x, atom y)
    atom lx = vert_x[ln_v1[li]], ly = vert_y[ln_v1[li]]
    atom ldx = vert_x[ln_v2[li]] - lx, ldy = vert_y[ln_v2[li]] - ly
    if ldx*(y - ly) - ldy*(x - lx) < 0 then return 0 end if
    return 1
end function

-- fraction along AB where it crosses segment CD, or -1
function seg_cross(atom ax, atom ay, atom bx, atom bey, atom cx, atom cy, atom dx, atom dy)
    atom rx = bx - ax, ry = bey - ay, sx = dx - cx, sy = dy - cy
    atom den = rx*sy - ry*sx
    if den = 0 then return -1 end if
    atom t = ((cx - ax)*sy - (cy - ay)*sx)/den
    atom u = ((cx - ax)*ry - (cy - ay)*rx)/den
    if t >= 0 and t <= 1 and u >= 0 and u <= 1 then return t end if
    return -1
end function

function line_hits(atom x1, atom y1, atom x2, atom y2)
    -- sorted {t, line} of all linedefs crossed by segment
    sequence hits = {}
    atom bx1 = mn(x1, x2), bx2 = mx(x1, x2), by1 = mn(y1, y2), by2 = mx(y1, y2)
    for li = 1 to length(ln_v1) do
        if ln_maxx[li] < bx1 or ln_minx[li] > bx2 or ln_maxy[li] < by1 or ln_miny[li] > by2 then continue end if
        atom t = seg_cross(x1, y1, x2, y2, vert_x[ln_v1[li]], vert_y[ln_v1[li]], vert_x[ln_v2[li]], vert_y[ln_v2[li]])
        if t >= 0 then hits = append(hits, {t, li}) end if
    end for
    return sort(hits)
end function

function open_top(integer li)
    return mn(sec_ceil[ln_front[li]], sec_ceil[ln_back[li]])
end function

function open_bot(integer li)
    return mx(sec_floor[ln_front[li]], sec_floor[ln_back[li]])
end function

------------------------------------------------------------------- mobjs
function alloc_mobj()
    for i = 1 to length(mobjs) do
        if mobjs[i][MO_REMOVED] and mobjs[i][MO_CLASS] = C_FX then return i end if
    end for
    mobjs = append(mobjs, 0)
    return length(mobjs)
end function

function make_mobj(integer typ, integer class, atom x, atom y, atom z, atom ang, sequence spr)
    sequence m = repeat(0, MO_N)
    m[MO_TYPE] = typ  m[MO_CLASS] = class  m[MO_X] = x  m[MO_Y] = y  m[MO_Z] = z  m[MO_ANG] = ang
    m[MO_SPR] = spr  m[MO_SEQ] = {}  m[MO_RADIUS] = 20  m[MO_HEIGHT] = 16  m[MO_MOVEDIR] = 8
    m[MO_SEC] = point_sector(x, y)
    m[MO_FLOORZ] = sec_floor[m[MO_SEC]]
    m[MO_CEILZ] = sec_ceil[m[MO_SEC]]
    return m
end function

procedure enter_frame(integer i, integer idx)
    for guard = 1 to 20 do
        sequence seq = mobjs[i][MO_SEQ]
        if idx > length(seq) then
            seq_end(i)
            return
        end if
        sequence f = seq[idx]
        mobjs[i][MO_SIDX] = idx
        mobjs[i][MO_FRAME] = f[1]
        mobjs[i][MO_TICS] = f[2]
        mobjs[i][MO_BRIGHT] = f[4]
        integer st = mobjs[i][MO_STATE]
        if f[3] then do_action(i, f[3]) end if
        if mobjs[i][MO_REMOVED] then return end if
        -- action may have switched sequence; stop if so or if tics nonzero
        if mobjs[i][MO_STATE] != st or mobjs[i][MO_SIDX] != idx or not equal(mobjs[i][MO_SEQ], seq) then return end if
        if f[2] != 0 then return end if
        idx += 1
    end for
end procedure

procedure set_seq(integer i, sequence seq, integer state)
    mobjs[i][MO_SEQ] = seq
    mobjs[i][MO_STATE] = state
    if length(seq) = 0 then
        mobjs[i][MO_TICS] = -1
        return
    end if
    enter_frame(i, 1)
end procedure

procedure seq_end(integer i)
    integer cls = mobjs[i][MO_CLASS], st = mobjs[i][MO_STATE]
    if cls = C_MONSTER then
        sequence d = MONSTERS[mobjs[i][MO_DEF]]
        if st = S_SPAWN then
            set_seq(i, d[MD_SPAWN], S_SPAWN)
        elsif st = S_IDLE then
            set_seq(i, mobjs[i][MO_SEQ], S_IDLE)
        elsif st = S_DIE then
            mobjs[i][MO_TICS] = -1
        else
            set_seq(i, d[MD_CHASE], S_CHASE)
        end if
    elsif cls = C_MISSILE then
        if st = S_FLY then
            set_seq(i, mobjs[i][MO_SEQ], S_FLY)
        else
            mobjs[i][MO_REMOVED] = 1
        end if
    elsif cls = C_FX then
        mobjs[i][MO_REMOVED] = 1
    elsif cls = C_BARREL and st = S_DIE then
        mobjs[i][MO_REMOVED] = 1
    else
        set_seq(i, mobjs[i][MO_SEQ], st)
    end if
end procedure

procedure spawn_fx(sequence spr, sequence seq, atom x, atom y, atom z, atom momz)
    integer i = alloc_mobj()
    mobjs[i] = make_mobj(0, C_FX, x, y, z, 0, spr)
    mobjs[i][MO_MOMZ] = momz
    set_seq(i, seq, S_IDLE)
end procedure

sequence boss_targets = {}
integer boss_target_on = 0

procedure spawn_thing(integer typ, atom x, atom y, atom ang, integer flags, integer dropped)
    if spawn_thing_i(typ, x, y, ang, flags, dropped) then end if
end procedure

-- spawns a thing and returns its mobj index (0 if nothing was spawned)
function spawn_thing_i(integer typ, atom x, atom y, atom ang, integer flags, integer dropped)
    integer k
    atom a = ang*PI/180
    if heretic then
        if typ = 56 then
            boss_spots = append(boss_spots, {x, y, a})
            return 0
        elsif typ = 43 then
            pod_gens = append(pod_gens, {x, y})
            return 0
        end if
    elsif typ = 87 then
        boss_targets = append(boss_targets, {x, y})
        return 0
    end if
    -- monsters
    for d = 1 to length(MONSTERS) do
        if MONSTERS[d][MD_TYPE] = typ then
            sequence md = MONSTERS[d]
            integer mf = md[MD_FLAGS]
            if not and_bits(mf, MF_INVISIBLE) and lump_find(md[MD_SPR] & "A1") = 0 and lump_find(md[MD_SPR] & "A1D1") = 0
                and lump_find(md[MD_SPR] & "A2A8") = 0 and lump_find(md[MD_SPR] & "A0") = 0 then return 0 end if
            mobjs = append(mobjs, make_mobj(typ, C_MONSTER, x, y, 0, a, md[MD_SPR]))
            k = length(mobjs)
            mobjs[k][MO_DEF] = d
            mobjs[k][MO_HP] = md[MD_HP]
            mobjs[k][MO_RADIUS] = md[MD_RADIUS]
            mobjs[k][MO_HEIGHT] = md[MD_HEIGHT]
            mobjs[k][MO_SOLID] = 1
            mobjs[k][MO_FUZZ] = md[MD_FUZZ]
            mobjs[k][MO_REACT] = 8
            mobjs[k][MO_COUNTKILL] = not and_bits(mf, MF_NOCOUNT) and (heretic or typ != 3006) and typ > 0
            mobjs[k][MO_ROTATES] = 1
            if and_bits(flags, 8) then mobjs[k][MO_EXTRA] = X_AMBUSH end if
            mobjs[k][MO_Z] = mobjs[k][MO_FLOORZ]
            if md[MD_FLOAT] then mobjs[k][MO_Z] = mobjs[k][MO_FLOORZ] + 24 end if
            if and_bits(mf, MF_CEILING) then
                mobjs[k][MO_HANG] = 1
                mobjs[k][MO_Z] = mobjs[k][MO_CEILZ] - md[MD_HEIGHT]
            end if
            if and_bits(mf, MF_INVISIBLE) then
                mobjs[k][MO_SOLID] = 0
                mobjs[k][MO_SPR] = ""
            end if
            if mobjs[k][MO_COUNTKILL] then total_kills += 1 end if
            set_seq(k, md[MD_SPAWN], S_SPAWN)
            -- randomize start
            if mobjs[k][MO_TICS] > 0 then
                mobjs[k][MO_TICS] = 1 + remainder(prnd(), mobjs[k][MO_TICS])
            end if
            return k
        end if
    end for
    -- items
    for d = 1 to length(ITEMS) do
        if ITEMS[d][1] = typ then
            sequence it = ITEMS[d]
            mobjs = append(mobjs, make_mobj(typ, C_ITEM, x, y, 0, a, it[2]))
            k = length(mobjs)
            mobjs[k][MO_DEF] = d
            mobjs[k][MO_Z] = mobjs[k][MO_FLOORZ]
            mobjs[k][MO_DROPPED] = dropped
            if it[10] then total_items += 1 end if
            sequence seq = {}
            for f = 1 to length(it[3]) do
                integer br = (it[5] = 1) or (it[5] = 2 and f = 2)
                integer tt = it[4]
                if tt = 0 then tt = -1 end if
                seq = append(seq, {it[3][f], tt, 0, br})
            end for
            set_seq(k, seq, S_IDLE)
            return k
        end if
    end for
    -- decorations
    for d = 1 to length(DECOR) do
        if DECOR[d][1] = typ then
            sequence dc = DECOR[d]
            mobjs = append(mobjs, make_mobj(typ, C_DECOR, x, y, 0, a, dc[2]))
            k = length(mobjs)
            mobjs[k][MO_SOLID] = dc[5]
            mobjs[k][MO_RADIUS] = dc[8]
            mobjs[k][MO_HEIGHT] = 16
            if dc[7] < 0 then
                -- floats at a fixed height above the floor (Heretic key gizmo gems)
                mobjs[k][MO_HANG] = 1
                mobjs[k][MO_Z] = mobjs[k][MO_FLOORZ] - dc[7]
            elsif dc[7] then
                mobjs[k][MO_HANG] = 1
                mobjs[k][MO_Z] = mobjs[k][MO_CEILZ] - dc[7]
            else
                mobjs[k][MO_Z] = mobjs[k][MO_FLOORZ]
            end if
            sequence seq = {}
            for f = 1 to length(dc[3]) do
                integer t = dc[4]
                if t = 0 then t = -1 end if
                seq = append(seq, {dc[3][f], t, 0, dc[6]})
            end for
            set_seq(k, seq, S_IDLE)
            if heretic and typ >= 94 and typ <= 96 then spawn_thing(typ + 1000, x, y, ang, flags, 0) end if
            return k
        end if
    end for
    if typ = 2035 and heretic then
        -- Heretic's pod: bursts when shot
        mobjs = append(mobjs, make_mobj(typ, C_BARREL, x, y, 0, a, "PPOD"))
        k = length(mobjs)
        mobjs[k][MO_SOLID] = 1
        mobjs[k][MO_HP] = 45
        mobjs[k][MO_RADIUS] = 16
        mobjs[k][MO_HEIGHT] = 54
        mobjs[k][MO_Z] = mobjs[k][MO_FLOORZ]
        set_seq(k, HSEQ_POD, S_IDLE)
        return k
    end if
    if typ = 2035 then
        mobjs = append(mobjs, make_mobj(typ, C_BARREL, x, y, 0, a, "BAR1"))
        k = length(mobjs)
        mobjs[k][MO_SOLID] = 1
        mobjs[k][MO_HP] = 20
        mobjs[k][MO_RADIUS] = 10
        mobjs[k][MO_HEIGHT] = 42
        mobjs[k][MO_Z] = mobjs[k][MO_FLOORZ]
        set_seq(k, SEQ_BARREL, S_IDLE)
        return k
    end if
    return 0
end function

function shootable(integer i)
    if i = -1 then return not pl_dead end if
    if i < 1 or i > length(mobjs) then return 0 end if
    if mobjs[i][MO_REMOVED] then return 0 end if
    integer c = mobjs[i][MO_CLASS]
    if c = C_MONSTER then
        if and_bits(MONSTERS[mobjs[i][MO_DEF]][MD_FLAGS], MF_INVISIBLE) then return 0 end if
        return mobjs[i][MO_HP] > 0
    end if
    if c = C_BARREL then return mobjs[i][MO_HP] > 0 end if
    return 0
end function

-- {x, y, z, height, radius}
function tpos(integer t)
    if t = -1 then return {pl_x, pl_y, pl_z, 56, 16} end if
    return {mobjs[t][MO_X], mobjs[t][MO_Y], mobjs[t][MO_Z], mobjs[t][MO_HEIGHT], mobjs[t][MO_RADIUS]}
end function

------------------------------------------------------------------- collision
-- returns {ok, floorz, ceilz, dropoffz}
function check_position(integer self, atom x, atom y, atom radius, integer is_player, integer is_missile)
    integer sec = point_sector(x, y)
    atom floorz = sec_floor[sec], ceilz = sec_ceil[sec], dropz = floorz
    atom bx1 = x - radius, bx2 = x + radius, by1 = y - radius, by2 = y + radius
    spechit = {}
    if not (is_player and noclip) then
        for li = 1 to length(ln_v1) do
            if ln_maxx[li] <= bx1 or ln_minx[li] >= bx2 or ln_maxy[li] <= by1 or ln_miny[li] >= by2 then continue end if
            atom lx = vert_x[ln_v1[li]], ly = vert_y[ln_v1[li]]
            atom ldx = vert_x[ln_v2[li]] - lx, ldy = vert_y[ln_v2[li]] - ly
            -- box on one side of line?
            integer pos = 0, neg = 0
            sequence cxs = {bx1, bx2, bx1, bx2}, cys = {by1, by1, by2, by2}
            for c = 1 to 4 do
                atom cr = ldx*(cys[c] - ly) - ldy*(cxs[c] - lx)
                if cr > 0 then pos = 1 elsif cr < 0 then neg = 1 end if
            end for
            if not (pos and neg) then continue end if
            if ln_back[li] = 0 then return {0, floorz, ceilz, dropz} end if
            if not is_missile then
                if and_bits(ln_flags[li], ML_BLOCKING) then return {0, floorz, ceilz, dropz} end if
                if not is_player and and_bits(ln_flags[li], ML_BLOCKMONSTERS) then return {0, floorz, ceilz, dropz} end if
            end if
            atom ot = open_top(li), ob = open_bot(li)
            atom lowf = mn(sec_floor[ln_front[li]], sec_floor[ln_back[li]])
            if ot < ceilz then ceilz = ot end if
            if ob > floorz then floorz = ob end if
            if lowf < dropz then dropz = lowf end if
            if ln_special[li] then spechit &= li end if
        end for
    end if
    if not is_missile and not (is_player and noclip) then
        for i = 1 to length(mobjs) do
            if i = self or not mobjs[i][MO_SOLID] or mobjs[i][MO_REMOVED] then continue end if
            atom bd = mobjs[i][MO_RADIUS] + radius
            if abs(mobjs[i][MO_X] - x) >= bd or abs(mobjs[i][MO_Y] - y) >= bd then continue end if
            return {0, floorz, ceilz, dropz}
        end for
        if not is_player and not pl_dead then
            atom bd = 16 + radius
            if abs(pl_x - x) < bd and abs(pl_y - y) < bd then return {0, floorz, ceilz, dropz} end if
        end if
    end if
    return {1, floorz, ceilz, dropz}
end function

function thing_touches_sector(atom x, atom y, atom r, integer s)
    if point_sector(x, y) = s then return 1 end if
    sequence ls = sec_lines[s]
    for k = 1 to length(ls) do
        integer li = ls[k]
        if ln_maxx[li] < x - r or ln_minx[li] > x + r or ln_maxy[li] < y - r or ln_miny[li] > y + r then continue end if
        -- distance point to segment
        atom ax = vert_x[ln_v1[li]], ay = vert_y[ln_v1[li]]
        atom dx = vert_x[ln_v2[li]] - ax, dy = vert_y[ln_v2[li]] - ay
        atom l2 = dx*dx + dy*dy
        atom t = 0
        if l2 > 0 then t = ((x-ax)*dx + (y-ay)*dy)/l2 end if
        if t < 0 then t = 0 elsif t > 1 then t = 1 end if
        atom ex = ax + t*dx - x, ey = ay + t*dy - y
        if ex*ex + ey*ey < r*r then return 1 end if
    end for
    return 0
end function

-- would anything be crushed if sector s had the given floor/ceiling?
function sector_blocked(integer s, atom newfloor, atom newceil)
    if thing_touches_sector(pl_x, pl_y, 16, s) and newceil - mx(newfloor, pl_z) < 56 then return 1 end if
    for i = 1 to length(mobjs) do
        if mobjs[i][MO_REMOVED] then continue end if
        integer c = mobjs[i][MO_CLASS]
        if (c = C_MONSTER and mobjs[i][MO_HP] > 0) or c = C_BARREL then
            if thing_touches_sector(mobjs[i][MO_X], mobjs[i][MO_Y], mobjs[i][MO_RADIUS], s)
               and newceil - newfloor < mobjs[i][MO_HEIGHT] then return 1 end if
        end if
    end for
    return 0
end function

------------------------------------------------------------------- sight
function check_sight(atom x1, atom y1, atom z1, atom x2, atom y2, atom zbot, atom ztop)
    integer s1 = point_sector(x1, y1), s2 = point_sector(x2, y2)
    if rejected(s1, s2) then return 0 end if
    atom dist = sqrt((x2-x1)*(x2-x1) + (y2-y1)*(y2-y1))
    if dist < 1 then return 1 end if
    atom topslope = (ztop - z1)/dist, botslope = (zbot - z1)/dist
    atom bx1 = mn(x1, x2), bx2 = mx(x1, x2), by1 = mn(y1, y2), by2 = mx(y1, y2)
    for li = 1 to length(ln_v1) do
        if ln_maxx[li] < bx1 or ln_minx[li] > bx2 or ln_maxy[li] < by1 or ln_miny[li] > by2 then continue end if
        atom t = seg_cross(x1, y1, x2, y2, vert_x[ln_v1[li]], vert_y[ln_v1[li]], vert_x[ln_v2[li]], vert_y[ln_v2[li]])
        if t < 0 then continue end if
        if ln_back[li] = 0 then return 0 end if
        atom ot = open_top(li), ob = open_bot(li)
        if ot <= ob then return 0 end if
        atom d = t*dist
        if d < 0.01 then continue end if
        if sec_floor[ln_front[li]] != sec_floor[ln_back[li]] then
            atom s = (ob - z1)/d
            if s > botslope then botslope = s end if
        end if
        if sec_ceil[ln_front[li]] != sec_ceil[ln_back[li]] then
            atom s = (ot - z1)/d
            if s < topslope then topslope = s end if
        end if
        if topslope <= botslope then return 0 end if
    end for
    return 1
end function

function mobj_sees(integer i, integer t)
    sequence tp = tpos(t)
    return check_sight(mobjs[i][MO_X], mobjs[i][MO_Y], mobjs[i][MO_Z] + mobjs[i][MO_HEIGHT]*0.75,
        tp[1], tp[2], tp[3], tp[3] + tp[4])
end function

procedure flood_sound(integer s, integer blocks)
    if sec_sound[s] and sec_sound[s] <= blocks + 1 then return end if
    sec_sound[s] = blocks + 1
    sec_soundtarget[s] = 1
    sequence ls = sec_lines[s]
    for k = 1 to length(ls) do
        integer li = ls[k]
        if ln_back[li] = 0 then continue end if
        if open_top(li) - open_bot(li) <= 0 then continue end if
        integer other = other_sector(li, s)
        if and_bits(ln_flags[li], ML_SOUNDBLOCK) then
            if blocks = 0 then flood_sound(other, 1) end if
        else
            flood_sound(other, blocks)
        end if
    end for
end procedure

procedure noise_alert()
    sec_sound = repeat(0, length(sec_floor))
    flood_sound(point_sector(pl_x, pl_y), 0)
end procedure

------------------------------------------------------------------- hitscan
function line_allows(integer li, atom z)
    if ln_back[li] = 0 then return 0 end if
    return z > open_bot(li) and z < open_top(li)
end function

-- returns {kind (0 none,1 wall,2 thing), index, hx, hy, hz}
-- follow a sloped shot through the map: floors, ceilings, then walls
-- returns {0} (nothing / sky), {1, line, x, y, z} for a wall, {3, sector, x, y, z} for a floor or ceiling
function trace_world(atom x, atom y, atom z, atom ang, atom slope, atom range, sequence lh, atom maxd)
    atom ca = cos(ang), sa = sin(ang)
    integer sec = point_sector(x, y)
    atom prevd = 0
    for h = 1 to length(lh) + 1 do
        atom hd = maxd
        integer li = 0
        if h <= length(lh) then
            hd = lh[h][1]*range
            li = lh[h][2]
        end if
        if hd > maxd then hd = maxd  li = 0 end if
        -- floor / ceiling of the sector we're crossing
        if slope < 0 then
            atom df = (sec_floor[sec] - z)/slope
            if df >= prevd and df <= hd then
                atom d = df - 2
                return {3, sec, x + ca*d, y + sa*d, sec_floor[sec]}
            end if
        elsif slope > 0 then
            atom dc = (sec_ceil[sec] - z)/slope
            if dc >= prevd and dc <= hd then
                if sec_cpic[sec] = sky_flat then return {0} end if
                atom d = dc - 2
                return {3, sec, x + ca*d, y + sa*d, sec_ceil[sec] - 2}
            end if
        end if
        if li = 0 then exit end if
        atom zl = z + slope*hd
        if not line_allows(li, zl) then
            if ln_back[li] and sec_cpic[sec] = sky_flat and zl > open_top(li) then return {0} end if
            atom d = hd - 4
            return {1, li, x + ca*d, y + sa*d, zl}
        end if
        integer o = other_sector(li, sec)
        if o then sec = o end if
        prevd = hd
    end for
    return {0}
end function

-- the player's free-aim shot: along the view pitch, with optional autoaim help
function hitscan_free(atom x, atom y, atom z, atom ang, atom range, atom slope)
    atom ca = cos(ang), sa = sin(ang)
    sequence lh = line_hits(x, y, x + ca*range, y + sa*range)
    sequence cands = {}
    for i = 1 to length(mobjs) do
        if not shootable(i) then continue end if
        atom dx = mobjs[i][MO_X] - x, dy = mobjs[i][MO_Y] - y
        atom along = dx*ca + dy*sa
        if along <= 0 or along > range then continue end if
        if abs(-dx*sa + dy*ca) < mobjs[i][MO_RADIUS] then cands = append(cands, {along - mobjs[i][MO_RADIUS]/2, i}) end if
    end for
    cands = sort(cands)
    -- where would the shot hit the world?
    sequence world = trace_world(x, y, z, ang, slope, range, lh, range)
    atom worldd = range
    if world[1] then worldd = approx_dist(world[3] - x, world[4] - y) end if
    atom tol = 0
    if autoaim then tol = 0.1 end if
    for c = 1 to length(cands) do
        atom d = cands[c][1]
        if d < 1 then d = 1 end if
        integer t = cands[c][2]
        sequence tp = tpos(t)
        atom zz = z + slope*d
        atom lo = tp[3] - tol*d, hi = tp[3] + tp[4] + tol*d
        if zz < lo or zz > hi then continue end if
        -- aim at the nearest point of the target's body
        atom az = zz
        if az < tp[3] + 2 then az = tp[3] + 2 elsif az > tp[3] + tp[4] - 2 then az = tp[3] + tp[4] - 2 end if
        atom s2 = (az - z)/d
        sequence w2 = trace_world(x, y, z, ang, s2, range, lh, d)
        if w2[1] = 0 then return {2, t, x + ca*d, y + sa*d, az} end if
        if d > worldd + 32 then exit end if
    end for
    return world
end function

function hitscan(atom x, atom y, atom z, atom ang, atom range, integer shooter)
    if shooter = -1 and freeaim then
        return hitscan_free(x, y, pl_z + pl_viewheight, ang, range, tan(pl_pitch))
    end if
    atom ca = cos(ang), sa = sin(ang)
    sequence lh = line_hits(x, y, x + ca*range, y + sa*range)
    sequence cands = {}
    for i = 1 to length(mobjs) do
        if i = shooter or not shootable(i) then continue end if
        atom dx = mobjs[i][MO_X] - x, dy = mobjs[i][MO_Y] - y
        atom along = dx*ca + dy*sa
        if along <= 0 or along > range then continue end if
        atom perp = abs(-dx*sa + dy*ca)
        if perp < mobjs[i][MO_RADIUS] then cands = append(cands, {along - mobjs[i][MO_RADIUS]/2, i}) end if
    end for
    if shooter != -1 and not pl_dead then
        atom dx = pl_x - x, dy = pl_y - y
        atom along = dx*ca + dy*sa
        if along > 0 and along <= range and abs(-dx*sa + dy*ca) < 16 then cands = append(cands, {along - 8, -1}) end if
    end if
    cands = sort(cands)
    for c = 1 to length(cands) do
        atom d = cands[c][1]
        if d < 1 then d = 1 end if
        integer t = cands[c][2]
        sequence tp = tpos(t)
        sequence aims = {tp[3] + tp[4]/2, tp[3] + tp[4]*0.8, tp[3] + tp[4]*0.2}
        -- a wall before the target that blocks every aim line also stops the search
        for a = 1 to 3 do
            atom slope = (aims[a] - z)/d
            if abs(slope) > 0.625 then continue end if
            integer blocked = 0
            for h = 1 to length(lh) do
                atom hd = lh[h][1]*range
                if hd >= d then exit end if
                if not line_allows(lh[h][2], z + slope*hd) then blocked = 1 exit end if
            end for
            if not blocked then
                return {2, t, x + ca*d, y + sa*d, aims[a]}
            end if
        end for
    end for
    for h = 1 to length(lh) do
        integer li = lh[h][2]
        if not line_allows(li, z) then
            atom hd = lh[h][1]*range - 4
            -- shots into the sky vanish
            if ln_back[li] then
                integer fs = ln_front[li]
                if line_side(li, x, y) = 1 then fs = ln_back[li] end if
                if sec_cpic[fs] = sky_flat and z > open_top(li) then return {0} end if
            end if
            return {1, li, x + ca*hd, y + sa*hd, z}
        end if
    end for
    return {0}
end function

procedure line_attack(integer shooter, atom x, atom y, atom z, atom ang, atom range, integer damage)
    sequence r = hitscan(x, y, z, ang, range, shooter)
    if r[1] = 2 then
        integer t = r[2]
        if (t > 0 and mobjs[t][MO_CLASS] = C_BARREL) or (heretic and shooter = -1) then
            spawn_fx(puff_spr, puff_seq, r[3], r[4], r[5], 1*(not heretic))
        else
            spawn_fx(blood_spr, SEQ_BLOOD, r[3], r[4], r[5] + (prnd()-prnd())/64, 2)
        end if
        damage_thing(t, damage, shooter)
    elsif r[1] = 1 then
        spawn_fx(puff_spr, puff_seq, r[3], r[4], r[5] + (prnd()-prnd())/64, 1*(not heretic))
        if shooter = -1 and ln_special[r[2]] then activate_line(r[2], line_side(r[2], x, y), 3) end if
    elsif r[1] = 3 then
        spawn_fx(puff_spr, puff_seq, r[3], r[4], r[5], 1*(not heretic))
    end if
end procedure

------------------------------------------------------------------- damage
procedure damage_thing(integer t, integer dmg, integer src)
    if t = -1 then
        damage_player(dmg, src)
    else
        damage_mobj(t, dmg, src)
    end if
end procedure

procedure damage_player(integer dmg, integer src)
    if pl_dead then return end if
    if godmode or pl_powers[PW_INVUL] then return end if
    if skill = 1 then dmg = floor(dmg/2) end if
    if pl_armortype then
        integer saved
        if heretic then
            if pl_armortype = 1 then saved = floor(dmg/2) else saved = floor(dmg*3/4) end if
        elsif pl_armortype = 1 then saved = floor(dmg/3) else saved = floor(dmg/2) end if
        if pl_armor <= saved then
            saved = pl_armor
            pl_armortype = 0
        end if
        pl_armor -= saved
        dmg -= saved
    end if
    pl_health -= dmg
    pl_damagecount += dmg
    if pl_damagecount > 100 then pl_damagecount = 100 end if
    pl_attacker = src
    if pl_health <= 0 then
        pl_health = 0
        pl_dead = 1
        sfx("pldeth")
        psp_state = 2
        pl_pending = pl_weapon
    else
        sfx("plpain")
    end if
end procedure

procedure damage_mobj(integer t, integer dmg, integer src)
    if not shootable(t) then return end if
    integer cls = mobjs[t][MO_CLASS]
    if cls = C_BARREL then
        mobjs[t][MO_HP] -= dmg
        if mobjs[t][MO_HP] <= 0 then
            mobjs[t][MO_TARGET] = src
            if heretic then
                set_seq(t, HSEQ_PODDIE, S_DIE)
            else
                mobjs[t][MO_SPR] = "BEXP"
                set_seq(t, SEQ_BEXP, S_DIE)
            end if
        end if
        return
    end if
    sequence md = MONSTERS[mobjs[t][MO_DEF]]
    if and_bits(mobjs[t][MO_EXTRA], X_SKULLFLY) then
        mobjs[t][MO_EXTRA] -= X_SKULLFLY
        mobjs[t][MO_MOMX] = 0  mobjs[t][MO_MOMY] = 0  mobjs[t][MO_MOMZ] = 0
    end if
    -- knockback away from the attacker
    if src != 0 and src != t then
        sequence sp = tpos(src)
        atom a = atan2(mobjs[t][MO_Y] - sp[2], mobjs[t][MO_X] - sp[1])
        atom thrust = dmg * 12.5 / md[MD_MASS]
        mobjs[t][MO_MOMX] += cos(a)*thrust
        mobjs[t][MO_MOMY] += sin(a)*thrust
    end if
    mobjs[t][MO_HP] -= dmg
    if mobjs[t][MO_HP] <= 0 then
        kill_mobj(t, src)
        return
    end if
    if prnd() < md[MD_PAINCH] then
        mobjs[t][MO_EXTRA] = or_bits(mobjs[t][MO_EXTRA], X_JUSTHIT)
        set_seq(t, md[MD_PAINSEQ], S_PAIN)
    end if
    mobjs[t][MO_REACT] = 0
    if src != 0 and src != t then
        mobjs[t][MO_TARGET] = src
        if mobjs[t][MO_STATE] = S_SPAWN then set_seq(t, md[MD_CHASE], S_CHASE) end if
    end if
end procedure

procedure kill_mobj(integer t, integer src)
    sequence md = MONSTERS[mobjs[t][MO_DEF]]
    mobjs[t][MO_HP] = 0
    mobjs[t][MO_EXTRA] = 0
    mobjs[t][MO_HEIGHT] = floor(mobjs[t][MO_HEIGHT]/4)
    if mobjs[t][MO_COUNTKILL] then kills += 1 end if
    set_seq(t, md[MD_DEATH], S_DIE)
    if mobjs[t][MO_TICS] > 0 then
        mobjs[t][MO_TICS] = mx(1, mobjs[t][MO_TICS] - and_bits(prnd(), 3))
    end if
    if md[MD_DROP] and (not heretic or prnd() < 84) then
        spawn_thing(md[MD_DROP], mobjs[t][MO_X], mobjs[t][MO_Y], 0, 0, 1)
    end if
    if src = -1 then face_grin = 0 end if
end procedure

procedure radius_attack(integer spot, integer src, integer damage)
    atom x = mobjs[spot][MO_X], y = mobjs[spot][MO_Y], z = mobjs[spot][MO_Z]
    for i = 1 to length(mobjs) do
        if not shootable(i) or i = spot then continue end if
        if mobjs[i][MO_CLASS] = C_MONSTER and and_bits(MONSTERS[mobjs[i][MO_DEF]][MD_FLAGS], MF_NOSPLASH) then continue end if
        atom d = mx(abs(mobjs[i][MO_X] - x), abs(mobjs[i][MO_Y] - y)) - mobjs[i][MO_RADIUS]
        if d < 0 then d = 0 end if
        if d >= damage then continue end if
        if check_sight(x, y, z + 8, mobjs[i][MO_X], mobjs[i][MO_Y], mobjs[i][MO_Z], mobjs[i][MO_Z] + mobjs[i][MO_HEIGHT]) then
            damage_mobj(i, floor(damage - d), src)
        end if
    end for
    if not pl_dead then
        atom d = mx(abs(pl_x - x), abs(pl_y - y)) - 16
        if d < 0 then d = 0 end if
        if d < damage and check_sight(x, y, z + 8, pl_x, pl_y, pl_z, pl_z + 56) then
            damage_player(floor(damage - d), src)
        end if
    end if
end procedure

------------------------------------------------------------------- missiles
procedure launch_missile(integer src, integer kind, atom x, atom y, atom z, atom ang, atom slope)
    if launch_missile_i(src, kind, x, y, z, ang, slope) then end if
end procedure

function launch_missile_i(integer src, integer kind, atom x, atom y, atom z, atom ang, atom slope)
    sequence md = MISSILES[kind]
    integer i = alloc_mobj()
    mobjs[i] = make_mobj(0, C_MISSILE, x, y, z, ang, md[MS_SPR])
    mobjs[i][MO_DEF] = kind
    mobjs[i][MO_SOURCE] = src
    mobjs[i][MO_RADIUS] = md[MS_RADIUS]
    mobjs[i][MO_HEIGHT] = 8
    mobjs[i][MO_MOMX] = cos(ang)*md[MS_SPEED]
    mobjs[i][MO_MOMY] = sin(ang)*md[MS_SPEED]
    mobjs[i][MO_MOMZ] = slope*md[MS_SPEED]
    mobjs[i][MO_ROTATES] = 1
    set_seq(i, md[MS_FLY], S_FLY)
    if length(md[MS_FIRESND]) then sfx_at(md[MS_FIRESND], x, y, 1000 + i) end if
    return i
end function

procedure monster_missile(integer i, integer kind)
    if monster_missile_i(i, kind, 0) then end if
end procedure

-- aimed at the target, optionally turned by an extra angle (Mancubus spreads); returns the missile
function monster_missile_i(integer i, integer kind, atom extra)
    integer t = mobjs[i][MO_TARGET]
    sequence tp = tpos(t)
    atom x = mobjs[i][MO_X], y = mobjs[i][MO_Y], z = mobjs[i][MO_Z] + 32
    atom ang = atan2(tp[2] - y, tp[1] - x)
    atom dist = approx_dist(tp[1] - x, tp[2] - y)
    atom slope = 0
    if dist > 0 then slope = (tp[3] - mobjs[i][MO_Z])/dist end if
    integer m = launch_missile_i(i, kind, x, y, z, ang + extra, slope)
    mobjs[m][MO_TARGET] = t
    return m
end function

procedure explode_missile(integer i)
    sequence md = MISSILES[mobjs[i][MO_DEF]]
    mobjs[i][MO_MOMX] = 0  mobjs[i][MO_MOMY] = 0  mobjs[i][MO_MOMZ] = 0
    mobjs[i][MO_SPR] = md[MS_EXPLSPR]
    mobjs[i][MO_ROTATES] = 0
    sfx_at(md[MS_HITSND], mobjs[i][MO_X], mobjs[i][MO_Y], 1000 + i)
    set_seq(i, md[MS_EXPL], S_EXPLODE)
    if mobjs[i][MO_TICS] > 1 then mobjs[i][MO_TICS] = mx(1, mobjs[i][MO_TICS] - and_bits(prnd(), 3)) end if
end procedure

procedure missile_move(integer i)
    sequence md = MISSILES[mobjs[i][MO_DEF]]
    integer kind = mobjs[i][MO_DEF]
    if kind = MSL_CUBE then
        mobjs[i][MO_X] += mobjs[i][MO_MOMX]
        mobjs[i][MO_Y] += mobjs[i][MO_MOMY]
        mobjs[i][MO_Z] += mobjs[i][MO_MOMZ]
        mobjs[i][MO_REACT] -= 1
        if and_bits(leveltime, 15) = 0 then sfx_at("boscub", mobjs[i][MO_X], mobjs[i][MO_Y], 1000 + i) end if
        if mobjs[i][MO_REACT] <= 0 then cube_arrives(i) end if
        return
    end if
    if heretic and kind = HM_MACE then mobjs[i][MO_MOMZ] -= 0.25 end if
    if ((not heretic and kind = MSL_TRACER) or (heretic and kind = HM_MUMMYFX)) and and_bits(leveltime, 3) = 0 then
        -- A_Tracer: smoke puff, then turn toward the target
        if not heretic then spawn_fx("PUFF", SEQ_PUFF, mobjs[i][MO_X], mobjs[i][MO_Y], mobjs[i][MO_Z], 1) end if
        integer t = mobjs[i][MO_TARGET]
        if shootable(t) then
            sequence tp = tpos(t)
            atom want = atan2(tp[2] - mobjs[i][MO_Y], tp[1] - mobjs[i][MO_X])
            atom cur = atan2(mobjs[i][MO_MOMY], mobjs[i][MO_MOMX])
            atom d = norm_ang(want - cur)
            atom ta = 0.2945                    -- TRACEANGLE
            if d > ta then d = ta elsif d < -ta then d = -ta end if
            cur += d
            mobjs[i][MO_ANG] = cur
            mobjs[i][MO_MOMX] = cos(cur)*md[MS_SPEED]
            mobjs[i][MO_MOMY] = sin(cur)*md[MS_SPEED]
            atom dist = approx_dist(tp[1] - mobjs[i][MO_X], tp[2] - mobjs[i][MO_Y])/md[MS_SPEED]
            if dist < 1 then dist = 1 end if
            atom slope = (tp[3] + 40 - mobjs[i][MO_Z])/dist
            if slope < mobjs[i][MO_MOMZ] then mobjs[i][MO_MOMZ] -= 0.125 else mobjs[i][MO_MOMZ] += 0.125 end if
        end if
    end if
    atom r = mobjs[i][MO_RADIUS]
    atom mvx = mobjs[i][MO_MOMX], mvy = mobjs[i][MO_MOMY]
    integer steps = floor(mx(abs(mvx), abs(mvy))/(r - 1)) + 1
    integer src = mobjs[i][MO_SOURCE]
    integer mvz_bounce = 0
    for st = 1 to steps do
        atom nx = mobjs[i][MO_X] + mvx/steps, ny = mobjs[i][MO_Y] + mvy/steps
        atom nz = mobjs[i][MO_Z] + mobjs[i][MO_MOMZ]/steps
        -- things
        integer hit = 0
        for k = 1 to length(mobjs) do
            if k = i or k = src or mobjs[k][MO_REMOVED] then continue end if
            if not mobjs[k][MO_SOLID] and not shootable(k) then continue end if
            atom bd = mobjs[k][MO_RADIUS] + r
            if abs(mobjs[k][MO_X] - nx) >= bd or abs(mobjs[k][MO_Y] - ny) >= bd then continue end if
            if nz > mobjs[k][MO_Z] + mobjs[k][MO_HEIGHT] or nz + 8 < mobjs[k][MO_Z] then continue end if
            hit = k
            exit
        end for
        if hit = 0 and src != -1 and not pl_dead then
            if abs(pl_x - nx) < 16 + r and abs(pl_y - ny) < 16 + r and nz <= pl_z + 56 and nz + 8 >= pl_z then hit = -1 end if
        end if
        if hit then
            if heretic and kind = HM_EGG then
                if hit > 0 then morph_monster(hit) end if
            elsif shootable(hit) then
                damage_thing(hit, (remainder(prnd(), 8) + 1)*md[MS_DMG], src)
            end if
            explode_missile(i)
            return
        end if
        sequence cp = check_position(i, nx, ny, r, 0, 1)
        if heretic and kind = HM_MACE and cp[1] and nz < cp[2] and mobjs[i][MO_ITEM] < 2 then
            -- firemace spheres bounce off the floor
            mobjs[i][MO_ITEM] += 1
            mobjs[i][MO_MOMZ] = -mobjs[i][MO_MOMZ]*0.7 + 2
            nz = cp[2]
            mvz_bounce = 1
        end if
        if not cp[1] or nz < cp[2] or nz + 8 > cp[3] then
            -- sky hack: vanish into the sky
            integer s = point_sector(nx, ny)
            if sec_cpic[s] = sky_flat and nz + 8 > sec_ceil[s] then
                mobjs[i][MO_REMOVED] = 1
                return
            end if
            if cp[1] and nz < cp[2] then mobjs[i][MO_Z] = cp[2] end if
            explode_missile(i)
            return
        end if
        mobjs[i][MO_X] = nx  mobjs[i][MO_Y] = ny  mobjs[i][MO_Z] = nz
    end for
end procedure

------------------------------------------------------------------- monster AI
constant DIRX = {1, 0.7071, 0, -0.7071, -1, -0.7071, 0, 0.7071}
constant DIRY = {0, 0.7071, 1, 0.7071, 0, -0.7071, -1, -0.7071}
constant OPPOSITE = {4, 5, 6, 7, 0, 1, 2, 3, 8}

function monster_try_move(integer i, atom nx, atom ny)
    atom z = mobjs[i][MO_Z], h = mobjs[i][MO_HEIGHT]
    integer fl = MONSTERS[mobjs[i][MO_DEF]][MD_FLOAT]
    sequence r = check_position(i, nx, ny, mobjs[i][MO_RADIUS], 0, 0)
    if not r[1] then return 0 end if
    if r[3] - r[2] < h then return 0 end if
    if fl then
        if r[3] - z < h then mobjs[i][MO_Z] = mx(r[2], z - 4) return 0 end if
        if r[2] > z then mobjs[i][MO_Z] = mn(r[3] - h, z + 4) return 0 end if
    else
        if r[3] - z < h then return 0 end if
        if r[2] - z > 24 then return 0 end if
        if r[2] - r[4] > 24 then return 0 end if
    end if
    atom ox = mobjs[i][MO_X], oy = mobjs[i][MO_Y]
    mobjs[i][MO_X] = nx
    mobjs[i][MO_Y] = ny
    if length(walk_lines) then monster_cross(i, ox, oy, nx, ny) end if
    if mobjs[i][MO_X] != nx or mobjs[i][MO_Y] != ny then return 1 end if   -- teleported
    mobjs[i][MO_FLOORZ] = r[2]
    mobjs[i][MO_CEILZ] = r[3]
    mobjs[i][MO_SEC] = point_sector(nx, ny)
    if not fl then mobjs[i][MO_Z] = r[2] end if
    return 1
end function

function p_move(integer i)
    integer dir = mobjs[i][MO_MOVEDIR]
    if dir = 8 then return 0 end if
    atom sp = MONSTERS[mobjs[i][MO_DEF]][MD_SPEED]
    atom nx = mobjs[i][MO_X] + sp*DIRX[dir+1], ny = mobjs[i][MO_Y] + sp*DIRY[dir+1]
    if not monster_try_move(i, nx, ny) then
        -- open doors
        sequence sh = spechit
        integer good = 0
        mobjs[i][MO_MOVEDIR] = 8
        for k = 1 to length(sh) do
            integer s = ln_special[sh[k]]
            if (s = 1 or s = 32 or s = 33 or s = 34) and not and_bits(ln_flags[sh[k]], ML_SECRET) then
                vertical_door(sh[k], 0)
                good = 1
            end if
        end for
        return good
    end if
    return 1
end function

function try_walk(integer i)
    if not p_move(i) then return 0 end if
    mobjs[i][MO_MOVECOUNT] = and_bits(prnd(), 15)
    return 1
end function

procedure new_chase_dir(integer i)
    sequence tp = tpos(mobjs[i][MO_TARGET])
    atom dx = tp[1] - mobjs[i][MO_X], dy = tp[2] - mobjs[i][MO_Y]
    integer olddir = mobjs[i][MO_MOVEDIR]
    integer turnaround = OPPOSITE[olddir+1]
    integer d1 = 8, d2 = 8
    if dx > 10 then d1 = 0 elsif dx < -10 then d1 = 4 end if
    if dy < -10 then d2 = 6 elsif dy > 10 then d2 = 2 end if
    if d1 != 8 and d2 != 8 then
        integer dg
        if d1 = 0 then
            if d2 = 2 then dg = 1 else dg = 7 end if
        else
            if d2 = 2 then dg = 3 else dg = 5 end if
        end if
        mobjs[i][MO_MOVEDIR] = dg
        if dg != turnaround and try_walk(i) then return end if
    end if
    if prnd() > 200 or abs(dy) > abs(dx) then
        integer tmp = d1  d1 = d2  d2 = tmp
    end if
    if d1 = turnaround then d1 = 8 end if
    if d2 = turnaround then d2 = 8 end if
    if d1 != 8 then
        mobjs[i][MO_MOVEDIR] = d1
        if try_walk(i) then return end if
    end if
    if d2 != 8 then
        mobjs[i][MO_MOVEDIR] = d2
        if try_walk(i) then return end if
    end if
    if olddir != 8 then
        mobjs[i][MO_MOVEDIR] = olddir
        if try_walk(i) then return end if
    end if
    if and_bits(prnd(), 1) then
        for d = 0 to 7 do
            if d != turnaround then
                mobjs[i][MO_MOVEDIR] = d
                if try_walk(i) then return end if
            end if
        end for
    else
        for d = 7 to 0 by -1 do
            if d != turnaround then
                mobjs[i][MO_MOVEDIR] = d
                if try_walk(i) then return end if
            end if
        end for
    end if
    if turnaround != 8 then
        mobjs[i][MO_MOVEDIR] = turnaround
        if try_walk(i) then return end if
    end if
    mobjs[i][MO_MOVEDIR] = 8
end procedure

function look_for_player(integer i, integer allaround)
    if pl_dead then return 0 end if
    if not mobj_sees(i, -1) then return 0 end if
    if not allaround then
        atom a = norm_ang(atan2(pl_y - mobjs[i][MO_Y], pl_x - mobjs[i][MO_X]) - mobjs[i][MO_ANG])
        if abs(a) > PI/2 and approx_dist(pl_x - mobjs[i][MO_X], pl_y - mobjs[i][MO_Y]) > MELEERANGE then return 0 end if
    end if
    mobjs[i][MO_TARGET] = -1
    return 1
end function

procedure see_sound(integer i)
    sequence md = MONSTERS[mobjs[i][MO_DEF]]
    sequence s = md[MD_SEE]
    if length(s) = 0 then return end if
    sequence name = s[rand(length(s))]
    if and_bits(MONSTERS[mobjs[i][MO_DEF]][MD_FLAGS], MF_BOSS) then
        sound_start(name, 1, 2000 + i)
    else
        sfx_at(name, mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
    end if
end procedure

procedure a_look(integer i)
    integer s = mobjs[i][MO_SEC]
    integer seen = 0
    if s and sec_soundtarget[s] and not pl_dead then
        if and_bits(mobjs[i][MO_EXTRA], X_AMBUSH) then
            if mobj_sees(i, -1) then seen = 1 end if
        else
            seen = 1
        end if
        if seen then mobjs[i][MO_TARGET] = -1 end if
    end if
    if not seen then seen = look_for_player(i, 0) end if
    if seen then
        see_sound(i)
        set_seq(i, MONSTERS[mobjs[i][MO_DEF]][MD_CHASE], S_CHASE)
    end if
end procedure

function melee_range(integer i)
    integer t = mobjs[i][MO_TARGET]
    if not shootable(t) then return 0 end if
    sequence tp = tpos(t)
    if approx_dist(tp[1] - mobjs[i][MO_X], tp[2] - mobjs[i][MO_Y]) >= MELEERANGE - 20 + tp[5] then return 0 end if
    return mobj_sees(i, t)
end function

function missile_range(integer i)
    integer t = mobjs[i][MO_TARGET]
    if not mobj_sees(i, t) then return 0 end if
    if and_bits(mobjs[i][MO_EXTRA], X_JUSTHIT) then
        mobjs[i][MO_EXTRA] -= X_JUSTHIT
        return 1
    end if
    if mobjs[i][MO_REACT] then return 0 end if
    sequence tp = tpos(t)
    sequence md = MONSTERS[mobjs[i][MO_DEF]]
    atom d = approx_dist(tp[1] - mobjs[i][MO_X], tp[2] - mobjs[i][MO_Y]) - 64
    if mobjs[i][MO_TYPE] = 64 and d > 14*64 then return 0 end if        -- Arch-vile range limit
    if not md[MD_MELEE] then d -= 128 end if
    d = floor(d)
    integer ty = mobjs[i][MO_TYPE]
    if ty = 3006 or ty = 16 or ty = 7 or ty = 66 then d = floor(d/2) end if
    if ty = 16 and d > 160 then d = 160 end if
    if d > 200 then d = 200 end if
    if prnd() < d then return 0 end if
    return 1
end function

procedure a_chase(integer i)
    sequence md = MONSTERS[mobjs[i][MO_DEF]]
    if mobjs[i][MO_REACT] > 0 then mobjs[i][MO_REACT] -= 1 end if
    integer dir = mobjs[i][MO_MOVEDIR]
    if dir < 8 then
        -- turn toward movement direction in 45 degree steps
        atom want = dir*PI/4
        atom delta = norm_ang(want - mobjs[i][MO_ANG])
        if delta > 0.01 then
            mobjs[i][MO_ANG] += mn(delta, PI/4)
        elsif delta < -0.01 then
            mobjs[i][MO_ANG] += mx(delta, -PI/4)
        end if
    end if
    integer t = mobjs[i][MO_TARGET]
    if not shootable(t) then
        if look_for_player(i, 1) then return end if
        set_seq(i, md[MD_SPAWN], S_SPAWN)
        return
    end if
    if and_bits(mobjs[i][MO_EXTRA], X_JUSTATTACKED) then
        mobjs[i][MO_EXTRA] -= X_JUSTATTACKED
        new_chase_dir(i)
        return
    end if
    if md[MD_MELEE] and melee_range(i) then
        if length(md[MD_ATKSND]) then sfx_at(md[MD_ATKSND], mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i) end if
        if length(md[MD_MELEESEQ]) then set_seq(i, md[MD_MELEESEQ], S_ATTACK) else set_seq(i, md[MD_ATTACK], S_ATTACK) end if
        return
    end if
    if and_bits(md[MD_FLAGS], MF_NOMOVE) then return end if
    if md[MD_MISSILE] then
        if not (skill < 5 and mobjs[i][MO_MOVECOUNT]) then
            if missile_range(i) then
                set_seq(i, md[MD_ATTACK], S_ATTACK)
                mobjs[i][MO_EXTRA] = or_bits(mobjs[i][MO_EXTRA], X_JUSTATTACKED)
                return
            end if
        end if
    end if
    mobjs[i][MO_MOVECOUNT] -= 1
    if mobjs[i][MO_MOVECOUNT] < 0 or not p_move(i) then new_chase_dir(i) end if
    if prnd() < 3 then sfx_at(md[MD_ACT], mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i) end if
end procedure

procedure face_target(integer i)
    integer t = mobjs[i][MO_TARGET]
    if t = 0 then return end if
    sequence tp = tpos(t)
    mobjs[i][MO_ANG] = atan2(tp[2] - mobjs[i][MO_Y], tp[1] - mobjs[i][MO_X])
    if t = -1 and pl_powers[PW_INVIS] then mobjs[i][MO_ANG] += (prnd()-prnd())*PI/16384*21 end if
end procedure

procedure monster_shoot(integer i, integer pellets)
    face_target(i)
    atom z = mobjs[i][MO_Z] + mobjs[i][MO_HEIGHT]/2 + 8
    for p = 1 to pellets do
        atom a = mobjs[i][MO_ANG] + (prnd() - prnd())*PI/2048
        line_attack(i, mobjs[i][MO_X], mobjs[i][MO_Y], z, a, MAXRANGE, (remainder(prnd(), 5) + 1)*3)
    end for
end procedure

------------------------------------------------------------------- Heretic monster actions
function hitdice(integer n)
    return (remainder(prnd(), 8) + 1)*n
end function

-- melee attack if the target is close: returns 1 if it hit
function try_melee(integer i, integer dmg, sequence snd)
    face_target(i)
    if not melee_range(i) then return 0 end if
    if length(snd) then sfx_at(snd, mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i) end if
    damage_thing(mobjs[i][MO_TARGET], dmg, i)
    return 1
end function

procedure fire_at(integer i, integer kind, atom extra)
    if shootable(mobjs[i][MO_TARGET]) then
        integer m = monster_missile_i(i, kind, extra)
    end if
end procedure

-- start a charge (gargoyle dive, maulotaur charge): reuses the lost-soul flight
procedure start_charge(integer i, atom speed)
    integer t = mobjs[i][MO_TARGET]
    if not shootable(t) then return end if
    sequence tp = tpos(t)
    face_target(i)
    mobjs[i][MO_EXTRA] = or_bits(mobjs[i][MO_EXTRA], X_SKULLFLY)
    mobjs[i][MO_MOMX] = cos(mobjs[i][MO_ANG])*speed
    mobjs[i][MO_MOMY] = sin(mobjs[i][MO_ANG])*speed
    atom d = approx_dist(tp[1] - mobjs[i][MO_X], tp[2] - mobjs[i][MO_Y])/speed
    if d < 1 then d = 1 end if
    if MONSTERS[mobjs[i][MO_DEF]][MD_FLOAT] then
        mobjs[i][MO_MOMZ] = (tp[3] + tp[4]/2 - mobjs[i][MO_Z])/d
    else
        mobjs[i][MO_MOMZ] = 0
    end if
    mobjs[i][MO_REACT] = 0
end procedure

-- the Morph Ovum turns a monster into a chicken for 20 seconds
procedure morph_monster(integer t)
    if not shootable(t) or mobjs[t][MO_CLASS] != C_MONSTER then return end if
    sequence md = MONSTERS[mobjs[t][MO_DEF]]
    if and_bits(md[MD_FLAGS], MF_BOSS) or md[MD_TYPE] = -10 then return end if
    integer cd = 0
    for d = 1 to length(MONSTERS) do
        if MONSTERS[d][MD_TYPE] = -10 then cd = d exit end if
    end for
    if cd = 0 then return end if
    spawn_fx(fog_spr, fog_seq, mobjs[t][MO_X], mobjs[t][MO_Y], mobjs[t][MO_Z], 0)
    sfx_at("telept", mobjs[t][MO_X], mobjs[t][MO_Y], 2000 + t)
    mobjs[t][MO_MORPH] = {mobjs[t][MO_DEF], 20*TICRATE}
    mobjs[t][MO_DEF] = cd
    mobjs[t][MO_SPR] = "CHKN"
    mobjs[t][MO_HP] = MONSTERS[cd][MD_HP]
    mobjs[t][MO_RADIUS] = MONSTERS[cd][MD_RADIUS]
    mobjs[t][MO_HEIGHT] = MONSTERS[cd][MD_HEIGHT]
    mobjs[t][MO_FUZZ] = 0
    if mobjs[t][MO_Z] > mobjs[t][MO_FLOORZ] then mobjs[t][MO_Z] = mobjs[t][MO_FLOORZ] end if
    set_seq(t, MONSTERS[cd][MD_CHASE], S_CHASE)
end procedure

procedure unmorph_monster(integer t)
    sequence mm = mobjs[t][MO_MORPH]
    mobjs[t][MO_MORPH] = 0
    if mobjs[t][MO_HP] <= 0 then return end if
    sequence md = MONSTERS[mm[1]]
    mobjs[t][MO_DEF] = mm[1]
    mobjs[t][MO_SPR] = md[MD_SPR]
    mobjs[t][MO_HP] = md[MD_HP]
    mobjs[t][MO_RADIUS] = md[MD_RADIUS]
    mobjs[t][MO_HEIGHT] = md[MD_HEIGHT]
    mobjs[t][MO_FUZZ] = md[MD_FUZZ]
    spawn_fx(fog_spr, fog_seq, mobjs[t][MO_X], mobjs[t][MO_Y], mobjs[t][MO_Z], 0)
    sfx_at("telept", mobjs[t][MO_X], mobjs[t][MO_Y], 2000 + t)
    set_seq(t, md[MD_CHASE], S_CHASE)
end procedure

-- D'Sparil teleports away from danger
procedure sor2_teleport(integer i)
    if length(boss_spots) = 0 then return end if
    for tries = 1 to 4 do
        sequence sp = boss_spots[rand(length(boss_spots))]
        if approx_dist(sp[1] - mobjs[i][MO_X], sp[2] - mobjs[i][MO_Y]) < 128 then continue end if
        spawn_fx("SOR2", lseq_bright("TUVWX", 4), mobjs[i][MO_X], mobjs[i][MO_Y], mobjs[i][MO_Z], 0)
        sfx_at("telept", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
        mobjs[i][MO_X] = sp[1]  mobjs[i][MO_Y] = sp[2]  mobjs[i][MO_ANG] = sp[3]
        integer s = point_sector(sp[1], sp[2])
        mobjs[i][MO_SEC] = s
        mobjs[i][MO_Z] = sec_floor[s]
        mobjs[i][MO_FLOORZ] = sec_floor[s]
        mobjs[i][MO_CEILZ] = sec_ceil[s]
        return
    end for
end procedure

function lseq_bright(sequence frames, integer tics)
    sequence r = {}
    for k = 1 to length(frames) do r = append(r, {frames[k], tics, 0, 1}) end for
    return r
end function

-- spawn a monster beside another (D'Sparil's disciples)
procedure summon_beside(integer i, integer typ, atom ang)
    atom x = mobjs[i][MO_X] + 48*cos(ang), y = mobjs[i][MO_Y] + 48*sin(ang)
    integer k = spawn_thing_i(typ, x, y, ang*180/PI, 0, 0)
    if k = 0 then return end if
    sequence r = check_position(k, x, y, mobjs[k][MO_RADIUS], 0, 0)
    if not r[1] then
        mobjs[k][MO_REMOVED] = 1
        if mobjs[k][MO_COUNTKILL] then total_kills -= 1 end if
        return
    end if
    mobjs[k][MO_COUNTKILL] = 0
    total_kills -= 1
    total_kills += 0
    mobjs[k][MO_TARGET] = mobjs[i][MO_TARGET]
    spawn_fx(fog_spr, fog_seq, x, y, mobjs[k][MO_Z], 0)
    set_seq(k, MONSTERS[mobjs[k][MO_DEF]][MD_CHASE], S_CHASE)
end procedure

-- Heretic's A_BossDeath: the last boss of an episode's eighth map kills everything and lowers tag 666
procedure heretic_boss_death(integer i)
    if gamemap != 8 or pl_dead then return end if
    integer typ = mobjs[i][MO_TYPE]
    sequence want = {6, 9, -7, 6, 9}
    if episode < 1 or episode > 5 or typ != want[episode] then return end if
    if not all_dead(typ, i) then return end if
    for k = 1 to length(mobjs) do
        if k != i and shootable(k) and mobjs[k][MO_CLASS] = C_MONSTER then damage_mobj(k, 10000, 0) end if
    end for
    if do_floor_tag(666, FT_LOWEST, 0) then end if
end procedure

procedure heretic_action(integer i, integer a)
    atom x = mobjs[i][MO_X], y = mobjs[i][MO_Y]
    switch a do
        case AC_IMPMEATK then
            if try_melee(i, 5 + and_bits(prnd(), 7), "impat1") then end if
        case AC_IMPMSATK then
            if not shootable(mobjs[i][MO_TARGET]) or prnd() > 64 then
                set_seq(i, MONSTERS[mobjs[i][MO_DEF]][MD_CHASE], S_CHASE)
            else
                sfx_at("impat1", x, y, 2000 + i)
                start_charge(i, 12)
            end if
        case AC_IMPMSATK2 then
            sfx_at("impat2", x, y, 2000 + i)
            if not try_melee(i, 5 + and_bits(prnd(), 7), "") then fire_at(i, HM_IMPBALL, 0) end if
        case AC_IMPFALL then mobjs[i][MO_SOLID] = 0
        case AC_MUMMYATK then
            if try_melee(i, hitdice(2), "mumat2") then end if
        case AC_MUMMYATK2 then
            if not try_melee(i, hitdice(2), "mumat2") then fire_at(i, HM_MUMMYFX, 0) end if
        case AC_MUMMYSOUL then
            spawn_fx("MUMM", HSEQ_SOUL, x, y, mobjs[i][MO_Z] + 10, 1)
        case AC_CLINKATK then
            if try_melee(i, remainder(prnd(), 7) + 3, "clkatk") then end if
        case AC_KNIGHTATK then
            if not try_melee(i, hitdice(3), "kgtat2") then
                sfx_at("kgtatk", x, y, 2000 + i)
                if md_fuzz(i) or prnd() < 40 then fire_at(i, HM_REDAXE, 0) else fire_at(i, HM_AXE, 0) end if
            end if
        case AC_WIZFADE then
            face_target(i)
            mobjs[i][MO_FUZZ] = 0
        case AC_WIZATK3 then
            mobjs[i][MO_FUZZ] = MONSTERS[mobjs[i][MO_DEF]][MD_FUZZ]
            if not try_melee(i, hitdice(4), "") then
                sfx_at("wizatk", x, y, 2000 + i)
                fire_at(i, HM_WIZFX, 0)
                fire_at(i, HM_WIZFX, -PI/32)
                fire_at(i, HM_WIZFX, PI/32)
            end if
        case AC_BEASTATK then
            if not try_melee(i, hitdice(3), "bstatk") then fire_at(i, HM_BEASTBALL, 0) end if
        case AC_SNAKEATK then
            face_target(i)
            fire_at(i, HM_SNAKEA, 0)
        case AC_SNAKEATK2 then
            face_target(i)
            fire_at(i, HM_SNAKEB, 0)
        case AC_LICHATK then
            if not try_melee(i, hitdice(6), "hedat1") then
                integer r = prnd()
                if r < 100 then
                    fire_at(i, HM_LICHICE, 0)
                else
                    -- a fan of fire
                    for k = -1 to 1 do fire_at(i, HM_LICHFIRE, k*PI/16) end for
                end if
            end if
        case AC_MINOATK1 then
            if try_melee(i, hitdice(4), "minat1") then end if
        case AC_MINODECIDE then
            integer t = mobjs[i][MO_TARGET]
            if not shootable(t) then return end if
            sequence tp = tpos(t)
            atom d = approx_dist(tp[1] - x, tp[2] - y)
            face_target(i)
            if melee_range(i) then
                if try_melee(i, hitdice(4), "minat1") then end if
            elsif d >= 64 and d < 512 and prnd() < 150 then
                sfx_at("minat2", x, y, 2000 + i)
                start_charge(i, 13)
            elsif prnd() < 128 then
                -- fire along the floor
                sfx_at("minat3", x, y, 2000 + i)
                for k = -2 to 2 do
                    integer m = launch_missile_i(i, HM_MINOFLOOR, x, y, mobjs[i][MO_Z], mobjs[i][MO_ANG] + k*PI/32, 0)
                end for
            else
                sfx_at("minat2", x, y, 2000 + i)
                for k = -2 to 2 do fire_at(i, HM_MINOFX, k*PI/32) end for
            end if
        case AC_SRCR1ATK then
            face_target(i)
            if not try_melee(i, hitdice(8), "") then
                sfx_at("soratk", x, y, 2000 + i)
                fire_at(i, HM_SRCRFX, 0)
                if mobjs[i][MO_HP]*3 < MONSTERS[mobjs[i][MO_DEF]][MD_HP] then
                    fire_at(i, HM_SRCRFX, PI/16)
                    fire_at(i, HM_SRCRFX, -PI/16)
                end if
            end if
        case AC_SORRISE then
            -- the serpent dies: D'Sparil himself steps down
            sound_start("sorrise", 1, 2000 + i)
            integer k = spawn_thing_i(-7, x, y, mobjs[i][MO_ANG]*180/PI, 0, 0)
            if k then
                mobjs[k][MO_TARGET] = -1
                set_seq(k, MONSTERS[mobjs[k][MO_DEF]][MD_CHASE], S_CHASE)
            end if
        case AC_SOR2ATK then
            face_target(i)
            if not try_melee(i, hitdice(20), "") then
                integer chance = 48
                if mobjs[i][MO_HP]*2 < MONSTERS[mobjs[i][MO_DEF]][MD_HP] then chance = 96 end if
                if prnd() < chance then
                    sfx_at("sorzap", x, y, 2000 + i)
                    summon_beside(i, 15, mobjs[i][MO_ANG] - PI/4)
                    summon_beside(i, 15, mobjs[i][MO_ANG] + PI/4)
                else
                    sfx_at("soratk", x, y, 2000 + i)
                    fire_at(i, HM_SOR2FX, 0)
                end if
            end if
        case AC_SOR2TELE then
            sfx_at("sorpai", x, y, 2000 + i)
            if prnd() < 128 then sor2_teleport(i) end if
        case AC_HBOSSDEATH then heretic_boss_death(i)
        case AC_CHICATK then
            if try_melee(i, 1 + and_bits(prnd(), 1), "chicatk") then end if
        case AC_TIMEBOMB then
            spawn_fx("XPL1", lseq_bright("ABCDEF", 4), x, y, mobjs[i][MO_Z], 0)
            sfx_at("phohit", x, y, 0)
            radius_attack(i, -1, 128)
    end switch
end procedure

function md_fuzz(integer i)
    return MONSTERS[mobjs[i][MO_DEF]][MD_FUZZ]
end function

procedure do_action(integer i, integer a)
    if a >= AC_IMPMEATK then
        heretic_action(i, a)
        return
    end if
    switch a do
        case AC_LOOK then a_look(i)
        case AC_CHASE then a_chase(i)
        case AC_FACE then face_target(i)
        case AC_POSATK then
            sfx_at("pistol", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
            monster_shoot(i, 1)
        case AC_SPOSATK then
            sfx_at("shotgn", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
            monster_shoot(i, 3)
        case AC_TROOPATK then
            face_target(i)
            if melee_range(i) then
                sfx_at("claw", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
                damage_thing(mobjs[i][MO_TARGET], (remainder(prnd(), 8) + 1)*3, i)
            elsif shootable(mobjs[i][MO_TARGET]) then
                monster_missile(i, MSL_IMP)
            end if
        case AC_SARGATK then
            face_target(i)
            if melee_range(i) then damage_thing(mobjs[i][MO_TARGET], (remainder(prnd(), 10) + 1)*4, i) end if
        case AC_BRUISATK then
            if melee_range(i) then
                sfx_at("claw", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
                damage_thing(mobjs[i][MO_TARGET], (remainder(prnd(), 8) + 1)*10, i)
            elsif shootable(mobjs[i][MO_TARGET]) then
                monster_missile(i, MSL_BARON)
            end if
        case AC_HEADATK then
            face_target(i)
            if melee_range(i) then
                damage_thing(mobjs[i][MO_TARGET], (remainder(prnd(), 6) + 1)*10, i)
            elsif shootable(mobjs[i][MO_TARGET]) then
                monster_missile(i, MSL_CACO)
            end if
        case AC_SKULLATK then
            integer t = mobjs[i][MO_TARGET]
            if shootable(t) then
                sequence tp = tpos(t)
                mobjs[i][MO_EXTRA] = or_bits(mobjs[i][MO_EXTRA], X_SKULLFLY)
                sfx_at("sklatk", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
                face_target(i)
                mobjs[i][MO_MOMX] = cos(mobjs[i][MO_ANG])*20
                mobjs[i][MO_MOMY] = sin(mobjs[i][MO_ANG])*20
                atom d = approx_dist(tp[1] - mobjs[i][MO_X], tp[2] - mobjs[i][MO_Y])/20
                if d < 1 then d = 1 end if
                mobjs[i][MO_MOMZ] = (tp[3] + tp[4]/2 - mobjs[i][MO_Z])/d
            end if
        case AC_PAIN then
            sfx_at(MONSTERS[mobjs[i][MO_DEF]][MD_PAINSND], mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
        case AC_SCREAM then
            sequence ds = MONSTERS[mobjs[i][MO_DEF]][MD_DEATHSND]
            if length(ds) then
                if and_bits(MONSTERS[mobjs[i][MO_DEF]][MD_FLAGS], MF_BOSS) then
                    sound_start(ds[rand(length(ds))], 1, 2000 + i)
                else
                    sfx_at(ds[rand(length(ds))], mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
                end if
            end if
        case AC_FALL then mobjs[i][MO_SOLID] = 0
        case AC_EXPLODE then
            integer src = mobjs[i][MO_SOURCE]
            if mobjs[i][MO_CLASS] = C_BARREL then src = mobjs[i][MO_TARGET] end if
            radius_attack(i, src, 128)
            if mobjs[i][MO_CLASS] = C_BARREL then mobjs[i][MO_SOLID] = 0 end if
        case AC_REMOVE then mobjs[i][MO_REMOVED] = 1
        case AC_BARRELSND then sfx_at("barexp", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
        case AC_HOOF then
            sfx_at("hoof", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
            a_chase(i)
        case AC_METAL then
            sfx_at("metal", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
            a_chase(i)
        case AC_BSPWLK then
            sfx_at("bspwlk", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
            a_chase(i)
        case AC_CYBERATK then
            face_target(i)
            if shootable(mobjs[i][MO_TARGET]) then monster_missile(i, MSL_ROCKET) end if
        case AC_CPOSATK then
            sfx_at("shotgn", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
            monster_shoot(i, 1)
        case AC_CPOSREFIRE, AC_SPIDREFIRE then
            -- keep firing while the target is in view
            face_target(i)
            integer lim = 40
            if a = AC_SPIDREFIRE then lim = 10 end if
            if prnd() < lim then return end if
            integer t = mobjs[i][MO_TARGET]
            if not shootable(t) or not mobj_sees(i, t) then
                set_seq(i, MONSTERS[mobjs[i][MO_DEF]][MD_CHASE], S_CHASE)
            else
                enter_frame(i, MONSTERS[mobjs[i][MO_DEF]][MD_REFIRE])
            end if
        case AC_SKELWHOOSH then
            face_target(i)
            sfx_at("skeswg", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
        case AC_SKELFIST then
            face_target(i)
            if melee_range(i) then
                sfx_at("skepch", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
                damage_thing(mobjs[i][MO_TARGET], (remainder(prnd(), 10) + 1)*6, i)
            end if
        case AC_SKELMISSILE then
            face_target(i)
            if shootable(mobjs[i][MO_TARGET]) then
                mobjs[i][MO_Z] += 16       -- missile starts a bit higher
                integer m = monster_missile_i(i, MSL_TRACER, 0)
                mobjs[i][MO_Z] -= 16
                mobjs[m][MO_X] += mobjs[m][MO_MOMX]
                mobjs[m][MO_Y] += mobjs[m][MO_MOMY]
            end if
        case AC_FATRAISE then
            face_target(i)
            sfx_at("manatk", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
        case AC_FATATK1, AC_FATATK2, AC_FATATK3 then
            face_target(i)
            if shootable(mobjs[i][MO_TARGET]) then
                atom sp = PI/16             -- FATSPREAD = ANG90/8
                integer m
                if a = AC_FATATK1 then
                    m = monster_missile_i(i, MSL_FATSHOT, 0)
                    m = monster_missile_i(i, MSL_FATSHOT, sp)
                elsif a = AC_FATATK2 then
                    m = monster_missile_i(i, MSL_FATSHOT, 0)
                    m = monster_missile_i(i, MSL_FATSHOT, -2*sp)
                else
                    m = monster_missile_i(i, MSL_FATSHOT, -sp/2)
                    m = monster_missile_i(i, MSL_FATSHOT, sp/2)
                end if
            end if
        case AC_BSPIATK then
            face_target(i)
            if shootable(mobjs[i][MO_TARGET]) then monster_missile(i, MSL_ARACH) end if
        case AC_PAINATK then
            face_target(i)
            pain_shoot_skull(i, mobjs[i][MO_ANG])
        case AC_PAINDIE then
            mobjs[i][MO_SOLID] = 0
            for k = 1 to 3 do pain_shoot_skull(i, mobjs[i][MO_ANG] + k*PI/2) end for
        case AC_VILECHASE then vile_chase(i)
        case AC_VILESTART then sfx_at("vilatk", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
        case AC_VILETARGET then
            face_target(i)
            integer t = mobjs[i][MO_TARGET]
            if shootable(t) then
                sequence tp = tpos(t)
                integer f = alloc_mobj()
                mobjs[f] = make_mobj(-2, C_FX, tp[1], tp[2], tp[3], 0, "FIRE")
                mobjs[f][MO_TARGET] = t
                mobjs[f][MO_SOURCE] = i
                mobjs[i][MO_ITEM] = f          -- the vile remembers its fire
                set_seq(f, SEQ_FIRE, S_IDLE)
            end if
        case AC_VILEATK then
            face_target(i)
            integer t = mobjs[i][MO_TARGET]
            if shootable(t) and mobj_sees(i, t) then
                sfx_at("barexp", mobjs[i][MO_X], mobjs[i][MO_Y], 2000 + i)
                damage_thing(t, 20, i)
                if t = -1 then
                    pl_momz = 10          -- 1000 / player mass
                else
                    mobjs[t][MO_MOMZ] = 1000/MONSTERS[mobjs[t][MO_DEF]][MD_MASS]
                end if
                integer f = mobjs[i][MO_ITEM]
                if f >= 1 and f <= length(mobjs) and not mobjs[f][MO_REMOVED] and mobjs[f][MO_TYPE] = -2 then
                    radius_attack(f, i, 70)
                end if
            end if
        case AC_KEENDIE then
            mobjs[i][MO_SOLID] = 0
            if all_dead(mobjs[i][MO_TYPE], i) then
                if do_door(666, DT_OPEN) then end if
            end if
        case AC_BOSSDEATH then boss_death(i)
        case AC_BRAINAWAKE then
            sound_start("bossit", 1, 2000 + i)
            set_seq(i, {{'A', 150, AC_BRAINSPIT, 0}}, S_IDLE)
        case AC_BRAINSPIT then brain_spit(i)
        case AC_BRAINPAIN then sound_start("bospn", 1, 2000 + i)
        case AC_BRAINSCREAM then
            -- the Icon of Sin blows apart
            for k = 1 to 24 do
                atom ex = mobjs[i][MO_X] - 196 + k*16, ey = mobjs[i][MO_Y] - 320
                spawn_fx("MISL", SEQ_BRAINEXPL, ex, ey, 128 + rand(512), 0)
            end for
            sound_start("bosdth", 1, 2000 + i)
        case AC_BRAINDIE then exit_level(0)
        case AC_FIRESTART then sfx_at("flamst", mobjs[i][MO_X], mobjs[i][MO_Y], 3500 + i)
        case AC_FIRECRACKLE then sfx_at("flame", mobjs[i][MO_X], mobjs[i][MO_Y], 3500 + i)
        case AC_BRAINEXPLODE then sfx_at("barexp", mobjs[i][MO_X], mobjs[i][MO_Y], 0)
    end switch
end procedure

------------------------------------------------------------------- Doom II / boss helpers
function all_dead(integer typ, integer except)
    for k = 1 to length(mobjs) do
        if k != except and not mobjs[k][MO_REMOVED] and mobjs[k][MO_CLASS] = C_MONSTER
           and mobjs[k][MO_TYPE] = typ and mobjs[k][MO_HP] > 0 then return 0 end if
    end for
    return 1
end function

-- A_BossDeath: what happens when the last boss of a level dies
procedure boss_death(integer i)
    integer typ = mobjs[i][MO_TYPE]
    if pl_dead then return end if
    if commercial then
        if gamemap != 7 or (typ != 67 and typ != 68) then return end if
    else
        if gamemap != 8 and not (episode = 4 and gamemap = 6) then return end if
        switch episode do
            case 1 then if typ != 3003 then return end if
            case 2 then if typ != 16 then return end if
            case 3 then if typ != 7 then return end if
            case 4 then
                if gamemap = 6 and typ != 16 then return end if
                if gamemap = 8 and typ != 7 then return end if
            case else return
        end switch
    end if
    if not all_dead(typ, i) then return end if
    integer ok = 0
    if commercial then
        if typ = 67 then ok = do_floor_tag(666, FT_LOWEST, 0) else ok = do_floor_tag(667, FT_RAISETEXTURE, 0) end if
        return
    end if
    if episode = 1 then
        ok = do_floor_tag(666, FT_LOWEST, 0)
    elsif episode = 4 and gamemap = 6 then
        ok = do_door(666, DT_BLAZEOPEN)
    elsif episode = 4 and gamemap = 8 then
        ok = do_floor_tag(666, FT_LOWEST, 0)
    else
        exit_level(0)
    end if
end procedure

-- A_PainShootSkull
procedure pain_shoot_skull(integer i, atom ang)
    integer count = 0
    for k = 1 to length(mobjs) do
        if not mobjs[k][MO_REMOVED] and mobjs[k][MO_TYPE] = 3006 and mobjs[k][MO_HP] > 0 then count += 1 end if
    end for
    if count > 20 then return end if
    atom pre = 4 + 3*(mobjs[i][MO_RADIUS] + 16)/2
    atom x = mobjs[i][MO_X] + pre*cos(ang), y = mobjs[i][MO_Y] + pre*sin(ang)
    integer k = spawn_thing_i(3006, x, y, ang*180/PI, 0, 0)
    if k = 0 then return end if
    mobjs[k][MO_Z] = mobjs[i][MO_Z] + 8
    sequence r = check_position(k, x, y, 16, 0, 0)
    if not r[1] or not check_sight(mobjs[i][MO_X], mobjs[i][MO_Y], mobjs[i][MO_Z] + 30, x, y, mobjs[k][MO_Z], mobjs[k][MO_Z] + 50) then
        damage_mobj(k, 10000, i)
        return
    end if
    mobjs[k][MO_TARGET] = mobjs[i][MO_TARGET]
    do_action(k, AC_SKULLATK)
end procedure

-- A_VileChase: look for a corpse to bring back, otherwise chase as usual
procedure vile_chase(integer i)
    integer dir = mobjs[i][MO_MOVEDIR]
    if dir != 8 then
        atom sp = MONSTERS[mobjs[i][MO_DEF]][MD_SPEED]
        atom vx = mobjs[i][MO_X] + sp*DIRX[dir+1], vy = mobjs[i][MO_Y] + sp*DIRY[dir+1]
        for k = 1 to length(mobjs) do
            if mobjs[k][MO_REMOVED] or mobjs[k][MO_CLASS] != C_MONSTER or mobjs[k][MO_HP] > 0 then continue end if
            if mobjs[k][MO_TICS] != -1 then continue end if           -- still falling
            sequence cd = MONSTERS[mobjs[k][MO_DEF]]
            if not cd[MD_RAISE] then continue end if
            atom maxd = cd[MD_RADIUS] + 20
            if abs(mobjs[k][MO_X] - vx) > maxd or abs(mobjs[k][MO_Y] - vy) > maxd then continue end if
            -- does the resurrected monster fit?
            mobjs[k][MO_HEIGHT] = cd[MD_HEIGHT]
            sequence r = check_position(k, mobjs[k][MO_X], mobjs[k][MO_Y], cd[MD_RADIUS], 0, 0)
            if not r[1] or r[3] - r[2] < cd[MD_HEIGHT] then
                mobjs[k][MO_HEIGHT] = floor(cd[MD_HEIGHT]/4)
                continue
            end if
            -- raise it
            mobjs[i][MO_TARGET] = k
            face_target(i)
            mobjs[i][MO_TARGET] = -1
            set_seq(i, {{'[',10,0,1}, {'\\',10,0,1}, {']',10,0,1}}, S_ATTACK)
            sfx_at("slop", mobjs[k][MO_X], mobjs[k][MO_Y], 2000 + k)
            mobjs[k][MO_HP] = cd[MD_HP]
            mobjs[k][MO_SOLID] = 1
            mobjs[k][MO_TARGET] = 0
            mobjs[k][MO_EXTRA] = 0
            set_seq(k, raise_seq(cd[MD_DEATH]), S_PAIN)
            return
        end for
    end if
    a_chase(i)
end procedure

-- A_BrainSpit: the Icon of Sin throws a spawn cube at the next target spot
procedure brain_spit(integer i)
    if length(boss_targets) = 0 then return end if
    boss_target_on = remainder(boss_target_on, length(boss_targets)) + 1
    sequence t = boss_targets[boss_target_on]
    atom x = mobjs[i][MO_X], y = mobjs[i][MO_Y], z = mobjs[i][MO_Z] + 16
    atom ang = atan2(t[2] - y, t[1] - x)
    atom dist = sqrt((t[1]-x)*(t[1]-x) + (t[2]-y)*(t[2]-y))
    integer s = point_sector(t[1], t[2])
    atom slope = 0
    if dist > 0 then slope = (sec_floor[s] - z)/dist end if
    integer m = launch_missile_i(i, MSL_CUBE, x, y, z, ang, slope)
    mobjs[m][MO_REACT] = floor(dist/10) + 1          -- tics until it reaches the spot
    mobjs[m][MO_TARGET] = boss_target_on
    sound_start("bospit", 1, 2000 + i)
end procedure

constant SPAWN_TABLE = {{50, 3001}, {90, 3002}, {120, 58}, {130, 71}, {160, 3005}, {162, 64}, {172, 66},
    {192, 68}, {222, 67}, {246, 69}, {256, 3003}}

procedure cube_arrives(integer m)
    sequence t = boss_targets[mobjs[m][MO_TARGET]]
    mobjs[m][MO_REMOVED] = 1
    spawn_fx("FIRE", SEQ_SPAWNFIRE, t[1], t[2], sec_floor[point_sector(t[1], t[2])], 0)
    sfx_at("telept", t[1], t[2], 0)
    integer r = prnd(), typ = 3003
    for k = 1 to length(SPAWN_TABLE) do
        if r < SPAWN_TABLE[k][1] then typ = SPAWN_TABLE[k][2] exit end if
    end for
    -- telefrag whatever is on the spot
    for k = 1 to length(mobjs) do
        if shootable(k) and abs(mobjs[k][MO_X] - t[1]) < mobjs[k][MO_RADIUS] + 32
           and abs(mobjs[k][MO_Y] - t[2]) < mobjs[k][MO_RADIUS] + 32 then damage_mobj(k, 10000, 0) end if
    end for
    integer k = spawn_thing_i(typ, t[1], t[2], 0, 0, 0)
    if k then
        if mobjs[k][MO_COUNTKILL] then total_kills += 0 end if
        if look_for_player(k, 1) then set_seq(k, MONSTERS[mobjs[k][MO_DEF]][MD_CHASE], S_CHASE) end if
    end if
end procedure

procedure skull_fly(integer i)
    if heretic then
        mobjs[i][MO_REACT] += 1
        if mobjs[i][MO_REACT] > 35 then
            mobjs[i][MO_EXTRA] = and_bits(mobjs[i][MO_EXTRA], not_bits(X_SKULLFLY))
            mobjs[i][MO_MOMX] = 0  mobjs[i][MO_MOMY] = 0  mobjs[i][MO_MOMZ] = 0
            set_seq(i, MONSTERS[mobjs[i][MO_DEF]][MD_CHASE], S_CHASE)
            return
        end if
    end if
    atom nx = mobjs[i][MO_X] + mobjs[i][MO_MOMX], ny = mobjs[i][MO_Y] + mobjs[i][MO_MOMY]
    atom nz = mobjs[i][MO_Z] + mobjs[i][MO_MOMZ]
    sequence r = check_position(i, nx, ny, mobjs[i][MO_RADIUS], 0, 0)
    integer stop = 0
    if not r[1] then
        -- hit something: damage the target if we touch it
        integer t = mobjs[i][MO_TARGET]
        if shootable(t) then
            sequence tp = tpos(t)
            if abs(tp[1] - nx) < tp[5] + mobjs[i][MO_RADIUS] + 2 and abs(tp[2] - ny) < tp[5] + mobjs[i][MO_RADIUS] + 2 then
                integer dmul = 3
                if heretic and mobjs[i][MO_TYPE] = 9 then
                    dmul = 4
                    if t = -1 then pl_momx += cos(mobjs[i][MO_ANG])*8  pl_momy += sin(mobjs[i][MO_ANG])*8 end if
                end if
                damage_thing(t, (remainder(prnd(), 8) + 1)*dmul, i)
            end if
        end if
        stop = 1
    elsif nz < r[2] or nz + mobjs[i][MO_HEIGHT] > r[3] then
        stop = 1
    end if
    if stop then
        mobjs[i][MO_EXTRA] = and_bits(mobjs[i][MO_EXTRA], not_bits(X_SKULLFLY))
        mobjs[i][MO_MOMX] = 0  mobjs[i][MO_MOMY] = 0  mobjs[i][MO_MOMZ] = 0
        if heretic then
            set_seq(i, MONSTERS[mobjs[i][MO_DEF]][MD_CHASE], S_CHASE)
        else
            set_seq(i, MONSTERS[mobjs[i][MO_DEF]][MD_SPAWN], S_SPAWN)
        end if
    else
        mobjs[i][MO_X] = nx  mobjs[i][MO_Y] = ny  mobjs[i][MO_Z] = nz
        mobjs[i][MO_SEC] = point_sector(nx, ny)
    end if
end procedure

procedure mobj_tick(integer i)
    if mobjs[i][MO_REMOVED] then return end if
    integer cls = mobjs[i][MO_CLASS]
    if cls = C_MISSILE then
        if mobjs[i][MO_STATE] = S_FLY then
            missile_move(i)
            if mobjs[i][MO_REMOVED] or mobjs[i][MO_STATE] != S_FLY then return end if
        end if
    elsif cls = C_FX then
        mobjs[i][MO_Z] += mobjs[i][MO_MOMZ]
        if mobjs[i][MO_TYPE] = -2 then
            integer t = mobjs[i][MO_TARGET], v = mobjs[i][MO_SOURCE]
            if shootable(t) and v >= 1 and v <= length(mobjs) and shootable(v) and mobj_sees(v, t) then
                sequence tp = tpos(t)
                atom ta = pl_ang
                if t != -1 then ta = mobjs[t][MO_ANG] end if
                mobjs[i][MO_X] = tp[1] + 24*cos(ta)
                mobjs[i][MO_Y] = tp[2] + 24*sin(ta)
                mobjs[i][MO_Z] = tp[3]
                mobjs[i][MO_SEC] = point_sector(mobjs[i][MO_X], mobjs[i][MO_Y])
            end if
        end if
    elsif cls = C_MONSTER then
        if sequence(mobjs[i][MO_MORPH]) then
            mobjs[i][MO_MORPH][2] -= 1
            if mobjs[i][MO_MORPH][2] <= 0 then unmorph_monster(i) end if
        end if
        if and_bits(mobjs[i][MO_EXTRA], X_SKULLFLY) then
            skull_fly(i)
        else
            -- knockback momentum
            atom mvx = mobjs[i][MO_MOMX], mvy = mobjs[i][MO_MOMY]
            if abs(mvx) > 0.1 or abs(mvy) > 0.1 then
                if not monster_try_move(i, mobjs[i][MO_X] + mvx, mobjs[i][MO_Y] + mvy) then
                    mvx = 0  mvy = 0
                end if
                mobjs[i][MO_MOMX] = mvx * 0.90625
                mobjs[i][MO_MOMY] = mvy * 0.90625
            end if
            sequence md = MONSTERS[mobjs[i][MO_DEF]]
            integer s = point_sector(mobjs[i][MO_X], mobjs[i][MO_Y])
            mobjs[i][MO_SEC] = s
            if md[MD_FLOAT] and mobjs[i][MO_HP] > 0 then
                integer t = mobjs[i][MO_TARGET]
                if shootable(t) then
                    sequence tp = tpos(t)
                    atom dist = approx_dist(tp[1] - mobjs[i][MO_X], tp[2] - mobjs[i][MO_Y])
                    atom delta = tp[3] + mobjs[i][MO_HEIGHT]/2 - mobjs[i][MO_Z]
                    if delta < 0 and dist < -delta*3 then
                        mobjs[i][MO_Z] -= 4
                    elsif delta > 0 and dist < delta*3 then
                        mobjs[i][MO_Z] += 4
                    end if
                end if
                if mobjs[i][MO_Z] < sec_floor[s] then mobjs[i][MO_Z] = sec_floor[s] end if
                if mobjs[i][MO_Z] + mobjs[i][MO_HEIGHT] > sec_ceil[s] then mobjs[i][MO_Z] = sec_ceil[s] - mobjs[i][MO_HEIGHT] end if
            elsif md[MD_FLOAT] then
                if mobjs[i][MO_Z] > sec_floor[s] then mobjs[i][MO_Z] = mx(sec_floor[s], mobjs[i][MO_Z] - 4) end if
            else
                mobjs[i][MO_Z] = mx(sec_floor[s], mobjs[i][MO_FLOORZ])
                if mobjs[i][MO_HP] <= 0 then mobjs[i][MO_Z] = sec_floor[s] end if
            end if
        end if
    elsif not mobjs[i][MO_HANG] then
        mobjs[i][MO_Z] = sec_floor[mobjs[i][MO_SEC]]
    end if
    integer t = mobjs[i][MO_TICS]
    if t > 0 then
        t -= 1
        mobjs[i][MO_TICS] = t
        if t = 0 then enter_frame(i, mobjs[i][MO_SIDX] + 1) end if
    end if
end procedure

------------------------------------------------------------------- sector movers
constant MV_SEC=1, MV_KIND=2, MV_TYPE=3, MV_DIR=4, MV_SPEED=5, MV_TOP=6, MV_BOT=7, MV_WAIT=8,
    MV_COUNT=9, MV_DONE=10, MV_PIC=11
constant MV_OLDDIR=12, MV_CRUSH=13, MV_SILENT=14, MV_N=14
constant K_DOOR=1, K_PLAT=2, K_FLOOR=3, K_CEIL=4
constant DT_NORMAL=1, DT_CLOSE30=2, DT_CLOSE=3, DT_OPEN=4, DT_RAISEIN5=5, DT_BLAZERAISE=6, DT_BLAZEOPEN=7, DT_BLAZECLOSE=8
constant PT_DWUS=1, PT_BLAZE=2, PT_NEAREST=3, PT_RAISE24=4, PT_RAISE32=5, PT_PERPETUAL=6
constant CT_LOWERTOFLOOR=1, CT_RAISETOHIGHEST=2, CT_LOWERANDCRUSH=3, CT_CRUSHANDRAISE=4, CT_FASTCRUSH=5, CT_SILENTCRUSH=6
constant FT_LOWER=1, FT_LOWEST=2, FT_TURBO=3, FT_RAISE=4, FT_NEAREST=5, FT_RAISE24=6, FT_RAISE512=7,
    FT_TURBONEAREST=8, FT_STAIRS=9, FT_RAISETEXTURE=10, FT_RAISECRUSH=11, FT_RAISE24CHANGE=12, FT_DONUT=13

function neighbor_vals(integer s, integer want_ceil)
    sequence r = {}
    sequence ls = sec_lines[s]
    for k = 1 to length(ls) do
        integer o = other_sector(ls[k], s)
        if o and o != s then
            if want_ceil then r &= sec_ceil[o] else r &= sec_floor[o] end if
        end if
    end for
    return r
end function

function lowest_ceiling(integer s)
    sequence v = neighbor_vals(s, 1)
    atom m = 32767
    for k = 1 to length(v) do if v[k] < m then m = v[k] end if end for
    return m
end function

function lowest_floor(integer s)
    sequence v = neighbor_vals(s, 0)
    atom m = sec_floor[s]
    for k = 1 to length(v) do if v[k] < m then m = v[k] end if end for
    return m
end function

function highest_floor(integer s)
    sequence v = neighbor_vals(s, 0)
    atom m = -500
    for k = 1 to length(v) do if v[k] > m then m = v[k] end if end for
    return m
end function

function next_higher_floor(integer s)
    sequence v = neighbor_vals(s, 0)
    atom cur = sec_floor[s], m = 32767
    for k = 1 to length(v) do if v[k] > cur and v[k] < m then m = v[k] end if end for
    if m = 32767 then m = cur end if
    return m
end function

function new_mover(integer s, integer kind, integer typ)
    sequence m = repeat(0, MV_N)
    m[MV_SEC] = s  m[MV_KIND] = kind  m[MV_TYPE] = typ
    movers = append(movers, m)
    sec_mover[s] = length(movers)
    return length(movers)
end function

function tagged(integer tag)
    sequence r = {}
    for s = 1 to length(sec_tag) do
        if sec_tag[s] = tag then r &= s end if
    end for
    return r
end function

procedure start_door(integer s, integer typ)
    integer m = new_mover(s, K_DOOR, typ)
    integer blaze = (typ >= DT_BLAZERAISE)
    movers[m][MV_SPEED] = 2 + blaze*6
    movers[m][MV_WAIT] = 150
    if typ = DT_CLOSE or typ = DT_BLAZECLOSE then
        movers[m][MV_TOP] = lowest_ceiling(s) - 4
        movers[m][MV_DIR] = -1
        if blaze then sfx_at("bdcls", pl_x, pl_y, 0) else sfx("dorcls") end if
    elsif typ = DT_CLOSE30 then
        movers[m][MV_TOP] = sec_ceil[s]
        movers[m][MV_DIR] = -1
        sfx("dorcls")
    else
        movers[m][MV_TOP] = lowest_ceiling(s) - 4
        movers[m][MV_DIR] = 1
        if movers[m][MV_TOP] != sec_ceil[s] then
            if blaze then sfx("bdopn") else sfx("doropn") end if
        end if
    end if
end procedure

function do_door(integer tag, integer typ)
    sequence ss = tagged(tag)
    integer ok = 0
    for k = 1 to length(ss) do
        if sec_mover[ss[k]] then continue end if
        start_door(ss[k], typ)
        ok = 1
    end for
    return ok
end function

function has_key(integer k)
    -- k: 1 blue, 2 yellow, 3 red  (card or skull)
    return pl_keys[k] or pl_keys[k+3]
end function

procedure vertical_door(integer li, integer is_player)
    integer sp = ln_special[li]
    if is_player then
        integer need = 0
        if sp = 26 or sp = 32 then need = 1 elsif sp = 27 or sp = 34 then need = 2 elsif sp = 28 or sp = 33 then need = 3 end if
        if need and not has_key(need) then
            show_msg(KEYMSG_DOOR[need])
            sfx("oof")
            return
        end if
    end if
    if ln_s2[li] = 0 then return end if
    integer s = sd_sec[ln_s2[li]]
    if sec_mover[s] then
        integer m = sec_mover[s]
        if movers[m][MV_KIND] = K_DOOR and (sp = 1 or sp = 26 or sp = 27 or sp = 28 or sp = 117) then
            if movers[m][MV_DIR] = -1 then
                movers[m][MV_DIR] = 1
                sfx("doropn")
            else
                if not is_player then return end if
                movers[m][MV_DIR] = -1
                sfx("dorcls")
            end if
        end if
        return
    end if
    integer typ = DT_NORMAL
    if sp >= 31 and sp <= 34 then typ = DT_OPEN  ln_special[li] = 0
    elsif sp = 117 then typ = DT_BLAZERAISE
    elsif sp = 118 then typ = DT_BLAZEOPEN  ln_special[li] = 0
    end if
    start_door(s, typ)
end procedure

function do_plat(integer li, integer typ, integer amount)
    sequence ss = tagged(ln_tag[li])
    integer ok = 0
    for k = 1 to length(ss) do
        integer s = ss[k]
        if sec_mover[s] then continue end if
        integer m = new_mover(s, K_PLAT, typ)
        ok = 1
        if typ = PT_DWUS or typ = PT_BLAZE then
            movers[m][MV_SPEED] = 4 + 4*(typ = PT_BLAZE)
            movers[m][MV_BOT] = lowest_floor(s)
            movers[m][MV_TOP] = sec_floor[s]
            movers[m][MV_WAIT] = 105
            movers[m][MV_DIR] = -1
            sfx_at("pstart", pl_x, pl_y, 3000 + s)
        else
            movers[m][MV_SPEED] = 0.5
            if ln_front[li] then sec_fpic[s] = sec_fpic[ln_front[li]] end if
            if typ = PT_NEAREST then
                movers[m][MV_TOP] = next_higher_floor(s)
                sec_special[s] = 0
            else
                movers[m][MV_TOP] = sec_floor[s] + amount
            end if
            movers[m][MV_BOT] = sec_floor[s]
            movers[m][MV_DIR] = 1
            sfx("stnmov")
        end if
    end for
    return ok
end function

function do_floor(integer li, integer typ)
    return do_floor_tag(ln_tag[li], typ, ln_front[li])
end function

function shortest_lower_texture(integer s)
    integer m = 32767
    sequence ls = sec_lines[s]
    for j = 1 to length(ls) do
        integer l = ls[j]
        if ln_back[l] = 0 then continue end if
        for k = 1 to 2 do
            integer sd = ln_s1[l]
            if k = 2 then sd = ln_s2[l] end if
            if sd and sd_bot[sd] and tex_h[sd_bot[sd]] < m then m = tex_h[sd_bot[sd]] end if
        end for
    end for
    if m = 32767 then m = 64 end if
    return m
end function

-- picsec: sector whose floor texture "change" types copy
function do_floor_tag(integer tag, integer typ, integer picsec)
    sequence ss = tagged(tag)
    integer ok = 0
    for k = 1 to length(ss) do
        integer s = ss[k]
        if sec_mover[s] then continue end if
        integer m = new_mover(s, K_FLOOR, typ)
        ok = 1
        atom dest = sec_floor[s]
        movers[m][MV_SPEED] = 1
        switch typ do
            case FT_LOWER then dest = highest_floor(s)
            case FT_LOWEST then dest = lowest_floor(s)
            case FT_TURBO then
                movers[m][MV_SPEED] = 4
                dest = highest_floor(s)
                if dest != sec_floor[s] then dest += 8 end if
            case FT_RAISE then
                dest = mn(lowest_ceiling(s), sec_ceil[s])
            case FT_NEAREST then dest = next_higher_floor(s)
            case FT_TURBONEAREST then
                movers[m][MV_SPEED] = 4
                dest = next_higher_floor(s)
            case FT_RAISE24 then dest = sec_floor[s] + 24
            case FT_RAISE512 then dest = sec_floor[s] + 512
            case FT_RAISETEXTURE then dest = sec_floor[s] + shortest_lower_texture(s)
            case FT_RAISECRUSH then
                dest = mn(lowest_ceiling(s), sec_ceil[s]) - 8
                movers[m][MV_CRUSH] = 1
            case FT_RAISE24CHANGE then
                dest = sec_floor[s] + 24
                if picsec then
                    sec_fpic[s] = sec_fpic[picsec]
                    sec_special[s] = sec_special[picsec]
                end if
        end switch
        movers[m][MV_BOT] = dest
        if dest < sec_floor[s] then movers[m][MV_DIR] = -1 else movers[m][MV_DIR] = 1 end if
    end for
    return ok
end function

function do_ceiling(integer tag, integer typ)
    sequence ss = tagged(tag)
    integer ok = 0
    -- crushers that were stopped start again
    if typ = CT_CRUSHANDRAISE or typ = CT_FASTCRUSH or typ = CT_SILENTCRUSH then
        for m = 1 to length(movers) do
            if not movers[m][MV_DONE] and movers[m][MV_KIND] = K_CEIL and movers[m][MV_DIR] = 0
               and find(movers[m][MV_SEC], ss) then
                movers[m][MV_DIR] = movers[m][MV_OLDDIR]
                ok = 1
            end if
        end for
    end if
    for k = 1 to length(ss) do
        integer s = ss[k]
        if sec_mover[s] then continue end if
        integer m = new_mover(s, K_CEIL, typ)
        ok = 1
        movers[m][MV_SPEED] = 1
        movers[m][MV_TOP] = sec_ceil[s]
        movers[m][MV_BOT] = sec_floor[s]
        movers[m][MV_DIR] = -1
        switch typ do
            case CT_RAISETOHIGHEST then
                atom hc = sec_ceil[s]
                sequence v = neighbor_vals(s, 1)
                for j = 1 to length(v) do if v[j] > hc then hc = v[j] end if end for
                movers[m][MV_TOP] = hc
                movers[m][MV_DIR] = 1
            case CT_LOWERANDCRUSH then
                movers[m][MV_BOT] = sec_floor[s] + 8
                movers[m][MV_CRUSH] = 1
            case CT_CRUSHANDRAISE, CT_FASTCRUSH, CT_SILENTCRUSH then
                movers[m][MV_BOT] = sec_floor[s] + 8
                movers[m][MV_CRUSH] = 1
                if typ = CT_FASTCRUSH then movers[m][MV_SPEED] = 2 end if
                movers[m][MV_SILENT] = (typ = CT_SILENTCRUSH)
        end switch
    end for
    return ok
end function

-- stop crushers / perpetual lifts with this tag (they can be restarted)
function stop_movers(integer tag, integer kind)
    sequence ss = tagged(tag)
    integer ok = 0
    for m = 1 to length(movers) do
        if not movers[m][MV_DONE] and movers[m][MV_KIND] = kind and movers[m][MV_DIR] != 0
           and find(movers[m][MV_SEC], ss) then
            if kind = K_CEIL or movers[m][MV_TYPE] = PT_PERPETUAL then
                movers[m][MV_OLDDIR] = movers[m][MV_DIR]
                movers[m][MV_DIR] = 0
                movers[m][MV_COUNT] = 0
                movers[m][MV_WAIT] = -1        -- marks "in stasis" for plats
                ok = 1
            end if
        end if
    end for
    return ok
end function

function do_perpetual(integer li)
    sequence ss = tagged(ln_tag[li])
    integer ok = 0
    for m = 1 to length(movers) do
        if not movers[m][MV_DONE] and movers[m][MV_KIND] = K_PLAT and movers[m][MV_TYPE] = PT_PERPETUAL
           and movers[m][MV_WAIT] = -1 and find(movers[m][MV_SEC], ss) then
            movers[m][MV_WAIT] = 105
            movers[m][MV_DIR] = movers[m][MV_OLDDIR]
            ok = 1
        end if
    end for
    for k = 1 to length(ss) do
        integer s = ss[k]
        if sec_mover[s] then continue end if
        integer m = new_mover(s, K_PLAT, PT_PERPETUAL)
        ok = 1
        movers[m][MV_SPEED] = 4
        movers[m][MV_BOT] = lowest_floor(s)
        atom hf = highest_floor(s)
        if hf < sec_floor[s] then hf = sec_floor[s] end if
        movers[m][MV_TOP] = hf
        movers[m][MV_WAIT] = 105
        if and_bits(prnd(), 1) then movers[m][MV_DIR] = 1 else movers[m][MV_DIR] = -1 end if
        sfx_at("pstart", pl_x, pl_y, 3000 + s)
    end for
    return ok
end function

-- EV_DoDonut: the tagged "hole" sector lowers, the ring around it rises, both to the outer floor
function do_donut(integer li)
    sequence ss = tagged(ln_tag[li])
    integer ok = 0
    for k = 1 to length(ss) do
        integer s1 = ss[k]
        if sec_mover[s1] then continue end if
        integer s2 = 0
        sequence ls = sec_lines[s1]
        for j = 1 to length(ls) do
            if ln_back[ls[j]] then s2 = other_sector(ls[j], s1) exit end if
        end for
        if s2 = 0 or sec_mover[s2] then continue end if
        sequence l2 = sec_lines[s2]
        for j = 1 to length(l2) do
            integer l = l2[j]
            if ln_back[l] = 0 then continue end if
            integer s3 = other_sector(l, s2)
            if s3 = 0 or s3 = s1 then continue end if
            integer m = new_mover(s2, K_FLOOR, FT_DONUT)
            movers[m][MV_SPEED] = 0.5  movers[m][MV_BOT] = sec_floor[s3]  movers[m][MV_PIC] = sec_fpic[s3]
            if sec_floor[s3] < sec_floor[s2] then movers[m][MV_DIR] = -1 else movers[m][MV_DIR] = 1 end if
            m = new_mover(s1, K_FLOOR, FT_LOWEST)
            movers[m][MV_SPEED] = 0.5  movers[m][MV_BOT] = sec_floor[s3]
            if sec_floor[s3] < sec_floor[s1] then movers[m][MV_DIR] = -1 else movers[m][MV_DIR] = 1 end if
            ok = 1
            exit
        end for
    end for
    return ok
end function

procedure start_strobe(integer tag)
    sequence ss = tagged(tag)
    for k = 1 to length(ss) do
        integer s = ss[k], minl = sec_light[s]
        sequence ls = sec_lines[s]
        for j = 1 to length(ls) do
            integer o = other_sector(ls[j], s)
            if o and sec_light[o] < minl then minl = sec_light[o] end if
        end for
        if minl = sec_light[s] then minl = 0 end if
        lights = append(lights, {s, 2, minl, sec_light[s], 1, 0, 35, 5})
    end for
end procedure

-- damage things that don't fit between floor and ceiling (crushers), every 4 tics
function crush_sector(integer s, atom newfloor, atom newceil, integer damage)
    integer hit = 0
    if not pl_dead and thing_touches_sector(pl_x, pl_y, 16, s) and newceil - newfloor < 56 then
        hit = 1
        if damage and and_bits(leveltime, 3) = 0 then
            damage_player(10, 0)
            spawn_fx("BLUD", SEQ_BLOOD, pl_x, pl_y, pl_z + 28, 2)
        end if
    end if
    for i = 1 to length(mobjs) do
        if mobjs[i][MO_REMOVED] or not shootable(i) then continue end if
        if thing_touches_sector(mobjs[i][MO_X], mobjs[i][MO_Y], mobjs[i][MO_RADIUS], s)
           and newceil - newfloor < mobjs[i][MO_HEIGHT] then
            hit = 1
            if damage and and_bits(leveltime, 3) = 0 then
                damage_mobj(i, 10, 0)
                spawn_fx("BLUD", SEQ_BLOOD, mobjs[i][MO_X], mobjs[i][MO_Y], mobjs[i][MO_Z] + mobjs[i][MO_HEIGHT]/2, 2)
            end if
        end if
    end for
    return hit
end function

function build_stairs(integer li, integer turbo)
    sequence ss = tagged(ln_tag[li])
    integer ok = 0
    atom size = 8, speed = 0.25
    if turbo then size = 16  speed = 4 end if
    if heretic then
        speed = 1
        if turbo then size = 16 else size = 8 end if
    end if
    for k = 1 to length(ss) do
        integer s = ss[k]
        if sec_mover[s] then continue end if
        ok = 1
        atom height = sec_floor[s] + size
        integer m = new_mover(s, K_FLOOR, FT_STAIRS)
        movers[m][MV_SPEED] = speed  movers[m][MV_BOT] = height  movers[m][MV_DIR] = 1
        integer pic = sec_fpic[s]
        integer more = 1
        while more do
            more = 0
            sequence ls = sec_lines[s]
            for j = 1 to length(ls) do
                integer l = ls[j]
                if ln_back[l] = 0 or ln_front[l] != s then continue end if
                integer t = ln_back[l]
                if sec_fpic[t] != pic then continue end if
                height += size
                if sec_mover[t] then continue end if
                s = t
                m = new_mover(s, K_FLOOR, FT_STAIRS)
                movers[m][MV_SPEED] = speed  movers[m][MV_BOT] = height  movers[m][MV_DIR] = 1
                more = 1
                exit
            end for
        end while
    end for
    return ok
end function

procedure light_set(integer tag, integer level)
    sequence ss = tagged(tag)
    for k = 1 to length(ss) do
        integer s = ss[k], l = level
        if l < 0 then
            -- -1: brightest neighbour, -2: dimmest neighbour
            sequence ls = sec_lines[s]
            if l = -1 then l = 0 else l = sec_light[s] end if
            for j = 1 to length(ls) do
                integer o = other_sector(ls[j], s)
                if o then
                    if level = -1 and sec_light[o] > l then l = sec_light[o] end if
                    if level = -2 and sec_light[o] < l then l = sec_light[o] end if
                end if
            end for
        end if
        sec_light[s] = l
    end for
end procedure

procedure movers_tick()
    for m = 1 to length(movers) do
        if movers[m][MV_DONE] then continue end if
        sequence mv = movers[m]
        integer s = mv[MV_SEC]
        integer done = 0
        if mv[MV_KIND] = K_DOOR then
            integer typ = mv[MV_TYPE]
            if mv[MV_DIR] = 0 then
                mv[MV_COUNT] -= 1
                if mv[MV_COUNT] <= 0 then
                    if typ = DT_NORMAL or typ = DT_BLAZERAISE then
                        mv[MV_DIR] = -1
                        if typ = DT_BLAZERAISE then sfx_at("bdcls", pl_x, pl_y, 0) else sfx_at("dorcls", pl_x, pl_y, 3000 + s) end if
                    elsif typ = DT_RAISEIN5 then
                        mv[MV_DIR] = 1
                        mv[MV_TYPE] = DT_NORMAL
                        sfx_at("doropn", pl_x, pl_y, 3000 + s)
                    elsif typ = DT_CLOSE30 then
                        mv[MV_DIR] = 1
                        sfx_at("doropn", pl_x, pl_y, 3000 + s)
                    end if
                end if
            elsif mv[MV_DIR] = 1 then
                sec_ceil[s] += mv[MV_SPEED]
                if sec_ceil[s] >= mv[MV_TOP] then
                    sec_ceil[s] = mv[MV_TOP]
                    if typ = DT_NORMAL or typ = DT_BLAZERAISE then
                        mv[MV_DIR] = 0
                        mv[MV_COUNT] = mv[MV_WAIT]
                    else
                        done = 1
                    end if
                end if
            else
                atom nc = sec_ceil[s] - mv[MV_SPEED]
                if nc <= sec_floor[s] then
                    sec_ceil[s] = sec_floor[s]
                    if typ = DT_CLOSE30 then
                        mv[MV_DIR] = 0
                        mv[MV_COUNT] = 30*TICRATE
                    else
                        done = 1
                    end if
                elsif sector_blocked(s, sec_floor[s], nc) then
                    if typ != DT_CLOSE and typ != DT_BLAZECLOSE then
                        mv[MV_DIR] = 1
                        sfx("doropn")
                    end if
                else
                    sec_ceil[s] = nc
                end if
            end if
        elsif mv[MV_KIND] = K_PLAT then
            integer perp = (mv[MV_TYPE] = PT_PERPETUAL)
            if mv[MV_DIR] = 0 and mv[MV_WAIT] = -1 then
                -- stopped perpetual lift
            elsif mv[MV_DIR] = 1 then
                atom nf = sec_floor[s] + mv[MV_SPEED]
                if nf >= mv[MV_TOP] then
                    sec_floor[s] = mv[MV_TOP]
                    if perp then
                        mv[MV_DIR] = 0
                        mv[MV_OLDDIR] = -1
                        mv[MV_COUNT] = mv[MV_WAIT]
                    else
                        done = 1
                    end if
                    sfx_at("pstop", pl_x, pl_y, 3000 + s)
                elsif (mv[MV_TYPE] = PT_DWUS or mv[MV_TYPE] = PT_BLAZE or perp) and sector_blocked(s, nf, sec_ceil[s]) then
                    mv[MV_DIR] = -1
                    sfx_at("pstart", pl_x, pl_y, 3000 + s)
                else
                    sec_floor[s] = nf
                end if
            elsif mv[MV_DIR] = -1 then
                sec_floor[s] -= mv[MV_SPEED]
                if sec_floor[s] <= mv[MV_BOT] then
                    sec_floor[s] = mv[MV_BOT]
                    mv[MV_DIR] = 0
                    mv[MV_OLDDIR] = 1
                    mv[MV_COUNT] = mv[MV_WAIT]
                    sfx_at("pstop", pl_x, pl_y, 3000 + s)
                end if
            else
                mv[MV_COUNT] -= 1
                if mv[MV_COUNT] <= 0 then
                    mv[MV_DIR] = 1
                    if perp then mv[MV_DIR] = mv[MV_OLDDIR] end if
                    sfx_at("pstart", pl_x, pl_y, 3000 + s)
                end if
            end if
        elsif mv[MV_KIND] = K_CEIL then
            integer typ = mv[MV_TYPE]
            integer crusher = (typ = CT_CRUSHANDRAISE or typ = CT_FASTCRUSH or typ = CT_SILENTCRUSH)
            if mv[MV_DIR] = 1 then
                sec_ceil[s] += mv[MV_SPEED]
                if sec_ceil[s] >= mv[MV_TOP] then
                    sec_ceil[s] = mv[MV_TOP]
                    if crusher then
                        mv[MV_DIR] = -1
                        if typ = CT_CRUSHANDRAISE then mv[MV_SPEED] = 1 end if
                    else
                        done = 1
                    end if
                    if not mv[MV_SILENT] then sfx_at("pstop", pl_x, pl_y, 3000 + s) end if
                end if
            elsif mv[MV_DIR] = -1 then
                atom nc = sec_ceil[s] - mv[MV_SPEED]
                if nc <= mv[MV_BOT] then
                    sec_ceil[s] = mv[MV_BOT]
                    if crusher then mv[MV_DIR] = 1 else done = 1 end if
                    if not mv[MV_SILENT] then sfx_at("pstop", pl_x, pl_y, 3000 + s) end if
                elsif crush_sector(s, sec_floor[s], nc, mv[MV_CRUSH]) then
                    -- something is in the way: crushers grind slowly, others wait
                    if mv[MV_CRUSH] then
                        if typ = CT_CRUSHANDRAISE or typ = CT_LOWERANDCRUSH then mv[MV_SPEED] = 0.125 end if
                        sec_ceil[s] = nc
                    end if
                else
                    sec_ceil[s] = nc
                end if
            end if
            if not done and mv[MV_DIR] != 0 and not mv[MV_SILENT] and and_bits(leveltime, 7) = 0 then
                sfx_at("stnmov", pl_x, pl_y, 3000 + s)
            end if
        else
            atom dest = mv[MV_BOT]
            if mv[MV_DIR] = 1 then
                atom nf = sec_floor[s] + mv[MV_SPEED]
                if nf > dest then nf = dest end if
                if crush_sector(s, nf, sec_ceil[s], mv[MV_CRUSH]) and not mv[MV_CRUSH] then
                    -- blocked: wait for the thing to move
                else
                    sec_floor[s] = nf
                end if
                if sec_floor[s] >= dest then sec_floor[s] = dest  done = 1 end if
            else
                sec_floor[s] -= mv[MV_SPEED]
                if sec_floor[s] <= dest then sec_floor[s] = dest  done = 1 end if
            end if
            if done then
                if mv[MV_TYPE] = FT_DONUT then
                    sec_fpic[s] = mv[MV_PIC]
                    sec_special[s] = 0
                end if
                sfx_at("pstop", pl_x, pl_y, 3000 + s)
            elsif and_bits(leveltime, 7) = 0 then
                sfx_at("stnmov", pl_x, pl_y, 3000 + s)
            end if
        end if
        if done then
            mv[MV_DONE] = 1
            sec_mover[s] = 0
        end if
        movers[m] = mv
    end for
    -- compact
    integer active = 0
    for m = 1 to length(movers) do if not movers[m][MV_DONE] then active = 1 exit end if end for
    if not active then movers = {} end if
end procedure

------------------------------------------------------------------- lights
procedure spawn_lights()
    lights = {}
    for s = 1 to length(sec_special) do
        integer sp = sec_special[s]
        integer minl = sec_light[s]
        sequence ls = sec_lines[s]
        for j = 1 to length(ls) do
            integer o = other_sector(ls[j], s)
            if o and sec_light[o] < minl then minl = sec_light[o] end if
        end for
        integer maxl = sec_light[s]
        if sp = 1 then
            lights = append(lights, {s, 1, minl, maxl, and_bits(prnd(), 64) + 1, 0, 7, 64})
        elsif sp = 2 or sp = 3 or sp = 4 or sp = 12 or sp = 13 then
            integer dark = 15
            if sp = 3 or sp = 12 then dark = 35 end if
            if minl = maxl then minl = 0 end if
            integer cnt = and_bits(prnd(), 7) + 1
            if sp = 12 or sp = 13 then cnt = 1 end if
            lights = append(lights, {s, 2, minl, maxl, cnt, 0, dark, 5})
        elsif sp = 8 then
            lights = append(lights, {s, 3, minl, maxl, 0, -1, 0, 0})
        elsif sp = 10 then
            integer m = new_mover(s, K_DOOR, DT_NORMAL)
            movers[m][MV_SPEED] = 2  movers[m][MV_TOP] = sec_ceil[s]  movers[m][MV_WAIT] = 150
            movers[m][MV_DIR] = 0  movers[m][MV_COUNT] = 30*TICRATE
            sec_special[s] = 0
        elsif sp = 14 then
            integer m = new_mover(s, K_DOOR, DT_RAISEIN5)
            movers[m][MV_SPEED] = 2  movers[m][MV_TOP] = lowest_ceiling(s) - 4  movers[m][MV_WAIT] = 150
            movers[m][MV_DIR] = 0  movers[m][MV_COUNT] = 5*60*TICRATE
            sec_special[s] = 0
        elsif sp = 17 then
            lights = append(lights, {s, 4, minl + 16, maxl, 4, 0, 0, 0})
        end if
    end for
end procedure

procedure lights_tick()
    for k = 1 to length(lights) do
        sequence l = lights[k]
        integer s = l[1]
        switch l[2] do
            case 1 then
                l[5] -= 1
                if l[5] <= 0 then
                    if sec_light[s] = l[4] then
                        sec_light[s] = l[3]  l[5] = and_bits(prnd(), l[7]) + 1
                    else
                        sec_light[s] = l[4]  l[5] = and_bits(prnd(), l[8]) + 1
                    end if
                end if
            case 2 then
                l[5] -= 1
                if l[5] <= 0 then
                    if sec_light[s] = l[3] then
                        sec_light[s] = l[4]  l[5] = l[8]
                    else
                        sec_light[s] = l[3]  l[5] = l[7]
                    end if
                end if
            case 3 then
                if l[6] = -1 then
                    sec_light[s] -= 8
                    if sec_light[s] <= l[3] then sec_light[s] += 8  l[6] = 1 end if
                else
                    sec_light[s] += 8
                    if sec_light[s] >= l[4] then sec_light[s] -= 8  l[6] = -1 end if
                end if
            case 4 then
                l[5] -= 1
                if l[5] <= 0 then
                    integer amount = and_bits(prnd(), 3)*16
                    if sec_light[s] - amount < l[3] then sec_light[s] = l[3] else sec_light[s] = l[4] - amount end if
                    l[5] = 4
                end if
        end switch
        lights[k] = l
    end for
end procedure

------------------------------------------------------------------- switches & line specials
procedure change_switch(integer li, integer repeatable)
    integer sd = ln_s1[li]
    if sd = 0 then return end if
    sequence fields = {sd_top, sd_mid, sd_bot}
    for f = 1 to 3 do
        integer t = fields[f][sd]
        if t = 0 then continue end if
        sequence nm = tex_name[t]
        if length(nm) > 3 and (equal(nm[1..3], "SW1") or equal(nm[1..3], "SW2")) then
            sequence other = nm
            if nm[3] = '1' then other[3] = '2' else other[3] = '1' end if
            integer nt = tex_find(other)
            if nt then
                if f = 1 then sd_top[sd] = nt elsif f = 2 then sd_mid[sd] = nt else sd_bot[sd] = nt end if
                if repeatable then buttons = append(buttons, {sd, f, t, TICRATE}) end if
                if ln_special[li] = 11 then sfx("swtchx") else sfx("swtchn") end if
                return
            end if
        end if
    end for
end procedure

procedure buttons_tick()
    integer k = 1
    while k <= length(buttons) do
        buttons[k][4] -= 1
        if buttons[k][4] <= 0 then
            integer sd = buttons[k][1], f = buttons[k][2], t = buttons[k][3]
            if f = 1 then sd_top[sd] = t elsif f = 2 then sd_mid[sd] = t else sd_bot[sd] = t end if
            sfx("swtchn")
            buttons = buttons[1..k-1] & buttons[k+1..$]
        else
            k += 1
        end if
    end while
end procedure

-- teleport destination (thing type 14) in a sector with this tag: {x, y, angle, sector} or {}
function teleport_dest(integer tag)
    sequence ss = tagged(tag)
    for i = 1 to length(map_things) do
        sequence t = map_things[i]
        if t[4] != 14 then continue end if
        integer s = point_sector(t[1], t[2])
        if find(s, ss) then return {t[1], t[2], t[3]*PI/180, s} end if
    end for
    return {}
end function

-- a monster walking over a teleport line; only if nothing blocks the destination
function teleport_monster(integer li, integer side, integer i)
    if side = 1 then return 0 end if
    sequence d = teleport_dest(ln_tag[li])
    if length(d) = 0 then return 0 end if
    atom ox = mobjs[i][MO_X], oy = mobjs[i][MO_Y], oz = mobjs[i][MO_Z]
    sequence r = check_position(i, d[1], d[2], mobjs[i][MO_RADIUS], 0, 0)
    if not r[1] then return 0 end if
    mobjs[i][MO_X] = d[1]  mobjs[i][MO_Y] = d[2]  mobjs[i][MO_ANG] = d[3]
    mobjs[i][MO_Z] = sec_floor[d[4]]  mobjs[i][MO_FLOORZ] = sec_floor[d[4]]  mobjs[i][MO_SEC] = d[4]
    mobjs[i][MO_MOMX] = 0  mobjs[i][MO_MOMY] = 0
    mobjs[i][MO_REACT] = 18
    spawn_fx(fog_spr, fog_seq, ox, oy, oz, 0)
    spawn_fx(fog_spr, fog_seq, d[1] + 20*cos(d[3]), d[2] + 20*sin(d[3]), sec_floor[d[4]], 0)
    sfx_at("telept", d[1], d[2], 2000 + i)
    return 1
end function

-- the walk-over lines Doom lets monsters trigger
procedure monster_cross(integer i, atom x1, atom y1, atom x2, atom y2)
    for k = 1 to length(walk_lines) do
        integer li = walk_lines[k]
        integer sp = ln_special[li]
        if not (sp = 39 or sp = 97 or sp = 125 or sp = 126 or sp = 4 or sp = 10 or sp = 88) then continue end if
        if ln_maxx[li] < mn(x1, x2) or ln_minx[li] > mx(x1, x2) or ln_maxy[li] < mn(y1, y2) or ln_miny[li] > mx(y1, y2) then continue end if
        integer s1 = line_side(li, x1, y1)
        if s1 = line_side(li, x2, y2) then continue end if
        if seg_cross(x1, y1, x2, y2, vert_x[ln_v1[li]], vert_y[ln_v1[li]], vert_x[ln_v2[li]], vert_y[ln_v2[li]]) < 0 then continue end if
        switch sp do
            case 39, 125 then if teleport_monster(li, s1, i) then ln_special[li] = 0 end if
            case 97, 126 then if teleport_monster(li, s1, i) then end if
            case 4 then if do_door(ln_tag[li], DT_NORMAL) then end if  ln_special[li] = 0
            case 10 then if do_plat(li, PT_DWUS, 0) then end if  ln_special[li] = 0
            case 88 then if do_plat(li, PT_DWUS, 0) then end if
        end switch
        return
    end for
end procedure

procedure teleport(integer li, integer side)
    if side = 1 then return end if
    sequence ss = tagged(ln_tag[li])
    for i = 1 to length(map_things) do
        sequence t = map_things[i]
        if t[4] != 14 then continue end if
        integer s = point_sector(t[1], t[2])
        if find(s, ss) then
            -- telefrag anything standing on the destination
            for k = 1 to length(mobjs) do
                if shootable(k) and abs(mobjs[k][MO_X] - t[1]) < mobjs[k][MO_RADIUS] + 16
                   and abs(mobjs[k][MO_Y] - t[2]) < mobjs[k][MO_RADIUS] + 16 then damage_mobj(k, 10000, -1) end if
            end for
            spawn_fx(fog_spr, fog_seq, pl_x, pl_y, pl_z, 0)
            teleport_count += 1
            pl_x = t[1]  pl_y = t[2]  pl_z = sec_floor[s]  pl_ang = t[3]*PI/180
            pl_momx = 0  pl_momy = 0  pl_momz = 0
            pl_floorz = sec_floor[s]  pl_ceilz = sec_ceil[s]
            pl_reaction = 18
            spawn_fx(fog_spr, fog_seq, pl_x + 20*cos(pl_ang), pl_y + 20*sin(pl_ang), pl_z, 0)
            sfx("telept")
            return
        end if
    end for
end procedure

procedure exit_level(integer secret)
    exit_pending = 1
    secret_exit = secret
end procedure

-- how: 1 = use, 2 = walk, 3 = gun
procedure activate_line(integer li, integer side, integer how)
    integer sp = ln_special[li], tag = ln_tag[li]
    integer ok = 0, once = 0, sw = 0
    if heretic then
        -- Heretic's own specials (it has none of Doom's 99, 105..141)
        if sp = 48 or sp = 99 then return end if
        if how = 2 then
            switch sp do
                case 100 then
                    if do_door(tag, DT_BLAZERAISE) then end if
                    ln_special[li] = 0
                    return
                case 105 then
                    exit_level(1)
                    ln_special[li] = 0
                    return
                case 106 then
                    if build_stairs(li, 1) then end if
                    ln_special[li] = 0
                    return
            end switch
            if sp > 104 then return end if
        elsif how = 1 then
            if sp = 107 then
                if side = 1 then return end if
                if build_stairs(li, 1) then end if
                change_switch(li, 0)
                ln_special[li] = 0
                return
            end if
            if sp > 104 then return end if
        end if
    end if
    if how = 3 then
        switch sp do
            case 24 then ok = do_floor(li, FT_RAISE)  once = 1
            case 46 then ok = do_door(tag, DT_OPEN)
            case 47 then ok = do_plat(li, PT_NEAREST, 0)  once = 1
            case else return
        end switch
        change_switch(li, not once)
        if once then ln_special[li] = 0 end if
        return
    end if
    if how = 2 then
        switch sp do
            case 2 then ok = do_door(tag, DT_OPEN) once = 1
            case 3 then ok = do_door(tag, DT_CLOSE) once = 1
            case 4 then ok = do_door(tag, DT_NORMAL) once = 1
            case 5 then ok = do_floor(li, FT_RAISE) once = 1
            case 8 then ok = build_stairs(li, 0) once = 1
            case 10 then ok = do_plat(li, PT_DWUS, 0) once = 1
            case 12 then light_set(tag, -1) once = 1
            case 13 then light_set(tag, 255) once = 1
            case 16 then ok = do_door(tag, DT_CLOSE30) once = 1
            case 19 then ok = do_floor(li, FT_LOWER) once = 1
            case 22 then ok = do_plat(li, PT_NEAREST, 0) once = 1
            case 35 then light_set(tag, 35) once = 1
            case 36 then ok = do_floor(li, FT_TURBO) once = 1
            case 37 then ok = do_floor(li, FT_LOWEST) once = 1
            case 38 then ok = do_floor(li, FT_LOWEST) once = 1
            case 39 then teleport(li, side) once = 1
            case 125, 126 then return
            case 52 then exit_level(0)
            case 58 then ok = do_floor(li, FT_RAISE24) once = 1
            case 59 then ok = do_floor(li, FT_RAISE24CHANGE) once = 1
            case 6 then ok = do_ceiling(tag, CT_FASTCRUSH) once = 1
            case 25 then ok = do_ceiling(tag, CT_CRUSHANDRAISE) once = 1
            case 141 then ok = do_ceiling(tag, CT_SILENTCRUSH) once = 1
            case 73 then ok = do_ceiling(tag, CT_CRUSHANDRAISE)
            case 77 then ok = do_ceiling(tag, CT_FASTCRUSH)
            case 57 then ok = stop_movers(tag, K_CEIL) once = 1
            case 74 then ok = stop_movers(tag, K_CEIL)
            case 40 then ok = do_ceiling(tag, CT_RAISETOHIGHEST) once = 1
            case 44 then ok = do_ceiling(tag, CT_LOWERANDCRUSH) once = 1
            case 72 then ok = do_ceiling(tag, CT_LOWERANDCRUSH)
            case 53 then ok = do_perpetual(li) once = 1
            case 87 then ok = do_perpetual(li)
            case 54 then ok = stop_movers(tag, K_PLAT) once = 1
            case 89 then ok = stop_movers(tag, K_PLAT)
            case 100 then ok = build_stairs(li, 1) once = 1
            case 17 then start_strobe(tag) once = 1
            case 30 then ok = do_floor(li, FT_RAISETEXTURE) once = 1
            case 96 then ok = do_floor(li, FT_RAISETEXTURE)
            case 56 then ok = do_floor(li, FT_RAISECRUSH) once = 1
            case 94 then ok = do_floor(li, FT_RAISECRUSH)
            case 75 then ok = do_door(tag, DT_CLOSE)
            case 76 then ok = do_door(tag, DT_CLOSE30)
            case 79 then light_set(tag, 35)
            case 80 then light_set(tag, -1)
            case 81 then light_set(tag, 255)
            case 82 then ok = do_floor(li, FT_LOWEST)
            case 83 then ok = do_floor(li, FT_LOWER)
            case 84 then ok = do_floor(li, FT_LOWEST)
            case 86 then ok = do_door(tag, DT_OPEN)
            case 88 then ok = do_plat(li, PT_DWUS, 0)
            case 90 then ok = do_door(tag, DT_NORMAL)
            case 91 then ok = do_floor(li, FT_RAISE)
            case 92 then ok = do_floor(li, FT_RAISE24)
            case 93 then ok = do_floor(li, FT_RAISE24CHANGE)
            case 95 then ok = do_plat(li, PT_NEAREST, 0)
            case 97 then teleport(li, side)
            case 98 then ok = do_floor(li, FT_TURBO)
            case 104 then light_set(tag, -2) once = 1
            case 105 then ok = do_door(tag, DT_BLAZERAISE)
            case 106 then ok = do_door(tag, DT_BLAZEOPEN)
            case 107 then ok = do_door(tag, DT_BLAZECLOSE)
            case 108 then ok = do_door(tag, DT_BLAZERAISE) once = 1
            case 109 then ok = do_door(tag, DT_BLAZEOPEN) once = 1
            case 110 then ok = do_door(tag, DT_BLAZECLOSE) once = 1
            case 119 then ok = do_floor(li, FT_NEAREST) once = 1
            case 120 then ok = do_plat(li, PT_BLAZE, 0)
            case 121 then ok = do_plat(li, PT_BLAZE, 0) once = 1
            case 124 then exit_level(1)
            case 128 then ok = do_floor(li, FT_NEAREST)
            case 129 then ok = do_floor(li, FT_TURBONEAREST)
            case 130 then ok = do_floor(li, FT_TURBONEAREST) once = 1
            case else return
        end switch
        if once then ln_special[li] = 0 end if
        return
    end if
    -- use
    if side = 1 then return end if
    switch sp do
        case 1, 26, 27, 28, 31, 32, 33, 34, 117, 118 then
            vertical_door(li, 1)
            return
        case 7 then ok = build_stairs(li, 0) once = 1
        case 9 then ok = do_donut(li) once = 1
        case 41 then ok = do_ceiling(tag, CT_LOWERTOFLOOR) once = 1
        case 43 then ok = do_ceiling(tag, CT_LOWERTOFLOOR)
        case 49 then ok = do_ceiling(tag, CT_CRUSHANDRAISE) once = 1
        case 55 then ok = do_floor(li, FT_RAISECRUSH) once = 1
        case 65 then ok = do_floor(li, FT_RAISECRUSH)
        case 11 then change_switch(li, 0) exit_level(0) return
        case 51 then change_switch(li, 0) exit_level(1) return
        case 14 then ok = do_plat(li, PT_RAISE32, 32) once = 1
        case 15 then ok = do_plat(li, PT_RAISE24, 24) once = 1
        case 18 then ok = do_floor(li, FT_NEAREST) once = 1
        case 20 then ok = do_plat(li, PT_NEAREST, 0) once = 1
        case 21 then ok = do_plat(li, PT_DWUS, 0) once = 1
        case 23 then ok = do_floor(li, FT_LOWEST) once = 1
        case 29 then ok = do_door(tag, DT_NORMAL) once = 1
        case 50 then ok = do_door(tag, DT_CLOSE) once = 1
        case 71 then ok = do_floor(li, FT_TURBO) once = 1
        case 101 then ok = do_floor(li, FT_RAISE) once = 1
        case 102 then ok = do_floor(li, FT_LOWER) once = 1
        case 103 then ok = do_door(tag, DT_OPEN) once = 1
        case 111 then ok = do_door(tag, DT_BLAZERAISE) once = 1
        case 112 then ok = do_door(tag, DT_BLAZEOPEN) once = 1
        case 113 then ok = do_door(tag, DT_BLAZECLOSE) once = 1
        case 122 then ok = do_plat(li, PT_BLAZE, 0) once = 1
        case 127 then ok = build_stairs(li, 1) once = 1
        case 131 then ok = do_floor(li, FT_TURBONEAREST) once = 1
        case 140 then ok = do_floor(li, FT_RAISE512) once = 1
        case 42 then ok = do_door(tag, DT_CLOSE)
        case 45 then ok = do_floor(li, FT_LOWER)
        case 60 then ok = do_floor(li, FT_LOWEST)
        case 61 then ok = do_door(tag, DT_OPEN)
        case 62 then ok = do_plat(li, PT_DWUS, 0)
        case 63 then ok = do_door(tag, DT_NORMAL)
        case 64 then ok = do_floor(li, FT_RAISE)
        case 66 then ok = do_plat(li, PT_RAISE24, 24)
        case 67 then ok = do_plat(li, PT_RAISE32, 32)
        case 68 then ok = do_plat(li, PT_NEAREST, 0)
        case 69 then ok = do_floor(li, FT_NEAREST)
        case 70 then ok = do_floor(li, FT_TURBO)
        case 114 then ok = do_door(tag, DT_BLAZERAISE)
        case 115 then ok = do_door(tag, DT_BLAZEOPEN)
        case 116 then ok = do_door(tag, DT_BLAZECLOSE)
        case 123 then ok = do_plat(li, PT_BLAZE, 0)
        case 132 then ok = do_floor(li, FT_TURBONEAREST)
        case 138 then light_set(tag, 255) ok = 1
        case 139 then light_set(tag, 35) ok = 1
        case 99, 133, 134, 135, 136, 137 then
            integer need = 1
            if sp = 134 or sp = 135 then need = 3 elsif sp = 136 or sp = 137 then need = 2 end if
            if not has_key(need) then
                show_msg(KEYMSG_OBJ[need])
                sfx("oof")
                return
            end if
            ok = do_door(tag, DT_BLAZEOPEN)
            once = (sp = 133 or sp = 135 or sp = 137)
        case else
            return
    end switch
    if ok or sp = 7 or sp = 127 then
        change_switch(li, not once)
        if once then ln_special[li] = 0 end if
    end if
end procedure

procedure use_lines()
    atom ex = pl_x + cos(pl_ang)*64, ey = pl_y + sin(pl_ang)*64
    sequence lh = line_hits(pl_x, pl_y, ex, ey)
    for h = 1 to length(lh) do
        integer li = lh[h][2]
        if ln_special[li] then
            activate_line(li, line_side(li, pl_x, pl_y), 1)
            return
        end if
        if ln_back[li] = 0 or open_top(li) <= open_bot(li) then
            sfx("noway")
            return
        end if
    end for
end procedure

procedure cross_lines(atom x1, atom y1, atom x2, atom y2)
    for k = 1 to length(walk_lines) do
        integer li = walk_lines[k]
        if ln_special[li] = 0 then continue end if
        if ln_maxx[li] < mn(x1, x2) or ln_minx[li] > mx(x1, x2) or ln_maxy[li] < mn(y1, y2) or ln_miny[li] > mx(y1, y2) then continue end if
        integer s1 = line_side(li, x1, y1), s2 = line_side(li, x2, y2)
        if s1 != s2 then
            if seg_cross(x1, y1, x2, y2, vert_x[ln_v1[li]], vert_y[ln_v1[li]], vert_x[ln_v2[li]], vert_y[ln_v2[li]]) >= 0 then
                activate_line(li, s1, 2)
            end if
        end if
    end for
end procedure

------------------------------------------------------------------- items
procedure give_ammo(integer a, integer n)
    if a = 0 then return end if
    if skill = 1 or skill = 5 then n *= 2 end if
    integer had = pl_ammo[a]
    pl_ammo[a] = mn(pl_ammo[a] + n, pl_maxammo[a])
    -- auto-switch like Doom when you had none
    if had = 0 and heretic then
        if pl_weapon = 1 or pl_weapon = 8 then
            for w = 2 to 7 do
                if pl_weapons[w] and WEAPONS[w][3] = a then pl_pending = w exit end if
            end for
        end if
    elsif had = 0 then
        if a = 1 and pl_weapon = 1 then
            if pl_weapons[4] then pl_pending = 4 else pl_pending = 2 end if
        elsif a = 2 and (pl_weapon = 1 or pl_weapon = 2) and pl_weapons[3] then
            pl_pending = 3
        end if
    end if
end procedure

function inv_count()
    integer n = 0
    for k = 1 to length(pl_inv) do if pl_inv[k] then n += 1 end if end for
    return n
end function

procedure touch_item(integer i)
    sequence it = ITEMS[mobjs[i][MO_DEF]]
    integer kind = it[6], a = it[7], b = it[8]
    sequence msg = it[9]
    sequence snd = "itemup"
    switch kind do
        case K_HEALTH then
            if pl_health >= 100 then return end if
            pl_health = mn(pl_health + a, 100)
            if a = 25 and pl_health - 25 < 25 and not heretic then msg = "Picked up a medikit that you REALLY need!" end if
        case K_ARTI then
            if pl_inv[a] >= 16 then return end if
            pl_inv[a] += 1
            if pl_inv[pl_invsel] = 0 or pl_inv[a] = 1 and inv_count() = 1 then pl_invsel = a end if
            snd = "artiup"
        case K_BONUSH then pl_health = mn(pl_health + 1, 200)
        case K_BONUSA then
            pl_armor = mn(pl_armor + 1, 200)
            if pl_armortype = 0 then pl_armortype = 1 end if
        case K_ARMOR then
            if pl_armor >= a then return end if
            pl_armor = a
            pl_armortype = b
        case K_SOUL then
            pl_health = mn(pl_health + 100, 200)
            snd = "getpow"
        case K_AMMO then
            if pl_ammo[a] >= pl_maxammo[a] then return end if
            integer n = b
            if mobjs[i][MO_DROPPED] then n = floor(n/2) end if
            give_ammo(a, n)
        case K_BACKPACK then
            if not pl_backpack then
                pl_maxammo *= 2
                pl_backpack = 1
            end if
            for k = 1 to length(BACKPACK_AMMO) do give_ammo(k, BACKPACK_AMMO[k]) end for
        case K_WEAPON then
            integer gave = not pl_weapons[a]
            if b then
                integer at = WEAPONS[a][3]
                if pl_ammo[at] < pl_maxammo[at] then gave = 1 end if
                integer n = b
                if mobjs[i][MO_DROPPED] then n = floor(n/2) end if
                give_ammo(at, n)
            end if
            if not gave then return end if
            if not pl_weapons[a] then
                pl_weapons[a] = 1
                pl_pending = a
                face_grin = 2*TICRATE
            end if
            snd = "wpnup"
        case K_KEY then
            if not pl_keys[a] then pl_keys[a] = 1 end if
            if heretic then snd = "keyup" end if
        case K_MEGA then
            pl_health = 200
            pl_armor = 200
            pl_armortype = 2
            snd = "getpow"
        case K_POWER then
            switch a do
                case PW_INVUL then pl_powers[a] = 30*TICRATE
                case PW_STRENGTH then
                    pl_health = mx(pl_health, 100)
                    pl_powers[a] = 1
                    pl_pending = 1
                case PW_INVIS then pl_powers[a] = 60*TICRATE
                case PW_SUIT then pl_powers[a] = 60*TICRATE
                case PW_MAP then
                    allmap = 1
                    if heretic then snd = "itemup" end if
                case PW_VISOR then pl_powers[a] = 120*TICRATE
            end switch
            snd = "getpow"
    end switch
    if heretic and kind = K_POWER and a = PW_MAP then
        if it[10] then items += 1 end if
        mobjs[i][MO_REMOVED] = 1
        pl_bonuscount += 6
        show_msg(msg)
        sfx("itemup")
        return
    end if
    if it[10] then items += 1 end if
    mobjs[i][MO_REMOVED] = 1
    pl_bonuscount += 6
    show_msg(msg)
    sfx(snd)
end procedure

------------------------------------------------------------------- player
procedure set_psp_ready()
    psp_state = 0
    psp_spr = WEAPONS[pl_weapon][1]
    psp_frame = WEAPONS[pl_weapon][2]
end procedure

function has_ammo(integer w)
    integer at = WEAPONS[w][3]
    if at = 0 then return 1 end if
    return pl_ammo[at] >= WEAPONS[w][4]
end function

procedure pick_weapon()
    -- Doom's P_CheckAmmo order
    sequence order = {6, 9, 4, 3, 2, 8, 5, 7, 1}
    if heretic then order = {5, 4, 3, 7, 2, 8, 1} end if
    for k = 1 to length(order) do
        integer w = order[k]
        if pl_weapons[w] and has_ammo(w) then
            if not heretic and (w = 5 or w = 7) then continue end if
            pl_pending = w
            exit
        end if
    end for
    if pl_pending = pl_weapon then return end if
    psp_state = 2
end procedure

procedure start_flash(sequence fs)
    flash_seq = fs
    if length(fs) then
        flash_idx = 1
        flash_tics = fs[1][3]
        extralight = fs[1][4]
    end if
end procedure

procedure gun_shot(integer accurate)
    atom a = pl_ang
    if not accurate then a += (prnd() - prnd())*PI/8192 end if
    line_attack(-1, pl_x, pl_y, pl_z + 36, a, MAXRANGE, 5*(remainder(prnd(), 3) + 1))
end procedure

function aim_slope(atom ang)
    sequence r = hitscan(pl_x, pl_y, pl_z + 32, ang, 1024, -1)
    if r[1] = 2 then
        atom d = approx_dist(r[3] - pl_x, r[4] - pl_y)
        if d > 0 then return (r[5] - (pl_z + 32))/d end if
    end if
    if freeaim then return tan(pl_pitch) end if
    return 0
end function


-- Heretic weapons: hitscan helper with its own puff
procedure h_melee(integer range, integer dmg, sequence puff, sequence pseq, sequence hitsnd, sequence misssnd)
    atom ang = pl_ang + (prnd() - prnd())*PI/8192
    sequence r = hitscan(pl_x, pl_y, pl_z + 36, ang, range, -1)
    puff_spr = puff  puff_seq = pseq
    line_attack(-1, pl_x, pl_y, pl_z + 36, ang, range, dmg)
    if r[1] = 2 then
        if length(hitsnd) then sfx(hitsnd) end if
        sequence tp = tpos(r[2])
        pl_ang = atan2(tp[2] - pl_y, tp[1] - pl_x)
    elsif length(misssnd) then
        sfx(misssnd)
    end if
end procedure

procedure h_use_ammo(integer w, integer n)
    integer at = WEAPONS[w][3]
    if at then pl_ammo[at] = mx(0, pl_ammo[at] - n) end if
end procedure

function h_missile(integer kind, atom ang)
    return launch_missile_i(-1, kind, pl_x, pl_y, pl_z + 32, ang, aim_slope(ang))
end function

procedure heretic_weapon(integer a)
    integer pw = (pl_powers[PW_TOME] > 0)
    integer m
    switch a do
        case WA_STAFF then
            integer dmg = 5 + and_bits(prnd(), 15)
            if pw then dmg = 18 + and_bits(prnd(), 63) end if
            h_melee(MELEERANGE, dmg, "PUF3", HSEQ_PUFF_STAFF, "stfhit", "")
        case WA_GAUNTLET then
            integer dmg = hitdice(2)
            if pw then dmg = hitdice(2)*2 end if
            integer before = pl_health
            h_melee(MELEERANGE + 1, dmg, "PUF1", HSEQ_PUFF_GAUNT, "gnthit", "gntful")
            if pw and pl_health < 100 then pl_health = mn(100, pl_health + floor(dmg/2)) end if
        case WA_WAND then
            sfx("gldhit")
            h_use_ammo(2, 1)
            puff_spr = "PUF2"  puff_seq = HSEQ_PUFF_WAND
            integer shots = 1
            if pw then shots = 3 end if
            for k = 1 to shots do
                atom ang = pl_ang
                if pl_refire or k > 1 then ang += (prnd() - prnd())*PI/16384*5 end if
                line_attack(-1, pl_x, pl_y, pl_z + 36, ang, MAXRANGE, 7 + and_bits(prnd(), 7))
            end for
            noise_alert()
        case WA_CROSSBOW then
            sfx("bowsht")
            h_use_ammo(3, 1)
            m = h_missile(HM_BOLT, pl_ang)
            m = h_missile(HM_BOLTSIDE, pl_ang - PI/40)
            m = h_missile(HM_BOLTSIDE, pl_ang + PI/40)
            if pw then
                m = h_missile(HM_BOLT, pl_ang - PI/20)
                m = h_missile(HM_BOLT, pl_ang + PI/20)
            end if
            noise_alert()
        case WA_CLAW then
            sfx("blssht")
            h_use_ammo(4, 1)
            puff_spr = "FX17"  puff_seq = HSEQ_PUFF_CLAW
            atom ang = pl_ang
            if pl_refire then ang += (prnd() - prnd())*PI/16384*5 end if
            integer dmg = hitdice(4)
            if pw then dmg *= 2 end if
            line_attack(-1, pl_x, pl_y, pl_z + 36, ang, MAXRANGE, dmg)
            noise_alert()
        case WA_HELLSTAFF then
            sfx("hrnsht")
            h_use_ammo(5, 1)
            m = h_missile(HM_HORNROD, pl_ang + (prnd() - prnd())*PI/16384*2)
            if pw then m = h_missile(HM_HORNROD, pl_ang + PI/64) end if
            noise_alert()
        case WA_PHOENIX then
            sfx("phosht")
            h_use_ammo(6, 1)
            m = h_missile(HM_PHOENIX, pl_ang)
            -- recoil
            pl_momx -= cos(pl_ang)*4
            pl_momy -= sin(pl_ang)*4
            noise_alert()
        case WA_MACE then
            if pl_ammo[6] < 1 then return end if
            sfx("lobsht")
            h_use_ammo(7, 1)
            atom ang = pl_ang + (and_bits(prnd(), 7) - 4)*PI/128
            m = h_missile(HM_MACE, ang)
            if m then
                mobjs[m][MO_MOMZ] += 2 + (and_bits(prnd(), 3))/2
                if pw then mobjs[m][MO_DEF] = HM_MACE end if
            end if
            noise_alert()
    end switch
    puff_spr = "PUF2"  puff_seq = HSEQ_PUFF_WAND
end procedure

procedure weapon_action(integer a)
    integer w = pl_weapon
    if a >= WA_STAFF then
        heretic_weapon(a)
        return
    end if
    switch a do
        case WA_PISTOL then
            sfx("pistol")
            pl_ammo[1] -= 1
            start_flash(WEAPONS[2][6])
            gun_shot(pl_refire = 0)
            noise_alert()
        case WA_SHOTGUN then
            sfx("shotgn")
            pl_ammo[2] -= 1
            start_flash(WEAPONS[3][6])
            for p = 1 to 7 do gun_shot(0) end for
            noise_alert()
        case WA_CGUN1, WA_CGUN2 then
            if pl_ammo[1] < 1 then return end if
            sfx("pistol")
            pl_ammo[1] -= 1
            if a = WA_CGUN1 then start_flash({{"CHGF",'A',5,1}}) else start_flash({{"CHGF",'B',5,2}}) end if
            gun_shot(pl_refire = 0)
            noise_alert()
        case WA_PUNCH then
            integer dmg = (remainder(prnd(), 10) + 1)*2
            if pl_powers[PW_STRENGTH] then dmg *= 10 end if
            atom ang = pl_ang + (prnd() - prnd())*PI/8192
            sequence r = hitscan(pl_x, pl_y, pl_z + 36, ang, MELEERANGE + 1, -1)
            line_attack(-1, pl_x, pl_y, pl_z + 36, ang, MELEERANGE + 1, dmg)
            if r[1] = 2 then
                sfx("punch")
                sequence tp = tpos(r[2])
                pl_ang = atan2(tp[2] - pl_y, tp[1] - pl_x)
            end if
        case WA_SAW then
            atom ang = pl_ang + (prnd() - prnd())*PI/8192
            sequence r = hitscan(pl_x, pl_y, pl_z + 36, ang, MELEERANGE + 2, -1)
            if r[1] = 2 then
                line_attack(-1, pl_x, pl_y, pl_z + 36, ang, MELEERANGE + 2, 2*(remainder(prnd(), 10) + 1))
                sfx("sawhit")
            else
                sfx("sawful")
            end if
        case WA_GUNFLASH then
            start_flash(WEAPONS[w][6])
        case WA_MISSILE then
            pl_ammo[4] -= 1
            launch_missile(-1, MSL_ROCKET, pl_x, pl_y, pl_z + 32, pl_ang, aim_slope(pl_ang))
            noise_alert()
        case WA_PLASMA then
            pl_ammo[3] -= 1
            start_flash(WEAPONS[6][6])
            launch_missile(-1, MSL_PLASMA, pl_x, pl_y, pl_z + 32, pl_ang, aim_slope(pl_ang))
            noise_alert()
        case WA_BFG then
            pl_ammo[3] -= 40
            launch_missile(-1, MSL_BFG, pl_x, pl_y, pl_z + 32, pl_ang, aim_slope(pl_ang))
            noise_alert()
        case WA_SSG then
            sfx("dshtgn")
            pl_ammo[2] -= 2
            start_flash(WEAPONS[9][6])
            atom base = pl_pitch
            for p = 1 to 20 do
                atom pa = pl_ang + (prnd() - prnd())*PI/4096
                if freeaim then pl_pitch = base + (prnd() - prnd())*0.00049 end if
                line_attack(-1, pl_x, pl_y, pl_z + 36, pa, MAXRANGE, 5*(remainder(prnd(), 3) + 1))
            end for
            pl_pitch = base
            noise_alert()
        case WA_CHECKRELOAD then
            if pl_ammo[2] < 2 then pick_weapon() end if
        case WA_OPENSSG then sfx("dbopn")
        case WA_LOADSSG then sfx("dbload")
        case WA_CLOSESSG then
            sfx("dbcls")
            weapon_action(WA_REFIRE)
        case WA_REFIRE then
            if pl_attackdown and pl_pending = pl_weapon and not pl_dead and has_ammo(pl_weapon) then
                pl_refire += 1
                psp_idx = 0
                psp_tics = 0
            else
                pl_refire = 0
                if not has_ammo(pl_weapon) then pick_weapon() end if
            end if
    end switch
end procedure

procedure psp_tick(integer fire)
    pl_attackdown = fire
    -- flash
    if flash_tics > 0 then
        flash_tics -= 1
        if flash_tics = 0 then
            flash_idx += 1
            if flash_idx > length(flash_seq) then
                flash_idx = 0
                extralight = 0
            else
                flash_tics = flash_seq[flash_idx][3]
                extralight = flash_seq[flash_idx][4]
            end if
        end if
    end if
    if psp_state = 0 then
        -- ready: bob
        atom ang = 2*PI*and_bits(128*leveltime, 8191)/8192
        psp_sx = 1 + pl_bob*cos(ang)
        psp_sy = 32 + pl_bob*sin(and_bits(128*leveltime, 4095)*2*PI/8192)
        psp_spr = WEAPONS[pl_weapon][1]
        psp_frame = WEAPONS[pl_weapon][2]
        if heretic then
            sequence ra = WEAPONS[pl_weapon][7]
            if length(ra) then psp_frame = ra[1][remainder(floor(leveltime/ra[2]), length(ra[1])) + 1] end if
        elsif pl_weapon = 8 then
            psp_frame = 'C' + and_bits(floor(leveltime/4), 1)
        end if
        if pl_pending != pl_weapon or pl_dead then
            psp_state = 2
            if pl_weapon = 8 and not heretic then sfx("sawup") end if
        elsif fire and has_ammo(pl_weapon) then
            psp_state = 1
            psp_idx = 0
            psp_tics = 0
            psp_sx = 1
            psp_sy = 32
        end if
    end if
    if psp_state = 1 then
        sequence fs = WEAPONS[pl_weapon][5]
        psp_tics -= 1
        for guard = 1 to 10 do
            if psp_tics > 0 then exit end if
            psp_idx += 1
            if psp_idx > length(fs) then
                set_psp_ready()
                exit
            end if
            psp_spr = fs[psp_idx][1]
            psp_frame = fs[psp_idx][2]
            psp_tics = fs[psp_idx][3]
            if fs[psp_idx][4] then weapon_action(fs[psp_idx][4]) end if
            if psp_state != 1 then exit end if
        end for
    elsif psp_state = 2 then
        psp_sy += 6
        if psp_sy >= 128 then
            psp_sy = 128
            if pl_dead then return end if
            pl_weapon = pl_pending
            psp_state = 3
            psp_spr = WEAPONS[pl_weapon][1]
            psp_frame = WEAPONS[pl_weapon][2]
            if pl_weapon = 8 and not heretic then sfx("sawup") end if
        end if
    elsif psp_state = 3 then
        psp_sy -= 6
        if psp_sy <= 32 then
            psp_sy = 32
            psp_state = 0
        end if
    end if
end procedure

integer teleport_count = 0
function p_try_move(atom nx, atom ny)
    sequence r = check_position(0, nx, ny, 16, 1, 0)
    if not r[1] then return 0 end if
    if not noclip then
        if r[3] - r[2] < 56 then return 0 end if
        if r[3] - pl_z < 56 then return 0 end if
        if r[2] - pl_z > 24 then return 0 end if
    end if
    integer tc = teleport_count
    cross_lines(pl_x, pl_y, nx, ny)
    -- a teleport line moved us: keep the new position (and stop this move)
    if teleport_count != tc then return 1 end if
    pl_x = nx
    pl_y = ny
    pl_floorz = r[2]
    pl_ceilz = r[3]
    return 1
end function

-- cmd = {forward, side, turn(radians), fire, use, weaponslot}
procedure player_think(sequence cmd)
    if pl_reaction > 0 then
        pl_reaction -= 1
        cmd = {0, 0, cmd[3], 0, 0, 0}
    end if
    if pl_dead then
        pl_pitch *= 0.9
        -- P_DeathThink
        if pl_viewheight > 6 then pl_viewheight -= 1 end if
        if pl_viewheight < 6 then pl_viewheight = 6 end if
        pl_deltaview = 0
        if pl_attacker > 0 and pl_attacker <= length(mobjs) then
            sequence tp = tpos(pl_attacker)
            atom want = atan2(tp[2] - pl_y, tp[1] - pl_x)
            atom d = norm_ang(want - pl_ang)
            if abs(d) > 0.1 then pl_ang += d/8 end if
        end if
        if pl_damagecount > 0 then pl_damagecount -= 1 end if
        if cmd[5] and not pl_usedown and leveltime > 0 then restart_level() return end if
        pl_usedown = cmd[5]
        psp_tick(0)
        atom fz = sec_floor[point_sector(pl_x, pl_y)]
        if pl_z > fz then pl_z = mx(fz, pl_z - 4) end if
        pl_viewz = pl_z + pl_viewheight
        return
    end if

    pl_ang += cmd[3]
    -- cmd[7]: change of view pitch (mouse look / look keys); cmd[8] = 1 centres the view
    if length(cmd) >= 8 and cmd[8] then pl_pitch = 0 end if
    if length(cmd) >= 7 and freeaim then pl_pitch += cmd[7] end if
    if not freeaim then pl_pitch = 0 end if
    if pl_pitch > MAXPITCH then pl_pitch = MAXPITCH elsif pl_pitch < -MAXPITCH then pl_pitch = -MAXPITCH end if
    integer onground = (pl_z <= pl_floorz)
    integer flying = heretic and pl_powers[PW_FLIGHT] > 0
    if onground or flying then
        atom fwd = cmd[1]/32, sd = cmd[2]/32
        pl_momx += fwd*cos(pl_ang) + sd*cos(pl_ang - PI/2)
        pl_momy += fwd*sin(pl_ang) + sd*sin(pl_ang - PI/2)
    end if
    -- XY movement
    if pl_momx > 30 then pl_momx = 30 elsif pl_momx < -30 then pl_momx = -30 end if
    if pl_momy > 30 then pl_momy = 30 elsif pl_momy < -30 then pl_momy = -30 end if
    integer steps = 1
    if abs(pl_momx) > 15 or abs(pl_momy) > 15 then steps = 2 end if
    integer tc0 = teleport_count
    for st = 1 to steps do
        if teleport_count != tc0 then exit end if
        atom sx = pl_momx/steps, sy = pl_momy/steps
        if not p_try_move(pl_x + sx, pl_y + sy) then
            if p_try_move(pl_x + sx, pl_y) then
                pl_momy = 0
            elsif p_try_move(pl_x, pl_y + sy) then
                pl_momx = 0
            else
                pl_momx = 0  pl_momy = 0
            end if
            exit
        end if
    end for
    if onground or flying then
        if abs(pl_momx) < 0.0625 and abs(pl_momy) < 0.0625 and cmd[1] = 0 and cmd[2] = 0 then
            pl_momx = 0  pl_momy = 0
        else
            atom fr = 0.90625
            if heretic and onground and sec_special[point_sector(pl_x, pl_y)] = 15 then fr = 0.97 end if
            pl_momx *= fr
            pl_momy *= fr
        end if
    end if
    -- refresh floor/ceiling (sectors may have moved)
    sequence r = check_position(0, pl_x, pl_y, 16, 1, 0)
    pl_floorz = r[2]
    pl_ceilz = r[3]
    -- Z movement
    if pl_z < pl_floorz then
        pl_viewheight -= pl_floorz - pl_z
        pl_deltaview = (41 - pl_viewheight)/8
        pl_z = pl_floorz
    end if
    if flying then
        -- Wings of Wrath: fly up and down, no gravity
        integer fl = 0
        if length(cmd) >= 9 then fl = cmd[9] end if
        pl_momz = fl*5
        pl_z += pl_momz
        if pl_z < pl_floorz then pl_z = pl_floorz end if
        if pl_z + 56 > pl_ceilz then pl_z = pl_ceilz - 56 end if
        if fl = 0 then pl_momz = 0 end if
    elsif pl_z > pl_floorz or pl_momz > 0 then
        if pl_momz = 0 then pl_momz = -2 else pl_momz -= 1 end if
        pl_z += pl_momz
        if pl_z <= pl_floorz then
            if pl_momz < -8 then
                pl_deltaview = pl_momz/8
                sfx("oof")
            end if
            pl_z = pl_floorz
            pl_momz = 0
        end if
    else
        pl_momz = 0
    end if
    if pl_z + 56 > pl_ceilz then pl_z = mx(pl_floorz, pl_ceilz - 56) end if

    -- view height & bob (P_CalcHeight)
    pl_bob = (pl_momx*pl_momx + pl_momy*pl_momy)/4
    if pl_bob > 16 then pl_bob = 16 end if
    atom bob = pl_bob/2 * sin(2*PI*remainder(leveltime, 20)/20)
    pl_viewheight += pl_deltaview
    if pl_viewheight > 41 then
        pl_viewheight = 41
        pl_deltaview = 0
    end if
    if pl_viewheight < 20.5 then
        pl_viewheight = 20.5
        if pl_deltaview <= 0 then pl_deltaview = 0.01 end if
    end if
    if pl_deltaview != 0 then
        pl_deltaview += 0.25
        if pl_deltaview = 0 then pl_deltaview = 0.01 end if
    end if
    pl_viewz = pl_z + pl_viewheight + bob
    if pl_viewz > pl_ceilz - 4 then pl_viewz = pl_ceilz - 4 end if

    -- weapon change
    if cmd[6] then
        integer w = cmd[6]
        if w = 1 and pl_weapons[8] and not (pl_weapon = 8 and pl_powers[PW_STRENGTH]) then
            if pl_weapon = 8 then w = 1 else w = 8 end if
        end if
        if w = 3 and pl_weapons[9] and (pl_weapon != 9 or not pl_weapons[3]) then
            if pl_weapon = 9 and pl_weapons[3] then w = 3 else w = 9 end if
        end if
        if pl_weapons[w] and w != pl_weapon then pl_pending = w end if
    end if
    -- use
    if cmd[5] and not pl_usedown then use_lines() end if
    pl_usedown = cmd[5]
    psp_tick(cmd[4])

    -- sector specials
    integer s = point_sector(pl_x, pl_y)
    if heretic then
        heretic_sector(s)
    elsif pl_z = sec_floor[s] then
        integer sp = sec_special[s]
        integer dmg = 0
        if sp = 5 then dmg = 10 elsif sp = 7 then dmg = 5 elsif sp = 16 or sp = 4 then dmg = 20 end if
        if sp = 11 then
            godmode = 0
            if and_bits(leveltime, 31) = 0 then damage_player(20, 0) end if
            if pl_health <= 10 then exit_level(0) end if
        end if
        if sp = 9 then
            secrets += 1
            sec_special[s] = 0
        end if
        if dmg and and_bits(leveltime, 31) = 0 then
            if not pl_powers[PW_SUIT] or (dmg = 20 and prnd() < 5) then damage_player(dmg, 0) end if
        end if
    end if
    -- items
    for i = 1 to length(mobjs) do
        if mobjs[i][MO_CLASS] != C_ITEM or mobjs[i][MO_REMOVED] then continue end if
        if abs(mobjs[i][MO_X] - pl_x) < 36 and abs(mobjs[i][MO_Y] - pl_y) < 36 then
            atom tz = mobjs[i][MO_Z]
            if tz <= pl_z + 56 and tz + 16 >= pl_z - 8 then touch_item(i) end if
        end if
    end for
    -- powers
    for p = 1 to length(pl_powers) do
        if p != PW_STRENGTH and pl_powers[p] > 0 then
            pl_powers[p] -= 1
            if heretic and pl_powers[p] = 0 and p = PW_TOME then
                show_msg("")
            end if
        end if
    end for
    if inv_tics > 0 then inv_tics -= 1 end if
    if pl_powers[PW_STRENGTH] then pl_powers[PW_STRENGTH] += 1 end if
    if pl_damagecount > 0 then pl_damagecount -= 1 end if
    if pl_bonuscount > 0 then pl_bonuscount -= 1 end if
end procedure


-- Heretic floor specials: lava, sludge, currents, wind, secrets
constant PUSHTAB = {0.15625, 0.3125, 0.78125, 0.9375, 1.09375}, WINDTAB = {0.15625, 0.3125, 0.78125}
procedure heretic_sector(integer s)
    integer sp = sec_special[s]
    if sp = 0 then return end if
    -- wind blows whether or not you're on the ground
    if sp >= 40 and sp <= 51 then
        integer d = floor((sp - 40)/3), k = remainder(sp - 40, 3) + 1
        atom f = WINDTAB[k]
        if d = 0 then pl_momx += f elsif d = 1 then pl_momy += f elsif d = 2 then pl_momy -= f else pl_momx -= f end if
        return
    end if
    if pl_z != sec_floor[s] then return end if
    switch sp do
        case 4 then
            pl_momx += 0.875
            if and_bits(leveltime, 15) = 0 then damage_player(5, 0) sfx("burn") end if
        case 5 then if and_bits(leveltime, 15) = 0 then damage_player(5, 0) sfx("burn") end if
        case 16 then if and_bits(leveltime, 15) = 0 then damage_player(8, 0) sfx("burn") end if
        case 7 then if and_bits(leveltime, 31) = 0 then damage_player(4, 0) end if
        case 9 then
            secrets += 1
            sec_special[s] = 0
            show_msg("YOU FOUND A SECRET AREA!")
        case else
            if sp >= 20 and sp <= 39 then
                integer d = floor((sp - 20)/5), k = remainder(sp - 20, 5) + 1
                atom f = PUSHTAB[k]
                if d = 0 then pl_momx += f elsif d = 1 then pl_momy += f elsif d = 2 then pl_momy -= f else pl_momx -= f end if
            end if
    end switch
end procedure

-- Heretic inventory: cycle and use artifacts
global procedure inv_next(integer dir)
    if not heretic or gamestate != GS_LEVEL then return end if
    inv_tics = 5*TICRATE
    integer n = length(pl_inv)
    for k = 1 to n do
        pl_invsel = remainder(pl_invsel - 1 + dir + n, n) + 1
        if pl_inv[pl_invsel] then return end if
    end for
end procedure

global procedure inv_use()
    if not heretic or gamestate != GS_LEVEL or pl_dead then return end if
    integer a = pl_invsel
    if pl_inv[a] = 0 then return end if
    integer used = 1
    switch a do
        case ART_FLASK then
            if pl_health >= 100 then used = 0 else pl_health = mn(100, pl_health + 25) end if
        case ART_URN then
            if pl_health >= 100 then used = 0 else pl_health = 100 end if
        case ART_SHADOW then pl_powers[PW_INVIS] = 60*TICRATE
        case ART_RING then pl_powers[PW_INVUL] = 30*TICRATE
        case ART_TOME then
            pl_powers[PW_TOME] = 40*TICRATE
        case ART_TORCH then pl_powers[PW_VISOR] = 120*TICRATE
        case ART_BOMB then
            integer k = alloc_mobj()
            mobjs[k] = make_mobj(-3, C_FX, pl_x + 24*cos(pl_ang), pl_y + 24*sin(pl_ang), pl_z, 0, "FBMB")
            mobjs[k][MO_SOURCE] = -1
            set_seq(k, {{'A', 10, 0, 0}, {'B', 10, 0, 0}, {'C', 10, 0, 0}, {'D', 10, 0, 0}, {'E', 6, AC_TIMEBOMB, 1}}, S_IDLE)
        case ART_EGG then
            for k = -2 to 2 do
                integer m = launch_missile_i(-1, HM_EGG, pl_x, pl_y, pl_z + 32, pl_ang + k*PI/24, aim_slope(pl_ang))
            end for
        case ART_WINGS then pl_powers[PW_FLIGHT] = 60*TICRATE
        case ART_CHAOS then
            spawn_fx(fog_spr, fog_seq, pl_x, pl_y, pl_z, 0)
            set_player_pos(pl_startx, pl_starty, pl_startang)
            spawn_fx(fog_spr, fog_seq, pl_x + 20*cos(pl_ang), pl_y + 20*sin(pl_ang), pl_z, 0)
            sfx("telept")
            pl_reaction = 18
    end switch
    if not used then return end if
    pl_inv[a] -= 1
    sfx("artiuse")
    inv_tics = 3*TICRATE
    if pl_inv[a] = 0 then inv_next(1) end if
end procedure

------------------------------------------------------------------- status face
procedure face_tick(integer fire)
    integer lvl = floor((100 - mn(100, mx(0, pl_health)))*5/101)
    if pl_dead then
        face_name = "STFDEAD0"
        return
    end if
    if face_tics > 0 then face_tics -= 1 end if
    if fire then face_rampage += 1 else face_rampage = 0 end if
    if face_grin > 0 then
        face_grin -= 1
        face_name = sprintf("STFEVL%d", lvl)
        face_tics = 0
        return
    end if
    if pl_damagecount > 0 and pl_attacker != 0 and face_tics = 0 then
        if face_lasthealth - pl_health > 20 then
            face_name = sprintf("STFOUCH%d", lvl)
        else
            sequence tp = tpos(pl_attacker)
            atom d = norm_ang(atan2(tp[2] - pl_y, tp[1] - pl_x) - pl_ang)
            if d > PI/4 then
                face_name = sprintf("STFTL%d0", lvl)
            elsif d < -PI/4 then
                face_name = sprintf("STFTR%d0", lvl)
            else
                face_name = sprintf("STFKILL%d", lvl)
            end if
        end if
        face_tics = TICRATE
        face_lasthealth = pl_health
        return
    end if
    if face_tics = 0 then
        if face_rampage > 2*TICRATE then
            face_name = sprintf("STFKILL%d", lvl)
        elsif godmode or pl_powers[PW_INVUL] then
            face_name = "STFGOD0"
        else
            face_name = sprintf("STFST%d%d", {lvl, remainder(prnd(), 3)})
        end if
        face_tics = floor(TICRATE/2)
        face_lasthealth = pl_health
    end if
end procedure

------------------------------------------------------------------- level management
global function map_lump_name(integer e, integer m)
    if commercial then return sprintf("MAP%02d", m) end if
    return sprintf("E%dM%d", {e, m})
end function

global function level_title(integer e, integer m)
    if commercial then return sprintf("Level %d", m) end if
    if heretic then
        sequence hn = {H1NAMES, H2NAMES, H3NAMES, H4NAMES, H5NAMES}
        if e >= 1 and e <= 5 and m >= 1 and m <= 9 then return sprintf("E%dM%d:  %s", {e, m, hn[e][m]}) end if
        return map_lump_name(e, m)
    end if
    sequence names = {E1NAMES, E2NAMES, E3NAMES, E4NAMES}
    if e >= 1 and e <= 4 and m >= 1 and m <= 9 then
        return sprintf("E%dM%d: %s", {e, m, names[e][m]})
    end if
    return map_lump_name(e, m)
end function

global procedure reset_player()
    pl_health = 100  pl_armor = 0  pl_armortype = 0
    pl_ammo = {50, 0, 0, 0}  pl_maxammo = {200, 50, 300, 50}  pl_backpack = 0
    if heretic then
        pl_ammo = {50, 0, 0, 0, 0, 0}  pl_maxammo = H_MAXAMMO
        pl_inv = repeat(0, 10)  pl_invsel = 1
    end if
    pl_weapons = {1, 1, 0, 0, 0, 0, 0, 0, 0}
    pl_weapon = 2  pl_pending = 2
end procedure

global procedure start_level(integer e, integer m)
    episode = e
    gamemap = m
    if not load_level(map_lump_name(e, m)) then
        printf(2, "Map %s not found\n", {map_lump_name(e, m)})
        gamestate = GS_TITLE
        return
    end if
    ln_mapped = repeat(0, length(ln_v1))
    sec_mover = repeat(0, length(sec_floor))
    sec_sound = repeat(0, length(sec_floor))
    sec_soundtarget = repeat(0, length(sec_floor))
    movers = {}  buttons = {}  mobjs = {}  boss_targets = {}  boss_target_on = 0
    boss_spots = {}  pod_gens = {}  scroll_lines = {}  scroll_secs = {}  sec_fscroll = {}
    total_kills = 0  total_items = 0  total_secrets = 0  kills = 0  items = 0  secrets = 0
    leveltime = 0  exit_pending = 0  automap = 0  allmap = 0
    pl_keys = {0, 0, 0, 0, 0, 0}
    pl_powers = {0, 0, 0, 0, 0, 0, 0, 0}
    pl_dead = 0  pl_damagecount = 0  pl_bonuscount = 0  pl_attacker = 0  pl_reaction = 0
    pl_momx = 0  pl_momy = 0  pl_momz = 0  pl_viewheight = 41  pl_deltaview = 0  pl_pitch = 0
    extralight = 0  flash_tics = 0
    walk_lines = {}
    for li = 1 to length(ln_special) do
        if ln_special[li] then walk_lines &= li end if
    end for
    for s = 1 to length(sec_special) do
        if sec_special[s] = 9 then total_secrets += 1 end if
    end for
    -- scrolling walls (48 left; Heretic 99 right) and Heretic's flowing floors
    for li = 1 to length(ln_special) do
        if ln_special[li] = 48 or (heretic and ln_special[li] = 99) then scroll_lines &= li end if
    end for
    if heretic then
        sec_fscroll = repeat(0, length(sec_special))
        for s = 1 to length(sec_special) do
            if sec_special[s] = 4 or (sec_special[s] >= 20 and sec_special[s] <= 24) then scroll_secs &= s end if
        end for
    end if
    -- sky
    sky_mid = 100
    if heretic then
        sequence hs = {"SKY1", "SKY2", "SKY3", "SKY1", "SKY3"}
        if e >= 1 and e <= 5 then sky_tex = tex_find(hs[e]) else sky_tex = tex_find("SKY1") end if
        if sky_tex and tex_h[sky_tex] >= 200 then sky_mid = 200 end if
    elsif commercial then
        if m < 12 then sky_tex = tex_find("SKY1") elsif m < 21 then sky_tex = tex_find("SKY2") else sky_tex = tex_find("SKY3") end if
    else
        sky_tex = tex_find(sprintf("SKY%d", e))
    end if
    if sky_tex = 0 then sky_tex = tex_find("SKY1") end if
    -- things
    integer skillbit = 2
    if skill <= 2 then skillbit = 1 elsif skill >= 4 then skillbit = 4 end if
    for i = 1 to length(map_things) do
        sequence t = map_things[i]
        if t[4] = 1 then
            pl_x = t[1]  pl_y = t[2]  pl_ang = t[3]*PI/180
            pl_startx = t[1]  pl_starty = t[2]  pl_startang = t[3]
            integer s = point_sector(pl_x, pl_y)
            pl_z = sec_floor[s]  pl_floorz = pl_z  pl_ceilz = sec_ceil[s]
            continue
        end if
        if and_bits(t[5], 16) then continue end if
        if not and_bits(t[5], skillbit) then continue end if
        spawn_thing(t[4], t[1], t[2], t[3], t[5], 0)
    end for
    spawn_lights()
    pl_viewz = pl_z + 41
    set_psp_ready()
    psp_sy = 32
    if pl_weapon != pl_pending then pl_weapon = pl_pending end if
    set_psp_ready()
    msg_tics = 0
    face_name = "STFST01"
    gamestate = GS_LEVEL
    usergame = 1
    wipe_request = 1
    music_play(level_music(e, m), 1)
end procedure

procedure restart_level()
    reset_player()
    start_level(episode, gamemap)
end procedure

procedure compute_next()
    next_e = episode
    if commercial then
        if secret_exit then
            if gamemap = 15 then next_m = 31 elsif gamemap = 31 then next_m = 32 else next_m = gamemap + 1 end if
        elsif gamemap = 31 or gamemap = 32 then
            next_m = 16
        else
            next_m = gamemap + 1
        end if
        return
    end if
    if secret_exit then
        next_m = 9
    elsif gamemap = 9 and heretic then
        if episode >= 1 and episode <= 5 then next_m = H_SECRET_FROM[episode] + 1 else next_m = 1 end if
    elsif gamemap = 9 then
        next_m = SECRET_RETURN[episode]
    else
        next_m = gamemap + 1
    end if
end procedure

------------------------------------------------------------------- tic
procedure scrollers_tick()
    for k = 1 to length(scroll_lines) do
        integer li = scroll_lines[k]
        if ln_s1[li] = 0 then continue end if
        if ln_special[li] = 48 then sd_xoff[ln_s1[li]] += 1 else sd_xoff[ln_s1[li]] -= 1 end if
    end for
    for k = 1 to length(scroll_secs) do
        integer sc = scroll_secs[k], sp = sec_special[sc], mul = 8
        if sp >= 20 then mul = power(2, sp - 20) end if
        sec_fscroll[sc] = -remainder(floor(leveltime/2)*mul, 64)
    end for
    -- Heretic pod generators make a new pod now and then
    if length(pod_gens) and remainder(leveltime, 35) = 0 then
        for g = 1 to length(pod_gens) do
            if prnd() > 60 then continue end if
            sequence pg = pod_gens[g]
            integer cnt = 0, blocked = 0
            for k = 1 to length(mobjs) do
                if mobjs[k][MO_REMOVED] or mobjs[k][MO_TYPE] != 2035 or mobjs[k][MO_HP] <= 0 then continue end if
                if approx_dist(mobjs[k][MO_X] - pg[1], mobjs[k][MO_Y] - pg[2]) < 256 then cnt += 1 end if
                if approx_dist(mobjs[k][MO_X] - pg[1], mobjs[k][MO_Y] - pg[2]) < 40 then blocked = 1 end if
            end for
            if cnt < 16 and not blocked and approx_dist(pl_x - pg[1], pl_y - pg[2]) > 40 then
                integer k = spawn_thing_i(2035, pg[1], pg[2], 0, 0, 0)
                if k then sfx_at("newpod", pg[1], pg[2], 0) end if
            end if
        end for
    end if
end procedure

global procedure game_tic(sequence cmd)
    if gamestate = GS_LEVEL then
        leveltime += 1
        update_anims(leveltime)
        player_think(cmd)
        if gamestate != GS_LEVEL then return end if
        movers_tick()
        lights_tick()
        buttons_tick()
        scrollers_tick()
        integer n = length(mobjs)
        for i = 1 to n do mobj_tick(i) end for
        if msg_tics > 0 then msg_tics -= 1 end if
        face_tick(cmd[4])
        if pl_powers[PW_INVUL] > 4*32 or and_bits(pl_powers[PW_INVUL], 8) then
            fixedcm = 33
        elsif pl_powers[PW_VISOR] > 4*32 or and_bits(pl_powers[PW_VISOR], 8) then
            fixedcm = 1
        else
            fixedcm = 0
        end if
        if exit_pending then
            gamestate = GS_INTER
            inter_tics = 0
            compute_next()
            wipe_request = 1
            if heretic then music_play("MUS_INTR", 1)
            elsif commercial then music_play("D_DM2INT", 1) else music_play("D_INTER", 1) end if
        end if
    elsif gamestate = GS_INTER then
        inter_tics += 1
        if cmd[5] and not pl_usedown and inter_tics > TICRATE then
            if heretic and gamemap = 8 then
                start_finale(HEP_TEXT[mn(mx(episode, 1), 5)], HEP_FLAT[mn(mx(episode, 1), 5)], 0)
            elsif not commercial and gamemap = 8 then
                start_finale(EP_TEXT[mn(episode, 4)], EP_FLAT[mn(episode, 4)], 0)
            elsif commercial and (gamemap = 6 or gamemap = 11 or gamemap = 20 or gamemap = 30 or
                                  (gamemap = 15 and secret_exit) or (gamemap = 31 and secret_exit)) then
                integer k = find(gamemap, {6, 11, 20, 30, 15, 31})
                start_finale(DOOM2_TEXT[k], DOOM2_FLAT[k], gamemap != 30)
            else
                start_level(next_e, next_m)
            end if
        end if
        pl_usedown = cmd[5]
    elsif gamestate = GS_FINALE then
        finale_tics += 1
        if cmd[5] and not pl_usedown and finale_tics > TICRATE then
            if finale_stage = 0 and finale_mid then
                start_level(next_e, next_m)
            elsif finale_stage = 0 and not commercial then
                -- the episode's end picture
                finale_stage = 1
                finale_tics = 0
                wipe_request = 1
                if episode = 3 and not heretic then music_play("D_BUNNY", 1) end if
            else
                start_title()
            end if
        end if
        pl_usedown = cmd[5]
    elsif gamestate = GS_TITLE then
        title_tics -= 1
        if title_tics <= 0 then advance_title() end if
    end if
end procedure

------------------------------------------------------------------- cheats & keys
sequence cheatbuf = ""

procedure give_all_weapons()
    pl_armor = 200  pl_armortype = 2
    integer last = 9
    if heretic then last = 8 end if
    for w = 1 to last do
        if heretic or w <= 5 or w = 8 or lump_find(WEAPONS[w][1] & "A0") then pl_weapons[w] = 1 end if
    end for
    if not pl_backpack then pl_maxammo *= 2  pl_backpack = 1 end if
    pl_ammo = pl_maxammo
end procedure

global procedure game_key(integer ch)
    if gamestate != GS_LEVEL then return end if
    if ch = 9 then
        automap = not automap
        return
    end if
    if ch < 'a' or ch > 'z' then return end if
    cheatbuf &= ch
    if length(cheatbuf) > 10 then cheatbuf = cheatbuf[$-9..$] end if
    integer n = length(cheatbuf)
    if n >= 5 and equal(cheatbuf[n-4..n], "iddqd") then
        godmode = not godmode
        if godmode then pl_health = 100 show_msg("Degreelessness Mode On") else show_msg("Degreelessness Mode Off") end if
    elsif n >= 5 and equal(cheatbuf[n-4..n], "idkfa") then
        give_all_weapons()
        pl_keys = {1, 1, 1, 1, 1, 1}
        show_msg("Very Happy Ammo Added")
    elsif n >= 4 and equal(cheatbuf[n-3..n], "idfa") then
        give_all_weapons()
        show_msg("Ammo (no keys) Added")
    elsif n >= 6 and equal(cheatbuf[n-5..n], "idclip") then
        noclip = not noclip
        if noclip then show_msg("No Clipping Mode ON") else show_msg("No Clipping Mode OFF") end if
    elsif n >= 4 and equal(cheatbuf[n-3..n], "iddt") then
        allmap = allmap + 1
        if allmap > 2 then allmap = 0 end if
    elsif heretic then
        -- Heretic's cheats
        if n >= 7 and equal(cheatbuf[n-6..n], "quicken") then
            godmode = not godmode
            if godmode then pl_health = 100 show_msg("GOD MODE ON") else show_msg("GOD MODE OFF") end if
        elsif n >= 5 and equal(cheatbuf[n-4..n], "rambo") then
            give_all_weapons()
            show_msg("ALL WEAPONS")
        elsif n >= 4 and equal(cheatbuf[n-3..n], "skel") then
            pl_keys = {1, 1, 1, 1, 1, 1}
            show_msg("ALL KEYS")
        elsif n >= 5 and equal(cheatbuf[n-4..n], "kitty") then
            noclip = not noclip
            if noclip then show_msg("NO CLIPPING ON") else show_msg("NO CLIPPING OFF") end if
        elsif n >= 6 and equal(cheatbuf[n-5..n], "ravmap") then
            allmap = remainder(allmap + 1, 3)
        elsif n >= 5 and equal(cheatbuf[n-4..n], "ponce") then
            pl_health = 100
            show_msg("FULL HEALTH")
        elsif n >= 8 and equal(cheatbuf[n-7..n], "gimmeall") then
            for k = 1 to length(pl_inv) do pl_inv[k] = 16 end for
            show_msg("ALL ARTIFACTS")
        end if
    end if
end procedure

------------------------------------------------------------------- drawing
procedure draw_num(integer n, integer x, integer y, sequence prefix, integer digits)
    if n < 0 then n = 0 end if
    integer l0 = lump_find(prefix & "0")
    if l0 = 0 then return end if
    integer w = patch_width(l0)
    if n = 0 then
        draw_patch(l0, x - w, y)
        return
    end if
    while n > 0 and digits > 0 do
        x -= w
        draw_patch(lump_find(prefix & sprintf("%d", remainder(n, 10))), x, y)
        n = floor(n/10)
        digits -= 1
    end while
end procedure


-- Heretic's status bar (after sb_bar.c)
integer chain_health = 100, chain_wiggle = 0

procedure h_inumber(integer v, integer x, integer y)
    -- three-digit number in IN0..IN9, hundreds at x, tens at x+9, ones at x+18
    if v < 0 then v = 0 end if
    if v > 999 then v = 999 end if
    if v > 99 then draw_patch(lump_find(sprintf("IN%d", floor(v/100))), x, y) end if
    if v > 9 then draw_patch(lump_find(sprintf("IN%d", remainder(floor(v/10), 10))), x + 9, y) end if
    draw_patch(lump_find(sprintf("IN%d", remainder(v, 10))), x + 18, y)
end procedure

procedure h_smallnumber(integer v, integer x, integer y)
    if v <= 1 then return end if
    if v > 99 then draw_patch(lump_find(sprintf("SMALLIN%d", floor(v/100))), x, y) end if
    if v > 9 then draw_patch(lump_find(sprintf("SMALLIN%d", remainder(floor(v/10), 10))), x + 4, y) end if
    draw_patch(lump_find(sprintf("SMALLIN%d", remainder(v, 10))), x + 8, y)
end procedure

procedure draw_heretic_bar()
    if screenblocks <= 10 then
        draw_patch(lump_find("LTFCTOP"), 0, 148)
        draw_patch(lump_find("RTFCTOP"), 290, 148)
    end if
    draw_patch(lump_find("BARBACK"), 0, 158)
    if inv_tics > 0 then
        -- the inventory bar
        draw_patch(lump_find("INVBAR"), 34, 160)
        sequence owned = {}
        for k = 1 to length(pl_inv) do if pl_inv[k] then owned &= k end if end for
        integer cur = find(pl_invsel, owned)
        integer first = 1
        if cur > 7 then first = cur - 6 end if
        for k = 0 to 6 do
            integer idx = first + k
            if idx > length(owned) then exit end if
            integer a = owned[idx]
            draw_patch(lump_find(ARTIFACTS[a][1]), 50 + k*31, 160)
            h_smallnumber(pl_inv[a], 65 + k*31, 182)
        end for
        if cur then draw_patch(lump_find("SELECTBO"), 50 + (cur - first)*31, 189) end if
        if first > 1 then draw_patch(lump_find("INVGEML1"), 38, 159) end if
        if first + 7 <= length(owned) then draw_patch(lump_find("INVGEMR1"), 269, 159) end if
    else
        draw_patch(lump_find("LIFEBAR"), 34, 160)
        h_inumber(pl_health, 61, 170)
        h_inumber(pl_armor, 228, 170)
        integer at = WEAPONS[pl_weapon][3]
        if at then
            h_inumber(pl_ammo[at], 109, 162)
            draw_patch(lump_find(H_AMMOPIC[at]), 111, 172)
        end if
        if pl_keys[2] or pl_keys[5] then draw_patch(lump_find("YKEYICON"), 153, 164) end if
        if pl_keys[3] or pl_keys[6] then draw_patch(lump_find("GKEYICON"), 153, 172) end if
        if pl_keys[1] or pl_keys[4] then draw_patch(lump_find("BKEYICON"), 153, 180) end if
        if pl_inv[pl_invsel] then
            draw_patch(lump_find(ARTIFACTS[pl_invsel][1]), 179, 160)
            h_smallnumber(pl_inv[pl_invsel], 201, 182)
        end if
    end if
    -- the life chain: the gem slides toward the current health
    integer target = pl_health
    if target < 0 then target = 0 elsif target > 100 then target = 100 end if
    if chain_health < target then chain_health += mx(1, floor((target - chain_health)/4))
    elsif chain_health > target then chain_health -= mx(1, floor((chain_health - target)/4)) end if
    if chain_health != target and remainder(leveltime, 2) = 0 then chain_wiggle = and_bits(prnd(), 1) end if
    integer hp = floor(chain_health*256/100)
    draw_patch(lump_find("CHAINBAC"), 0, 190)
    draw_patch(lump_find("CHAIN"), 2 + remainder(hp, 17), 191 + chain_wiggle)
    draw_patch(lump_find("LIFEGEM2"), 17 + hp, 191 + chain_wiggle)
    draw_patch(lump_find("LTFACE"), 0, 190)
    draw_patch(lump_find("RTFACE"), 276, 190)
    -- powers in the corners of the view
    if pl_powers[PW_FLIGHT] > 0 and (pl_powers[PW_FLIGHT] > 4*32 or and_bits(pl_powers[PW_FLIGHT], 16)) then
        draw_patch(lump_find(sprintf("SPFLY%d", remainder(floor(leveltime/3), 16))), 20, 17)
    end if
    if pl_powers[PW_TOME] > 0 and (pl_powers[PW_TOME] > 4*32 or and_bits(pl_powers[PW_TOME], 16)) then
        draw_patch(lump_find(sprintf("SPINBK%d", remainder(floor(leveltime/3), 16))), 300, 17)
    end if
end procedure

procedure draw_status_bar()
    if heretic then
        draw_heretic_bar()
        return
    end if
    draw_patch(lump_find("STBAR"), 0, 168)
    integer at = WEAPONS[pl_weapon][3]
    if at then draw_num(pl_ammo[at], 44, 171, "STTNUM", 3) end if
    draw_num(pl_health, 90, 171, "STTNUM", 3)
    draw_patch(lump_find("STTPRCNT"), 90, 171)
    integer arms = lump_find("STARMS")
    if arms then
        draw_patch(arms, 104, 168)
        for k = 0 to 5 do
            integer w = k + 2
            integer owned = pl_weapons[w]
            if w = 3 and pl_weapons[9] then owned = 1 end if
            sequence pre = "STGNUM"
            if owned then pre = "STYSNUM" end if
            draw_patch(lump_find(sprintf("%s%d", {pre, w})), 111 + remainder(k, 3)*12, 172 + floor(k/3)*10)
        end for
    end if
    draw_patch(lump_find(face_name), 143, 168)
    draw_num(pl_armor, 221, 171, "STTNUM", 3)
    draw_patch(lump_find("STTPRCNT"), 221, 171)
    sequence ky = {171, 181, 191}
    for k = 1 to 3 do
        if pl_keys[k+3] then
            draw_patch(lump_find(sprintf("STKEYS%d", k+2)), 239, ky[k])
        elsif pl_keys[k] then
            draw_patch(lump_find(sprintf("STKEYS%d", k-1)), 239, ky[k])
        end if
    end for
    sequence ay = {173, 179, 191, 185}
    for a = 1 to 4 do
        draw_num(pl_ammo[a], 288, ay[a], "STYSNUM", 3)
        draw_num(pl_maxammo[a], 314, ay[a], "STYSNUM", 3)
    end for
end procedure

procedure draw_automap()
    for p = 1 to AMW*AMH do fb[p] = 0 end for
    sequence amc = {176, 64, 231, 99, 209}
    if heretic then
        draw_raw(lump_find("AUTOPAGE"), 0, AMH)
        amc = {96, 110, 75, 40, 160}
    end if
    atom sc = 0.2
    for li = 1 to length(ln_v1) do
        integer show = ln_mapped[li] or allmap
        if not show then continue end if
        if and_bits(ln_flags[li], ML_DONTDRAW) and allmap < 2 then continue end if
        integer col
        if ln_back[li] = 0 or and_bits(ln_flags[li], ML_SECRET) then
            col = amc[1]
        elsif sec_floor[ln_front[li]] != sec_floor[ln_back[li]] then
            col = amc[2]
        elsif sec_ceil[ln_front[li]] != sec_ceil[ln_back[li]] then
            col = amc[3]
        elsif allmap = 2 then
            col = amc[4]
        else
            continue
        end if
        if not ln_mapped[li] then col = amc[4] end if
        atom ax = AMCX + (vert_x[ln_v1[li]] - pl_x)*sc, ay = AMCY - (vert_y[ln_v1[li]] - pl_y)*sc
        atom bx = AMCX + (vert_x[ln_v2[li]] - pl_x)*sc, bly = AMCY - (vert_y[ln_v2[li]] - pl_y)*sc
        draw_line(ax, ay, bx, bly, col, AMH)
    end for
    -- player arrow
    sequence arrow = {{-14, 0, 16, 0}, {16, 0, 8, 4}, {16, 0, 8, -4}, {-14, 0, -18, 4}, {-14, 0, -18, -4}, {-10, 0, -14, 4}, {-10, 0, -14, -4}}
    atom c = cos(pl_ang), s = sin(pl_ang)
    for k = 1 to length(arrow) do
        sequence a = arrow[k]
        draw_line(AMCX + (a[1]*c - a[2]*s)*sc*5, AMCY - (a[1]*s + a[2]*c)*sc*5,
                  AMCX + (a[3]*c - a[4]*s)*sc*5, AMCY - (a[3]*s + a[4]*c)*sc*5, amc[5], AMH)
    end for
    draw_text(level_title(episode, gamemap), 0, AMH - 9)
end procedure

procedure build_vis_things()
    sequence v = {}
    for i = 1 to length(mobjs) do
        if mobjs[i][MO_REMOVED] then continue end if
        sequence spr = mobjs[i][MO_SPR]
        if length(spr) = 0 then continue end if
        if mobjs[i][MO_CLASS] = C_MONSTER and mobjs[i][MO_HP] > 0 and and_bits(MONSTERS[mobjs[i][MO_DEF]][MD_FLAGS], MF_INVISIBLE) then continue end if
        integer rot = 1
        if mobjs[i][MO_ROTATES] then
            atom a = atan2(mobjs[i][MO_Y] - pl_y, mobjs[i][MO_X] - pl_x) - mobjs[i][MO_ANG] + 9*PI/8
            a -= 2*PI*floor(a/(2*PI))
            rot = floor(a/(PI/4)) + 1
            if rot > 8 then rot = 8 end if
        end if
        sequence lk = sprite_lookup(spr, mobjs[i][MO_FRAME], rot)
        if lk[1] = 0 then continue end if
        integer flags = mobjs[i][MO_BRIGHT] + 2*mobjs[i][MO_FUZZ]
        v = append(v, {mobjs[i][MO_X], mobjs[i][MO_Y], mobjs[i][MO_Z], lk[1], lk[2],
                       sec_light[mobjs[i][MO_SEC]], flags})
    end for
    vis_things = v
end procedure

procedure draw_psprites()
    integer s = point_sector(pl_x, pl_y)
    sequence cm = colormaps[scale_cmap(light_start(sec_light[s], 0), 1)]
    if psp_state != 2 or psp_sy < 128 then
        sequence lk = sprite_lookup(psp_spr, psp_frame, 1)
        if lk[1] then
            integer fz = (pl_powers[PW_INVIS] > 4*32 or and_bits(pl_powers[PW_INVIS], 8))
            if fixedcm then cm = colormaps[fixedcm] end if
            draw_psprite(lk[1], psp_sx, psp_sy, cm, fz)
        end if
    end if
    if flash_tics > 0 and flash_idx > 0 and flash_idx <= length(flash_seq) then
        sequence lk = sprite_lookup(flash_seq[flash_idx][1], flash_seq[flash_idx][2], 1)
        if lk[1] then draw_psprite(lk[1], psp_sx, psp_sy, colormaps[1], 0) end if
    end if
end procedure


-- Heretic's intermission: stats in the big font on a stone background, then where you're going
procedure draw_heretic_intermission()
    integer mp = lump_find(sprintf("MAPE%d", episode))
    if inter_tics > 7*TICRATE and episode <= 3 and mp and lump_len[mp] = 64000 then
        draw_screen(mp)
        draw_text("NOW ENTERING:", floor(160 - text_width("NOW ENTERING:")/2), 10)
        sequence nn = level_title(next_e, next_m)
        if length(nn) > 7 then nn = nn[8..$] end if
        draw_big_text(nn, floor(160 - big_text_width(nn)/2), 20)
        return
    end if
    integer f = flat_find("FLOOR16")
    if f = 0 then f = flat_find("FLAT513") end if
    if f = 0 then f = 1 end if
    tile_flat(flat_get(f), 0, 199)
    sequence nm = level_title(episode, gamemap)
    if length(nm) > 7 then nm = nm[8..$] end if
    draw_big_text(nm, floor(160 - big_text_width(nm)/2), 3)
    draw_text("FINISHED", floor(160 - text_width("FINISHED")/2), 25)
    if inter_tics > 7*TICRATE then
        sequence nn = level_title(next_e, next_m)
        if length(nn) > 7 then nn = nn[8..$] end if
        draw_text("NOW ENTERING:", floor(160 - text_width("NOW ENTERING:")/2), 60)
        draw_big_text(nn, floor(160 - big_text_width(nn)/2), 75)
        return
    end if
    sequence labels = {"KILLS", "ITEMS", "SECRETS"}
    sequence vals = {kills, items, secrets}, tots = {total_kills, total_items, total_secrets}
    for k = 1 to 3 do
        integer y = 65 + (k-1)*25
        if inter_tics < k*20 then exit end if
        draw_big_text(labels[k], 50, y)
        sequence v = sprintf("%d", vals[k])
        draw_big_text(v, 200 - big_text_width(v), y)
        draw_big_text("/", 205, y)
        sequence t = sprintf("%d", tots[k])
        draw_big_text(t, 280 - big_text_width(t), y)
    end for
    if inter_tics >= 80 then
        integer secs = floor(leveltime/TICRATE)
        draw_big_text("TIME", 85, 160)
        sequence ts = sprintf("%d:%02d:%02d", {floor(secs/3600), remainder(floor(secs/60), 60), remainder(secs, 60)})
        draw_big_text(ts, 280 - big_text_width(ts), 160)
    end if
end procedure

procedure draw_intermission()
    if heretic then
        draw_heretic_intermission()
        return
    end if
    integer bg = lump_find(sprintf("WIMAP%d", episode - 1))
    if commercial or bg = 0 then bg = lump_find("INTERPIC") end if
    if bg then
        draw_patch(bg, 0, 0)
    else
        tile_flat(flat_get(flat_find("FLOOR4_8")), 0, 199)
    end if
    integer lv
    if commercial then lv = lump_find(sprintf("CWILV%02d", gamemap - 1)) else lv = lump_find(sprintf("WILV%d%d", {episode - 1, gamemap - 1})) end if
    integer y = 2
    if lv then
        draw_patch(lv, floor((320 - patch_width(lv))/2), y)
        y += floor(patch_height(lv)*5/4)
    else
        draw_text(level_title(episode, gamemap), 100, y)
        y += 12
    end if
    integer wf = lump_find("WIF")
    if wf then draw_patch(wf, floor((320 - patch_width(wf))/2), y) end if
    integer lh = 24
    if lump_find("WINUM0") then lh = floor(3*patch_height(lump_find("WINUM0"))/2) end if
    sequence labels = {"WIOSTK", "WIOSTI", "WISCRT2"}
    sequence vals = {kills, items, secrets}, tots = {total_kills, total_items, total_secrets}
    for k = 1 to 3 do
        draw_patch(lump_find(labels[k]), 50, 50 + (k-1)*lh)
        integer pct = 100
        if tots[k] then pct = floor(vals[k]*100/tots[k]) end if
        -- count up animation
        integer shown = mn(pct, floor(inter_tics*4) - (k-1)*30)
        if shown >= 0 then
            draw_patch(lump_find("WIPCNT"), 270, 50 + (k-1)*lh)
            draw_num(shown, 270, 50 + (k-1)*lh, "WINUM", 3)
        end if
    end for
    -- time & par
    draw_patch(lump_find("WITIME"), 16, 168)
    integer secs = floor(leveltime/TICRATE)
    draw_time(144, 168, secs)
    if not commercial and episode <= 4 and gamemap <= 9 then
        draw_patch(lump_find("WIPAR"), 176, 168)
        draw_time(304, 168, PARTIMES[episode][gamemap])
    end if
end procedure

procedure draw_time(integer x, integer y, integer t)
    integer w = patch_width(lump_find("WINUM0"))
    integer col = lump_find("WICOLON")
    integer secs = remainder(t, 60), mins = floor(t/60)
    draw_patch(lump_find(sprintf("WINUM%d", remainder(secs, 10))), x - w, y)
    draw_patch(lump_find(sprintf("WINUM%d", floor(secs/10))), x - 2*w, y)
    x -= 2*w
    x -= patch_width(col)
    draw_patch(col, x, y)
    draw_num(mins, x, y, "WINUM", 2)
end procedure

global procedure draw_title()
    integer l = lump_find("TITLEPIC")
    if heretic then l = lump_find("TITLE") end if
    if l then draw_screen(l) else for p = 1 to 64000 do fb[p] = 0 end for end if
end procedure

global procedure game_render()
    if gamestate = GS_TITLE then
        integer l = lump_find(title_page)
        if l = 0 then l = lump_find("TITLEPIC") end if
        if l = 0 then l = lump_find("TITLE") end if
        if l then draw_screen(l) end if
        return
    elsif gamestate = GS_INTER then
        draw_intermission()
        return
    elsif gamestate = GS_FINALE then
        draw_finale()
        return
    end if
    if automap then
        draw_automap()
    else
        if screenblocks < 10 then
            sequence bf = "FLOOR7_2"
            if commercial then bf = "GRNROCK" end if
            if heretic then
                bf = "FLAT513"
                if flat_find(bf) = 0 then bf = "FLOOR04" end if
            end if
            integer f = flat_find(bf)
            if f = 0 then f = 1 end if
            draw_view_border(flat_get(f))
        end if
        view_x = pl_x  view_y = pl_y  view_z = pl_viewz  view_ang = pl_ang
        build_vis_things()
        -- look up/down by moving the horizon (y-shearing, as in Heretic and software ZDoom)
        integer basecy = CY
        CY = basecy + floor(tan(pl_pitch)*PROJY + 0.5)
        render_view()
        CY = basecy
        if not pl_dead or psp_sy < 128 then draw_psprites() end if
        if crosshair and freeaim and not pl_dead then draw_crosshair() end if
    end if
    if screenblocks <= 10 or automap then draw_status_bar() end if
    if msg_tics > 0 then
        if heretic then draw_text(msg_text, floor(160 - text_width(msg_text)/2), 1) else draw_text(msg_text, 0, 0) end if
    end if
    if pl_dead and leveltime > 0 and pl_viewheight <= 6 and not automap then
        draw_text("Press use to restart", floor(160 - text_width("Press use to restart")/2), VOY + floor(VIEWH/2) - 8)
    end if
end procedure

global function current_palette()
    -- 1-based palette index (PLAYPAL: 0 normal, 1-8 red, 9-12 bonus, 13 suit)
    if gamestate != GS_LEVEL then return 1 end if
    integer cnt = pl_damagecount
    if pl_powers[PW_STRENGTH] then
        integer bz = 12 - floor(pl_powers[PW_STRENGTH]/64)
        if bz > cnt then cnt = bz end if
    end if
    if cnt > 0 then
        integer p = floor((cnt + 7)/8)
        if p > 7 then p = 7 end if
        return 2 + p
    elsif pl_bonuscount > 0 then
        integer p = floor((pl_bonuscount + 7)/8)
        if p > 3 then p = 3 end if
        return 10 + p
    elsif pl_powers[PW_SUIT] > 4*32 or and_bits(pl_powers[PW_SUIT], 8) then
        if length(palettes) >= 14 then return 14 end if
    end if
    return 1
end function

global procedure game_start_new(integer e, integer m)
    reset_player()
    start_level(e, m)
end procedure

------------------------------------------------------------------- autopilot support (script mode)
-- {found, angle, distance} of nearest visible living monster
global function nearest_enemy(atom maxdist)
    atom best = maxdist, ba = 0
    integer found = 0
    for i = 1 to length(mobjs) do
        if mobjs[i][MO_CLASS] != C_MONSTER or not shootable(i) then continue end if
        atom dx = mobjs[i][MO_X] - pl_x, dy = mobjs[i][MO_Y] - pl_y
        atom d = sqrt(dx*dx + dy*dy)
        if d >= best then continue end if
        if not check_sight(pl_x, pl_y, pl_z + 41, mobjs[i][MO_X], mobjs[i][MO_Y], mobjs[i][MO_Z], mobjs[i][MO_Z] + mobjs[i][MO_HEIGHT]) then continue end if
        best = d
        ba = atan2(dy, dx)
        found = 1
    end for
    return {found, ba, best}
end function

global function angle_diff(atom a, atom b)
    return norm_ang(a - b)
end function

global procedure set_player_pos(atom x, atom y, atom angdeg)
    pl_x = x  pl_y = y  pl_ang = angdeg*PI/180
    integer s = point_sector(x, y)
    pl_z = sec_floor[s]  pl_floorz = pl_z  pl_ceilz = sec_ceil[s]
    pl_momx = 0  pl_momy = 0  pl_viewz = pl_z + 41
end procedure

------------------------------------------------------------------- music selection & title pages
constant DOOM2_MUSIC = {"runnin","stalks","countd","betwee","doom","the_da","shawn","ddtblu","in_cit","dead",
    "stlks2","theda2","doom2","ddtbl2","runni2","dead2","stlks3","romero","shawn2","messag","count2","ddtbl3",
    "ampie","theda3","adrian","messg2","romer2","tense","shawn3","openin","evil","ultima"}
constant E4_MUSIC = {"e3m4","e3m2","e3m3","e1m5","e2m7","e2m4","e2m6","e2m5","e1m9"}

constant H_MUSIC = {"E1M1","E1M2","E1M3","E1M4","E1M5","E1M6","E1M7","E1M8","E1M9",
    "E2M1","E2M2","E2M3","E2M4","E2M5","E2M6","E2M7","E2M8","E2M9",
    "E3M1","E3M2","E3M3","E3M4","E3M5","E3M6","E3M7","E3M8","E3M9"}
global function level_music(integer e, integer m)
    if heretic then
        sequence nm = sprintf("MUS_E%dM%d", {e, m})
        if lump_find(nm) then return nm end if
        -- episodes 4 and 5 (and any gaps) reuse the songs that exist, in order
        sequence have = {}
        for k = 1 to length(H_MUSIC) do
            if lump_find("MUS_" & H_MUSIC[k]) then have = append(have, "MUS_" & H_MUSIC[k]) end if
        end for
        if length(have) = 0 then return "MUS_TITL" end if
        return have[remainder((e - 1)*9 + m - 1, length(have)) + 1]
    end if
    if commercial then
        if m >= 1 and m <= 32 then return "D_" & upper(DOOM2_MUSIC[m]) end if
        return "D_RUNNIN"
    end if
    if e = 4 and m >= 1 and m <= 9 then return "D_" & upper(E4_MUSIC[m]) end if
    return sprintf("D_E%dM%d", {e, m})
end function

global procedure advance_title()
    -- the attract loop: title page (with music), credits, help screen
    sequence pages = {"TITLEPIC", "CREDIT"}
    if heretic then
        pages = {"TITLE", "CREDIT"}
        if lump_find("ORDER") then pages = append(pages, "ORDER") end if
        title_idx = remainder(title_idx, length(pages)) + 1
        title_page = pages[title_idx]
        if title_idx = 1 then
            title_tics = 210
            music_play("MUS_TITL", 0)
        else
            title_tics = 200
        end if
        return
    end if
    if lump_find("HELP2") and not commercial then pages = append(pages, "HELP2") end if
    title_idx = remainder(title_idx, length(pages)) + 1
    title_page = pages[title_idx]
    if title_idx = 1 then
        title_tics = 170 + 35*5*commercial
        if commercial then music_play("D_DM2TTL", 0) else music_play("D_INTRO", 0) end if
    else
        title_tics = 200
    end if
end procedure

global procedure start_title()
    gamestate = GS_TITLE
    usergame = 0
    title_idx = 0
    advance_title()
    wipe_request = 1
end procedure

------------------------------------------------------------------- save / load games
global function save_game_state(sequence desc)
    return {"EUDOOMSAVE1", desc, episode, gamemap, skill, commercial,
        {sec_floor, sec_ceil, sec_fpic, sec_cpic, sec_light, sec_special, ln_special, sd_top, sd_mid, sd_bot, ln_mapped},
        {leveltime, total_kills, total_items, total_secrets, kills, items, secrets, allmap},
        {pl_x, pl_y, pl_z, pl_ang, pl_viewz, pl_momx, pl_momy, pl_momz, pl_viewheight, pl_deltaview, pl_bob,
         pl_floorz, pl_ceilz, pl_health, pl_armor, pl_armortype, pl_dead, pl_weapon, pl_pending, pl_refire,
         pl_damagecount, pl_bonuscount, pl_attacker, pl_backpack, pl_reaction,
         pl_ammo, pl_maxammo, pl_weapons, pl_keys, pl_powers, pl_pitch},
        {mobjs, movers, sec_mover, lights, sec_sound, sec_soundtarget, buttons, walk_lines},
        {heretic, pl_inv, pl_invsel}}
end function

global function load_game_state(object st)
    if atom(st) or length(st) < 10 or not equal(st[1], "EUDOOMSAVE1") or st[6] != commercial then return 0 end if
    integer sh = 0
    if length(st) >= 11 then sh = st[11][1] end if
    if sh != heretic then return 0 end if
    skill = st[5]
    start_level(st[3], st[4])
    if gamestate != GS_LEVEL then return 0 end if
    sequence w = st[7]
    sec_floor = w[1]  sec_ceil = w[2]  sec_fpic = w[3]  sec_cpic = w[4]  sec_light = w[5]  sec_special = w[6]
    ln_special = w[7]  sd_top = w[8]  sd_mid = w[9]  sd_bot = w[10]  ln_mapped = w[11]
    sequence c = st[8]
    leveltime = c[1]  total_kills = c[2]  total_items = c[3]  total_secrets = c[4]
    kills = c[5]  items = c[6]  secrets = c[7]  allmap = c[8]
    sequence p = st[9]
    pl_x = p[1]  pl_y = p[2]  pl_z = p[3]  pl_ang = p[4]  pl_viewz = p[5]  pl_momx = p[6]  pl_momy = p[7]
    pl_momz = p[8]  pl_viewheight = p[9]  pl_deltaview = p[10]  pl_bob = p[11]  pl_floorz = p[12]  pl_ceilz = p[13]
    pl_health = p[14]  pl_armor = p[15]  pl_armortype = p[16]  pl_dead = p[17]  pl_weapon = p[18]  pl_pending = p[19]
    pl_refire = p[20]  pl_damagecount = p[21]  pl_bonuscount = p[22]  pl_attacker = p[23]  pl_backpack = p[24]
    pl_reaction = p[25]  pl_ammo = p[26]  pl_maxammo = p[27]  pl_weapons = p[28]  pl_keys = p[29]  pl_powers = p[30]
    while length(pl_weapons) < 9 do pl_weapons &= 0 end while
    while length(pl_powers) < 8 do pl_powers &= 0 end while
    if length(st) >= 11 then pl_inv = st[11][2]  pl_invsel = st[11][3] end if
    if length(p) >= 31 then pl_pitch = p[31] else pl_pitch = 0 end if
    sequence m = st[10]
    mobjs = m[1]  movers = m[2]  sec_mover = m[3]  lights = m[4]  sec_sound = m[5]  sec_soundtarget = m[6]
    for k = 1 to length(mobjs) do
        while length(mobjs[k]) < MO_N do mobjs[k] = append(mobjs[k], 0) end while
    end for
    buttons = m[7]  walk_lines = m[8]
    for k = 1 to length(movers) do
        while length(movers[k]) < MV_N do movers[k] = append(movers[k], 0) end while
    end for
    set_psp_ready()
    psp_sy = 32
    update_anims(leveltime)
    return 1
end function

procedure draw_crosshair()
    integer cx = VOX + floor(SCALEDW/2), cy = VOY + floor(VIEWH/2)
    sequence pts = {{-3,0},{-2,0},{2,0},{3,0},{0,-3},{0,-2},{0,2},{0,3}}
    for k = 1 to length(pts) do
        integer px = cx + pts[k][1], py = cy + pts[k][2]
        integer p = py*SCRW + px + 1
        fb[p] = 4      -- white
    end for
end procedure

------------------------------------------------------------------- finales
constant DOOM2_TEXT = {
    "The starport is behind you.\n\nThe city lies ahead, and it is\nnot empty.",
    "The city is overrun, but you press on\ntoward the source of the invasion.",
    "You have found the way into Hell.\n\nThere is only one direction left.",
    "The Icon of Sin has fallen.\n\nEarth is free again.",
    "A hidden passage leads somewhere\nfamiliar... and very strange.",
    "Another hidden door. Deeper still."}
constant DOOM2_FLAT = {"SLIME16", "RROCK14", "RROCK07", "RROCK17", "RROCK13", "RROCK19"}
-- Heretic episode endings (our own wording)
constant HEP_TEXT = {
    "THE IRON LICHES ARE DUST, AND THE\nCITY OF THE DAMNED FALLS QUIET.\n\nBUT THE PORTAL THEY GUARDED STILL\nBURNS, AND IT LEADS DEEPER INTO\nD'SPARIL'S REALM.",
    "THE MAULOTAURS LIE BROKEN AT THE\nEDGE OF HELL'S MAW.\n\nBEYOND THEM RISES THE DOME OF\nD'SPARIL, AND YOUR LAST BATTLE.",
    "D'SPARIL IS SLAIN, HIS SERPENT\nWITH HIM.\n\nHIS DARK WORLD CRUMBLES, AND THE\nSIDHE ARE FREE AT LAST.",
    "THE OSSUARY HAS GIVEN UP ITS DEAD,\nAND THEY WILL NOT RISE AGAIN.\n\nYET SOMETHING STIRS IN THE\nSTAGNANT LANDS BEYOND.",
    "THE LAST OF THE SERPENT RIDERS'\nSERVANTS HAS FALLEN.\n\nTHE LAND IS QUIET. FOR NOW."}
constant HEP_FLAT = {"FLOOR25", "FLATHUH1", "FLTWAWA2", "FLOOR28", "FLOOR08"}

procedure start_finale(sequence txt, sequence flat, integer mid)
    gamestate = GS_FINALE
    finale_stage = 0
    finale_mid = mid
    finale_tics = 0
    finale_text = txt
    finale_flat = flat
    wipe_request = 1
    if heretic then music_play("MUS_CPTD", 1)
    elsif commercial then music_play("D_READ_M", 1) else music_play("D_VICTOR", 1) end if
end procedure

procedure draw_finale()
    if finale_stage = 0 then
        integer f = flat_find(finale_flat)
        if f = 0 then f = flat_find("FLOOR4_8") end if
        if f = 0 then f = 1 end if
        tile_flat(flat_get(f), 0, 199)
        -- type the text out like Doom does (3 tics per character)
        integer n = floor(finale_tics/3)
        sequence t = finale_text
        if n < length(t) then t = t[1..n] end if
        draw_text(t, 10, 10)
        if n > length(finale_text) + 20 then
            if finale_mid then draw_text("Press use to continue.", 10, 180) else draw_text("Press use.", 10, 180) end if
        end if
        return
    end if
    if heretic then
        switch episode do
            case 2 then draw_screen(lump_find("E2END"))
            case 3 then
                -- the final scene slides down over the first picture
                integer f1 = lump_find("FINAL1"), f2 = lump_find("FINAL2")
                integer sc = floor((finale_tics - 70)/2)
                if sc < 0 then sc = 0 elsif sc > 200 then sc = 200 end if
                if f1 and f2 and lump_len[f1] = 64000 and lump_len[f2] = 64000 then
                    sequence a = lump_data(f1), b = lump_data(f2)
                    fb = b[(200 - sc)*320 + 1 .. 64000] & a[1 .. (200 - sc)*320]
                else
                    draw_screen(f1)
                end if
            case 1 then
                if lump_find("ORDER") then draw_screen(lump_find("ORDER")) else draw_screen(lump_find("CREDIT")) end if
            case else draw_screen(lump_find("CREDIT"))
        end switch
        return
    end if
    switch episode do
        case 1 then
            if lump_find("E4M1") then draw_patch(lump_find("CREDIT"), 0, 0) else draw_patch(lump_find("HELP2"), 0, 0) end if
        case 2 then draw_patch(lump_find("VICTORY2"), 0, 0)
        case 3 then
            -- the bunny scroll, then THE END
            integer p1 = lump_find("PFUB1"), p2 = lump_find("PFUB2")
            integer sc = floor((finale_tics - 70)/2)
            if sc < 0 then sc = 0 elsif sc > 320 then sc = 320 end if
            -- PFUB2 on the left scrolls out, PFUB1 comes in from the right
            if p2 then draw_patch(p2, -sc, 0) end if
            if p1 then draw_patch(p1, 320 - sc, 0) end if
            if finale_tics > 760 then
                integer stage = floor((finale_tics - 760)/5)
                if stage > 6 then stage = 6 end if
                draw_patch(lump_find(sprintf("END%d", stage)), 108, 68)
            end if
        case else draw_patch(lump_find("ENDPIC"), 0, 0)
    end switch
end procedure

------------------------------------------------------------------- script/test helpers
global procedure debug_kill(integer typ)
    for i = 1 to length(mobjs) do
        if not mobjs[i][MO_REMOVED] and mobjs[i][MO_CLASS] = C_MONSTER and mobjs[i][MO_TYPE] = typ and mobjs[i][MO_HP] > 0 then
            damage_mobj(i, 100000, -1)
        end if
    end for
end procedure

global function debug_tag_floors(integer tag)
    sequence r = {}
    for s = 1 to length(sec_tag) do
        if sec_tag[s] = tag then r = append(r, {sec_floor[s], sec_ceil[s]}) end if
    end for
    return r
end function

global function debug_count(integer typ)
    integer n = 0
    for i = 1 to length(mobjs) do
        if not mobjs[i][MO_REMOVED] and mobjs[i][MO_CLASS] = C_MONSTER and mobjs[i][MO_TYPE] = typ then n += 1 end if
    end for
    return n
end function

global function debug_spawn(integer typ, atom x, atom y)
    integer k = spawn_thing_i(typ, x, y, 0, 0, 0)
    return k
end function

global function debug_alive()
    integer n = 0
    for i = 1 to length(mobjs) do
        if not mobjs[i][MO_REMOVED] and mobjs[i][MO_CLASS] = C_MONSTER and mobjs[i][MO_HP] > 0
           and not and_bits(MONSTERS[mobjs[i][MO_DEF]][MD_FLAGS], MF_INVISIBLE) then n += 1 end if
    end for
    return n
end function

global procedure debug_wake()
    noise_alert()
    for i = 1 to length(mobjs) do
        if not mobjs[i][MO_REMOVED] and mobjs[i][MO_CLASS] = C_MONSTER and mobjs[i][MO_HP] > 0
           and mobjs[i][MO_STATE] = S_SPAWN then
            mobjs[i][MO_TARGET] = -1
            set_seq(i, MONSTERS[mobjs[i][MO_DEF]][MD_CHASE], S_CHASE)
        end if
    end for
end procedure

global procedure debug_exit(integer secret)
    exit_level(secret)
end procedure
