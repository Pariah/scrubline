-- Scrubline: namespace, saved settings, events, slash commands, the AddOns settings entry.
--   ScrublineDB (account-wide) = { filters = { [key] = bool }, honor = "asis" | "shorten" | "hide",
--                                  shadow = false (only when the options window's shadow is off) }
local ADDON, S = ...
S.name = ADDON
S.version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version") or nil

local frame = CreateFrame("Frame")
local handlers = {}

-- S.On(event, fn): fn(event, ...) runs on every fire. Several handlers per event are fine.
function S.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        frame:RegisterEvent(event)
    end
    local list = handlers[event]
    list[#list + 1] = fn
end

frame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(handlers[event]) do
        local ok, err = pcall(fn, event, ...)
        if not ok then geterrorhandler()(err) end
    end
end)

-- Change listeners: the options window redraws on "settings".
local listeners = {}
function S.Listen(what, fn)
    listeners[what] = listeners[what] or {}
    local l = listeners[what]
    l[#l + 1] = fn
end
function S.Notify(what, ...)
    for _, fn in ipairs(listeners[what] or {}) do fn(...) end
end

--------------------------------------------------------------------------------
-- Settings. Every filter defaults on; honor defaults to hide (what Chat Cleaner did).
--------------------------------------------------------------------------------
S.HONOR_MODES = { "asis", "shorten", "hide" }
S.defaults = { filters = {}, honor = "hide" }
S.db = { filters = {}, honor = "hide" } -- replaced by the saved table on ADDON_LOADED

function S.IsOn(key)
    if key == "honor" then return S.db.honor ~= "asis" end
    return S.db.filters[key] ~= false
end

function S.SetOn(key, on)
    S.db.filters[key] = on and true or false
    S.Notify("settings")
end

function S.SetHonor(mode)
    S.db.honor = mode
    S.Notify("settings")
end

-- The options window's drop shadow, on unless turned off. Not a filter: Reset page leaves it alone.
function S.ShadowOn() return S.db.shadow ~= false end

function S.SetShadow(on)
    if on then S.db.shadow = nil else S.db.shadow = false end
    S.Notify("settings")
end

function S.ResetSettings()
    wipe(S.db.filters)
    S.db.honor = S.defaults.honor
    S.Notify("settings")
end

S.On("ADDON_LOADED", function(_, name)
    if name ~= ADDON then return end
    local db = type(ScrublineDB) == "table" and ScrublineDB or {}
    if type(db.filters) ~= "table" then db.filters = {} end
    local valid = false
    for _, m in ipairs(S.HONOR_MODES) do if db.honor == m then valid = true end end
    if not valid then db.honor = S.defaults.honor end
    if db.shadow ~= false then db.shadow = nil end
    ScrublineDB = db
    S.db = db
end)

--------------------------------------------------------------------------------
-- NPC windows Money and Auctions care about, from the player interaction manager.
--------------------------------------------------------------------------------
local PIT = Enum and Enum.PlayerInteractionType or {}
S.NPC = {
    merchant = PIT.Merchant or 5,
    trainer = PIT.Trainer or 7,
    mail = PIT.MailInfo or 17,
    auction = PIT.Auctioneer or 21,
}
S.open = {} -- [interaction type] = true while that window is open

S.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(_, kind)
    if kind then S.open[kind] = true end
end)
local function Close(kind)
    if not kind or not S.open[kind] then return end
    S.open[kind] = nil
    S.Notify("closed", kind)
end
S.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind) Close(kind) end)
-- No NPC window survives a loading screen. If its HIDE never came, a window left "open" would mute money lines and
-- hold auction lines until /reload: close it here (registered before Money's own PLAYER_ENTERING_WORLD reset).
S.On("PLAYER_ENTERING_WORLD", function()
    for kind in pairs(S.open) do Close(kind) end
end)

--------------------------------------------------------------------------------
-- Slash commands
--------------------------------------------------------------------------------
SLASH_SCRUBLINE1, SLASH_SCRUBLINE2 = "/scrub", "/scrubline"
SlashCmdList.SCRUBLINE = function(msg)
    msg = strtrim(msg or ""):lower()
    S.OpenOptions(msg == "about" and "about" or nil)
end

--------------------------------------------------------------------------------
-- An entry under Options > AddOns that opens the real window.
--------------------------------------------------------------------------------
S.On("PLAYER_LOGIN", function()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local panel = CreateFrame("Frame")
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Scrubline")
    local note = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    note:SetText("Scrubline has its own options window. /scrub opens it too.")
    local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    button:SetSize(200, 26)
    button:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -14)
    button:SetText("Open Scrubline options")
    button:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        S.OpenOptions()
    end)
    local category = Settings.RegisterCanvasLayoutCategory(panel, "Scrubline")
    Settings.RegisterAddOnCategory(category)
end)
