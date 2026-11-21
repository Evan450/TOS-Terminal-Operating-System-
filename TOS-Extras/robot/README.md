# robot — programs for the robot's own chip

`eeprom-rc-pilot.lua` is the robot half of the `rc-pilot` add-on: the program an OpenComputers robot or Computronics drone runs from its EEPROM, with no operating system, to take signed movement frames from `rc` on a TOS computer. How to set up and fly a robot is in [the rc-pilot README](../modules/rc-pilot/README.md).

## The robot's CPU must be Lua 5.3 or 5.4

The program uses Lua 5.3's bitwise operators for its SHA-256, so on a CPU set to the Lua 5.2 architecture it does not load at all. A robot has no screen to show the error on and the chip gives no beep of its own, so the only sign is that `rc scan` never hears it. A new CPU is 5.3; to switch one, hold it and sneak + right-click.

A prologue that beeps on 5.2 and then loads the rest from a string would not fit: the minifier cannot shrink code inside a string, and the minified program already takes 3,745 of the chip's 4,096 bytes.

## Burn the minified file, not this one

An EEPROM holds 4096 bytes, and `flash` refuses anything larger. This source, with its comments, is about 7 KB; minified it is 3,745 bytes. So the program is written for its minified size, short names and all, and the comments here never reach the chip.

You do not usually need to minify it yourself. Since rc-pilot 1.2.0 the Optional Utilities build does it and ships the result inside the package, as `/usr/share/rc-pilot/eeprom-rc-pilot.lua`, hashed and signed with the rest of the package. It gets the same pass as every file in the pack: comments and whitespace out, locals renamed. The build refuses to produce a pack if the image is over 4096 bytes or does not load as Lua.

To minify it by hand, from `TOS-Extras/` in a clone of the dev branch:

```
lua ../build/strip.lua robot <out-dir> --minify-vars
```

## Tests

`modules/rc-pilot/test_rc_pilot.lua` runs this program against the real `rc` command and checks that the minified image fits the chip.
