# Omega importer (Gen3.8Recomped)

Our own minimal importer for Pokemon Sword and Shield Ultimate Plus
PT-BR (Omega). It does not use the proprietary Launcher removed from
this fork. Based on the Pokemon Gen 1 Recompilation Project by
BOIS CLUB GAMES, LLC (https://github.com/bryanthaboi/gen1recomp);
see LICENSE.MD (GPLv3 with attribution terms).

## What it does today

- `OmegaImporter.lua` is UI-free: it detects the player's Omega ROM
  (32 MiB, BPRE header, structural scans from
  `src/import/gba/versions_omega.lua`) and writes a derived-data cache
  to `<cacheRoot>/omega/` on the player's own device: species (1268),
  the initial map in renderable form (cells, merged palettes, used
  metatiles, decompressed 4bpp tiles) and a manifest with checksums.
- CLI milestone: `luajit tools/omega_import.lua import <rom.gba>
  <cacheRoot>` and `... verify <cacheRoot>`.
- Derived data and ROMs must never be committed to this repository.

## What it does not do

Nothing here is playable yet. Events, scripts, collision, battles and
booting into the engine are later milestones.

## Path to the LÖVE import screen

The future import screen only needs to supply a `love.filesystem`
adapter (`readFile`/`writeFile`/`mkdir` in opts) and call
`importRom`/`verifyCache`; detection and extraction stay in this
module, shared with the CLI.
