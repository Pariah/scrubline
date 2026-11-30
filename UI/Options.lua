-- The options window (approved mockup, _dev/mockup.html): sidebar with brand and nav, ruled header, page body,
-- footer. Pages: Filters (one row per filter: name, what it does, a before / after sample in chat colours, its switch;
-- Honor has As is / Shorten / Hide) and About. Everything applies as you click. S.OpenOptions(page); /scrub too.
local _, S = ...
local T, W = S.Theme, S.W
local C = T.C

local WIN_W, WIN_H, SIDE_W, HEAD_H, FOOT_H = 1120, 640, 210, 96, 52
local PAD_L, PAD_R = 32, 34
-- ROW_H is the least a filter row gets: rows grow to fit their description (Filters.Layout).
local ROW_H, LABEL_W, CTRL_PAD, ROW_TOP, ROW_BOTTOM = 64, 260, 18, 14, 12

local O -- the window

local PAGES = {
    { key = "filters", name = "Filters", icon = "Filters" },
    { key = "about", name = "About", icon = "About" },
}
local SECTIONS = {
    { key = "loot", title = "Loot & money" },
    { key = "progress", title = "Progress" },
    { key = "chat", title = "Chat" },
    { key = "quiet", title = "Quiet" },
}

-- A button that asks twice: the first click arms it ("Sure?"), the second within 4 seconds acts.
local function Confirm(button, label, armed, fn)
    button:SetScript("OnClick", function(self)
        if self.armed then
            self.armed = nil
            self:SetText(label)
            fn()
        else
            self.armed = true
            self:SetText(armed)
            C_Timer.After(4, function() if self.armed then self.armed = nil; self:SetText(label) end end)
        end
    end)
end

-- Numbered section heading: "01  LOOT & MONEY ----------". Returns the next y and the number (which anchors the rest,
-- so moving it moves the heading).
local function Heading(parent, y, n, text)
    local num = T.Text(parent, "mono", 11, C.dim)
    num:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD_L, y)
    num:SetText(("%02d"):format(n))
    local fs = T.Text(parent, "caps", 11, C.quiet)
    fs:SetPoint("LEFT", num, "RIGHT", 10, 0)
    fs:SetText(text:upper())
    local rule = parent:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(T.RGBA(C.line))
    rule:SetHeight(T.Px(parent))
    rule:SetPoint("LEFT", fs, "RIGHT", 10, 0)
    rule:SetPoint("RIGHT", parent, "RIGHT", -PAD_R, 0)
    return y - 26, num
end

-- A card: rounded box that rows stack into.
local function Card(parent, y, width, height)
    local card = CreateFrame("Frame", nil, parent)
    card:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD_L, y)
    card:SetSize(width, height)
    T.Box(card, 8, C.card, C.cardBorder)
    return card
end

--------------------------------------------------------------------------------
-- Filters page
--------------------------------------------------------------------------------
local Filters = {}

-- The before / after sample: two lines in the game's chat font, "was" and "now" in small mono. A hidden result shows
-- a quiet "hidden" on the "now" line.
local function Sample(row)
    local box = CreateFrame("Frame", nil, row)
    box:SetHeight(44)
    T.Box(box, 6, C.sample, C.sampleBorder)
    local function Line(tag, y)
        local k = T.Text(box, "mono", 9, C.disabled)
        k:SetPoint("TOPLEFT", 10, y)
        k:SetText(tag)
        local fs = box:CreateFontString(nil, "OVERLAY")
        fs:SetFont(T.CHAT_FONT, 13, "")
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetWordWrap(false)
        fs:SetJustifyH("LEFT")
        fs:SetPoint("LEFT", k, "LEFT", 34, 0)
        fs:SetPoint("RIGHT", box, "RIGHT", -10, 0)
        return fs, k
    end
    box.was = Line("WAS", -9)
    local nowTag
    box.now, nowTag = Line("NOW", -26)
    box.gone = T.Text(box, "medium", 11.5, C.dim)
    box.gone:SetPoint("LEFT", nowTag, "LEFT", 34, 0)
    box.gone:SetText("hidden")
    box.gone:Hide()
    function box:Set(before, after)
        self.was:SetText(before)
        local hidden = after == "hidden"
        self.now:SetText(hidden and "" or after)
        self.gone:SetShown(hidden)
    end
    function box:SetDim(dim)
        self.now:SetAlpha(dim and 0.35 or 1)
        self.gone:SetAlpha(dim and 0.35 or 1)
    end
    return box
