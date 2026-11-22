local aid = require("aid")
return {
start = function()
local ok, err = aid.start()
if not ok then error("aid: " .. tostring(err), 0) end
end,
stop = aid.stop,
restart = true,
needs = "net",
}
