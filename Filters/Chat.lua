-- Chat: Channel names, Player names, Player status. Hush in instances (the Quiet section) is at the bottom.
local _, S = ...
local G, Match, Paint = S.G, S.Match, S.Paint

local function C(hex, text) return "|cff" .. hex .. text .. "|r" end

--------------------------------------------------------------------------------
-- Channel names. Group tags come from the CHAT_*_GET strings ("|Hchannel:PARTY|h[Party]|h %s: "): the part before
-- " %s" is the tag as Blizzard prints it, and only its bracketed label changes. Abbreviations are the slash letters.
--------------------------------------------------------------------------------
local TAGS = {
    { "CHAT_PARTY_LEADER_GET", "PL" }, { "CHAT_PARTY_GET", "P" },
    { "CHAT_RAID_LEADER_GET", "RL" }, { "CHAT_RAID_GET", "R" },
    { "CHAT_INSTANCE_CHAT_LEADER_GET", "IL" }, { "CHAT_INSTANCE_CHAT_GET", "I" },
    { "CHAT_BATTLEGROUND_LEADER_GET", "BGL" }, { "CHAT_BATTLEGROUND_GET", "BG" },
    { "CHAT_GUILD_GET", "G" }, { "CHAT_OFFICER_GET", "O" },
    { "CHAT_RAID_WARNING_GET", "|cffff0000!|r" },
}

local tags -- built on first use: { { find = full tag, put = short tag } }
local function Tags()
    if tags then return tags end
    tags = {}
    for _, t in ipairs(TAGS) do
        local fmt = G(t[1])
        local head = fmt and fmt:match("^(.-)%s*%%s")
        local label = head and head:match("%[(.-)%]")
        if label then
            local i, j = head:find("[" .. label .. "]", 1, true)
            tags[#tags + 1] = { find = head, put = head:sub(1, i - 1) .. t[2] .. head:sub(j + 1) }
        end
    end
    return tags
end

-- A tag counts only at the start of the line (after a timestamp at most), never inside what someone typed.
local function Lead(msg, at)
    return at <= 60 and not msg:sub(1, at - 1):find("|Hplayer", 1, true)
end

local function Channels(msg)
    -- "Changed Channel: [2. Trade - City]" -> "2. Trade - City" (the channel link stays).
    local fmt = G("CHAT_YOU_CHANGED_NOTICE")
    local prefix = fmt and fmt:match("^(.-)|Hchannel")
    if prefix and prefix ~= "" and msg:sub(1, #prefix) == prefix then
        local link, name, rest = msg:sub(#prefix + 1):match("^(|Hchannel:[^|]-|h)%[(.-)%]|h(.*)$")
        if link then return link .. name .. "|h" .. rest end
    end
    local out = msg
    for _, t in ipairs(Tags()) do
        local at = out:find(t.find, 1, true)
        if at and Lead(out, at) then
            out = out:sub(1, at - 1) .. t.put .. out:sub(at + #t.find)
            break
        end
    end
    -- Numbered channels: "[2. Trade - City]" -> "2."
    local at = out:find("|Hchannel:", 1, true)
    if at and Lead(out, at) then
        out = out:gsub("(|Hchannel:[^|]-|h)%[(%d+)%.[^%]]*%]|h", "%1%2.|h", 1)
    end
    if out ~= msg then return out end
end

S.AddFilter({
    key = "channels", section = "chat", title = "Channel names",
    desc = "[Party] becomes P, [1. General - Elwynn] becomes 1.",
    foreignNote = "Off under EllesmereUI Chat. Use its Shortened channel names.",
    before = C("aaaaff", "[Party] |cfffff468[Vex]|r: pull after drink?"),
    after = C("aaaaff", "P |cfffff468[Vex]|r: pull after drink?"),
    display = Channels,
})

--------------------------------------------------------------------------------
-- Player names: no brackets, and a cross-realm "Name-Realm" shows as "Name" (the link keeps the realm).
--------------------------------------------------------------------------------
local function Names(msg)
    if not msg:find("player:", 1, true) then return end
    local out = msg:gsub("(|H[B]?[N]?player:[^|]*|h)%[(.-)%]|h", "%1%2|h")
    out = out:gsub("(|Hplayer:[^|]*|h)(.-)|h", function(link, shown)
        return link .. shown:gsub("^(|c%x%x%x%x%x%x%x%x)([^|%-]+)%-[^|]+", "%1%2"):gsub("^([^|%-]+)%-[^|]+", "%1") .. "|h"
    end)
    if out ~= msg then return out end
end

S.AddFilter({
    key = "names", section = "chat", title = "Player names",
    desc = "No brackets, no realm on cross-realm names.",
    foreignNote = "Off under EllesmereUI Chat, which draws the names.",
    before = C("40ff40", "[Guild] |cffc69b6d[Brakka-Ashenvale]|r: gz"),
    after = C("40ff40", "[Guild] |cffc69b6dBrakka|r: gz"),
    display = Names,
})

--------------------------------------------------------------------------------
-- Player status: AFK, DND, rested.
--------------------------------------------------------------------------------
local function Away() return G("FRIENDS_LIST_AWAY", "Away") end
local function Busy() return G("FRIENDS_LIST_BUSY", "Busy") end
local function Rested() return G("TUTORIAL_TITLE26", "Rested") end

S.AddFilter({
    key = "status", section = "chat", title = "Player status",
    desc = "AFK, DND and rested, as short tags.",
    before = C("ffff00", "You are now AFK: Away from Keyboard"),
    after = Paint("orange", "+ Away"),
    events = {
        CHAT_MSG_SYSTEM = function(msg)
            if msg == G("MARKED_AFK") then return Paint("orange", "+ " .. Away()) end
            if msg == G("CLEARED_AFK") then return Paint("green", "- " .. Away()) end
            local note = Match("MARKED_AFK_MESSAGE", msg)
            if note then
                if note == G("DEFAULT_AFK_MESSAGE") then return Paint("orange", "+ " .. Away()) end
                return Paint("orange", "+ " .. Away() .. ":") .. " " .. Paint("white", note)
            end
            if msg == G("CLEARED_DND") then return Paint("green", "- " .. Busy()) end
            note = Match("MARKED_DND", msg)
            if note then
                if note == G("DEFAULT_DND_MESSAGE") then return Paint("busy", "+ " .. Busy()) end
                return Paint("busy", "+ " .. Busy() .. ":") .. " " .. Paint("white", note)
            end
            if msg == G("ERR_EXHAUSTION_WELLRESTED") then return Paint("dim", "+ " .. Rested()) end
            if msg == G("ERR_EXHAUSTION_NORMAL") then return Paint("orange", "- " .. Rested()) end
        end,
    },
})

--------------------------------------------------------------------------------
-- Hush in instances (Quiet): three "you're not in that group" lines BGs and dungeons spam.
--------------------------------------------------------------------------------
local HUSH = { "ERR_NOT_IN_INSTANCE_GROUP", "ERR_NOT_IN_RAID", "ERR_QUEST_ALREADY_ON" }

S.AddFilter({
    key = "hush", section = "quiet", title = "Hush in instances",
    desc = "\"You are not in a raid group\" and friends, inside instances only.",
    before = C("ffff00", "You are not in a raid group"),
    after = "hidden",
    events = {
        CHAT_MSG_SYSTEM = function(msg)
            for _, key in ipairs(HUSH) do
                if msg == G(key) then
                    if IsInInstance() then return S.HIDE end
                    return
                end
            end
        end,
    },
})
