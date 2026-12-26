-- Gen3.8Recomped import plan: Sword and Shield Omega (CFRU hack).
--
-- Marco 1 staging: only the tasks whose tables are scanned/verified
-- for this ROM run -- world/maps/scripts/OW (gba + scripts_ow),
-- items, and text chrome (latin font + dialogue frame verified at
-- their FireRed offsets 2026-12-26; without it dialogue opens blank
-- because text_chrome_extract otherwise only runs inside the gated
-- pokemon task).
-- pokemon / pokemon_gfx stay gated until their CFRU-relocated tables
-- get structural scans (species gfx beyond the FireRed table);
-- running them today fails the whole import.  Same policy as the
-- nil-contract gates in versions_omega: fail/skip loudly, never
-- extract garbage.  Re-add each task here as its scan lands.
--
-- Audio (2026-12-26): intro_audio + aux are on.  The M4A tables were
-- scanned in versions_omega (gSongTable/gCryTable/gSpeciesIdToCryId
-- kept their FireRed offsets/counts, headers/samples relocated into
-- the expanded region), so extract_audio produces the full pack;
-- intro/naming art is best-effort for omega (a few FR intro assets
-- are wiped 0xFF in this ROM) and must not block the audio pack --
-- see RomExtractorGen3:runIntroAudio.  Aux runs the FRLG step list
-- minus the steps verified broken on this ROM: region_map_extract
-- (LZ77 reads land on a wiped 0xFF region), teachy_tv_extract (no
-- Route 1 layout) and heal_locations_extract (heal table does not
-- match the OMEGA census maps).  The remaining steps were each run
-- headless against the player's ROM and completed; their content is
-- whatever CFRU left at the FireRed offsets, so features the hack
-- does not use may carry FireRed leftovers until scanned per-feature.
local frlg = require("src.import.gba.plans.frlg")

local AUX_SKIP = {
  region_map_extract = true,
  teachy_tv_extract = true,
  heal_locations_extract = true,
}
local aux = {}
for _, entry in ipairs(frlg.aux or {}) do
  if not AUX_SKIP[entry.name] then aux[#aux + 1] = entry end
end

return {
  id = "omega",

  tasks = {
    { id = "gba", run = "gba", weight = 0.38 },
    { id = "scripts_ow", run = "scripts_ow", weight = 0.24 },
    { id = "text_chrome", run = "steps", weight = 0.06,
      steps = { { name = "text_chrome_extract", label = "Fonts & Dialogue" } } },
    -- gItems at the FireRed offset is intact in the Omega (verified:
    -- 375 items, Master Ball..); the engine hard-requires the pack at
    -- new game.  CFRU items past 375 join when their table is scanned.
    { id = "items", run = "steps", weight = 0.07,
      steps = { { name = "items_extract", label = "Items" } } },
    { id = "aux", run = "aux", weight = 0.15 },
    { id = "intro_audio", run = "intro_audio", weight = 0.10 },
  },

  sequential = { "gba", "scripts_ow", "text_chrome", "items", "aux", "intro_audio" },

  aux = aux,
  auxSteps = #aux,

  dirs = frlg.dirs,
}
