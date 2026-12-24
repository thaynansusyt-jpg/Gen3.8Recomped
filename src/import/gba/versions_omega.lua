-- Gen3.8Recomped extraction profile: Pokemon Sword and Shield Ultimate
-- Plus PT-BR (Omega), a CFRU hack on FireRed expanded to 32 MiB.
--
-- Inherits the FRLG profile shape (same engine, same struct layouts) and
-- overrides only what CFRU relocated/expanded, located by structural scan
-- of the player's own ROM (see scanSpecies/scanMapGroups below) with the
-- verified Omega v2.0 offsets as the expected result:
--   species names  0x16184B8, 11-byte stride, Grookey = species 1102
--   species info   0x19AFBEC, 28-byte stride, 1268 species (0..1267)
--   map groups     0x7B1010, pointer table of map-header pointer arrays
-- No ROM data lives in this repository; everything is decoded at import
-- time from the copy the player supplies.

local Frlg = require("src.import.gba.versions_frlg")

local Versions = setmetatable({}, { __index = Frlg })

Versions.ROM_SIZE = 32 * 1024 * 1024
Versions.NUM_SPECIES = 1268 -- SPECIES_NONE .. Urshifu (both forms)
Versions.SPECIES_NAMES = 0x16184B8
Versions.SPECIES_NAME_LENGTH = 11
Versions.SPECIES_INFO = 0x19AFBEC
Versions.SPECIES_INFO_SIZE = 28
Versions.MAP_GROUPS = 0x7B1010
Versions.OMEGA_SHA1 = "acfebc7081c86c2bb6c00e0e8049906082973395"

-- The FRLG edition remap (LeafGreen addresses) must never run for Omega.
function Versions.select(_identity)
  return "omega"
end

function Versions.lookup(sha1)
  local key = Frlg.normalizeSha1(sha1)
  if key == Versions.OMEGA_SHA1 then
    return { game = "omega", label = "Omega v2.0 PT-BR" }
  end
  return nil, "unsupported or unknown Omega dump SHA-1"
end
Versions.lookupSha1 = Versions.lookup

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
