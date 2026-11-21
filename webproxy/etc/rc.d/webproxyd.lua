local webproxyd = require("webproxyd")
return {
start = function() local ok, err = webproxyd.start(); if not ok then error("webproxyd: " .. tostring(err), 0) end end,
stop = webproxyd.stop,
restart = true,
needs = "net",
}
