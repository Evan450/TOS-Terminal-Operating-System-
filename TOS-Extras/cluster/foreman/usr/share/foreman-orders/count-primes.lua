-- A work order for the Foreman, and an example to copy: how to write one is
-- in the package's README. This table is read as data. Only `task` is code,
-- and it runs on the Managers.
return {
  description = "Count the primes up to n",
  params = {
    n     = { type = "int", min = 100, max = 20000000, default = 200000 },
    parts = { type = "int", min = 1, max = 40, default = 4 },
  },
  parts = "parts",     -- so many tasks; each gets its number in _input.part
  size  = "n",         -- how big the work is, for judging how long it takes
  task  = [[
local n, part, parts = _input.n, _input.part, _input.parts
-- Every parts-th odd number, so that each task gets as much work.
local count = part == 1 and 1 or 0            -- the prime 2
local looks = 0
for x = 1 + 2 * part, n, 2 * parts do
  local prime = true
  for q = 3, x, 2 do
    if q * q > x then break end
    if x % q == 0 then prime = false break end
    looks = looks + 1
    if looks % 1000 == 0 then pause() end
  end
  if prime then count = count + 1 end
end
return count
]],
}
