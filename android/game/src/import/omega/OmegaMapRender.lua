-- Gen3.8Recomped: render the cached initial map to raw RGB.
--
-- Boot milestone only: proves the launcher can go from cache to showing
-- the initial map.  No walking, no talking, no scripts.  Pure Lua over
-- the cache tables/bins written by OmegaImporter, so a future LÖVE
-- screen can upload the same pixels as an ImageData.

local Render = {}
Render.NUM_PRIMARY_TILES = 640
Render.NUM_PRIMARY_METATILES = 640

local function rgb(c)
  local r = c % 32
  local g = math.floor(c / 32) % 32
  local b = math.floor(c / 1024) % 32
  return math.floor(r * 255 / 31 + 0.5), math.floor(g * 255 / 31 + 0.5),
    math.floor(b * 255 / 31 + 0.5)
end

-- map: table from map_initial.lua; priTiles/secTiles: raw 4bpp strings.
-- Returns widthPx, heightPx, rgbString (row-major, 3 bytes per pixel).
function Render.render(map, priTiles, secTiles)
  local W, H = map.width * 16, map.height * 16
  local rows = {}
  for y = 0, H - 1 do rows[y] = {} end
  local function tilePx(tiles, tid, x, y)
    local byte = tiles:byte(tid * 32 + y * 4 + math.floor(x / 2) + 1)
    if not byte then return 0 end
    if x % 2 == 0 then return byte % 16 end
    return math.floor(byte / 16)
  end
  for my = 0, map.height - 1 do
    for mx = 0, map.width - 1 do
      local cell = map.cells[my * map.width + mx + 1]
      local entries = map.metatiles[cell % 1024]
      if entries then
        for layer = 0, 1 do
          for slot = 0, 3 do
            local e = entries[layer * 4 + slot + 1]
            local tid = e % 1024
            local hflip = math.floor(e / 1024) % 2 == 1
            local vflip = math.floor(e / 2048) % 2 == 1
            local pal = map.palettes[math.floor(e / 4096) % 16 + 1]
            local tiles, local_ = priTiles, tid
            if tid >= Render.NUM_PRIMARY_TILES then
              tiles, local_ = secTiles, tid - Render.NUM_PRIMARY_TILES
            end
            local ox = mx * 16 + (slot % 2) * 8
            local oy = my * 16 + math.floor(slot / 2) * 8
            for y = 0, 7 do
              local row = rows[oy + y]
              for x = 0, 7 do
                local ci = tilePx(tiles, local_,
                  hflip and 7 - x or x, vflip and 7 - y or y)
                if layer == 0 or ci ~= 0 then
                  local r, g, b = 0, 0, 0
                  if ci ~= 0 then r, g, b = rgb(pal[ci + 1]) end
                  row[ox + x] = string.char(r, g, b)
                end
              end
            end
          end
        end
      end
    end
  end
  local out = {}
  for y = 0, H - 1 do
    local row = rows[y]
    for x = 0, W - 1 do out[#out + 1] = row[x] or "\0\0\0" end
  end
  return W, H, table.concat(out)
end

return Render
