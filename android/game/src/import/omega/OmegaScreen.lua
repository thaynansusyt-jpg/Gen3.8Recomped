-- Gen3.8Recomped: our own LÖVE import/boot screen (Etapa 4).
--
-- Flow: no cache -> ask for the player's own Omega ROM (drag & drop on
-- desktop, or a .gba found in the save folder) -> import with a clear
-- message, wrong copies refused on screen without crashing -> boot
-- showing the initial map from cache, walk with collision, talk to the
-- NPC with dialogue extracted from the ROM.  Battle is out of scope.
-- UI text is pt-BR; dialogue is shown exactly as extracted.
-- No proprietary Launcher code; original shapes only, no game assets.

local Importer = require("src.import.omega.OmegaImporter")
local Render = require("src.import.omega.OmegaMapRender")

local Screen = {}
Screen.__index = Screen

local CACHE_ROOT = "gen38-cache"

local function fsAdapter()
  local fs = love.filesystem
  return {
    readFile = function(path)
      local data = fs.read(path)
      if data then return data end
      return nil, "nao encontrado: " .. path
    end,
    writeFile = function(path, data)
      local ok, err = fs.write(path, data)
      if ok then return true end
      return nil, err
    end,
    mkdir = function(path)
      fs.createDirectory(path)
      return fs.getInfo(path, "directory") ~= nil
    end,
  }
end

function Screen.new()
  local self = setmetatable({}, Screen)
  self.state = "need_rom" -- need_rom | importing | error | map
  self.message = nil
  self.pendingRom = nil
  self.time = 0
  self.fonts = {}
  self.player = { x = 6, y = 7, dir = "down", px = 6, py = 7 }
  self.dialogue = nil
  self.buttons = {}
  return self
end

function Screen:load()
  love.filesystem.createDirectory(CACHE_ROOT)
  local summary = Importer.verifyCache(CACHE_ROOT, fsAdapter())
  if summary then
    self:enterMap("Cache válido encontrado. Bem-vindo de volta!")
  else
    -- A stale/corrupt cache regenerates from a fresh import.
    local manifest = Importer.readManifest(CACHE_ROOT, fsAdapter())
    if manifest then
      self.message = "O cache antigo não confere mais. Importe sua cópia de novo para regenerar."
    end
  end
  self:scanSaveFolder()
end

