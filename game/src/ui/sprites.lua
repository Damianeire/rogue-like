-- 16x16 pixel art stored as text so it can be edited (and diffed) like code.
-- '.' is transparent; every other character is a palette key.
-- Palette based on Sweetie 16 by GrafxKid, plus a few extras.

local S = {}

S.palette = {
  k = { 0x1a, 0x1c, 0x2c }, -- outline
  K = { 0x33, 0x3c, 0x57 }, -- dark stone
  g = { 0x56, 0x6c, 0x86 }, -- grey
  G = { 0x94, 0xb0, 0xc2 }, -- light grey
  w = { 0xf4, 0xf4, 0xf4 }, -- white
  r = { 0xb1, 0x3e, 0x53 }, -- red
  R = { 0xef, 0x7d, 0x57 }, -- orange
  y = { 0xff, 0xcd, 0x75 }, -- yellow
  l = { 0xa7, 0xf0, 0x70 }, -- light green
  e = { 0x38, 0xb7, 0x64 }, -- green
  E = { 0x25, 0x71, 0x79 }, -- teal
  b = { 0x29, 0x36, 0x6f }, -- dark blue
  B = { 0x3b, 0x5d, 0xc9 }, -- blue
  c = { 0x41, 0xa6, 0xf6 }, -- light blue
  C = { 0x73, 0xef, 0xf7 }, -- cyan
  p = { 0x5d, 0x27, 0x5d }, -- purple
  m = { 0xc8, 0x37, 0x8c }, -- magenta
  n = { 0x7a, 0x4a, 0x2a }, -- brown
  N = { 0xb0, 0x70, 0x3c }, -- light brown
  s = { 0xe8, 0xb7, 0x96 }, -- skin
  f = { 0x3b, 0x41, 0x60 }, -- floor
  F = { 0x4b, 0x52, 0x76 }, -- floor highlight
  d = { 0x2b, 0x2f, 0x47 }, -- floor grout
  -- floor themes (src/core/themes.lua): crypt, fungal caverns, flooded halls
  h = { 0x57, 0x4c, 0x6b }, -- crypt stone
  H = { 0x80, 0x73, 0x96 }, -- crypt stone highlight
  q = { 0x28, 0x23, 0x36 }, -- crypt mortar
  j = { 0x35, 0x2f, 0x44 }, -- crypt flagstone
  J = { 0x44, 0x3c, 0x56 }, -- crypt flagstone highlight
  I = { 0x8e, 0x86, 0x78 }, -- old bone (dim, so it never passes for an item)
  u = { 0x5c, 0x55, 0x45 }, -- cave rock
  U = { 0x82, 0x79, 0x5e }, -- cave rock highlight
  z = { 0x2c, 0x2a, 0x22 }, -- cave crack
  v = { 0x2f, 0x38, 0x2c }, -- mossy earth
  V = { 0x3e, 0x4b, 0x39 }, -- moss highlight
  o = { 0x4a, 0x66, 0x80 }, -- wet stone
  O = { 0x74, 0x96, 0xb4 }, -- wet stone highlight
  x = { 0x1f, 0x30, 0x44 }, -- wet mortar
  a = { 0x24, 0x3d, 0x58 }, -- shallow water
  A = { 0x3c, 0x62, 0x86 }, -- ripple
  -- the Landlord's taproom floor
  t = { 0x3d, 0x2c, 0x26 }, -- old floorboard
  T = { 0x50, 0x3a, 0x2f }, -- floorboard, worn
  D = { 0x28, 0x1c, 0x1b }, -- between the boards
}

local D = {}
S.data = D

D.floor = {
  "FffffffdFffffffd",
  "fffffffdfffFfffd",
  "ffFffffdfffffffd",
  "fffffffdfffffffd",
  "ffffdffdfffffffd",
  "fffffffdffFffffd",
  "fffffffdfffffffd",
  "dddddddddddddddd",
  "FffffffdFffffffd",
  "fffffffdfffffdfd",
  "fffFfffdfffffffd",
  "fffffffdfffffffd",
  "ffffffFdffFffffd",
  "fffffffdfffffffd",
  "fdfffffdfffffffd",
  "dddddddddddddddd",
}

D.floor2 = {
  "FffffffdFffffffd",
  "fffffffdfffffffd",
  "ffffEffdfffffffd",
  "fffEeEfdffffffdd",
  "ffffEffdfffffdfd",
  "fffffffdffffdffd",
  "fffffffdfffffffd",
  "dddddddddddddddd",
  "FffffffdFffffffd",
  "fffffffdfffffffd",
  "ffdffffdfffffffd",
  "fffdfffdfffEfffd",
  "ffffdffdffEeEffd",
  "fffffffdfffffffd",
  "fffffffdfffffffd",
  "dddddddddddddddd",
}

D.wall = {
  "GGGGGGGGGGGGGGGG",
  "gggggggKgggggggK",
  "gGgggggKgGgggggK",
  "gggggggKgggggggK",
  "KKKKKKKKKKKKKKKK",
  "gggKgggggggKgggg",
  "gggKgGgggggKgGgg",
  "gggKgggggggKgggg",
  "KKKKKKKKKKKKKKKK",
  "gggggggKgggggggK",
  "gGgggggKgGgggggK",
  "gggggggKgggggggK",
  "KKKKKKKKKKKKKKKK",
  "gggKgggggggKgggg",
  "gggKgggggggKgggg",
  "kkkkkkkkkkkkkkkk",
}

-- the top of a wall (used when another wall is directly below it); lighter than the floor
-- so side walls always read as solid
D.wall_top = {
  "GGGGGGGGGGGGGGGG",
  "GggggKgggggggggK",
  "GgggggggggggKggK",
  "GgggKggggggggggK",
  "GgggggGGgggggggK",
  "GggggggggggKgggK",
  "GggggGgggggGgggK",
  "GgggggggggggGGgK",
  "GgggKgggKKgggGgK",
  "GggggggggggGgggK",
  "GggGggggggKggggK",
  "GgggggKggggggggK",
  "GgggggggKgggGggK",
  "GggKggggggGgGggK",
  "GggggggggggggGGK",
  "GKKKKKKKKKKKKKKK",
}

-- the Bloatcap: a grumpy, spotted toadstool full of spores
D.bloatcap = {
  "................",
  ".....kkkkkk.....",
  "...kkllelelkk...",
  "..klleyeeeyelk..",
  ".kleyeeeeeeeyek.",
  ".keeeeeyeeeeeek.",
  "kleeyeeeeeeyeeek",
  "keEeeeeeeeeeeEek",
  "kkEEEEEEEEEEEEkk",
  ".kkkGGGGGGGGkkk.",
  "...kGrkGGkrGk...",
  "...kGGGGGGGGk...",
  "..kGGGGkkGGGGk..",
  "..kGGGkGGkGGGk..",
  "..kGkGGGGGGkGk..",
  "...kkk.kk.kkk...",
}

-- the Grudgebones: a big-boned, scowling skeleton with ember eyes and a rusty cleaver
D.grudgebones = {
  "................",
  "....kkkkkkk.....",
  "...kGwwwwwGk....",
  "..kGkkkwkkkGk...",
  "..kwwRkwkRwwk.k.",
  "..kGwwwkwwwGkkGk",
  "...kwkwkwkwk.kGk",
  "....kkkkkkk.kGgk",
  "..kkwwkwkwwkkGk.",
  ".kGkkGGGGGkkNk..",
  ".kwkwkkkkkwkNk..",
  ".kGkkGGGGGkkkk..",
  "..k.kwkkkwk.....",
  ".....kGwGk......",
  "....kwk.kwk.....",
  "...kkkk.kkkk....",
}

-- the Gaffling: a scrawny, goggle-eyed fish-thing with a boathook twice its size
D.gaffling = {
  "...........kkk..",
  "..........kGGGk.",
  "..........kGkkGk",
  "...kkkk...kGk.k.",
  "..keeeEk..kNk...",
  ".keywyeEk.kNk...",
  ".keykyeeEkNk....",
  ".keeeeeeEkNk....",
  "kEwkwkwkEkNk....",
  ".kEkkkkkEsk.....",
  "..kEEEEEkNk.....",
  ".kekEeEkekk.....",
  ".kEkeeekEk......",
  "..kkEkEkk.......",
  "..kek.kek.......",
  ".kkk...kkk......",
}

-- what a Grudgebones leaves the first time it falls: a heap that is still sulking
D.bone_heap = {
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "......kkkkk.....",
  ".....kGwwwGk....",
  ".....kRkwkRk....",
  "...kkkwkkkwkkk..",
  "..kGwkkwwwkkGwk.",
  ".kwGkwGkkGwkkwk.",
  "kwwkIkwwGkwGkIGk",
  "kkkkkkkkkkkkkkkk",
  "................",
}

-- themed floors and walls (src/core/themes.lua), one set per region below the cellars
D.floor_crypt = {
  "JjjjjjjqJjjjjjjq",
  "jjjjjjjqjjjjjjjq",
  "jjjjqjjqjjjjjjjq",
  "jjjjjqjqjjjjJjjq",
  "jjjjjjjqjjjjjjjq",
  "jjjjjjjqjjjjjjjq",
  "jjjjjjjqjjjjjjjq",
  "qqqqqqqqqqqqqqqq",
  "jjjqJjjjjjjqJjjj",
  "jjjqjjjjjjjqjjjj",
  "jjjqjjjjjjjqjjjj",
  "jjjqjjjJjjjqjjjj",
  "jjjqjjjjjjjqjjqj",
  "jjjqjjjjjjjqjqjj",
  "jjjqjjjjjjjqjjjj",
  "qqqqqqqqqqqqqqqq",
}

D.floor2_crypt = {
  "JjjjjjjqJjjjjjjq",
  "jjjjjjjqjjjjjjjq",
  "jjjjqjjqjIjjIjjq",
  "jjjjjqjqjjIIJjjq",
  "jjjjjjjqjjIIjjjq",
  "jjjjjjjqjIjjIjjq",
  "jjjjjjjqjjjjjjjq",
  "qqqqqqqqqqqqqqqq",
  "jjjqJjjjjjjqJjjj",
  "jjjqjjjjjjjqjjjj",
  "jjjqjIIIjjjqjjjj",
  "jjjqjIkIjjjqjjjj",
  "jjjqjjIjjjjqjjqj",
  "jjjqjjjjjjjqjqjj",
  "jjjqjjjjjjjqjjjj",
  "qqqqqqqqqqqqqqqq",
}

