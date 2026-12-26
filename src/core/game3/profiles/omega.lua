-- Gen3.8Recomped: Omega (CFRU FireRed hack) runs on the original
-- game3 engine with the FireRed family profile.  Product/interface is
-- Sword and Shield only (selection screen lists just this entry); the
-- engine and its systems stay intact underneath.
local row = {}
for k, v in pairs(require("src.core.game3.profiles.firered")) do row[k] = v end
row.id = "omega"
row.label = "Sword and Shield Omega"
local map = {}
for k, v in pairs(row.map or {}) do map[k] = v end
map.prefixes = { "OMEGA_" }
map.enginePrefix = "OMEGA_"
map.legacyPrefixes = {}
-- Census maps have no Union Room identity (OMEGA_UNION_ROOM does not
-- exist); the link plaza built from it cannot boot.  Only modules
-- whose data the omega plan extracts stay on; FRLG-specific field
-- modules (SS Anne, Seafoam, Viridian Forest, league lighting...)
-- stay off until their Omega equivalents are identified.
map.fieldModules = {
  unionPlaza = false,
  helpSystem = true,
  questLog = true,
  mapNamePopup = true,
}
-- New game opens on the exhibition stadium (OMEGA_43_0): its ON_FRAME
-- script (var 0x40A0 == 0) plays the Rose/Leon/Raihan intro and warps
-- to the bedroom OMEGA_4_1 (6,6).  The player stands on the entrance
-- warp tile (7,18) facing up; the script spawns the camera object and
-- pans it up 10 tiles over the crowd.  The old placeholder start
-- OMEGA_0_0 is the Union Room, whose exit warps are the dynamic
-- placeholder 127,127 -- stepping south loaded a nonexistent
-- OMEGA_127_127 void (the blue screen) and the intro never played.
map.newGameStart = {
  map = "OMEGA_43_0",
  x = 7,
  y = 18,
  facing = "up",
  healMap = "OMEGA_4_0",
  healX = 8,
  healY = 5,
}
row.map = map
return row
