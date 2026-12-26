-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- TOS OpenOS Compatibility - Buffered Streams
-- Minimal buffer wrapper compatible with OpenOS stream interface
-- Wraps a raw stream (with read/write/close/seek) into a buffered handle
--! Reads are buffered, writes are not: a program that never closes its file
--! has still written it. What each call answers is OpenOS's lib/buffer.lua.
--! (test_compat_streams.lua)

local buffer = {}

-- What was read ahead is readBuf from readPos on.
--! By position, not by cutting the front off: every line taken left a new
--! copy of the rest of the 4 KB behind. (test_compat_long_text.lua)
local function ahead(self) return #self.readBuf - self.readPos + 1 end

--- Read one more chunk ahead. True; nil at the end; nil and why on an error.
local function fill(self, n)
  local chunk, why = self.stream:read(n or 4096)
  if not chunk then return nil, why end
  self.readBuf = ahead(self) > 0 and self.readBuf:sub(self.readPos) .. chunk or chunk
  self.readPos = 1
  return true
end

-- Take the first n bytes of what was read ahead.
local function take(self, n)
  local at = self.readPos
  self.readPos = math.min(at + n, #self.readBuf + 1)
  return self.readBuf:sub(at, at + n - 1)
end

-- A line ends at \n, \r\n or \r, as OpenOS reads it. `keep` leaves the end on.
--! Two plain finds and no pattern: OpenComputers runs a pattern on a text this
--! long in Lua, and a program spent a second there for every 180 KB it read.
local function readLine(self, keep)
  local seen = 0   -- bytes read ahead that hold no end of a line
  while true do
    local buf, from = self.readBuf, self.readPos
    local i = buf:find("\n", from + seen, true)
    -- A \r only counts before the \n, and one that is the last thing read so
    -- far may be half of a \r\n.
    local cr = buf:find("\r", from + seen, true)
    if cr and i and cr > i then cr = nil end
    if i or (cr and cr < #buf) then
      i = cr or i
      local last = (cr and buf:byte(i + 1) == 10) and i + 1 or i
      self.readPos = last + 1
      return buf:sub(from, keep and last or i - 1)
    end
    seen = cr and cr - from or #buf - from + 1
    local ok, why = fill(self)
    if not ok then
      if why then return nil, why end
      if ahead(self) == 0 then return nil end
      local rest = take(self, ahead(self))
      if not keep and rest:byte(-1) == 13 then rest = rest:sub(1, -2) end
      return rest
    end
  end
end

--! Taken a character at a time, for as long as one more could still be a
--! number. The old pattern looked only at what had been read so far, so a
--! number lying across two reads came back as two numbers, and so did every
--! one after it. What was taken stays taken even when it is no number
--! ("1e"), so a caller that tries again does not meet it for ever. (#SEC M26)
local function readNumber(self)
  while true do
    local at = self.readBuf:find("%S", self.readPos)
    if at then self.readPos = at break end
    self.readBuf, self.readPos = "", 1
    local ok, why = fill(self, 256)
    if not ok then return nil, why end
  end
  local n = 0
  while true do
    if n == ahead(self) then
      local ok, why = fill(self, 256)
      if not ok then
        if why then return nil, why end
        break
      end
    end
    if not tonumber(self.readBuf:sub(self.readPos, self.readPos + n) .. "0") then break end
    n = n + 1
  end
  return tonumber(take(self, n))
end

local function readAll(self)
  local parts = { take(self, ahead(self)) }
  while true do
    local chunk, why = self.stream:read(4096)
    if not chunk then
      if why then return nil, why end
      return table.concat(parts)
    end
    parts[#parts + 1] = chunk
  end
end

local function readBytes(self, want)
  want = math.max(want, 0)
  -- Gathered and joined once: a file read whole came in 2 KB at a time, and
  -- each piece made a new copy of all those before it.
  local parts, have, why = nil, ahead(self), nil
  -- read(0) asks whether anything is left.
  while have < math.max(want, 1) do
    local chunk
    chunk, why = self.stream:read(math.max(want - have, 1))
    if not chunk then break end
    parts = parts or { take(self, have) }
    parts[#parts + 1] = chunk
    have = have + #chunk
  end
  if parts then self.readBuf, self.readPos = table.concat(parts), 1 end
  if why then return nil, why end
  if have == 0 then return nil end
  return take(self, want)
end

-- "*l", "l" and "*line" are one format: the first letter is all that counts.
local function readOne(self, fmt, n)
  if type(fmt) == "number" then return readBytes(self, fmt) end
  local letter = fmt == nil and "l" or type(fmt) == "string" and fmt:match("^%*?(.)")
  if letter == "l" then return readLine(self, false) end
  if letter == "L" then return readLine(self, true) end
  if letter == "a" then return readAll(self) end
  if letter == "n" then return readNumber(self) end
  error("bad argument #" .. n .. " to 'read' (invalid format)", 0)
end

function buffer.new(mode, stream)
  local buf = {
    mode = mode or "r",
    stream = stream,
    readBuf = "",
    readPos = 1,
    closed = false,
  }

  function buf:read(...)
    if self.closed then return nil, "closed" end
    if not self.stream.read then
      return nil, "read mode was not enabled for this stream"
    end
    local n = select("#", ...)
    if n == 0 then return readLine(self, false) end
    local out = {}
    for i = 1, n do
      local v, why = readOne(self, (select(i, ...)), i)
      if v == nil then
        if why then return nil, why end
        return table.unpack(out, 1, i)   -- nothing after the first that failed
      end
      out[i] = v
    end
    return table.unpack(out, 1, n)
  end

  --! A full disk answers nil and a reason. That was dropped, so io.write said
  --! it had written what is not in the file. A stream that answers nothing at
  --! all (the terminal's) has nothing to complain of.
  function buf:write(...)
    if self.closed then return nil, "closed" end
    if not self.stream.write then
      return nil, "write mode was not enabled for this stream"
    end
    for i = 1, select("#", ...) do
      local ok, why = self.stream:write(tostring((select(i, ...))))
      if ok == false or (ok == nil and why ~= nil) then
        return nil, why or "write failed"
      end
    end
    return self
  end

  function buf:lines(...)
    local want = table.pack(...)
    if want.n == 0 then
      return function()
        local line, why = self:read()
        if line == nil and why ~= nil then error(why, 2) end
        return line
      end
    end
    return function()
      local r = table.pack(self:read(table.unpack(want, 1, want.n)))
      if r[1] == nil and r[2] ~= nil then error(r[2], 2) end
      return table.unpack(r, 1, r.n)
    end
  end

  function buf:close()
    if self.closed then return nil, "closed" end
    self.closed = true
    if self.stream.close then
      -- As write: a share's last block goes out here, and may not fit.
      local ok, why = self.stream:close()
      if ok == false or (ok == nil and why ~= nil) then return nil, why or "close failed" end
    end
    return true
  end

  function buf:seek(whence, offset)
    if not self.stream.seek then return nil, "not seekable" end
    whence, offset = whence or "cur", offset or 0
    if whence ~= "set" and whence ~= "cur" and whence ~= "end" then
      error("bad argument #1 (set, cur or end expected, got " .. tostring(whence) .. ")", 2)
    end
    -- The stream stands further on than the program: by what was read ahead.
    if whence == "cur" then offset = offset - ahead(self) end
    local at, why = self.stream:seek(whence, offset)
    if not at then return nil, why end
    self.readBuf, self.readPos = "", 1
    return at
  end

  function buf:flush()
    -- No write buffering in this minimal implementation
    return self
  end

  -- There to be called: writes go straight through whatever is asked.
  function buf:setvbuf() return true end

  return buf
end

return buffer
