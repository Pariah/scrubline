-- Text helpers shared by the filters: GlobalString lookups, patterns built from them, link brackets, and the small
-- colour vocabulary every rewritten line uses.
--   S.G(name, fallback)        a GlobalString, or the fallback when the client lacks it
--   S.Pattern(fmt, open)       "^...$" Lua pattern from a format string: %s -> (.+), %d -> (%d+); open = no "$"
--   S.Match(name, msg, open)   captures of msg against GlobalString `name` (nil when the string is missing)
--   S.Unbracket(text)          "|H..|h[Name]|h" -> "|H..|hName|h" for every link in text
--   S.Bare(text)               a captured name with plain [ ] around it loses them
--   S.Paint(key, text)         text in one of the S.COLOR tokens
--   S.Subject(text)            links keep their own colour; plain text is painted as the subject
local _, S = ...

function S.G(name, fallback)
    local v = _G[name]
    if type(v) == "string" and v ~= "" then return v end
    return fallback
end

local MAGIC = "([%^%$%(%)%%%.%[%]%*%+%-%?])"
local patterns = {}

function S.Pattern(fmt, open)
    local key = fmt .. (open and "\001" or "")
    local p = patterns[key]
    if p then return p end
    p = fmt:gsub("%%%d*%$?([sd])", function(c) return c == "s" and "\001" or "\002" end)
    p = p:gsub(MAGIC, "%%%1")
    p = p:gsub("\001", "(.+)"):gsub("\002", "(%%d+)")
    p = "^" .. p .. (open and "" or "$")
    patterns[key] = p
    return p
end

function S.Match(name, msg, open)
    local fmt = S.G(name)
    if not fmt then return nil end
    return msg:match(S.Pattern(fmt, open))
end

function S.Unbracket(text)
    return (text:gsub("(|H[^|]+|h)%[(.-)%]|h", "%1%2|h"))
end

function S.Bare(text)
    text = S.Unbracket(text)
    return text:match("^%[(.*)%]$") or text
end

-- "|cff..|Hplayer:Vex|h[Vex]|h|r" -> "Vex": colours, links and brackets gone (for comparing names).
function S.Plain(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
    return (text:gsub("^%[(.*)%]$", "%1"))
end

-- 0..1 colour channels -> "rrggbb"
function S.Hex(r, g, b)
    local function c(v) return math.max(0, math.min(255, math.floor((v or 1) * 255 + 0.5))) end
    return ("%02x%02x%02x"):format(c(r), c(g), c(b))
end

-- Numbers in captures: the first capture that reads as a number, and the others in order.
function S.Split(...)
    local num, rest = nil, {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        local n = tonumber(v)
        if n and not num then num = n else rest[#rest + 1] = v end
    end
    return num, rest
end

-- Scrubline's own colours (not the reference's): dim marks, white values, off-white notes, a warm subject yellow,
-- red for losses, orange / green for status changes.
S.COLOR = {
    dim = "9a9a9a", white = "f2f2f2", off = "c8c8c8", subject = "ffc83d",
    red = "e05a4e", orange = "ff8a3d", busy = "e0702a", green = "4fd06a",
}

function S.Paint(key, text)
    return "|cff" .. S.COLOR[key] .. text .. "|r"
end

function S.Subject(text)
    if text:find("|c", 1, true) or text:find("|H", 1, true) then return S.Unbracket(text) end
    return S.Paint("subject", S.Bare(text))
end

-- "+ text", "+ text (3)" (count only above 1)
function S.Plus(text, count)
    local out = S.Paint("dim", "+") .. " " .. text
    if count and count > 1 then out = out .. " " .. S.Paint("off", "(" .. count .. ")") end
    return out
end

-- "+ Label: subject"
function S.Labeled(label, subject)
    return S.Paint("dim", "+") .. " " .. S.Paint("white", label .. ":") .. " " .. subject
end

-- "+ 120 Label: subject" / "+ 120 Label"
function S.Amount(n, label, subject)
    local out = S.Paint("dim", "+") .. " " .. S.Paint("white", tostring(n)) .. " " .. S.Paint("white", label .. (subject and ":" or ""))
    if subject then out = out .. " " .. subject end
    return out
end

-- "- 25 Label: subject" in red
function S.Loss(n, label, subject)
    local out = S.Paint("red", "-") .. " "
    if n then out = out .. S.Paint("white", tostring(n)) .. " " end
    out = out .. S.Paint("red", label .. (subject and ":" or ""))
    if subject then out = out .. " " .. subject end
    return out
end

-- "!Name: thing"
function S.Note(name, thing)
    return S.Paint("off", "!") .. name .. S.Paint("dim", ":") .. " " .. thing
end

-- 1234567 -> "1 234 567"
function S.Group(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
    return (out:gsub("^ ", ""))
end
