-- Gen3.8Recomped: our own minimal Omega importer.
--
-- Written for this fork; does not use the proprietary Launcher removed in
-- the perfil-omega branch.  It reads the ROM copy supplied by the player,
-- detects Pokemon Sword and Shield Ultimate Plus PT-BR (Omega) through
-- src/import/gba/versions_omega.lua, and writes a derived-data cache under
-- <cacheRoot>/omega/ on the player's own device:
--   manifest.lua      import metadata + checksums (written last)
--   species.lua       1268 species: name, base stats, types
--   map_initial.lua   initial map cells, merged palettes, used metatiles
--   tiles_primary.bin / tiles_secondary.bin  4bpp tiles (decompressed)
-- Derived data must never be committed to the repository.
--
-- This is an import milestone only: nothing here makes the game playable.
-- The module is UI-free so a future LÖVE import screen can drive it with a
-- love.filesystem adapter (opts.readFile/writeFile/mkdir/loadChunk).

local Omega = require("src.import.gba.versions_omega")
local OmegaText = require("src.import.omega.OmegaText")

local Importer = {}
Importer.CACHE_VERSION = 2
Importer.NUM_PRIMARY_TILES = 640
Importer.NUM_PRIMARY_METATILES = 640
Importer.NUM_SECONDARY_TILES = 384

local function u16(rom, off)
  local a, b = rom:byte(off + 1, off + 2)
  if not b then return nil end
  return a + b * 256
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

-- FNV-1a 32-bit, arithmetic only (no bit library needed).
function Importer.checksum(data)
  local h = 2166136261
  for i = 1, #data do
    local b = data:byte(i)
    local low = h % 256
    -- xor low byte with b
    local x, bit = 0, 1
    for _ = 1, 8 do
      local lb, bb = low % 2, b % 2
      if lb ~= bb then x = x + bit end
      low = (low - lb) / 2; b = (b - bb) / 2; bit = bit * 2
    end
    h = h - (h % 256) + x
    -- h = h * 16777619 mod 2^32, split to stay exact in doubles
    local hi = math.floor(h / 65536); local lo = h % 65536
    h = ((hi * 16777619) % 65536) * 65536 + lo * 16777619
    h = h % 4294967296
  end
  return string.format("%08x", h)
end

-- Fast whole-ROM fingerprint (djb2-xor) used to invalidate the cache
-- when the player's ROM copy changes.  Not cryptographic; size is also
-- compared.  Uses the bit library when present (LuaJIT/LÖVE).
function Importer.fingerprint(data)
  local h = 5381
  if bit and bit.bxor then
    for i = 1, #data do
      h = bit.bxor((h * 33) % 4294967296, data:byte(i))
      if h < 0 then h = h + 4294967296 end
    end
  else
    for i = 1, #data do
      local low = (h * 33) % 256
      local b, x, m = data:byte(i), 0, 1
      for _ = 1, 8 do
        if low % 2 ~= b % 2 then x = x + m end
        low = math.floor(low / 2); b = math.floor(b / 2); m = m * 2
      end
      h = (h * 33) % 4294967296 - (h * 33) % 256 + x
    end
  end
  return string.format("%08x", h)
end

