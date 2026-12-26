-- Gen3.8Recomped extraction profile: Pokemon Sword and Shield Ultimate
-- Plus PT-BR (Omega), a CFRU hack on FireRed expanded to 32 MiB.
--
-- CORRECTED DESIGN (etapa 6): this profile FEEDS the original game3
-- engine.  It therefore starts from the complete FireRed extraction
-- table (640 fields the extractors contract on) and overrides only
-- what CFRU relocated/expanded, each override verified against the
-- player's own ROM.  Tables verified wiped/relocated in the Omega
-- (OW_GFX_POINTERS, WILD_MON_HEADERS) must NOT be inherited blindly:
-- they need structural scans before their extractors run, and the
-- extractor plan for omega must gate those stages until scanned.
-- No ROM data lives in this repository.

local base = require("src.import.gba.versions_frlg")
base.select("firered") -- baseline edition; never LeafGreen remap

local Versions = {}
for k, v in pairs(base) do Versions[k] = v end

Versions.ROM_SIZE = 32 * 1024 * 1024
Versions.NUM_SPECIES = 1268 -- SPECIES_NONE .. Urshifu (both forms)
Versions.SPECIES_NAMES = 0x16184B8
Versions.SPECIES_NAME_LENGTH = 11
Versions.SPECIES_INFO = 0x19AFBEC
Versions.SPECIES_INFO_SIZE = 28
Versions.MAP_GROUPS = 0x7B1010
Versions.OMEGA_SHA1 = "acfebc7081c86c2bb6c00e0e8049906082973395"
-- Distinct cache contract from canonical FireRed caches.
Versions.CACHE_VERSION = 1000

function Versions.select(_identity)
  return "omega"
end

function Versions.lookup(sha1)
  local key = Versions.normalizeSha1(sha1)
  if key == Versions.OMEGA_SHA1 then
    return { game = "omega", label = "Omega v2.0 PT-BR" }
  end
  return nil, "unsupported or unknown Omega dump SHA-1"
end
Versions.lookupSha1 = Versions.lookup


