-- hdefs.e : Heretic's things, monsters, missiles, items and weapons (after Heretic's info.c)
-- Included at the end of defs.e; use_heretic_defs() swaps these tables in when a Heretic IWAD is loaded.

function F(integer fr, integer tics, integer act)
    return {fr, tics, act, 0}
end function

function B(integer fr, integer tics, integer act)
    return {fr, tics, act, 1}
end function

-- Heretic walk states call A_Chase on every frame
function chase(sequence frames, integer tics)
    sequence s = {}
    for i = 1 to length(frames) do s = append(s, F(frames[i], tics, AC_CHASE)) end for
    return s
end function

function lseq(sequence frames, integer tics, integer bright)
    sequence s = {}
    for i = 1 to length(frames) do s = append(s, {frames[i], tics, 0, bright}) end for
    return s
end function

-- extra item kind and powers used by Heretic
global constant K_ARTI = 12
global constant PW_TOME = 7, PW_FLIGHT = 8
-- inventory artifacts: {icon lump, name}
global constant ARTIFACTS = {
    {"ARTIPTN2", "QUARTZ FLASK"}, {"ARTISPHL", "MYSTIC URN"}, {"ARTIINVS", "SHADOWSPHERE"},
    {"ARTIINVU", "RING OF INVINCIBILITY"}, {"ARTIPWBK", "TOME OF POWER"}, {"ARTITRCH", "TORCH"},
    {"ARTIFBMB", "TIME BOMB OF THE ANCIENTS"}, {"ARTIEGGC", "MORPH OVUM"}, {"ARTISOAR", "WINGS OF WRATH"},
    {"ARTIATLP", "CHAOS DEVICE"}}
global constant ART_FLASK = 1, ART_URN = 2, ART_SHADOW = 3, ART_RING = 4, ART_TOME = 5, ART_TORCH = 6,
    ART_BOMB = 7, ART_EGG = 8, ART_WINGS = 9, ART_CHAOS = 10

