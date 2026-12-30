-- music.e : MUS score player + OPL2-style FM synthesizer
--
-- Doom's PC music was played on the AdLib / Sound Blaster OPL2 chip using the instrument
-- patches stored in the WAD's GENMIDI lump. This module parses those patches and the MUS
-- scores (D_E1M1 etc.) and synthesizes them with a 9-voice, 2-operator FM model of the chip:
-- phase-modulated operators, the four OPL2 waveforms, feedback, additive/FM connection,
-- ADSR envelopes with key scaling, and DMX's volume curve.
include std/math.e
include std/sort.e
include wad.e

global constant MUSRATE = 22050
global integer mus_volume = 8          -- 0..15 (menu slider)

constant NV = 9                         -- OPL2 voices
constant BS = 32                        -- envelope update block (samples)
constant PHMASK = #3FFFFFF              -- 10.16 fixed-point phase

sequence wavetab = repeat(0, 4)
sequence gaintab = repeat(0, 512)
sequence volmap = repeat(0, 128)
constant MULT = {0.5, 1, 2, 3, 4, 5, 6, 7, 8, 8, 10, 10, 12, 12, 15, 15}

-- GENMIDI: each instrument {flags, finetune, fixednote, {voice1, voice2}}
--          voice = {modop, feedback, carop, noteoffset}; op = 6 register bytes
sequence instruments = {}
global integer music_available = 0, music_paused = 0

-- voice record fields
constant V_ACT=1, V_CH=2, V_KEY=3, V_INS=4, V_IV=5, V_VEL=6, V_AGE=7, V_FBS=8, V_CONN=9,
    V_O1=10, V_O2=11, V_NOTE=12,
    -- operator blocks (modulator at 13.., carrier at 13+OPN..)
    OP0=13, OPN=12,
    O_INC=0, O_PH=1, O_WAVE=2, O_EGT=3, O_AF=4, O_DD=5, O_SL=6, O_RD=7, O_TL=8, O_ATT=9, O_ST=10, O_REGS=11
constant VN = OP0 + 2*OPN
constant ST_OFF=0, ST_ATTACK=1, ST_DECAY=2, ST_SUSTAIN=3, ST_RELEASE=4

sequence voices = repeat(0, NV)
integer agecounter = 0

-- song state (MUS scores are read directly; MIDI files are pre-parsed into timed events)
integer song_midi = 0, midi_pos = 1
atom midi_time = 0
sequence midi_events = {}       -- {seconds, status, data1, data2}
sequence song = {}
integer song_pos = 0, song_start = 0, song_delay = 0, song_loop = 0, song_playing = 0
atom tick_acc = 0
sequence ch_instr = repeat(0, 16), ch_vol = repeat(127, 16), ch_bend = repeat(0, 16), ch_lastvel = repeat(100, 16)

global procedure music_init()
    for w = 1 to 4 do wavetab[w] = repeat(0, 1024) end for
    for i = 0 to 1023 do
        integer v = floor(sin(2*PI*(i + 0.5)/1024)*4095 + 0.5)
        wavetab[1][i+1] = v
        if i < 512 then wavetab[2][i+1] = v end if
        wavetab[3][i+1] = abs(v)
        if and_bits(i, 256) = 0 then
            wavetab[4][i+1] = floor(sin(2*PI*(and_bits(i, 255) + 0.5)/1024)*4095 + 0.5)
        end if
    end for
    for a = 0 to 511 do gaintab[a+1] = floor(4096*power(10, -a*0.1875/20)) end for
    gaintab[512] = 0
    for v = 0 to 127 do volmap[v+1] = floor(127*(1 - power(1 - v/127, 1.8)) + 0.5) end for
    for v = 1 to NV do
        voices[v] = repeat(0, VN)
    end for
    integer l = lump_find("GENMIDI")
    if l = 0 then return end if
    sequence d = lump_data(l)
    if length(d) < 8 + 175*36 then return end if
    instruments = {}
    for i = 0 to 174 do
        integer o = 8 + i*36
        sequence vs = {}
        for k = 0 to 1 do
            integer vo = o + 4 + k*16
            vs = append(vs, {d[vo+1 .. vo+6], d[vo+7], d[vo+8 .. vo+13], rds16(d, vo+14)})
        end for
        instruments = append(instruments, {rd16(d, o), d[o+3], d[o+4], vs})
    end for
    music_available = 1
