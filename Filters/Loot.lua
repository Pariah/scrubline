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

--------------------------------------------------------------------------------
-- Loot rolls. Choice lines trickle in while a roll runs: hidden. The result lines come in one burst when it ends,
-- right before the winner line: held per item, then folded into the winner line. Registered before Loot, so the
-- winner's "receives loot" line that follows can be dropped here.
--------------------------------------------------------------------------------
-- LOOT_ROLL_STARTED ("[Loot]: Item") is the notice that a roll began: hidden with the picks.
local CHOICES = {
    "LOOT_ROLL_NEED_SELF", "LOOT_ROLL_NEED_SELF_OFF_SPEC", "LOOT_ROLL_GREED_SELF", "LOOT_ROLL_DISENCHANT_SELF",
    "LOOT_ROLL_PASSED_SELF_AUTO", "LOOT_ROLL_PASSED_SELF", "LOOT_ROLL_NEED", "LOOT_ROLL_GREED", "LOOT_ROLL_DISENCHANT",
    "LOOT_ROLL_PASSED_AUTO", "LOOT_ROLL_PASSED_AUTO_FEMALE", "LOOT_ROLL_PASSED", "LOOT_ROLL_STARTED",
}
-- The role-bonus form first: the plain Need pattern would take " + Role Bonus" as part of the name.
local RESULTS = {
    { "LOOT_ROLL_ROLLED_NEED_ROLE_BONUS", "need" }, { "LOOT_ROLL_ROLLED_NEED", "need" },
    { "LOOT_ROLL_ROLLED_GREED", "greed" }, { "LOOT_ROLL_ROLLED_DE", "de" }, { "LOOT_ROLL_ROLLED_TRANSMOG", "transmog" },
}
-- Winner lines that carry the winning roll themselves. Own forms first: "%s (" would take "You" for a name.
local WON_WITH_ROLL = {
    { "LOOT_ROLL_YOU_WON_NO_SPAM_NEED", "need", true }, { "LOOT_ROLL_YOU_WON_NO_SPAM_NEED_OFF_SPEC", "offspec", true },
    { "LOOT_ROLL_YOU_WON_NO_SPAM_GREED", "greed", true }, { "LOOT_ROLL_YOU_WON_NO_SPAM_DE", "de", true },
    { "LOOT_ROLL_YOU_WON_NO_SPAM_TRANSMOG", "transmog", true },
    { "LOOT_ROLL_WON_NO_SPAM_NEED", "need" }, { "LOOT_ROLL_WON_NO_SPAM_NEED_OFF_SPEC", "offspec" },
    { "LOOT_ROLL_WON_NO_SPAM_GREED", "greed" }, { "LOOT_ROLL_WON_NO_SPAM_DE", "de" },
    { "LOOT_ROLL_WON_NO_SPAM_TRANSMOGRIFICATION", "transmog" },
}
local ROLL_LABEL = {
    need = { "NEED", "Need" }, greed = { "GREED", "Greed" }, de = { "ROLL_DISENCHANT", "Disenchant" },
    offspec = { nil, "Off-Spec" }, transmog = { nil, "Transmog" },
}
local FLUSH_AFTER, RECENT_FOR = 2, 10

local rollsHeld = {} -- [item key] = { gen = n, { who, label, n, self }, ... }
local rollsWon = {}  -- [item key] = { who = name, self = true or nil, at = GetTime() }
local rollGen = 0

local function Label(kind)
    local l = ROLL_LABEL[kind]
    return l[1] and G(l[1], l[2]) or l[2]
end

-- Two lines about one roll can carry the item link in slightly different forms: held by item ID.
local function ItemKey(link)
    return link:match("|Hitem:(%d+)") or S.Plain(link)
end

-- Forever names carry surnames, and its lines don't all spell them the same way ("Keepm Krawln", "Keepm",
-- "Keepm-Realm"). The same character: realm dropped, case and spaces ignored, or a first name alone that matches.
local function NameKey(name)
    name = S.Plain(name or "")
    name = name:match("^([^%-]*)") or name
    return (name:gsub("^%s+", ""):gsub("%s+$", ""):lower())