-- Detect Omega from raw ROM bytes.  Structural (size + header + profile
-- scans), so no external SHA-1 tool is required; opts.sha1, when given,
-- is additionally checked against the profile lookup.
function Importer.detect(rom, opts)
  opts = opts or {}
  if type(rom) ~= "string" then return nil, "rom data missing" end
  if #rom ~= Omega.ROM_SIZE then
    return nil, string.format("esta copia nao e a Omega: tamanho %d bytes, esperado %d (32 MiB). Confira se escolheu o arquivo certo.", #rom, Omega.ROM_SIZE)
  end
  local header = rom:sub(0xA0 + 1, 0xA0 + 12)
  local gameCode = rom:sub(0xAC + 1, 0xAC + 4)
  if gameCode ~= "BPRE" then
    return nil, "esta copia nao e a Omega: codigo do jogo " .. gameCode .. ", esperado BPRE (base FireRed)."
  end
  if opts.sha1 then
    local hit, err = Omega.lookup(opts.sha1)
    if not hit then return nil, err end
  end
  local names, info, count = Omega.scanSpecies(rom)
  if not names then return nil, info end
  if count ~= Omega.NUM_SPECIES then
    return nil, string.format("esta copia nao parece a Omega v2.0: %s especies encontradas, esperado %d.", tostring(count), Omega.NUM_SPECIES)
  end
  local groups, gerr = Omega.scanMapGroups(rom)
  if not groups then return nil, gerr end
  return {
    game = "omega", label = "Omega v2.0 PT-BR", size = #rom,
    header = header, gameCode = gameCode,
    speciesNames = names, speciesInfo = info, speciesCount = count,
    mapGroups = groups,
  }
end

local function decodeName(rom, off, len)
  local out = {}
  for i = 0, len - 1 do
    local c = rom:byte(off + i + 1)
    if c == 0xFF or c == nil then break
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0 then out[#out + 1] = " "
    elseif c == 0xB0 then out[#out + 1] = "-"
    elseif c == 0xB1 then out[#out + 1] = "?"
    elseif c == 0xB2 then out[#out + 1] = "!"
    elseif c == 0xB3 then out[#out + 1] = "."
    elseif c == 0xB4 then out[#out + 1] = "'"
    else out[#out + 1] = "?" end
  end
  return (table.concat(out):gsub("%s+$", ""))
end

function Importer.extractSpecies(rom, det)
  local species = {}
  for idx = 0, det.speciesCount - 1 do
    local base = det.speciesInfo + idx * Omega.SPECIES_INFO_SIZE
    local stats = {}
    for i = 0, 5 do stats[i + 1] = rom:byte(base + i + 1) end
    species[idx] = {
      name = decodeName(rom, det.speciesNames + idx * Omega.SPECIES_NAME_LENGTH,
        Omega.SPECIES_NAME_LENGTH),
      stats = stats,
      types = { rom:byte(base + 7), rom:byte(base + 8) },
    }
  end
  return species
end

local function lz77(rom, off)
  if rom:byte(off + 1) ~= 0x10 then return nil, "not LZ77 data" end
  local size = rom:byte(off + 2) + rom:byte(off + 3) * 256 + rom:byte(off + 4) * 65536
  local src, dst = off + 4, {}
  while #dst < size do
    local flags = rom:byte(src + 1); src = src + 1
    if not flags then return nil, "truncated LZ77 stream" end
    for i = 7, 0, -1 do
      if #dst >= size then break end
      if math.floor(flags / 2 ^ i) % 2 == 1 then
        local b1, b2 = rom:byte(src + 1), rom:byte(src + 2); src = src + 2
        if not b2 then return nil, "truncated LZ77 back-reference" end
        local length = math.floor(b1 / 16) + 3
        local disp = (b1 % 16) * 256 + b2 + 1
        for _ = 1, length do dst[#dst + 1] = dst[#dst - disp + 1] end
      else
        dst[#dst + 1] = string.char(rom:byte(src + 1)); src = src + 1
      end
    end
  end
  return table.concat(dst)
end
Importer._lz77 = lz77

local function tileset(rom, off)
  return {
    offset = off, compressed = rom:byte(off + 1), secondary = rom:byte(off + 2),
    tiles = ptr(rom, off + 4), palettes = ptr(rom, off + 8),
    metatiles = ptr(rom, off + 12), attributes = ptr(rom, off + 20),
  }
end

-- Initial map (group 0, map 0) in renderable form: cells, merged
-- palettes, definitions of the metatiles actually used, and tile bins.
function Importer.extractInitialMap(rom, det)
  local header = ptr(rom, ptr(rom, det.mapGroups))
  local layout = header and ptr(rom, header)
  if not layout then return nil, "initial map header/layout not found" end
  local w, h = u32(rom, layout), u32(rom, layout + 4)
  if not w or w < 1 or w > 500 or h < 1 or h > 500 then
    return nil, "initial map dimensions implausible"
  end
  local mapOff = ptr(rom, layout + 12)
  local pri = tileset(rom, ptr(rom, layout + 16))
  local sec = tileset(rom, ptr(rom, layout + 20))
  if not (mapOff and pri.tiles and sec.tiles) then
    return nil, "initial map tileset pointers missing"
  end
  local cells, used = {}, {}
  for i = 0, w * h - 1 do
    local cell = u16(rom, mapOff + i * 2)
    cells[i + 1] = cell
    used[cell % 1024] = true
  end
  local function palettes(off)
    local pals = {}
    for p = 0, 15 do
      local pal = {}
      for i = 0, 15 do pal[i + 1] = u16(rom, off + p * 32 + i * 2) end
      pals[p + 1] = pal
    end
    return pals
  end
  local pp, sp, merged = palettes(pri.palettes), palettes(sec.palettes), {}
  for i = 1, 7 do local c = { unpack(pp[i]) }; c[1] = 0; merged[i] = c end
  for i = 8, 13 do merged[i] = sp[i] end
  for i = 14, 16 do merged[i] = merged[1] end
  local metatiles = {}
  for mid in pairs(used) do
    local base, local_ = pri.metatiles, mid
    if mid >= Importer.NUM_PRIMARY_METATILES then
      base, local_ = sec.metatiles, mid - Importer.NUM_PRIMARY_METATILES
    end
    local entries = {}
    for i = 0, 7 do entries[i + 1] = u16(rom, base + local_ * 16 + i * 2) end
    metatiles[mid] = entries
  end
  local priTiles, err = pri.compressed == 1 and lz77(rom, pri.tiles)
    or rom:sub(pri.tiles + 1, pri.tiles + Importer.NUM_PRIMARY_TILES * 32)
  if not priTiles then return nil, "primary tiles: " .. tostring(err) end
  local secTiles
  if sec.compressed == 1 then
    secTiles, err = lz77(rom, sec.tiles)
    if not secTiles then return nil, "secondary tiles: " .. tostring(err) end
  else
    local rawLen = math.min(sec.palettes - sec.tiles,
      Importer.NUM_SECONDARY_TILES * 32)
    secTiles = rom:sub(sec.tiles + 1, sec.tiles + rawLen)
  end
  -- Object events (NPCs) + their dialogue: scan each object script for
  -- loadword 0, <text> (opcode 0x0F) followed by a msgbox std call.
  local objects = {}
  local events = ptr(rom, header + 4)
  if events then
    local objCount = rom:byte(events + 1) or 0
    local objPtr = ptr(rom, events + 4)
    if objPtr and objCount <= 64 then
      for i = 0, objCount - 1 do
        local o = objPtr + i * 24
        local function s16(off)
          local v = u16(rom, off)
          if v and v >= 32768 then v = v - 65536 end
          return v
        end
        local script = ptr(rom, o + 16)
        local texts, unknown = {}, 0
        if script then
          local pc, guard = script, 0
          while guard < 512 do
            guard = guard + 1
            local op = rom:byte(pc + 1)
            if op == nil or op == 0x02 then break end -- end
            if op == 0x0F and rom:byte(pc + 2) == 0 then
              local textOff = ptr(rom, pc + 2)
              if textOff then
                local text, unk = OmegaText.decode(rom, textOff)
                if #text > 0 then texts[#texts + 1] = text end
                unknown = unknown + unk
              end
              pc = pc + 6
            elseif op == 0x09 then pc = pc + 2 -- callstd
            elseif op == 0x25 then pc = pc + 3 -- setvar
            elseif op == 0xC7 then pc = pc + 2 -- applymovement-ish in this hack
            elseif op == 0x68 then pc = pc + 2 -- waitmovement-ish
            else pc = pc + 1 end
          end
        end
        objects[#objects + 1] = {
          localId = rom:byte(o + 1), graphicsId = rom:byte(o + 2),
          x = s16(o + 4), y = s16(o + 6), texts = texts,
          unknownBytes = unknown,
        }
      end
    end
  end
  return {
    group = 0, map = 0, width = w, height = h, cells = cells,
    objects = objects,
    palettes = merged, metatiles = metatiles,
    primaryTiles = priTiles, secondaryTiles = secTiles,
    headerOffset = header, layoutOffset = layout,
  }
end

local function serializeSpecies(species, count)
  local out = { "-- derived from the player's own ROM; do not commit\nreturn {\n" }
  for idx = 0, count - 1 do
    local s = species[idx]
    out[#out + 1] = string.format("[%d]={name=%q,stats={%s},types={%d,%d}},\n",
      idx, s.name, table.concat(s.stats, ","), s.types[1], s.types[2])
  end
  out[#out + 1] = "}\n"
  return table.concat(out)
end

local function serializeMap(map)
  local out = { "-- derived from the player's own ROM; do not commit\nreturn {\n" }
  out[#out + 1] = string.format("group=%d,map=%d,width=%d,height=%d,\n",
    map.group, map.map, map.width, map.height)
  out[#out + 1] = "cells={" .. table.concat(map.cells, ",") .. "},\n"
  out[#out + 1] = "palettes={\n"
  for i = 1, 16 do
    out[#out + 1] = "{" .. table.concat(map.palettes[i], ",") .. "},\n"
  end
  out[#out + 1] = "},\nmetatiles={\n"
  local mids = {}
  for mid in pairs(map.metatiles) do mids[#mids + 1] = mid end
  table.sort(mids)
  for _, mid in ipairs(mids) do
    out[#out + 1] = string.format("[%d]={%s},\n", mid,
      table.concat(map.metatiles[mid], ","))
  end
  out[#out + 1] = "},\nobjects={\n"
  for _, ob in ipairs(map.objects or {}) do
    local texts = {}
    for _, t in ipairs(ob.texts) do texts[#texts + 1] = string.format("%q", t) end
    out[#out + 1] = string.format(
      "{localId=%d,graphicsId=%d,x=%d,y=%d,unknownBytes=%d,texts={%s}},\n",
      ob.localId or 0, ob.graphicsId or 0, ob.x or 0, ob.y or 0,
      ob.unknownBytes or 0, table.concat(texts, ","))
  end
  out[#out + 1] = "},\n}\n"
  return table.concat(out)
end

local function defaultRead(path)
  local f, err = io.open(path, "rb")
  if not f then return nil, err end
  local data = f:read("*a"); f:close()
  return data
end

local function defaultWrite(path, data)
  local f, err = io.open(path, "wb")
  if not f then return nil, err end
  f:write(data); f:close()
  return true
end

local function defaultMkdir(path)
  -- CLI adapter only; the LÖVE screen will inject love.filesystem.
  local ok = os.execute(string.format("mkdir -p %q", path))
  return ok == true or ok == 0
end

-- Import romPath into <cacheRoot>/omega/.  Returns manifest or nil, err.
function Importer.importRom(romPath, cacheRoot, opts)
  opts = opts or {}
  local readFile = opts.readFile or defaultRead
  local writeFile = opts.writeFile or defaultWrite
  local mkdir = opts.mkdir or defaultMkdir
  local rom, err = readFile(romPath)
  if not rom then return nil, "nao consegui ler o arquivo escolhido: " .. tostring(err) end
  local det, derr = Importer.detect(rom, opts)
  if not det then return nil, derr end
  det.fingerprint = Importer.fingerprint(rom)
  -- Cache invalidation: same size+fingerprint reuses the cache; a
  -- changed ROM copy regenerates it automatically.
  local existing = Importer.readManifest(cacheRoot, opts)
  if existing and existing.romSize == det.size
      and existing.romFingerprint == det.fingerprint
      and Importer.verifyCache(cacheRoot, opts) then
    existing.reused = true
    return existing
  end
  local species = Importer.extractSpecies(rom, det)
  local map, merr = Importer.extractInitialMap(rom, det)
  if not map then return nil, merr end
  local dir = cacheRoot .. "/omega"
  if not mkdir(dir) then return nil, "cannot create cache dir " .. dir end
  local files = {
    ["species.lua"] = serializeSpecies(species, det.speciesCount),
    ["map_initial.lua"] = serializeMap(map),
    ["tiles_primary.bin"] = map.primaryTiles,
    ["tiles_secondary.bin"] = map.secondaryTiles,
  }
  local manifest = {
    cacheVersion = Importer.CACHE_VERSION, game = det.game,
    label = det.label, romSize = det.size, romFingerprint = det.fingerprint,
    playable = false, reused = false,
    speciesCount = det.speciesCount,
    mapWidth = map.width, mapHeight = map.height, files = {},
  }
  for name, data in pairs(files) do
    local ok, werr = writeFile(dir .. "/" .. name, data)
    if not ok then return nil, "cannot write " .. name .. ": " .. tostring(werr) end
    manifest.files[name] = { bytes = #data, checksum = Importer.checksum(data) }
  end
  -- Manifest last: its presence marks a complete import.
  local m = { "-- derived from the player's own ROM; do not commit\nreturn {\n" }
  m[#m + 1] = string.format(
    "cacheVersion=%d,game=%q,label=%q,romSize=%d,romFingerprint=%q,playable=false,\n"
    .. "speciesCount=%d,mapWidth=%d,mapHeight=%d,files={\n",
    manifest.cacheVersion, manifest.game, manifest.label, manifest.romSize,
    manifest.romFingerprint,
    manifest.speciesCount, manifest.mapWidth, manifest.mapHeight)
  local names = {}
  for name in pairs(manifest.files) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local f = manifest.files[name]
    m[#m + 1] = string.format("[%q]={bytes=%d,checksum=%q},\n",
      name, f.bytes, f.checksum)
  end
  m[#m + 1] = "},\n}\n"
  local ok, werr = writeFile(dir .. "/manifest.lua", table.concat(m))
  if not ok then return nil, "cannot write manifest.lua: " .. tostring(werr) end
  return manifest
end

function Importer.readManifest(cacheRoot, opts)
  opts = opts or {}
  local readFile = opts.readFile or defaultRead
  local data = readFile(cacheRoot .. "/omega/manifest.lua")
  if not data then return nil end
  local chunk = (loadstring or load)(data, "@manifest.lua")
  if not chunk then return nil end
  local ok, manifest = pcall(chunk)
  if not ok or type(manifest) ~= "table" then return nil end
  return manifest
end

-- "missing" | "valid" | "stale" for the cache versus this ROM copy.
function Importer.cacheStatus(cacheRoot, romPath, opts)
  opts = opts or {}
  local manifest = Importer.readManifest(cacheRoot, opts)
  if not manifest then return "missing" end
  local readFile = opts.readFile or defaultRead
  local rom = readFile(romPath)
  if not rom then return "stale" end
  if #rom ~= manifest.romSize
      or Importer.fingerprint(rom) ~= manifest.romFingerprint then
    return "stale"
  end
  return Importer.verifyCache(cacheRoot, opts) and "valid" or "stale"
end

-- Re-read and check a cache written by importRom.  Returns summary or nil, err.
function Importer.verifyCache(cacheRoot, opts)
  opts = opts or {}
  local readFile = opts.readFile or defaultRead
  local dir = cacheRoot .. "/omega"
  local function loadLua(name)
    local data, err = readFile(dir .. "/" .. name)
    if not data then return nil, err end
    local chunk, lerr = (loadstring or load)(data, "@" .. name)
    if not chunk then return nil, lerr end
    return chunk()
  end
  local manifest, err = loadLua("manifest.lua")
  if not manifest then return nil, "manifest: " .. tostring(err) end
  if manifest.cacheVersion ~= Importer.CACHE_VERSION then
    return nil, "cache version mismatch"
  end
  for name, meta in pairs(manifest.files) do
    local data, rerr = readFile(dir .. "/" .. name)
    if not data then return nil, name .. ": " .. tostring(rerr) end
    if #data ~= meta.bytes then return nil, name .. ": size mismatch" end
    if Importer.checksum(data) ~= meta.checksum then
      return nil, name .. ": checksum mismatch"
    end
  end
  local species, serr = loadLua("species.lua")
  if not species then return nil, "species: " .. tostring(serr) end
  local count = 0
  for _ in pairs(species) do count = count + 1 end
  if count ~= manifest.speciesCount then
    return nil, string.format("species in cache %d, manifest %d",
      count, manifest.speciesCount)
  end
  local samples = {}
  for _, idx in ipairs({ 1, 25, 1102, 1104, 1267 }) do
    local s = species[idx]
    if not s then return nil, "missing species " .. idx end
    samples[idx] = s.name .. " " .. table.concat(s.stats, "/")
  end
  local map, merr = loadLua("map_initial.lua")
  if not map then return nil, "map: " .. tostring(merr) end
  if map.width ~= manifest.mapWidth or map.height ~= manifest.mapHeight
      or #map.cells ~= map.width * map.height then
    return nil, "map dimensions/cells mismatch"
  end
  local metatileCount = 0
  for _ in pairs(map.metatiles) do metatileCount = metatileCount + 1 end
  return {
    speciesCount = count, samples = samples,
    mapWidth = map.width, mapHeight = map.height,
    metatileCount = metatileCount, playable = manifest.playable,
  }
end

return Importer
