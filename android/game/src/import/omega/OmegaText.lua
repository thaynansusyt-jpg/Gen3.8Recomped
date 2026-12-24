-- Gen3.8Recomped: GBA text decoding for Omega dialogue.
-- Charmap follows pret pokefirered (same table as
-- src/core/game3/scripting/text_ir.lua), including accented glyphs the
-- base game ships (e/E-acute).  Bytes with no glyph become "?" and are
-- counted, so a PT-BR hack using custom accent bytes is visible in the
-- import report instead of silently mangled.

local Text = {}

local CHARMAP = {
  [0x00] = " ", [0x1B] = "é", [0x06] = "É",
  [0x2D] = "&", [0x2E] = "+", [0x35] = "=", [0x36] = ";",
  [0x5B] = "%", [0x5C] = "(", [0x5D] = ")",
  [0x85] = "<", [0x86] = ">",
  [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-",
  [0xB8] = ",", [0xBA] = "/", [0xB4] = "'",
  [0xEF] = ">", [0xF0] = ":",
}
for i = 0, 9 do CHARMAP[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do
  CHARMAP[0xBB + i] = string.char(65 + i)
  CHARMAP[0xD5 + i] = string.char(97 + i)
end
Text.CHARMAP = CHARMAP

-- Decode bytes at rom[off+1..] until 0xFF.  Returns utf8 string,
-- unknownByteCount.  Control codes: FE newline, FA/ FB paragraph break,
-- FC/FD sequences are skipped with their argument bytes.
function Text.decode(rom, off, maxLen)
  local out, unknown = {}, 0
  local i = off
  local limit = off + (maxLen or 1024)
  while i < limit do
    local b = rom:byte(i + 1)
    if b == nil or b == 0xFF then break end
    if b == 0xFE or b == 0xFA or b == 0xFB then
      out[#out + 1] = "\n"; i = i + 1
    elseif b == 0xFC then
      i = i + 3 -- extended control + 2 arg bytes (best effort)
    elseif b == 0xFD then
      out[#out + 1] = "{...}"; i = i + 2
    elseif CHARMAP[b] then
      out[#out + 1] = CHARMAP[b]; i = i + 1
    else
      out[#out + 1] = "?"; unknown = unknown + 1; i = i + 1
    end
  end
  return (table.concat(out):gsub("[ \t]+\n", "\n"):gsub("^%s+", ""):gsub("%s+$", "")), unknown
end

return Text
