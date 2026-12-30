-- gfx.e : palettes, colormaps, patches, textures, flats, sprites, font
include std/map.e
include std/text.e
include wad.e

global constant SCRW = 320, SCRH = 200
global sequence fb = repeat(0, SCRW*SCRH)       -- 8-bit palette indices
global sequence palettes = {}, colormaps = {}

global procedure load_palettes()
    sequence d = lump_data(lump_find("PLAYPAL"))
    integer np = floor(length(d)/768)
    palettes = {}
    for p = 0 to np-1 do
        sequence pal = repeat(0, 256)
        for c = 0 to 255 do
            integer o = p*768 + c*3
            pal[c+1] = d[o+1]*65536 + d[o+2]*256 + d[o+3]
        end for
        palettes = append(palettes, pal)
    end for
    d = lump_data(lump_find("COLORMAP"))
    colormaps = {}
    for m = 0 to 33 do
        colormaps = append(colormaps, d[m*256+1 .. m*256+256])
    end for
end procedure

------------------------------------------------------------------ patches
map patch_cache = map:new()

-- returns {width, height, leftoffset, topoffset, columns}; -1 = transparent
global function get_patch(integer lump)
    object c = map:get(patch_cache, lump, 0)
    if sequence(c) then return c end if
    sequence d = lump_data(lump)
    integer w = rd16(d, 0), h = rd16(d, 2)
    integer lo = rds16(d, 4), tp = rds16(d, 6)
    sequence cols = repeat(0, w)
    for x = 0 to w-1 do
        sequence col = repeat(-1, h)
        integer p = rd32(d, 8 + x*4)
        while p < length(d) and d[p+1] != 255 do
            integer top = d[p+1], len = d[p+2]
            for i = 0 to len-1 do
                if top+i < h then col[top+i+1] = d[p+4+i] end if
            end for
            p += len + 4
        end while
        cols[x+1] = col
    end for
    c = {w, h, lo, tp, cols}
    map:put(patch_cache, lump, c)
    return c
end function

-- draw a patch (with its offsets) straight into the framebuffer
global procedure draw_patch(integer lump, integer x, integer y)
    if lump = 0 then return end if
    sequence p = get_patch(lump)
    integer w = p[1], h = p[2]
    x -= p[3]
    y -= p[4]
    for cx = 0 to w-1 do
        integer sx = x + cx
        if sx < 0 or sx >= SCRW then continue end if
        sequence col = p[5][cx+1]
        for cy = 0 to h-1 do
            integer v = col[cy+1]
            if v >= 0 then
                integer sy = y + cy
                if sy >= 0 and sy < SCRH then fb[sy*SCRW + sx + 1] = v end if
            end if
        end for
    end for
end procedure

-- draw a patch through a colormap, clipped to rows < maxy, optionally fuzzed
global procedure draw_patch_cm(integer lump, integer x, integer y, sequence cm, integer maxy)
    if lump = 0 then return end if
    sequence p = get_patch(lump)
    integer w = p[1], h = p[2]
    x -= p[3]
    y -= p[4]
    for cx = 0 to w-1 do
        integer sx = x + cx
        if sx < 0 or sx >= SCRW then continue end if
        sequence col = p[5][cx+1]
        for cy = 0 to h-1 do
            integer v = col[cy+1]
            if v >= 0 then
                integer sy = y + cy
                if sy >= 0 and sy < maxy then fb[sy*SCRW + sx + 1] = cm[v+1] end if
            end if
        end for
    end for
end procedure

-- tile a 64x64 flat over a screen region
global procedure tile_flat(sequence fd, integer y1, integer y2)
    for y = y1 to y2 do
        integer row = and_bits(y, 63)*64
        integer p = y*SCRW
        for x = 0 to SCRW-1 do
            fb[p + x + 1] = fd[row + and_bits(x, 63) + 1]
        end for
    end for
end procedure

global function patch_height(integer l)
    sequence p = get_patch(l)
    return p[2]
end function

global function patch_width(integer l)
    sequence p = get_patch(l)
    return p[1]
end function

------------------------------------------------------------------ font
-- small font: Doom's STCFN033.. or Heretic's FONTA01..; big font: Heretic's FONTB01.. (menus)
sequence font_lumps = repeat(0, 128), bigfont_lumps = repeat(0, 128)
integer font_space = 4, font_line = 11
global integer has_bigfont = 0

