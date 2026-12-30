-- level.e : map loading (vertexes, linedefs, sidedefs, sectors, segs, subsectors, nodes, things)
include wad.e
include gfx.e

global sequence vert_x = {}, vert_y = {}
global sequence ln_v1 = {}, ln_v2 = {}, ln_flags = {}, ln_special = {}, ln_tag = {}
global sequence ln_s1 = {}, ln_s2 = {}, ln_front = {}, ln_back = {}
global sequence ln_minx = {}, ln_maxx = {}, ln_miny = {}, ln_maxy = {}
global sequence sd_xoff = {}, sd_yoff = {}, sd_top = {}, sd_bot = {}, sd_mid = {}, sd_sec = {}
global sequence sec_floor = {}, sec_ceil = {}, sec_fpic = {}, sec_cpic = {}, sec_light = {}
global sequence sec_special = {}, sec_tag = {}, sec_lines = {}
global sequence seg_v1 = {}, seg_v2 = {}, seg_line = {}, seg_side = {}, seg_off = {}
global sequence ss_count = {}, ss_first = {}, ss_sec = {}
global sequence nd_x = {}, nd_y = {}, nd_dx = {}, nd_dy = {}, nd_bb = {}, nd_child = {}
global sequence map_things = {}
global sequence reject = {}

global constant ML_BLOCKING = 1, ML_BLOCKMONSTERS = 2, ML_TWOSIDED = 4, ML_DONTPEGTOP = 8,
    ML_DONTPEGBOTTOM = 16, ML_SECRET = 32, ML_SOUNDBLOCK = 64, ML_DONTDRAW = 128