D.wall_crypt = {
  "HHHHHHHHHHHHHHHH",
  "hHhhhhhqhHhhhhhq",
  "hhhhhhhqhhhhhhhq",
  "hhhhhhhqhhhhhhhq",
  "hhhhhhhqhhhhhhhq",
  "qqqqqqqqqqqqqqqq",
  "hhhqhHhhhhhhqhHh",
  "hhhqhhhhhhhhqhhh",
  "hhhqhhhhhqhhqhhh",
  "hhhqhhhhhhqhqhhh",
  "qqqqqqqqqqqqqqqq",
  "hHhhhhhqhHhhhhhq",
  "hhhhhhhqhhhhhhhq",
  "hhhhhhhqhhhhhhhq",
  "hhhhhhhqhhhhhhhq",
  "kkkkkkkkkkkkkkkk",
}

D.wall_top_crypt = {
  "HHHHHHHHHHHHHHHH",
  "Hhhhhqhhhhhhhhhq",
  "Hhhhhhhhhhhhqhhq",
  "Hhhhqhhhhhhhhhhq",
  "HhhhhhHHhhhhhhhq",
  "Hhhhhhhhhhhqhhhq",
  "HhhhhHhhhhhHhhhq",
  "HhhhhhhhhhhhHHhq",
  "HhhhqhhhqqhhhHhq",
  "HhhhhhhhhhhHhhhq",
  "HhhHhhhhhhqhhhhq",
  "Hhhhhhqhhhhhhhhq",
  "HhhhhhhhqhhhHhhq",
  "HhhqhhhhhhHhHhhq",
  "HhhhhhhhhhhhhHHq",
  "Hqqqqqqqqqqqqqqq",
}

D.floor_fungal = {
  "vvvvvvvvvvvvvvvv",
  "vvVvvvvvvvvvzvvv",
  "vvvvvvvzvvvvvvvv",
  "vvvvvvvvvvVvvvvv",
  "vzvvvvvvvvvvvvvv",
  "vvvvvVvvvvvvvvzv",
  "vvvvvvvvvzvvvvvv",
  "vvvvvvvvvvvvvvvv",
  "vvVvvvvvvvvvvVvv",
  "vvvvvvvzvvvvvvvv",
  "vvvvvvvvvvvvvvvv",
  "vvvvzvvvvvVvvvvv",
  "vvvvvvvvvvvvvvvv",
  "vVvvvvvvvvvvzvvv",
  "vvvvvvvzvvvvvvvv",
  "vvvvvvvvvvvvvvvv",
}

D.floor2_fungal = {
  "vvvvvvvvvvvvvvvv",
  "vvVvvvvvvvvvzvvv",
  "vvvvvvvvvvvvvvvv",
  "vvvvvvvvvvVvvvvv",
  "vvvvvvvvvvvvvvvv",
  "vvvvmmmvvvvvvvzv",
  "vvvmmwmmvvvvvvvv",
  "vvvmmmmmvvvvvvvv",
  "vvvvvsvvvvvvvVvv",
  "vvvvvsvvvvlllvvv",
  "vvvvvsvvvvlClvvv",
  "vvvvzszvvvvGvvvv",
  "vvvvvvvvvvzGzvvv",
  "vVvvvvvvvvvvvvvv",
  "vvvvvvvzvvvvvvvv",
  "vvvvvvvvvvvvvvvv",
}

D.wall_fungal = {
  "UUUUUUUUUUUUUUUU",
  "uUUuuuzuUUuuuuuu",
  "uuuuuuzuuuuuzuuu",
  "uuuuuzzuuuuuzuuu",
  "zuuuzuuuuuuzzzuu",
  "uzzzuuUUuuzuuuzz",
  "uuuuuUuuuzuuuuuu",
  "uUuuuuuuzuuUUuuu",
  "uuuuuuuzzuuuuuuu",
  "uuuzzzzuuzuuuuzz",
  "uuzuuuuuuuzzzzuu",
  "zzuuUUuuuuuuuzuu",
  "uuuUuuuuuuUuuzuu",
  "uuuuuuuuuuuuzuuu",
  "ueeuuuuueluuuuee",
  "kkkkkkkkkkkkkkkk",
}

D.wall_top_fungal = {
  "UUUUUUUUUUUUUUUU",
  "Uuuuuzuuuuuuuuuz",
  "Uuuuuuuuuuuuzuuz",
  "Uuuuzuuuuuuuuuuz",
  "UuuuuuUUuuuuuuuz",
  "Uuuuuuuuuuuzuuuz",
  "UuueeUuuuuuUuuuz",
  "UuuuuuuuuuuuUUuz",
  "UuuuzuuuzzuuuUuz",
  "UuuuuuuuuuuUuuuz",
  "UuuUuuuuuuzeuuuz",
  "Uuuuuuzuuuuleuuz",
  "UuuuuuuuzuuuUuuz",
  "UuuzuuuuuuUuUuuz",
  "UuuuuuuuuuuuuUUz",
  "Uzzzzzzzzzzzzzzz",
}

D.floor_flooded = {
  "aaaaaaaxaaaaaaax",
  "aaaaaaaxaaaaaaax",
  "aAAAaaaxaaaaaaax",
  "aaaaaaaxaaaaAAAa",
  "aaaaaaaxaaaaaaax",
  "aaaaaaaxaaaaaaax",
  "aaaaAAAaaaaaaaax",
  "xxxaxxxxxxxxaxxx",
  "aaaaaaaxaaaaaaax",
  "aaaaaaaxaaAAAaax",
  "aaaaaaaxaaaaaaax",
  "aAAaaaaxaaaaaaax",
  "aaaaaaaxaaaaaaax",
  "aaaaaaaaaaaaaaax",
  "aaaaAAAxaaaaaaax",
  "xxxxxxxxxxxaxxxx",
}

D.floor2_flooded = {
  "aaaaaaaxaaaaaaax",
  "aaaaaaaxaaaaaaax",
  "aAAAaaaxaaaaaaax",
  "aaaaaaaxaaaaAAAa",
  "aaaaaaaxaaaaaaax",
  "aaaaaaaxaaaaaaax",
  "aaaaAAAaaaaaaaax",
  "xxxaxxxxxxxxaxxx",
  "aaaaaaaxaaaaaaax",
  "aaaaaaaxaACAaaax",
  "aaaaaaaxaAaAaaax",
  "aAAaaaaxAaaaAaax",
  "aaaaaaaxaAAAaaax",
  "aaaaaaaaaaaaaaax",
  "aaaaAAAxaaaaaaax",
  "xxxxxxxxxxxaxxxx",
}

D.wall_flooded = {
  "OOOOOOOOOOOOOOOO",
  "oooooooxoooocoox",
  "oOoooooxoOoocoox",
  "oooooooxoooocoox",
  "xxxxxxxxxxxxxxxx",
  "oooxoooooooxoooo",
  "oooxoOoooooxoOoo",
  "oooxoooooooxoooo",
  "xxxxxxxxxxxxxxxx",
  "ooocoooxooooooox",
  "oOocoooxoOooooox",
  "oooooooxooooooox",
  "xxxxxxxxxxxxxxxx",
  "oooxoooooEExoooo",
  "oEExooooEEExooEo",
  "kkkkkkkkkkkkkkkk",
}

D.wall_top_flooded = {
  "OOOOOOOOOOOOOOOO",
  "Oooooxooooooooox",
  "Ooooooooooooxoox",
  "Ooooxoooooooooox",
  "OoooooOOooooooox",
  "Oooooooooooxooox",
  "OooooOoooooOooox",
  "OoooooooooooOOox",
  "OoooxoooxxoooOox",
  "OooooooooooOooox",
  "OooOooooooxoooox",
  "Ooooooxoooooooox",
  "OoooooooxoooOoox",
  "OooxooooooOoOoox",
  "OooooooooooooOOx",
  "Oxxxxxxxxxxxxxxx",
}


D.stairs = {
  "GGGGGGGGGGGGGGGG",
  "GkkkkkkkkkkkkkkK",
  "GkGGGGGGGGGGGGkK",
  "GkggggggggggggkK",
  "GkKKkkkkkkkkkkkK",
  "GkKKGGGGGGGGGGkK",
  "GkKKggggggggggkK",
  "GkKKKKkkkkkkkkkK",
  "GkKKKKGGGGGGGGkK",
  "GkKKKKggggggggkK",
  "GkKKKKKKkkkkkkkK",
  "GkdKKKKKggggyykK",
  "GkddKKKKKKKyyRkK",
  "GkdddddKkkkkRkkK",
  "GkkkkkkkkkkkkkkK",
  "gKKKKKKKKKKKKKKK",
}


D.rat = {
  "................",
  "................",
  "................",
  "..........kk.kk.",
  ".........kGgkGgk",
  "....kkkkkkgskgsk",
  "...kgGGgggkgggk.",
  "..kgGgggggggRkgk",
  ".kgGggggggggkkgk",
  ".kggggKgggggggsk",
  "kkggggKggggwkkk.",
  "skgggKggGggkk...",
  "kskKKkKKKkgk....",
  ".kskkskkkskk....",
  "..kss.kk.kk.....",
  "...kk...........",
}

D.bat = {
  "................",
  "................",
  ".k............k.",
  "kpk..k....k..kpk",
  "kmpk.kpkkpk.kpmk",
  "kmppkkmppmkkppmk",
  "kpmppkppppkppmpk",
  "kpmppkypypkppmpk",
  "kppmpkppppkpmppk",
  ".kpmppwrrwppmpk.",
  ".kppmpkrrkpmppk.",
  ".kpkppkppkppkpk.",
  "..k.kpkppkpk.k..",
  ".....kkkkkk.....",
  "......k..k......",
  "................",
}


D.ooze = {
  "................",
  "................",
  "......kkkk......",
  "....kkllwlkk....",
  "...klwwlllllk...",
  "..klwllllllllk..",
  "..kllllllllllek.",
  ".klkwkllllkwkek.",
  ".klkkkllllkkkeek",
  "kllllllllllllelk",
  "kllelkkkkkklleek",
  "klllekrrrrkleeEk",
  "kelllekkkeleeeEk",
  "kEeelleeeleeeEEk",
  ".kEEeeeeeeeEEEk.",
  "..kkkkkkkkkkkk..",
}

-- a wobbling jelly with a seam down the middle, forever on the point of becoming two jellies
D.jelly = {
  "................",
  "................",
  "......kkkk......",
  "....kkCCwCkk....",
  "...kCCwwCCCck...",
  "..kCCwCCkCCCCk..",
  "..kCCCCCkCCCCk..",
  ".kCCkCCCkCCkCCk.",
  ".kCCkCCCkCCkCCk.",
  ".kCCCCCCkCCCCck.",
  ".kcCCCCCkCCCCck.",
  ".kccCCCCkCCCcck.",
  ".kBccccckccccBk.",
  "..kBBBBBkBBBBk..",
  "...kkkkkkkkkk...",
  "................",
}

