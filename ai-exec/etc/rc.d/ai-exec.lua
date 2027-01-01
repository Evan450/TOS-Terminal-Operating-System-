local exec = require("ai.exec")
return {
start = function()
local ok, err = exec.start()
if not ok then error("ai-exec: " .. tostring(err), 0) end
end,
stop = exec.stop,
check = exec.isRunning,
restart = true,
needs = "net",
}
