-- wad.e : WAD file reader for Euphoria DOOM
--
-- Supports an IWAD plus any number of PWADs (-file), like Doom's own loader: the lump
-- directory is the concatenation of all files, and a name lookup returns the LAST lump of
-- that name, so later files replace earlier ones. Lumps also carry a namespace (flat,
-- sprite or global) so that, as in modern ports, PWAD flats and sprites merge cleanly.
include std/io.e
include std/map.e
include std/text.e

global sequence wad_files = {}        -- file contents (byte sequences)
global sequence wad_names = {}
global sequence lump_name = {}, lump_ofs = {}, lump_len = {}, lump_file = {}, lump_ns = {}
global constant NS_GLOBAL = 0, NS_FLAT = 1, NS_SPRITE = 2, NS_PATCH = 3
map lump_map = map:new()
map global_map = map:new()

global function rd16(sequence d, integer o)
    return d[o+1] + d[o+2]*256
end function

global function rds16(sequence d, integer o)
    integer v = d[o+1] + d[o+2]*256
    if v >= 32768 then v -= 65536 end if
    return v
end function

global function rd32(sequence d, integer o)
    return d[o+1] + d[o+2]*256 + d[o+3]*65536 + d[o+4]*16777216
end function

global function rdname(sequence d, integer o)
    sequence s = ""
    for i = 1 to 8 do
        integer c = d[o+i]
        if c = 0 then exit end if
        s &= c
    end for
    return upper(s)
end function

-- add a WAD (IWAD or PWAD); returns 1 on success
global function wad_add(sequence fname)
    object d = read_file(fname, BINARY_MODE)
    if atom(d) or length(d) < 12 then return 0 end if
    sequence magic = d[1..4]
    if not equal(magic, "IWAD") and not equal(magic, "PWAD") then return 0 end if
    wad_files = append(wad_files, d)
    wad_names = append(wad_names, fname)
    integer fi = length(wad_files)
    integer n = rd32(d, 4), dir = rd32(d, 8)
    integer ns = NS_GLOBAL
    for i = 1 to n do
        integer p = dir + (i-1)*16
        if p + 16 > length(d) then exit end if
        sequence nm = rdname(d, p+8)
        integer ofs = rd32(d, p), len = rd32(d, p+4)
        if ofs + len > length(d) then len = 0 end if
        -- namespace markers (F_START, FF_START, F1_START..., S_START, SS_START, P_START...)
        integer marker = 0
        if length(nm) >= 7 and equal(nm[$-5..$], "_START") then
            marker = 1
            if nm[1] = 'F' then ns = NS_FLAT elsif nm[1] = 'S' then ns = NS_SPRITE elsif nm[1] = 'P' then ns = NS_PATCH end if
        elsif length(nm) >= 5 and equal(nm[$-3..$], "_END") then
            marker = 1
            if (nm[1] = 'F' and ns = NS_FLAT) or (nm[1] = 'S' and ns = NS_SPRITE) or (nm[1] = 'P' and ns = NS_PATCH) then
                -- F1_END etc. close a sub-range but we stay in the outer F_START..F_END
                if equal(nm, "F_END") or equal(nm, "FF_END") or equal(nm, "S_END") or equal(nm, "SS_END")
                   or equal(nm, "P_END") or equal(nm, "PP_END") then ns = NS_GLOBAL end if
            end if
        end if
        lump_name = append(lump_name, nm)
        lump_ofs &= ofs
        lump_len &= len
        lump_file &= fi
        integer lns = ns
        if marker then lns = NS_GLOBAL end if
        lump_ns &= lns
        integer li = length(lump_name)
        map:put(lump_map, nm, li)
        if lns != NS_FLAT and lns != NS_SPRITE then map:put(global_map, nm, li) end if
    end for
    return 1
end function

global procedure wad_open(sequence fname)
    if not wad_add(fname) then
        puts(2, "Cannot read WAD file: " & fname & "\n")
        abort(1)
    end if
end procedure

-- last lump with this name, any namespace
global function lump_find(sequence name)
    return map:get(lump_map, upper(name), 0)
end function

-- last lump with this name outside the flat and sprite namespaces (patches, graphics)
global function patch_find(sequence name)
    return map:get(global_map, upper(name), 0)
end function

global function lump_data(integer i)
    return wad_files[lump_file[i]][lump_ofs[i]+1 .. lump_ofs[i]+lump_len[i]]
end function

-- all lump indices with this name, in load order
global function lump_find_all(sequence name)
    sequence r = {}
    name = upper(name)
    for i = 1 to length(lump_name) do
        if equal(lump_name[i], name) then r &= i end if
    end for
    return r
end function