D.imp = {
  "...k........k...",
  "...ky......yk...",
  "...kyk.kk.kyk...",
  "....kRkRRkRk....",
  ".k..kRRRRRRk..k.",
  "kmk.kkyRRykk.kmk",
  "kmmkrRRrrRRrkmmk",
  "kpmmkrwkkwrkmmpk",
  "kpkmkkrrrrkkmkpk",
  "kk.kkrRRRRrkk.kk",
  "...krkRRRRkrk...",
  "...ky.krrk.yk.k.",
  ".....krkkrk..kRk",
  "....krk..krk.krk",
  "...kkk....kkkrk.",
  ".........kkrrk..",
}

D.golem = {
  ".....kkkkkk.....",
  "...kkNNNNNNkk...",
  "...kNNnNNNNnk...",
  "...kNkkNNkkNk...",
  "...kNykNNykNk...",
  ".kkknNNNNNNnkkk.",
  "kNNNknkkkkknkNNk",
  "kNNnkknnnnnkNNnk",
  "kNnnkNNNnNNNkNnk",
  "kkkkNNNNkNNNnkkk",
  "kNNkNnNkkkNnnkNk",
  "kNNnknNNkNNntkNk",
  "kNnnknnNNnnntknk",
  "knnkkktttttkkknk",
  ".kkknNnk.knNnkk.",
  "...kkkkk.kkkkk..",
}

D.troll = {
  "................",
  "......kkkk......",
  "..kkkkGGGGkkkk..",
  ".kllekGGGGkelek.",
  "klleeKGGGGKeeeek",
  "kleekGGGGGGkeeEk",
  "keekGkkGGkkGkeEk",
  "kEkkGyrGGrykkkEk",
  "keEkGGgggGGGkeek",
  "keEkkggggggkkEek",
  "kEekwkgkkgkwkeEk",
  "kek.kwkkkkwk.kek",
  "kek.knnNnnnk.kek",
  "keekknnnnnnkkeek",
  "keeekggkkggkeeek",
  "kwkwkgggkgggkwkw",
}

D.wisp = {
  ".......kk.......",
  "......kCk.......",
  "......kCCk..k...",
  "...k.kCCCk.kCk..",
  "..kCkkCwCCkkCk..",
  "..kcCkCwwCCCk...",
  "..kcCCwwwwCCck..",
  ".kcCwkkwwkkwCck.",
  ".kcCwkkwwkkwCck.",
  ".kBcCwwwwwwCcBk.",
  "..kcCwwkkwwCck..",
  "..kBcCwkkwCcBk..",
  "...kBccCCccBk...",
  ".k..kkBccBkk....",
  "kck...kBBk...k..",
  ".k.....kk...kck.",
}

-- a wayside shrine: a carved standing stone with a glowing spiral, a candle either side
D.shrine = {
  ".....kkkkkk.....",
  "....kGGGGGGk....",
  "...kGwggggGKk...",
  "...kGgkkkkgKk...",
  "...kgkCCCCkKk...",
  "...kgkCkkCkKk...",
  "...kgkCkCCkKk...",
  "...kgkCkkkkKk...",
  ".y.kgkCCCCkKk.y.",
  "yRykggkkkkgKkyRy",
  ".wkkgggeeggKkkw.",
  "kwGkgeeggggKkGwk",
  "kKwkgggggelKkwKk",
  "kkkGGGGGGGGGGkkk",
  "kGggggggggggggKk",
  "kkkkkkkkkkkkkkkk",
}

D.potion_red = {
  "......kkk.......",
  ".....kNNnk......",
  ".....kNNnk......",
  "....kGGGGgk.....",
  ".....kGwgk......",
  ".....kGwgk......",
  "....kGGwGgk.....",
  "...kGwwGGGgk....",
  "..kGwGGGGGGgk...",
  "..kGRrrrrrpgk...",
  "..kGrwRrrrpgk...",
  "..kGrwrrrRpgk...",
  "..kGRrrrrppgk...",
  "...kGrrpppGk....",
  "....kggggkk.....",
  ".....kkkk.......",
}


D.mapscroll = {
  "..kkkkkkkkkkkk..",
  ".kNssssssssssnk.",
  ".knssssssssssNk.",
  "..ksBBsssnnssk..",
  "..ksssBsnNNnsk..",
  "..kssssBsnnsk...",
  "...ksssBssssk...",
  "...keesBBsssk...",
  "..keleessBssk...",
  "..kseesssBsssk..",
  "..kssssssBrsrk..",
  "..ksssssssBrsk..",
  "..ksssssssrsrk..",
  ".kNssssssssssnk.",
  ".knssssssssssNk.",
  "..kkkkkkkkkkkk..",
}




D.axe = {
  "......kkk.......",
  ".....kwwwk..kk..",
  "....kwGGGgkknNk.",
  "...kwGGGGggnNnk.",
  "...kwGGGGGGNnk..",
  "...kwGGGGgNngk..",
  "....kwGGgNnGGgk.",
  ".....kwGNnGGGGwk",
  "......kNngGGGGwk",
  ".....kNnkgGGGGwk",
  "....kNnk.kgGGwk.",
  "...kNnk...kwwk..",
  "..kNnk.....kk...",
  ".kyyk...........",
  ".kyk............",
  "..k.............",
}





local function recolor(rows, map)
  local out = {}
  for i, row in ipairs(rows) do
    out[i] = (row:gsub(".", function(ch) return map[ch] or ch end))
  end
  return out
end

D.potion_yellow = recolor(D.potion_red, { r = "y", R = "w", p = "R" })