-- missile numbers in the Heretic table (1..10 keep Doom's numbering for shared code)
global constant HM_IMPBALL = 11, HM_MUMMYFX = 12, HM_AXE = 13, HM_REDAXE = 14, HM_WIZFX = 15, HM_BEASTBALL = 16,
    HM_SNAKEA = 17, HM_SNAKEB = 18, HM_LICHICE = 19, HM_LICHFIRE = 20, HM_MINOFX = 21, HM_SRCRFX = 22,
    HM_SOR2FX = 23, HM_BOLT = 24, HM_BOLTSIDE = 25, HM_HORNROD = 26, HM_PHOENIX = 27, HM_MACE = 28,
    HM_EGG = 29, HM_VOLCANO = 30, HM_MINOFLOOR = 31

global constant HSEQ_TFOG = lseq("ABCDEFGHGFEDC", 6, 1)
global constant HSEQ_BLOOD = {F('C', 8, 0), F('B', 8, 0), F('A', 8, 0)}
global constant HSEQ_PUFF_STAFF = lseq("ABCD", 4, 1)       -- PUF3
global constant HSEQ_PUFF_WAND = lseq("ABCDE", 3, 1)       -- PUF2
global constant HSEQ_PUFF_CLAW = lseq("ABCDE", 4, 1)       -- FX17
global constant HSEQ_PUFF_GAUNT = lseq("ABCD", 4, 1)       -- PUF1
global constant HSEQ_POD = {F('A', 10, 0), F('B', 14, 0)}
global constant HSEQ_PODDIE = {F('C', 5, AC_BARRELSND), F('D', 5, 0), B('E', 5, AC_EXPLODE), B('F', 10, 0)}
global constant HSEQ_SOUL = lseq("QRSTUVW", 5, 1)          -- a golem's soul rising
global constant HSEQ_CHICKEN = {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}

-- player is turned into a chicken, monsters too (the Morph Ovum)
constant CHICKEN = {-10, "CHKN", 10, 4, 9, 22, 200,
    HSEQ_CHICKEN, {F('A', 3, AC_CHASE), F('B', 3, AC_CHASE)},
    {F('A', 8, AC_FACE), F('C', 10, AC_CHICATK)},
    {F('D', 5, 0), F('C', 5, AC_PAIN)},
    {F('E', 6, AC_SCREAM), F('F', 6, 0), F('G', 6, 0), F('H', 6, AC_FALL), F('I', 6, 0), F('J', 6, 0), F('K', 6, 0), F('L', -1, 0)},
    {"chicpai"}, "chicact", "chicatk", "chicpai", {"chicdth"}, 0, 1, 0, 0, 0, 40,
    {F('A', 8, AC_FACE), F('C', 10, AC_CHICATK)}, 0, 8, 0}

global constant HMONSTERS = {
  -- Gargoyle: flies, claws, or dives at you
  {66, "IMPX", 40, 10, 16, 36, 200,
    {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}, chase("ABCB", 3),
    {F('A', 10, AC_FACE), F('B', 6, AC_IMPMSATK), F('C', 6, 0), F('B', 6, 0), F('A', 6, 0), F('B', 6, 0)},
    {F('G', 3, 0), F('G', 3, AC_PAIN)},
    {F('G', 4, AC_SCREAM), F('H', 5, AC_IMPFALL), F('I', 7, 0), F('J', 7, 0), F('K', 7, AC_FALL), F('L', -1, 0)},
    {"impsit"}, "impsit", "impat1", "imppai", {"impdth"}, 0, 1, 1, 1, 0, 50,
    {F('D', 6, AC_FACE), F('E', 6, AC_FACE), F('F', 6, AC_IMPMEATK)}, 1, 0, 0},
  -- Gargoyle leader: throws fireballs
  {5, "IMPX", 80, 10, 16, 36, 200,
    {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}, chase("ABCB", 3),
    {F('D', 6, AC_FACE), F('E', 6, AC_FACE), B('F', 6, AC_IMPMSATK2)},
    {F('G', 3, 0), F('G', 3, AC_PAIN)},
    {F('G', 4, AC_SCREAM), F('H', 5, AC_IMPFALL), F('I', 7, 0), F('J', 7, 0), F('K', 7, AC_FALL), F('L', -1, 0)},
    {"impsit"}, "impsit", "impat2", "imppai", {"impdth"}, 0, 1, 1, 1, 0, 50,
    {F('D', 6, AC_FACE), F('E', 6, AC_FACE), F('F', 6, AC_IMPMEATK)}, 1, 0, 0},
  -- Golem (mummy) and its ghost
  {68, "MUMM", 80, 12, 22, 62, 128,
    {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}, chase("ABCD", 4),
    {F('E', 6, AC_FACE), F('F', 6, AC_MUMMYATK), F('G', 6, AC_FACE)},
    {F('H', 4, 0), F('H', 4, AC_PAIN)},
    {F('I', 5, 0), F('J', 5, AC_SCREAM), F('K', 5, AC_MUMMYSOUL), F('L', 5, 0), F('M', 5, AC_FALL), F('N', 5, 0), F('O', 5, 0), F('P', -1, 0)},
    {"mumsit"}, "mumsit", "mumat1", "mumpai", {"mumdth"}, 10, 1, 0, 0, 0, 75,
    {F('E', 6, AC_FACE), F('F', 6, AC_MUMMYATK), F('G', 6, AC_FACE)}, 1, 0, 0},
  {45, "MUMM", 80, 12, 22, 62, 128,
    {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}, chase("ABCD", 4),
    {F('E', 6, AC_FACE), F('F', 6, AC_MUMMYATK), F('G', 6, AC_FACE)},
    {F('H', 4, 0), F('H', 4, AC_PAIN)},
    {F('I', 5, 0), F('J', 5, AC_SCREAM), F('K', 5, AC_MUMMYSOUL), F('L', 5, 0), F('M', 5, AC_FALL), F('N', 5, 0), F('O', 5, 0), F('P', -1, 0)},
    {"mumsit"}, "mumsit", "mumat1", "mumpai", {"mumdth"}, 10, 1, 0, 0, 1, 75,
    {F('E', 6, AC_FACE), F('F', 6, AC_MUMMYATK), F('G', 6, AC_FACE)}, 1, 0, 0},
  -- Golem leader (nitrogolem) and its ghost: homing skull missiles
  {69, "MUMM", 100, 12, 22, 62, 64,
    {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}, chase("ABCD", 4),
    {F('X', 5, AC_FACE), B('Y', 5, AC_FACE), F('X', 5, 0), B('Y', 5, 0), F('X', 5, 0), B('Y', 15, AC_MUMMYATK2)},
    {F('H', 4, 0), F('H', 4, AC_PAIN)},
    {F('I', 5, 0), F('J', 5, AC_SCREAM), F('K', 5, AC_MUMMYSOUL), F('L', 5, 0), F('M', 5, AC_FALL), F('N', 5, 0), F('O', 5, 0), F('P', -1, 0)},
    {"mumsit"}, "mumsit", "mumat1", "mumpai", {"mumdth"}, 10, 1, 1, 0, 0, 75,
    {F('E', 6, AC_FACE), F('F', 6, AC_MUMMYATK), F('G', 6, AC_FACE)}, 1, 0, 0},
  {46, "MUMM", 100, 12, 22, 62, 64,
    {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}, chase("ABCD", 4),
    {F('X', 5, AC_FACE), B('Y', 5, AC_FACE), F('X', 5, 0), B('Y', 5, 0), F('X', 5, 0), B('Y', 15, AC_MUMMYATK2)},
    {F('H', 4, 0), F('H', 4, AC_PAIN)},
    {F('I', 5, 0), F('J', 5, AC_SCREAM), F('K', 5, AC_MUMMYSOUL), F('L', 5, 0), F('M', 5, AC_FALL), F('N', 5, 0), F('O', 5, 0), F('P', -1, 0)},
    {"mumsit"}, "mumsit", "mumat1", "mumpai", {"mumdth"}, 10, 1, 1, 0, 1, 75,
    {F('E', 6, AC_FACE), F('F', 6, AC_MUMMYATK), F('G', 6, AC_FACE)}, 1, 0, 0},
  -- Sabreclaw
  {90, "CLNK", 150, 14, 20, 64, 32,
    {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}, chase("ABCD", 3),
    {F('E', 5, AC_FACE), F('F', 4, AC_FACE), F('G', 7, AC_CLINKATK)},
    {F('H', 3, 0), F('H', 3, AC_PAIN)},
    {F('I', 6, 0), F('J', 6, 0), F('K', 5, AC_SCREAM), F('L', 5, AC_FALL), F('M', 5, 0), F('N', 5, 0), F('O', -1, 0)},
    {"clksit"}, "clkact", "clkatk", "clkpai", {"clkdth"}, 54, 1, 0, 0, 0, 75,
    {F('E', 5, AC_FACE), F('F', 4, AC_FACE), F('G', 7, AC_CLINKATK)}, 1, 0, 0},
  -- Undead warrior and its ghost: axes
  {64, "KNIG", 200, 12, 24, 78, 100,
    {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}, chase("ABCD", 4),
    {F('E', 10, AC_FACE), F('F', 8, AC_FACE), F('G', 8, AC_KNIGHTATK), F('E', 10, AC_FACE), F('F', 8, AC_FACE), F('G', 8, AC_KNIGHTATK)},
    {F('H', 3, 0), F('H', 3, AC_PAIN)},
    {F('I', 6, 0), F('J', 6, AC_SCREAM), F('K', 6, 0), F('L', 6, AC_FALL), F('M', 6, 0), F('N', 6, 0), F('O', -1, 0)},
    {"kgtsit"}, "kgtsit", "kgtatk", "kgtpai", {"kgtdth"}, 18, 1, 1, 0, 0, 150, {}, 1, 0, 0},
  {65, "KNIG", 200, 12, 24, 78, 100,
    {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}, chase("ABCD", 4),
    {F('E', 10, AC_FACE), F('F', 8, AC_FACE), F('G', 8, AC_KNIGHTATK), F('E', 10, AC_FACE), F('F', 8, AC_FACE), F('G', 8, AC_KNIGHTATK)},
    {F('H', 3, 0), F('H', 3, AC_PAIN)},
    {F('I', 6, 0), F('J', 6, AC_SCREAM), F('K', 6, 0), F('L', 6, AC_FALL), F('M', 6, 0), F('N', 6, 0), F('O', -1, 0)},
    {"kgtsit"}, "kgtsit", "kgtatk", "kgtpai", {"kgtdth"}, 18, 1, 1, 0, 1, 150, {}, 1, 0, 0},
  -- Disciple of D'Sparil: floats, fades, fires three bolts
  {15, "WZRD", 180, 12, 16, 68, 64,
    {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}, chase("AABB", 3),
    {F('C', 4, AC_WIZFADE), F('C', 4, AC_FACE), F('C', 4, AC_FACE), F('C', 4, AC_FACE), F('C', 4, AC_FACE), F('C', 4, AC_FACE), B('D', 12, AC_WIZATK3)},
    {F('E', 3, 0), F('E', 3, AC_PAIN)},
    {F('F', 6, 0), F('G', 6, AC_SCREAM), F('H', 6, 0), F('I', 6, 0), F('J', 6, AC_FALL), F('K', 6, 0), F('L', 6, 0), F('M', -1, 0)},
    {"wizsit"}, "wizact", "wizatk", "wizpai", {"wizdth"}, 54, 0, 1, 1, 0, 100, {}, 1, 0, 0},
  -- Weredragon: fireballs or bites
  {70, "BEAS", 220, 14, 32, 74, 100,
    {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}, chase("ABCDEF", 3),
    {F('H', 10, AC_FACE), F('I', 10, AC_BEASTATK)},
    {F('G', 3, 0), F('G', 3, AC_PAIN)},
    {F('R', 6, 0), F('S', 6, AC_SCREAM), F('T', 6, 0), F('U', 6, 0), F('V', 6, AC_FALL), F('W', 6, 0), F('X', 6, 0), F('Y', 6, 0), F('Z', -1, 0)},
    {"bstsit"}, "bstact", "bstatk", "bstpai", {"bstdth"}, 18, 0, 1, 0, 0, 200, {}, 1, 0, 0},
  -- Ophidian: two kinds of balls
  {92, "SNKE", 280, 10, 22, 70, 32,
    {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}, chase("ABCD", 4),
    {F('F', 5, AC_FACE), F('F', 5, AC_FACE), F('F', 4, AC_SNAKEATK), F('F', 4, AC_SNAKEATK), F('F', 4, AC_SNAKEATK), F('F', 5, AC_FACE), F('F', 4, AC_SNAKEATK2)},
    {F('E', 3, 0), F('E', 3, AC_PAIN)},
    {F('G', 5, 0), F('H', 5, AC_SCREAM), F('I', 5, 0), F('J', 5, 0), F('K', 5, 0), F('L', 5, 0), F('M', 5, AC_FALL), F('N', 5, 0), F('O', 5, 0), F('P', -1, 0)},
    {"snksit"}, "snkact", "snkatk", "snkpai", {"snkdth"}, 20, 0, 1, 0, 0, 100, {}, 1, 0, 0},
  -- Iron lich (boss of E1M8 and E4M8)
  {6, "HEAD", 700, 6, 40, 72, 32,
    {F('A', 10, AC_LOOK)}, chase("A", 4),
    {F('A', 5, AC_FACE), F('B', 20, AC_LICHATK)},
    {F('A', 4, 0), F('A', 4, AC_PAIN)},
    {F('C', 7, 0), F('D', 7, AC_SCREAM), F('E', 7, 0), F('F', 7, 0), F('G', 7, AC_FALL), F('H', 7, 0), F('I', -1, AC_HBOSSDEATH)},
    {"hedsit"}, "hedact", "hedat1", "hedpai", {"heddth"}, 0, 1, 1, 0, 0, 325, {}, 0, MF_BOSS + MF_NOSPLASH, 0},
  -- Maulotaur (boss of E2M8 and E5M8)
  {9, "MNTR", 3000, 16, 28, 100, 25,
    {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}, chase("ABCD", 5),
    {F('V', 10, AC_FACE), F('W', 7, AC_FACE), F('X', 12, AC_MINODECIDE)},
    {F('E', 3, 0), F('E', 6, AC_PAIN)},
    {F('F', 6, 0), F('G', 5, 0), F('H', 6, AC_SCREAM), F('I', 5, 0), F('J', 6, 0), F('K', 5, 0), F('L', 6, 0), F('M', 5, AC_FALL),
     F('N', 6, 0), F('O', 5, 0), F('P', 6, 0), F('Q', 5, 0), F('R', 6, 0), F('S', 5, 0), F('T', -1, AC_HBOSSDEATH)},
    {"minsit"}, "minact", "minat1", "minpai", {"mindth"}, 0, 1, 1, 0, 0, 800,
    {F('V', 10, AC_FACE), F('W', 7, AC_FACE), F('X', 12, AC_MINOATK1)}, 0, MF_BOSS + MF_NOSPLASH, 0},
  -- D'Sparil riding his serpent
  {7, "SRCR", 2000, 16, 28, 100, 56,
    {F('A', 10, AC_LOOK), F('B', 10, AC_LOOK)}, chase("ABCD", 5),
    {F('Q', 7, AC_FACE), F('R', 6, AC_FACE), B('S', 20, AC_SRCR1ATK)},
    {F('Q', 6, 0), F('Q', 6, AC_PAIN)},
    {B('E', 7, 0), B('F', 7, AC_SCREAM), B('G', 7, 0), B('H', 6, 0), B('I', 6, 0), B('J', 6, 0), B('K', 6, 0), B('L', 25, AC_FALL),
     F('M', 5, 0), F('N', 5, 0), F('O', 4, 0), F('L', 20, 0), F('M', 5, 0), F('N', 5, 0), F('O', 4, 0), F('L', 12, 0), F('P', -1, AC_SORRISE)},
    {"sbtsit"}, "sbtact", "sbtpai", "sbtpai", {"sbtdth"}, 0, 0, 1, 0, 0, 800, {}, 0, MF_BOSS + MF_NOSPLASH, 0},
  -- D'Sparil on foot (spawned when the serpent dies)
  {-7, "SOR2", 3500, 14, 16, 70, 32,
    {F('M', 10, AC_LOOK), F('N', 10, AC_LOOK)}, chase("MNOP", 4),
    {F('Q', 9, AC_FACE), B('R', 9, AC_FACE), B('S', 20, AC_SOR2ATK)},
    {F('Q', 3, 0), F('Q', 6, AC_SOR2TELE)},
    {B('A', 15, AC_SCREAM), B('B', 15, 0), B('C', 15, 0), B('D', 15, 0), B('E', 15, 0), B('F', 15, AC_FALL), B('G', 15, 0), B('H', 15, 0),
     B('I', 15, 0), B('J', 15, 0), B('K', 15, 0), B('L', -1, AC_HBOSSDEATH)},
    {"sorsit"}, "soract", "soratk", "sorpai", {"sordsph"}, 0, 0, 1, 0, 0, 300, {}, 0, MF_BOSS + MF_NOSPLASH, 0},
  CHICKEN
}

-- {sprite, fly seq, explode seq, speed, damage, radius, fire sound, hit sound, explode sprite}
global constant HMISSILES = {
    {"FX10", lseq("ABC", 6, 1), lseq("DEFG", 5, 1), 10, 1, 8, "", "", "FX10"},     -- 1..10: placeholders
    {"FX10", lseq("ABC", 6, 1), lseq("DEFG", 5, 1), 10, 1, 8, "", "", "FX10"},
    {"FX10", lseq("ABC", 6, 1), lseq("DEFG", 5, 1), 10, 1, 8, "", "", "FX10"},
    {"FX10", lseq("ABC", 6, 1), lseq("DEFG", 5, 1), 10, 1, 8, "", "", "FX10"},
    {"FX10", lseq("ABC", 6, 1), lseq("DEFG", 5, 1), 10, 1, 8, "", "", "FX10"},
    {"FX10", lseq("ABC", 6, 1), lseq("DEFG", 5, 1), 10, 1, 8, "", "", "FX10"},
    {"FX10", lseq("ABC", 6, 1), lseq("DEFG", 5, 1), 10, 1, 8, "", "", "FX10"},
    {"FX10", lseq("ABC", 6, 1), lseq("DEFG", 5, 1), 10, 1, 8, "", "", "FX10"},
    {"FX10", lseq("ABC", 6, 1), lseq("DEFG", 5, 1), 10, 1, 8, "", "", "FX10"},
    {"FX10", lseq("ABC", 6, 1), lseq("DEFG", 5, 1), 10, 1, 8, "", "", "FX10"},
    {"FX10", lseq("ABC", 6, 1), lseq("DEFG", 5, 1), 10, 1, 8, "", "", "FX10"},          -- 11 gargoyle fireball
    {"FX15", lseq("ABCB", 5, 1), lseq("DEFG", 5, 1), 9, 4, 8, "", "mumhed", "FX15"},    -- 12 golem skull (homing)
    {"SPAX", lseq("ABC", 3, 1), lseq("DEF", 6, 1), 9, 2, 10, "", "hrnhit", "SPAX"},     -- 13 axe
    {"RAXE", lseq("AB", 5, 1), lseq("CDE", 6, 1), 9, 7, 10, "", "hrnhit", "RAXE"},      -- 14 red axe
    {"FX11", lseq("AB", 6, 1), lseq("CDEFG", 5, 1), 18, 3, 10, "", "", "FX11"},         -- 15 disciple bolt
    {"FRB1", lseq("AABBCC", 2, 1), lseq("DEFGH", 4, 1), 12, 4, 9, "", "", "FRB1"},     -- 16 weredragon fire
    {"SNFX", lseq("ABCD", 5, 1), lseq("EFGH", 5, 1), 14, 1, 12, "", "", "SNFX"},        -- 17 ophidian A
    {"SNFX", lseq("JK", 6, 1), lseq("LMNO", 5, 1), 14, 3, 12, "", "", "SNFX"},         -- 18 ophidian B
    {"FX05", lseq("ABC", 6, 1), lseq("DEFG", 5, 1), 13, 3, 12, "", "hedat2", "FX05"},   -- 19 lich ice ball
    {"FX06", lseq("ABC", 6, 1), lseq("DEFG", 5, 1), 10, 5, 14, "", "hedat3", "FX06"},   -- 20 lich fireball
    {"FX12", lseq("AB", 6, 1), lseq("CDEFGH", 5, 1), 20, 3, 10, "", "", "FX12"},        -- 21 maulotaur fireball
    {"FX14", lseq("ABC", 6, 1), lseq("DEFGH", 5, 1), 20, 10, 10, "", "", "FX14"},       -- 22 serpent rider fireball
    {"FX16", lseq("ABC", 3, 1), lseq("GHIJKL", 5, 1), 20, 4, 10, "", "", "FX16"},       -- 23 D'Sparil bolt
    {"FX03", {B('B', 1, 0)}, lseq("HIJ", 8, 1), 30, 10, 11, "", "hrnhit", "FX03"},      -- 24 crossbow bolt
    {"FX03", {B('A', 1, 0)}, lseq("HIJ", 8, 1), 20, 2, 11, "", "hrnhit", "FX03"},       -- 25 crossbow side bolt
    {"FX00", lseq("AB", 4, 1), lseq("HIJKLM", 5, 1), 22, 3, 12, "", "hrnhit", "FX00"},  -- 26 hellstaff rune
    {"FX04", {B('A', 4, 0)}, {B('A', 4, AC_EXPLODE), B('B', 4, 0), B('C', 4, 0), B('D', 4, 0), B('E', 4, 0), B('F', 4, 0),
        B('G', 4, 0), B('H', 4, 0)}, 20, 20, 11, "", "phohit", "FX08"},                    -- 27 phoenix rod
    {"FX02", lseq("AB", 4, 1), lseq("FGHIJ", 4, 1), 20, 2, 8, "", "lobhit", "FX02"},    -- 28 mace sphere
    {"EGGM", lseq("ABCDE", 4, 1), lseq("ABCDE", 3, 1), 18, 1, 8, "", "", "FX01"},       -- 29 morph ovum
    {"VFBL", lseq("AB", 4, 1), lseq("ABCDEF", 4, 1), 2, 2, 8, "", "", "XPL1"},          -- 30 volcano blast
    {"FX13", lseq("A", 4, 1), lseq("IJKLM", 4, 1), 16, 3, 5, "", "", "FX13"}            -- 31 maulotaur floor fire
}

-- {type, sprite, frames, tics, bright, kind, a, b, message, countitem}
global constant HITEMS = {
    {81, "PTN1", "ABC", 3, 0, K_HEALTH, 10, 0, "CRYSTAL VIAL", 0},
    {85, "SHLD", "A", 0, 1, K_ARMOR, 100, 1, "SILVER SHIELD", 0},
    {31, "SHD2", "A", 0, 1, K_ARMOR, 200, 2, "ENCHANTED SHIELD", 0},
    {8, "BAGH", "A", 0, 0, K_BACKPACK, 0, 0, "BAG OF HOLDING", 0},
    {35, "SPMP", "A", 0, 0, K_POWER, PW_MAP, 0, "MAP SCROLL", 1},
    {79, "BKYY", "ABCDEFGHIJ", 3, 1, K_KEY, 1, 0, "BLUE KEY", 0},
    {80, "CKYY", "ABCDEFGHI", 3, 1, K_KEY, 2, 0, "YELLOW KEY", 0},
    {73, "AKYY", "ABCDEFGHIJ", 3, 1, K_KEY, 3, 0, "GREEN KEY", 0},
    {10, "AMG1", "A", 0, 1, K_AMMO, 1, 10, "WAND CRYSTAL", 0},
    {12, "AMG2", "ABC", 4, 1, K_AMMO, 1, 50, "CRYSTAL GEODE", 0},
    {18, "AMC1", "A", 0, 1, K_AMMO, 2, 5, "ETHEREAL ARROWS", 0},
    {19, "AMC2", "ABC", 5, 1, K_AMMO, 2, 20, "QUIVER OF ETHEREAL ARROWS", 0},
    {54, "AMB1", "ABC", 4, 1, K_AMMO, 3, 10, "CLAW ORB", 0},
    {55, "AMB2", "ABC", 4, 1, K_AMMO, 3, 25, "ENERGY ORB", 0},
    {20, "AMS1", "AB", 5, 1, K_AMMO, 4, 20, "LESSER RUNES", 0},
    {21, "AMS2", "AB", 5, 1, K_AMMO, 4, 100, "GREATER RUNES", 0},
    {22, "AMP1", "ABC", 4, 1, K_AMMO, 5, 1, "FLAME ORB", 0},
    {23, "AMP2", "ABC", 4, 1, K_AMMO, 5, 10, "INFERNO ORB", 0},
    {13, "AMM1", "A", 0, 1, K_AMMO, 6, 20, "MACE SPHERES", 0},
    {16, "AMM2", "A", 0, 1, K_AMMO, 6, 100, "PILE OF MACE SPHERES", 0},
    {2001, "WBOW", "A", 0, 0, K_WEAPON, 3, 10, "ETHEREAL CROSSBOW", 0},
    {53, "WBLS", "A", 0, 1, K_WEAPON, 4, 30, "DRAGON CLAW", 0},
    {2004, "WSKL", "A", 0, 1, K_WEAPON, 5, 50, "HELLSTAFF", 0},
    {2003, "WPHX", "A", 0, 1, K_WEAPON, 6, 2, "PHOENIX ROD", 0},
    {2002, "WMCE", "A", 0, 0, K_WEAPON, 7, 50, "FIREMACE", 0},
    {2005, "WGNT", "A", 0, 0, K_WEAPON, 8, 0, "GAUNTLETS OF THE NECROMANCER", 0},
    {82, "PTN2", "ABC", 4, 0, K_ARTI, ART_FLASK, 0, "QUARTZ FLASK", 1},
    {32, "SPHL", "A", 0, 1, K_ARTI, ART_URN, 0, "MYSTIC URN", 1},
    {75, "INVS", "A", 0, 1, K_ARTI, ART_SHADOW, 0, "SHADOWSPHERE", 1},
    {84, "INVU", "ABCD", 3, 1, K_ARTI, ART_RING, 0, "RING OF INVINCIBILITY", 1},
    {86, "PWBK", "A", 0, 0, K_ARTI, ART_TOME, 0, "TOME OF POWER", 1},
    {33, "TRCH", "ABC", 3, 1, K_ARTI, ART_TORCH, 0, "TORCH", 1},
    {34, "FBMB", "E", 0, 0, K_ARTI, ART_BOMB, 0, "TIME BOMB OF THE ANCIENTS", 1},
    {30, "EGGC", "ABCB", 6, 0, K_ARTI, ART_EGG, 0, "MORPH OVUM", 1},
    {83, "SOAR", "ABCB", 5, 0, K_ARTI, ART_WINGS, 0, "WINGS OF WRATH", 1},
    {36, "ATLP", "ABCB", 4, 1, K_ARTI, ART_CHAOS, 0, "CHAOS DEVICE", 1}
}

-- {type, sprite, frames, tics, solid, bright, hang_height (negative = float above the floor), radius}
global constant HDECOR = {
    {17, "SKH1", "A", 0, 0, 0, 70, 20}, {24, "SKH2", "A", 0, 0, 0, 60, 20}, {25, "SKH3", "A", 0, 0, 0, 45, 20},
    {26, "SKH4", "A", 0, 0, 0, 35, 20}, {28, "CHDL", "ABC", 4, 0, 1, 60, 20}, {27, "SRTC", "ABC", 4, 1, 1, 0, 12},
    {29, "SMPL", "A", 0, 1, 0, 0, 16}, {37, "STGS", "A", 0, 1, 0, 0, 8}, {38, "STGL", "A", 0, 1, 0, 0, 12},
    {39, "STCS", "A", 0, 0, 0, 36, 8}, {40, "STCL", "A", 0, 0, 0, 68, 12}, {44, "BARL", "A", 0, 1, 0, 0, 12},
    {47, "BRPL", "A", 0, 1, 0, 0, 14}, {48, "MOS1", "A", 0, 0, 0, 23, 20}, {49, "MOS2", "A", 0, 0, 0, 27, 20},
    {50, "WTRH", "ABC", 6, 0, 1, 0, 6}, {51, "HCOR", "A", 0, 1, 0, 104, 12}, {76, "KFR1", "ABCDEFGH", 3, 1, 1, 0, 16},
    {74, "TGLT", "ABCDE", 8, 0, 1, 0, 8}, {52, "TGLT", "FGHIJ", 8, 0, 1, 0, 8}, {87, "VLCO", "A", 0, 1, 0, 0, 12},
    {94, "KGZ1", "A", 0, 1, 0, 0, 16}, {95, "KGZ1", "A", 0, 1, 0, 0, 16}, {96, "KGZ1", "A", 0, 1, 0, 0, 16},
    {1094, "KGZB", "A", 0, 0, 1, -60, 8}, {1095, "KGZG", "A", 0, 0, 1, -60, 8}, {1096, "KGZY", "A", 0, 0, 1, -60, 8}
}

-- weapon table: as Doom's, plus a 7th field: ready animation {frames, tics}
global constant WA_STAFF = 17, WA_WAND = 18, WA_CROSSBOW = 19, WA_CLAW = 20, WA_HELLSTAFF = 21, WA_PHOENIX = 22,
    WA_MACE = 23, WA_GAUNTLET = 24
global constant HWEAPONS = {
    {"STFF", 'A', 0, 0, {{"STFF",'B',6,0},{"STFF",'C',8,WA_STAFF},{"STFF",'B',8,WA_REFIRE}}, {}, {}},
    {"GWND", 'A', 1, 1, {{"GWND",'B',3,0},{"GWND",'C',5,WA_WAND},{"GWND",'D',3,0},{"GWND",'D',0,WA_REFIRE}}, {}, {}},
    {"CRBW", 'A', 2, 1, {{"CRBW",'D',6,WA_CROSSBOW},{"CRBW",'E',3,0},{"CRBW",'F',3,0},{"CRBW",'G',3,0},{"CRBW",'H',3,0},
                          {"CRBW",'A',4,0},{"CRBW",'B',4,0},{"CRBW",'C',5,WA_REFIRE}}, {}, {"ABC", 6}},
    {"BLSR", 'A', 3, 1, {{"BLSR",'B',3,0},{"BLSR",'C',3,0},{"BLSR",'D',2,WA_CLAW},{"BLSR",'C',2,0},{"BLSR",'B',2,0},
                          {"BLSR",'A',0,WA_REFIRE}}, {}, {}},
    {"HROD", 'A', 4, 1, {{"HROD",'C',4,WA_HELLSTAFF},{"HROD",'D',4,0},{"HROD",'E',4,0},{"HROD",'F',4,0},{"HROD",'G',4,0},
                          {"HROD",'A',0,WA_REFIRE}}, {}, {"AB", 4}},
    {"PHNX", 'A', 5, 1, {{"PHNX",'B',5,0},{"PHNX",'C',7,WA_PHOENIX},{"PHNX",'D',4,0},{"PHNX",'B',4,0},{"PHNX",'B',0,WA_REFIRE}}, {}, {}},
    {"MACE", 'A', 6, 1, {{"MACE",'B',4,0},{"MACE",'C',3,WA_MACE},{"MACE",'D',3,WA_MACE},{"MACE",'E',3,WA_MACE},{"MACE",'F',3,WA_MACE},
                          {"MACE",'C',4,WA_REFIRE},{"MACE",'D',4,0},{"MACE",'E',4,0},{"MACE",'F',4,0},{"MACE",'B',4,0}}, {}, {}},
    {"GAUN", 'A', 0, 0, {{"GAUN",'B',4,0},{"GAUN",'C',4,0},{"GAUN",'D',4,WA_GAUNTLET},{"GAUN",'E',4,WA_GAUNTLET},
                          {"GAUN",'F',4,WA_GAUNTLET},{"GAUN",'C',4,WA_REFIRE},{"GAUN",'B',4,0}}, {}, {}},
    {"STFF", 'A', 0, 0, {{"STFF",'B',6,0},{"STFF",'C',8,WA_STAFF},{"STFF",'B',8,WA_REFIRE}}, {}, {}}
}
global constant H_MAXAMMO = {100, 50, 200, 200, 20, 150}, H_BAGAMMO = {10, 5, 10, 20, 1, 0}
global constant H_AMMOPIC = {"INAMGLD", "INAMBOW", "INAMBST", "INAMRAM", "INAMPNX", "INAMLOB"}

global constant H1NAMES = {"THE DOCKS", "THE DUNGEONS", "THE GATEHOUSE", "THE GUARD TOWER", "THE CITADEL",
    "THE CATHEDRAL", "THE CRYPTS", "HELL'S MAW", "THE GRAVEYARD"}
global constant H2NAMES = {"THE CRATER", "THE LAVA PITS", "THE RIVER OF FIRE", "THE ICE GROTTO", "THE CATACOMBS",
    "THE LABYRINTH", "THE GREAT HALL", "THE PORTALS OF CHAOS", "THE GLACIER"}
global constant H3NAMES = {"THE STOREHOUSE", "THE CESSPOOL", "THE CONFLUENCE", "THE AZURE FORTRESS", "THE OPHIDIAN LAIR",
    "THE HALLS OF FEAR", "THE CHASM", "D'SPARIL'S KEEP", "THE AQUIFER"}
global constant H4NAMES = {"CATAFALQUE", "BLOCKHOUSE", "AMBULATORY", "SEPULCHER", "GREAT STAIR", "HALLS OF THE APOSTATE",
    "RAMPARTS OF PERDITION", "SHATTERED BRIDGE", "MAUSOLEUM"}
global constant H5NAMES = {"OCHRE CLIFFS", "RAPIDS", "QUAY", "COURTYARD", "HYDRATYR", "COLONNADE", "FOETID MANSE",
    "FIELD OF JUDGEMENT", "SKEIN OF D'SPARIL"}

-- a pad for monster rows shorter than 27 fields (as defs.e does for Doom's)
function hpad(sequence ms)
    for i = 1 to length(ms) do
        sequence m = ms[i]
        while length(m) < 27 do
            if length(m) = 23 then m = append(m, {})
            elsif length(m) = 24 then m = append(m, 1)
            else m = append(m, 0) end if
        end while
        ms[i] = m
    end for
    return ms
end function

global procedure use_heretic_defs()
    heretic = 1
    MONSTERS = hpad(HMONSTERS)
    MISSILES = HMISSILES
    ITEMS = HITEMS
    DECOR = HDECOR
    WEAPONS = HWEAPONS
end procedure