-- In-app file picker (Android-first): lists .gba/.zip files the player
-- placed in the app save folder (subfolders included), tap to import.
-- A .zip is mounted read-only and its .gba entry is read from inside.
function Screen:scanSaveFolder()
  self.foundFiles = {}
  local function walk(dir, depth)
    if depth > 3 or #self.foundFiles >= 8 then return end
    for _, name in ipairs(love.filesystem.getDirectoryItems(dir)) do
      local path = dir == "" and name or (dir .. "/" .. name)
      local info = love.filesystem.getInfo(path)
      if info and info.type == "directory" and name ~= CACHE_ROOT then
        walk(path, depth + 1)
      elseif name:lower():match("%.gba$") or name:lower():match("%.zip$") then
        self.foundFiles[#self.foundFiles + 1] = path
      end
    end
  end
  walk("", 0)
  self.foundRom = self.foundFiles[1]
end

function Screen:log(line)
  local prev = love.filesystem.read("gen38-log.txt") or ""
  love.filesystem.write("gen38-log.txt",
    prev .. os.date("%Y-%m-%d %H:%M:%S ") .. tostring(line) .. "\n")
end

local function isAndroid()
  return love.system and love.system.getOS and love.system.getOS() == "Android"
end
Screen.isAndroid = isAndroid

-- Android APK bridge: the Java side (PickerBridge) polls the save folder
-- for these request files, opens the system file picker (SAF) or the
-- share sheet for the log, and answers through gen38-pick-done.txt.
-- This avoids needing access to Android/data on modern Android.
function Screen:requestSystemPick()
  love.filesystem.remove("gen38-pick-done.txt")
  love.filesystem.write("gen38-pick-request.txt", "pick\n")
  self.state = "waiting_pick"
  self.pickTimer = 0
  self.message = "Abrindo o seletor de arquivos do celular…"
  self:log("saf pick requested")
end

function Screen:requestShareLog()
  self:log("share log requested")
  love.filesystem.write("gen38-share-log-request.txt", "share\n")
  self.message = "Abrindo o compartilhamento do log…"
end

function Screen:pollSystemPick(dt)
  self.pickTimer = (self.pickTimer or 0) + dt
  if self.pickTimer < 0.4 then return end
  self.pickTimer = 0
  local done = love.filesystem.read("gen38-pick-done.txt")
  if not done then return end
  love.filesystem.remove("gen38-pick-done.txt")
  local name = done:match("^%s*(.-)%s*$")
  if name == "CANCELLED" or name == "" then
    self.state = "need_rom"
    self.message = "Seleção cancelada. Toque em Escolher arquivo quando quiser."
    self:scanSaveFolder()
    return
  end
  if name:sub(1, 6) == "ERROR:" then
    self.state = "error"
    self.message = "Não consegui copiar o arquivo escolhido: " .. name:sub(7)
    self:log("saf pick error: " .. name)
    return
  end
  self:log("saf picked: " .. name)
  self:importFromPicker(name)
  love.filesystem.remove(name)
end

function Screen:importFromPicker(path)
  self:log("picker: " .. path)
  if path:lower():match("%.zip$") then
    local ok = love.filesystem.mount(path, "gen38-zip")
    if not ok then
      self.state = "error"
      self.message = "Não consegui abrir esse .zip. Tente o .gba direto."
      self:log("zip mount failed: " .. path)
      return
    end
    local inner = nil
    local function find(dir)
      for _, name in ipairs(love.filesystem.getDirectoryItems(dir)) do
        local p = dir .. "/" .. name
        local info = love.filesystem.getInfo(p)
        if info and info.type == "directory" then find(p)
        elseif name:lower():match("%.gba$") then inner = p end
      end
    end
    find("gen38-zip")
    local data = inner and love.filesystem.read(inner)
    love.filesystem.unmount(path)
    if data then
      self:queueImport(data, inner:match("[^/]+$") or path)
    else
      self.state = "error"
      self.message = "Não achei nenhum .gba dentro desse .zip."
      self:log("zip without gba: " .. path)
    end
    return
  end
  local data = love.filesystem.read(path)
  if data then
    self:queueImport(data, path:match("[^/]+$") or path)
  else
    self.state = "error"
    self.message = "Não consegui ler " .. path .. ". Tente de novo."
    self:log("read failed: " .. path)
  end
end

function Screen:enterMap(note)
  local adapter = fsAdapter()
  local dir = CACHE_ROOT .. "/omega"
  local function loadLua(name)
    local data = adapter.readFile(dir .. "/" .. name)
    local chunk = data and (loadstring or load)(data, "@" .. name)
    return chunk and chunk()
  end
  local map = loadLua("map_initial.lua")
  local pri = adapter.readFile(dir .. "/tiles_primary.bin")
  local sec = adapter.readFile(dir .. "/tiles_secondary.bin")
  if not (map and pri and sec) then
    self.state = "error"
    self.message = "Cache incompleto. Importe sua cópia de novo."
    return false
  end
  local w, h, rgb = Render.render(map, pri, sec)
  local img = love.image.newImageData(w, h)
  local i = 1
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      img:setPixel(x, y, rgb:byte(i) / 255, rgb:byte(i + 1) / 255,
        rgb:byte(i + 2) / 255, 1)
      i = i + 3
    end
  end
  self.map = map
  self.mapImage = love.graphics.newImage(img)
  self.mapImage:setFilter("nearest", "nearest")
  self.state = "map"
  self.message = note
  -- Spawn on a walkable cell near the bottom entrance.
  for y = map.height - 1, 0, -1 do
    for x = 0, map.width - 1 do
      if self:walkable(x, y) then
        self.player.x, self.player.y = x, y
        self.player.px, self.player.py = x, y
        return true
      end
    end
  end
  return true
end

function Screen:walkable(x, y)
  local map = self.map
  if not map or x < 0 or y < 0 or x >= map.width or y >= map.height then
    return false
  end
  local cell = map.cells[y * map.width + x + 1]
  if math.floor(cell / 1024) % 4 ~= 0 then return false end -- collision bits
  for _, ob in ipairs(map.objects or {}) do
    if ob.x == x and ob.y == y then return false end
  end
  return true
end

function Screen:tryMove(dx, dy, dir)
  self.player.dir = dir
  if self.dialogue then return false end
  local nx, ny = self.player.x + dx, self.player.y + dy
  if not self:walkable(nx, ny) then return false end
  self.player.x, self.player.y = nx, ny
  return true
end

function Screen:interact()
  if self.dialogue then
    self.dialogue.index = self.dialogue.index + 1
    if self.dialogue.index > #self.dialogue.texts then
      self.dialogue = nil
    end
    return true
  end
  local d = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }
  local step = d[self.player.dir] or d.down
  local tx, ty = self.player.x + step[1], self.player.y + step[2]
  for _, ob in ipairs(self.map.objects or {}) do
    if ob.x == tx and ob.y == ty and ob.texts and #ob.texts > 0 then
      self.dialogue = { texts = ob.texts, index = 1 }
      return true
    end
  end
  return false