global procedure load_font()
    for c = 33 to 95 do
        font_lumps[c] = lump_find(sprintf("STCFN%03d", c))
    end for
    if font_lumps['A'] = 0 and lump_find("FONTA01") then
        -- Heretic: FONTA01 is '!' (33)
        for c = 33 to 95 do
            font_lumps[c] = lump_find(sprintf("FONTA%02d", c - 32))
        end for
        font_space = 5
        font_line = 10
    end if
    if lump_find("FONTB01") then
        for c = 33 to 95 do
            bigfont_lumps[c] = lump_find(sprintf("FONTB%02d", c - 32))
        end for
        has_bigfont = 1
    end if
end procedure

function width_in(sequence s, sequence fl, integer sp)
    integer w = 0
    s = upper(s)
    for i = 1 to length(s) do
        integer c = s[i]
        if c >= 33 and c <= 95 and fl[c] then
            w += patch_width(fl[c])
        else
            w += sp
        end if
    end for
    return w
end function

procedure draw_in(sequence s, integer x, integer y, sequence fl, integer sp, integer lh)
    integer cx = x
    s = upper(s)
    for i = 1 to length(s) do
        integer c = s[i]
        if c = '\n' then
            cx = x
            y += lh
        elsif c >= 33 and c <= 95 and fl[c] then
            draw_patch(fl[c], cx, y)
            cx += patch_width(fl[c])
        else
            cx += sp
        end if
    end for
end procedure

global function text_width(sequence s)
    return width_in(s, font_lumps, font_space)
end function

global procedure draw_text(sequence s, integer x, integer y)
    draw_in(s, x, y, font_lumps, font_space, font_line)
end procedure

global function big_text_width(sequence s)
    return width_in(s, bigfont_lumps, 8)
end function

global procedure draw_big_text(sequence s, integer x, integer y)
    draw_in(s, x, y, bigfont_lumps, 8, 20)
end procedure

-- full-screen pictures: Doom stores them as patches, Heretic as raw 320x200 bytes
global procedure draw_screen(integer lump)
    if lump = 0 then return end if
    if lump_len[lump] = 64000 then
        fb = lump_data(lump)
    else
        draw_patch(lump, 0, 0)
    end if
end procedure

