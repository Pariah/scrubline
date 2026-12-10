-- The engine. Scrubline never replaces a chat window's AddMessage (that tainted Blizzard's chat code in Chat Cleaner:
-- the battleground join-summary loop, the boss-fight whisper error). Two sanctioned hooks instead:
--   1. Message event filters (ChatFrameUtil.AddMessageEventFilter) for every CHAT_MSG_* line: shorten or hide it
--      before Blizzard builds the chat line. Blizzard already skips filters when an argument is secret.
--   2. A hooksecurefunc post-hook on each window's AddMessage for what only exists once the line is built (channel
--      tags, player-name brackets) and for system lines Blizzard prints straight to the window (level up). The new
--      line is rewritten in place with the window's TransformMessages, or dropped with RemoveMessagesByPredicate:
--      both are ScrollingMessageFrameSecureMixin methods, which run as untainted even when an addon calls them.
-- Nothing is touched while chat is locked down (boss encounters) or when the text is secret or carries a Questie link.
--
-- A filter is S.AddFilter{ key, events = { CHAT_MSG_X = fn }, direct = fn, display = fn, mode = fn }:
--   events[e](msg, ctx) -> nil (not mine), S.HIDE, or the new text. ctx = { frame, event, lineID, args } (args[1] is
--     arg2, the sender; args[12] is arg13, a Battle.net account ID); set
--     ctx.perFrame = true when the answer depends on the window (otherwise it is worked out once per line).
--   direct(msg) -> same, for SYSTEM lines that reach a window without an event.
--   display(msg) -> new text or nil, for every line in every window.
local _, S = ...

S.HIDE = {}
S.filters, S.filterList = {}, {}

local byEvent, eventOrder = {}, {}
local directs, displays = {}, {}