end
local function SameName(a, b)
    a, b = NameKey(a), NameKey(b)
    if a == "" or b == "" then return false end
    if a:gsub("%s", "") == b:gsub("%s", "") then return true end
    if a:find("%s") and b:find("%s") then return false end
    return a:match("^(%S+)") == b:match("^(%S+)")
end
local function Me() return UnitName("player") or "" end

-- Forever's roll strings mostly open with a loot history link that carries a number: "|HlootHistory:%d|h[Loot]|h: ".
-- Left in, that number becomes the first capture and every capture after it slides one place. Matched without it.
-- A format with the head only matches lines with one: LOOT_ROLL_STARTED is "[Loot]: %s", bare "%s" would match all.
local HEAD_FMT, HEAD_MSG = "^|HlootHistory:%%d|h.-|h:%s*", "^|HlootHistory:%d+|h.-|h:%s*"
local function RollMatch(key, msg)
    local fmt = G(key)
    if not fmt then return nil end
    local f, hasHead = fmt:gsub(HEAD_FMT, "")
    local m, gotHead = msg:gsub(HEAD_MSG, "")
    if hasHead > 0 and gotHead == 0 then return nil end
    return m:match(S.Pattern(f))
end

local function RollText(r)
    if not r then return "" end
    return " " .. Paint("off", "(" .. r.label .. " " .. r.n .. ")")
end

