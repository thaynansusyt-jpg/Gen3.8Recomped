-- Gen3.8Recomped import plan: Sword and Shield Omega (CFRU hack).
--
-- Marco 1 staging: only the tasks whose tables are scanned/verified
-- for this ROM run -- world/maps/scripts/OW (gba + scripts_ow),
-- items, and text chrome (latin font + dialogue frame verified at
-- their FireRed offsets 2026-12-26; without it dialogue opens blank
-- because text_chrome_extract otherwise only runs inside the gated
-- pokemon task).
-- pokemon / pokemon_gfx / aux / intro_audio stay gated until their
-- CFRU-relocated tables get structural scans (species gfx beyond the
-- FireRed table, aux/intro LZ77 reads land on wiped 0xFF regions);
-- running them today fails the whole import.  Same policy as the
-- nil-contract gates in versions_omega: fail/skip loudly, never
-- extract garbage.  Re-add each task here as its scan lands.
local frlg = require("src.import.gba.plans.frlg")

return {
  id = "omega",

  tasks = {
    { id = "gba", run = "gba", weight = 0.50 },
    { id = "scripts_ow", run = "scripts_ow", weight = 0.32 },
    { id = "text_chrome", run = "steps", weight = 0.08,
      steps = { { name = "text_chrome_extract", label = "Fonts & Dialogue" } } },
    -- gItems at the FireRed offset is intact in the Omega (verified:
    -- 375 items, Master Ball..); the engine hard-requires the pack at
    -- new game.  CFRU items past 375 join when their table is scanned.
    { id = "items", run = "steps", weight = 0.10,
      steps = { { name = "items_extract", label = "Items" } } },
  },

  sequential = { "gba", "scripts_ow", "text_chrome", "items" },

  dirs = frlg.dirs,
}
