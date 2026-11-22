-- An example job template for ai-exec (spec §5.3). The agent picks a
-- template by name and fills its params; this file is the job's body, and
-- it is the operator's, not the model's. Params are checked against the
-- declarations below on the Master before build() is called.
--
-- Sum of the squares 1..n, cut into `chunks` tasks that run on Managers.
return {
  description = "sum of the squares of 1..n, split into chunks",
  params = {
    n      = { type = "int", min = 1, max = 100000, default = 1000 },
    chunks = { type = "int", min = 1, max = 40,     default = 4 },
  },
  build = function(p)
    local tasks, size = {}, math.ceil(p.n / p.chunks)
    for i = 1, p.chunks do
      local lo, hi = (i - 1) * size + 1, math.min(i * size, p.n)
      if lo <= hi then
        tasks[#tasks + 1] = { code = string.format(
          "local s = 0 for k = %d, %d do s = s + k * k end return s", lo, hi) }
      end
    end
    return { tasks = tasks, retry_policy = "safe" }
  end,
}