end

function Screen:queueImport(romData, label)
  self.pendingRom = romData
  self.pendingLabel = label
  self.state = "importing"
  self.message = "Importando " .. (label or "sua cópia") .. "…"
  self.importFrame = 0
end

function Screen:runImport()
  local data = self.pendingRom
  self.pendingRom = nil
  local adapter = fsAdapter()
  local opts = {
    readFile = function(path)
      if path == "__dropped__" then return data end
      return adapter.readFile(path)
    end,
    writeFile = adapter.writeFile,
    mkdir = adapter.mkdir,
  }
  local ok, manifest, err = pcall(Importer.importRom, "__dropped__", CACHE_ROOT, opts)
  if not ok then
    self.state = "error"
    self.message = "Algo quebrou na importação: " .. tostring(manifest)
    self:log("import crash: " .. tostring(manifest))
    return false
  end
  if not manifest then
    self.state = "error"
    self.message = err -- clear pt-BR refusal from the importer
    self:log("import refused: " .. tostring(err))
    return false
  end
  self:log("import ok, reused=" .. tostring(manifest.reused))
  return self:enterMap(manifest.reused
    and "Essa cópia já estava importada. Mapa inicial carregado do cache!"
    or "Importação concluída! Mapa inicial carregado do cache.")
end

function Screen:filedropped(file)
  local ok, data = pcall(function()
    file:open("r")
    local d = file:read()
    file:close()
    return d
  end)
  if ok and data then
    self:queueImport(data, file:getFilename())
  else
    self.state = "error"
    self.message = "Não consegui ler o arquivo solto. Tente de novo."
  end
end

function Screen:update(dt)
  self.time = self.time + dt
  if self.state == "waiting_pick" then
    self:pollSystemPick(dt)
  elseif self.state == "importing" then
    self.importFrame = (self.importFrame or 0) + 1
    if self.importFrame >= 2 then self:runImport() end -- draw once first
  end
  local p = self.player
  local speed = 6 * dt
  p.px = p.px + math.max(-speed, math.min(speed, p.x - p.px))
  p.py = p.py + math.max(-speed, math.min(speed, p.y - p.py))
end

function Screen:keypressed(key)
  if self.state == "map" then
    if key == "up" or key == "w" then self:tryMove(0, -1, "up")
    elseif key == "down" or key == "s" then self:tryMove(0, 1, "down")
    elseif key == "left" or key == "a" then self:tryMove(-1, 0, "left")
    elseif key == "right" or key == "d" then self:tryMove(1, 0, "right")
    elseif key == "z" or key == "return" or key == "space" then self:interact()
    end
  elseif self.state == "error" and (key == "return" or key == "space") then
    self.state = "need_rom"; self:scanSaveFolder()
  end
end

-- Drawing ------------------------------------------------------------

local function font(self, size)
  if not self.fonts[size] then
    self.fonts[size] = love.graphics.newFont(size)
  end
  return self.fonts[size]
end

local function rounded(x, y, w, h, r, fill)
  love.graphics.rectangle(fill and "fill" or "line", x, y, w, h, r, r)
end

function Screen:drawBackground(w, h)
  for i = 0, 23 do
    local t = i / 23
    love.graphics.setColor(0.05 + 0.10 * t, 0.10 + 0.16 * t, 0.24 + 0.20 * t)
    love.graphics.rectangle("fill", 0, h * i / 24, w, h / 24 + 1)
  end
  love.graphics.setColor(1, 0.85, 0.25, 0.9)
  love.graphics.circle("fill", w * 0.85, h * 0.16, math.min(w, h) * 0.07)
  love.graphics.setColor(0.10, 0.35, 0.55, 0.55)
  for i = 0, 5 do
    love.graphics.ellipse("fill", w * (0.1 + i * 0.17),
      h * (0.92 - (i % 2) * 0.03), w * 0.16, h * 0.06)
  end
end

