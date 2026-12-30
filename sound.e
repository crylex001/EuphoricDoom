-- sound.e : decodes DMX sound lumps and mixes them with the music into 16-bit mono 22050 Hz
include std/map.e
include std/text.e
include wad.e
include music.e

global integer snd_enabled = 0
global integer sfx_volume = 8          -- 0..15
map snd_cache = map:new()
sequence ch_data = {}, ch_pos = {}, ch_vol = {}, ch_origin = {}
constant MAXCH = 8

function snd_get(sequence name)
    object s = map:get(snd_cache, name, 0)
    if sequence(s) then return s end if
    integer l = lump_find(name)
    sequence smp = {}
    if l then
        sequence d = lump_data(l)
        if length(d) > 8 and rd16(d, 0) = 3 then
            integer rate = rd16(d, 2), n = rd32(d, 4)
            if n + 8 > length(d) then n = length(d) - 8 end if
            smp = d[9 .. 8+n] - 128
            if rate = 22050 then
                sequence h = repeat(0, floor(n/2))
                for i = 1 to length(h) do h[i] = smp[i*2] end for
                smp = h
            end if
        end if
    end if
    map:put(snd_cache, name, smp)
    return smp
end function

-- Heretic: sound lumps have no DS prefix and some engine sounds have other names
global integer snd_heretic = 0
constant HERETIC_SND = {
    {"oof", "plroof"}, {"noway", "plroof"}, {"plpain", "plrpai"}, {"pldeth", "plrdth"}, {"pdiehi", "plrcdth"},
    {"getpow", "artiup"}, {"swtchn", "switch"}, {"swtchx", "switch"}, {"pistol", "dorcls"}, {"pstop", "switch"},
    {"stnmov", "stnmov"}, {"bdopn", "doropn"}, {"bdcls", "dorcls"}, {"barexp", "podexp"}, {"secret", ""},
    {"slop", "gibdth"}, {"tink", ""}, {"radio", "chat"}, {"itmbk", "respawn"}}

global function sound_name(sequence name)
    if not snd_heretic then return upper("DS" & name) end if
    for i = 1 to length(HERETIC_SND) do
        if equal(HERETIC_SND[i][1], name) then return upper(HERETIC_SND[i][2]) end if
    end for
    return upper(name)
end function

-- start a sound; origin != 0 means one sound at a time for that source
global procedure sound_start(sequence name, atom vol, integer origin)
    if not snd_enabled or vol <= 0 then return end if
    name = sound_name(name)
    if length(name) = 0 then return end if
    sequence s = snd_get(name)
    if length(s) = 0 then return end if
    if vol > 1 then vol = 1 end if
    integer c = 0
    if origin != 0 then c = find(origin, ch_origin) end if
    if c = 0 then
        if length(ch_data) >= MAXCH then
            ch_data = ch_data[2..$]  ch_pos = ch_pos[2..$]  ch_vol = ch_vol[2..$]  ch_origin = ch_origin[2..$]
        end if
        ch_data = append(ch_data, s)  ch_pos &= 0  ch_vol &= vol  ch_origin &= origin
    else
        ch_data[c] = s  ch_pos[c] = 0  ch_vol[c] = vol
    end if
end procedure

-- n output samples at 22050 Hz (16-bit signed); sound effects are 11025 Hz, so each is used twice
global function sound_mix(integer n)
    sequence out
    if mus_volume > 0 then
        out = music_render(n)
        atom mv = mus_volume/15*2.2
        for k = 1 to n do out[k] = floor(out[k]*mv) end for
    else
        out = repeat(0, n)
    end if
    atom sv = sfx_volume/15*160
    integer i = 1
    while i <= length(ch_data) do
        sequence s = ch_data[i]
        integer pos = ch_pos[i]           -- in output (half) samples
        atom v = ch_vol[i]*sv
        integer slen = length(s)*2
        integer cnt = slen - pos
        if cnt > n then cnt = n end if
        for k = 1 to cnt do out[k] += floor(s[floor((pos + k - 1)/2) + 1]*v) end for
        pos += cnt
        if pos >= slen then
            ch_data = ch_data[1..i-1] & ch_data[i+1..$]
            ch_pos = ch_pos[1..i-1] & ch_pos[i+1..$]
            ch_vol = ch_vol[1..i-1] & ch_vol[i+1..$]
            ch_origin = ch_origin[1..i-1] & ch_origin[i+1..$]
        else
            ch_pos[i] = pos
            i += 1
        end if
    end while
    for k = 1 to n do
        integer b = out[k]
        if b < -32768 then out[k] = -32768 elsif b > 32767 then out[k] = 32767 end if
    end for
    return out
end function
