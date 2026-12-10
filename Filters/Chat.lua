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
-- Class colours for names in system lines. Group members are remembered (a leaver is gone from the roster by the
-- time the line comes); friends and guild are asked when a name is unknown. The guild roster is read at most every
-- 30 s, and only on a miss: it can hold a thousand names.
--------------------------------------------------------------------------------
local classOf = {} -- [name without realm] = class file ("WARRIOR")
local guildReadAt = -math.huge

local function Short(name) return (S.Plain(name):gsub("%-.*$", "")) end

local function ClassFromLocalized(localized)
    if not localized then return nil end
    for _, t in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
        for file, name in pairs(t) do if name == localized then return file end end
    end
end

local function ReadGroup()
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and n or n - 1 do
        local unit = (raid and "raid" or "party") .. i
        local name = UnitName(unit)
        local _, file = UnitClass(unit)
        if name and file then classOf[Short(name)] = file end
    end
end

local function ReadGuild()
    if GetTime() - guildReadAt < 30 or not (IsInGuild and IsInGuild()) then return end
    guildReadAt = GetTime()
    for i = 1, GetNumGuildMembers() do
        local name, _, _, _, _, _, _, _, _, _, file = GetGuildRosterInfo(i)
        if name and file then classOf[Short(name)] = file end
    end
end

function S.ClassOf(name)
    local short = Short(name)
    if classOf[short] then return classOf[short] end
    local _, file = UnitClass(short)
    if not file and C_FriendList and C_FriendList.GetFriendInfo then
        local info = C_FriendList.GetFriendInfo(short)
        file = info and ClassFromLocalized(info.className)
    end
    if not file then ReadGuild() file = classOf[short] end
    if file then classOf[short] = file end
    return file
end

local function ClassHex(file)
    local c = file and RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
    if not c then return nil end
    return c.colorStr and c.colorStr:sub(-6) or S.Hex(c.r, c.g, c.b)
end

-- A name (plain or a player link) in its class colour; links and Blizzard's own colours are kept.
local function ClassName(text, file)
    file = file or S.ClassOf(text)
    local hex = ClassHex(file)
    local link, shown = text:match("^(|H[^|]+|h)(.-)|h$")
    if link then
        shown = S.Bare(shown)
        if hex and not shown:find("|c", 1, true) then shown = "|cff" .. hex .. shown .. "|r" end
        return link .. shown .. "|h"
    end
    if text:find("|c", 1, true) or not hex then return S.Bare(text) end
    return "|cff" .. hex .. S.Bare(text) .. "|r"
end
S.ClassName = ClassName

--------------------------------------------------------------------------------
-- Group joins and leaves: "R + Vex" / "P - Kira". A joiner not yet in the roster waits for it (1 s at most).
--------------------------------------------------------------------------------
local GROUP_LINES = {
    { "ERR_RAID_MEMBER_ADDED_S", "R", "RAID", "+" }, { "ERR_RAID_MEMBER_REMOVED_S", "R", "RAID", "-" },
    { "ERR_JOINED_GROUP_S", "P", "PARTY", "+" }, { "ERR_LEFT_GROUP_S", "P", "PARTY", "-" },
    { "ERR_INSTANCE_GROUP_ADDED_S", "I", "INSTANCE_CHAT", "+" }, { "ERR_INSTANCE_GROUP_REMOVED_S", "I", "INSTANCE_CHAT", "-" },
}
local WAIT = 1
local waiting, waitGen = {}, 0

local function GroupLine(g, name, file)
    local info = ChatTypeInfo and ChatTypeInfo[g[3]]
    local letter = info and ("|cff" .. S.Hex(info.r, info.g, info.b) .. g[2] .. "|r") or g[2]
    return letter .. " " .. Paint("dim", g[4]) .. " " .. ClassName(name, file)
end

local function FlushWaiting()
    local list = waiting
    waiting = {}
    if not S.IsOn("group") then return end
    for _, w in ipairs(list) do S.Print("SYSTEM", GroupLine(w.g, w.name)) end
end

S.On("GROUP_ROSTER_UPDATE", function() ReadGroup() FlushWaiting() end)
S.On("PLAYER_ENTERING_WORLD", ReadGroup)

