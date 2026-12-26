-- ╔══════════════════════════════════════════════════════════════╗
-- ║  Regression Test: every sign TOS draws takes one cell          ║
-- ║                                                                ║
-- ║  OpenComputers gives a character two cells where its font has  ║
-- ║  a wide picture for it. The screen buffer counts one for each  ║
-- ║  of ours, so what stood after a wide one was repainted a cell  ║
-- ║  to the left of where it was: a live tab that had refreshed    ║
-- ║  5 times said 51 (headless machine, 2026-12-25).               ║
-- ║                                                                ║
-- ║  WIDE is read out of OpenComputers' font.hex: the signs from   ║
-- ║  U+2010 to U+2BFF with a picture of 16 by 16.                  ║
-- ╚══════════════════════════════════════════════════════════════╝
-- Run: lua usr/lib/tests/test_narrow_signs.lua   (from TOS-Dev)

local WIDE = [[
2028-202E 2057 2060-2064 2066-206F 20B9 20DD-20E0 20E2-20E4 20E7 20EA 210A-210B 2110 2112 211B 212C 2130-2131
2133-2134 213A-213D 213F-2140 2145-2149 214C 214F 2182 2188 219C-219D 21F4 21F9-21FC 21FF 22B6-22B8 22D8-22D9
22F2-22F3 22F5-22F6 22F9-22FB 22FD 22FF 2316 231A-231B 232C-2335 237B-237E 2381-2394 2397-239A 23B2-23B6 23C0-23CA
23CD-23CE 23D4-23D9 23DB-23E7 23E9-2421 2460-24FF 25EF 2603 2605-2606 2615-2619 2622-2624 262B-262C 2672-2682
2684-2689 2692-269D 26A0 26A2-26A7 26A9 26AD-26B1 26B6 26BD-26C7 26C9-26E1 26E3-2712 2714-2716 2718-2763 2765-2767
2776-27AF 27B1-27BF 27C1 27C3-27C4 27C8-27C9 27CB-27D0 27D2 27D5-27DE 27E1-27E5 27F0-27FF 2900-2907 290A-2911
2914-2937 293A-2948 294A-294B 294E 2950 2952-2953 2956-2957 295A-295B 295E-295F 2962-297B 297E-297F 2993-2996 299E
29A8-29D0 29DA-29DB 29DF-29E0 29E2-29EA 29EC-29ED 29F4 29FE-2A0A 2A0C 2A1D 2A20 2A2D-2A2E 2A33-2A3B 2A4E-2A65
2A68-2A69 2A74-2A76 2A78-2A8A 2A8D-2A8E 2A95-2ABE 2ACD-2AD2 2AD7-2ADD 2ADF-2AED 2AF3-2AF5 2AF7-2AFD 2B00-2B05
2B08-2B0C 2B0E-2B11 2B13 2B16-2B1C 2B1F-2B24 2B2C-2B2D 2B30 2B32-2B4D 2B50-2B72 2B76-2B95 2B97-2B9B 2B9D 2BA0-2BBF
2BC1-2BC5 2BCA-2BFE]]

local passed, failed = 0, 0
local function test(name, cond, detail)
  if cond then passed = passed + 1; print("  PASS: " .. name)
  else
    failed = failed + 1
    print("  FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
  end
end

local wide = {}
for a, b in WIDE:gmatch("(%x+)%-?(%x*)") do
  for c = tonumber(a, 16), tonumber(b ~= "" and b or a, 16) do wide[c] = true end
end

local base = io.open("tos/system_manifest.lua", "rb") and "" or "TOS-Dev/"
local files, signs, bad = 0, 0, {}
for _, f in ipairs(assert(loadfile(base .. "tos/system_manifest.lua"))()) do
  local h = (f.path:match("%.lua$") or f.path:match("%.lang$")) and io.open(base .. f.path:sub(2), "rb")
  if h then
    files = files + 1
    local n = 0
    for line in h:lines() do
      n = n + 1
      if not line:match("^%s*%-%-") then
        -- As it is, or written "\226\159\179".
        line = line:gsub("\\(%d%d%d)", function(d) return tonumber(d) < 256 and string.char(d) or nil end)
        for s in line:gmatch("[\226][\128-\191][\128-\191]") do
          signs = signs + 1
          if wide[utf8.codepoint(s)] then bad[#bad + 1] = ("%s:%d %s"):format(f.path, n, s) end
        end
      end
    end
    h:close()
  end
end

print("=== every sign takes one cell ===")
test("all of TOS was read (" .. files .. " files, " .. signs .. " signs)", files > 100 and signs > 400)
test("none of them is a wide one", #bad == 0, table.concat(bad, ", "))

print()
print(string.format("Results: %d passed, %d failed", passed, failed))
if failed > 0 then print("*** TESTS FAILED ***"); os.exit(1) end
print("All tests passed.")
