-- Scrubline's small widget kit, Ledger style (same family as Snackrun's and Tallymark's). Aqua only marks focus and
-- the current choice.
--   W.Button(parent, text, o)              o: width, height, style ("default" | "ghost"), onClick, tip
--   W.Switch(parent)                       bone pill switch; :SetOn(bool)
--   W.Segmented(parent, options, get, set) pill group; options { {key, text} }; re-measures on show / :Refresh()
--   W.Scroll(parent)                       scroll frame; .content is the child to fill, :SetContentHeight(h)
--   W.Brand(frame, w, h, logoX, size, ver) ruled-paper brand block: double margin, hairlines, ghost logo, logo, word
local _, S = ...
local T = S.Theme
local C = T.C

local W = {}
S.W = W

function W.Tip(owner, text, anchor)
    if not text then return end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_TOP")
    GameTooltip:SetText(text, 1, 1, 1, 1, true)
    GameTooltip:Show()
end

local function HideTip() GameTooltip:Hide() end

--------------------------------------------------------------------------------
-- Buttons
--------------------------------------------------------------------------------
function W.Button(parent, text, o)
    o = o or {}
    local ghost = o.style == "ghost"
    local rest = ghost and C.quiet or C.text
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(o.height or 30)
    b.label = T.Text(b, ghost and "semibold" or "bold", 12.5, rest)
    b.label:SetText(text or "")
    b.label:SetPoint("CENTER")
    local function Fit()
        if not o.width then b:SetWidth(math.ceil(b.label:GetStringWidth() + 26)) end
    end
    if o.width then b:SetWidth(o.width) end
    Fit()
    b:HookScript("OnShow", function() Fit(); C_Timer.After(0, Fit) end)
    local box, wash
    if ghost then
        box = T.Box(b, 6, C.window, C.border)
        wash = T.Round(b, 5, C.hover, "BORDER")
        wash:SetShown(false)
    else
        box = T.Box(b, 6, C.control, C.border)
    end
    function b:SetText(t) self.label:SetText(t or ""); Fit() end
    b:SetScript("OnEnter", function(self)
        if wash then wash:SetShown(true) else box:SetFill(C.controlHover) end
        box:SetBorder(C.borderHover)
        self.label:SetTextColor(T.RGBA(C.text))
        W.Tip(self, o.tip)
    end)
    b:SetScript("OnLeave", function(self)
        if wash then wash:SetShown(false) else box:SetFill(C.control) end
        box:SetBorder(C.border)
        self.label:SetTextColor(T.RGBA(rest))
        HideTip()
    end)
    b:SetScript("OnClick", function(self, button) if o.onClick then o.onClick(self, button) end end)
    return b
end

--------------------------------------------------------------------------------
-- Switch: bone when on, dark track with a dim knob when off.
--------------------------------------------------------------------------------
function W.Switch(parent)
    local sw = CreateFrame("Frame", nil, parent)
    sw:SetSize(34, 18)
    sw.track = T.Round(sw, 9, C.toggleOff, "ARTWORK")
    sw.knob = sw:CreateTexture(nil, "OVERLAY")
    sw.knob:SetTexture(T.CIRCLE, nil, nil, "TRILINEAR")
    sw.knob:SetSize(12, 12)
    function sw:SetOn(on)
        self.knob:ClearAllPoints()
        self.knob:SetPoint("LEFT", self, "LEFT", on and 19 or 3, 0)
        self.track:SetColor(T.RGBA(on and C.bone or C.toggleOff))
        self.knob:SetVertexColor(T.RGBA(on and C.window or C.dim))
    end
    sw:SetOn(false)
    return sw
end

--------------------------------------------------------------------------------
-- Segmented pills
--------------------------------------------------------------------------------
function W.Segmented(parent, options, get, set)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(30)
    T.Box(f, 7, C.field, C.border)
    f.buttons = {}
    for i, opt in ipairs(options) do
        local b = CreateFrame("Button", nil, f)
        b.key = opt[1]
        b.edge = T.Box(b, 5, C.accentSoft, C.accentLine, "BACKGROUND", 2)
        b.text = T.Text(b, "semibold", 12, C.quiet)
        b.text:SetPoint("CENTER")
        b.text:SetText(opt[2])
        b:SetScript("OnClick", function(self) set(self.key); f:Refresh() end)
        b:SetScript("OnEnter", function(self) if self.key ~= get() then self.text:SetTextColor(T.RGBA(C.text)) end end)
        b:SetScript("OnLeave", function(self) if self.key ~= get() then self.text:SetTextColor(T.RGBA(C.quiet)) end end)
        f.buttons[i] = b
    end
    -- Pills are sized from their labels, but Manrope isn't loaded the first time a label is measured (the width
    -- comes back near 0), so measure again on show, on every refresh and one frame later, like W.Button does.
    local function Layout()
        local x = 3
        for _, b in ipairs(f.buttons) do
            b:SetSize(math.max(math.ceil(b.text:GetStringWidth()) + 24, 44), 24)
            b:ClearAllPoints()
            b:SetPoint("LEFT", f, "LEFT", x, 0)
            x = x + b:GetWidth() + 2
        end
        f:SetWidth(x + 1)
    end
    Layout()
    f:HookScript("OnShow", function() Layout(); C_Timer.After(0, Layout) end)
    function f:Refresh()
        Layout()
        C_Timer.After(0, Layout)
        local cur = get()
        for _, b in ipairs(self.buttons) do
            local on = b.key == cur
            b.edge:SetShown(on)
            b.text:SetTextColor(T.RGBA(on and C.text or C.quiet))
        end
    end
    f:Refresh()
    return f