end

local function Row(card, i, def, width)
    local row = CreateFrame("Button", nil, card)
    row:SetSize(width, ROW_H)
    if i > 1 then
        local t = row:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(T.RGBA(C.rowLine))
        t:SetHeight(T.Px(row))
        t:SetPoint("TOPLEFT", 1, 0)
        t:SetPoint("TOPRIGHT", -1, 0)
    end
    row.def = def
    row.label = T.Text(row, "semibold", 13, C.label)
    row.label:SetPoint("TOPLEFT", CTRL_PAD, -ROW_TOP)
    row.label:SetText(def.title)
    row.desc = T.Text(row, "medium", 11.5, C.dim)
    row.desc:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -4)
    row.desc:SetWidth(LABEL_W)
    row.desc:SetWordWrap(true)
    row.desc:SetSpacing(2)
    row.desc:SetText(def.desc)
    row.sample = Sample(row)
    row.sample:SetPoint("LEFT", row, "LEFT", CTRL_PAD + LABEL_W + 20, 0)
    if def.modes then
        row.seg = W.Segmented(row, { { "asis", "As is" }, { "shorten", "Shorten" }, { "hide", "Hide" } },
            function() return S.db.honor end, function(v) S.SetHonor(v) end)
        row.seg:SetPoint("RIGHT", -CTRL_PAD, 0)
        row.sample:SetPoint("RIGHT", row.seg, "LEFT", -20, 0)
    else
        row.switch = W.Switch(row)
        row.switch:SetPoint("RIGHT", -CTRL_PAD, 0)
        row.sample:SetPoint("RIGHT", row.switch, "LEFT", -20, 0)
        row:SetScript("OnClick", function(self)
            if self.blocked then return end
            S.SetOn(self.def.key, not S.IsOn(self.def.key))
        end)
    end
    row:SetScript("OnEnter", function(self)
        self.label:SetTextColor(T.RGBA(C.text))
        if self.blocked then
            W.Tip(self, "EllesmereUI Chat hides Blizzard's chat text and shows its own copy of each line, taken before "
                .. "Scrubline could change it. Editing the hidden line would not show and could shift where links "
                .. "click, so Scrubline leaves these lines alone while EllesmereUI Chat is loaded.")
        end
    end)
    row:SetScript("OnLeave", function(self)
        self.label:SetTextColor(T.RGBA(C.label))
        GameTooltip:Hide()
    end)
    function row:Refresh()
        local d = self.def
        if self.seg then
            self.seg:Refresh()
            self.sample:Set(d.before, d.after[S.db.honor] or "")
            self.sample:SetDim(false)
        else
            -- Filters that only work after the line is built can't reach EllesmereUI Chat's display (Engine.lua).
            self.blocked = d.foreignNote ~= nil and S.ForeignChat()
            local on = S.IsOn(d.key) and not self.blocked
            self.switch:SetShown(not self.blocked)
            self.switch:SetOn(on)
            self.desc:SetText(self.blocked and d.foreignNote or d.desc)
            self.desc:SetTextColor(T.RGBA(self.blocked and C.low or C.dim))
            self.sample:Set(d.before, d.after)
            self.sample:SetDim(not on)
        end
    end
    -- Tall enough for the label and the wrapped description (the EllesmereUI note can be longer than the text).
    function row:Measure()
        local h = ROW_TOP + self.label:GetStringHeight() + 4 + self.desc:GetStringHeight() + ROW_BOTTOM
        return math.max(ROW_H, math.ceil(h))
    end
    return row
end

