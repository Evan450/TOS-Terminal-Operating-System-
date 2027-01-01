local controld = require("rbmk-controld")
return {
start = controld.start,
stop = controld.stop,
check = controld.running,
restart = true,
maxRestart = 1000000000,
}
