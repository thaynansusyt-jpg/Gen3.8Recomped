-- Gen3.8Recomped: popup de créditos na primeira abertura (pedido do Thaynan).
-- Mostra uma vez (flag no save dir), botao Entendi / Enter / toque dispensa.
local Popup = {}
local FLAG = "gen38_credits_shown_v03.txt"
local shown = nil
local btn = nil

local LINES = {
  "Gen3.8Recomped",
  "",
  "Essa hack rom NÃO foi feita por mim.",
  "Foi feita pelo PCL.G e o Jean Stars,",
  "e a versão Omega é do PCLG com a equipe:",
  "Jean Stars, Strey, Fire, André, PID,",
  "Maikon Lopes (Miranha) e Mortal.",
  "",
  "E a base da recompilação em Lua e do",
  "BOIS CLUB GAMES, LLC (gen1recomp,",
  "do bryanthaboi).",
  "",
  "Total créditos a todos!",
  "",
  "Adaptação Gen3.8Recomped pelo Poké Laranja,",
  "sem fins lucrativos. Nenhuma ROM incluída:",
  "use a sua propria copia do jogo.",
}

local function isShown()
  if shown == nil then
    shown = love.filesystem.getInfo(FLAG) ~= nil
  end
  return shown
end

function Popup.active()
  return not isShown()
end

function Popup.dismiss()
  shown = true
  pcall(love.filesystem.write, FLAG, "1\n")
end

function Popup.draw()
  if isShown() then return end
  local w, h = love.graphics.getDimensions()
  love.graphics.setColor(0, 0, 0, 0.72)
  love.graphics.rectangle("fill", 0, 0, w, h)
  local bw = math.min(w * 0.9, 560)
  local bh = math.min(h * 0.92, 560)
  local x, y = (w - bw) / 2, (h - bh) / 2
  love.graphics.setColor(0.12, 0.05, 0.22, 0.98)
  love.graphics.rectangle("fill", x, y, bw, bh, 16, 16)
  love.graphics.setColor(0.62, 0.31, 0.87, 1)
  love.graphics.rectangle("line", x, y, bw, bh, 16, 16)
  love.graphics.setColor(1, 1, 1, 1)
  local font = love.graphics.getFont()
  local lh = font:getHeight() * 1.35
  local ty = y + 22
  for i, line in ipairs(LINES) do
    if i == 1 then love.graphics.setColor(0.85, 0.65, 1, 1)
    else love.graphics.setColor(1, 1, 1, 1) end
    love.graphics.printf(line, x + 18, ty, bw - 36, "center")
    ty = ty + lh
  end
  btn = { x = x + bw / 2 - 80, y = y + bh - 64, w = 160, h = 44 }
  love.graphics.setColor(0.48, 0.18, 0.72, 1)
  love.graphics.rectangle("fill", btn.x, btn.y, btn.w, btn.h, 10, 10)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.printf("Entendi", btn.x, btn.y + 12, btn.w, "center")
end

function Popup.keypressed(key)
  if isShown() then return false end
  if key == "return" or key == "kpenter" or key == "space" or key == "escape" then
    Popup.dismiss()
  end
  return true
end

function Popup.pressed(px, py)
  if isShown() then return false end
  if btn and px >= btn.x and px <= btn.x + btn.w
      and py >= btn.y and py <= btn.y + btn.h then
    Popup.dismiss()
  end
  return true
end

return Popup