function Screen:drawNeedRom(w, h)
  self.buttons = {}
  love.graphics.setColor(1, 1, 1)
  love.graphics.setFont(font(self, math.floor(math.min(w, h) * 0.075)))
  love.graphics.printf("Gen3.8Recomped", 0, h * 0.10, w, "center")
  love.graphics.setFont(font(self, math.floor(math.min(w, h) * 0.034)))
  love.graphics.setColor(0.85, 0.92, 1)
  love.graphics.printf("Pokémon Sword and Shield (Omega) nativo em LÖVE2D",
    0, h * 0.20, w, "center")
  local bw, bh = math.min(w * 0.82, 560), h * 0.30
  local bx, by = (w - bw) / 2, h * 0.34
  love.graphics.setColor(1, 1, 1, 0.10)
  rounded(bx, by, bw, bh, 22, true)
  love.graphics.setColor(1, 0.85, 0.25)
  love.graphics.setLineWidth(3)
  rounded(bx, by, bw, bh, 22, false)
  love.graphics.setColor(1, 1, 1)
  love.graphics.setFont(font(self, math.floor(math.min(w, h) * 0.040)))
  love.graphics.printf("Escolha sua cópia da ROM Omega (.gba ou .zip)",
    bx + 24, by + bh * 0.16, bw - 48, "center")
  love.graphics.setFont(font(self, math.floor(math.min(w, h) * 0.028)))
  love.graphics.setColor(0.85, 0.92, 1)
  love.graphics.printf(isAndroid()
    and "Toque em Escolher arquivo e selecione a Omega onde ela estiver no celular. A ROM é sua e fica no seu aparelho."
    or "Coloque o arquivo na pasta do app e toque nele abaixo. A ROM é sua e fica no seu aparelho.",
    bx + 24, by + bh * 0.42, bw - 48, "center")
  local files = self.foundFiles or {}
  local ty0 = by + bh + h * 0.035
  if isAndroid() then
    local label = "Escolher arquivo do celular"
    local tw = math.min(font(self, 21):getWidth(label) + 64, w * 0.92)
    local tx = (w - tw) / 2
    love.graphics.setColor(0.16, 0.65, 0.35)
    rounded(tx, ty0, tw, 56, 16, true)
    love.graphics.setColor(1, 1, 1)
    love.graphics.setFont(font(self, 21))
    love.graphics.printf(label, tx + 8, ty0 + 16, tw - 16, "center")
    self.buttons[#self.buttons + 1] = { x = tx, y = ty0, w = tw, h = 56,
      action = function() self:requestSystemPick() end }
    local slabel = "Compartilhar log"
    local sw = font(self, 17):getWidth(slabel) + 44
    local sx, sy = (w - sw) / 2, ty0 + 68
    love.graphics.setColor(1, 1, 1, 0.16)
    rounded(sx, sy, sw, 44, 14, true)
    love.graphics.setColor(1, 1, 1)
    love.graphics.setFont(font(self, 17))
    love.graphics.printf(slabel, sx, sy + 12, sw, "center")
    self.buttons[#self.buttons + 1] = { x = sx, y = sy, w = sw, h = 44,
      action = function() self:requestShareLog() end }
  elseif #files == 0 then
    love.graphics.setColor(1, 0.9, 0.6)
    love.graphics.setFont(font(self, math.floor(math.min(w, h) * 0.030)))
    love.graphics.printf("Nenhum .gba/.zip na pasta do app ainda.",
      0, by + bh + h * 0.04, w, "center")
    local label = "Procurar de novo"
    local tw = font(self, 20):getWidth(label) + 48
    local tx, ty = (w - tw) / 2, by + bh + h * 0.10
    love.graphics.setColor(0.16, 0.65, 0.35)
    rounded(tx, ty, tw, 52, 16, true)
    love.graphics.setColor(1, 1, 1)
    love.graphics.setFont(font(self, 20))
    love.graphics.printf(label, tx, ty + 14, tw, "center")
    self.buttons[#self.buttons + 1] = { x = tx, y = ty, w = tw, h = 52,
      action = function() self:scanSaveFolder() end }
  else
    local ty = by + bh + h * 0.035
    for _, path in ipairs(files) do
      local label = "Importar " .. (path:match("[^/]+$") or path)
      local tw = math.min(font(self, 19):getWidth(label) + 48, w * 0.92)
      local tx = (w - tw) / 2
      love.graphics.setColor(0.16, 0.65, 0.35)
      rounded(tx, ty, tw, 48, 14, true)
      love.graphics.setColor(1, 1, 1)
      love.graphics.setFont(font(self, 19))
      love.graphics.printf(label, tx + 8, ty + 13, tw - 16, "center")
      local chosen = path
      self.buttons[#self.buttons + 1] = { x = tx, y = ty, w = tw, h = 48,
        action = function() self:importFromPicker(chosen) end }
      ty = ty + 58
    end
  end
  if self.message then
    love.graphics.setColor(1, 0.9, 0.6)
    love.graphics.setFont(font(self, math.floor(math.min(w, h) * 0.030)))
    love.graphics.printf(self.message, w * 0.08, h * 0.88, w * 0.84, "center")
  end
