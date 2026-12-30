-- defs.e : thing, monster, missile, item and weapon tables (after Doom's info.c)

global constant MO_TYPE=1, MO_X=2, MO_Y=3, MO_Z=4, MO_ANG=5, MO_CLASS=6, MO_SPR=7, MO_FRAME=8,
    MO_TICS=9, MO_STATE=10, MO_HP=11, MO_SOLID=12, MO_RADIUS=13, MO_HEIGHT=14, MO_MOMX=15,
    MO_MOMY=16, MO_MOMZ=17, MO_DEF=18, MO_FLAGS=19, MO_BRIGHT=20, MO_SEQ=21, MO_SIDX=22,
    MO_REMOVED=23, MO_MOVEDIR=24, MO_MOVECOUNT=25, MO_TARGET=26, MO_REACT=27, MO_SOURCE=28,
    MO_DAMAGE=29, MO_FUZZ=30, MO_HANG=31, MO_SEC=32, MO_ITEM=33, MO_COUNTKILL=34, MO_EXTRA=35,
    MO_FLOORZ=36, MO_CEILZ=37, MO_DROPPED=38, MO_ROTATES=39, MO_MORPH=40
global constant MO_N = 40

global constant C_DECOR=1, C_ITEM=2, C_MONSTER=3, C_MISSILE=4, C_FX=5, C_BARREL=6
global constant S_SPAWN=1, S_CHASE=2, S_ATTACK=3, S_PAIN=4, S_DIE=5, S_FLY=7, S_EXPLODE=8, S_IDLE=9
global constant X_JUSTATTACKED=1, X_JUSTHIT=2, X_SKULLFLY=4, X_AMBUSH=8

-- frame actions
global constant AC_NONE=0, AC_LOOK=1, AC_CHASE=2, AC_FACE=3, AC_POSATK=4, AC_SPOSATK=5,
    AC_TROOPATK=6, AC_SARGATK=7, AC_BRUISATK=8, AC_HEADATK=9, AC_SKULLATK=10, AC_PAIN=11,
    AC_SCREAM=12, AC_FALL=13, AC_EXPLODE=14, AC_REMOVE=15, AC_BARRELSND=16,
    AC_HOOF=17, AC_METAL=18, AC_BSPWLK=19, AC_CYBERATK=20, AC_SPIDREFIRE=21, AC_BOSSDEATH=22,
    AC_CPOSATK=23, AC_CPOSREFIRE=24, AC_SKELWHOOSH=25, AC_SKELFIST=26, AC_SKELMISSILE=27,
    AC_FATRAISE=28, AC_FATATK1=29, AC_FATATK2=30, AC_FATATK3=31, AC_BSPIATK=32, AC_PAINATK=33,
    AC_PAINDIE=34, AC_VILECHASE=35, AC_VILESTART=36, AC_VILETARGET=37, AC_VILEATK=38, AC_KEENDIE=39,
    AC_BRAINPAIN=40, AC_BRAINSCREAM=41, AC_BRAINDIE=42, AC_BRAINAWAKE=43, AC_BRAINSPIT=44,
    AC_FIRESTART=45, AC_FIRECRACKLE=46, AC_BRAINEXPLODE=47,
    -- Heretic
    AC_IMPMEATK=48, AC_IMPMSATK=49, AC_IMPMSATK2=50, AC_IMPFALL=51, AC_MUMMYATK=52, AC_MUMMYATK2=53,
    AC_MUMMYSOUL=54, AC_CLINKATK=55, AC_KNIGHTATK=56, AC_WIZATK3=57, AC_BEASTATK=58, AC_SNAKEATK=59,
    AC_SNAKEATK2=60, AC_LICHATK=61, AC_MINOATK1=62, AC_MINODECIDE=63, AC_MINOATK2=64, AC_SRCR1ATK=65,
    AC_SORRISE=66, AC_SOR2ATK=67, AC_HBOSSDEATH=68, AC_PODPAIN=69, AC_WIZFADE=70, AC_SOR2TELE=71,
    AC_CHICATK=72, AC_VOLCANO=73, AC_CHICREVERT=74, AC_TIMEBOMB=75

-- which game the tables describe (set by use_heretic_defs)
global integer heretic = 0

function F(integer fr, integer tics, integer act)
    return {fr, tics, act, 0}
end function

function B(integer fr, integer tics, integer act)
    return {fr, tics, act, 1}
end function

function walk(sequence frames, integer tics)
    sequence s = {}
    for i = 1 to length(frames) do
        s = append(s, F(frames[i], tics, AC_CHASE))
        s = append(s, F(frames[i], tics, AC_CHASE))
    end for
    return s
end function

function loopseq(sequence frames, integer tics, integer bright)
    sequence s = {}
    for i = 1 to length(frames) do s = append(s, {frames[i], tics, 0, bright}) end for
    return s
end function

------------------------------------------------------------------- monsters
global constant MD_TYPE=1, MD_SPR=2, MD_HP=3, MD_SPEED=4, MD_RADIUS=5, MD_HEIGHT=6, MD_PAINCH=7,
    MD_SPAWN=8, MD_CHASE=9, MD_ATTACK=10, MD_PAINSEQ=11, MD_DEATH=12, MD_SEE=13, MD_ACT=14,
    MD_ATKSND=15, MD_PAINSND=16, MD_DEATHSND=17, MD_DROP=18, MD_MELEE=19, MD_MISSILE=20,
    MD_FLOAT=21, MD_FUZZ=22, MD_MASS=23, MD_MELEESEQ=24, MD_RAISE=25, MD_FLAGS=26, MD_REFIRE=27
-- MD_FLAGS bits
global constant MF_BOSS=1, MF_NOSPLASH=2, MF_CEILING=4, MF_NOCOUNT=8, MF_INVISIBLE=16, MF_NOMOVE=32

-- older entries list 23 fields; pad with: no separate melee sequence, raisable, no flags, refire index 0
function pad_monsters(sequence ms)
    for i = 1 to length(ms) do
        sequence m = ms[i]
        if length(m) < 24 then m = append(m, {}) end if
        if length(m) < 25 then m = append(m, 1) end if
        if length(m) < 26 then m = append(m, 0) end if
        if length(m) < 27 then m = append(m, 0) end if
        ms[i] = m
    end for
    return ms
end function

-- a corpse being raised by an Arch-vile plays its death backwards
global function raise_seq(sequence death)
    sequence r = {}
    for i = length(death) to 1 by -1 do r = append(r, {death[i][1], 5, 0, 0}) end for
    return r
end function

function walkx(sequence frames, integer tics, sequence acts)
    -- like walk() but with per-step actions (footsteps)
    sequence s = {}
    for i = 1 to length(frames) do
        s = append(s, F(frames[i], tics, acts[i*2-1]))
        s = append(s, F(frames[i], tics, acts[i*2]))
    end for
    return s
end function

global sequence MONSTERS = pad_monsters({
  {3004, "POSS", 20, 8, 20, 56, 200,
    {F('A',10,AC_LOOK), F('B',10,AC_LOOK)}, walk("ABCD", 4),
    {F('E',10,AC_FACE), B('F',8,AC_POSATK), F('E',8,0)},
    {F('G',3,0), F('G',3,AC_PAIN)},
    {F('H',5,0), F('I',5,AC_SCREAM), F('J',5,AC_FALL), F('K',5,0), F('L',-1,0)},
    {"posit1","posit2","posit3"}, "posact", "", "popain", {"podth1","podth2","podth3"}, 2007, 0, 1, 0, 0, 100},
  {9, "SPOS", 30, 8, 20, 56, 170,
    {F('A',10,AC_LOOK), F('B',10,AC_LOOK)}, walk("ABCD", 3),
    {F('E',10,AC_FACE), B('F',10,AC_SPOSATK), F('E',10,0)},
    {F('G',3,0), F('G',3,AC_PAIN)},
    {F('H',5,0), F('I',5,AC_SCREAM), F('J',5,AC_FALL), F('K',5,0), F('L',-1,0)},
    {"posit1","posit2","posit3"}, "posact", "", "popain", {"podth1","podth2","podth3"}, 2001, 0, 1, 0, 0, 100},
  {3001, "TROO", 60, 8, 20, 56, 200,
    {F('A',10,AC_LOOK), F('B',10,AC_LOOK)}, walk("ABCD", 3),
    {F('E',8,AC_FACE), F('F',8,AC_FACE), F('G',6,AC_TROOPATK)},
    {F('H',2,0), F('H',2,AC_PAIN)},
    {F('I',8,0), F('J',8,AC_SCREAM), F('K',6,0), F('L',6,AC_FALL), F('M',-1,0)},
    {"bgsit1","bgsit2"}, "bgact", "", "popain", {"bgdth1","bgdth2"}, 0, 1, 1, 0, 0, 100},
  {3002, "SARG", 150, 10, 30, 56, 180,
    {F('A',10,AC_LOOK), F('B',10,AC_LOOK)}, walk("ABCD", 2),
    {F('E',8,AC_FACE), F('F',8,AC_FACE), F('G',8,AC_SARGATK)},
    {F('H',2,0), F('H',2,AC_PAIN)},
    {F('I',8,0), F('J',8,AC_SCREAM), F('K',4,0), F('L',4,AC_FALL), F('M',4,0), F('N',-1,0)},
    {"sgtsit"}, "dmact", "sgtatk", "dmpain", {"sgtdth"}, 0, 1, 0, 0, 0, 400},
  {58, "SARG", 150, 10, 30, 56, 180,
    {F('A',10,AC_LOOK), F('B',10,AC_LOOK)}, walk("ABCD", 2),
    {F('E',8,AC_FACE), F('F',8,AC_FACE), F('G',8,AC_SARGATK)},
    {F('H',2,0), F('H',2,AC_PAIN)},
    {F('I',8,0), F('J',8,AC_SCREAM), F('K',4,0), F('L',4,AC_FALL), F('M',4,0), F('N',-1,0)},
    {"sgtsit"}, "dmact", "sgtatk", "dmpain", {"sgtdth"}, 0, 1, 0, 0, 1, 400},
  {3003, "BOSS", 1000, 8, 24, 64, 50,
    {F('A',10,AC_LOOK), F('B',10,AC_LOOK)}, walk("ABCD", 3),
    {F('E',8,AC_FACE), F('F',8,AC_FACE), F('G',8,AC_BRUISATK)},
    {F('H',2,0), F('H',2,AC_PAIN)},
    {F('I',8,0), F('J',8,AC_SCREAM), F('K',8,0), F('L',8,AC_FALL), F('M',8,0), F('N',8,0), F('O',-1,AC_BOSSDEATH)},
    {"brssit"}, "dmact", "", "dmpain", {"brsdth"}, 0, 1, 1, 0, 0, 1000},
  {3006, "SKUL", 100, 8, 16, 56, 256,
    {B('A',10,AC_LOOK), B('B',10,AC_LOOK)}, {B('A',6,AC_CHASE), B('B',6,AC_CHASE)},
    {B('C',10,AC_FACE), B('D',4,AC_SKULLATK), B('C',4,0), B('D',4,0), B('C',4,0), B('D',4,0), B('C',4,0), B('D',4,0)},
    {B('E',3,0), B('E',3,AC_PAIN)},
    {B('F',6,0), B('G',6,AC_SCREAM), B('H',6,0), B('I',6,AC_FALL), F('J',6,0), F('K',6,AC_REMOVE)},
    {}, "dmact", "sklatk", "dmpain", {"firxpl"}, 0, 0, 1, 1, 0, 50},
  {3005, "HEAD", 400, 8, 31, 56, 128,
    {F('A',10,AC_LOOK)}, {F('A',3,AC_CHASE)},
    {F('B',5,AC_FACE), F('C',5,AC_FACE), B('D',5,AC_HEADATK)},
    {F('E',3,0), F('E',3,AC_PAIN), F('F',6,0)},
    {F('G',8,0), F('H',8,AC_SCREAM), F('I',8,0), F('J',8,0), F('K',8,AC_FALL), F('L',-1,0)},
    {"cacsit"}, "dmact", "", "dmpain", {"cacdth"}, 0, 1, 1, 1, 0, 400},
  -- Cyberdemon
  {16, "CYBR", 4000, 16, 40, 110, 20,
    {F('A',10,AC_LOOK), F('B',10,AC_LOOK)},
    walkx("ABCD", 3, {AC_HOOF, AC_CHASE, AC_CHASE, AC_CHASE, AC_CHASE, AC_CHASE, AC_METAL, AC_CHASE}),
    {F('E',6,AC_FACE), F('F',12,AC_CYBERATK), F('E',12,AC_FACE), F('F',12,AC_CYBERATK), F('E',12,AC_FACE), F('F',12,AC_CYBERATK)},
    {F('G',10,AC_PAIN)},
    {F('H',10,0), F('I',10,AC_SCREAM), F('J',10,0), F('K',10,0), F('L',10,0), F('M',10,AC_FALL), F('N',10,0), F('O',10,0), F('P',30,0), F('P',-1,AC_BOSSDEATH)},
    {"cybsit"}, "dmact", "", "dmpain", {"cybdth"}, 0, 0, 1, 0, 0, 1000, {}, 0, MF_BOSS + MF_NOSPLASH, 0},
  -- Spider Mastermind
  {7, "SPID", 3000, 12, 128, 100, 40,
    {F('A',10,AC_LOOK), F('B',10,AC_LOOK)},
    walkx("ABCDEF", 3, {AC_METAL, AC_CHASE, AC_CHASE, AC_CHASE, AC_METAL, AC_CHASE, AC_CHASE, AC_CHASE, AC_METAL, AC_CHASE, AC_CHASE, AC_CHASE}),
    {B('A',20,AC_FACE), B('G',4,AC_SPOSATK), B('H',4,AC_SPOSATK), B('H',1,AC_SPIDREFIRE)},
    {F('I',3,0), F('I',3,AC_PAIN)},
    {F('J',20,AC_SCREAM), F('K',10,AC_FALL), F('L',10,0), F('M',10,0), F('N',10,0), F('O',10,0), F('P',10,0), F('Q',10,0), F('R',10,0), F('S',30,0), F('S',-1,AC_BOSSDEATH)},
    {"spisit"}, "dmact", "", "dmpain", {"spidth"}, 0, 0, 1, 0, 0, 1000, {}, 0, MF_BOSS + MF_NOSPLASH, 2},
  -- Doom II: chaingunner
  {65, "CPOS", 70, 8, 20, 56, 170,
    {F('A',10,AC_LOOK), F('B',10,AC_LOOK)}, walk("ABCD", 3),
    {F('E',10,AC_FACE), B('E',4,AC_CPOSATK), B('F',4,AC_CPOSATK), F('F',1,AC_CPOSREFIRE)},
    {F('G',3,0), F('G',3,AC_PAIN)},
    {F('H',5,0), F('I',5,AC_SCREAM), F('J',5,AC_FALL), F('K',5,0), F('L',5,0), F('M',5,0), F('N',-1,0)},
    {"posit2", "posit3"}, "posact", "", "popain", {"podth2"}, 2002, 0, 1, 0, 0, 100, {}, 1, 0, 2},
  -- Wolfenstein SS
  {84, "SSWV", 50, 8, 20, 56, 170,
    {F('A',10,AC_LOOK), F('B',10,AC_LOOK)}, walk("ABCD", 3),
    {F('E',10,AC_FACE), F('F',10,AC_FACE), B('G',4,AC_CPOSATK), F('F',6,AC_FACE), B('G',4,AC_CPOSATK), F('F',1,AC_CPOSREFIRE)},
    {F('H',3,0), F('H',3,AC_PAIN)},
    {F('I',5,0), F('J',5,AC_SCREAM), F('K',5,AC_FALL), F('L',5,0), F('M',-1,0)},
    {"sssit"}, "posact", "", "popain", {"ssdth"}, 2007, 0, 1, 0, 0, 100, {}, 1, 0, 2},
  -- Hell Knight
  {69, "BOS2", 500, 8, 24, 64, 50,
    {F('A',10,AC_LOOK), F('B',10,AC_LOOK)}, walk("ABCD", 3),
    {F('E',8,AC_FACE), F('F',8,AC_FACE), F('G',8,AC_BRUISATK)},
    {F('H',2,0), F('H',2,AC_PAIN)},
    {F('I',8,0), F('J',8,AC_SCREAM), F('K',8,0), F('L',8,AC_FALL), F('M',8,0), F('N',8,0), F('O',-1,0)},
    {"kntsit"}, "dmact", "", "dmpain", {"kntdth"}, 0, 1, 1, 0, 0, 1000, {}, 1, 0, 0},
  -- Revenant
  {66, "SKEL", 300, 10, 20, 56, 100,
    {F('A',10,AC_LOOK), F('B',10,AC_LOOK)}, walk("ABCDEF", 2),
    {B('J',0,AC_FACE), B('J',10,AC_FACE), F('K',10,AC_SKELMISSILE), F('K',10,AC_FACE)},
    {F('L',5,0), F('L',5,AC_PAIN)},
    {F('L',7,0), F('M',7,0), F('N',7,AC_SCREAM), F('O',7,AC_FALL), F('P',7,0), F('Q',-1,0)},
    {"skesit"}, "skeact", "", "popain", {"skedth"}, 0, 1, 1, 0, 0, 500,
    {F('G',0,AC_FACE), F('G',6,AC_FACE), F('H',6,AC_SKELWHOOSH), F('I',6,AC_SKELFIST)}, 1, 0, 0},
  -- Mancubus
  {67, "FATT", 600, 8, 48, 64, 80,
    {F('A',15,AC_LOOK), F('B',15,AC_LOOK)}, walk("ABCDEF", 4),
    {F('G',20,AC_FATRAISE), B('H',10,AC_FATATK1), F('I',5,AC_FACE), F('G',5,AC_FACE), B('H',10,AC_FATATK2),
     F('I',5,AC_FACE), F('G',5,AC_FACE), B('H',10,AC_FATATK3), F('I',5,AC_FACE), F('G',5,AC_FACE)},
    {F('J',3,0), F('J',3,AC_PAIN)},
    {F('K',6,0), F('L',6,AC_SCREAM), F('M',6,AC_FALL), F('N',6,0), F('O',6,0), F('P',6,0), F('Q',6,0), F('R',6,0), F('S',6,0), F('T',-1,AC_BOSSDEATH)},
    {"mansit"}, "posact", "", "mnpain", {"mandth"}, 0, 0, 1, 0, 0, 1000, {}, 1, 0, 0},
  -- Arachnotron
  {68, "BSPI", 500, 12, 64, 64, 128,
    {F('A',10,AC_LOOK), F('B',10,AC_LOOK)},
    walkx("ABCDEF", 3, {AC_BSPWLK, AC_CHASE, AC_CHASE, AC_CHASE, AC_CHASE, AC_CHASE, AC_BSPWLK, AC_CHASE, AC_CHASE, AC_CHASE, AC_CHASE, AC_CHASE}),
    {B('A',20,AC_FACE), B('G',4,AC_BSPIATK), B('H',4,0), B('H',1,AC_SPIDREFIRE)},
    {F('I',3,0), F('I',3,AC_PAIN)},
    {F('J',20,AC_SCREAM), F('K',7,AC_FALL), F('L',7,0), F('M',7,0), F('N',7,0), F('O',7,0), F('P',-1,AC_BOSSDEATH)},
    {"bspsit"}, "bspact", "", "dmpain", {"bspdth"}, 0, 0, 1, 0, 0, 600, {}, 1, 0, 2},
  -- Pain Elemental
  {71, "PAIN", 400, 8, 31, 56, 128,
    {F('A',10,AC_LOOK)}, walk("ABC", 3),
    {F('D',5,AC_FACE), F('E',5,AC_FACE), B('F',5,AC_FACE), B('F',0,AC_PAINATK)},
    {F('G',6,0), F('G',6,AC_PAIN)},
    {B('H',8,0), B('I',8,AC_SCREAM), B('J',8,0), B('K',8,0), B('L',8,AC_PAINDIE), B('M',8,AC_REMOVE)},
    {"pesit"}, "dmact", "", "pepain", {"pedth"}, 0, 0, 1, 1, 0, 400, {}, 0, 0, 0},
  -- Arch-vile
  {64, "VILE", 700, 15, 20, 56, 10,
    {F('A',10,AC_LOOK), F('B',10,AC_LOOK)},
    walkx("ABCDEF", 2, repeat(AC_VILECHASE, 12)),
    {B('G',0,AC_VILESTART), B('G',10,AC_FACE), B('H',8,AC_VILETARGET), B('I',8,AC_FACE), B('J',8,AC_FACE),
     B('K',8,AC_FACE), B('L',8,AC_FACE), B('M',8,AC_FACE), B('N',8,AC_FACE), B('O',8,AC_VILEATK), B('P',20,0)},
    {F('Q',5,0), F('Q',5,AC_PAIN)},
    {F('Q',7,0), F('R',7,AC_SCREAM), F('S',7,AC_FALL), F('T',7,0), F('U',7,0), F('V',7,0), F('W',7,0), F('X',7,0), F('Y',7,0), F('Z',-1,0)},
    {"vilsit"}, "vilact", "", "vipain", {"vildth"}, 0, 0, 1, 0, 0, 500, {}, 0, 0, 0},
  -- Commander Keen (hangs from the ceiling)
  {72, "KEEN", 100, 0, 16, 72, 256,
    {F('A',-1,0)}, {F('A',-1,0)}, {F('A',-1,0)},
    {F('M',4,0), F('M',8,AC_PAIN)},
    {F('A',6,0), F('B',6,0), F('C',6,AC_SCREAM), F('D',6,0), F('E',6,0), F('F',6,0), F('G',6,0), F('H',6,0), F('I',6,0), F('J',6,0), F('K',6,AC_KEENDIE), F('L',-1,0)},
    {}, "", "", "keenpn", {"keendt"}, 0, 0, 0, 0, 0, 10000000, {}, 0, MF_CEILING + MF_NOMOVE, 0},
  -- Icon of Sin: the brain, the spawn shooter (invisible)
  {88, "BBRN", 250, 0, 16, 16, 255,
    {F('A',-1,0)}, {F('A',-1,0)}, {F('A',-1,0)},
    {F('B',36,AC_BRAINPAIN)},
    {F('A',100,AC_BRAINSCREAM), F('A',10,0), F('A',10,0), F('A',-1,AC_BRAINDIE)},
    {}, "", "", "", {}, 0, 0, 0, 0, 0, 10000000, {}, 0, MF_BOSS + MF_NOCOUNT + MF_NOMOVE, 0},
  {89, "SSWV", 1, 0, 20, 32, 0,
    {F('A',10,AC_LOOK)}, {F('A',181,AC_BRAINAWAKE), F('A',150,AC_BRAINSPIT)}, {F('A',-1,0)},
    {F('A',-1,0)}, {F('A',-1,0)},
    {}, "", "", "", {}, 0, 0, 0, 0, 0, 10000000, {}, 0, MF_NOCOUNT + MF_INVISIBLE + MF_NOMOVE, 0}
})

------------------------------------------------------------------- missiles
global constant MS_SPR=1, MS_FLY=2, MS_EXPL=3, MS_SPEED=4, MS_DMG=5, MS_RADIUS=6, MS_FIRESND=7,
    MS_HITSND=8, MS_EXPLSPR=9
global constant MSL_IMP=1, MSL_CACO=2, MSL_BARON=3, MSL_ROCKET=4, MSL_PLASMA=5, MSL_BFG=6, MSL_FATSHOT=7,
    MSL_ARACH=8, MSL_TRACER=9, MSL_CUBE=10
global sequence MISSILES = {
    {"BAL1", loopseq("AB", 4, 1), loopseq("CDE", 6, 1), 10, 3, 6, "firsht", "firxpl", "BAL1"},
    {"BAL2", loopseq("AB", 4, 1), loopseq("CDE", 6, 1), 10, 5, 6, "firsht", "firxpl", "BAL2"},
    {"BAL7", loopseq("AB", 4, 1), loopseq("CDE", 6, 1), 15, 8, 6, "firsht", "firxpl", "BAL7"},
    {"MISL", {B('A',1,0)}, {B('B',8,AC_EXPLODE), B('C',6,0), B('D',4,0)}, 20, 20, 11, "rlaunc", "barexp", "MISL"},
    {"PLSS", loopseq("AB", 6, 1), loopseq("ABCDE", 4, 1), 25, 5, 13, "plasma", "firxpl", "PLSE"},
    {"BFS1", loopseq("AB", 4, 1), {B('A',8,0), B('B',8,0), B('C',8,AC_EXPLODE), B('D',8,0), B('E',8,0), B('F',8,0)}, 25, 100, 13, "bfg", "rxplod", "BFE1"},
    {"MANF", loopseq("AB", 4, 1), {B('B',8,0), B('C',6,0), B('D',4,0)}, 20, 8, 6, "firsht", "firxpl", "MISL"},
    {"APLS", loopseq("AB", 5, 1), loopseq("ABCDE", 5, 1), 25, 5, 13, "plasma", "firxpl", "APBX"},
    {"FATB", loopseq("AB", 2, 1), {B('A',8,0), B('B',6,0), B('C',4,0)}, 10, 10, 11, "skeatk", "barexp", "FBXP"},
    {"BOSF", loopseq("ABCD", 3, 1), {F('A',1,0)}, 10, 0, 6, "bospit", "", "BOSF"}
}
global constant SEQ_FIRE = {B('A',2,AC_FIRESTART), B('B',2,0), B('A',2,0), B('B',2,0), B('C',2,AC_FIRECRACKLE), B('B',2,0),
    B('C',2,0), B('B',2,0), B('C',2,0), B('D',2,0), B('C',2,0), B('D',2,0), B('E',2,0), B('D',2,0), B('E',2,0),
    B('D',2,0), B('E',2,AC_FIRECRACKLE), B('F',2,0), B('E',2,0), B('F',2,0), B('G',2,0), B('H',2,0), B('G',2,0),
    B('H',2,0)}
global constant SEQ_SPAWNFIRE = loopseq("ABCDEFGH", 4, 1)
global constant SEQ_BRAINEXPL = {B('B',10,0), B('C',10,0), B('D',10,AC_BRAINEXPLODE)}

------------------------------------------------------------------- effects
global constant SEQ_PUFF = {B('A',4,0), F('B',4,0), F('C',4,0), F('D',4,0)}
global constant SEQ_BLOOD = {F('C',8,0), F('B',8,0), F('A',8,0)}
global constant SEQ_TFOG = loopseq("ABABCDEFGHIJ", 6, 1)
global constant SEQ_BARREL = loopseq("AB", 6, 0)
global constant SEQ_BEXP = {B('A',5,0), B('B',5,AC_BARRELSND), B('C',5,0), B('D',10,AC_EXPLODE), B('E',10,0)}

------------------------------------------------------------------- items
global constant K_HEALTH=1, K_BONUSH=2, K_BONUSA=3, K_ARMOR=4, K_SOUL=5, K_AMMO=6, K_WEAPON=7,
    K_KEY=8, K_BACKPACK=9, K_POWER=10, K_MEGA=11
global constant PW_INVUL=1, PW_STRENGTH=2, PW_INVIS=3, PW_SUIT=4, PW_MAP=5, PW_VISOR=6
-- {type, sprite, frames, tics, bright, kind, a, b, message, countitem}
global sequence ITEMS = {
    {2011, "STIM", "A", 0, 0, K_HEALTH, 10, 0, "Picked up a stimpack.", 0},
    {2012, "MEDI", "A", 0, 0, K_HEALTH, 25, 0, "Picked up a medikit.", 0},
    {2014, "BON1", "ABCDCB", 6, 0, K_BONUSH, 1, 0, "Picked up a health bonus.", 1},
    {2015, "BON2", "ABCDCB", 6, 0, K_BONUSA, 1, 0, "Picked up an armor bonus.", 1},
    {2018, "ARM1", "AB", 7, 2, K_ARMOR, 100, 1, "Picked up the armor.", 0},
    {2019, "ARM2", "AB", 6, 2, K_ARMOR, 200, 2, "Picked up the MegaArmor!", 0},
    {2013, "SOUL", "ABCDCB", 6, 1, K_SOUL, 100, 0, "Supercharge!", 1},
    {2007, "CLIP", "A", 0, 0, K_AMMO, 1, 10, "Picked up a clip.", 0},
    {2048, "AMMO", "A", 0, 0, K_AMMO, 1, 50, "Picked up a box of bullets.", 0},
    {2008, "SHEL", "A", 0, 0, K_AMMO, 2, 4, "Picked up 4 shotgun shells.", 0},
    {2049, "SBOX", "A", 0, 0, K_AMMO, 2, 20, "Picked up a box of shotgun shells.", 0},
    {2010, "ROCK", "A", 0, 0, K_AMMO, 4, 1, "Picked up a rocket.", 0},
    {2046, "BROK", "A", 0, 0, K_AMMO, 4, 5, "Picked up a box of rockets.", 0},
    {2047, "CELL", "A", 0, 0, K_AMMO, 3, 20, "Picked up an energy cell.", 0},
    {17,   "CELP", "A", 0, 0, K_AMMO, 3, 100, "Picked up an energy cell pack.", 0},
    {8,    "BPAK", "A", 0, 0, K_BACKPACK, 0, 0, "Picked up a backpack full of ammo!", 0},
    {2001, "SHOT", "A", 0, 0, K_WEAPON, 3, 8, "You got the shotgun!", 0},
    {2002, "MGUN", "A", 0, 0, K_WEAPON, 4, 20, "You got the chaingun!", 0},
    {2003, "LAUN", "A", 0, 0, K_WEAPON, 5, 2, "You got the rocket launcher!", 0},
    {2004, "PLAS", "A", 0, 0, K_WEAPON, 6, 40, "You got the plasma gun!", 0},
    {2006, "BFUG", "A", 0, 0, K_WEAPON, 7, 40, "You got the BFG9000!  Oh, yes.", 0},
    {2005, "CSAW", "A", 0, 0, K_WEAPON, 8, 0, "A chainsaw!  Find some meat!", 0},
    {82,   "SGN2", "A", 0, 0, K_WEAPON, 9, 8, "You got the super shotgun!", 0},
    {83,   "MEGA", "ABCD", 6, 1, K_MEGA, 200, 0, "MegaSphere!", 1},
    {5,    "BKEY", "AB", 10, 2, K_KEY, 1, 0, "Picked up a blue keycard.", 0},
    {6,    "YKEY", "AB", 10, 2, K_KEY, 2, 0, "Picked up a yellow keycard.", 0},
    {13,   "RKEY", "AB", 10, 2, K_KEY, 3, 0, "Picked up a red keycard.", 0},
    {40,   "BSKU", "AB", 10, 1, K_KEY, 4, 0, "Picked up a blue skull key.", 0},
    {39,   "YSKU", "AB", 10, 1, K_KEY, 5, 0, "Picked up a yellow skull key.", 0},
    {38,   "RSKU", "AB", 10, 1, K_KEY, 6, 0, "Picked up a red skull key.", 0},
    {2022, "PINV", "ABCD", 6, 1, K_POWER, PW_INVUL, 0, "Invulnerability!", 1},
    {2023, "PSTR", "A", 0, 1, K_POWER, PW_STRENGTH, 0, "Berserk!", 1},
    {2024, "PINS", "ABCD", 6, 1, K_POWER, PW_INVIS, 0, "Partial Invisibility", 1},
    {2025, "SUIT", "A", 0, 1, K_POWER, PW_SUIT, 0, "Radiation Shielding Suit", 1},
    {2026, "PMAP", "ABCDCB", 6, 1, K_POWER, PW_MAP, 0, "Computer Area Map", 1},
    {2045, "PVIS", "AB", 6, 1, K_POWER, PW_VISOR, 0, "Light Amplification Visor", 1}
}

------------------------------------------------------------------- decorations
-- {type, sprite, frames, tics, solid, bright, hang_height, radius}
global sequence DECOR = {
    {2028, "COLU", "A", 0, 1, 1, 0, 16},
    {10, "PLAY", "W", 0, 0, 0, 0, 16}, {12, "PLAY", "W", 0, 0, 0, 0, 16}, {15, "PLAY", "N", 0, 0, 0, 0, 16},
    {18, "POSS", "L", 0, 0, 0, 0, 20}, {19, "SPOS", "L", 0, 0, 0, 0, 20}, {20, "TROO", "M", 0, 0, 0, 0, 20},
    {21, "SARG", "N", 0, 0, 0, 0, 20}, {22, "HEAD", "L", 0, 0, 0, 0, 20}, {24, "POL5", "A", 0, 0, 0, 0, 20},
    {25, "POL1", "A", 0, 1, 0, 0, 16}, {26, "POL6", "AB", 6, 1, 0, 0, 16}, {27, "POL4", "A", 0, 1, 0, 0, 16},
    {28, "POL2", "A", 0, 1, 0, 0, 16}, {29, "POL3", "AB", 6, 1, 1, 0, 16},
    {30, "COL1", "A", 0, 1, 0, 0, 16}, {31, "COL2", "A", 0, 1, 0, 0, 16}, {32, "COL3", "A", 0, 1, 0, 0, 16},
    {33, "COL4", "A", 0, 1, 0, 0, 16}, {36, "COL5", "AB", 14, 1, 0, 0, 16}, {37, "COL6", "A", 0, 1, 0, 0, 16},
    {34, "CAND", "A", 0, 0, 1, 0, 20}, {35, "CBRA", "A", 0, 1, 1, 0, 16},
    {41, "CEYE", "ABCB", 6, 1, 1, 0, 16}, {42, "FSKU", "ABC", 6, 1, 1, 0, 16},
    {43, "TRE1", "A", 0, 1, 0, 0, 16}, {47, "SMIT", "A", 0, 1, 0, 0, 16}, {48, "ELEC", "A", 0, 1, 0, 0, 16},
    {54, "TRE2", "A", 0, 1, 0, 0, 32},
    {44, "TBLU", "ABCD", 4, 1, 1, 0, 16}, {45, "TGRN", "ABCD", 4, 1, 1, 0, 16}, {46, "TRED", "ABCD", 4, 1, 1, 0, 16},
    {55, "SMBT", "ABCD", 4, 1, 1, 0, 16}, {56, "SMGT", "ABCD", 4, 1, 1, 0, 16}, {57, "SMRT", "ABCD", 4, 1, 1, 0, 16},
    {70, "FCAN", "ABC", 4, 1, 1, 0, 10},
    {49, "GOR1", "ABCB", 10, 1, 0, 68, 16}, {50, "GOR2", "A", 0, 1, 0, 84, 16}, {51, "GOR3", "A", 0, 1, 0, 84, 16},
    {52, "GOR4", "A", 0, 1, 0, 68, 16}, {53, "GOR5", "A", 0, 1, 0, 52, 16},
    {59, "GOR2", "A", 0, 0, 0, 84, 16}, {60, "GOR4", "A", 0, 0, 0, 68, 16}, {61, "GOR3", "A", 0, 0, 0, 52, 16},
    {62, "GOR5", "A", 0, 0, 0, 52, 16}, {63, "GOR1", "ABCB", 10, 0, 0, 68, 16},
    {73, "HDB1", "A", 0, 1, 0, 88, 16}, {74, "HDB2", "A", 0, 1, 0, 88, 16}, {75, "HDB3", "A", 0, 1, 0, 64, 16},
    {76, "HDB4", "A", 0, 1, 0, 64, 16}, {77, "HDB5", "A", 0, 1, 0, 64, 16}, {78, "HDB6", "A", 0, 1, 0, 64, 16},
    {79, "POB1", "A", 0, 0, 0, 0, 20}, {80, "POB2", "A", 0, 0, 0, 0, 20}, {81, "BRS1", "A", 0, 0, 0, 0, 20},
    {85, "TLMP", "ABCD", 4, 1, 1, 0, 16}, {86, "TLP2", "ABCD", 4, 1, 1, 0, 16}
}

------------------------------------------------------------------- weapons
global constant WA_NONE=0, WA_PISTOL=1, WA_SHOTGUN=2, WA_CGUN1=3, WA_CGUN2=4, WA_PUNCH=5, WA_SAW=6,
    WA_MISSILE=7, WA_GUNFLASH=8, WA_REFIRE=9, WA_PLASMA=10, WA_BFG=11, WA_SSG=12, WA_CHECKRELOAD=13,
    WA_OPENSSG=14, WA_LOADSSG=15, WA_CLOSESSG=16
-- {ready sprite, ready frame, ammo type, ammo per shot, fire seq {spr, frame, tics, action}, flash seq {spr, frame, tics, light}}
global sequence WEAPONS = {
    {"PUNG", 'A', 0, 0, {{"PUNG",'B',4,0},{"PUNG",'C',4,WA_PUNCH},{"PUNG",'D',5,0},{"PUNG",'C',4,0},{"PUNG",'B',5,WA_REFIRE}}, {}},
    {"PISG", 'A', 1, 1, {{"PISG",'A',4,0},{"PISG",'B',6,WA_PISTOL},{"PISG",'C',4,0},{"PISG",'B',5,WA_REFIRE}}, {{"PISF",'A',7,1}}},
    {"SHTG", 'A', 2, 1, {{"SHTG",'A',3,0},{"SHTG",'A',7,WA_SHOTGUN},{"SHTG",'B',5,0},{"SHTG",'C',5,0},{"SHTG",'D',4,0},
                          {"SHTG",'C',5,0},{"SHTG",'B',5,0},{"SHTG",'A',3,0},{"SHTG",'A',7,WA_REFIRE}}, {{"SHTF",'A',4,1},{"SHTF",'B',3,2}}},
    {"CHGG", 'A', 1, 1, {{"CHGG",'A',4,WA_CGUN1},{"CHGG",'B',4,WA_CGUN2},{"CHGG",'B',0,WA_REFIRE}}, {{"CHGF",'A',5,1}}},
    {"MISG", 'A', 4, 1, {{"MISG",'B',8,WA_GUNFLASH},{"MISG",'B',12,WA_MISSILE},{"MISG",'B',0,WA_REFIRE}},
                          {{"MISF",'A',3,1},{"MISF",'B',4,1},{"MISF",'C',4,2},{"MISF",'D',4,2}}},
    {"PLSG", 'A', 3, 1, {{"PLSG",'A',3,WA_PLASMA},{"PLSG",'B',20,WA_REFIRE}}, {{"PLSF",'A',4,1}}},
    {"BFGG", 'A', 3, 40, {{"BFGG",'A',20,0},{"BFGG",'B',10,WA_GUNFLASH},{"BFGG",'B',10,WA_BFG},{"BFGG",'B',20,WA_REFIRE}},
                          {{"BFGF",'A',11,1},{"BFGF",'B',6,2}}},
    {"SAWG", 'C', 0, 0, {{"SAWG",'A',4,WA_SAW},{"SAWG",'B',4,WA_SAW},{"SAWG",'B',0,WA_REFIRE}}, {}},
    {"SHT2", 'A', 2, 2, {{"SHT2",'A',3,0},{"SHT2",'A',7,WA_SSG},{"SHT2",'B',7,0},{"SHT2",'C',7,WA_CHECKRELOAD},
                          {"SHT2",'D',7,WA_OPENSSG},{"SHT2",'E',7,0},{"SHT2",'F',7,WA_LOADSSG},{"SHT2",'G',6,0},
                          {"SHT2",'H',6,WA_CLOSESSG},{"SHT2",'A',5,WA_REFIRE}}, {{"SHT2",'I',4,1},{"SHT2",'J',3,2}}}
}

global constant E1NAMES = {"Hangar","Nuclear Plant","Toxin Refinery","Command Control","Phobos Lab",
    "Central Processing","Computer Station","Phobos Anomaly","Military Base"}
global constant E2NAMES = {"Deimos Anomaly","Containment Area","Refinery","Deimos Lab","Command Center",
    "Halls of the Damned","Spawning Vats","Tower of Babel","Fortress of Mystery"}
global constant E3NAMES = {"Hell Keep","Slough of Despair","Pandemonium","House of Pain","Unholy Cathedral",
    "Mt. Erebus","Limbo","Dis","Warrens"}
global constant E4NAMES = {"Hell Beneath","Perfect Hatred","Sever the Wicked","Unruly Evil","They Will Repent",
    "Against Thee Wickedly","And Hell Followed","Unto the Cruel","Fear"}
global constant PARTIMES = {{30,75,120,90,165,180,180,30,165},{90,90,90,120,90,360,240,30,170},
    {90,45,90,150,90,90,165,30,135},{165,255,135,150,180,390,135,360,180}}

include hdefs.e
