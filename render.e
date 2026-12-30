-- render.e : Doom-style BSP software renderer (front-to-back, column clipping, light diminishing)
include std/math.e
include std/sort.e
include wad.e
include gfx.e
include level.e

-- view window (Doom's R_SetViewSize): screenblocks 3..11, detail 0 high / 1 low
global integer VIEWW = 320, VIEWH = 168, CX = 160, CY = 84, PROJ = 160, PROJY = 160
global integer SCALEDW = 320, VOX = 0, VOY = 0, VBASE = 0, screenblocks = 10, detail_low = 0
atom skyiscale = 1
constant NEAR = 1.0

global atom view_x = 0, view_y = 0, view_z = 41, view_ang = 0
atom view_cos = 1, view_sin = 0
global integer extralight = 0, fixedcm = 0
global sequence zbuf = repeat(1e9, SCRW*SCRH)
global sequence ln_mapped = {}
global sequence vis_things = {}   -- each {x, y, z, lump, flip, light, flags(1=bright,2=fuzz)}
global integer sky_tex = 0
-- the status bar's top row (Doom 168, Heretic 158), sky texture middle row, Heretic translucency
global integer SBTOP = 168, sky_mid = 100, translucent_fuzz = 0
-- per-sector floor scroll offsets (Heretic's flowing water/lava); empty = none
global sequence sec_fscroll = {}
-- border pieces: {top, bottom, left, right, tl, tr, bl, br, thickness}
global sequence border_lumps = {"BRDR_T", "BRDR_B", "BRDR_L", "BRDR_R", "BRDR_TL", "BRDR_TR", "BRDR_BL", "BRDR_BR", 8}

sequence clip_top = repeat(-1, VIEWW), clip_bot = repeat(VIEWH, VIEWW), col_solid = repeat(0, VIEWW)
sequence col_rdx = repeat(0, VIEWW), col_rdy = repeat(0, VIEWW), col_skyx = repeat(0, VIEWW)
integer solid_count = 0
sequence masked = {}
sequence zlight_red = repeat(0, 128)
for j = 0 to 127 do zlight_red[j+1] = floor(80/(j+1)) end for

global procedure set_view_size(integer blocks, integer low)
    if blocks < 3 then blocks = 3 elsif blocks > 11 then blocks = 11 end if
    screenblocks = blocks
    detail_low = low
    if blocks = 11 then
        SCALEDW = 320
        VIEWH = 200
    else
        SCALEDW = blocks*32
        if blocks = 10 then VIEWH = SBTOP else VIEWH = and_bits(floor(blocks*SBTOP/10), not_bits(7)) end if
    end if
    VOX = floor((320 - SCALEDW)/2)
    if blocks >= 10 then VOY = 0 else VOY = floor((SBTOP - VIEWH)/2) end if
    VBASE = VOY*SCRW + VOX
    VIEWW = floor(SCALEDW/(1 + low))
    CX = floor(VIEWW/2)
    CY = floor(VIEWH/2)
    PROJ = CX
    PROJY = floor(SCALEDW/2)
    skyiscale = 320/SCALEDW
end procedure

-- Doom's border around a reduced view (R_FillBackScreen), cached
sequence border_cache = {}
integer border_for = -1
global procedure draw_view_border(sequence flatdata)
    if screenblocks >= 10 then return end if
    if border_for != screenblocks then
        for y = 0 to SBTOP - 1 do
            integer row = and_bits(y, 63)*64
            for x = 0 to 319 do fb[y*SCRW + x + 1] = flatdata[row + and_bits(x, 63) + 1] end for
        end for
        sequence bl = border_lumps
        integer th = bl[9], st = 8
        if th < 8 then st = 16 end if
        integer t = lump_find(bl[1]), b = lump_find(bl[2]), l = lump_find(bl[3]), r = lump_find(bl[4])
        for x = 0 to SCALEDW - st by st do
            draw_patch(t, VOX + x, VOY - th)
            draw_patch(b, VOX + x, VOY + VIEWH)
        end for
        for y = 0 to VIEWH - st by st do
            draw_patch(l, VOX - th, VOY + y)
            draw_patch(r, VOX + SCALEDW, VOY + y)
        end for
        draw_patch(lump_find(bl[5]), VOX - th, VOY - th)
        draw_patch(lump_find(bl[6]), VOX + SCALEDW, VOY - th)
        draw_patch(lump_find(bl[7]), VOX - th, VOY + VIEWH)
        draw_patch(lump_find(bl[8]), VOX + SCALEDW, VOY + VIEWH)
        border_cache = fb[1 .. SBTOP*SCRW]
        border_for = screenblocks
    else
        fb[1 .. SBTOP*SCRW] = border_cache
    end if
end procedure

global procedure reset_border()
    border_for = -1
end procedure

function iceil(atom a)
    return -floor(-a)
end function

global function light_start(integer light, integer contrast)
    integer ln = floor(light/16) + extralight + contrast
    if ln < 0 then ln = 0 elsif ln > 15 then ln = 15 end if
    return (15 - ln) * 4
end function

-- colormap (1-based) for something at distance z, Doom "scalelight"
global function scale_cmap(integer start, atom z)
    if fixedcm then return fixedcm end if
    atom j = floor(160/z*16)
    if j > 47 then j = 47 end if
    integer ci = start - floor(j/2)
    if ci < 0 then ci = 0 elsif ci > 31 then ci = 31 end if
    return ci + 1
end function

procedure draw_wall_col(integer x, integer y1, integer y2, integer tex, atom u, atom vtop, atom z, sequence cm)
    if y1 > y2 or tex = 0 then return end if
    tex = tex_xlat[tex]
    sequence cols = tex_get(tex)
    integer w = tex_w[tex], h = tex_h[tex]
    integer ui = remainder(floor(u), w)
    if ui < 0 then ui += w end if
    sequence col = cols[ui+1]
    atom iscale = z / PROJY
    atom r = vtop - view_z + (y1 + 0.5 - CY) * iscale
    integer p = VBASE + y1*SCRW + x + 1
    for y = y1 to y2 do
        integer ti = remainder(floor(r), h)
        if ti < 0 then ti += h end if
        integer t = col[ti+1]
        if t < 0 then t = 0 end if
        fb[p] = cm[t+1]
        zbuf[p] = z
        r += iscale
        p += SCRW
    end for
end procedure

procedure draw_plane_col(integer x, integer y1, integer y2, atom h, integer flat, integer lstart, atom xoff)
    if y1 < 0 then y1 = 0 end if
    if y2 > VIEWH-1 then y2 = VIEWH-1 end if
    if y1 > y2 or flat < 1 then return end if
    sequence fd = flat_get(flat_xlat[flat])
    atom rdx = col_rdx[x+1], rdy = col_rdy[x+1]
    atom dh = (view_z - h) * PROJY
    integer p = VBASE + y1*SCRW + x + 1
    for y = y1 to y2 do
        atom dist = dh / (y + 0.5 - CY)
        if dist > 0 then
            integer t = fd[and_bits(floor(-(view_y + dist*rdy)), 63)*64 + and_bits(floor(view_x + dist*rdx + xoff), 63) + 1]
            integer ci
            if fixedcm then
                ci = fixedcm
            else
                integer j = floor(dist/16)
                if j > 127 then j = 127 end if
                -- dark sectors start beyond the last light map: clamp like Doom's zlight table
                ci = lstart - zlight_red[j+1]
                if ci < 0 then ci = 0 elsif ci > 31 then ci = 31 end if
                ci += 1
            end if
            fb[p] = colormaps[ci][t+1]
            zbuf[p] = dist
        end if
        p += SCRW
    end for
end procedure

procedure draw_sky_col(integer x, integer y1, integer y2)
    if y1 < 0 then y1 = 0 end if
    if y2 > VIEWH-1 then y2 = VIEWH-1 end if
    if y1 > y2 or sky_tex = 0 then return end if
    integer st = tex_xlat[sky_tex]
    sequence cols = tex_get(st)
    integer w = tex_w[st], h = tex_h[st]
    sequence col = cols[remainder(col_skyx[x+1], w) + 1]
    sequence cm = colormaps[1]
    if fixedcm then cm = colormaps[fixedcm] end if
    integer p = VBASE + y1*SCRW + x + 1
    for y = y1 to y2 do
        -- looking far up runs past the top of the sky texture: repeat its top row
        integer row = floor(sky_mid + (y - CY)*skyiscale)
        if row < 0 then row = 0 else row = remainder(row, h) end if
        integer t = col[row + 1]
        if t < 0 then t = 0 end if
        fb[p] = cm[t+1]
        zbuf[p] = 1e9
        p += SCRW
    end for
end procedure

procedure render_seg(integer k)
    integer li = seg_line[k], side = seg_side[k]
    atom x1 = vert_x[seg_v1[k]], y1 = vert_y[seg_v1[k]], x2 = vert_x[seg_v2[k]], y2 = vert_y[seg_v2[k]]
    -- back-face cull: viewer must be on the seg's right (front) side
    if (x2-x1)*(view_y-y1) - (y2-y1)*(view_x-x1) >= 0 then return end if
    atom dx = x1 - view_x, dy = y1 - view_y
    atom tz1 = dx*view_cos + dy*view_sin, tx1 = dx*view_sin - dy*view_cos
    dx = x2 - view_x
    dy = y2 - view_y
    atom tz2 = dx*view_cos + dy*view_sin, tx2 = dx*view_sin - dy*view_cos
    if tz1 < NEAR and tz2 < NEAR then return end if
    atom ctx1 = tx1, ctz1 = tz1, ctx2 = tx2, ctz2 = tz2, t
    if tz1 < NEAR then
        t = (NEAR - tz1)/(tz2 - tz1)
        ctx1 = tx1 + t*(tx2 - tx1)
        ctz1 = NEAR
    elsif tz2 < NEAR then
        t = (NEAR - tz2)/(tz1 - tz2)
        ctx2 = tx2 + t*(tx1 - tx2)
        ctz2 = NEAR
    end if
    atom sx1 = CX + ctx1*PROJ/ctz1, sx2 = CX + ctx2*PROJ/ctz2
    if sx2 <= sx1 then return end if
    if sx1 > 100000 or sx2 < -100000 then return end if
    if sx1 < -1 then sx1 = -1 end if
    if sx2 > VIEWW+1 then sx2 = VIEWW+1 end if
    integer xa = iceil(sx1 - 0.5), xb = iceil(sx2 - 0.5) - 1
    if xa < 0 then xa = 0 end if
    if xb > VIEWW-1 then xb = VIEWW-1 end if
    if xa > xb then return end if
    integer anyopen = 0
    for x = xa to xb do
        if not col_solid[x+1] then anyopen = 1 exit end if
    end for
    if not anyopen then return end if
    ln_mapped[li] = 1

    integer fs, bs, sdi
    if side = 0 then
        fs = ln_front[li]  bs = ln_back[li]  sdi = ln_s1[li]
    else
        fs = ln_back[li]  bs = ln_front[li]  sdi = ln_s2[li]
    end if
    integer flags = ln_flags[li]
    atom fceil = sec_ceil[fs], ffloor = sec_floor[fs]
    integer fsky = (sec_cpic[fs] = sky_flat)
    atom seglen = sqrt((x2-x1)*(x2-x1) + (y2-y1)*(y2-y1))
    atom uoff = sd_xoff[sdi] + seg_off[k]
    atom rowoff = sd_yoff[sdi]
    integer contrast = 0
    if y1 = y2 then contrast = -1 elsif x1 = x2 then contrast = 1 end if
    integer lstart = light_start(sec_light[fs], contrast)
    integer plstart = light_start(sec_light[fs], 0)
    atom fxoff = 0
    if length(sec_fscroll) then fxoff = sec_fscroll[fs] end if
    integer midt = sd_mid[sdi], topt = sd_top[sdi], bott = sd_bot[sdi]
    atom vmid = 0, vupper = 0, vlower = 0, bceil = 0, bfloor = 0
    integer has_upper = 0, has_lower = 0, closed = 0, has_masked = 0
    atom mopentop = 0, mopenbot = 0
    sequence mcols = {}
    if bs = 0 then
        if midt then
            if and_bits(flags, ML_DONTPEGBOTTOM) then vmid = ffloor + tex_h[midt] else vmid = fceil end if
        end if
    else
        bceil = sec_ceil[bs]
        bfloor = sec_floor[bs]
        integer bsky = (sec_cpic[bs] = sky_flat)
        if fsky and bsky then bceil = fceil end if
        if bceil < fceil then
            has_upper = 1
            if topt then
                if and_bits(flags, ML_DONTPEGTOP) then vupper = fceil else vupper = bceil + tex_h[topt] end if
            end if
        end if
        if bfloor > ffloor then
            has_lower = 1
            if and_bits(flags, ML_DONTPEGBOTTOM) then vlower = fceil else vlower = bfloor end if
        end if
        if sec_ceil[bs] <= sec_floor[bs] then closed = 1 end if
        if midt then
            has_masked = 1
            mopentop = fceil  if sec_ceil[bs] < mopentop then mopentop = sec_ceil[bs] end if
            mopenbot = ffloor  if bfloor > mopenbot then mopenbot = bfloor end if
            if and_bits(flags, ML_DONTPEGBOTTOM) then vmid = mopenbot + tex_h[midt] else vmid = mopentop end if
        end if
    end if

    atom ddx = tx2 - tx1, ddz = tz2 - tz1
    for x = xa to xb do
        if col_solid[x+1] then continue end if
        atom rx = (x + 0.5 - CX)/PROJ
        atom den = ddx - rx*ddz
        atom s = 0
        if den != 0 then s = (rx*tz1 - tx1)/den end if
        if s < 0 then s = 0 elsif s > 1 then s = 1 end if
        atom z = tz1 + s*ddz
        if z < 0.5 then z = 0.5 end if
        atom u = uoff + s*seglen
        atom scale = PROJY / z
        integer ct = clip_top[x+1], cb = clip_bot[x+1]
        integer ytop = iceil(CY - (fceil - view_z)*scale - 0.5)
        integer ybot = iceil(CY - (ffloor - view_z)*scale - 0.5) - 1
        sequence cm = colormaps[scale_cmap(lstart, z)]
        -- ceiling / sky
        if fsky then
            draw_sky_col(x, ct+1, mn(ytop-1, cb-1))
        elsif view_z < fceil then
            draw_plane_col(x, ct+1, mn(ytop-1, cb-1), fceil, sec_cpic[fs], plstart, 0)
        end if
        -- floor
        if view_z > ffloor then
            draw_plane_col(x, mx(ybot+1, ct+1), cb-1, ffloor, sec_fpic[fs], plstart, fxoff)
        end if
        if bs = 0 then
            draw_wall_col(x, mx(ytop, ct+1), mn(ybot, cb-1), midt, u, vmid + rowoff, z, cm)
            col_solid[x+1] = 1
            solid_count += 1
        else
            integer nt = ct, nb = cb
            if ytop-1 > nt then nt = ytop-1 end if
            if ybot+1 < nb then nb = ybot+1 end if
            if has_upper then
                integer ub = iceil(CY - (bceil - view_z)*scale - 0.5) - 1
                draw_wall_col(x, mx(ytop, ct+1), mn(ub, cb-1), topt, u, vupper + rowoff, z, cm)
                if ub > nt then nt = ub end if
            end if
            if has_lower then
                integer lt = iceil(CY - (bfloor - view_z)*scale - 0.5)
                draw_wall_col(x, mx(lt, ct+1), mn(ybot, cb-1), bott, u, vlower + rowoff, z, cm)
                if lt < nb then nb = lt end if
            end if
            if has_masked then mcols = append(mcols, {x, z, u}) end if
            if closed or nt >= nb - 1 then
                col_solid[x+1] = 1
                solid_count += 1
            else
                clip_top[x+1] = nt
                clip_bot[x+1] = nb
            end if
        end if
    end for
    if has_masked and length(mcols) then
        masked = append(masked, {mcols[1][2], midt, vmid + rowoff, lstart, mcols, mopenbot, mopentop})
    end if
end procedure

function mn(atom a, atom b)
    if a < b then return a end if
    return b
end function

function mx(atom a, atom b)
    if a > b then return a end if
    return b
end function

procedure render_subsector(integer ss)
    integer first = ss_first[ss]
    for k = first to first + ss_count[ss] - 1 do
        render_seg(k)
    end for
end procedure

function bbox_visible(sequence bb)
    atom top = bb[1], bot = bb[2], lft = bb[3], rgt = bb[4]
    if view_x >= lft and view_x <= rgt and view_y >= bot and view_y <= top then return 1 end if
    sequence cxs = {lft, rgt, lft, rgt}, cys = {top, top, bot, bot}
    integer behind = 0, allright = 1, allleft = 1
    atom minx = 1e9, maxx = -1e9
    for k = 1 to 4 do
        atom dx = cxs[k] - view_x, dy = cys[k] - view_y
        atom tz = dx*view_cos + dy*view_sin
        atom tx = dx*view_sin - dy*view_cos
        if tx <= tz then allright = 0 end if
        if tx >= -tz then allleft = 0 end if
        if tz < NEAR then
            behind += 1
        else
            atom sx = CX + tx*PROJ/tz
            if sx < minx then minx = sx end if
            if sx > maxx then maxx = sx end if
        end if
    end for
    if allright or allleft or behind = 4 then return 0 end if
    integer xa, xb
    if behind then
        xa = 0  xb = VIEWW-1
    else
        if minx < -1 then minx = -1 end if
        if maxx > VIEWW then maxx = VIEWW end if
        xa = floor(minx)  xb = iceil(maxx)
        if xa < 0 then xa = 0 end if
        if xb > VIEWW-1 then xb = VIEWW-1 end if
    end if
    for x = xa to xb do
        if not col_solid[x+1] then return 1 end if
    end for
    return 0
end function

procedure render_node(integer n)
    if solid_count >= VIEWW then return end if
    if and_bits(n, #8000) then
        render_subsector(and_bits(n, #7FFF) + 1)
        return
    end if
    integer i = n + 1
    integer side = 1
    if nd_dy[i]*(view_x - nd_x[i]) > (view_y - nd_y[i])*nd_dx[i] then side = 0 end if
    render_node(nd_child[i][side+1])
    if bbox_visible(nd_bb[i][2-side]) then render_node(nd_child[i][2-side]) end if
end procedure

procedure draw_masked(sequence m)
    integer tx = tex_xlat[m[2]]
    sequence cols = tex_get(tx)
    integer w = tex_w[tx], h = tex_h[tx]
    atom vtop = m[3], obot = m[6], otop = m[7]
    integer lstart = m[4]
    sequence mc = m[5]
    atom ztop = vtop, zbot = vtop - h
    if otop < ztop then ztop = otop end if
    if obot > zbot then zbot = obot end if
    for i = 1 to length(mc) do
        integer x = mc[i][1]
        atom z = mc[i][2], u = mc[i][3]
        atom scale = PROJY/z, iscale = z/PROJY
        integer ui = remainder(floor(u), w)
        if ui < 0 then ui += w end if
        sequence col = cols[ui+1]
        integer ya = iceil(CY - (ztop - view_z)*scale - 0.5)
        integer yb = iceil(CY - (zbot - view_z)*scale - 0.5) - 1
        if ya < 0 then ya = 0 end if
        if yb > VIEWH-1 then yb = VIEWH-1 end if
        sequence cm = colormaps[scale_cmap(lstart, z)]
        atom r = vtop - view_z + (ya + 0.5 - CY)*iscale
        integer p = VBASE + ya*SCRW + x + 1
        atom zt = z*0.999
        for y = ya to yb do
            integer ti = floor(r)
            if ti >= 0 and ti < h then
                integer t = col[ti+1]
                if t >= 0 and zbuf[p] > zt then fb[p] = cm[t+1] end if
            end if
            r += iscale
            p += SCRW
        end for
    end for
end procedure

procedure draw_sprite(sequence v)
    -- v = {tz, 1, tx, z, lump, flip, light, flags}
    atom tz = v[1], tx = v[3], wz = v[4]
    sequence p = get_patch(v[5])
    integer w = p[1], h = p[2], flip = v[6], flags = v[8]
    atom scale = PROJ/tz, iscale = tz/PROJ, yscale = PROJY/tz, yiscale = tz/PROJY
    atom x1 = CX + (tx - p[3])*scale
    atom ytop = CY - (wz + p[4] - view_z)*yscale
    integer xa = iceil(x1 - 0.5), xb = iceil(x1 + w*scale - 0.5) - 1
    integer ya = iceil(ytop - 0.5), yb = iceil(ytop + h*yscale - 0.5) - 1
    if xa < 0 then xa = 0 end if
    if xb > VIEWW-1 then xb = VIEWW-1 end if
    if ya < 0 then ya = 0 end if
    if yb > VIEWH-1 then yb = VIEWH-1 end if
    if xa > xb or ya > yb then return end if
    sequence cm
    if and_bits(flags, 1) then
        cm = colormaps[1]
        if fixedcm then cm = colormaps[fixedcm] end if
    else
        cm = colormaps[scale_cmap(light_start(v[7], 0), tz)]
    end if
    sequence fuzzcm = colormaps[7]
    integer fuzz = and_bits(flags, 2)
    for x = xa to xb do
        integer tc = floor((x + 0.5 - x1)*iscale)
        if tc < 0 then tc = 0 elsif tc > w-1 then tc = w-1 end if
        if flip then tc = w-1-tc end if
        sequence col = p[5][tc+1]
        atom r = (ya + 0.5 - ytop)*yiscale
        integer idx = VBASE + ya*SCRW + x + 1
        for y = ya to yb do
            integer tr = floor(r)
            if tr >= 0 and tr < h then
                integer t = col[tr+1]
                if t >= 0 and zbuf[idx] > tz then
                    if fuzz then
                        if translucent_fuzz then
                            fb[idx] = tinttab[cm[t+1]*256 + fb[idx] + 1]
                        else
                            fb[idx] = fuzzcm[fb[idx]+1]
                        end if
                    else
                        fb[idx] = cm[t+1]
                    end if
                end if
            end if
            r += yiscale
            idx += SCRW
        end for
    end for
end procedure

-- player weapon sprite, scaled to the view window (R_DrawPSprite); drawn after the view
global procedure draw_psprite(integer lump, atom sx, atom sy, sequence cm, integer fuzz)
    sequence p = get_patch(lump)
    integer w = p[1], h = p[2]
    atom scale = SCALEDW/320
    atom x1 = VOX + SCALEDW/2 + (sx - 160 - p[3])*scale
    atom ytop = VOY + VIEWH/2 - (100.5 - (sy - p[4]))*scale
    integer xa = iceil(x1 - 0.5), xb = iceil(x1 + w*scale - 0.5) - 1
    integer ya = iceil(ytop - 0.5), yb = iceil(ytop + h*scale - 0.5) - 1
    if xa < VOX then xa = VOX end if
    if xb > VOX + SCALEDW - 1 then xb = VOX + SCALEDW - 1 end if
    if ya < VOY then ya = VOY end if
    if yb > VOY + VIEWH - 1 then yb = VOY + VIEWH - 1 end if
    sequence fuzzcm = colormaps[7]
    for x = xa to xb do
        integer tc = floor((x + 0.5 - x1)/scale)
        if tc < 0 or tc >= w then continue end if
        sequence col = p[5][tc+1]
        integer idx = ya*SCRW + x + 1
        for y = ya to yb do
            integer tr = floor((y + 0.5 - ytop)/scale)
            if tr >= 0 and tr < h then
                integer t = col[tr+1]
                if t >= 0 then
                    if fuzz then
                        if translucent_fuzz then
                            fb[idx] = tinttab[cm[t+1]*256 + fb[idx] + 1]
                        else
                            fb[idx] = fuzzcm[fb[idx]+1]
                        end if
                    else
                        fb[idx] = cm[t+1]
                    end if
                end if
            end if
            idx += SCRW
        end for
    end for
end procedure

-- low detail: double every rendered column in place
procedure expand_low_detail()
    for y = 0 to VIEWH - 1 do
        integer base = VBASE + y*SCRW + 1
        for x = VIEWW - 1 to 0 by -1 do
            integer c = fb[base + x]
            fb[base + 2*x] = c
            fb[base + 2*x + 1] = c
        end for
    end for
end procedure

global procedure render_view()
    view_cos = cos(view_ang)
    view_sin = sin(view_ang)
    for x = 0 to VIEWW-1 do
        atom rx = (x + 0.5 - CX) / PROJ
        col_rdx[x+1] = view_cos + rx*view_sin
        col_rdy[x+1] = view_sin - rx*view_cos
        col_skyx[x+1] = and_bits(floor((view_ang + arctan(-rx)) * 1024 / (2*PI)), 1023)
        clip_top[x+1] = -1
        clip_bot[x+1] = VIEWH
        col_solid[x+1] = 0
    end for
    solid_count = 0
    masked = {}
    if length(nd_x) = 0 then
        render_subsector(1)
    else
        render_node(length(nd_x) - 1)
    end if

    -- collect sprites and masked walls, draw back to front
    sequence dl = {}
    for i = 1 to length(vis_things) do
        sequence v = vis_things[i]
        atom dx = v[1] - view_x, dy = v[2] - view_y
        atom tz = dx*view_cos + dy*view_sin
        if tz < 4 then continue end if
        atom tx = dx*view_sin - dy*view_cos
        if tx > tz + 128 or tx < -tz - 128 then continue end if
        dl = append(dl, {tz, 1, tx, v[3], v[4], v[5], v[6], v[7]})
    end for
    for i = 1 to length(masked) do
        dl = append(dl, {masked[i][1], 2, i})
    end for
    dl = sort(dl)
    for i = length(dl) to 1 by -1 do
        if dl[i][2] = 1 then
            draw_sprite(dl[i])
        else
            draw_masked(masked[dl[i][3]])
        end if
    end for
    if detail_low then expand_low_detail() end if
end procedure
