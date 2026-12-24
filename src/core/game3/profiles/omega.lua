-- Gen3.8Recomped: Omega (CFRU FireRed hack) runs on the original
-- game3 engine with the FireRed family profile.  Interface/product is
-- Sword and Shield only; the engine underneath stays intact.
-- TODO(etapa6): map.newGameStart / prefixes must point at the Omega
-- initial map id produced by the extractor contract, not FR_* ids.
local row = {}
for k, v in pairs(require("src.core.game3.profiles.firered")) do row[k] = v end
row.id = "omega"
row.label = "Sword and Shield Omega"
return row