-- raw 320-wide picture of any height (Heretic's AUTOPAGE)
global procedure draw_raw(integer lump, integer y0, integer maxrows)
    if lump = 0 then return end if
    sequence d = lump_data(lump)
    integer rows = floor(length(d)/320)
    if rows > maxrows then rows = maxrows end if
    if rows > 0 then fb[y0*320 + 1 .. (y0 + rows)*320] = d[1 .. rows*320] end if
end procedure

-- Heretic's translucency table (TINTTAB), empty for Doom
global sequence tinttab = {}
global procedure load_tinttab()
    integer l = lump_find("TINTTAB")
    if l and lump_len[l] >= 65536 then tinttab = lump_data(l) end if
end procedure

------------------------------------------------------------------ textures
global sequence tex_name = {}, tex_w = {}, tex_h = {}, tex_parts = {}, tex_cols = {}
global sequence tex_xlat = {}
map tex_map = map:new()

procedure add_textures(sequence d, sequence plumps)
    integer n = rd32(d, 0)
    for i = 0 to n-1 do
        integer o = rd32(d, 4 + i*4)
        if o + 22 > length(d) then continue end if
        sequence name = rdname(d, o)
        integer pc = rd16(d, o+20)
        sequence parts = {}
        for k = 0 to pc-1 do
            integer po = o + 22 + k*10
            if po + 10 > length(d) then exit end if
            integer pi = rd16(d, po+4) + 1
            integer pl = 0
            if pi <= length(plumps) then pl = plumps[pi] end if
            parts = append(parts, {rds16(d, po), rds16(d, po+2), pl})
        end for
        integer existing = map:get(tex_map, name, 0)
        if existing then
            -- a later WAD redefines this texture
            tex_w[existing] = rd16(d, o+12)
            tex_h[existing] = rd16(d, o+14)
            tex_parts[existing] = parts
        else
            tex_name = append(tex_name, name)
            tex_w &= rd16(d, o+12)
            tex_h &= rd16(d, o+14)
            tex_parts = append(tex_parts, parts)
            map:put(tex_map, name, length(tex_name))
        end if
    end for
end procedure

-- every WAD's TEXTURE1/TEXTURE2 is read with that WAD's PNAMES (or the newest earlier one)
global procedure load_textures()
    sequence plumps = {}
    for f = 1 to length(wad_files) do
        integer pn = 0, t1 = 0, t2 = 0
        for i = 1 to length(lump_name) do
            if lump_file[i] != f then continue end if
            if equal(lump_name[i], "PNAMES") then pn = i
            elsif equal(lump_name[i], "TEXTURE1") then t1 = i
            elsif equal(lump_name[i], "TEXTURE2") then t2 = i end if
        end for
        if pn then
            sequence d = lump_data(pn)
            integer np = rd32(d, 0)
            plumps = repeat(0, np)
            for i = 0 to np-1 do
                if 4 + i*8 + 8 <= length(d) then plumps[i+1] = patch_find(rdname(d, 4 + i*8)) end if
            end for
        end if
        if t1 then add_textures(lump_data(t1), plumps) end if
        if t2 then add_textures(lump_data(t2), plumps) end if
    end for
    tex_cols = repeat(0, length(tex_name))
    tex_xlat = repeat(0, length(tex_name))
    for i = 1 to length(tex_name) do tex_xlat[i] = i end for
end procedure

global function tex_find(sequence name)
    if length(name) = 0 or name[1] = '-' then return 0 end if
    integer t = map:get(tex_map, upper(name), 0)
    if t = 1 then return 0 end if      -- Doom never draws texture 0 (AASHITTY / AASTINKY)
    return t
end function

-- composite texture, built lazily: sequence of columns of palette indices (-1 = hole)
global function tex_get(integer t)
    object c = tex_cols[t]
    if sequence(c) then return c end if
    integer w = tex_w[t], h = tex_h[t]
    sequence cols = repeat(repeat(-1, h), w)
    sequence parts = tex_parts[t]
    for i = 1 to length(parts) do
        if parts[i][3] = 0 then continue end if
        sequence p = get_patch(parts[i][3])
        integer ox = parts[i][1], oy = parts[i][2]
        for x = 0 to p[1]-1 do
            integer tx = ox + x
            if tx < 0 or tx >= w then continue end if
            sequence pcol = p[5][x+1]
            sequence col = cols[tx+1]
            for y = 0 to p[2]-1 do
                integer ty = oy + y
                if ty >= 0 and ty < h and pcol[y+1] >= 0 then col[ty+1] = pcol[y+1] end if
            end for
            cols[tx+1] = col
        end for
    end for
    tex_cols[t] = cols
    return cols
end function

------------------------------------------------------------------ flats
global sequence flat_name = {}, flat_lumpidx = {}, flat_cache = {}, flat_xlat = {}
global integer sky_flat = -1
map flat_map = map:new()

global procedure load_flats()
    for i = 1 to length(lump_name) do
        if lump_ns[i] != NS_FLAT or lump_len[i] < 4096 then continue end if
        integer existing = map:get(flat_map, lump_name[i], 0)
        if existing then
            flat_lumpidx[existing] = i       -- replaced by a later WAD, keeps its animation slot
        else
            flat_name = append(flat_name, lump_name[i])
            flat_lumpidx &= i
            map:put(flat_map, lump_name[i], length(flat_name))
        end if
    end for
    flat_cache = repeat(0, length(flat_name))
    flat_xlat = repeat(0, length(flat_name))
    for i = 1 to length(flat_name) do flat_xlat[i] = i end for
    sky_flat = flat_find("F_SKY1")
end procedure

global function flat_find(sequence name)
    return map:get(flat_map, upper(name), 0)
end function

global function flat_get(integer f)
    if f < 1 then f = 1 end if
    object c = flat_cache[f]
    if sequence(c) then return c end if
    c = lump_data(flat_lumpidx[f])
    if length(c) > 4096 then c = c[1..4096] end if
    flat_cache[f] = c
    return c
end function

------------------------------------------------------------------ animations
constant FLAT_ANIMS = {{"NUKAGE1","NUKAGE3"},{"FWATER1","FWATER4"},{"SWATER1","SWATER4"},
    {"LAVA1","LAVA4"},{"BLOOD1","BLOOD3"},{"RROCK05","RROCK08"},{"SLIME01","SLIME04"},
    {"SLIME05","SLIME08"},{"SLIME09","SLIME12"}}
constant TEX_ANIMS = {{"BLODGR1","BLODGR4"},{"SLADRIP1","SLADRIP3"},{"BLODRIP1","BLODRIP4"},
    {"FIREWALA","FIREWALL"},{"GSTFONT1","GSTFONT3"},{"FIRELAVA","FIRELAV3"},{"FIREMAG1","FIREMAG3"},
    {"FIREBLU1","FIREBLU2"},{"ROCKRED1","ROCKRED3"},{"BFALL1","BFALL4"},{"SFALL1","SFALL4"},
    {"WFALL1","WFALL4"},{"DBRAIN1","DBRAIN4"}}
sequence anims = {}   -- {is_texture, first, last}

global procedure setup_anims()
    anims = {}
    for i = 1 to length(FLAT_ANIMS) do
        integer a = flat_find(FLAT_ANIMS[i][1]), b = flat_find(FLAT_ANIMS[i][2])
        if a and b and b > a then anims = append(anims, {0, a, b}) end if
    end for
    for i = 1 to length(TEX_ANIMS) do
        integer a = tex_find(TEX_ANIMS[i][1]), b = tex_find(TEX_ANIMS[i][2])
        if a and b and b > a then anims = append(anims, {1, a, b}) end if
    end for
end procedure

global procedure update_anims(integer leveltime)
    for i = 1 to length(anims) do
        integer first = anims[i][2], n = anims[i][3] - first + 1
        for k = 0 to n-1 do
            integer pic = first + remainder(floor(leveltime/8) + k, n)
            if anims[i][1] then tex_xlat[first+k] = pic else flat_xlat[first+k] = pic end if
        end for
    end for
end procedure

------------------------------------------------------------------ sprites
map spr_map = map:new()

procedure add_sprite_frame(sequence key, integer rot, integer lump, integer flip)
    sequence r = map:get(spr_map, key, repeat({0,0}, 8))
    if rot = 0 then
        r = repeat({lump, flip}, 8)
    elsif rot >= 1 and rot <= 8 then
        r[rot] = {lump, flip}
    end if
    map:put(spr_map, key, r)
end procedure

global procedure load_sprites()
    for i = 1 to length(lump_name) do
        if lump_ns[i] != NS_SPRITE then continue end if
        sequence n = lump_name[i]
        if length(n) >= 6 and lump_len[i] > 8 then
            add_sprite_frame(n[1..5], n[6]-'0', i, 0)
            if length(n) >= 8 then add_sprite_frame(n[1..4] & n[7], n[8]-'0', i, 1) end if
        end if
    end for
end procedure

-- returns {lump, flipped}
global function sprite_lookup(sequence prefix, integer frame, integer rot)
    object r = map:get(spr_map, prefix & frame, 0)
    if atom(r) then return {0, 0} end if
    if r[rot][1] = 0 then return r[1] end if
    return r[rot]
end function

------------------------------------------------------------------ lines (automap)
global procedure draw_line(atom x0, atom y0, atom x1, atom y1, integer color, integer maxy)
    -- Cohen-Sutherland-ish clip via parametric, then DDA
    atom dx = x1 - x0, dy = y1 - y0
    atom t0 = 0, t1 = 1
    sequence p = {-dx, dx, -dy, dy}
    sequence q = {x0, SCRW-1 - x0, y0, maxy-1 - y0}
    for i = 1 to 4 do
        if p[i] = 0 then
            if q[i] < 0 then return end if
        else
            atom r = q[i]/p[i]
            if p[i] < 0 then
                if r > t1 then return end if
                if r > t0 then t0 = r end if
            else
                if r < t0 then return end if
                if r < t1 then t1 = r end if
            end if
        end if
    end for
    atom ax = x0 + t0*dx, ay = y0 + t0*dy, bx2 = x0 + t1*dx, by2 = y0 + t1*dy
    atom ddx = bx2 - ax, ddy = by2 - ay
    integer steps = floor(mx_abs(ddx, ddy)) + 1
    atom sx = ddx/steps, sy = ddy/steps
    for i = 0 to steps do
        integer px = floor(ax + 0.5), py = floor(ay + 0.5)
        if px >= 0 and px < SCRW and py >= 0 and py < maxy then fb[py*SCRW + px + 1] = color end if
        ax += sx
        ay += sy
    end for
end procedure

function mx_abs(atom a, atom b)
    if a < 0 then a = -a end if
    if b < 0 then b = -b end if
    if a > b then return a end if
    return b
end function
