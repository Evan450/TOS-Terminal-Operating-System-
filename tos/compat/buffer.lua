-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Discover! Interactive
-- TOS OpenOS Compatibility - Buffered Streams
-- Minimal buffer wrapper compatible with OpenOS stream interface
-- Wraps a raw stream (with read/write/close/seek) into a buffered handle
--! Reads are buffered, writes are not: a program that never closes its file
--! has still written it. What each call answers is OpenOS's lib/buffer.lua.
--! (test_compat_streams.lua)

local buffer = {}

--- Read one more chunk ahead. True; nil at the end; nil and why on an error.
local function fill(self, n)
  local chunk, why = self.stream:read(n or 4096)
  if not chunk then return nil, why end
  self.readBuf = self.readBuf .. chunk
  return true
end

-- Take the first n bytes of what was read ahead.
local function take(self, n)
  local s = self.readBuf:sub(1, n)
  self.readBuf = self.readBuf:sub(n + 1)
  return s
end

-- A line ends at \n, \r\n or \r, as OpenOS reads it. `keep` leaves the end on.
local function readLine(self, keep)
  local from = 1
  while true do
    local i = self.readBuf:find("[\r\n]", from)
    local cr = i ~= nil and self.readBuf:byte(i) == 13
    -- A \r that is the last thing read so far may be half of a \r\n.
    if i and (not cr or i < #self.readBuf) then
      local last = (cr and self.readBuf:byte(i + 1) == 10) and i + 1 or i
      local line = take(self, last)
      return keep and line or line:sub(1, i - 1)
    end
    from = i or #self.readBuf + 1
    local ok, why = fill(self)
    if not ok then
      if why then return nil, why end
      if #self.readBuf == 0 then return nil end
      local rest = take(self, #self.readBuf)
      return keep and rest or (rest:gsub("\r$", ""))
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
    local at = self.readBuf:find("%S")
    if at then take(self, at - 1) break end
    self.readBuf = ""
    local ok, why = fill(self, 256)
    if not ok then return nil, why end
  end
  local n = 0
  while true do
    if n == #self.readBuf then
      local ok, why = fill(self, 256)
      if not ok then
        if why then return nil, why end
        break
      end
    end
    if not tonumber(self.readBuf:sub(1, n + 1) .. "0") then break end
    n = n + 1
  end
  return tonumber(take(self, n))
end

local function readAll(self)
  local parts = { self.readBuf }
  self.readBuf = ""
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
  -- read(0) asks whether anything is left.
  while #self.readBuf < math.max(want, 1) do
    local ok, why = fill(self, math.max(want - #self.readBuf, 1))
    if not ok then
      if why then return nil, why end
      break
    end
  end
  if #self.readBuf == 0 then return nil end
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
    return function()
      local r = table.pack(self:read(table.unpack(want, 1, want.n)))
      if r[1] == nil and r[2] ~= nil then error(r[2], 2) end
      return table.unpack(r, 1, r.n)
    end
  end

  function buf:close()
    if self.closed then return nil, "closed" end
    self.closed = true
    if self.stream.close then self.stream:close() end
    return true
  end

  function buf:seek(whence, offset)
    if not self.stream.seek then return nil, "not seekable" end
    whence, offset = whence or "cur", offset or 0
    if whence ~= "set" and whence ~= "cur" and whence ~= "end" then
      error("bad argument #1 (set, cur or end expected, got " .. tostring(whence) .. ")", 2)
    end
    -- The stream stands further on than the program: by what was read ahead.
    if whence == "cur" then offset = offset - #self.readBuf end
    local at, why = self.stream:seek(whence, offset)
    if not at then return nil, why end
    self.readBuf = ""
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
