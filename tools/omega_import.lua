#!/usr/bin/env luajit
-- Gen3.8Recomped minimal Omega importer/launcher CLI (our own code).
--
--   luajit tools/omega_import.lua import <rom.gba> <cacheRoot> [sha1]
--   luajit tools/omega_import.lua verify <cacheRoot>
--
-- Import writes derived data to <cacheRoot>/omega/ on the player's own
-- device.  Nothing here makes the game playable yet; this is the import
-- milestone that a future LÖVE import screen will drive through
-- src/import/omega/OmegaImporter.lua.

local scriptDir = (arg[0] or ""):match("^(.*)/[^/]*$") or "."
package.path = scriptDir .. "/../?.lua;" .. package.path

local Importer = require("src.import.omega.OmegaImporter")
local Render = require("src.import.omega.OmegaMapRender")

local cmd = arg[1]
if cmd == "import" and arg[2] and arg[3] then
  local manifest, err = Importer.importRom(arg[2], arg[3], { sha1 = arg[4] })
  if not manifest then
    io.stderr:write("import failed: " .. tostring(err) .. "\n")
    os.exit(1)
  end
  print(string.format("imported %s: %d species, initial map %dx%d -> %s/omega/",
    manifest.label, manifest.speciesCount,
    manifest.mapWidth, manifest.mapHeight, arg[3]))
  if manifest.reused then print("cache already up to date for this ROM copy") end
  print("note: import milestone only; not playable yet")
elseif cmd == "verify" and arg[2] then
  local summary, err = Importer.verifyCache(arg[2])
  if not summary then
    io.stderr:write("verify failed: " .. tostring(err) .. "\n")
    os.exit(1)
  end
  print(string.format("cache ok: %d species, initial map %dx%d, %d metatiles",
    summary.speciesCount, summary.mapWidth, summary.mapHeight,
    summary.metatileCount))
  for _, idx in ipairs({ 1, 25, 1102, 1104, 1267 }) do
    print(string.format("species %d %s", idx, summary.samples[idx]))
  end
elseif cmd == "boot" and arg[2] and arg[3] then
  -- Boot milestone: show the initial map from cache only (no ROM read).
  local dir = arg[2] .. "/omega"
  local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local d = f:read("*a"); f:close(); return d
  end
  local mapData = readAll(dir .. "/map_initial.lua")
  local pri = readAll(dir .. "/tiles_primary.bin")
  local sec = readAll(dir .. "/tiles_secondary.bin")
  if not (mapData and pri and sec) then
    io.stderr:write("boot failed: cache incomplete, run import first\n")
    os.exit(1)
  end
  local map = assert((loadstring or load)(mapData, "@map_initial.lua"))()
  local w, h, rgbData = Render.render(map, pri, sec)
  local out = assert(io.open(arg[3], "wb"))
  out:write(string.format("P6\n%d %d\n255\n", w, h), rgbData)
  out:close()
  print(string.format("boot ok: initial map %dx%d tiles (%dx%d px) from cache -> %s",
    map.width, map.height, w, h, arg[3]))
  print("note: showing the map only; no walking or talking yet")
else
  io.stderr:write("usage:\n"
    .. "  luajit tools/omega_import.lua import <rom.gba> <cacheRoot> [sha1]\n"
    .. "  luajit tools/omega_import.lua verify <cacheRoot>\n"
    .. "  luajit tools/omega_import.lua boot <cacheRoot> <out.ppm>\n")
  os.exit(2)
end