-- Fantasy set: the hero, new monsters, bosses, the barred stairs, gear and chests.
D.player = {
  ".....kkkkkk.....",
  "....keeEEEEk....",
  "...keEEEEEEEk...",
  "..keEEEEEEEEEk..",
  "..keEEppppEEEk..",
  "..kEEpssssNEEk..",
  "..kEEskssksEEk..",
  "..kEEskssksEEk..",
  "...kEssssNsEk...",
  "..keEEyyyyEEEk..",
  ".keEENNyyNnEEEk.",
  ".kEEkNnNNnNkEEk.",
  ".kssktttyttkssk.",
  "..kkkNNnkNnkkk..",
  "....kBBbkBbk....",
  ".....kkk.kk.....",
}
D.goblin = {
  "................",
  ".....kkkkkk.....",
  ".kk.keelleek.kk.",
  ".klkeeleeeeeklk.",
  ".kEeeeeeeeeeeEk.",
  "..kEkyreeyrkEk..",
  "...kekkeekkek...",
  "....keeeeeek..kk",
  "....kwkkkkwk.kGk",
  ".....kEEEEk..kGk",
  "...kkNnnnnNkkGgk",
  "..kekNNnnnNkegk.",
  "..kEknyynnnkenk.",
  "...kknnnnnEkkk..",
  "....kek..kek....",
  "...kkEk..kEkk...",
}
D.archer = {
  "....kkkkkk......",
  "...kwwwwwGk.....",
  "...kwwwwwGk.kk..",
  "...kkkwkkGkkNNk.",
  "...kRkwkRGkwkkNk",
  "....kwkwGk.w.kNk",
  "....kGkGkkkw..kN",
  "..kkkkgkkGkw..kN",
  ".kwwGwwwGwwwGGkN",
  ".kwkkGgGkkkw.kkN",
  ".kwGkwwGk..w..kN",
  "..kGkkgk...w.kNk",
  "...kwwGwGk.wkkNk",
  "...kwkkkwk.kNNk.",
  "...kwk.kwk..kk..",
  "..kwwk.kwwk.....",
}
-- a little long-eared thief in a purple hood, with a sack for your things
D.snatchling = {
  ".kk..........kk.",
  "kelk..kkkk..kekk",
  "keelkkmmmpkkeEk.",
  ".keekmmmmmpkEk..",
  "..kkmmkkkkmpk...",
  "...kmkeeeEkpk...",
  "...kkyyeEyykk...",
  "...kekyeEkyEk...",
  "....keekEeEk....",
  "....kkwwwwkkkk..",
  "...kmmkkkkppkNk.",
  "..kekmyymmpkNNnk",
  "..kelkmmmppkNynk",
  "...kk.kmppkkNNnk",
  "....kelk.keEknnk",
  "...kkkkk.kkkkkk.",
}
D.kobold = {
  "................",
  "..k..........k..",
  ".kyk.kkkkkk.kyk.",
  ".kNykRyyRRRkyNk.",
  "..kkRyRRRRRrkk..",
  "...kRkkRRkkrk...",
  "...kRkyRRykrk...",
  "...kRRRyRRRrk.k.",
  "....kRkRRkrk.kwk",
  "....kwrrrrwk.kGk",
  "..kkKkwkkwkKkkGk",
  ".kRkgKKKKKKkkNNN",
  ".kRRkKnnynnKkRRk",
  "..kk.kgKKKKk.kk.",
  "....kRRkkrrk....",
  "...kyRRk.kyrrk..",
}
D.boss_warlord = {
  "..k..k.kk.k..k..",
  ".kykkykyykykkyk.",
  ".kyykyyryyykyRk.",
  ".kkyyyyyyyyyRkk.",
  "kelkeeeeeeeekeEk",
  "keekkkeeeekkkeEk",
  ".kkerkyeeykreEk.",
  "..keeeelEeeeEk..",
  "..kekwkkkkwkEkkk",
  ".kkkEwrrrrwEkkGk",
  "krrkkkkkkkkkkwGk",
  "krrrkGggggGkekwG",
  ".krkeygyygykeekk",
  ".krkkKggggKkkNk.",
  ".krkknnkknnk.kNk",
  "..kkkkkkkkkkk.k.",
}
D.boss_ogre = {
  ".....kkkkkk.....",
  "...kkNNsNNnkk...",
  "..kNkNsNNNnkNk..",
  "..kNkkkNNkkknk..",
  "...kNrykkyrnk...",
  "...kNNNnnNNnk...",
  "..kkNwkkkkwnkkk.",
  ".kNNkwnnnnwkNNnk",
  "kNsNNkkkkkkNNNnk",
  "kNNkNNsNNNNnkNnk",
  "kNnkNsNNNNnnkNnk",
  "kNnkkNNNNnnkkNnk",
  "kNNkgrrgrrgKkNnk",
  ".kkkKrrrrrrKkkk.",
  "...kNNnkkNNnk...",
  "..kwNwkk.kwNwk..",
}
D.boss_banshee = {
  "...k.kkkkkk.k...",
  "..kGkwwwwGGkGk..",
  ".kGkwwwwwwGGkGk.",
  ".kGwkkwwwkkGgGk.",
  "kGGwkCkwkCkGggGk",
  "kGwwwkwwwkwGGgGk",
  ".kGGwwkkkwGGgGk.",
  "kGkGwkrrrkGgkgGk",
  "kGkkGkrrrkgkkGk.",
  ".kk.kGkkkgk..k..",
  "kwkkCCGGgcCkkkk.",
  "kwCCCCCCCCcCCCwk",
  ".kkkCwCCCcckkkk.",
  "...kCwCCCcck....",
  "...kCCkCCkck....",
  "....kk.kkkck....",
}
-- the Landlord (floor 15): bald, moustached, aproned, a tankard in one fist and a bung mallet
-- in the other
D.boss_landlord = {
  ".....kkkkkk.....",
  "....ksssssNk....",
  "...kswsssssNk...",
  "..kssssssssNNk..",
  "..ksnnssssnnNk..",
  "..kswkssssksNk..",
  "..krRsNNNsRrNk..",
  ".knnNNnsnNNnnnk.",
  ".knknnkkknnnknk.",
  "kwwkrNsssNrkkNNk",
  "kyyrRwwwwwrrkNnk",
  "kyysRwwwwGrrrnnk",
  "kyysrwwwwGrkssk.",
  ".kkkKwwwGGKkkk..",
  "...knnkkknnk....",
  "....kk...kk.....",
}
-- the Kelpie (floor 18): a black horse's head and neck out of the water, weed for a mane
D.boss_kelpie = {
  "......k...k.....",
  ".....kek.kEk....",
  "....keEEkEEk....",
  "...kEEKKKKEEk...",
  "..kKKgKKKKKlEk..",
  ".kKgKKCCKKKEEk..",
  "kgKKKKkCKKKKleEk",
  "kKkKKKKKgKKKElEk",
  "kKKKKKkkKKKKKeEk",
  ".kkwkkkgKKKKElk.",
  "...k..kKgKKKKeEk",
  ".....kgKKKKKKElk",
  "..c.kgKgKKKKKKEk",
  ".CckKKKKKgKKKKkc",
  "cAcCAcCCAcCCAcCA",
  ".AAcAAAcAAAcAAA.",
}
-- the suit of armour in some vaults: standing there, and with something behind the visor
D.warden = {
  ".....kkkkkk.....",
  "....kGGwGggk....",
  "....kGwGGggk....",
  "....kkkkkkkk....",
  "....kkCkkCkk.kk.",
  "....kGkkkkgkkGwk",
  "..kkkGgkkggkkwGk",
  ".kGGkkkkkkkkkwGk",
  "kGwGggGyygggkwGk",
  "kGGgkGgyygKkkwGk",
  "kgGkkGggggKkgwGk",
  ".kkGkkgggKk.nyyn",
  ".kGgknnyynnkkggk",
  "..kkkGgkkgKk.nn.",
  "...kGGgk.kggk.yk",
  "...kkkkk.kkkkk..",
}
D.warden_still = recolor(D.warden, { C = "K" })
-- a won run's mark in the Hall of Legends
D.crown = {
  "................",
  "................",
  "................",
  ".......kk.......",
  "......kyyk......",
  "..kk..kyyk..kk..",
  ".kyyk.kyyk.kyyk.",
  ".kyyykyyyykyyyk.",
  ".kyyyyyyyyyyyyk.",
  ".kyyyyyyyyyyyRk.",
  ".kyrryyccyyrryk.",
  ".kyrryyccyyrrRk.",
  ".kyyyyyyyyyyRRk.",
  ".kkkkkkkkkkkkkk.",
  "................",
  "................",
}
D.grate = {
  "GGGGGGGGGGGGGGGG",
  "GggggggggggggggK",
  "GgkGgkkGgkkGgkgK",
  "GgkGgkkGgkkGgkgK",
  "GgGGGGGGGGGGGGgK",
  "GgggggggggggggGK",
  "GgkGgkkGgkkGgkgK",
  "GgkGgkkyykkGgkgK",
  "GgkGgkyRRykGgkgK",
  "GgGGGGyyyyGGGGgK",
  "GggggNykkyNggggK",
  "GgkGgNyyyyNGgkgK",
  "GgkGgknnnnkGgkgK",
  "GgkGgkkGgkkGgkgK",
  "GggggggggggggggK",
  "gKKKKKKKKKKKKKKK",
}
D.club = {
  "...........kkk..",
  ".........kkNNnk.",
  "........kNNsNNnk",
  ".......kNNGNNnnk",
  "......kNsNNnNnnk",
  "......kNNNnNGnk.",
  ".....kNNnNNnnk..",
  ".....kNNNnnnk...",
  "....kNNnnnkk....",
  "....kNnnkk......",
  "...kNnnk........",
  "..ktTtk.........",
  ".ktTtk..........",
  "knntk...........",
  "knnk............",
  ".kk.............",
}
D.sword = {
  "............kk..",
  "...........kwwk.",
  "..........kwwGgk",
  ".........kwwGgk.",
  "........kwwGgk..",
  "...k...kwwGgk...",
  "..kGk.kwwGgk....",
  "..kGGkwwGgk.....",
  "...kGGwGgk......",
  "....kGGgk.......",
  "...knNGGk.......",
  "..knNnkGGk......",
  ".kGGnk.kk.......",
  ".kGgk...........",
  "..kk............",
  "................",
}
D.mace = {
  ".........kk.kk..",
  ".......kkGGkGGk.",
  "......kGGwGkGGgk",
  "......kGwwGGGgk.",
  "......kkGGGGgkk.",
  ".....kGGwGGgGGgk",
  ".....kGGGGgGGggk",
  "......kGGggGgkk.",
  "......kggkkgggk.",
  ".....kyNgkkggk..",
  "....knNyk..kk...",
  "...knNnk........",
  "..knNnk.........",
  ".krrnk..........",
  ".krrk...........",
  "..kk............",
}
D.scroll = {
  "...kkkkkkkkkk...",
  "..knNNNNNNNNnk..",
  ".kyNNyNNNNyNNyk.",
  ".kynnnnnnnnnnyk.",
  "..kkwwwwwwwGkk..",
  "...kwBBwBBwGk...",
  "...kwwwwwwwGk...",
  "...kwBwBBBwGk...",
  "...kwwwwwwwGk...",
  "...kwBBBwBwGk...",
  "...kwwwrrwwGk...",
  "..kkwwwrrwwGkk..",
  ".kyNNNNNNNNNNyk.",
  ".kynnyNNNNynnyk.",
  "..knnnnnnnnnnk..",
  "...kkkkkkkkkk...",
}
D.jerkin = {
  "...kk......kk...",
  "..kNsk....ksNk..",
  "..kNNskkkksNNk..",
  ".knNNNsyysNNNnk.",
  ".knNNNNyyNNNNnk.",
  ".knNnNNnnNNnNnk.",
  "..kNNnNnnNnNNk..",
  "..kNnNNyyNNnNk..",
  "..kNNnNnnNnNNk..",
  "..kNnNNnnNNnNk..",
  "..kNNnNyyNnNNk..",
  "..kNnNNnnNNnNk..",
  ".knNNnNnnNnNNnk.",
  ".knnnnnnnnnnnnk.",
  "..kkkkkkkkkkkk..",
  "................",
}
D.leather = {
  "....kk....kk....",
  "..kkNnk..knnkk..",
  ".kNNnnnkknnnNNk.",
  "kNNNnnnnnnnnNNNk",
  "kNyNnNnnnnntNyNk",
  "knNnnNnnnnntnNnk",
  "knnknnNnnNntknnk",
  ".kkknNnNNnntkkk.",
  "...knNnnnnntk...",
  "...knnNnnNntk...",
  "...ktttyytttk...",
  "...ktttyytttk...",
  "..knNnNnnNnntk..",
  "..knNnNntNnntk..",
  "..knNkntkNnktk..",
  "...kk.kk.kk.k...",
}
D.chainmail = {
  ".....kk..kk.....",
  "...kkGgkkGgkk...",
  "..kGwGgGGgGggk..",
  ".kGwGgGgGgGgGgk.",
  "kGwGgwgGgGgGggKk",
  "kgGgGgwgGgGgGgKk",
  "kGgKGgGgGgGKGgKk",
  "knnkgGgGgGgKknnk",
  ".kkkGgGgGgGKkkk.",
  "...knnnyynnnk...",
  "...kGwGgGgGKk...",
  "..kGwGgGgGgGKk..",
  "..kgGgGggGgGKk..",
  "..kGgGgkkGgGKk..",
  "..kGgGk..kGgKk..",
  "...kkk....kkk...",
}
local CHEST = {
  "................",
  "................",
  "....kkkkkkkk....",
  "...kXXXXXXXXk...",
  "..kXMXXXXXXMXk..",
  ".kXXMXXXXXXMXxk.",
  ".kXXRXXXXXXRxxk.",
  ".kXxRxxxxxxRxxk.",
  ".kMMRMkkkkMRMMk.",
  ".kRRRRkyykRRRRk.",
  ".kXXMXkykkXMXxk.",
  ".kXXRXXXXXXRxxk.",
  ".kXxRxxxxxxRxxk.",
  ".kxxRxxxxxxRxxk.",
  ".kRRRRRRRRRRRRk.",
  "..kkkkkkkkkkkk..",
}
D.chest_wood = recolor(CHEST, { X = "N", x = "n", R = "g", M = "G" })
D.chest_iron = recolor(CHEST, { X = "G", x = "g", R = "K", M = "g" })
D.chest_gold = recolor(CHEST, { X = "y", x = "R", R = "r", M = "r" })
-- the same chests with the lid thrown back and the treasure catching the light (chest reveal)
local CHEST_OPEN = {
  "...kkkkkkkkkk...",
  "..kXXXXXXXXXXk..",
  ".kXMKKKKKKKKMxk.",
  ".kXRKKKKKKKKRxk.",
  ".kXRKKKKKKKKRxk.",
  ".kxRKKywwyKKRxk.",
  ".kxRywyyyywyRxk.",
  ".kyyywyyrywyyyk.",
  ".kMMRMkkkkMRMMk.",
  ".kRRRRkyykRRRRk.",
  ".kXXMXkykkXMXxk.",
  ".kXXRXXXXXXRxxk.",
  ".kXxRxxxxxxRxxk.",
  ".kxxRxxxxxxRxxk.",
  ".kRRRRRRRRRRRRk.",
  "..kkkkkkkkkkkk..",
}
D.chest_wood_open = recolor(CHEST_OPEN, { X = "N", x = "n", R = "g", M = "G" })
D.chest_iron_open = recolor(CHEST_OPEN, { X = "G", x = "g", R = "K", M = "g" })
D.chest_gold_open = recolor(CHEST_OPEN, { X = "y", x = "R", R = "r", M = "r" })
-- Mother Gannet, the wandering merchant: hood, apron, and a pack as tall as she is
D.merchant = {
  "....kkkkkk..kk..",
  "...kpmppppkkNNk.",
  "..kpmppppppNNNNk",
  "..kppssssppNyNNk",
  "..kpsssssspNNNnk",
  "..kpskssksprGrnk",
  "..kpRssssRpNNNnk",
  "...kGssNsGkNNNnk",
  "..kpmGkkGmpNnNnk",
  ".kpmmyyyymmpNNnk",
  ".kmmmmwwmmmmNNnk",
  ".kssmwwwwmssnnk.",
  "..kkmwwwwmpknk..",
  "...kmmwwmppkk...",
  "...knnkknnk.....",
  "....kk..kk......",
}
-- the gods of the wayside shrines, one emblem each ("god_" and the blessing's id, src/core/blessings.lua)
D.god_anvil = {
  ".....yyyyyy.....",
  "....y......y....",
  ".....yyyyyy.....",
  "................",
  "kkkkkkkkkkkkkkk.",
  "kGwwwwwwwwwwwGk.",
  ".kGGGGGGGGGGGgk.",
  "..kkgggggggggk..",
  "....kkggggKk....",
  ".....kgggKk.....",
  ".....kgggKk.....",
  "....kGgggKKk....",
  "...kGGggggKKk...",
  "..kGGgggggggKk..",
  "..kKKKKKKKKKKk..",
  "..kkkkkkkkkkkk..",
}
D.god_ember = {
  ".....kkkkkk.....",
  "...kkppppppkk...",
  "..kpmppppppmpk..",
  "..kppkkkkkkppk..",
  ".kppkkRRRRkkppk.",
  ".kpkkRyyyyRkkpk.",
  ".kpkRyywwyyRkpk.",
  ".kpkRywwwwyRkpk.",
  ".kpkRyywwyyRkpk.",
  ".kpkkRyyyyRkkpk.",
  ".kppkkRRRRkkppk.",
  ".kpppkkrrkkpppk.",
  ".kppppkkkkppppk.",
  "kppmpppppppmpppk",
  "kpppmpppppmppppk",
  "kkkkkkkkkkkkkkkk",
}
D.god_hound = {
  ".kk..........kk.",
  "kNnk........knNk",
  "kNnnkkkkkkkknnNk",
  "kNnNNNNNNNNNNnNk",
  "kNnNNNNNNNNNNnNk",
  ".kkNykNNNNkyNkk.",
  "..kNkkNNNNkkNk..",
  "..kNNNNssNNNNk..",
  "..kNNsskkssNNk..",
  ".kNssskkkksssNk.",
  ".kskssskksssksk.",
  ".kskwkwkkwkwksk.",
  ".ksskwkwwkwkssk.",
  "..ksskrrrrkssk..",
  "...kkskrrkskk...",
  ".....kkkkkk.....",
}
D.god_hungry = {
  "..........kkk...",
  ".........kGwGk..",
  ".........kGGgk..",
  ".........kGgk...",
  "........kGgk....",
  ".......kGgk.....",
  "kkkkkkkGgkkkkkk.",
  "kyyyyykgkyyyyyyk",
  "kyNkkkkkkkkkkNnk",
  ".kNNNNNNNNNNNnk.",
  ".kNsNNNNNNNNnnk.",
  "..kNsNNNNNNnnk..",
  "...kNNNNNnnnk...",
  "....kkNnnnkk....",
  "...kNNNNnnnnk...",
  "...kkkkkkkkkk...",
}
D.god_miser = {
  "....kk.kk.kk....",
  "...kNNkNNkNNk...",
  "....kNNNNNNk....",
  ".....kyyyyk.....",
  "....kyNNNNnk....",
  "...kNNNNNNNnk...",
  "..kNsNkkkkNNnk..",
  ".kNsNkGkkGkNnnk.",
  ".kNNNkGkkGkNnnk.",
  "kNsNkyyyyyykNnnk",
  "kNNNkyywkyNkNnnk",
  "kNNNkyykkyNkNnnk",
  "kNNNkyNNNNNknnnk",
  ".kNNNkkkkkknnnk.",
  "..kknnnnnnnnkk..",
  "....kkkkkkkk....",
}
D.god_pilgrim = {
  ".....kkkkk......",
  "...kkGGGGGkk.kk.",
  "..kGGggggggkkNnk",
  "..kGgkkkkkggkNnk",
  ".kGgkkkkkkkgkNnk",
  ".kGgkCkkkCkgkNnk",
  ".kGgkkkkkkkgkNnk",
  ".kGggkkkkkggkNnk",
  "..kGggkkkggKkNnk",
  ".kGGgggggggKKNnk",
  "kGGgggwggggKgNnk",
  "kGggggwgggggsNnk",
  "kGgggggggggKkNnk",
  "kGggggggggKKkNnk",
  "kGgggggggKKKkNnk",
  "kkkkkkkkkkkkkkkk",
}
D.god_moth = {
  "....k......k....",
  ".....k....k.....",
  "kkk...kkkk...kkk",
  "kwGkk.kwwk.kkGwk",
  "kwwGGkkwwkkGGwwk",
  "kGwykGksskGkywGk",
  "kGwkcwkwwkwckwGk",
  ".kGwwwkNNkwwwGk.",
  "..kGGGkwwkGGGk..",
  "...kkkkNNkkkk...",
  "..kGwGkwwkGwGk..",
  ".kGwywkNNkwywGk.",
  ".kGwwGkwwkGwwGk.",
  "..kGGk.kk.kGGk..",
  "...kk......kk...",
  "................",
}
D.god_bell = {
  "......kkkk......",
  ".....kNkkNk.....",
  "......kyyk......",
  "....kkyyyNkk....",
  "...kywyyyyNNk...",
  "...kywyyyyNNk...",
  "cc.kywyyyyNNk.cc",
  "AAckywyyyyNNkcAA",
  "aAAkOooooExxkAAa",
  "aaakOoooooExkaaa",
  "aCkOooooooExxkaa",
  "akOOoooooooExxka",
  "akooooooooooExka",
  "aakkkkkyNkkkkkCa",
  "aaaaaakyNkaaaaaa",
  ".aaaaaakkaaaaaa.",
}

-- doors: shut (blocks sight), and open (the leaf swung back against the frame)
D.door = {
  "GGGGGGGGGGGGGGGG",
  "gggKkkkkkkkkKggg",
  "ggKkNNnNNnNNkKgg",
  "gKkNNNnNNnNNNkKg",
  "KkGGggKNNnNNNnkK",
  "KkGkkkkNNnNnNnkK",
  "KkNNNnkNNnNNNnkK",
  "KkNNNnNNNnkkNnkK",
  "KkNnNnNNNkGgknkK",
  "KkNNNnNnNkgkKnkK",
  "KkNNNnNNNkGgknkK",
  "KkGGggKNNnkkNnkK",
  "KkGkkkkNnnNNNnkK",
  "KkNNNnkNNnNNNnkK",
  "KknnnnnnnnnnnnkK",
  "kkkkkkkkkkkkkkkk",
}
D.door_open = {
  "GGGGGGGGGGGGGGGG",
  "ggggKkkkkkkkKggg",
  "gggKkNkdddddkKgg",
  "ggKkNNkfffffdkKg",
  "gKkNNNkffFfffdkK",
  "gKkKKKkfffffffkK",
  "gKkNNNkfffffffkK",
  "gKkNNNkffffFffkK",
  "gKkNyNkfffffffkK",
  "gKkNyNkfffffffkK",
  "gKkNNNkfFffffdkK",
  "gKkKKKkfffffffkK",
  "gKkNNNkfffffffkK",
  "gKkNNkfffffFffkK",
  "gKkNkdddddddddkK",
  "kkkkkkkkkkkkkkkk",
}
-- a feat medal for the feat gallery (drawn dark while the feat is still to be earned)
D.medal = {
  "................",
  "....rr....rr....",
  "....rRr..rRr....",
  ".....rRrrRr.....",
  "......rRRr......",
  "......kkkk......",
  ".....kyyyyk.....",
  "....kyywyyyk....",
  "....kywyyyRk....",
  "....kyyyyyRk....",
  "....kyyyyRRk....",
  ".....kyRRRk.....",
  "......kkkk......",
  "................",
  "................",
  "................",
}
-- gear for the helmet, shield, ring and amulet slots
D.cap = {
  "......kkkk......",
  "....kkNNNNkk....",
  "...kNNNNnnnnk...",
  "..kNssNnNNnnnk..",
  "..kNsNNnNNNnnk..",
  ".kNNNNNnNNNNnnk.",
  ".kNNNNNnNNNNnnk.",
  ".kttyttttttyttk.",
  ".kttttttttttttk.",
  ".kNNnkkkkkkNnnk.",
  ".kNNnk....kNnnk.",
  "..kNnk....kNnk..",
  "...kyk....kyk...",
  "....k......k....",
  "................",
  "................",
}
D.helm = {
  ".........kk.....",
  ".......kkrrk....",
  ".....kkRRrrrk...",
  "....kGGRrrgrrk..",
  "...kGwGGGGggrk..",
  "..kGwGGGGGgggk..",
  "..kGwGGGGGGggk..",
  "..kyyyyyyyyyyk..",
  "...kkkkGgkkkk...",
  "..kGGGGGgGgggk..",
  "..kGwGkGgkGggk..",
  "..kGwGGGgGgggk..",
  "..kGwGkGgkGggk..",
  "...kGGGGggggk...",
  "....kkGGggkk....",
  "......kkkk......",
}
D.horned_helm = {
  "................",
  "kk............kk",
  "kwk..........kwk",
  "kwGk........kGwk",
  "kwwGk......kGwwk",
  ".kwwGkkkkkkGwwk.",
  "..kkwGGGGGGwkk..",
  "...kGGwGGGGgk...",
  "..kGGwGGGGGGgk..",
  "..kGGGGGGGGGgk..",
  "..kGkkkkkkkkgk..",
  "..kGGGGGGGGGgk..",
  "..knNNNNNNNNnk..",
  "..kkkkkkkkkkkk..",
  "................",
  "................",
}
D.buckler = {
  ".....kkkkkk.....",
  "...kkGGGGGGkk...",
  "..kGGwNNNNGGgk..",
  ".kGwNNNnNNNNggk.",
  ".kGNNNNnNNNNngk.",
  "kGwNyNNnNNNyNngk",
  "kGNNNNGGGGNNNngk",
  "kGNNNGwwGGgNNngk",
  "kGnnnGwGGggnnngk",
  "kGNNNGGGgggNNngk",
  "kGNNNNggggNNnngk",
  ".kGNyNNnNNNyngk.",
  ".kGNNNNnNNNnngk.",
  "..kgGNNnNNnggk..",
  "...kkggggggkk...",
  ".....kkkkkk.....",
}
D.kite_shield = {
  "..kkkkkkkkkkkk..",
  ".kGwwwwwwwwGGgk.",
  ".kwcBBBGgBBBbgk.",
  ".kwBBBBGgBBBbgk.",
  ".kwBBByyyyBBbgk.",
  ".kwBByyGgyyBbgk.",
  ".kwGGyGwggyGggk.",
  ".kwggygggKyKKgk.",
  ".kwBByyGgyyBbgk.",
  "..kwBByyyyBBgk..",
  "..kwBBBGgBBbgk..",
  "...kwBBGgBbgk...",
  "...kGBBGgBbgk...",
  "....kGBGgbgk....",
  ".....kGGggk.....",
  "......kkkk......",
}
D.tower_shield = {
  "...kkkkkkkkkk...",
  "..kgGGGGGGGGgk..",
  "..kGNsnNsnNNgk..",
  "..kGNNnNNnNngk..",
  "..kGGGGGGGwngk..",
  "..kGggggggNngk..",
  "..kGNNnNNnNngk..",
  "..kGNsnNNnyngk..",
  "..kGNNnNNyNygk..",
  "..kGNNnNNnyngk..",
  "..kGGGGGGGwngk..",
  "..kGggggggNngk..",
  "..kGNNnNNnNngk..",
  "..kGNNnNNnNngk..",
  "..kggggggggggk..",
  "...kkkkkkkkkk...",
}
local RING = {
  "......kkkk......",
  ".....kxXXxk.....",
  "....kxXwwXxk....",
  "....kXXwXXxk....",
  ".....kxXXxk.....",
  "....kyyNNyNk....",
  "...kyykkkkNNk...",
  "..kywk....kyNk..",
  "..kywk....kyNk..",
  "..kyyk....kyNk..",
  "..kyyk....kNNk..",
  "...kyykkkkyNk...",
  "....kyyyyNNk....",
  ".....kyNNNk.....",
  "......kkkk......",
  "................",
}
D.ring_blue = recolor(RING, { X = "c", x = "B" })
D.ring_red = recolor(RING, { X = "R", x = "r" })
D.ring_green = recolor(RING, { X = "l", x = "e", y = "E", N = "o" })
local AMULET = {
  "..kk........kk..",
  ".kGgk......kGgk.",
  "..kgGk....kGgk..",
  "...kGk....kgk...",
  "...kgGk..kGgk...",
  "....kGgkkgGk....",
  ".....kgyygk.....",
  "....kkyNNykk....",
  "...kywXXXXyNk...",
  "..kywXwwXXxyNk..",
  "..kyXXwXXXxxNk..",
  "..kyXXXXXxxxNk..",
  "..kyNXXXxxxNnk..",
  "...kyNxxxxNnk...",
  "....kkyNNnkk....",
  "......kkkk......",
}
D.amulet_red = recolor(AMULET, { X = "R", x = "r" })
D.amulet_green = recolor(AMULET, { X = "l", x = "e", y = "N", N = "n", G = "N", g = "n" })
D.wolf_tooth = {
  "..kk........kk..",
  ".kNnk......kNnk.",
  "..knNk....kNnk..",
  "...kNk....knk...",
  "...knNk..kNnk...",
  "....kNnkknNk....",
  ".....kGwGgk.....",
  "....kGGggggk....",
  "....kkwwwGkk....",
  ".....kwwwGgk....",
  ".....kwwwGgk....",
  ".....kwwGGk.....",
  "......kwGgk.....",
  "......kwGk......",
  ".......kGk......",
  "........k.......",
}

-- throwables: a knife balanced for throwing (cord-wrapped grip, ring pommel) and a flask of lamp
-- oil with a lit rag for a stopper
D.throwing_knife = {
  ".............kk.",
  "............kwwk",
  "...........kwwGk",
  "..........kwwGk.",
  ".........kwwGk..",
  "........kwwGk...",
  ".......kwwGk....",
  "......kwwGk.....",
  "...kk.kwGk......",
  "...kykkgk.......",
  "....kyyk........",
  "...krnkyk.......",
  "..knrkkyk.......",
  ".krnk..k........",
  "kyyk............",
  ".kk.............",
}
D.oil_flask = {
  ".......kk.......",
  "......kywk......",
  ".....kyRyk......",
  "......kRwk......",
  "......kwGk......",
  ".....kNNNnk.....",
  "......kGgk......",
  ".....kkGgkk.....",
  "....kGyyRRgk....",
  "...kGwyyyRRgk...",
  "...kGwyyyRRgk...",
  "...kGyyyRRRgk...",
  "...kGyyRRRngk...",
  "....kGRRRngk....",
  ".....kggggk.....",
  "......kkkk......",
}

-- more weapons and armour
D.dagger = {
  "................",
  "................",
  "...........k....",
  "..........kwk...",
  ".........kwGk...",
  "...k....kwGgk...",
  "..kyk..kwGgk....",
  "..kyykkwGgk.....",
  "...kyywGgk......",
  "....kyygk.......",
  "...knNyyk.......",
  "..knNnkyyk......",
  ".krrnk.kk.......",
  ".krrk...........",
  "..kk............",
  "................",
}
D.spear = {
  "...........kkkk.",
  ".........kkwwwwk",
  "........kwwwGGgk",
  "........kwwGGggk",
  "........kwGGggk.",
  "........kwGggk..",
  ".......krRgkk...",
  "......krNrk.....",
  ".....knNrrk.....",
  "....knNkkrk.....",
  "...knNk..k......",
  "..knNk..........",
  ".knNk...........",
  "kgNk............",
  "kggk............",
  ".kk.............",
}
D.longsword = {
  "............kkk.",
  "...........kwwwk",
  "..........kwwGwk",
  ".........kwwGggk",
  "........kwwGggk.",
  "..k....kwwGggk..",
  ".kyk..kwwGggk...",
  ".kyykkwwGggk....",
  "..kyywwGggk.....",
  "...kyyGggk......",
  "...kcyygk.......",
  "..kbBkyyyk......",
  ".kbBk.kkyk......",
  "kyybk...k.......",
  "kryk............",
  ".kk.............",
}
D.warhammer = {
  "......kk........",
  ".....kGGkk......",
  "....kGwwGGkk....",
  "...kGwwGGGGgk...",
  "...kGwGGGGGggk..",
  "....kGGGGGgGggk.",
  ".....kyGGgGGggk.",
  ".....kNyGgGgggk.",
  "....kNnyygGggk..",
  "...kNnkkkgggk...",
  "..kNnk...kgk....",
  ".kNnk.....k.....",
  "krrnk...........",
  "krrk............",
  ".kk.............",
  "................",
}
D.scale_mail = {
  ".....kk..kk.....",
  "...kkyykkyykk...",
  "..keEyyyyyyEek..",
  ".kEleElElElEeEk.",
  "klElElElElElElEk",
  "kEeEeEeEeEeEeEEk",
  "klEklElElElEklEk",
  "kEEkEeEeEeEEkEEk",
  ".kkklElElElEkkk.",
  "...kEeEeEeEEk...",
  "...knnnyynnnk...",
  "...klElElElEk...",
  "..keEeEeEeEeEk..",
  "..klElElElElEk..",
  "..kEkEkEEkEkEk..",
  "...k.k.kk.k.k...",
}
D.plate = {
  ".....kkkkkk.....",
  "..kkkgGyyGgkkk..",
  ".kGGgkGGGGkgGgk.",
  "kGwGGgwGGggGGGgk",
  "kwwGGgwGGggwGGgk",
  "kGGGgwGGGGggGggk",
  "kyyygwGGGGggyyyk",
  "kgGgkGwGGggkgGgk",
  ".kkkkGwGGggkkkk.",
  "....kyyyyyyk....",
  "...kGwGGGGggk...",
  "..kGwGgGGgGggk..",
  "..kGwgkGGkGGgk..",
  "..kyyykyykyyyk..",
  "...kkk.kk.kkk...",
  "................",
}

-- status effect icons (src/core/status.lua): a drop of venom, a flame, a ring of stars
D.st_poison = {
  ".......kk.......",
  "......kllk......",
  "......klek......",
  ".....klleek.....",
  ".....kwleek.....",
  "....kwlleeek....",
  "....kwleeeek....",
  "...klleeeeeEk...",
  "...klleeeeeEk...",
  "...kleeeeeeEk...",
  "...kleeeeeEEk...",
  "....keeeeeEk..k.",
  "....kEeeeEEk.klk",
  ".....kkEEkk..kek",
  ".......kk.....k.",
  "................",
}
D.st_fire = {
  "........k.......",
  ".......kyk......",
  ".......kyk...k..",
  "..k...kyRk..kyk.",
  ".kyk..kyRRk.kyk.",
  ".kyk.kyRRRk.kRk.",
  ".kRk.kyRRrk.kRk.",
  "kRRkkyRRRrkkRRk.",
  "kRRRkyRRrrkRRrk.",
  "kRyRRyyRRrrRRrk.",
  "kRyyRywyRRrRrrk.",
  "kRyyywwyyRRRrrk.",
  ".kRyywwwyyRRrk..",
  ".kRRyywwyyRrrk..",
  "..kRRyyyyRrrk...",
  "...kkkkkkkkk....",
}
D.st_stun = {
  "................",
  "......k.........",
  ".....kyk........",
  "..kkkkykkkk.....",
  "...kyyyyyk......",
  "....kyyyk....k..",
  "...kyk.kyk..kwk.",
  "...kk...kk.kwwwk",
  "............kwk.",
  "...k.........k..",
  "..kyk...........",
  ".kyyyk......k...",
  "..kyk......kyk..",
  "...k......kyyyk.",
  "...........kyk..",
  "............k...",
}

-- a spore drift, tile by tile (drawn see-through), src/core/drift.lua
D.drift_puff = {
  "......llll......",
  "...l.llllll.....",
  "..lllllllllll...",
  ".llllllyllllll..",
  ".lllllllllllllll",
  "llylllllllllllll",
  "llllllllllllylll",
  "llllllleelllllll",
  "llllllllllllllll",
  "lllllllllllllll.",
  ".lllyllllllllll.",
  ".llllllllleelll.",
  "..llllllllllll..",
  "...lllllllll....",
  ".....lllll..l...",
  "................",
}
D.drift_puff2 = {
  "................",
  "...l...lllll....",
  ".....lllllllll..",
  "...lllllllllll..",
  "..lllllllylllll.",
  ".llllllllllllll.",
  "lllllllllllllll.",
  "lllyllllllllllll",
  "llllllllllllllll",
  "llllleellllyllll",
  ".lllllllllllllll",
  ".lllllllllllll..",
  "..lllyllllllll..",
  "...llllllllll...",
  ".....lllll......",
  "..........l.....",
}

-- traps, once found (drawn over the floor): a plate of spikes, a glowing rune, a wooden hatch
D.trap_spikes = {
  "................",
  ".kkkkkkkkkkkkkk.",
  ".kgGGGGGGGGGGgk.",
  ".kGKKKKKKKKKKKk.",
  ".kGKwKKKwKKKwKk.",
  ".kGkwGkkwGkkwGk.",
  ".kGkGgkkGgkkGgk.",
  ".kGKkkKKkkKKkkk.",
  ".kGKKKwKKKwKKKk.",
  ".kGKKkwrkkwGkKk.",
  ".kGKKkrgkkGgkKk.",
  ".kGKwKkkwKkkwKk.",
  ".kGkwGkkwGkkwGk.",
  ".kgkGgkkGgkkGgk.",
  ".kkkkkkkkkkkkkk.",
  "................",
}
D.trap_rune = {
  "................",
  ".....mmmmmm.....",
  "...mm..pp..mm...",
  "..m...p..p...m..",
  "..m....CC....m..",
  ".m...CC..CC..pm.",
  ".mp.C..CC..C.pm.",
  ".m.C..CwwC..C.m.",
  ".m..C.CwwC.C..m.",
  ".mp..C.CC.C..pm.",
  ".mp...CCCC...pm.",
  "..m....CC....m..",
  "..m...p..p...m..",
  "...mm..pp..mm...",
  ".....mmmmmm.....",
  "................",
}
D.trapdoor = {
  "................",
  ".kkkkkkkkkkkkkk.",
  ".kNNNkNNNkNNNnk.",
  ".kNnnkNnnkNnnnk.",
  ".kGGGGGGGGGGGgk.",
  ".kgkggggggggkgk.",
  ".kNnnkNnnkNnnnk.",
  ".kNnnkNnkkkknnk.",
  ".kNnnkNkGGGgknk.",
  ".kNnnkNkGkkgknk.",
  ".kNnnkNkggggknk.",
  ".kNnnkNnkkkknnk.",
  ".kGGGGGGGGGGGgk.",
  ".kgkggggggggkgk.",
  ".kknnnknnnknnkk.",
  "..kkkkkkkkkkkk..",
}

-- a lamplighter's lantern, for the hero backgrounds
D.lantern = {
  "......kkkk......",
  ".....kggggk.....",
  "....kgkkkkgk....",
  "....kgkkkkgk....",
  "...kGGGGGGggkk..",
  "..kGGGGGGGGgggk.",
  "...kkyyyyyykkk..",
  "..kGkyywwyRkgk..",
  "..kGkywwwyRkgk..",
  "..kGkywwwyRkgk..",
  "..kGkyywyyRkgk..",
  "..kGkRyyyRRkgk..",
  "...kkRRRRRRkk...",
  "..kGGGGGGGgggk..",
  "..kgggggggggggk.",
  "...kkkkkkkkkkk..",
}
-- a crossed pair of blades, for the Duellist's rhythm on the HUD
D.pip = {
  "................",
  ".kk..........kk.",
  ".kwk........kwk.",
  "..kwk......kwk..",
  "...kwk....kwk...",
  "....kwk..kwk....",
  ".....kwkkwk.....",
  "......kwwk......",
  "......kwwk......",
  ".....kwkkwk.....",
  "....kkk..kkk....",
  "...kyk....kyk...",
  "..kyk......kyk..",
  ".kkk........kkk.",
  ".kk..........kk.",
  "................",
}

-- vaults (src/core/vault.lua): the keeper's key, the riveted iron door it fits, and the
-- treasury's own floor
D.vault_key = {
  "................",
  "....kkkkk.......",
  "...kyyyyyk......",
  "..kyywkkyyk.....",
  "..kywk..kyk.....",
  "..kyyk..kNk.....",
  "..kyyykkyNk.....",
  "...kyyyyNk......",
  "....kkyNkk......",
  ".....kyNk.......",
  ".....kyNkkk.....",
  ".....kyyyyNk....",
  ".....kyNkkk.....",
  ".....kyyyNk.....",
  ".....kkkkkk.....",
  "................",
}
D.door_locked = {
  "GGGGGGGGGGGGGGGG",
  "ggggKkkkkkkkKggg",
  "gggKkoOOOOOokKgg",
  "ggKkwooooooowkKg",
  "gKkooooooooooOkK",
  "gKkkkkkkkkkkkkkK",
  "gKkoooookkoooOkK",
  "gKkwoookyykowokK",
  "gKkooookyykooOkK",
  "gKkooookyykooOkK",
  "gKkkkkkkkkkkkkkK",
  "gKkooooooooooOkK",
  "gKkwooooooooowkK",
  "gKkooooooooooOkK",
  "gKkxxxxxxxxxxxkK",
  "kkkkkkkkkkkkkkkk",
}
D.floor_vault = {
  "nddddddnnddddddn",
  "dbbbbbbddbbbbbbd",
  "dbbbbbbddbbbbbbd",
  "dbbbnbbddbbbnbbd",
  "dbbnbbbddbbnbbbd",
  "dbbbbbbddbbbbbbd",
  "dbbbbbbddbbbbbbd",
  "nddddddnnddddddn",
  "nddddddnnddddddn",
  "dbbbbbbddbbbbbbd",
  "dbbbbbbddbbbbbbd",
  "dbbbnbbddbbbnbbd",
  "dbbnbbbddbbnbbbd",
  "dbbbbbbddbbbbbbd",
  "dbbbbbbddbbbbbbd",
  "nddddddnnddddddn",
}
-- the iron door standing open: the wooden one's drawing in iron
do
  local rows, iron = {}, { N = "o", n = "x" }
  for i, row in ipairs(D.door_open) do rows[i] = row:gsub(".", iron) end
  D.door_unlocked = rows
end

-- armouries (src/core/armoury.lua): the door with crossed swords, and the racks on the back wall
D.door_arms = {
  "GGGGGGGGGGGGGGGG",
  "ggggKkkkkkkkKggg",
  "gggKkrrrrrrrkKgg",
  "ggKkrrrrrrrrrkKg",
  "gKkrwrrrrrrrwrkK",
  "gKkrrwrrrrrwrrkK",
  "gKkrrrwrrrwrrrkK",
  "gKkrrrrwrwrrrrkK",
  "gKkrrrrrwrrrrrkK",
  "gKkrrrrwrwrrrrkK",
  "gKkrrywrrrwyrrkK",
  "gKkrrryrrryrrrkK",
  "gKkrrNryrryrNrkK",
  "gKkrrrrrrrrrrrkK",
  "gKkpppppppppppkK",
  "kkkkkkkkkkkkkkkk",
}
D.rack_swords = {
  "................",
  "................",
  "..kk...kk...kk..",
  "..kwk..kwk..kwk.",
  "..kwk..kwk..kwk.",
  "..kwk..kwk..kwk.",
  "..kwk..kwk..kwk.",
  "..kwk..kwk..kwk.",
  "..kwk..kwk..kwk.",
  ".kNNNNNNNNNNNNk.",
  ".knnnnnnnnnnnnk.",
  "..kyk..kyk..kyk.",
  "..kNk..kNk..kNk.",
  "..kkk..kkk..kkk.",
  "................",
  "................",
}
D.rack_shield = {
  "................",
  "................",
  "...kkkkkkkkkk...",
  "...krrrkkwwwk...",
  "...krrrkkwwwk...",
  "...krrryywwwk...",
  "...krryyyywwk...",
  "...kwwyyyyrrk...",
  "...kwwwyyrrrk...",
  "....kwwkkrrk....",
  "....kwwkkrrk....",
  ".....kwkkrk.....",
  "......kkkk......",
  "................",
  "................",
  "................",
}

-- the Thirsty Stone (src/core/altar.lua): a squat carved face, mouth open; the same once it has
-- had its fill; the ring cut in the floor round it; candles for the back wall
D.altar = {
  "....kkkkkkkk....",
  "..kkGGGGGGGGkk..",
  ".kGGggggggggGKk.",
  ".kGgKgggggKggKk.",
  ".kGkkkgggkkkgKk.",
  ".kgkRkkgkkRkgKk.",
  ".kgkyRkgkRykgKk.",
  ".kGgkkgKgkkggKk.",
  ".kGgggKKKggggKk.",
  ".kGkkkkkkkkkgKk.",
  ".kgkwkwkwkwkgKk.",
  ".kgkrrrrrrrkgKk.",
  ".kgkwpwpwpwkgKk.",
  ".kKgkkkkkkkgKKk.",
  "kKKKKrKKKKrKKKKk",
  "kkkkkkkkkkkkkkkk",
}
D.altar_full = {
  "....kkkkkkkk....",
  "..kkGGGGGGGGkk..",
  ".kGGggggggggGKk.",
  ".kGggggggggggKk.",
  ".kGgkggggggkgKk.",
  ".kgkgkggggkgkKk.",
  ".kggggggggggggk.",
  ".kGgggggKggggKk.",
  ".kGmggKKKgggmKk.",
  ".kGmkggggggkmKk.",
  ".kggkkggggkkgKk.",
  ".kggwkkkkkkggKk.",
  ".kggggrrrrgggKk.",
  ".kKgggggrgggKKk.",
  "kKKKKKKKrKKKKKKk",
  "kkkkkkkkkkkkkkkk",
}
-- the ring is a gutter cut in the floor round the stone: a corner and an edge, turned to fit
-- (drawn over whatever floor the region has)
do
  local corner = {
    "................",
    "................",
    "................",
    "................",
    "..........kkkkkk",
    "........kkpppppp",
    "......kkpprrrrrr",
    ".....kpprrpppppp",
    ".....kprrppkkkkk",
    "....kprrpkk.....",
    "....kprpkk......",
    "....kprpk.......",
    "....kprpk.......",
    "....kprpk.......",
    "....kprpk.......",
    "....kprpk.......",
  }
  local edge = {
    "................",
    "................",
    "................",
    "................",
    "kkkkkkkkkkkkkkkk",
    "pppppppppppppppp",
    "rrrrrrrrrrrrrrrr",
    "pppppprrrrpppppp",
    "kkkkkkprrpkkkkkk",
    ".....kprrpk.....",
    ".....kprrpk.....",
    ".....kprrpk.....",
    ".....kprrpk.....",
    ".....kprrpk.....",
    ".....kprrpk.....",
    ".....kprrpk.....",
  }
  -- a quarter turn clockwise
  local function turn(rows)
    local out = {}
    for y = 1, 16 do
      local line = {}
      for x = 1, 16 do line[x] = rows[17 - x]:sub(y, y) end
      out[y] = table.concat(line)
    end
    return out
  end
  -- numbered 1 to 9 across the 3 x 3 with the stone on 5
  D.altar_ring1, D.altar_ring2 = corner, edge
  D.altar_ring3, D.altar_ring6 = turn(corner), turn(edge)
  D.altar_ring9, D.altar_ring8 = turn(D.altar_ring3), turn(D.altar_ring6)
  D.altar_ring7, D.altar_ring4 = turn(D.altar_ring9), turn(D.altar_ring8)
end
D.candles = {
  "................",
  "................",
  ".......y........",
  ".......y........",
  "......yRy.......",
  "...y...w....y...",
  "..yRy..w...yRy..",
  "...w...w....w...",
  "...w...w....w...",
  "...w..ww....w...",
  "..ww...w....ww..",
  "..kkkkkkkkkkkk..",
  "..knnnnnnnnnnk..",
  "...kkkkkkkkkk...",
  "................",
  "................",
}

-- the Landlord's taproom (floor 15, the stairs room): floorboards, and what hangs on the back wall
D.floor_boards = {
  "TttttttttDtttTtt",
  "tttttttttDtttttt",
  "ttTttttttDtttttt",
  "DDDDDDDDDDDDDDDD",
  "tttDtttttttttttt",
  "tttDttttTttttttt",
  "tttDtttttttttttt",
  "DDDDDDDDDDDDDDDD",
  "ttttttttttttDttt",
  "tTttttttttttDttt",
  "ttttttttTtttDttt",
  "DDDDDDDDDDDDDDDD",
  "ttttttDttttttttt",
  "ttttttDttttttttt",
  "ttttttDttttTtttt",
  "DDDDDDDDDDDDDDDD",
}
-- his tables and stools, and what is left of one he has come through (src/core/taproom.lua)
D.bar_table = {
  "................",
  "................",
  "..kkkkkkkkkkkk..",
  ".kNNNNNNNNNNNNk.",
  "kNNwwNNNNNNNNNNk",
  "kNkyykNNNNNGGNNk",
  "kNkyyGkNNNGwyGNk",
  "kNNkkkNNNNGyyGNk",
  "kNNNNNNNNNNGGNNk",
  "knNNNNNNNNNNNNnk",
  "knnnnnnnnnnnnnnk",
  ".kkkkkkkkkkkkkk.",
  "..knk......knk..",
  "..knk......knk..",
  "..knk......knk..",
  "..kkk......kkk..",
}
D.bar_stool = {
  "................",
  "................",
  "................",
  "................",
  "....kkkkkkkk....",
  "...kNNNNNNNNk...",
  "...kNNnNNNNNk...",
  "...knNNNNNNnk...",
  "...knnnnnnnnk...",
  "....kkkkkkkk....",
  "....knkkkknk....",
  "....knnnnnnk....",
  "...knkkkkkknk...",
  "...knk....knk...",
  "...kk......kk...",
  "................",
}
D.bar_wreck = {
  "................",
  "................",
  "................",
  "..nk.......kn...",
  "...nk..NN.kn....",
  "....n.kNNk......",
  ".kNNNk.kk..nNk..",
  "..knnNk...NNnk..",
  "....kk..kNNk....",
  ".n....y.knk..n..",
  ".kNk.yyy....kNk.",
  "..knk.y..NNkkn..",
  ".....kNNNnk.....",
  "...n..kkk...n...",
  "................",
  "................",
}
D.bar_shelf = {
  "................",
  "..kk...kk..kk...",
  "..ke...kr..kB...",
  ".keek.krrk.kBk..",
  ".keek.krrkkBBBk.",
  ".kewk.krwkkBwBk.",
  ".keek.krrkkBBBk.",
  "kkkkkkkkkkkkkkkk",
  "kNNNNNNNNNNNNNNk",
  "kkkkkkkkkkkkkkkk",
  "..kk..kk...kk...",
  ".kyyk.kE..kNNk..",
  ".kywk.kEEkkNwNk.",
  ".kyyk.kEEkkNNNk.",
  "kkkkkkkkkkkkkkkk",
  "kNNNNNNNNNNNNNNk",
}
D.bar_keg = {
  "................",
  "....kkkkkkkk....",
  "..kkNNNNNNNNkk..",
  ".kNNnnnnnnnnNNk.",
  ".kNnnNnnnnNnnNk.",
  "kGnnnNnnnnNnnnGk",
  "kNnnnNnnnnNnnnNk",
  "kNnnnNnkknNnnnNk",
  "kNnnnNkGGkNnnnNk",
  "kGnnnNnkknNnnnGk",
  ".kNnnNnGknNnnNk.",
  ".kNNnnnGknnnNNk.",
  "..kkNNNkkNNNkk..",
  ".knkkkkkkkkkknk.",
  ".knnk......knnk.",
  ".kkkk......kkkk.",
}
D.bar_sign = {
  "..k..........k..",
  "..g..........g..",
  "kkkkkkkkkkkkkkkk",
  "kNNNNNNNNNNNNNNk",
  "kNnnnwwwwwnnnnNk",
  "kNnnwwwwwwwnnnNk",
  "kNnnkwwwwwkkknNk",
  "kNnnkyyyyykGknNk",
  "kNnnkyyRyykGknNk",
  "kNnnkyyyyykGknNk",
  "kNnnkyRyyykknnNk",
  "kNnnkyyyyyknnnNk",
  "kNnnkkkkkkknnnNk",
  "kNNNNNNNNNNNNNNk",
  "kkkkkkkkkkkkkkkk",
  "................",
}

-- the Flooded Halls: a hag up to her waist in the sump, an eel that crackles, and what you see of a hag below
D.sump_hag = {
  ".....kkkkkk.....",
  "...kkEeEEeEkk...",
  "..kEeEEeeEEeEk..",
  "w.kEEellllEEEk.w",
  "wkkEekellekeEkkw",
  "kekEeyyeeyyeEkek",
  "kekEeykllkyeEkek",
  ".keEeeeEEeeeEek.",
  "..kEkeeEEeekEk..",
  "..kEkkkEEkkkEk..",
  "..kEkwkeekwkEk..",
  "..kEEkkkkkkEEk..",
  ".kEeEEeEEeEEeEk.",
  ".kEkEEkEEkEEkEk.",
  "AOAAOkkOOkkOAAOA",
  ".AAOAAAOOAAAOAA.",
}
D.thunder_eel = {
  "....kkkkk.....y.",
  "..kkBcccBkk..yk.",
  ".kBccBBBBBBk.yyy",
  "kBykBBBBBBBBk.y.",
  "kBBBBBkkkBBBBky.",
  "kwkwkwk.kBBBBk..",
  ".k...k..kBBBck..",
  ".kwkwk.kBBBCk...",
  "..kCCCkBBBCk....",
  ".y.kkkBBBCk.....",
  "yyy.kBBBCk..kk..",
  ".y.kBBBCk..kBBk.",
  "...kBBBBCkkBBck.",
  ".AOkkBBBBBBBckOA",
  "AOAAOkkkkkkkkAAO",
  ".AAOAAAOAAOAAOA.",
}
D.ripples = {
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  ".....GGGGGG.....",
  "...GG......GG...",
  "..G...wGGw...G..",
  ".G...G....G...G.",
  ".G...G.kk.G...G.",
  "..G...GGGG...G..",
  "...GG......GG...",
  ".....GGGGGG.....",
  "................",
  "................",
}
D.ripples2 = {
  "................",
  "................",
  "................",
  "................",
  "................",
  "....GGGGGGGG....",
  "..GG........GG..",
  ".G............G.",
  "G......GG......G",
  "G....GG..GG....G",
  "G....Gk..kG....G",
  "G.....GGGG.....G",
  ".G............G.",
  "..GG........GG..",
  "....GGGGGGGG....",
  "................",
}

-- Each region below the cellars (src/core/themes.lua) gets its own doors, stairs and grate:
-- the same drawings with the cellars' stone and floor colours swapped for the region's.
D.boss_toad = {
  "....y..yy..y....",
  "....yy.yy.yy....",
  ".kkkyyyyyyyykkk.",
  "kyyykrryyrrkyyyk",
  "kykyykkkkkkyykyk",
  "kyyykeeeeeekyyyk",
  "kkkkeeeeeeeekkkk",
  "keeeeeeeeeeeeeek",
  "kEkkkkkkkkkkkkEk",
  "kekrrrrrrrrrrkek",
  "keekkkkkkkkkkeek",
  "kEeEllyllyllEeEk",
  "EkEllllllllllEkE",
  "keekEllllllEkeek",
  "leeekkkkkkkkeeel",
  "lkllk......kllkl",
}
D.boss_ferryman = {
  ".....kkkk....k..",
  "....kHHhhkk.kNk.",
  "...kHHhhhhhkkNk.",
  "..kHHhkkkhhjkNk.",
  "..kHhkCkCkhjkNk.",
  "..kHhkkkkkhjGNk.",
  "...kHhkkkhhjInk.",
  "..kHhhjjjhhhIInk",
  ".kHHhhhNhhhhInk.",
  ".kHhhhNhhhhjknk.",
  "kyyIhhNhhhhjknk.",
  "kRyHhhNhhhjjknk.",
  "kyyHhhNNhhhjknk.",
  ".kkHhhhhhhjjAnAk",
  ".kcACcAAcCAcAAck",
  "..kkkkkkkkkkkkk.",
}

S.THEME_SWAPS = {
  crypt = { G = "H", g = "h", K = "q", f = "j", F = "J", d = "q" },
  fungal = { G = "U", g = "u", K = "z", f = "v", F = "V", d = "z" },
  flooded = { G = "O", g = "o", K = "x", f = "a", F = "A", d = "x" },
}
S.THEMED = { "door", "door_open", "door_locked", "door_unlocked", "door_arms", "stairs", "grate" }
for id, swap in pairs(S.THEME_SWAPS) do
  for _, base in ipairs(S.THEMED) do
    local rows = {}
    for i, row in ipairs(D[base]) do rows[i] = row:gsub(".", swap) end
    D[base .. "_" .. id] = rows
  end
end

-- Build a single texture atlas. Requires LOVE; not called by tests.
function S.buildAtlas()
  local names = {}
  for name in pairs(D) do names[#names + 1] = name end
  table.sort(names)
  local cols = 8
  local rows = math.ceil(#names / cols)
  local img = love.image.newImageData(cols * 16, rows * 16)
  local quads = {}
  for n, name in ipairs(names) do
    local ox = ((n - 1) % cols) * 16
    local oy = math.floor((n - 1) / cols) * 16
    for y, row in ipairs(D[name]) do
      for x = 1, 16 do
        local ch = row:sub(x, x)
        local c = S.palette[ch]
        if c then img:setPixel(ox + x - 1, oy + y - 1, c[1] / 255, c[2] / 255, c[3] / 255, 1) end
      end
    end
    quads[name] = { ox, oy }
  end
  local atlas = love.graphics.newImage(img)
  atlas:setFilter("nearest", "nearest")
  for name, o in pairs(quads) do
    quads[name] = love.graphics.newQuad(o[1], o[2], 16, 16, atlas:getDimensions())
  end
  return atlas, quads
end

return S