function S.AddFilter(def)
    S.filters[def.key] = def
    S.filterList[#S.filterList + 1] = def
    for event, fn in pairs(def.events or {}) do
        if not byEvent[event] then
            byEvent[event] = {}
            eventOrder[#eventOrder + 1] = event
        end
        local list = byEvent[event]
        list[#list + 1] = { def = def, fn = fn }
    end
    if def.direct then directs[#directs + 1] = def end
    if def.display then displays[#displays + 1] = def end
end

--------------------------------------------------------------------------------
-- Guards
--------------------------------------------------------------------------------
local canaccessvalue, issecretvalue = canaccessvalue, issecretvalue

function S.Accessible(v)
    if canaccessvalue then return canaccessvalue(v) end
    if issecretvalue then return not issecretvalue(v) end
    return true
end

-- Fails closed: if the lockdown query errors, treat chat as locked.
function S.Locked()
    local f = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if not f then return false end
    local ok, locked = pcall(f)
    return not ok or locked ~= false
end

-- EllesmereUI Chat hides Blizzard's chat text and shows its own copy, taken from AddMessage's arguments, with
-- Blizzard's invisible link hit-zones kept under it. Editing Blizzard's stored line afterwards would not show and
-- could shift those hit-zones, so while it is loaded the post-hook edits nothing (event filters still work: they
-- change the text before AddMessage). Its own "Shortened channel names" option covers the channel tags.
S.FOREIGN_CHAT = "EllesmereUIChat"
local foreign
function S.ForeignChat()
    if foreign ~= nil then return foreign end
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(S.FOREIGN_CHAT)
    if loaded then foreign = true end
    return loaded and true or false
end
-- Every non-load-on-demand addon is in by PLAYER_LOGIN: settle the answer then.
S.On("PLAYER_LOGIN", function() foreign = nil; foreign = S.ForeignChat() end)

local function Untouchable(msg)
    return type(msg) ~= "string" or msg:find("|Hquestie", 1, true) ~= nil
end

--------------------------------------------------------------------------------
-- 1. Event filters. One callback per event runs every enabled filter's handler until one answers. The answer is
--    kept per line ID: the callback runs once per window, and counters (auctions) must count a line once.
--------------------------------------------------------------------------------
local answers, answerCount = {}, 0
local NONE = {}

local function Answer(event, msg, ctx)
    for _, h in ipairs(byEvent[event]) do
        if S.IsOn(h.def.key) then
            local res = h.fn(msg, ctx)
            if res ~= nil then return res end
        end
    end
    return NONE
end

local function OnEvent(frame, event, msg, ...)
    if Untouchable(msg) or S.Locked() then return false end
    local lineID = select(10, ...)
    local key = type(lineID) == "number" and lineID ~= 0 and lineID or nil
    local res = key and answers[key]
    if res == nil then
        local ctx = { frame = frame, event = event, lineID = key, args = { ... } }
        res = Answer(event, msg, ctx)
        if key and not ctx.perFrame then
            if answerCount > 300 then wipe(answers); answerCount = 0 end
            answers[key] = res
            answerCount = answerCount + 1
        end
    end
    if res == S.HIDE then return true end
    if res == NONE or res == msg then return false end
    return false, res, ...
end

function S.RegisterEventFilters()
    for _, event in ipairs(eventOrder) do ChatFrameUtil.AddMessageEventFilter(event, OnEvent) end
end

--------------------------------------------------------------------------------
-- 2. The AddMessage post-hook.
--------------------------------------------------------------------------------
local hooked = setmetatable({}, { __mode = "k" })
local printing = false
local systemID

local function SystemID()
    if not systemID then
        local info = ChatTypeInfo and ChatTypeInfo.SYSTEM
        systemID = info and info.id or -1
    end
    return systemID
end

-- What the hook would make of a line: S.HIDE, new text, or the same text.
function S.Rewrite(msg, typeID)
    local out = msg
    if typeID == SystemID() then
        for _, def in ipairs(directs) do
            if S.IsOn(def.key) then
                local res = def.direct(out)
                if res == S.HIDE then return S.HIDE end
                if res then out = res break end
            end
        end
    end
    for _, def in ipairs(displays) do
        if S.IsOn(def.key) then out = def.display(out) or out end
    end
    return out
end

local function OnAddMessage(frame, msg, _, _, _, typeID)
    if printing or S.ForeignChat() or Untouchable(msg) or not S.Accessible(msg) or S.Locked() then return end
    local out = S.Rewrite(msg, typeID)
    if out == msg then return end
    local function Same(m) return S.Accessible(m) and m == msg end
    if out == S.HIDE then
        frame:RemoveMessagesByPredicate(Same)
    else
        frame:TransformMessages(Same, function(_, ...) return out, ... end)
    end
end

function S.HookFrame(frame)
    if not frame or hooked[frame] or type(frame.AddMessage) ~= "function" then return end
    if not (frame.TransformMessages and frame.RemoveMessagesByPredicate) then return end
    hooked[frame] = true
    hooksecurefunc(frame, "AddMessage", OnAddMessage)
end

function S.EachChatFrame(fn)
    for _, name in ipairs(CHAT_FRAMES or {}) do
        local f = _G[name]
        if f then fn(f) end
    end
end

function S.HookAllFrames()
    S.EachChatFrame(S.HookFrame)
end

-- Our own lines (money, summaries, notices) go to every window that shows `group`, in that group's colour. Whisper
-- pop-outs are left out: Blizzard keeps those to one conversation.
function S.Print(group, text)
    local info = ChatTypeInfo and ChatTypeInfo[group]
    local r, g, b, id = 1, 1, 0, nil
    if info then r, g, b, id = info.r, info.g, info.b, info.id end
    printing = true
    S.EachChatFrame(function(f)
        if not f.privateMessageList and f.ContainsMessageGroup and f:ContainsMessageGroup(group) then
            local ok, err = pcall(f.AddMessage, f, text, r, g, b, id)
            if not ok then geterrorhandler()(err) end
        end
    end)
    printing = false
end

--------------------------------------------------------------------------------
-- Start: filters and hooks go in when the files are loaded (chat windows already exist), so even login lines are
-- seen. Temporary windows (whisper pop-outs) are hooked as they open.
--------------------------------------------------------------------------------
S.On("ADDON_LOADED", function(_, name)
    if name ~= S.name then return end
    S.RegisterEventFilters()
    S.HookAllFrames()
    if type(FCF_OpenTemporaryWindow) == "function" then hooksecurefunc("FCF_OpenTemporaryWindow", S.HookAllFrames) end
end)