function Filters.Build(page)
    local scroll = W.Scroll(page)
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT")
    local body = scroll.content
    local width = WIN_W - SIDE_W - 2 - PAD_L - PAD_R
    body:SetWidth(WIN_W - SIDE_W - 2)
    page.rows, page.sections = {}, {}
    for n, sec in ipairs(SECTIONS) do
        local defs = {}
        for _, def in ipairs(S.filterList) do
            if def.section == sec.key then defs[#defs + 1] = def end
        end
        if #defs > 0 then
            local _, num = Heading(body, 0, n, sec.title)
            local block = { num = num, card = Card(body, 0, width, #defs * ROW_H), rows = {} }
            for i, def in ipairs(defs) do
                local row = Row(block.card, i, def, width)
                block.rows[i] = row
                page.rows[#page.rows + 1] = row
            end
            page.sections[#page.sections + 1] = block
        end
    end
    page.scroll = scroll
    page.body = body
end

-- Stack headings, cards and rows from the rows' measured heights. Text sizes are only right once the fonts have
-- loaded, so this runs on every refresh and again a frame later.
function Filters.Layout(page)
    local body = page.body
    local y = -22
    for _, block in ipairs(page.sections) do
        block.num:ClearAllPoints()
        block.num:SetPoint("TOPLEFT", body, "TOPLEFT", PAD_L, y)
        y = y - 26
        block.card:ClearAllPoints()
        block.card:SetPoint("TOPLEFT", body, "TOPLEFT", PAD_L, y)
        local top = 0
        for _, row in ipairs(block.rows) do
            local h = row:Measure()
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", block.card, "TOPLEFT", 0, -top)
            row:SetHeight(h)
            top = top + h
        end
        block.card:SetHeight(top)
        y = y - top - 26
    end
    page.scroll:SetContentHeight(-y)
end

function Filters.Refresh(page)
    for _, row in ipairs(page.rows) do row:Refresh() end
    Filters.Layout(page)
    C_Timer.After(0, function() Filters.Layout(page) end)
end

function Filters.Count()
    local on = 0
    for _, def in ipairs(S.filterList) do if S.IsOn(def.key) then on = on + 1 end end
    return on, #S.filterList
end

--------------------------------------------------------------------------------
-- About page
--------------------------------------------------------------------------------
local About = {}

function About.Build(page)
    local width = WIN_W - SIDE_W - 2 - PAD_L - PAD_R
    local L = T.Code(C.label)
    local y = Heading(page, -22, 1, "What it does")
    local fs = T.Text(page, "medium", 13, C.quiet)
    fs:SetPoint("TOPLEFT", PAD_L, y)
    fs:SetWidth(math.min(width, 620))
    fs:SetWordWrap(true)
    fs:SetSpacing(4)
    fs:SetText("Scrubline rewrites the game's own system lines (loot, money, experience, reputation, quests, skills, "
        .. "status) into short ones, drops the brackets from player names and abbreviates group channel tags. "
        .. L .. "What players type is never changed|r, apart from the channel tag and name brackets.")
    y = y - math.max(math.ceil(fs:GetStringHeight()), 40) - 26

    local function Table(entries, mono)
        local card = Card(page, y, width, #entries * 44)
        for i, e in ipairs(entries) do
            local k = T.Text(card, mono and "mono" or "semibold", mono and 12 or 13, C.text)
            k:SetPoint("TOPLEFT", CTRL_PAD, -(i - 1) * 44 - 15)
            k:SetText(e[1])
            local v = T.Text(card, "medium", 13, C.quiet)
            v:SetPoint("TOPLEFT", CTRL_PAD + 150, -(i - 1) * 44 - 15)
            v:SetText(e[2])
            if i > 1 then
                local t = card:CreateTexture(nil, "ARTWORK")
                t:SetColorTexture(T.RGBA(C.rowLine))
                t:SetHeight(T.Px(card))
                t:SetPoint("TOPLEFT", 1, -(i - 1) * 44)
                t:SetPoint("TOPRIGHT", -1, -(i - 1) * 44)
            end
        end
        y = y - #entries * 44 - 26
    end

    y = Heading(page, y, 2, "Commands")
    Table({ { "/scrub", "Opens this window." }, { "/scrubline", "Same thing." } }, true)
    y = Heading(page, y, 3, "Good to know")
    Table({
        { "Boss fights", "While chat is locked down in an encounter, lines pass through untouched." },
        { "Questie", "Lines with Questie links are left exactly as they are." },
        { "Chat Cleaner", "Don't run both: they rewrite the same lines." },
        { "EllesmereUI Chat", "Channel tags and names are left to it; every other filter works." },
    })
end
function About.Refresh() end

local BUILDERS = { filters = Filters, about = About }
local HEADS = {
    filters = { "Filters", "What Scrubline shortens or hides in your chat windows." },
    about = { "About", "Shorter, tidier system lines in chat." },
}

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------
local function Build()
    O = CreateFrame("Frame", "ScrublineOptions", UIParent)
    O:SetSize(WIN_W, WIN_H)
    O:SetPoint("CENTER")
    O:SetFrameStrata("DIALOG")
    O:SetToplevel(true)
    O:SetClampedToScreen(true)
    O:EnableMouse(true)
    O:SetMovable(true)
    O:RegisterForDrag("LeftButton")
    O:SetScript("OnDragStart", O.StartMoving)
    O:SetScript("OnDragStop", O.StopMovingOrSizing)
    tinsert(UISpecialFrames, "ScrublineOptions")
    T.Box(O, 10, C.window, C.border)
    -- Shrink to fit small screens.
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    if sw > 0 and sh > 0 then O:SetScale(math.min(1, (sw - 40) / WIN_W, (sh - 40) / WIN_H)) end

    -- Sidebar
    local side = CreateFrame("Frame", nil, O)
    side:SetPoint("TOPLEFT", 1, -1)
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(SIDE_W)
    T.Fill(side, C.sidebar)
    T.Line(side, "RIGHT", C.line)
    local brand = CreateFrame("Frame", nil, side)
    brand:SetPoint("TOPLEFT")
    brand:SetPoint("TOPRIGHT")
    brand:SetHeight(HEAD_H)
    brand:SetClipsChildren(true)
    T.Line(brand, "BOTTOM", C.line)
    W.Brand(brand, SIDE_W, HEAD_H, 26, 18, S.version and ("v" .. S.version) or nil)
    local group = T.Text(side, "caps", 9.5, C.dim)
    group:SetPoint("TOPLEFT", 24, -(HEAD_H + 22))
    group:SetText("SCRUBLINE")
    O.nav = {}
    for i, pg in ipairs(PAGES) do
        local b = CreateFrame("Button", nil, side)
        b:SetSize(SIDE_W - 24, 34)
        b:SetPoint("TOPLEFT", 12, -(HEAD_H + 40 + (i - 1) * 36))
        b.bg = T.Round(b, 6, C.accentSoft)
        b.hover = T.Round(b, 6, C.hover, "BACKGROUND", 2)
        b.hover:SetShown(false)
        b.icon = T.Icon(b, pg.icon, 16, C.dim)
        b.icon:SetPoint("LEFT", 12, 0)
        b.text = T.Text(b, "semibold", 13, C.quiet)
        b.text:SetPoint("LEFT", b.icon, "RIGHT", 12, 0)
        b.text:SetText(pg.name)
        if pg.key == "filters" then
            b.count = T.Text(b, "mono", 10.5, C.dim)
            b.count:SetPoint("RIGHT", -12, 0)
            b.count:SetJustifyH("RIGHT")
        end
        b.key = pg.key
        b:SetScript("OnClick", function() O:Open(pg.key) end)
        b:SetScript("OnEnter", function(self) if O.page ~= self.key then self.hover:SetShown(true) end end)
        b:SetScript("OnLeave", function(self) self.hover:SetShown(false) end)
        O.nav[i] = b
    end
    local sfoot = CreateFrame("Frame", nil, side)
    sfoot:SetPoint("BOTTOMLEFT")
    sfoot:SetPoint("BOTTOMRIGHT")
    sfoot:SetHeight(FOOT_H)
    T.Line(sfoot, "TOP", C.line)
    local v = T.Text(sfoot, "mono", 11, C.dim)
    v:SetPoint("LEFT", 18, 0)
    v:SetText(S.version and ("v" .. S.version) or "")
    local slash = T.Text(sfoot, "mono", 11, C.dim)
    slash:SetPoint("RIGHT", -18, 0)
    slash:SetText("/scrub")

    -- Header: ruled paper with a double aqua margin
    local head = CreateFrame("Frame", nil, O)
    head:SetPoint("TOPLEFT", side, "TOPRIGHT", 0, 0)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(HEAD_H)
    head:SetClipsChildren(true)
    T.Fill(head, C.header)
    T.Line(head, "BOTTOM", C.line)
    for _, x in ipairs({ 14, 16 }) do
        local t = head:CreateTexture(nil, "BORDER")
        t:SetColorTexture(T.RGBA(C.accent, 0.30))
        t:SetWidth(T.Px(head))
        t:SetPoint("TOPLEFT", x, 0)
        t:SetPoint("BOTTOMLEFT", x, 0)
    end
    for _, y in ipairs({ 21, 43, 65, 87 }) do
        local t = head:CreateTexture(nil, "BORDER")
        t:SetColorTexture(1, 1, 1, 0.035)
        t:SetHeight(T.Px(head))
        t:SetPoint("TOPLEFT", 30, -y)
        t:SetPoint("TOPRIGHT", 0, -y)
    end
    O.eyebrow = T.Text(head, "mono", 10.5, C.dim)
    O.eyebrow:SetPoint("TOPLEFT", 34, -18)
    O.title = T.Text(head, "heavy", 22, C.text)
    O.title:SetPoint("TOPLEFT", O.eyebrow, "BOTTOMLEFT", 0, -6)
    O.subtitle = T.Text(head, "medium", 12.5, C.quiet)
    O.subtitle:SetPoint("TOPLEFT", O.title, "BOTTOMLEFT", 0, -5)
    local close = CreateFrame("Button", nil, head)
    close:SetSize(26, 26)
    close:SetPoint("TOPRIGHT", -12, -10)
    close.icon = T.Icon(close, "Close", 16, C.quiet)
    close.icon:SetPoint("CENTER")
    close:SetScript("OnClick", function() O:Hide() end)
    close:SetScript("OnEnter", function(self) self.icon:SetVertexColor(T.RGBA(C.accent)) end)
    close:SetScript("OnLeave", function(self) self.icon:SetVertexColor(T.RGBA(C.quiet)) end)

    -- Footer
    local foot = CreateFrame("Frame", nil, O)
    foot:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 0, 0)
    foot:SetPoint("BOTTOMRIGHT", -1, 1)
    foot:SetHeight(FOOT_H)
    T.Fill(foot, C.header)
    T.Line(foot, "TOP", C.line)
    O.hint = T.Text(foot, "medium", 12, C.dim)
    O.hint:SetPoint("LEFT", 28, 0)
    O.resetPage = W.Button(foot, "Reset page", { style = "ghost", height = 28,
        tip = "Every filter back on, Honor back to Hide." })
    O.resetPage:SetPoint("RIGHT", -28, 0)
    Confirm(O.resetPage, "Reset page", "Sure? Reset", S.ResetSettings)

    -- Pages
    O.pages = {}
    for _, pg in ipairs(PAGES) do
        local f = CreateFrame("Frame", nil, O)
        f:SetPoint("TOPLEFT", head, "BOTTOMLEFT")
        f:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT")
        f:SetClipsChildren(true)
        f:Hide()
        f:SetSize(WIN_W - SIDE_W - 2, WIN_H - HEAD_H - FOOT_H - 2)
        BUILDERS[pg.key].Build(f)
        O.pages[pg.key] = f
    end

    function O:Rebuild()
        if not self:IsShown() then return end
        local key = self.page
        local idx
        for i, pg in ipairs(PAGES) do
            local on = pg.key == key
            if on then idx = i end
            local b = self.nav[i]
            b.bg:SetShown(on)
            b.text:SetTextColor(T.RGBA(on and C.text or C.quiet))
            b.icon:SetVertexColor(T.RGBA(on and C.accent or C.dim))
            if b.count then b.count:SetText(("%d / %d"):format(Filters.Count())) end
            self.pages[pg.key]:SetShown(on)
        end
        local h = HEADS[key]
        self.eyebrow:SetText(("%s%02d|r · Settings"):format(T.Code(C.accent), idx))
        self.title:SetText(h[1])
        self.subtitle:SetText(h[2])
        self.hint:SetText(key == "filters" and "Changes apply at once." or "Scrubline · MIT")
        self.resetPage:SetShown(key == "filters")
        BUILDERS[key].Refresh(self.pages[key])
    end

    function O:Open(key)
        self.page = BUILDERS[key] and key or "filters"
        self:Rebuild()
    end

    O:SetScript("OnShow", function(self) self:Rebuild() end)
    S.Listen("settings", function() if O:IsShown() then O:Rebuild() end end)
    O:Hide()
    S.optionsWindow = O
end

function S.OpenOptions(page)
    if not O then Build() end
    O.page = page and BUILDERS[page] and page or O.page or "filters"
    O:Show()
    O:Raise()
    O:Rebuild()
end