end

--------------------------------------------------------------------------------
-- Scroll area with a thin thumb. The wheel moves 120 pixels a notch.
--------------------------------------------------------------------------------
function W.Scroll(parent)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(1, 1)
    sf:SetScrollChild(content)
    sf.content = content
    local bar = CreateFrame("Frame", nil, sf)
    bar:SetPoint("TOPRIGHT", -3, -3)
    bar:SetPoint("BOTTOMRIGHT", -3, 3)
    bar:SetWidth(4)
    local thumbFrame = CreateFrame("Frame", nil, bar)
    thumbFrame:SetWidth(4)
    local shape = T.Round(thumbFrame, 2, C.track, "OVERLAY")
    sf.contentHeight = 0
    local function Layout()
        local h, view = sf.contentHeight, sf:GetHeight()
        content:SetWidth(sf:GetWidth())
        local range = math.max(0, h - view)
        if sf:GetVerticalScroll() > range then sf:SetVerticalScroll(range) end
        local show = range > 0 and view > 0
        shape:SetShown(show)
        thumbFrame:SetShown(show)
        if show then
            local th = math.max(24, view * view / h)
            local pos = (view - 6 - th) * (sf:GetVerticalScroll() / range)
            thumbFrame:SetHeight(th)
            thumbFrame:ClearAllPoints()
            thumbFrame:SetPoint("TOP", bar, "TOP", 0, -pos)
        end
    end
    function sf:SetContentHeight(h)
        self.contentHeight = h
        content:SetHeight(math.max(h, 1))
        Layout()
    end
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local range = math.max(0, self.contentHeight - self:GetHeight())
        self:SetVerticalScroll(math.min(range, math.max(0, self:GetVerticalScroll() - delta * 120)))
        Layout()
    end)
    sf:SetScript("OnSizeChanged", Layout)
    return sf
end

--------------------------------------------------------------------------------
-- Brand block: double aqua margin, hairlines from 30% across, the ghost logo in the corner, logo + word.
--------------------------------------------------------------------------------
function W.Brand(frame, width, h, logoX, wordSize, version)
    for _, x in ipairs({ 12, 14 }) do
        local t = frame:CreateTexture(nil, "BORDER")
        t:SetColorTexture(T.RGBA(C.accent, 0.30))
        t:SetWidth(T.Px(frame))
        t:SetPoint("TOPLEFT", x, 0)
        t:SetPoint("BOTTOMLEFT", x, 0)
    end
    for _, y in ipairs({ 20, 41, 62, 83 }) do
        local t = frame:CreateTexture(nil, "BORDER")
        t:SetHeight(T.Px(frame))
        t:SetColorTexture(1, 1, 1, 1)
        t:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.035))
        t:SetPoint("TOPLEFT", frame, "TOPLEFT", width * 0.3, -y)
        t:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -y)
    end
    local ghost = frame:CreateTexture(nil, "BORDER")
    ghost:SetTexture(T.LOGO_BIG, nil, nil, "TRILINEAR")
    ghost:SetSize(h * 1.1, h * 1.1)
    ghost:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 18, 14)
    ghost:SetVertexColor(T.RGBA(C.accent, 0.07))
    local logo = frame:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(T.LOGO, nil, nil, "TRILINEAR")
    logo:SetSize(26, 26)
    logo:SetPoint("LEFT", frame, "LEFT", logoX, 0)
    logo:SetVertexColor(T.RGBA(C.accent))
    local word = T.Text(frame, "heavy", wordSize or 18, C.text)
    word:SetPoint("LEFT", logo, "RIGHT", 10, 0)
    word:SetText("Scrubline")
    local ver = T.Text(frame, "mono", 10, C.dim)
    ver:SetPoint("BOTTOMLEFT", word, "BOTTOMRIGHT", 8, 2)
    ver:SetText(version or "")
    return logo, word
end
