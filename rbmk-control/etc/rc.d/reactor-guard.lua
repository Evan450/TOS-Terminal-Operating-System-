local guard = require("reactor-guard")
return {
start = function()
local ok, err = guard.start()
if not ok then error("reactor-guard: " .. tostring(err), 0) end
end,
stop = guard.stop,
check = guard.running,
restart = true,
needs = "net",
deps = { "rbmk-controld" },
}