end

function Screen:drawCentered(w, h, title, body, isError)
  self.buttons = {}
  love.graphics.setColor(1, 1, 1)
  love.graphics.setFont(font(self, math.floor(math.min(w, h) * 0.06)))
  love.graphics.printf(title, 0, h * 0.30, w, "center")
  love.graphics.setFont(font(self, math.floor(math.min(w, h) * 0.034)))
  love.graphics.setColor(isError and { 1, 0.75, 0.65 } or { 0.88, 0.94, 1 })
  love.graphics.printf(body or "", w * 0.10, h * 0.44, w * 0.80, "center")
  if self.state == "importing" then
    local bw = math.min(w * 0.6, 420)
    local bx, by = (w - bw) / 2, h * 0.62
    love.graphics.setColor(1, 1, 1, 0.18)
    rounded(bx, by, bw, 16, 8, true)
    local t = (self.time % 1.2) / 1.2
    love.graphics.setColor(1, 0.85, 0.25)
    rounded(bx + (bw - bw * 0.35) * t, by, bw * 0.35, 16, 8, true)
  elseif isError then
    local label = "Tentar de novo"
    local tw = font(self, 20):getWidth(label) + 56
    local tx, ty = (w - tw) / 2, h * 0.66
    love.graphics.setColor(0.16, 0.65, 0.35)
    rounded(tx, ty, tw, 52, 16, true)
    love.graphics.setColor(1, 1, 1)
    love.graphics.setFont(font(self, 20))
    love.graphics.printf(label, tx, ty + 14, tw, "center")
    self.buttons[#self.buttons + 1] = { x = tx, y = ty, w = tw, h = 52,
      action = function() self.state = "need_rom"; self:scanSaveFolder() end }
    if isAndroid() then
      local slabel = "Compartilhar log"
      local sw = font(self, 17):getWidth(slabel) + 44
      local sx, sy = (w - sw) / 2, ty + 66
      love.graphics.setColor(1, 1, 1, 0.16)
      rounded(sx, sy, sw, 44, 14, true)
      love.graphics.setColor(1, 1, 1)
      love.graphics.setFont(font(self, 17))
      love.graphics.printf(slabel, sx, sy + 12, sw, "center")
      self.buttons[#self.buttons + 1] = { x = sx, y = sy, w = sw, h = 44,
        action = function() self:requestShareLog() end }
    end
  end
end

local function drawPerson(cx, cy, s, body, hat)
  love.graphics.setColor(0, 0, 0, 0.25)
  love.graphics.ellipse("fill", cx, cy + s * 0.42, s * 0.34, s * 0.12)
  love.graphics.setColor(body)
  rounded(cx - s * 0.26, cy - s * 0.05, s * 0.52, s * 0.48, s * 0.16, true)
  love.graphics.setColor(0.98, 0.82, 0.66)
  love.graphics.circle("fill", cx, cy - s * 0.28, s * 0.24)
  love.graphics.setColor(hat)
  love.graphics.arc("fill", cx, cy - s * 0.30, s * 0.26, math.pi, 2 * math.pi)
  love.graphics.rectangle("fill", cx - s * 0.30, cy - s * 0.34, s * 0.60, s * 0.08)
end

