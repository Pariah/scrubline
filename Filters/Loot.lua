-- Loot & money: Loot, Money, Honor, Auctions. Behaviour: _dev/FEATURES.md.
local _, S = ...
local G, Match, Paint = S.G, S.Match, S.Paint

-- The sample lines in the options window (chat colours are Blizzard's defaults).
local function C(hex, text) return "|cff" .. hex .. text .. "|r" end
local GOLD = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
local SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
local COPPER = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"

--------------------------------------------------------------------------------
-- Loot
--------------------------------------------------------------------------------
-- Own lines first, the multiple forms before the single ones (the single pattern would swallow "x3").
local SELF = {
    "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF",
    "LOOT_ITEM_CREATED_SELF_MULTIPLE", "LOOT_ITEM_CREATED_SELF",
    "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF",
    "LOOT_ITEM_REFUND_MULTIPLE", "LOOT_ITEM_REFUND",
}
local OTHERS = {
    "LOOT_ITEM_BONUS_ROLL_MULTIPLE", "LOOT_ITEM_BONUS_ROLL",
    "LOOT_ITEM_MULTIPLE", "LOOT_ITEM",
    "LOOT_ITEM_PUSHED_MULTIPLE", "LOOT_ITEM_PUSHED",
}
local CURRENCY = { "CURRENCY_GAINED_MULTIPLE_BONUS", "CURRENCY_GAINED_MULTIPLE", "CURRENCY_GAINED" }
-- New collection entries: GlobalString of the line, GlobalString of its label.
local COLLECTIONS = {
    { "ERR_LEARN_MOUNT_S", "MOUNTS", "Mounts" },
    { "ERR_LEARN_COMPANION_S", "COMPANIONS", "Companions" },
    { "ERR_LEARN_TOY_S", "TOY_BOX", "Toy Box" },
    { "ERR_LEARN_HEIRLOOM_S", "HEIRLOOMS", "Heirlooms" },
    { "ERR_LEARN_TRANSMOG_S", "WARDROBE", "Appearances" },
    { "BATTLE_PET_NEW_PET", "PETS", "Pets" },
}

-- Captures -> item (the one with a link, else the last text), count, and the other text (a player's name).
local function Parse(...)
    local count, rest = S.Split(...)
    local item, name
    for i, v in ipairs(rest) do
        if v:find("|H", 1, true) then item = table.remove(rest, i) break end
    end
    if not item then item = table.remove(rest) end
    name = rest[1]
    return item, count, name
end

local function OwnItem(msg, list)
    for _, key in ipairs(list) do
        local caps = { Match(key, msg) }
        if caps[1] then
            local item, count = Parse(unpack(caps))
            if item then return S.Plus(S.Subject(item), count) end
        end
    end
end

S.AddFilter({
    key = "loot", section = "loot", title = "Loot",
    desc = "Your loot, others' loot, currency, new mounts and pets.",
    before = C("00aa00", "You receive loot: |cff1eff00[Linen Cloth]|rx3."),
    after = Paint("dim", "+") .. " |cff1eff00Linen Cloth|r " .. Paint("off", "(3)"),
    events = {
        CHAT_MSG_LOOT = function(msg)
            local own = OwnItem(msg, SELF)
            if own then return own end
            for _, key in ipairs(OTHERS) do
                local caps = { Match(key, msg) }
                if caps[1] then
                    local item, count, name = Parse(unpack(caps))
                    if item and name then
                        local thing = S.Subject(item)
                        if count and count > 1 then thing = thing .. " " .. Paint("off", "(" .. count .. ")") end
                        return S.Note(S.Bare(name), thing)
                    end
                end
            end
        end,
        CHAT_MSG_CURRENCY = function(msg)
            return OwnItem(msg, CURRENCY)
        end,
        CHAT_MSG_SYSTEM = function(msg)
            for _, c in ipairs(COLLECTIONS) do
                local name = Match(c[1], msg)
                if name then return S.Labeled(G(c[2], c[3]), S.Subject(name)) end
            end
        end,
    },
})

--------------------------------------------------------------------------------
-- Money: Blizzard's money lines go; every change to your money prints one line with coins instead.
--------------------------------------------------------------------------------
local function Coins(copper, red)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local key = red and "red" or "white"
    local parts = {}
    if g > 0 then parts[#parts + 1] = Paint(key, S.Group(g)) .. GOLD end
    if s > 0 then parts[#parts + 1] = Paint(key, tostring(s)) .. SILVER end
    if c > 0 then parts[#parts + 1] = Paint(key, tostring(c)) .. COPPER end
    return table.concat(parts, " ")
end
S.Coins = Coins

local function Escape(s) return (s:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")) end

-- An amount ends the line or is followed by punctuation or the next amount ("1 Gold, 24 Silver."). A word after it
-- means a name that merely holds a coin word ("Quest accepted: Return 10 Silver Ingots").
local function StandsAlone(msg, pattern)
    local from = 1
    while true do
        local _, e = msg:find(pattern, from)
        if not e then return false end
        local after = msg:sub(e + 1)
        if after:find("^%s*$") or after:find("^%s*%p") or after:find("^%s+%d") then return true end
        from = e + 1
    end
end

-- Does a system line carry an amount of money (words, coin icons, or colour-blind symbols)?
local function HasMoney(msg)
    if msg:find("UI%-GoldIcon") or msg:find("UI%-SilverIcon") or msg:find("UI%-CopperIcon") then return true end
    local sep = G("LARGE_NUMBER_SEPERATOR")
    if sep then msg = msg:gsub("(%d)" .. Escape(sep) .. "(%d)", "%1%2") end
    for _, key in ipairs({ "GOLD_AMOUNT", "SILVER_AMOUNT", "COPPER_AMOUNT" }) do
        local fmt = G(key)
        if fmt and StandsAlone(msg, S.Pattern(fmt, true):sub(2)) then return true end
    end
    if GetCVar and GetCVar("colorblindMode") == "1" then
        for _, key in ipairs({ "GOLD_AMOUNT_SYMBOL", "SILVER_AMOUNT_SYMBOL", "COPPER_AMOUNT_SYMBOL" }) do
            local sym = G(key)
            if sym and msg:find("%d" .. Escape(sym) .. "%f[%A]") then return true end
        end
    end
    return false
end

local Money = { last = nil }

local function HeldOpen()
    return S.open[S.NPC.merchant] or S.open[S.NPC.mail] or S.open[S.NPC.trainer]
end

function Money.Update()
    local now = GetMoney()
    if not Money.last or not S.IsOn("money") then Money.last = now return end
    if HeldOpen() then return end -- summed when the window closes
    if S.open[S.NPC.auction] or (UnitOnTaxi and UnitOnTaxi("player")) then Money.last = now return end
    local diff = now - Money.last
    Money.last = now
    if diff > 0 then
        S.Print("MONEY", Paint("dim", "+") .. " " .. Coins(diff))
    elseif diff < 0 then
        S.Print("MONEY", Paint("red", "-") .. " " .. Coins(-diff, true))
    end
end

S.On("PLAYER_ENTERING_WORLD", function() Money.last = GetMoney() end)
S.On("PLAYER_MONEY", Money.Update)
S.Listen("closed", function(kind)
    if kind ~= S.NPC.merchant and kind ~= S.NPC.mail and kind ~= S.NPC.trainer then return end
    if HeldOpen() or not Money.last then return end
    -- A net gain prints once; a net loss (buying, postage, training) prints nothing.
    if GetMoney() < Money.last then Money.last = GetMoney() else Money.Update() end
end)
S.Money = Money

S.AddFilter({
    key = "money", section = "loot", title = "Money",
    desc = "One gain or loss line with coins, summed at vendors and the mailbox.",
    before = C("ffff00", "You loot 1 Gold, 24 Silver, 5 Copper"),
    after = Paint("dim", "+") .. " " .. Paint("white", "1") .. GOLD .. " " .. Paint("white", "24") .. SILVER .. " " .. Paint("white", "5") .. COPPER,
    events = {
        CHAT_MSG_MONEY = function() return S.HIDE end,
        CHAT_MSG_SYSTEM = function(msg) if HasMoney(msg) then return S.HIDE end end,
    },
})

--------------------------------------------------------------------------------
-- Honor: As is / Shorten / Hide (S.db.honor).
--------------------------------------------------------------------------------
local function HonorShort(msg)
    local label = G("HONOR", "Honor")
    for _, key in ipairs({ "COMBATLOG_HONORGAIN", "COMBATLOG_HONORGAIN_NO_RANK" }) do
        local caps = { Match(key, msg, true) }
        if caps[1] then
            local n, rest = S.Split(unpack(caps))
            -- "Name dies, honorable kill Rank: Private (12 Honor Points)": the name is first, the rank second.
            if n then return S.Amount(n, label, S.Subject(rest[1])) end
        end
    end
    local n = Match("COMBATLOG_HONORAWARD", msg, true)
    if n then return S.Amount(n, label) end
    n = Match("COMBATLOG_ARENAPOINTSAWARD", msg, true)
    if n then return S.Amount(n, G("ARENA_POINTS", "Arena Points")) end
end

local function IsHonor(msg)
    return Match("COMBATLOG_HONORGAIN", msg, true) or Match("COMBATLOG_HONORGAIN_NO_RANK", msg, true)
        or Match("COMBATLOG_HONORAWARD", msg, true) or Match("COMBATLOG_ARENAPOINTSAWARD", msg, true)
end

S.AddFilter({
    key = "honor", section = "loot", title = "Honor", modes = true,
    desc = "Honorable kills and honor awards.",
    before = C("e0ca0a", "Defias Rogue dies, honorable kill Rank: Private (12 Honor Points)"),
    after = {
        asis = C("e0ca0a", "Defias Rogue dies, honorable kill Rank: Private (12 Honor Points)"),
        shorten = Paint("dim", "+") .. " " .. Paint("white", "12") .. " " .. Paint("white", "Honor:") .. " " .. Paint("subject", "Defias Rogue"),
        hide = "hidden",
    },
    events = {
        CHAT_MSG_COMBAT_HONOR_GAIN = function(msg)
            if S.db.honor == "hide" then return S.HIDE end
            return HonorShort(msg)
        end,
        CHAT_MSG_SYSTEM = function(msg)
            if not IsHonor(msg) then return end
            if S.db.honor == "hide" then return S.HIDE end
            return HonorShort(msg)
        end,
    },
})

--------------------------------------------------------------------------------
-- Auctions: created / cancelled lines wait while the Auction House is open; one summary each when it closes.
--------------------------------------------------------------------------------
local held = { started = 0, removed = 0 }

local function Label(key, fallback) return (G(key, fallback):gsub("%.$", "")) end

local function Started(n)
    return S.Plus(Paint("white", Label("ERR_AUCTION_STARTED", "Auction created.")), n)
end
local function Removed(n)
    local out = Paint("red", "- " .. Label("ERR_AUCTION_REMOVED", "Auction cancelled."))
    if n > 1 then out = out .. " " .. Paint("off", "(" .. n .. ")") end
    return out
end

S.Listen("closed", function(kind)
    if kind ~= S.NPC.auction then return end
    local started, removed = held.started, held.removed
    held.started, held.removed = 0, 0
    if not S.IsOn("auctions") then return end
    if removed > 0 then S.Print("SYSTEM", Removed(removed)) end
    if started > 0 then S.Print("SYSTEM", Started(started)) end
end)

S.AddFilter({
    key = "auctions", section = "loot", title = "Auctions",
    desc = "Held while the Auction House is open, one summary when it closes.",
    before = C("ffff00", "Auction created.") .. " " .. Paint("off", "x5"),
    after = Paint("dim", "+") .. " " .. Paint("white", "Auction created") .. " " .. Paint("off", "(5)"),
    events = {
        CHAT_MSG_SYSTEM = function(msg)
            local open = S.open[S.NPC.auction]
            if msg == G("ERR_AUCTION_STARTED") then
                if open then held.started = held.started + 1 return S.HIDE end
                return Started(1)
            elseif msg == G("ERR_AUCTION_REMOVED") then
                if open then held.removed = held.removed + 1 return S.HIDE end
                return Removed(1)
            end
            local item = Match("ERR_AUCTION_SOLD_S", msg)
            if item then
                local fmt = G("AUCTION_SOLD_MAIL_SUBJECT", "Auction successful: %s")
                local head = fmt:gsub("%%s", ""):gsub("%s*$", "")
                return Paint("off", "!") .. Paint("green", head) .. " " .. S.Subject(item)
            end
        end,
    },
})
S.auctionsHeld = held