S.AddFilter({
    key = "group", section = "chat", title = "Group joins and leaves",
    desc = "Party and raid joins and leaves as + and -, names in class colour.",
    before = C("ffff00", "Vex has joined the raid group."),
    after = "|cffff7f00R|r " .. Paint("dim", "+") .. " |cfffff468Vex|r",
    events = {
        CHAT_MSG_SYSTEM = function(msg)
            for _, g in ipairs(GROUP_LINES) do
                local name = Match(g[1], msg)
                if name then
                    local file = S.ClassOf(name)
                    if file or g[4] == "-" then return GroupLine(g, name, file) end
                    waiting[#waiting + 1] = { g = g, name = name }
                    waitGen = waitGen + 1
                    local gen = waitGen
                    C_Timer.After(WAIT, function() if gen == waitGen then FlushWaiting() end end)
                    return S.HIDE
                end
            end
        end,
    },
})

--------------------------------------------------------------------------------
-- Online and offline: a status dot and the name, so these never read like the + / - group lines. Battle.net
-- notices arrive as a token ("FRIEND_ONLINE"), not text: Blizzard's line is hidden and ours printed instead, with
-- Blizzard's Battle.net link. Whisper pop-outs keep Blizzard's lines (they show the notice for their player only).
--------------------------------------------------------------------------------
local function Dot(online)
    local path = online and G("FRIENDS_TEXTURE_ONLINE", "Interface\\FriendsFrame\\StatusIcon-Online")
        or G("FRIENDS_TEXTURE_OFFLINE", "Interface\\FriendsFrame\\StatusIcon-Offline")
    return "|T" .. path .. ":0|t"
end

local bnPrinted, bnCount = {}, 0

local function BattleNet(token, ctx)
    ctx.perFrame = true
    if token ~= "FRIEND_ONLINE" and token ~= "FRIEND_OFFLINE" then return end
    if ctx.frame and ctx.frame.privateMessageList then return end
    local name, lineID, account = ctx.args[1], ctx.args[10], ctx.args[12]
    if type(name) ~= "string" then return end
    local key = lineID or (token .. name)
    if not bnPrinted[key] then
        if bnCount > 100 then wipe(bnPrinted) bnCount = 0 end
        bnPrinted[key] = true
        bnCount = bnCount + 1
        local shown = name
        local info = account and C_BattleNet and C_BattleNet.GetAccountInfoByID and C_BattleNet.GetAccountInfoByID(account)
        local game = info and info.gameAccountInfo
        if game and game.characterName and game.characterName ~= "" then
            shown = shown .. " (" .. ClassName(game.characterName, ClassFromLocalized(game.className)) .. ")"
        end
        local text = shown
        if type(GetBNPlayerLink) == "function" and account then
            local category = ChatFrameUtil and ChatFrameUtil.GetChatCategory and ChatFrameUtil.GetChatCategory("BN_INLINE_TOAST_ALERT")
                or "BN_INLINE_TOAST_ALERT"
            text = GetBNPlayerLink(name, shown, account, lineID, category, 0)
        end
        S.Print("BN_INLINE_TOAST_ALERT", Dot(token == "FRIEND_ONLINE") .. " " .. text)
    end
    return S.HIDE
end

S.AddFilter({
    key = "presence", section = "chat", title = "Online and offline",
    desc = "Friends, guild and Battle.net friends coming online or going offline: a status dot and the name.",
    before = C("ffff00", "|cfffff468[Vex]|r has come online."),
    after = Dot(true) .. " |cfffff468Vex|r",
    events = {
        CHAT_MSG_SYSTEM = function(msg, ctx)
            local online = true
            local link, shown = Match("ERR_FRIEND_ONLINE_SS", msg)
            local name
            if link then
                name = "|Hplayer:" .. link .. "|h" .. shown .. "|h"
            else
                name = Match("ERR_FRIEND_OFFLINE_S", msg)
                online = false
            end
            if not name then return end
            ctx.perFrame = true
            if ctx.frame and ctx.frame.privateMessageList then return end
            return Dot(online) .. " " .. ClassName(name)
        end,
        CHAT_MSG_BN_INLINE_TOAST_ALERT = BattleNet,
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
