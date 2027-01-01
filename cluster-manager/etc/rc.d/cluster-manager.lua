local mgr = require("cluster-manager")
--! rc counts a start as done unless it raises. A daemon that answers
--! `false, why` was therefore listed as running while doing nothing.
return {
start = function()
local ok, err = mgr.start()
if not ok then error("cluster-manager: " .. tostring(err), 0) end
end,
stop = mgr.stop,
}