-- Tables verified wiped/relocated in the Omega: never inherit the
-- FireRed offsets blindly.  Nil here makes extractors fail high
-- until a structural scan fills them (etapa 6 inventory).
-- OW graphics: CFRU-relocated tables, structural scan verified
-- 2026-12-26 against the player's ROM.  gObjectEventGraphicsInfoPointers
-- at 0xEB1000: 240 entries (gid 240 reads the 0x11111111 sentinel),
-- structs stride 0x24, tileTag 0xFFFF, 32x32/16x32/64x64, images/anims/
-- subsprite ptrs all valid, first frames non-blank.  Map object events
-- use gids up to 247/255 (43 events): those have no static entry here
-- (dynamic CFRU graphics), so NUM is the static table length, 240.
-- sObjectEventSpritePalettes relocated to 0x28FD30: 252 entries,
-- tags 0x1103..0x11FF sequential, zero terminator; covers 197/201
-- paletteTags used by the structs (missing 0x1100 and 0x1200/1202/
-- 1203/1204 -- 5 sprites bake with a blank palette for now).  The
-- FireRed-offset table (0x3A5158, 18 tags) is stale leftovers.
Versions.OW_GFX_POINTERS = 0xEB1000
Versions.OW_SPRITE_PALETTES = 0x28FD30
Versions.NUM_OBJ_EVENT_GFX = 240
Versions.WILD_MON_HEADERS = nil
-- Latin font: NOT relocated.  The etapa-6 "wiped" reading was wrong;
-- verified 2026-12-26 against the player's ROM: glyphs at the FireRed
-- offset 0x1FF300 render readable A/B/a/e/0/!/? (2bpp value 1 = fg,
-- 2 = shadow, 3 = bg) and accented PT glyphs (a-acute 0x17, c-cedilla
-- 0x19) are present; widths at 0x207300 are plausible (mostly 6,
-- i=4, f/j/l/r/t=5).  The dialogue was blank only because the omega
-- plan never ran text_chrome_extract (it lived inside the gated
-- pokemon task).  menu_message/std/signpost/user-frame tiles and
-- stdpal_0..3 at their FireRed offsets are likewise intact
-- (menu_message uses only palette idx 0/10: white frame, white
-- interior fill, dark NORMAL text -- white text would be invisible).
Versions.FONT_LATIN_NORMAL = 0x1FF300
Versions.FONT_LATIN_WIDTHS = 0x207300
-- Map groups: CFRU table (scanMapGroups below); G_MAP_GROUPS is the
-- field name the FRLG extractors contract on.
Versions.G_MAP_GROUPS = Versions.MAP_GROUPS
Versions.NUM_MAP_GROUPS = nil -- counted by scan at import time
-- M4A audio tables: NOT relocated by CFRU (structural scan 2026-12-26
-- against the player's ROM).  gSongTable stays at the FireRed offset
-- 0x4A32CC with 347 entries (ids 0..346, same MUS_/SE_ numbering as
-- FireRed constants; map-header music ids and script playbgm/playse/
-- playfanfare operands therefore keep their meaning), but the song
-- headers/tracks/samples it points at were relocated into the
-- expanded region (headers 0x6B5640..0x151CCF0).  Players: SE ids
-- 1..255 on players 1/2/3, BGM 264..346 on player 0, fanfares
-- 256..262/268..271 on player 2.  Ids 0 (MUS_DUMMY), 280
-- (MUS_LAVENDER) and 281 (MUS_HEAL_UNUSED) have no valid M4A header
-- in this ROM and extract as empty songs; no map references them.
-- gCryTable stays at 0x48C914: 388 ToneData (type 0x20, WaveData in
-- the expanded region), followed by the reverse-cry table (0x30).
-- gSpeciesIdToCryId stays at 0x2539D4 with exactly the FireRed 135
-- entries (max cry id 387, then zeroes): it only covers species
-- 1..411, so cry_id_species_count caps the cry-id walk there even
-- though NUM_SPECIES is 1268.  Cries for CFRU species past 411 live
-- in an unscanned expanded table; those species extract with no cry
-- id (silent) until that table is scanned.  Without the cap the
-- extractor died at species 412 and no audio pack was written.
Versions.AUDIO_VERSION = 8 -- omega-only; 7 was the inherited FR pack
Versions.AUDIO = {
  song_table = 0x4A32CC,
  song_count = 347,
  cry_table = 0x48C914,
  cry_count = 388,
  cry_id_table = 0x2539D4,
  cry_id_count = 135,
  cry_id_species_count = 412,
}

-- Omega map identity: Galar maps are NOT the FRLG catalog (FR_*).
-- Ids are produced from the CFRU group/number pair itself.
function Versions.mapIdFor(group, num)
  -- 127,127 is the dynamic-warp placeholder (MAP_DYNAMIC), not a map:
  -- naming it OMEGA_127_127 made the extractor bake a destMap that
  -- loads a void.  Nil keeps the warp's mapGroup/mapNum in the cache
  -- so the engine resolves it through session.dynamicWarp instead.
  if tonumber(group) == 127 and tonumber(num) == 127 then return nil end
  return string.format("OMEGA_%d_%d", group, num)
end

-- Tileset/map registries seeded with FireRed offsets do NOT describe
-- the Omega (its tilesets are CFRU-relocated; inheriting them made the
-- extractor drop maps on LZ77 reads of 0xFF).  Start empty: the
-- original MapCatalog auto-registers every tileset by structural
-- pointer scan (tilesetNameForPtr) as the census walks the ROM.
Versions.TILESETS = {}
Versions.TILESET_PAIRS = {}
Versions.PAIR_TILESET = {}
Versions.MAPS = {}
Versions.MAP_HEADERS = {}
Versions.FRLG_MAP_TO_FR = {}
Versions.FRLG_MAP_TO_SEVII = {}
Versions.PRET_TO_FR = {}

-- Structural census of the CFRU map groups in the player's ROM.
-- gMapGroups (0x7B1010) is a table of pointers to arrays of map-header
-- pointers.  Group count = entries until the first non-pointer.
-- Array length = entries until the first non-pointer (relocated CFRU
-- arrays end in a 0xF7F7F7F7 sentinel), capped by the distance to the
-- next group array when both live in the original contiguous region
-- (group 1 would otherwise run into group 2).  Wiped headers inside
-- an array are skipped later by the census walk (invalid layout).
-- `rom` is the extractor Rom object (u32/ptrOffset), not a raw string.
function Versions.scanMapCensus(rom)
  local base = Versions.G_MAP_GROUPS
  local groupPtrs = {}
  for gi = 0, 255 do
    local off = rom:ptrOffset(rom:u32(base + gi * 4))
    if not off then break end
    groupPtrs[gi] = off
  end
  local groups, order = {}, {}
  for gi, groupOff in pairs(groupPtrs) do
    local length = 0
    while length < 512 and rom:ptrOffset(rom:u32(groupOff + length * 4)) do
      length = length + 1
    end
    if groupOff < 0x400000 then
      for _, other in pairs(groupPtrs) do
        if other > groupOff and other < 0x400000 then
          local dist = (other - groupOff) / 4
          if dist == math.floor(dist) and dist <= 512 and dist < length then
            length = dist
          end
        end
      end
    end
    local maps = {}
    for num = 0, length - 1 do
      maps[num + 1] = Versions.mapIdFor(gi, num)
    end
    groups[gi] = { name = "gMapGroup_Omega" .. gi, maps = maps }
    order[gi + 1] = groups[gi].name
  end
  return { group_order = order, groups = groups }
end

local function u32(rom, off)
  local a, b, c, d = rom:byte(off + 1, off + 4)
  if not d then return nil end
  return a + b * 256 + c * 65536 + d * 16777216
end

local function ptr(rom, off)
  local v = u32(rom, off)
  if v and v >= 0x08000000 and v < 0x0A000000 then return v - 0x08000000 end
  return nil
end

-- Structural scan: find the species name/info tables by signature instead
-- of trusting fixed offsets.  `rom` is the raw ROM string.  Returns
-- namesOffset, infoOffset, speciesCount or nil, reason.
-- Signature: Bulbasaur at index 1 (11-byte names) whose base stats are
-- 45/49/49/45/65/65, and Grookey at index 1102 with 50/65/50/65/40/40.
function Versions.scanSpecies(rom)
  -- Gen 3 charmap: A=0xBB..Z=0xD4, a=0xD5..z=0xEE, EOS=0xFF.
  local function enc(s)
    local out = {}
    for i = 1, #s do
      local c = s:byte(i)
      if c >= 65 and c <= 90 then out[#out + 1] = string.char(0xBB + c - 65)
      elseif c >= 97 and c <= 122 then out[#out + 1] = string.char(0xD5 + c - 97)
      else out[#out + 1] = "\255" end
    end
    return table.concat(out)
  end
  local bulb = rom:find(enc("Bulbasaur"), 1, true)
  while bulb do
    local names = bulb - 1 - 11 -- 0-based offset of species 0
    if names >= 0 and rom:sub(names + 1102 * 11 + 1, names + 1102 * 11 + 7) == enc("Grookey") then
      -- Grookey base stats signature, 28-byte stride, species 1102.
      local sig = string.char(50, 65, 50, 65, 40, 40)
      local g = rom:find(sig, 1, true)
      while g do
        local info = g - 1 - 1102 * 28
        if info >= 0 and rom:sub(info + 28 + 1, info + 28 + 6) == string.char(45, 49, 49, 45, 65, 65) then
          -- Last plausible entry wins: egg/form slots mid-table have
          -- zeroed stats and must not end the count early.
          local count = 0
          for idx = 1, 2499 do
            local s = rom:sub(info + idx * 28 + 1, info + idx * 28 + 8)
            if #s < 8 then break end
            local ok = true
            for i = 1, 6 do
              if s:byte(i) < 1 then ok = false end
            end
            if s:byte(7) >= 32 or s:byte(8) >= 32 then ok = false end
            if ok then count = idx + 1 end
          end
          return names, info, count
        end
        g = rom:find(sig, g + 1, true)
      end
    end
    bulb = rom:find(enc("Bulbasaur"), bulb + 1, true)
  end
  return nil, "species tables not found by structural scan"
end

-- Structural scan: map groups = table of pointers to arrays of map-header
-- pointers; a header's first pointer is its layout (width/height s32).
function Versions.scanMapGroups(rom)
  local function headerOk(h)
    if not h or h + 28 > #rom then return false end
    local lay = ptr(rom, h)
    if not lay or lay + 8 > #rom then return false end
    local w = u32(rom, lay)
    local hh = u32(rom, lay + 4)
    return w and hh and w >= 1 and w <= 500 and hh >= 1 and hh <= 500
  end
  for off = 0, #rom - 32, 4 do
    local good = 0
    for i = 0, 7 do
      local g = ptr(rom, off + i * 4)
      if g and headerOk(ptr(rom, g)) then good = good + 1 end
    end
    if good >= 8 then return off end
  end
  return nil, "map groups table not found by structural scan"
end


return Versions
