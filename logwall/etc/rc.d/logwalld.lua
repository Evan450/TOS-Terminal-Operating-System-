local logwalld = require("logwalld")
return {
start = function() local ok, err = logwalld.start(); if not ok then error("logwalld: " .. tostring(err), 0) end end,
stop = logwalld.stop,
check = logwalld.running,
restart = true,
}
