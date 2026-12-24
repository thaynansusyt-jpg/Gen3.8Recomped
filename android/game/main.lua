-- Gen3.8Recomped teste v0.1: boots our own Omega screen directly.
-- Based on the Pokemon Gen 1 Recompilation Project by BOIS CLUB GAMES, LLC
-- (https://github.com/bryanthaboi/gen1recomp), GPLv3, see LICENSE.MD.
-- No ROM or game data in this package: the player imports their own copy.

local Screen = require("src.import.omega.OmegaScreen")
local screen

local function log(line)
  local prev = love.filesystem.read("gen38-log.txt") or ""
  love.filesystem.write("gen38-log.txt",
    prev .. os.date("%Y-%m-%d %H:%M:%S ") .. tostring(line) .. "\n")
end

function love.load(args)
  screen = Screen.new()
  screen:load()
  log("boot state=" .. tostring(screen.state)
    .. " files=" .. tostring(screen.foundFiles and #screen.foundFiles))
  -- Headless self-test: --teste-auto=picker imports the first listed file.
  for _, a in ipairs(args or {}) do
    if a == "--teste-auto=picker" and screen.foundFiles
        and screen.foundFiles[1] then
      screen:importFromPicker(screen.foundFiles[1])
      screen.autoTest = true
    end
  end
end

function love.update(dt)
  screen:update(dt)
  if screen.autoTest and screen.state ~= "importing" then
    screen.autoTest = false
    -- Etapa 4 inteira: andar até a parede bloquear e conversar.
    if screen.state == "map" then
      local steps = 0
      while screen:tryMove(0, -1, "up") and steps < 30 do
        steps = steps + 1
      end
      local blocked = not screen:tryMove(0, -1, "up")
      screen.player.x, screen.player.y = 9, 4
      screen.player.px, screen.player.py = 9, 4
      screen.player.dir = "up"
      local talked = screen:interact()
      local text = screen.dialogue and screen.dialogue.texts[1]
      print("[teste] walk steps:", steps, "blocked:", blocked,
        "talked:", talked, "dialogue:", text)
      log("autotest walk=" .. steps .. " blocked=" .. tostring(blocked)
        .. " talked=" .. tostring(talked))
      screen.autoOk = blocked and talked and text ~= nil
    end
    print("[teste] state:", screen.state, screen.message)
    log("autotest state=" .. tostring(screen.state))
    love.graphics.captureScreenshot("teste-boot.png")
    love.event.quit(screen.autoOk and 0 or 1)
  end
end

function love.draw() screen:draw() end
function love.keypressed(key) screen:keypressed(key) end
function love.filedropped(file) screen:filedropped(file) end
function love.mousepressed(x, y) screen:pointer(x, y) end
function love.touchpressed(_, x, y) screen:pointer(x, y) end

function love.errorhandler(msg)
  log("ERRO: " .. tostring(msg) .. "\n" .. debug.traceback())
  return function()
    love.graphics.clear(0.1, 0.1, 0.2)
    love.graphics.setColor(1, 1, 1)
    love.graphics.printf(
      "Ops, algo quebrou.\nO erro foi salvo em gen38-log.txt na pasta do app.\n\n"
        .. tostring(msg), 40, 60, love.graphics.getWidth() - 80, "left")
    love.graphics.present()
    for e in love.event.poll() do
      if e == "quit" then return 1 end
    end
  end
end
