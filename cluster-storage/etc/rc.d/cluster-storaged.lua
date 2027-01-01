local storaged = require("cluster-storaged")
--! rc counts a start as done unless it raises. A daemon that answers
--! `false, why` was therefore listed as running while doing nothing.
return {
start = function()
local ok, err = storaged.start()
if not ok then error("cluster-storaged: " .. tostring(err), 0) end
end,
stop = storaged.stop,
restart = true,
needs = "net",
}