end procedure

------------------------------------------------------------------ envelope helpers
-- time in ms for a full 96 dB attack / decay at an effective rate
function attack_factor(integer rate, integer rof)
    if rate = 0 then return 1 end if
    integer eff = rate*4 + rof
    if eff > 63 then eff = 63 end if
    if eff >= 60 then return 0 end if
    atom t = 2826*power(2, -(eff - 4)/4)
    atom dt = BS*1000/MUSRATE
    return exp(-dt*6.24/t)
end function

function decay_delta(integer rate, integer rof)
    if rate = 0 then return 0 end if
    integer eff = rate*4 + rof
    if eff > 63 then eff = 63 end if
    atom t = 39280*power(2, -(eff - 4)/4)
    return 511*(BS*1000/MUSRATE)/t
end function

function note_freq(atom semis)
    return 440*power(2, (semis - 69)/12)
end function

function keycode(atom freq)
    integer block = 0
    atom fnum = freq*1048576/49716
    while fnum >= 1024 and block < 7 do
        block += 1
        fnum /= 2
    end while
    return block*2 + (fnum >= 512)
end function

-- program one operator from its 6 GENMIDI register bytes
procedure set_op(integer v, integer base, sequence regs, atom freq, integer tl)
    integer r0 = regs[1], r1 = regs[2], r2 = regs[3], r3 = regs[4]
    integer kc = keycode(freq)
    integer rof
    if and_bits(r0, #10) then rof = kc else rof = floor(kc/4) end if
    atom m = MULT[and_bits(r0, 15) + 1]
    voices[v][base + O_INC] = floor(freq*m*67108864/MUSRATE + 0.5)
    voices[v][base + O_PH] = 0
    voices[v][base + O_WAVE] = and_bits(r3, 3) + 1
    voices[v][base + O_EGT] = and_bits(r0, #20) != 0
    voices[v][base + O_AF] = attack_factor(floor(r1/16), rof)
    voices[v][base + O_DD] = decay_delta(and_bits(r1, 15), rof)
    integer sl = floor(r2/16)
    if sl = 15 then sl = 31 end if
    voices[v][base + O_SL] = sl*16
    voices[v][base + O_RD] = decay_delta(and_bits(r2, 15), rof)
    voices[v][base + O_TL] = tl*4
    voices[v][base + O_ATT] = 511
    voices[v][base + O_ST] = ST_ATTACK
    voices[v][base + O_REGS] = regs
end procedure

function voice_freq(integer v)
    integer ins = voices[v][V_INS]
    sequence iv = instruments[ins][4][voices[v][V_IV]]
    integer note = voices[v][V_NOTE]
    if not and_bits(instruments[ins][1], 1) then note += iv[4] end if
    while note < 0 do note += 12 end while
    while note > 95 do note -= 12 end while
    atom semis = note + ch_bend[voices[v][V_CH]]/32
    if voices[v][V_IV] = 2 then semis += (floor(instruments[ins][2]/2) - 64)/32 end if
    return note_freq(semis)
end function

procedure set_volume(integer v)
    integer ins = voices[v][V_INS]
    sequence iv = instruments[ins][4][voices[v][V_IV]]
    integer midi = 2*(volmap[ch_vol[voices[v][V_CH]] + 1] + 1)
    integer full = floor(volmap[voices[v][V_VEL] + 1]*midi/512)
    integer car = 63 - full
    voices[v][OP0 + OPN + O_TL] = car*4
    integer modlevel = and_bits(iv[1][6], 63)
    if and_bits(iv[2], 1) and modlevel != 63 then
        integer mv = 63 - modlevel
        if mv >= car then mv = car end if
        voices[v][OP0 + O_TL] = mv*4
    else
        voices[v][OP0 + O_TL] = modlevel*4
    end if
end procedure

procedure retune(integer v)
    atom f = voice_freq(v)
    for o = 0 to 1 do
        integer base = OP0 + o*OPN
        sequence regs = voices[v][base + O_REGS]
        voices[v][base + O_INC] = floor(f*MULT[and_bits(regs[1], 15) + 1]*67108864/MUSRATE + 0.5)
    end for
end procedure

------------------------------------------------------------------ voices
function alloc_voice()
    integer best = 0
    atom bestage = 1e18
    -- silent voices first, then released ones, then steal the oldest
    for v = 1 to NV do
        if voices[v][V_ACT] = 0 then return v end if
    end for
    for v = 1 to NV do
        if voices[v][V_ACT] = 2 and voices[v][V_AGE] < bestage then best = v  bestage = voices[v][V_AGE] end if
    end for
    if best then return best end if
    for v = 1 to NV do
        if voices[v][V_AGE] < bestage then best = v  bestage = voices[v][V_AGE] end if
    end for
    return best
end function

procedure start_voice(integer ch, integer key, integer note, integer ins, integer ivn, integer vel)
    integer v = alloc_voice()
    sequence iv = instruments[ins][4][ivn]
    agecounter += 1
    voices[v][V_ACT] = 1
    voices[v][V_CH] = ch
    voices[v][V_KEY] = key
    voices[v][V_NOTE] = note
    voices[v][V_INS] = ins
    voices[v][V_IV] = ivn
    voices[v][V_VEL] = vel
    voices[v][V_AGE] = agecounter
    integer fb = and_bits(floor(iv[2]/2), 7)
    if fb then voices[v][V_FBS] = power(2, 9 - fb) else voices[v][V_FBS] = 0 end if
    voices[v][V_CONN] = and_bits(iv[2], 1)
    voices[v][V_O1] = 0
    voices[v][V_O2] = 0
    atom f = voice_freq(v)
    set_op(v, OP0, iv[1], f, 0)
    set_op(v, OP0 + OPN, iv[3], f, 0)
    set_volume(v)
end procedure

procedure note_on(integer ch, integer key, integer vel)
    integer ins, note = key
    if ch = 16 then
        if key < 35 or key > 81 then return end if
        ins = 128 + key - 35 + 1
    else
        ins = ch_instr[ch] + 1
    end if
    if ins > length(instruments) then return end if
    if and_bits(instruments[ins][1], 1) then note = instruments[ins][3] end if
    start_voice(ch, key, note, ins, 1, vel)
    if and_bits(instruments[ins][1], 4) then start_voice(ch, key, note, ins, 2, vel) end if
end procedure

procedure key_off(integer v)
    voices[v][V_ACT] = 2
    voices[v][OP0 + O_ST] = ST_RELEASE
    voices[v][OP0 + OPN + O_ST] = ST_RELEASE
end procedure

procedure note_off(integer ch, integer key)
    for v = 1 to NV do
        if voices[v][V_ACT] = 1 and voices[v][V_CH] = ch and voices[v][V_KEY] = key then key_off(v) end if
    end for
end procedure

procedure all_off(integer ch, integer hard)
    for v = 1 to NV do
        if voices[v][V_ACT] and (ch = 0 or voices[v][V_CH] = ch) then
            key_off(v)
            if hard then voices[v][V_ACT] = 0 end if
        end if
    end for
end procedure

------------------------------------------------------------------ MUS score
global procedure music_stop()
    song_playing = 0
    all_off(0, 1)
end procedure

------------------------------------------------------------------ MIDI files
function varlen(sequence d, integer p)
    integer v = 0
    while p <= length(d) do
        integer b = d[p]
        p += 1
        v = v*128 + and_bits(b, 127)
        if not and_bits(b, #80) then exit end if
    end while
    return {v, p}
end function

-- parse a Standard MIDI File into {seconds, status, data1, data2} events (all tracks merged)
function parse_midi(sequence d)
    if length(d) < 14 then return {} end if
    integer dlen = length(d)
    d &= repeat(0, 16)          -- reads past a truncated end see zeros instead of failing
    integer ntrk = d[11]*256 + d[12], division = d[13]*256 + d[14]
    if division >= 32768 then division = 96 end if     -- SMPTE timing: rare, approximate
    sequence evs = {}                                  -- {tick, order, status, d1, d2}
    integer p = 9 + (d[5]*16777216 + d[6]*65536 + d[7]*256 + d[8])
    integer order = 0
    for t = 1 to ntrk do
        if p + 8 > dlen or not equal(d[p..p+3], "MTrk") then exit end if
        integer tlen = d[p+4]*16777216 + d[p+5]*65536 + d[p+6]*256 + d[p+7]
        integer q = p + 8, tend = p + 8 + tlen
        if tend > dlen + 1 then tend = dlen + 1 end if
        integer tick = 0, running = 0
        while q < tend do
            sequence vl = varlen(d, q)
            tick += vl[1]
            q = vl[2]
            if q >= tend then exit end if
            integer st = d[q]
            if st < #80 then
                if running = 0 then exit end if   -- corrupt track
                st = running          -- running status
            else
                q += 1
            end if
            if st = #FF then
                integer mt = d[q]
                vl = varlen(d, q + 1)
                integer ml = vl[1]
                q = vl[2]
                if mt = #51 and ml = 3 then
                    order += 1
                    evs = append(evs, {tick, order, #FF, d[q]*65536 + d[q+1]*256 + d[q+2], 0})
                elsif mt = #2F then
                    q += ml
                    exit
                end if
                q += ml
            elsif st = #F0 or st = #F7 then
                vl = varlen(d, q)
                q = vl[2] + vl[1]
            elsif st >= #80 then
                if q + 1 > tend then exit end if
                running = st
                integer hi = and_bits(st, #F0)
                integer a = d[q], b = 0
                if hi = #C0 or hi = #D0 then
                    q += 1
                else
                    b = d[q+1]
                    q += 2
                end if
                order += 1
                evs = append(evs, {tick, order, st, a, b})
            else
                exit
            end if
        end while
        p = tend
    end for
    evs = sort(evs)
    -- ticks -> seconds through the tempo map
    sequence out = {}
    atom secs = 0, uspq = 500000
    integer lasttick = 0
    for i = 1 to length(evs) do
        secs += (evs[i][1] - lasttick)*uspq/1000000/division
        lasttick = evs[i][1]
        if evs[i][3] = #FF then
            uspq = evs[i][4]
        else
            out = append(out, {secs, evs[i][3], evs[i][4], evs[i][5]})
        end if
    end for
    return out
end function

-- MIDI channel 10 is percussion, like MUS channel 15
function midi_ch(integer c)
    if c = 9 then return 16 end if
    if c = 15 then return 10 end if
    return c + 1
end function

procedure midi_event(sequence e)
    integer st = e[2], a = e[3], b = e[4]
    integer hi = and_bits(st, #F0), ch = midi_ch(and_bits(st, 15))
    switch hi do
        case #80 then note_off(ch, a)
        case #90 then
            if b = 0 then note_off(ch, a) else note_on(ch, a, b) end if
        case #B0 then
            if a = 7 then
                ch_vol[ch] = b
                for v = 1 to NV do
                    if voices[v][V_ACT] and voices[v][V_CH] = ch then set_volume(v) end if
                end for
            elsif a = 120 or a = 123 then
                all_off(ch, a = 120)
            elsif a = 121 then
                ch_vol[ch] = 127  ch_bend[ch] = 0
            end if
        case #C0 then ch_instr[ch] = a
        case #E0 then
            ch_bend[ch] = floor((a + b*128 - 8192)/128)
            for v = 1 to NV do
                if voices[v][V_ACT] and voices[v][V_CH] = ch then retune(v) end if
            end for
    end switch
end procedure

procedure midi_tick()
    midi_time += 1/140
    while midi_pos <= length(midi_events) and midi_events[midi_pos][1] <= midi_time do
        midi_event(midi_events[midi_pos])
        midi_pos += 1
    end while
    if midi_pos > length(midi_events) then
        all_off(0, 0)
        if song_loop and length(midi_events) then
            midi_pos = 1
            midi_time = 0
        else
            song_playing = 0
        end if
    end if
end procedure

global procedure music_play(sequence name, integer looping)
    music_stop()
    if not music_available then return end if
    integer l = lump_find(name)
    if l = 0 then return end if
    sequence d = lump_data(l)
    song_midi = 0
    if length(d) > 14 and equal(d[1..4], "MThd") then
        midi_events = parse_midi(d)
        if length(midi_events) = 0 then return end if
        song_midi = 1
        midi_pos = 1
        midi_time = 0
        song_loop = looping
        song_playing = 1
        tick_acc = 0
        for c = 1 to 16 do
            ch_instr[c] = 0  ch_vol[c] = 100  ch_bend[c] = 0  ch_lastvel[c] = 100
        end for
        return
    end if
    if length(d) < 16 or not equal(d[1..4], {'M','U','S',#1A}) then return end if
    song = d
    song_start = rd16(d, 6)
    song_pos = song_start
    song_delay = 0
    song_loop = looping
    song_playing = 1
    tick_acc = 0
    for c = 1 to 16 do
        ch_instr[c] = 0  ch_vol[c] = 127  ch_bend[c] = 0  ch_lastvel[c] = 100
    end for
end procedure

function sbyte()
    integer b = 0
    if song_pos < length(song) then b = song[song_pos + 1] end if
    song_pos += 1
    return b
end function

procedure mus_tick()
    if not song_playing then return end if
    if song_midi then
        midi_tick()
        return
    end if
    integer guard = 0
    while song_delay = 0 and song_playing and guard < 500 do
        guard += 1
        integer ev = sbyte()
        integer last = and_bits(ev, #80), typ = and_bits(floor(ev/16), 7), ch = and_bits(ev, 15) + 1
        switch typ do
            case 0 then
                note_off(ch, and_bits(sbyte(), 127))
            case 1 then
                integer nb = sbyte()
                if and_bits(nb, #80) then ch_lastvel[ch] = and_bits(sbyte(), 127) end if
                note_on(ch, and_bits(nb, 127), ch_lastvel[ch])
            case 2 then
                ch_bend[ch] = floor(sbyte()/2) - 64
                for v = 1 to NV do
                    if voices[v][V_ACT] and voices[v][V_CH] = ch then retune(v) end if
                end for
            case 3 then
                integer c = sbyte()
                if c = 10 or c = 11 then all_off(ch, c = 10) end if
                if c = 14 then ch_vol[ch] = 127  ch_bend[ch] = 0 end if
            case 4 then
                integer c = sbyte(), val = and_bits(sbyte(), 127)
                if c = 0 then
                    ch_instr[ch] = val
                elsif c = 3 then
                    ch_vol[ch] = val
                    for v = 1 to NV do
                        if voices[v][V_ACT] and voices[v][V_CH] = ch then set_volume(v) end if
                    end for
                end if
            case 5 then
                -- end of measure
            case 6 then
                if song_loop then
                    song_pos = song_start
                    all_off(0, 0)
                else
                    song_playing = 0
                    all_off(0, 0)
                end if
                last = 0
            case else
                sbyte()
        end switch
        if last then
            integer dl = 0, b
            while 1 do
                b = sbyte()
                dl = dl*128 + and_bits(b, 127)
                if not and_bits(b, #80) or song_pos >= length(song) then exit end if
            end while
            song_delay = dl
        end if
        if song_pos >= length(song) and song_playing then
            if song_loop then song_pos = song_start else song_playing = 0 end if
        end if
    end while
    if song_delay > 0 then song_delay -= 1 end if
end procedure

------------------------------------------------------------------ synthesis
procedure env_step(integer v, integer base)
    integer st = voices[v][base + O_ST]
    atom att = voices[v][base + O_ATT]
    if st = ST_ATTACK then
        att = att*voices[v][base + O_AF]
        if att < 1 then
            att = 0
            st = ST_DECAY
        end if
    elsif st = ST_DECAY then
        att += voices[v][base + O_DD]
        if att >= voices[v][base + O_SL] then
            att = voices[v][base + O_SL]
            if voices[v][base + O_EGT] then st = ST_SUSTAIN else st = ST_RELEASE end if
        end if
    elsif st = ST_RELEASE then
        att += voices[v][base + O_RD]
        if att >= 511 then
            att = 511
            st = ST_OFF
        end if
    end if
    voices[v][base + O_ATT] = att
    voices[v][base + O_ST] = st
end procedure

function op_gain(integer v, integer base)
    integer t = floor(voices[v][base + O_ATT]) + voices[v][base + O_TL]
    if t > 511 then t = 511 end if
    return gaintab[t + 1]
end function

-- synthesize n samples (n <= BS) for all voices into out[from..from+n-1]
function synth_block(sequence out, integer from, integer n)
    for v = 1 to NV do
        if voices[v][V_ACT] = 0 then continue end if
        env_step(v, OP0)
        env_step(v, OP0 + OPN)
        if voices[v][OP0 + OPN + O_ST] = ST_OFF and (voices[v][V_CONN] = 0 or voices[v][OP0 + O_ST] = ST_OFF) then
            voices[v][V_ACT] = 0
            continue
        end if
        integer gm = op_gain(v, OP0), gc = op_gain(v, OP0 + OPN)
        integer mph = voices[v][OP0 + O_PH], minc = voices[v][OP0 + O_INC]
        integer cph = voices[v][OP0 + OPN + O_PH], cinc = voices[v][OP0 + OPN + O_INC]
        sequence mw = wavetab[voices[v][OP0 + O_WAVE]], cw = wavetab[voices[v][OP0 + OPN + O_WAVE]]
        integer fbs = voices[v][V_FBS], conn = voices[v][V_CONN]
        integer o1 = voices[v][V_O1], o2 = voices[v][V_O2]
        integer k = from
        for s = 1 to n do
            integer fbm = 0
            if fbs then fbm = floor((o1 + o2)/fbs) end if
            mph = and_bits(mph + minc, PHMASK)
            integer mo = floor(mw[and_bits(floor(mph/65536) + fbm, 1023) + 1]*gm/4096)
            o2 = o1
            o1 = mo
            cph = and_bits(cph + cinc, PHMASK)
            if conn then
                out[k] += floor(cw[floor(cph/65536) + 1]*gc/4096) + mo
            else
                out[k] += floor(cw[and_bits(floor(cph/65536) + mo, 1023) + 1]*gc/4096)
            end if
            k += 1
        end for
        voices[v][OP0 + O_PH] = mph
        voices[v][OP0 + OPN + O_PH] = cph
        voices[v][V_O1] = o1
        voices[v][V_O2] = o2
    end for
    return out
end function

-- render n samples at MUSRATE, advancing the score at 140 ticks per second
global function music_render(integer n)
    sequence out = repeat(0, n)
    if music_paused then return out end if
    if not song_playing then
        -- let released notes ring out
        integer any = 0
        for v = 1 to NV do if voices[v][V_ACT] then any = 1 exit end if end for
        if not any then return out end if
    end if
    integer pos = 1
    while pos <= n do
        if tick_acc <= 0 then
            mus_tick()
            tick_acc += MUSRATE/140
        end if
        integer chunk = floor(tick_acc + 0.999)
        if chunk > BS then chunk = BS end if
        if chunk > n - pos + 1 then chunk = n - pos + 1 end if
        if chunk < 1 then chunk = 1 end if
        out = synth_block(out, pos, chunk)
        pos += chunk
        tick_acc -= chunk
    end while
    return out
end function
