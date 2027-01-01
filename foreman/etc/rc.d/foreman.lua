local core = require("foreman.core")
return {
deps = { "clusterd" },
start = function()
local ok, err = core.start()
if not ok then error("foreman: " .. tostring(err), 0) end
end,
stop = core.stop,
check = core.isRunning,
restart = true,
}
