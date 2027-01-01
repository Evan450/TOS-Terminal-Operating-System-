local clusterd = require("clusterd")
--! rc counts a start as done unless it raises. A daemon that answers
--! `false, why` was therefore listed as running while doing nothing.
return {
start = function()
local ok, err = clusterd.start()
if not ok then error("clusterd: " .. tostring(err), 0) end
end,
stop = clusterd.stop,
}