global function load_level(sequence mapname)
    integer m = lump_find(mapname)
    if m = 0 or m + 8 > length(lump_name) then return 0 end if
    if not equal(lump_name[m+1], "THINGS") or not equal(lump_name[m+7], "NODES") then
        puts(2, mapname & ": map has no vanilla node data (rebuild it with a node builder)\n")
        return 0
    end if
    sequence d
    integer n

    -- VERTEXES
    d = lump_data(m+4)
    n = floor(length(d)/4)
    vert_x = repeat(0, n)  vert_y = repeat(0, n)
    for i = 0 to n-1 do
        vert_x[i+1] = rds16(d, i*4)
        vert_y[i+1] = rds16(d, i*4+2)
    end for

    -- SECTORS
    d = lump_data(m+8)
    n = floor(length(d)/26)
    sec_floor = repeat(0, n)  sec_ceil = repeat(0, n)  sec_fpic = repeat(0, n)  sec_cpic = repeat(0, n)
    sec_light = repeat(0, n)  sec_special = repeat(0, n)  sec_tag = repeat(0, n)  sec_lines = repeat({}, n)
    for i = 0 to n-1 do
        integer o = i*26
        sec_floor[i+1] = rds16(d, o)
        sec_ceil[i+1] = rds16(d, o+2)
        sec_fpic[i+1] = flat_find(rdname(d, o+4))
        sec_cpic[i+1] = flat_find(rdname(d, o+12))
        sec_light[i+1] = rds16(d, o+20)
        sec_special[i+1] = rds16(d, o+22)
        sec_tag[i+1] = rds16(d, o+24)
    end for

    -- SIDEDEFS
    d = lump_data(m+3)
    n = floor(length(d)/30)
    sd_xoff = repeat(0, n)  sd_yoff = repeat(0, n)  sd_top = repeat(0, n)
    sd_bot = repeat(0, n)  sd_mid = repeat(0, n)  sd_sec = repeat(0, n)
    for i = 0 to n-1 do
        integer o = i*30
        sd_xoff[i+1] = rds16(d, o)
        sd_yoff[i+1] = rds16(d, o+2)
        sd_top[i+1] = tex_find(rdname(d, o+4))
        sd_bot[i+1] = tex_find(rdname(d, o+12))
        sd_mid[i+1] = tex_find(rdname(d, o+20))
        sd_sec[i+1] = rd16(d, o+28) + 1
    end for

    -- LINEDEFS
    d = lump_data(m+2)
    n = floor(length(d)/14)
    ln_v1 = repeat(0, n)  ln_v2 = repeat(0, n)  ln_flags = repeat(0, n)  ln_special = repeat(0, n)
    ln_tag = repeat(0, n)  ln_s1 = repeat(0, n)  ln_s2 = repeat(0, n)  ln_front = repeat(0, n)  ln_back = repeat(0, n)
    ln_minx = repeat(0, n)  ln_maxx = repeat(0, n)  ln_miny = repeat(0, n)  ln_maxy = repeat(0, n)
    for i = 0 to n-1 do
        integer o = i*14, li = i+1
        ln_v1[li] = rd16(d, o) + 1
        ln_v2[li] = rd16(d, o+2) + 1
        ln_flags[li] = rd16(d, o+4)
        ln_special[li] = rd16(d, o+6)
        ln_tag[li] = rd16(d, o+8)
        integer s1 = rd16(d, o+10), s2 = rd16(d, o+12)
        if s1 = 65535 then ln_s1[li] = 0 else ln_s1[li] = s1 + 1 end if
        if s2 = 65535 then ln_s2[li] = 0 else ln_s2[li] = s2 + 1 end if
        if ln_s1[li] then ln_front[li] = sd_sec[ln_s1[li]] end if
        if ln_s2[li] then ln_back[li] = sd_sec[ln_s2[li]] end if
        atom ax = vert_x[ln_v1[li]], ay = vert_y[ln_v1[li]], bx = vert_x[ln_v2[li]], by2 = vert_y[ln_v2[li]]
        if ax < bx then ln_minx[li] = ax  ln_maxx[li] = bx else ln_minx[li] = bx  ln_maxx[li] = ax end if
        if ay < by2 then ln_miny[li] = ay  ln_maxy[li] = by2 else ln_miny[li] = by2  ln_maxy[li] = ay end if
        if ln_front[li] then sec_lines[ln_front[li]] &= li end if
        if ln_back[li] and ln_back[li] != ln_front[li] then sec_lines[ln_back[li]] &= li end if
    end for

    -- SEGS
    d = lump_data(m+5)
    n = floor(length(d)/12)
    seg_v1 = repeat(0, n)  seg_v2 = repeat(0, n)  seg_line = repeat(0, n)  seg_side = repeat(0, n)  seg_off = repeat(0, n)
    for i = 0 to n-1 do
        integer o = i*12
        seg_v1[i+1] = rd16(d, o) + 1
        seg_v2[i+1] = rd16(d, o+2) + 1
        seg_line[i+1] = rd16(d, o+6) + 1
        seg_side[i+1] = rd16(d, o+8)
        seg_off[i+1] = rds16(d, o+10)
    end for

    -- SSECTORS
    d = lump_data(m+6)
    n = floor(length(d)/4)
    ss_count = repeat(0, n)  ss_first = repeat(0, n)  ss_sec = repeat(0, n)
    for i = 0 to n-1 do
        ss_count[i+1] = rd16(d, i*4)
        ss_first[i+1] = rd16(d, i*4+2) + 1
        integer sg = ss_first[i+1], li = seg_line[sg]
        if seg_side[sg] = 0 then ss_sec[i+1] = ln_front[li] else ss_sec[i+1] = ln_back[li] end if
    end for

    -- NODES
    d = lump_data(m+7)
    n = floor(length(d)/28)
    nd_x = repeat(0, n)  nd_y = repeat(0, n)  nd_dx = repeat(0, n)  nd_dy = repeat(0, n)
    nd_bb = repeat(0, n)  nd_child = repeat(0, n)
    for i = 0 to n-1 do
        integer o = i*28
        nd_x[i+1] = rds16(d, o)
        nd_y[i+1] = rds16(d, o+2)
        nd_dx[i+1] = rds16(d, o+4)
        nd_dy[i+1] = rds16(d, o+6)
        nd_bb[i+1] = {{rds16(d, o+8), rds16(d, o+10), rds16(d, o+12), rds16(d, o+14)},
                      {rds16(d, o+16), rds16(d, o+18), rds16(d, o+20), rds16(d, o+22)}}
        nd_child[i+1] = {rd16(d, o+24), rd16(d, o+26)}
    end for

    -- THINGS
    d = lump_data(m+1)
    n = floor(length(d)/10)
    map_things = repeat(0, n)
    for i = 0 to n-1 do
        integer o = i*10
        map_things[i+1] = {rds16(d, o), rds16(d, o+2), rds16(d, o+4), rds16(d, o+6), rds16(d, o+8)}
    end for

    -- REJECT
    reject = {}
    if m + 9 <= length(lump_name) and equal(lump_name[m+9], "REJECT") then reject = lump_data(m+9) end if
    return 1
end function

global function point_subsector(atom x, atom y)
    if length(nd_x) = 0 then return 1 end if
    integer n = length(nd_x) - 1
    while not and_bits(n, #8000) do
        integer i = n + 1
        if nd_dy[i]*(x - nd_x[i]) > (y - nd_y[i])*nd_dx[i] then
            n = nd_child[i][1]
        else
            n = nd_child[i][2]
        end if
    end while
    return and_bits(n, #7FFF) + 1
end function

global function point_sector(atom x, atom y)
    return ss_sec[point_subsector(x, y)]
end function

-- 1 if sectors a,b are definitely not visible to each other (REJECT table)
global function rejected(integer a, integer b)
    if length(reject) = 0 then return 0 end if
    integer bit = (a-1)*length(sec_floor) + (b-1)
    integer byte = floor(bit/8)
    if byte >= length(reject) then return 0 end if
    return and_bits(reject[byte+1], power(2, and_bits(bit, 7))) != 0
end function

global function other_sector(integer li, integer s)
    if ln_front[li] = s then return ln_back[li] end if
    return ln_front[li]
end function