function Screen:drawMap(w, h)
  self.buttons = {}
  local map = self.map
  local scale = math.min(w / (map.width * 16), (h * 0.78) / (map.height * 16))
  local mw, mh = map.width * 16 * scale, map.height * 16 * scale
  local ox, oy = (w - mw) / 2, h * 0.05
  love.graphics.setColor(0, 0, 0, 0.35)
  rounded(ox - 10, oy - 6, mw + 20, mh + 20, 18, true)
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(self.mapImage, ox, oy, 0, scale, scale)
  local tile = 16 * scale
  for _, ob in ipairs(map.objects or {}) do
    drawPerson(ox + (ob.x + 0.5) * tile, oy + (ob.y + 0.5) * tile, tile,
      { 0.55, 0.30, 0.75 }, { 0.25, 0.15, 0.45 })
  end
  drawPerson(ox + (self.player.px + 0.5) * tile,
    oy + (self.player.py + 0.5) * tile, tile,
    { 0.85, 0.25, 0.25 }, { 0.95, 0.95, 0.95 })
  love.graphics.setColor(1, 1, 1)
  love.graphics.setFont(font(self, math.floor(math.min(w, h) * 0.030)))
  love.graphics.printf(self.message or "Setas/WASD para andar · Z para conversar",
    0, oy + mh + h * 0.025, w, "center")
  -- Touch D-pad + A button (celular primeiro).
  local bs = math.min(w, h) * 0.11
  local dx, dy = w * 0.06, h - bs * 3.4
  local pad = {
    { dx + bs, dy, "▲", 0, -1, "up" }, { dx, dy + bs, "◀", -1, 0, "left" },
    { dx + bs * 2, dy + bs, "▶", 1, 0, "right" },
    { dx + bs, dy + bs * 2, "▼", 0, 1, "down" },
  }
  for _, b in ipairs(pad) do
    love.graphics.setColor(1, 1, 1, 0.16)
    rounded(b[1], b[2], bs * 0.92, bs * 0.92, 14, true)
    love.graphics.setColor(1, 1, 1, 0.9)
    local cx, cy, r = b[1] + bs * 0.46, b[2] + bs * 0.46, bs * 0.20
    local pts = { up = { cx, cy - r, cx - r, cy + r, cx + r, cy + r },
      down = { cx, cy + r, cx - r, cy - r, cx + r, cy - r },
      left = { cx - r, cy, cx + r, cy - r, cx + r, cy + r },
      right = { cx + r, cy, cx - r, cy - r, cx - r, cy + r } }
    love.graphics.polygon("fill", pts[b[6]])
    local mx, my, dir = b[4], b[5], b[6]
    self.buttons[#self.buttons + 1] = { x = b[1], y = b[2],
      w = bs * 0.92, h = bs * 0.92,
      action = function() self:tryMove(mx, my, dir) end }
  end
  local ax, ay = w - bs * 1.7, h - bs * 2.2
  love.graphics.setColor(0.85, 0.25, 0.25, 0.85)
  love.graphics.circle("fill", ax, ay, bs * 0.55)
  love.graphics.setColor(1, 1, 1)
  love.graphics.setFont(font(self, math.floor(bs * 0.5)))
  love.graphics.printf("A", ax - bs * 0.55, ay - bs * 0.32, bs * 1.1, "center")
  self.buttons[#self.buttons + 1] = { x = ax - bs * 0.55, y = ay - bs * 0.55,
    w = bs * 1.1, h = bs * 1.1, action = function() self:interact() end }
  if self.dialogue then
    local bw, bh = math.min(w * 0.92, 760), h * 0.20
    local bx, by = (w - bw) / 2, h - bh - h * 0.03
    love.graphics.setColor(0.98, 0.97, 0.92)
    rounded(bx, by, bw, bh, 18, true)
    love.graphics.setColor(0.15, 0.20, 0.35)
    love.graphics.setLineWidth(3)
    rounded(bx, by, bw, bh, 18, false)
    love.graphics.setFont(font(self, math.floor(math.min(w, h) * 0.036)))
    love.graphics.printf(self.dialogue.texts[self.dialogue.index],
      bx + 26, by + 20, bw - 52, "left")
    love.graphics.setFont(font(self, math.floor(math.min(w, h) * 0.026)))
    love.graphics.setColor(0.45, 0.50, 0.65)
    love.graphics.printf("Z / botão A para continuar",
      bx + 26, by + bh - 34, bw - 52, "right")
  end
end

function Screen:draw()
  local w, h = love.graphics.getDimensions()
  self:drawBackground(w, h)
  if self.state == "need_rom" then self:drawNeedRom(w, h)
  elseif self.state == "waiting_pick" then
    self:drawCentered(w, h, "Escolha sua cópia",
      "Selecione a Omega (.gba ou .zip) no seletor do celular.\nSe voltar sem escolher, é só tentar de novo.")
  elseif self.state == "importing" then
    self:drawCentered(w, h, "Importando…", self.message)
  elseif self.state == "error" then
    self:drawCentered(w, h, "Ops!", self.message, true)
  elseif self.state == "map" then self:drawMap(w, h) end
end

function Screen:pointer(x, y)
  for _, b in ipairs(self.buttons) do
    if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
      b.action()
      return true
    end
  end
  return false
end

return Screen
