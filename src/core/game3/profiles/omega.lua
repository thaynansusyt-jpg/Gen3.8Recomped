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
map.newGameStart = {
  map = "OMEGA_0_0",
  x = 6,
  y = 8,
  facing = "up",
  healMap = "OMEGA_0_0",
}
row.map = map
return row
