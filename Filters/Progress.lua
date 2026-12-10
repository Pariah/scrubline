-- Progress: Experience, Reputation, Quests, Achievements, Learning (spells), Learning (crafting).
local _, S = ...
local G, Match, Paint = S.G, S.Match, S.Paint

local function C(hex, text) return "|cff" .. hex .. text .. "|r" end

--------------------------------------------------------------------------------
-- Experience
--------------------------------------------------------------------------------
-- Level up: Blizzard prints it straight to the window (no event), so it is a `direct` rule too.
local function LevelUp(msg)
    local fmt = G("LEVEL_UP")
    if not fmt then return end
    local pattern = S.Pattern(fmt)
    -- The level is a coloured link: match any link where the string has one.
    if fmt:find("|H", 1, true) then
        pattern = S.Pattern((fmt:gsub("|c%x%x%x%x%x%x%x%x|H.-|h.-|h|r", "\003")))
        pattern = pattern:gsub("\003", "(|c%%x+|H.-|h.-|h|r)")
    end
    local caps = { msg:match(pattern) }
    if not caps[1] then return end
    for _, v in ipairs(caps) do
        if v:find("|H", 1, true) then return Paint("off", "!") .. S.Unbracket(v) .. Paint("white", "!") end
    end
    return Paint("off", "!") .. Paint("white", G("LEVEL", "Level") .. " " .. caps[#caps] .. "!")
end

local XP = function() return G("XP", "XP") end

S.AddFilter({
    key = "experience", section = "progress", title = "Experience",
    desc = "Kills, exploration and level-ups. Bonus details dropped.",
    before = C("6f6fff", "Defias Thug dies, you gain 120 experience. (+60 exp Rested bonus)"),
    after = Paint("dim", "+") .. " " .. Paint("white", "120") .. " " .. Paint("white", "XP:") .. " " .. Paint("subject", "Defias Thug"),
    events = {
        CHAT_MSG_COMBAT_XP_GAIN = function(msg)
            -- Every rested / group / raid variant starts with the base line, so match its start only.
            local caps = { Match("COMBATLOG_XPGAIN_FIRSTPERSON", msg, true) }
            if caps[1] then
                local n, rest = S.Split(unpack(caps))
                if n and rest[1] then return S.Amount(n, XP(), S.Subject(rest[1])) end
            end
            local n = Match("COMBATLOG_XPGAIN_FIRSTPERSON_UNNAMED", msg, true)
            if n then return S.Amount(n, XP()) end
        end,
        CHAT_MSG_SYSTEM = function(msg)
            local caps = { Match("ERR_ZONE_EXPLORED_XP", msg, true) }
            if caps[1] then
                local n, rest = S.Split(unpack(caps))
                if n and rest[1] then return S.Amount(n, XP(), S.Subject(rest[1])) end
            end
            -- Quest XP is also reported in the XP channel.
            if Match("ERR_QUEST_REWARD_EXP_I", msg) then return S.HIDE end
            return LevelUp(msg)
        end,
    },
    direct = LevelUp,
})

--------------------------------------------------------------------------------
-- Reputation
--------------------------------------------------------------------------------
local function Rep() return G("REPUTATION", "Reputation") end

S.AddFilter({
    key = "reputation", section = "progress", title = "Reputation",
    desc = "Gains and losses with every faction.",
    before = C("8080ff", "Your Stormwind reputation has increased by 25."),
    after = Paint("dim", "+") .. " " .. Paint("white", "25") .. " " .. Paint("white", "Reputation:") .. " Stormwind",
    events = {
        CHAT_MSG_COMBAT_FACTION_CHANGE = function(msg)
            local caps = { Match("FACTION_STANDING_INCREASED", msg, true) }
            if caps[1] then
                local n, rest = S.Split(unpack(caps))
                if n and rest[1] then return S.Amount(n, Rep(), S.Bare(rest[1])) end
            end
            caps = { Match("FACTION_STANDING_DECREASED", msg, true) }
            if caps[1] then
                local n, rest = S.Split(unpack(caps))
                if n and rest[1] then return S.Loss(n, Rep(), S.Bare(rest[1])) end
            end
            local faction = Match("FACTION_STANDING_INCREASED_GENERIC", msg)
            if faction then return S.Paint("dim", "+ " .. Rep() .. ":") .. " " .. S.Bare(faction) end
            faction = Match("FACTION_STANDING_DECREASED_GENERIC", msg)
            if faction then return S.Loss(nil, Rep(), S.Bare(faction)) end
        end,
    },
})

--------------------------------------------------------------------------------
-- Quests (system lines only: players' chat is never searched)
--------------------------------------------------------------------------------
local NOT_COMPLETIONS = { "ERR_QUEST_ALREADY_DONE", "ERR_QUEST_ALREADY_DONE_DAILY", "ERR_QUEST_FAILED_TOO_MANY_DAILY_QUESTS_I",
    "NO_DAILY_QUESTS_REMAINING" }

S.AddFilter({
    key = "quests", section = "progress", title = "Quests",
    desc = "Accepted and completed quests.",
    before = C("ffff00", "Quest accepted: The Defias Brotherhood"),
    after = Paint("dim", "+") .. " " .. Paint("white", "Accepted:") .. " " .. Paint("subject", "The Defias Brotherhood"),
    events = {
        CHAT_MSG_SYSTEM = function(msg)
            local name = Match("ERR_COMPLETED_TRANSMOG_SET_S", msg)
            if name then return S.Labeled(G("COMPLETE", "Complete"), S.Subject(name)) end
            name = Match("ERR_QUEST_ACCEPTED_S", msg)
            if name then return S.Labeled(G("CALENDAR_STATUS_ACCEPTED", "Accepted"), S.Subject(name)) end
            for _, key in ipairs(NOT_COMPLETIONS) do
                if Match(key, msg) then return end
            end
            name = Match("ERR_QUEST_COMPLETE_S", msg)
            if name then return S.Labeled(G("COMPLETE", "Complete"), S.Subject(name)) end
        end,
    },
})

--------------------------------------------------------------------------------
-- Achievements. The event text still has "%s" where Blizzard puts the player link afterwards; it stays.
--------------------------------------------------------------------------------
local lastAchievement = setmetatable({}, { __mode = "k" }) -- [chat window] = last line, to drop the guild copy

local function Achievement(msg, ctx)
    local who, what = Match("ACHIEVEMENT_BROADCAST", msg)
    if not who then return end
    ctx.perFrame = true
    if ctx.frame and lastAchievement[ctx.frame] == msg then return S.HIDE end
    if ctx.frame then lastAchievement[ctx.frame] = msg end
    what = S.Subject(what):gsub("%%", "%%%%")
    if who ~= "%s" then who = S.Bare(who):gsub("%%", "%%%%") end
    return S.Note(who, what)
end

S.AddFilter({
    key = "achievements", section = "progress", title = "Achievements",
    desc = "One short line, guild copies only once.",
    before = C("ffff00", "|cffc69b6d[Brakka]|r has earned the achievement |cffffff00[Level 20]|r!"),
    after = Paint("off", "!") .. "|cffc69b6dBrakka|r" .. Paint("dim", ":") .. " |cffffff00Level 20|r",
    events = { CHAT_MSG_ACHIEVEMENT = Achievement, CHAT_MSG_GUILD_ACHIEVEMENT = Achievement },
})

--------------------------------------------------------------------------------
-- Learning (spells): new and unlearned spell lines are hidden, then listed in one line once the burst goes quiet.
--------------------------------------------------------------------------------
local SPELL_LINES = {
    { "ERR_LEARN_ABILITY_S", "learned" }, { "ERR_LEARN_PASSIVE_S", "learned" }, { "ERR_LEARN_SPELL_S", "learned" },
    { "ERR_SPELL_UNLEARNED_S", "unlearned" },
}
local QUIET = 1
-- One burst: each distinct line once, however many windows it reached (the direct path runs per window).
local burst = { seen = {}, learned = {}, unlearned = {}, gen = 0, talent = false, trainer = false }

-- "Sinister Strike (Rank 3)" -> "Sinister Strike 3"; Rank 1 is just the name; with keep = false no rank at all.
-- Works inside a spell link too.
local function Ranked(name, keep)
    local rank = G("RANK", "Rank"):gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    return (name:gsub("%s*%(" .. rank .. " (%d+)%)", function(n) return (keep and n ~= "1") and " " .. n or "" end))
end

-- A talent or spec swap re-learns spells at whatever rank: there the rank is noise. A swap is told apart by the
-- talent events around the burst (before or after it: their order against the spell lines isn't known), a trainer
-- visit by the trainer window. The trainer wins: ranks are what you bought there.
local TALENT_EVENTS = {
    "TRAIT_CONFIG_UPDATED", "SELECTED_LOADOUT_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
    "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "PLAYER_TALENT_UPDATE",
}
local TALENT_NEAR = 3
local lastTalent = -math.huge

local talentWatch = CreateFrame("Frame")
for _, event in ipairs(TALENT_EVENTS) do pcall(talentWatch.RegisterEvent, talentWatch, event) end
talentWatch:SetScript("OnEvent", function()
    lastTalent = GetTime()
    if #burst.learned + #burst.unlearned > 0 then burst.talent = true end
end)

-- "+ Spells: Sinister Strike 3, Gouge, Evasion"
local function SpellLine(sign, names, keep)
    local list = {}
    for i, name in ipairs(names) do list[i] = S.Subject(Ranked(name, keep)) end
    return Paint("dim", sign) .. " " .. Paint("white", G("SPELLS", "Spells") .. ":") .. " "
        .. table.concat(list, Paint("dim", ", "))
end

local function SpellSummary(gen)
    if gen ~= burst.gen then return end
    local learned, unlearned = burst.learned, burst.unlearned
    local keep = burst.trainer or not burst.talent
    burst.seen, burst.learned, burst.unlearned, burst.talent, burst.trainer = {}, {}, {}, false, false
    if not S.IsOn("spells") then return end
    if #unlearned > 0 then S.Print("SYSTEM", SpellLine("-", unlearned, keep)) end
    if #learned > 0 then S.Print("SYSTEM", SpellLine("+", learned, keep)) end
end

local function Spell(msg)
    for _, line in ipairs(SPELL_LINES) do
        local name = Match(line[1], msg)
        if name then
            if S.open[S.NPC.trainer] then burst.trainer = true end
            if GetTime() - lastTalent <= TALENT_NEAR then burst.talent = true end
            if not burst.seen[msg] then
                burst.seen[msg] = true
                local list = burst[line[2]]
                list[#list + 1] = name
            end
            burst.gen = burst.gen + 1
            local gen = burst.gen
            C_Timer.After(QUIET, function() SpellSummary(gen) end)
            return S.HIDE
        end
    end
end

S.AddFilter({
    key = "spells", section = "progress", title = "Learning (spells)",
    desc = "New and unlearned spells listed in one line once the burst ends. Rank 1 is just the name.",
    before = C("ffff00", "You have learned a new spell: Sinister Strike (Rank 3)."),
    after = Paint("dim", "+") .. " " .. Paint("white", "Spells:") .. " " .. Paint("subject", "Sinister Strike 3")
        .. Paint("dim", ", ") .. Paint("subject", "Gouge"),
    events = { CHAT_MSG_SYSTEM = Spell },
    direct = Spell,
})

--------------------------------------------------------------------------------
-- Learning (crafting)
--------------------------------------------------------------------------------
local function Recipe(msg)
    local craft = Match("ERR_LEARN_RECIPE_S", msg)
    if craft then return S.Labeled(G("TRADE_SKILLS_LEARNED_TAB", "Learned"), S.Subject(craft)) end
end

S.AddFilter({
    key = "tradeskills", section = "progress", title = "Learning (crafting)",
    desc = "Skill-ups and new recipes.",
    before = C("5555ff", "Your skill in Cooking has increased to 125."),
    after = Paint("dim", "+") .. " |cff5555ffCooking|r " .. Paint("off", "(125)"),
    events = {
        CHAT_MSG_SKILL = function(msg)
            local caps = { Match("SKILL_RANK_UP", msg) }
            if caps[1] then
                local n, rest = S.Split(unpack(caps))
                if n and rest[1] then return S.Paint("dim", "+") .. " " .. rest[1] .. " " .. Paint("off", "(" .. n .. ")") end
            end
        end,
        CHAT_MSG_SYSTEM = Recipe,
    },
    direct = Recipe,
})