local function RollList(list)
    local parts = {}
    for _, r in ipairs(list) do
        parts[#parts + 1] = S.Bare(r.who) .. " " .. r.label .. " " .. r.n
    end
    return table.concat(parts, ", ")
end

-- The held rolls for an item: the winner's, and everyone else's from the highest roll down.
local function TakeRoll(item, who, self)
    local key = ItemKey(item)
    local held = rollsHeld[key]
    rollsHeld[key] = nil
    if not held then return nil, {} end
    local mine, others = nil, {}
    for i, r in ipairs(held) do
        r.order = i
        if not mine and ((self and r.self) or SameName(r.who, who)) then mine = r else others[#others + 1] = r end
    end
    table.sort(others, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.order < b.order
    end)
    return mine, others
end

-- No winner line came: say what the rolls were, in one line.
local function FlushRolls(key, item, gen)
    local held = rollsHeld[key]
    if not held or held.gen ~= gen then return end
    rollsHeld[key] = nil
    if not S.IsOn("rolls") then return end
    S.Print("LOOT", Paint("off", "!") .. S.Subject(item) .. Paint("dim", ":") .. " " .. RollList(held))
end

local function Hold(item, who, label, n, self)
    local key = ItemKey(item)
    local held = rollsHeld[key] or {}
    for _, r in ipairs(held) do
        if r.n == n and ((self and r.self) or SameName(r.who, who)) then return S.HIDE end -- told twice
    end
    rollGen = rollGen + 1
    held.gen = rollGen
    held[#held + 1] = { who = who, label = label, n = n, self = self }
    rollsHeld[key] = held
    local gen = rollGen
    C_Timer.After(FLUSH_AFTER, function() FlushRolls(key, item, gen) end)
    return S.HIDE
end

-- The winner line, and under it (same message, so it stays with its winner when several rolls end at once) the
-- other rolls, highest first.
local function Won(item, who, self, r, others)
    rollsWon[ItemKey(item)] = { who = who, self = self, at = GetTime() }
    local line
    if self then
        line = Paint("dim", "+") .. " " .. S.Subject(item) .. RollText(r)
    else
        line = S.Note(S.Bare(who), S.Subject(item) .. RollText(r))
    end
    if others and #others > 0 then line = line .. "\n    " .. RollList(others) end
    return line
end

-- The loot line right after a win names the same thing again.
local function AfterWin(msg)
    for _, list in ipairs({ SELF, OTHERS }) do
        for _, key in ipairs(list) do
            local caps = { Match(key, msg) }
            if caps[1] then
                local item, _, name = Parse(unpack(caps))
                local won = item and rollsWon[ItemKey(item)]
                if not won then return end
                local same
                if list == SELF then same = won.self else same = not won.self and SameName(won.who, name) end
                if same and GetTime() - won.at <= RECENT_FOR then
                    rollsWon[ItemKey(item)] = nil
                    return S.HIDE
                end
                return
            end
        end
    end
end

local function Rolls(msg)
    local item = RollMatch("LOOT_ROLL_ALL_PASSED", msg)
    if item then
        rollsHeld[ItemKey(item)] = nil
        return Paint("dim", "-") .. " " .. S.Subject(item) .. " " .. Paint("off", "(" .. G("PASS", "Pass") .. ")")
    end
    item = RollMatch("LOOT_ROLL_YOU_WON", msg)
    if item then return Won(item, Me(), true, TakeRoll(item, Me(), true)) end
    local who
    who, item = RollMatch("LOOT_ROLL_WON", msg)
    if who and item then return Won(item, who, false, TakeRoll(item, who)) end
    for _, w in ipairs(WON_WITH_ROLL) do
        local caps = { RollMatch(w[1], msg) }
        if caps[1] then
            local n, rest = S.Split(unpack(caps))
            local self = w[3]
            who, item = self and Me() or rest[1], self and rest[1] or rest[2]
            if n and who and item then
                local _, others = TakeRoll(item, who, self)
                return Won(item, who, self, { label = Label(w[2]), n = n }, others)
            end
        end
    end
    for _, res in ipairs(RESULTS) do
        local caps = { RollMatch(res[1], msg) }
        if caps[1] then
            local n, rest = S.Split(unpack(caps))
            local rolled, by = rest[1], rest[2]
            if n and rolled and by then
                local self = SameName(by, Me()) or nil
                return Hold(rolled, by, Label(res[2]), n, self)
            end
        end
    end
    -- Your own losing roll: "You have rolled Greed - 55 for: Item".
    local caps = { RollMatch("LOOT_ROLL_LOST_ROLL", msg) }
    if caps[1] then
        local n, rest = S.Split(unpack(caps))
        if n and rest[1] and rest[2] then return Hold(rest[2], Me(), rest[1], n, true) end
    end
    for _, key in ipairs(CHOICES) do
        if RollMatch(key, msg) then return S.HIDE end
    end
    return AfterWin(msg)
end

S.AddFilter({
    key = "rolls", section = "loot", title = "Loot rolls",
    desc = "Need and greed picks hidden; each roll ends in the winner's line, the other rolls under it.",
    before = C("00aa00", "Need Roll - 87 for |cffa335ee[Gutripper]|r by Vex"),
    after = Paint("off", "!") .. "Vex" .. Paint("dim", ":") .. " |cffa335eeGutripper|r " .. Paint("off", "(Need 87)"),
    events = { CHAT_MSG_LOOT = Rolls },
})
S.rollsHeld, S.rollsWon = rollsHeld, rollsWon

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

-- "A buyer has been found for your auction of X." comes as CHAT_MSG_SYSTEM on the legacy AH, but Forever's AH (the
-- Mainline event set) prints it straight to the window from AUCTION_HOUSE_SHOW_NOTIFICATION, with a plain item name.
local function Sold(msg)
    local item = Match("ERR_AUCTION_SOLD_S", msg)
    if not item then return end
    local fmt = G("AUCTION_SOLD_MAIL_SUBJECT", "Auction successful: %s")
    local head = fmt:gsub("%%s", ""):gsub("%s*$", "")
    return Paint("off", "!") .. Paint("green", head) .. " " .. S.Subject(item)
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
            return Sold(msg)
        end,
    },
    direct = Sold,
})
S.auctionsHeld = held
