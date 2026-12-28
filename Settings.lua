-- MageButler - Copyright (c) 2026 Padre Pidisc. All rights reserved. See LICENSE.txt.
-- MageButler: settings window and first-run greeting (built on first use).

local _, MB = ...
local Settings = MB:NewModule("Settings")
local Style = MB.Style
local Theme

-- The window keeps its size; a page longer than it scrolls.
local WIDTH, HEIGHT = 760, 560
local TITLE = 44                -- height of the title bar
local RAIL = 164                -- width of the menu on the left
local PAGE_X, PAGE_WIDTH = 184, 552
local GAP = 6                   -- between cards
local CARD = 46                 -- height of a card with a title and one line under it

local SECTIONS = {
    { key = "general", label = "General", about = "The addon itself, being prepared, and this character." },
    { key = "radial", label = "Radial Menu", about = "What is on the menu, how it behaves, and the keys for it. Its shape is under Appearance." },
    { key = "buffwatch", label = "Buff Watch", about = "Who needs Arcane Intellect, and what a right-click on the orb casts." },
    { key = "reagents", label = "Reagents", about = "Bought at a vendor, up to the number you set." },
    { key = "conjuring", label = "Conjuring", about = "How much you want to carry. 20 is a full stack, 0 is not counted." },
    { key = "trading", label = "Trading", about = "Conjured water and food for whoever trades with you." },
    { key = "announce", label = "Announcements", about = "{portal} is the city, {player} is you, {spell} the name of the spell." },
    { key = "appearance", label = "Appearance", about = "Colors, the orb, and how the menu is laid out." },
}

local IGNORED_KEYS = {
    LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true, UNKNOWN = true, PRINTSCREEN = true,
}

local frame
local pages, navButtons = {}, {}
local refreshers = {}
local Refresh            -- defined below; the panel's own redraw
local builders = {}
local capture

-- The parts of the preparation check, and what each one counts. The General
-- page and the greeting both offer them, each in its own order.
local PREP_WHAT = {
    water = "conjured water", food = "conjured food", gem = "a mana gem",
    intellect = "how much of your group carries Arcane Intellect",
    runeT = "Rune of Teleportation", runeP = "Rune of Portals", powder = "Arcane Powder",
}
local PREP = {
    { "water", "Water" }, { "food", "Food" }, { "gem", "Mana Gem" }, { "intellect", "Intellect" },
    { "runeT", "Rune of Teleportation" }, { "runeP", "Rune of Portals" }, { "powder", "Arcane Powder" },
}

local function PrepTip(key)
    return "Count " .. PREP_WHAT[key]
        .. " in the preparation check. Anything you are not high enough to use stays out of it either way."
end

local function Changed(section)
    MB:Fire("SETTINGS_CHANGED", section)
end

--- get/set pair for one field of a settings table (looked up at call time, so
--- it keeps working after the profile is copied or reset).
local function Field(section, getTable, key)
    return function()
        return getTable()[key]
    end, function(value)
        getTable()[key] = value
        Changed(section)
    end
end

--- A field of the menu's arrangement. It is shown on the Appearance page, but
--- the section fired is "radial": Radial:Apply only rebuilds the menu for
--- nil, "all", "general" or "radial", so anything else would change nothing.
local function RadialField(key)
    return Field("radial", function() return MB.db.radial end, key)
end

--- Automatic trade filling, which both the Trading page and the greeting
--- switch on and off. Switching it on gives a trade window that is already
--- open another go, so doing it mid-trade is not a dead click.
local function AutoTradeField()
    return function()
        return MB.db.trade.enabled
    end, function(value)
        MB.db.trade.enabled = value
        if value then MB.Trade:RetryAutomatic() end
        Changed("trade")
    end
end

-------------------------------------------------------------------------------
-- Cards: everything on a page sits on one, in two columns
-------------------------------------------------------------------------------
--- Makes a frame somewhere cards can be put, from `y` down.
local function Grid(page, width, y)
    page.w, page.half = width, (width - GAP) / 2
    page.y, page.column, page.row = y, 0, 0
    return page
end

local function NextRow(page)
    if page.row > 0 then page.y = page.y - page.row - GAP end
    page.column, page.row = 0, 0
end

--- The next card. Without `wide` it takes half the width.
local function Card(page, wide, height, kind)
    if wide and page.column == 1 then NextRow(page) end
    height = height or CARD
    local card = CreateFrame(kind or "Frame", nil, page)
    card:SetSize(wide and page.w or page.half, height)
    card:SetPoint("TOPLEFT", page.column * (page.half + GAP), page.y)
    Style:Paint(card, "card")
    page.row = math.max(page.row, height)
    if wide or page.column == 1 then NextRow(page) else page.column = 1 end
    return card
end

--- A text of the window. `width` cuts a longer one short instead of letting
--- it run under what is beside it.
local function Label(parent, x, y, text, size, colorName, width)
    local label = Theme:Text(parent, size or 12)
    label:SetPoint("TOPLEFT", x, y)
    label:SetJustifyH("LEFT")
    label:SetText(text)
    Style:TintText(label, colorName or "white")
    if width then
        label:SetWidth(width)
        label:SetWordWrap(false)
    end
    return label
end

--- The name of a group of cards.
local function Section(page, text)
    NextRow(page)
    Label(page, 2, page.y - 7, text, 12, "dim", page.w - 4)
    page.y = page.y - 26
end

--- Title and explanation of a card; `right` is what its control needs.
local function Titles(card, title, note, right)
    local width = card:GetWidth() - 20 - right
    if note then
        card.title = Label(card, 10, -8, title, 13, "white", width)
        card.note = Label(card, 10, -25, note, 11, "dim", width)
    else
        card.title = Label(card, 10, 0, title, 13, "white", width)
        card.title:ClearAllPoints()
        card.title:SetPoint("LEFT", 10, 0)
    end
end

local function Refreshes(object, refresh)
    refreshers[#refreshers + 1] = refresh
    object.Refresh = refresh   -- the greeting reuses its own controls' refreshers
    refresh()
    return object
end

--- Dims a card while it has no effect, and says why to whoever points at it.
--- `applies` answers whether it has one at the moment.
local function Depends(card, applies, why)
    local cover = CreateFrame("Frame", nil, card)
    cover:SetAllPoints()
    cover:SetFrameLevel(card:GetFrameLevel() + 10)
    cover:EnableMouse(true)
    Theme:AttachTooltip(cover, "Has no effect right now", why)
    card.notNow = cover
    local function Show()
        local on = applies() and true or false
        card:SetAlpha(on and 1 or 0.4)
        cover:SetShown(not on)
    end
    refreshers[#refreshers + 1] = Show
    Show()
    return card, Show
end

--- A row of a list about one reagent. It turns grey while the Mage's talents
--- spare every reagent a vendor sells.
local function ReagentRow(card, y, height)
    local row = CreateFrame("Frame", nil, card)
    row:SetPoint("TOPLEFT", 0, y)
    row:SetPoint("TOPRIGHT", 0, y)
    row:SetHeight(height)
    local _, show = Depends(row, function() return not MB.Spells:ReagentsWaived() end,
        "Your Reagent Economy talent is active: your spells no longer need reagents from vendors.")
    return row, show
end

--- Turns a CheckButton into something that is on or off. `Mark` shows it.
local function Toggles(button, Mark, get, set)
    button:SetScript("OnClick", function(self)
        local on = self:GetChecked() and true or false
        Mark(on)
        set(on)
    end)
    return Refreshes(button, function()
        local on = get() and true or false
        button:SetChecked(on)
        Mark(on)
    end)
end

--- A card that is one switch: a click anywhere on it moves it.
local function SwitchCard(page, wide, title, note, tooltip, get, set)
    local card = Card(page, wide, nil, "CheckButton")
    Titles(card, title, note, 36)
    Style:Highlight(card, 8, 0.04)
    local track, Mark = Style:Switch(card)
    track:SetPoint("RIGHT", -10, 0)
    Theme:AttachTooltip(card, title, tooltip)
    return Toggles(card, Mark, get, set)
end

--- A switch on its own, for tables.
local function BareSwitch(parent, x, y, title, tooltip, get, set)
    local button = CreateFrame("CheckButton", nil, parent)
    button:SetSize(34, 24)
    button:SetPoint("TOPLEFT", x, y)
    local track, Mark = Style:Switch(button)
    track:SetPoint("CENTER")
    Theme:AttachTooltip(button, title, tooltip)
    return Toggles(button, Mark, get, set)
end

--- A card with choices that are each on or off, as many to a line as fit.
--- choices: { title, tooltip, get, set } for each.
local function ChipCard(page, title, choices)
    local card = Card(page, true, 68)
    Label(card, 10, -8, title, 13, "white", page.w - 20)
    local x, y = 10, -32
    for i = 1, #choices do
        local its = choices[i]
        local chip = CreateFrame("CheckButton", nil, card)
        Style:Paint(chip, "control")
        Style:Highlight(chip, 6, 0.1)
        local text = Theme:Text(chip, 12)
        text:SetPoint("CENTER", 0, -0.5)
        text:SetText(its[1])
        local width = math.ceil(text:GetStringWidth()) + 22
        if x + width > page.w - 10 then x, y = 10, y - 30 end
        chip:SetSize(width, 24)
        chip:SetPoint("TOPLEFT", x, y)
        x = x + width + GAP
        Theme:AttachTooltip(chip, its[1], its[2])
        Toggles(chip, function(on)
            Style:Tint(chip.fill, on and "primary" or "control")
            Style:TintText(text, on and "white" or "dim")
        end, its[3], its[4])
    end
    -- The lines are only known now.
    local height = -y + 24 + 10
    card:SetHeight(height)
    page.y = page.y + 68 - height
    return card
end

local function SliderCard(page, title, tooltip, low, high, step, format, get, set)
    local card = Card(page, false, 52)
    Label(card, 10, -9, title, 13, "white", page.half - 90)
    local shown = Theme:Text(card, 12)
    shown:SetPoint("TOPRIGHT", -10, -9)
    Style:TintText(shown, "accent")

    local slider = CreateFrame("Slider", nil, card)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(page.half - 20, 16)
    slider:SetPoint("BOTTOMLEFT", 10, 6)
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetTexture("Interface\\Buttons\\WHITE8X8")
    track:SetHeight(4)
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    Style:Tint(track, "control")
    slider:SetThumbTexture(MB.MEDIA .. "dot.tga")
    local thumb = slider:GetThumbTexture()
    thumb:SetSize(14, 14)
    Style:Tint(thumb, "white")
    -- What lies left of the knob is filled.
    local fill = slider:CreateTexture(nil, "BORDER")
    fill:SetTexture("Interface\\Buttons\\WHITE8X8")
    fill:SetHeight(4)
    fill:SetPoint("LEFT")
    fill:SetPoint("RIGHT", thumb, "CENTER")
    Style:Tint(fill, "primary")
    slider:SetMinMaxValues(low, high)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)

    local function Snap(value)
        return math.floor(value / step + 0.5) * step
    end
    slider:SetScript("OnValueChanged", function(_, value, userInput)
        value = Snap(value)
        shown:SetText(format(value))
        if userInput and math.abs(value - get()) > step / 100 then
            set(value)
        end
    end)
    Theme:AttachTooltip(slider, title, tooltip)
    Refreshes(slider, function()
        local value = Snap(get())
        slider:SetValue(value)
        shown:SetText(format(value))
    end)
    return card
end

--- The box a number or a message is typed in.
local function EditBox(parent, width, height)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, height)
    Style:Paint(box, "field")
    box:SetFontObject(GameFontHighlightSmall)
    box:SetAutoFocus(false)
    box:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    return box
end

local function NumberBox(parent, width, title, tooltip, low, high, get, set)
    local box = EditBox(parent, width, 24)
    box:SetNumeric(true)
    box:SetMaxLetters(4)
    box:SetJustifyH("CENTER")
    box:SetTextInsets(4, 4, 0, 0)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(get()))
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        local value = tonumber(self:GetText()) or low
        value = math.max(low, math.min(high, math.floor(value)))
        self:SetText(tostring(value))
        if value ~= get() then
            set(value)
        end
    end)
    Theme:AttachTooltip(box, title, tooltip)
    return Refreshes(box, function()
        if not box:HasFocus() then
            box:SetText(tostring(get()))
        end
    end)
end

local function NumberCard(page, title, note, tooltip, low, high, get, set)
    local card = Card(page)
    Titles(card, title, note, 58)
    NumberBox(card, 48, title, tooltip, low, high, get, set):SetPoint("RIGHT", -10, 0)
    return card
end

--- A one-line text. It is saved when the field is left; while it is being
--- typed, `onTyping` hears what is in it so far.
local function TextBox(parent, width, title, tooltip, onTyping, get, set)
    local box = EditBox(parent, width, 26)
    box:SetMaxLetters(200)
    box:SetTextInsets(8, 8, 0, 0)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText(get() or "")
        onTyping(get() or "")
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        local value = self:GetText() or ""
        if value ~= get() then
            set(value)
        end
    end)
    box:SetScript("OnTextChanged", function(self, userInput)
        if userInput then onTyping(self:GetText() or "") end
    end)
    Theme:AttachTooltip(box, title, tooltip)
    return Refreshes(box, function()
        if not box:HasFocus() then
            box:SetText(get() or "")
            box:SetCursorPosition(0)   -- show the start of a long text, not its end
        end
    end)
end

local function PanelButton(parent, text, width, tooltip, onClick, primary)
    local button = Theme:CreateButton(parent, text, width, 24, primary)
    button:SetScript("OnClick", onClick)
    Theme:AttachTooltip(button, tooltip and text or nil, tooltip)
    return button
end

-------------------------------------------------------------------------------
-- Dropdowns
--
-- One list is open at a time. It belongs to the window its button is in, not
-- to the page, so it can hang past the page's edge, and a catcher behind it
-- closes it on a click anywhere else.
-------------------------------------------------------------------------------
local openList    -- the list showing now, if any
local ROW_H = 20

--- The window a control sits in, which is where its list belongs.
local function Host(widget)
    local parent = widget:GetParent()
    while parent and parent ~= UIParent do
        widget = parent
        parent = widget:GetParent()
    end
    return widget
end

local function CloseDropdown()
    if openList then
        openList:Hide()
        openList = nil
    end
end

--- options: a list of { value, text }, or a function that returns one.
local function Dropdown(parent, width, title, tooltip, options, get, set)
    local button = Theme:CreateButton(parent, "", width, 24)
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", 10, -0.5)
    button.label:SetPoint("RIGHT", -24, -0.5)
    button.label:SetJustifyH("LEFT")
    button.label:SetWordWrap(false)
    Style:Icon(button, "down", 14, "dim"):SetPoint("RIGHT", -7, 0)

    local function Options()
        return type(options) == "function" and options() or options
    end

    --- The choice in force: the stored one, or the first where that is not on offer.
    local function Current(all)
        local current = get()
        for i = 1, #all do
            if all[i][1] == current then return all[i] end
        end
        return all[1]
    end

    --- Writes the current choice on the button.
    local function Show()
        local its = Current(Options())
        button.label:SetText(its and its[2] or "")
    end

    local list, rows, host

    local function Row(i)
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", 5, -5 - (i - 1) * ROW_H)
        row:SetPoint("RIGHT", -5, 0)
        row:SetFrameLevel(list:GetFrameLevel() + 1)
        row.mark = Style:Cover(row, "BACKGROUND", 6, "chosen")   -- behind the one in force
        Style:Highlight(row, 6, 0.1)
        row.text = Theme:Text(row, 12)
        row.text:SetPoint("LEFT", 6, 0)
        row.text:SetPoint("RIGHT", -4, 0)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        row:SetScript("OnClick", function()
            CloseDropdown()
            set(row.value)
            Show()   -- at once: the page's refreshers only run while the panel is open
        end)
        return row
    end

    --- Builds the list the first time it is wanted, and keeps it.
    local function Build()
        host = Host(button)
        list = CreateFrame("Frame", nil, host)
        Style:Paint(list, "popup")
        list:SetFrameLevel(host:GetFrameLevel() + 40)
        list:EnableMouse(true)
        list:Hide()

        local catcher = CreateFrame("Button", nil, list)
        catcher:SetPoint("CENTER", host, "CENTER")
        catcher:SetSize(4096, 4096)
        catcher:SetFrameLevel(list:GetFrameLevel() - 1)
        catcher:RegisterForClicks("AnyUp")
        catcher:SetScript("OnClick", CloseDropdown)

        rows = {}
        list.rows = rows
        button.list = list
    end

    button:SetScript("OnClick", function(self)
        if openList == list and list and list:IsShown() then
            CloseDropdown()
            return
        end
        CloseDropdown()
        if not list then Build() end

        local all = Options()
        local current = Current(all)
        for i = 1, #all do
            rows[i] = rows[i] or Row(i)
            rows[i].value = all[i][1]
            rows[i].mark:SetShown(all[i] == current)
            rows[i].text:SetText(all[i][2])
            rows[i]:Show()
        end
        for i = #all + 1, #rows do rows[i]:Hide() end
        list:SetSize(math.max(width, 120), #all * ROW_H + 10)

        -- Downwards, or upwards where the window has no room below.
        list:ClearAllPoints()
        local below = self:GetBottom() and host:GetBottom()
            and (self:GetBottom() - host:GetBottom()) or 0
        if below >= list:GetHeight() + 4 then
            list:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -4)
        else
            list:SetPoint("BOTTOMLEFT", self, "TOPLEFT", 0, 4)
        end
        list:Show()
        Style:FadeIn(list, 0.12)
        openList = list
    end)

    Theme:AttachTooltip(button, title, tooltip)
    button.CloseList = CloseDropdown
    return Refreshes(button, Show)
end

local function DropCard(page, wide, title, note, tooltip, width, options, get, set)
    local card = Card(page, wide)
    Titles(card, title, note, width + 10)
    card.drop = Dropdown(card, width, title, tooltip, options, get, set)
    card.drop:SetPoint("RIGHT", -10, 0)
    return card
end

-------------------------------------------------------------------------------
-- Keybind capture
-------------------------------------------------------------------------------
local function BindingText(key)
    if type(key) == "string" and key ~= "" then return key end
    return "|cff929bb5Not bound|r"
end

local function StopCapture()
    if not capture then return end
    local button = capture.button
    capture = nil
    button:EnableKeyboard(false)
    button:SetScript("OnKeyDown", nil)
    button.label:SetText(BindingText(MB.db.keybinds[button.action]))
end

local function AssignKey(action, key)
    local binds = MB.db.keybinds
    if key then
        -- One key, one action.
        for other, bound in pairs(binds) do
            if bound == key and other ~= action then
                binds[other] = nil
            end
        end
        local existing = GetBindingAction(key)
        if type(existing) == "string" and existing ~= "" then
            MB:Print(key .. " also triggers a game binding; MageButler takes priority while it is enabled.")
        end
    end
    binds[action] = key
    Changed("radial")
end

local function StartCapture(button)
    StopCapture()
    if InCombatLockdown() then
        MB:Print("keybinds cannot be changed in combat.")
        return
    end
    capture = { button = button }
    button.label:SetText("|cffffd100Press a key...|r")
    button:EnableKeyboard(true)
    button:SetScript("OnKeyDown", function(self, key)
        if IGNORED_KEYS[key] then return end
        if key == "ESCAPE" then
            StopCapture()
            return
        end
        local combo = ""
        if IsAltKeyDown() then combo = combo .. "ALT-" end
        if IsControlKeyDown() then combo = combo .. "CTRL-" end
        if IsShiftKeyDown() then combo = combo .. "SHIFT-" end
        local action = self.action
        StopCapture()
        AssignKey(action, combo .. key)
    end)
end

local function KeyCard(page, binding)
    local card = Card(page, false, 38)
    Titles(card, binding.label, nil, 126)
    local button = Theme:CreateButton(card, "", 116, 24)
    button:SetPoint("RIGHT", -10, 0)
    button.label:SetWidth(108)
    button.label:SetWordWrap(false)
    button.action = binding.key
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(self, mouse)
        if mouse == "RightButton" then
            StopCapture()
            AssignKey(self.action, nil)
        elseif capture and capture.button == self then
            StopCapture()
        else
            StartCapture(self)
        end
    end)
    Theme:AttachTooltip(button, binding.label,
        (binding.hint and (binding.hint .. " ") or "")
        .. "Click, then press a key (modifiers allowed). Right-click to clear. Escape cancels. It works while MageButler is enabled and goes before the game's own binding for that key.")
    Refreshes(button, function()
        if not (capture and capture.button == button) then
            button.label:SetText(BindingText(MB.db.keybinds[binding.key]))
        end
    end)
end

-------------------------------------------------------------------------------
-- Pages
-------------------------------------------------------------------------------
local function whole(value) return tostring(math.floor(value + 0.5)) end
local function percent(value) return math.floor(value * 100 + 0.5) .. "%" end

builders.general = function(page)
    local function general() return MB.db.general end
    local function readiness() return MB.db.readiness end

    SwitchCard(page, false, "Enable MageButler", "For this character", "Turns the whole addon on or off for this character.",
        Field("general", general, "enabled"))
    SwitchCard(page, false, "Show Mage orb", "Opens the menu, also /mb orb", "The orb opens the radial menu. /mb orb also toggles it.",
        Field("general", general, "showOrb"))
    SwitchCard(page, false, "Lock positions", "Nothing can be dragged", "Prevents the orb and MageButler's panels from being dragged.",
        Field("general", general, "lockPositions"))
    SwitchCard(page, false, "Notifications in chat", "Repeats them in the chat", "Also prints MageButler's on-screen notifications to the chat frame.",
        Field("general", general, "chatMessages"))
    SwitchCard(page, false, "Clickable status dots", "A click opens their lists",
        "The two small dots on the orb's right edge: the upper one shows Buff Watch, the lower one the preparation check. On, clicking the upper dot opens the Buff Watch player list and the lower dot the preparation checklist. Off, they only show their colour and a click on them counts as a click on the orb, so neither can be opened by accident.",
        Field("appearance", function() return MB.db.appearance end, "pipClicks"))
    local positions = Card(page)
    Titles(positions, "Positions", "Orb and panels back in place", 76)
    PanelButton(positions, "Reset", 66, "Moves the orb and MageButler's panels back to their default places.", function()
        MB.Config:ResetPositions()
        Changed("all")
    end):SetPoint("RIGHT", -10, 0)

    Section(page, "Preparation")
    SwitchCard(page, false, "Preparation check", "Green dot when you are stocked",
        "The lower dot on the orb: green when you carry enough water, food, a mana gem and reagents. Click it for the checklist.",
        Field("readiness", readiness, "enabled"))
    local function checking() return MB.db.readiness.enabled end
    local CHECK = "It is part of the preparation check, which is switched off."
    Depends(SwitchCard(page, false, "Report on ready checks", "Shows what is missing", "Shows the preparation result whenever a ready check starts.",
        Field("readiness", readiness, "onReadyCheck")), checking, CHECK)
    Depends(SwitchCard(page, false, "Warn at the entrance", "Of a dungeon or raid", "Shows what is missing when you walk into a dungeon or raid short of supplies.",
        Field("readiness", readiness, "onInstance")), checking, CHECK)
    local parts = {}
    for i = 1, #PREP do
        local key = PREP[i][1]
        local get, set = Field("readiness", function() return MB.db.readiness.items end, key)
        parts[i] = { PREP[i][2], PrepTip(key), get, set }
    end
    Depends(ChipCard(page, "What counts as ready", parts), checking, CHECK)

    Section(page, "This character")
    local profile = Card(page, true, 72)
    local from = Label(profile, 10, -9, "Copy settings from", 13, "white", page.w - 20)
    local selected
    local copy
    local picker = Dropdown(profile, 300, "Copy settings from", "Every character has settings of its own. Choose whose to copy to this one.",
        function()
            local out = {}
            for i, name in ipairs(MB.Config:GetOtherProfiles()) do out[i] = { name, name } end
            return out
        end,
        function() return selected end,
        function(value) selected = value end)
    picker:SetPoint("TOPLEFT", 10, -36)
    copy = PanelButton(profile, "Copy", 76, "Replaces this character's settings with those of the character chosen.", function()
        if selected and MB.Config:CopyFrom(selected) then
            MB:Print("settings copied from " .. selected .. ".")
        end
    end, true)
    copy:SetPoint("LEFT", picker, "RIGHT", GAP, 0)
    PanelButton(profile, "Reset to defaults", 126, "Restores every MageButler setting for this character.", function()
        MB.Config:Reset()
        MB:Print("settings reset to defaults.")
    end):SetPoint("TOPRIGHT", -10, -36)
    Refreshes(profile, function()
        local list = MB.Config:GetOtherProfiles()
        local found = false
        for i = 1, #list do
            if list[i] == selected then found = true end
        end
        if not found then selected = list[1] end
        picker.Refresh()
        if not selected then picker.label:SetText("No other characters yet") end
        picker:SetEnabled(#list > 0)
        copy:SetEnabled(selected ~= nil)
    end)

    -- Set apart from the lines around it, since the client has no italic.
    Theme:Fancy(Label(page, 2, page.y - 8, "Credit to Ski Infinite and Keen Mage for their help.", 11, "dim"), 13)
    page.y = page.y - 28
end

builders.radial = function(page)
    local function radial() return MB.db.radial end
    local function shown() return MB.db.radial.buttons end

    local names = {
        { "portals", "Portals" }, { "teleports", "Teleports" }, { "water", "Water" },
        { "food", "Food" }, { "gem", "Mana Gem" }, { "trade", "Trade" },
    }
    local choices = {}
    for i = 1, #names do
        local get, set = Field("radial", shown, names[i][1])
        choices[i] = { names[i][2], "Shows or hides this button on the menu.", get, set }
    end
    ChipCard(page, "Shown on the menu", choices)

    Section(page, "How it behaves")
    SwitchCard(page, false, "Animations", "Opening, and a glow on a click", "The buttons fly out of the orb when the menu opens, with a soft glow on a button as it is clicked.",
        Field("radial", radial, "animations"))
    SwitchCard(page, false, "Names", "Under each button", "Shows the name under each button.",
        Field("radial", radial, "showLabels"))
    SwitchCard(page, false, "Counts", "What you carry, on the buttons", "Shows how much water, food, gems and runes you carry on the buttons.",
        Field("radial", radial, "showCounts"))
    SwitchCard(page, false, "Close after travelling", "Out of combat", "Closes the menu after you pick a portal or teleport (outside combat).",
        Field("radial", radial, "closeAfterTravel"))

    Section(page, "Keys")
    for _, binding in ipairs(MB.RadialMenu.BINDINGS) do
        KeyCard(page, binding)
    end
end

builders.buffwatch = function(page)
    local function watch() return MB.db.buffwatch end
    local function on() return MB.db.buffwatch.enabled end
    local OFF = "Buff Watch is switched off, at the top of this page."
    --- Everything but the first switch waits for that one, and some for another.
    local function Needs(card, key, why)
        Depends(card, function() return on() and (not key or MB.db.buffwatch[key]) end,
            why and (why .. " It also needs Buff Watch itself.") or OFF)
    end
    local function Switch(title, note, tooltip, key)
        local card = SwitchCard(page, false, title, note, tooltip, Field("buffwatch", watch, key))
        if key ~= "enabled" then Needs(card) end
    end

    Switch("Buff Watch", "Right-click the orb to buff",
        "Watches you and your group for missing or expiring Arcane Intellect and Arcane Brilliance. Right-click the orb to cast the recommended buff.", "enabled")
    Switch("Dot on the orb", "Green when all are buffed",
        "The upper dot on the orb: green when everyone is buffed, yellow when buffs are expiring or a stronger rank could be given, red when players are missing Intellect, grey when there is nothing to watch.", "orbIndicator")
    Switch("In parties", "Every member", "Monitor party members.", "party")
    Switch("In raids", "Up to 40 players", "Monitor every raid member, up to 40 players.", "raid")
    Switch("While alone", "Buffs yourself", "When you are not grouped, right-clicking the orb buffs you.", "solo")

    Section(page, "Which buff")
    Switch("Prefer Arcane Brilliance", "From the numbers below on",
        "Use Arcane Brilliance when the number below is reached, it is learned and you carry Arcane Powder.", "preferBrilliance")
    Switch("Fall back to Intellect", "Without Arcane Powder",
        "Without Arcane Powder, buff players one at a time instead of doing nothing.", "fallbackIntellect")
    Needs(NumberCard(page, "In a party", "Players who need it",
        "In a party, use Arcane Brilliance once this many players need Intellect. Below that, players are buffed one at a time.", 1, 5,
        Field("buffwatch", watch, "partyThreshold")), "preferBrilliance", "Only counts with Prefer Arcane Brilliance on.")
    Needs(NumberCard(page, "In a raid", "Players who need it",
        "In a raid, use Arcane Brilliance once this many players need Intellect. Below that, players are buffed one at a time.", 1, 40,
        Field("buffwatch", watch, "raidThreshold")), "preferBrilliance", "Only counts with Prefer Arcane Brilliance on.")
    Switch("Upgrade weaker ranks", "From a lower Mage",
        "Counts a player carrying a weaker rank of Intellect than you could give them as needing a rebuff, as when a lower-level Mage has buffed the group. Turn this off to treat any rank as good enough.", "upgradeWeaker")
    Switch("Match their level", "The best rank they can take",
        "Buffs a low-level player with the strongest rank their level can receive, instead of your own best rank, which the game would refuse. Turn this off to always cast your highest rank.", "matchLevel")
    Needs(DropCard(page, true, "Brilliance covers", "Automatic reads the spell's own description",
        "Whether one cast reaches the target's group or the whole raid. Automatic reads the spell's own description.", 130,
        { { "auto", "Automatic" }, { "group", "Target's group" }, { "raid", "Whole raid" } },
        Field("buffwatch", watch, "scope")))

    Section(page, "Who and when")
    Switch("Expiring buffs", "Count as needing one", "Count a buff that is about to run out as needing a rebuff.", "watchExpiry")
    Needs(NumberCard(page, "Minutes left", "Fewer than this is expiring",
        "A buff with less than this many minutes left counts as expiring. Longer buffs are left alone.", 1, 30,
        Field("buffwatch", watch, "rebuffMinutes")), "watchExpiry", "Only counts with Expiring buffs on.")
    Switch("Ignore offline", "Disconnected players", "Players who are disconnected are not counted.", "ignoreOffline")
    Switch("Ignore dead", "And ghosts", "Dead players and ghosts are not counted.", "ignoreDead")
    Switch("Skip out of reach", "Other zone or too far", "Players in another zone or too far away to be seen are not counted.", "skipUnavailable")
    Switch("Missing first", "Before expiring ones", "Buff players with no Intellect at all before refreshing buffs that are running out.", "missingFirst")
    Switch("Only mana users", "No Warriors or Rogues", "Leave Warriors and Rogues out of the count: Intellect does nothing for a class with no mana.", "manaUsersOnly")

    Section(page, "Display")
    Switch("Color of the orb", "Yellow or red when needed", "Tints the orb's ring yellow or red while buffs need attention.", "orbColors")
    Switch("Coverage", "Such as 32/40 above the orb", "Shows how much of the group is buffed, such as 32/40, above the orb.", "showCounter")
    Switch("Names in the tooltip", "Who needs a buff", "Lists the players who need a buff in the orb's tooltip.", "tooltipNames")
    Needs(DropCard(page, false, "Messages", "What was cast, or not",
        "Where Buff Watch says what a right-click cast, or why it did nothing.", 100,
        { { "toast", "On screen" }, { "chat", "Chat" }, { "off", "Off" } },
        Field("buffwatch", watch, "notify")))
end

builders.reagents = function(page)
    local Reagents = MB.Reagents
    local function reagents() return MB.db.reagents end

    SwitchCard(page, true, "Restock at vendors", "When their window opens",
        "When a merchant who sells your reagents is opened, MageButler buys up to each target. Purchases never go past the target, your free bag space, your gold or the spending limit.",
        Field("reagents", reagents, "enabled"))

    local card = Card(page, true, 34 + #Reagents.ORDER * 38 + 6)
    local X = { buy = 232, carry = 294, warn = 356, gold = 418, ask = 492 }
    local function Head(x, width, text)
        local label = Label(card, x, -10, text, 11, "dim", width)
        label:SetJustifyH("CENTER")
    end
    Label(card, 10, -10, "Reagent", 11, "dim")
    Head(X.buy - 15, 64, "Restock")
    Head(X.carry - 8, 64, "Carry")
    Head(X.warn - 8, 64, "Warn at")
    Head(X.gold - 8, 64, "Most gold")
    Head(X.ask - 15, 64, "Ask first")

    for i, key in ipairs(Reagents.ORDER) do
        local row, y = ReagentRow(card, -32 - (i - 1) * 38, 38), -2
        local function item() return MB.db.reagents.items[key] end
        local name = Reagents:Name(key)
        Label(row, 10, y - 1, name, 13, "white", X.buy - 26)
        local why = Label(row, 10, y - 17, "", 11, "dim", X.buy - 26)
        Refreshes(why, function()
            -- Say why a reagent is being left alone, rather than silently
            -- doing nothing on a Mage who is not high enough yet.
            local reason = Reagents:InactiveReason(key)
            why:SetText(reason == "talent" and "Not needed with your talents"
                or reason == "spell" and "Its spell is not learned yet"
                or reason == "level" and ("From level " .. Reagents:MinLevel(key))
                or "From level " .. Reagents:MinLevel(key))
        end)

        local function Box(x, title, tooltip, most, field)
            NumberBox(row, 48, title, tooltip, 0, most, Field("reagents", item, field)):SetPoint("TOPLEFT", x, y - 3)
        end
        Box(X.carry, name .. ": carry", "How many to carry after restocking. What is in your bags is counted first.", 200, "target")
        Box(X.warn, name .. ": warn at", "Warn when you carry this many or fewer.", 200, "warn")
        Box(X.gold, name .. ": most gold", "Most gold to spend on this reagent per vendor visit. 0 means no limit.", 999, "maxSpend")
        BareSwitch(row, X.ask, y - 3, name .. ": ask first", "Ask before buying this reagent.",
            Field("reagents", item, "confirm"))
        BareSwitch(row, X.buy, y - 3, name .. ": restock",
            "Track and restock this reagent. It is left alone until you are high enough and have learned a spell that uses it.",
            Field("reagents", item, "enabled"))
    end
end

builders.conjuring = function(page)
    local function conjuring() return MB.db.conjuring end

    NumberCard(page, "Water", "How many to carry", "Counted in items (20 is one full stack). Used by the preparation check. 0 turns tracking off.", 0, 400,
        Field("conjuring", conjuring, "waterTarget"))
    NumberCard(page, "Food", "How many to carry", "Counted in items (20 is one full stack). 0 turns tracking off.", 0, 400,
        Field("conjuring", conjuring, "foodTarget"))
    SwitchCard(page, false, "Mana gem", "Not ready without one", "Counts a missing mana gem as unprepared. The Mana Gem button conjures the strongest gem you are not carrying; right-click uses your best gem.",
        Field("conjuring", conjuring, "wantGem"))
    SwitchCard(page, false, "Warn when it runs out", "Last water or food is gone", "A short notification the moment your last conjured water or food is gone.",
        Field("conjuring", conjuring, "warnMissing"))
end

builders.trading = function(page)
    local function trade() return MB.db.trade end

    SwitchCard(page, false, "Fill trades", "As the window opens",
        "When a trade window opens, offers conjured water and food for whoever it is, once per trade and only into empty slots. MageButler never accepts a trade for you. Hold Shift as the trade opens to skip it once.",
        AutoTradeField())
    SwitchCard(page, false, "Fill Trade button", "Above the trade window", "Adds a Fill Trade button above the trade window for filling by hand.",
        Field("trade", trade, "showFillButton"))
    Depends(SwitchCard(page, false, "Shift skips a trade", "Held as it opens",
        "While you hold Shift as a trade window opens, nothing is offered automatically. The Fill Trade button still works, since clicking it is asking for it.",
        Field("trade", trade, "shiftSkips")), function() return MB.db.trade.enabled end,
        "Trades are not filled by themselves, so there is nothing to skip.")
    SwitchCard(page, false, "Match their level", "The best they can use",
        "Offers the best rank the other player is high enough to eat or drink. Ranks above their level are left in your bags.",
        Field("trade", trade, "usableOnly"))

    -- One table of plain numbers per class; the list picks whose table is
    -- shown: party members, raid members or everyone else.
    local classColors = _G.RAID_CLASS_COLORS
    local classes = MB.Config.CLASSES
    local perColumn = math.ceil(#classes / 2)
    local card = Card(page, true, 66 + perColumn * 30 + 6)
    local selected = "party"
    local boxes = {}
    Label(card, 10, -15, "Amounts for", 13, "white", 90)
    Dropdown(card, 140, "Amounts for",
        "Which set of numbers the table below shows and edits. Each kind of trade partner has its own.",
        { { "party", "Party members" }, { "raid", "Raid members" }, { "other", "Other players" } },
        function() return selected end,
        function(value)
            -- A number still being typed belongs to the table it was typed
            -- under: it is taken now, before the selection moves on.
            for i = 1, #boxes do
                if boxes[i]:HasFocus() then boxes[i]:ClearFocus() end
            end
            selected = value
            Refresh() -- nothing saved has changed: only this table is redrawn
        end):SetPoint("TOPLEFT", 106, -10)
    PanelButton(card, "Standard numbers", 130,
        "Puts every number in all three tables back to MageButler's standard amounts.", function()
            MB.Config:ResetTradeAmounts()
        end):SetPoint("TOPRIGHT", -10, -10)

    for column = 0, 1 do
        local x = 10 + column * 276
        Label(card, x, -46, "Class", 11, "dim")
        Label(card, x + 124, -46, "Water", 11, "dim", 56):SetJustifyH("CENTER")
        Label(card, x + 188, -46, "Food", 11, "dim", 56):SetJustifyH("CENTER")
    end
    for i, class in ipairs(classes) do
        local x = 10 + ((i > perColumn) and 1 or 0) * 276
        local y = -64 - ((i - 1) % perColumn) * 30
        local function row() return MB.db.trade.amounts[selected][class] end
        local name = MB.Trade:ClassName(class)

        local label = Theme:Text(card, 13)
        label:SetPoint("TOPLEFT", x, y - 5)
        label:SetText(name)
        local colour = classColors and classColors[class]
        if colour and colour.r then
            label:SetTextColor(colour.r, colour.g, colour.b)
        end
        local function Box(at, what, key)
            local box = NumberBox(card, 48, name .. ": " .. what,
                "Items of conjured " .. what .. " to offer a " .. name .. " (20 is one full stack, and a trade has six slots). 0 offers none.", 0, 120,
                Field("trade", row, key))
            box:SetPoint("TOPLEFT", x + at, y)
            boxes[#boxes + 1] = box
        end
        Box(128, "water", "water")
        Box(192, "food", "food")
    end

    Refreshes(card, function()
        local refused = MB.Trade:IsAutoBlocked()
        page.about:SetText(refused and "The game refused to fill a trade by itself. Use the button, or switch it on again."
            or page.aboutText)
        if refused then page.about:SetTextColor(Theme:Color("warn")) else Style:TintText(page.about, "dim") end
    end)
end

builders.announce = function(page)
    local Announce = MB.Announce
    local function announce() return MB.db.announce end
    local function telling() return MB.db.announce.enabled end
    local OFF = "Announcements are switched off, at the top of this page."

    --- A card with one of the messages and, under it, what would be said. The
    --- preview follows the typing.
    local function Message(title, tooltip, kind, key)
        local card = Card(page, true, 100)
        Label(card, 10, -9, title, 13, "white", page.w - 20)
        local says = Label(card, 10, -62, "", 12, "dim", page.w - 20)
        says:SetHeight(32)
        says:SetJustifyV("TOP")
        says:SetWordWrap(true)
        local function Say(typed) says:SetText("Says: " .. Announce:Preview(kind, typed)) end
        TextBox(card, page.w - 20, title, tooltip .. " A message is cut at 255 characters.", Say,
            function() return MB.db.announce[key] end,
            function(value) Announce:SetMessage(key, value) end):SetPoint("TOPLEFT", 10, -30)
        Refreshes(card, function() Say() end)
        return card
    end

    local function Channel(key, note, where)
        Depends(DropCard(page, true, "Announce in", note,
            "Where your portal is announced " .. where .. ". Party and raid chat only reach your group, and nothing is said when the channel would reach nobody.",
            130, Announce.CHANNELS, Field("announce", announce, key)), telling, OFF)
    end

    SwitchCard(page, true, "Announce my portals", "Once for each, and never for one that failed",
        "Says in chat that your portal is open. A portal that is interrupted or cancelled is never announced, and one cast is announced once.",
        Field("announce", announce, "enabled"))
    Depends(Message("When the portal opens",
        "What is said once your portal is open. {portal} becomes the destination, {player} your name and {spell} the spell's full name. Empty the box to get the standard text back.",
        "portal", "text"), telling, OFF)

    -- Where the game lets an addon speak unprompted: said as the portal opens.
    Section(page, "In dungeons and raids")
    Channel("channelInstance", "By itself, as the portal opens", "inside a dungeon or raid")

    -- Where /say and /yell need the player's own click.
    Section(page, "Out in the world")
    Channel("channelWorld", "Say and yell need your own click", "out in the world")
    Depends(SwitchCard(page, true, "As I start casting", "Otherwise a button appears when the portal opens",
        "On, it is said as you click the destination in MageButler's menu, before the cast has finished, in the words below. Nothing is said if the spell is on cooldown or you are moving. Off, a button appears when the portal opens and your click on it sends the message above. A portal cast any other way always gets the button.",
        Field("announce", announce, "atStart")), telling, OFF)
    Depends(Message("When the cast starts", "What is said at that click, for a portal. The same placeholders work here.",
        "start", "startText"), function() return telling() and MB.db.announce.atStart end,
        "These words are only said with As I start casting on, and announcements themselves.")

    Section(page, "Your own teleports")
    Depends(SwitchCard(page, true, "Announce teleports", "Wherever you are",
        "Also says so when you teleport yourself, in the words below, wherever you are. Off, only portals are announced.",
        Field("announce", announce, "teleports")), telling, OFF)
    Depends(Message("When you teleport", "What is said when you teleport yourself, if that is switched on. The same placeholders work here.",
        "teleport", "teleportText"), function() return telling() and MB.db.announce.teleports end,
        "These words are only said with Announce teleports on, and announcements themselves.")
end

builders.appearance = function(page)
    local function appearance() return MB.db.appearance end

    -- Each colour theme on a button in its own colours.
    local card = Card(page, true, 94)
    Label(card, 10, -9, "Color theme", 13, "white", page.w - 20)
    local width = (page.w - 20 - 4 * GAP) / 5
    local swatches = {}
    for i, theme in ipairs(Style.THEMES) do
        local swatch = Theme:CreateButton(card, theme.name, width, 24)
        swatch:SetPoint("TOPLEFT", 10 + ((i - 1) % 5) * (width + GAP), -32 - math.floor((i - 1) / 5) * 29)
        swatch.label:ClearAllPoints()
        swatch.label:SetPoint("LEFT", 26, -0.5)
        local dot = swatch:CreateTexture(nil, "ARTWORK")
        dot:SetTexture(MB.MEDIA .. "dot.tga")
        dot:SetSize(12, 12)
        dot:SetPoint("LEFT", 9, 0)
        dot:SetVertexColor(Style.Hex(theme.accent))
        swatch:SetScript("OnClick", function()
            MB.db.appearance.theme = theme.name
            Changed("appearance")
        end)
        swatches[i] = swatch
    end
    Refreshes(card, function()
        for i, swatch in ipairs(swatches) do
            Style:Tint(swatch.fill, Style.THEMES[i] == Style.theme and "primary" or "control")
        end
    end)

    SliderCard(page, "Opacity of windows", "How solid the lists, the panels and this window are. Texts and buttons stay as they are.", 0.5, 1, 0.05, percent,
        Field("appearance", appearance, "panelAlpha"))
    SliderCard(page, "Close the menu after",
        "Shuts the menu by itself once this many seconds pass with the pointer off it. Resting on the orb, a button or an open list starts the count again. Never closes it during a fight.",
        0, 30, 1,
        function(value)
            value = math.floor(value + 0.5)
            return value == 0 and "Never" or (value .. "s")
        end,
        Field("appearance", appearance, "autoClose"))
    SwitchCard(page, false, "Orb glow", "While something needs you", "A soft halo behind the orb while something needs your attention: players to buff, or supplies running short. Dark when all is well.",
        Field("appearance", appearance, "glow"))
    SwitchCard(page, false, "Moving status", "Dots and halo pulse",
        "The status dots on the orb pulse while something needs attention, and the orb's halo and ripple move with them. Steady when all is well.",
        Field("appearance", appearance, "statusAnimations"))
    SwitchCard(page, false, "Tooltips", "Shift shows them when off",
        "Shows what the orb, its buttons, its status dots and Buff Watch's list do when you rest the pointer on them. Switched off, holding Shift still shows them. The help in this window is always shown.",
        Field("appearance", appearance, "tooltips"))

    -- One choice moves the whole addon between layers of the interface.
    local function Pretty(name)
        local text = name:gsub("_", " "):lower()
        return text:sub(1, 1):upper() .. text:sub(2)
    end
    local strataOptions = {}
    for i = 1, #Theme.STRATA do
        strataOptions[i] = { Theme.STRATA[i], Pretty(Theme.STRATA[i]) }
    end
    DropCard(page, false, "UI Strata", "The orb's layer",
        "Which layer of the interface the orb draws on; Medium is the standard. Raise it to keep the orb above other addons, lower it to tuck it behind them. The submenus, panels and notifications sit just above it. This window and the welcome screen stay on a layer of their own.",
        130, strataOptions, Field("appearance", appearance, "strata"))

    Section(page, "Menu layout")
    local presets = {}
    for i = 1, #MB.Layout.PRESETS do
        presets[i] = { MB.Layout.PRESETS[i][1], MB.Layout.PRESETS[i][2] }
    end
    -- Which arrangement makes use of which setting; the rest are dimmed.
    local RING = { classic = true, customRadial = true, arc = true, fan = true, diamond = true }
    local function For(applies, why)
        return function(card)
            Depends(card, function() return applies(MB.db.radial.preset) end, why)
        end
    end
    local Ringed = For(function(preset) return RING[preset] end, "Only arrangements that sit around the orb keep a distance; the others have gaps.")
    local Shaped = For(function(preset) return preset ~= "classic" end, "Classic Radial is always round.")
    local Across = For(function(preset) return preset ~= "classic" and preset ~= "vertical" end, "This arrangement has no gap across.")
    local Down = For(function(preset) return preset ~= "classic" and preset ~= "horizontal" end, "This arrangement has no gap down.")
    local Sided = For(function(preset) return preset == "horizontal" or preset == "vertical" or preset == "sidePanel" end, "Only the toolbars and the side panel run one way.")
    local Gridded = For(function(preset) return preset == "grid" end, "Only the Compact Grid has columns.")

    DropCard(page, true, "Arrangement", "How the buttons sit around the orb",
        "Classic Radial is the original circle. Near a screen edge an arrangement is mirrored onto whichever side has room.",
        170, presets, RadialField("preset"))
    SliderCard(page, "Size of everything", "Scales the orb, the menu and the small panels together.", 0.6, 1.6, 0.05, percent,
        Field("general", function() return MB.db.general end, "uiScale"))
    SliderCard(page, "Button size", "Size of the buttons around the orb.", 28, 56, 2, whole,
        RadialField("buttonSize"))
    Ringed(SliderCard(page, "Distance from the orb", "How far from the orb the buttons sit.", 50, 140, 2, whole,
        RadialField("radius")))
    Shaped(DropCard(page, false, "Shape", "Of buttons and orb", "Round or square buttons. The orb takes the same shape.",
        100, { { "round", "Round" }, { "square", "Square" } }, RadialField("buttonShape")))
    Across(SliderCard(page, "Gap across", "Space between buttons side to side. On the arrangements that sit around the orb it widens the ring across.", 0, 40, 1, whole,
        RadialField("gapX")))
    Down(SliderCard(page, "Gap down", "Space between rows. On the arrangements that sit around the orb it widens the ring downwards, so the two together can make it oval.", 0, 40, 1, whole,
        RadialField("gapY")))
    -- Only the ways the arrangement can go. The first of each is where it
    -- goes for a stored choice that is not among them.
    local ways = { { "right", "Right" }, { "left", "Left" } }
    local updown = { { "down", "Down" }, { "up", "Up" } }
    Sided(DropCard(page, false, "Opens towards", "Seen from the orb",
        "Which way the buttons run from the orb.", 90,
        function() return MB.db.radial.preset == "vertical" and updown or ways end, RadialField("direction")))
    Gridded(SliderCard(page, "Grid columns", "How many across the Compact Grid uses.", 1, 6, 1, whole,
        RadialField("columns")))
end

-------------------------------------------------------------------------------
-- Window
-------------------------------------------------------------------------------
Refresh = function()
    if not frame or not frame:IsShown() then return end
    for i = 1, #refreshers do
        refreshers[i]()
    end
end

--- What the settings and the greeting have in common: a window that can be
--- dragged, with its icon and name at the top and Escape to close it.
local function CreateWindow(name, width, title, more)
    local window = Style:Paint(CreateFrame("Frame", name, UIParent), "window")
    window:SetWidth(width)
    Theme:FixStrata(window)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:Hide()
    tinsert(UISpecialFrames, name)

    Style:Picture(window, "Interface\\Icons\\Spell_Holy_MagicalSentry", 28, "window"):SetPoint("TOPLEFT", 10, -8)
    local text = Theme:Text(window, 15)
    text:SetPoint("LEFT", window, "TOPLEFT", 48, -22)
    text:SetText(title)
    Style:TintText(text, "white")
    if more then
        local beside = Theme:Text(window, 11)
        beside:SetPoint("LEFT", text, "RIGHT", 10, -1)
        beside:SetText(more)
        Style:TintText(beside, "dim")
    end

    local close = CreateFrame("Button", nil, window)
    close:SetSize(26, 26)
    close:SetPoint("TOPRIGHT", -9, -9)
    Style:Highlight(close, 8, 0.12)
    Style:Icon(close, "close", 14, "dim"):SetPoint("CENTER")
    close:SetScript("OnClick", function()
        window:Hide()
    end)
    return window
end

local function SelectPage(key)
    StopCapture()
    CloseDropdown()   -- a list left open over a page that is no longer shown
    for sectionKey, page in pairs(pages) do
        page:SetShown(sectionKey == key)
    end
    for sectionKey, button in pairs(navButtons) do
        local active = sectionKey == key
        button.back:SetShown(active)
        Style:TintText(button.label, active and "white" or "text")
        Style:Tint(button.icon, active and "accent" or "dim")
    end
    if frame.selected ~= key then Style:FadeIn(pages[key]) end
    frame.selected = key
end

local function CreateNavButton(rail, index, section)
    local button = CreateFrame("Button", nil, rail)
    button:SetSize(RAIL - 12, 32)
    button:SetPoint("TOPLEFT", 6, -6 - (index - 1) * 34)
    button.back = Style:Cover(button, "BACKGROUND", 8, "chosen")
    Style:Highlight(button, 8, 0.05)
    button.icon = Style:Icon(button, "nav-" .. section.key, 18, "dim")
    button.icon:SetPoint("LEFT", 9, 0)
    button.label = Theme:Text(button, 13)
    button.label:SetPoint("LEFT", 36, 0)
    button.label:SetText(section.label)
    button:SetScript("OnClick", function()
        SelectPage(section.key)
    end)
    navButtons[section.key] = button
end

local function CreateFrameOnce()
    if frame then return end

    frame = CreateWindow("MageButlerSettings", WIDTH, "MageButler", "Settings")
    frame:SetHeight(HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetScript("OnHide", function()
        StopCapture()
        CloseDropdown()
    end)
    frame:SetScript("OnShow", function(self) Style:FadeIn(self) end)

    local rail = CreateFrame("Frame", nil, frame)
    rail:SetPoint("TOPLEFT", 8, -TITLE)
    rail:SetPoint("BOTTOMLEFT", 8, 8)
    rail:SetWidth(RAIL)
    Style:Paint(rail, "rail")
    local version = Theme:Text(rail, 11)
    version:SetPoint("BOTTOMLEFT", 10, 9)
    version:SetText("Version " .. MB.version)
    Style:TintText(version, "dim")
    Theme:AttachTooltip(rail, "MageButler " .. MB.version, "By " .. MB.author .. ". Type /mb for commands.")

    local seen = HEIGHT - TITLE - 10
    for index, section in ipairs(SECTIONS) do
        CreateNavButton(rail, index, section)

        local scroll, page, Finish = Style:Scroll(frame, PAGE_WIDTH, CloseDropdown)
        scroll:SetPoint("TOPLEFT", PAGE_X, -TITLE)
        scroll:SetSize(PAGE_WIDTH, seen)
        scroll:Hide()
        pages[section.key] = scroll
        Label(page, 2, -4, section.label, 17, "white")
        page.aboutText = section.about
        page.about = Label(page, 2, -28, section.about, 12, "dim", PAGE_WIDTH - 4)
        Grid(page, PAGE_WIDTH, -52)
        builders[section.key](page)
        NextRow(page)
        Finish(-page.y, seen)
    end

    SelectPage("general")
end

function Settings:Toggle()
    if not MB.ready then return end
    CreateFrameOnce()
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
        Refresh()
    end
end

function Settings:Open(section)
    if not MB.ready then return end
    CreateFrameOnce()
    frame:Show()
    if section and pages[section] then
        SelectPage(section)
    end
    Refresh()
end

-------------------------------------------------------------------------------
-- First run: a short greeting, once per character
-------------------------------------------------------------------------------
local welcome
local welcomeChecks = {}

--- The settings window's own refresh stops early while that is closed, so the
--- greeting's controls keep a list of their own, read whenever it is shown.
local function Greets(control)
    welcomeChecks[#welcomeChecks + 1] = control.Refresh
    return control
end

--- The same for a card that only has an effect at times.
local function GreetsWhen(card, applies, why)
    local _, show = Depends(card, applies, why)
    welcomeChecks[#welcomeChecks + 1] = show
end

local function RefreshWelcome()
    for i = 1, #welcomeChecks do
        welcomeChecks[i]()
    end
end

local function CreateWelcome()
    welcome = CreateWindow("MageButlerWelcome", 460, "Welcome to MageButler")
    welcome:SetPoint("CENTER")
    -- However it is closed, it has been seen.
    welcome:SetScript("OnHide", function()
        CloseDropdown()
        if MB.db then MB.db.general.welcomed = true end
    end)
    welcome:SetScript("OnShow", function(self) Style:FadeIn(self) end)

    local page = CreateFrame("Frame", nil, welcome)
    page:SetPoint("TOPLEFT", 10, -TITLE)
    page:SetSize(440, 10)
    Grid(page, 440, 0)

    local keys = {
        { "Left-click", "opens the menu: portals, food and more" },
        { "Right-click", "casts the buff your group needs" },
        { "Middle-click", "checks if you are prepared" },
        { "Shift + right-click", "opens the settings" },
        { "Drag", "moves the orb" },
    }
    Label(page, 2, page.y - 2, "Everything starts at the orb, a little right of the middle of your screen.", 12, "text", page.w - 4)
    page.y = page.y - 24
    local card = Card(page, true, 16 + #keys * 19)
    for i, its in ipairs(keys) do
        local y = -9 - (i - 1) * 19
        Label(card, 10, y, its[1], 12, "white", 126)
        Label(card, 142, y, its[2], 12, "dim", 288)
    end

    local checks, amounts = {}, {}
    local function prep() return MB.db.readiness.items end
    local function announce() return MB.db.announce end

    Section(page, "What it does for you")
    checks.prep = Greets(SwitchCard(page, false, "Check my supplies", "The lower dot on the orb",
        "Answers whether you are stocked before a dungeon or raid.",
        Field("readiness", function() return MB.db.readiness end, "enabled")))
    checks.pipClicks = Greets(SwitchCard(page, false, "Clickable dots", "On the orb, for their lists",
        "The two small dots on the orb's right edge: the upper one shows Buff Watch, the lower one the preparation check. On, clicking them opens the Buff Watch player list and the preparation checklist. Off, they only show their colour and a click on them counts as a click on the orb. Also under General in the settings.",
        Field("appearance", function() return MB.db.appearance end, "pipClicks")))
    checks.autoTrade = Greets(SwitchCard(page, false, "Fill trades", "Shift as it opens skips it",
        "When a trade window opens, offers conjured water and food for whoever you are trading, in the best rank they can use. How much, by their class, is set under Settings, Trading. Hold Shift as the window opens to skip it that once.",
        AutoTradeField()))
    checks.announce = Greets(SwitchCard(page, false, "Announce portals", "In chat, as they open",
        "Says in chat that your portal is open. What it says is yours to write, under Settings, Announcements.",
        Field("announce", announce, "enabled")))

    -- What counts as prepared, and how much is enough: the same numbers as on
    -- the Conjuring page and under "Warn at" on the Reagents page.
    Section(page, "What supplies to check")
    local ORDER = { "water", "food", "runeT", "runeP", "powder", "gem", "intellect" }
    local names = {}
    for i = 1, #PREP do names[PREP[i][1]] = PREP[i][2] end
    card = Card(page, true, 30 + #ORDER * 27 + 4)
    GreetsWhen(card, function() return MB.db.readiness.enabled end, "Check my supplies is switched off, further up.")
    Label(card, 10, -9, "Supply", 11, "dim")
    Label(card, 383, -9, "Counts", 11, "dim", 60):SetJustifyH("CENTER")
    Label(card, 296, -9, "Warn at", 11, "dim", 84):SetJustifyH("CENTER")
    local function Amount(row, key, y, title, most, tooltip, get, set)
        amounts[key] = Greets(NumberBox(row, 48, title, tooltip, 0, most, get, set))
        amounts[key]:SetPoint("TOPLEFT", 314, y)
    end
    for i, key in ipairs(ORDER) do
        local y, name = -28 - (i - 1) * 27, names[key]
        local row = card
        if MB.db.reagents.items[key] then
            local show
            row, show = ReagentRow(card, y + 2, 27)
            welcomeChecks[#welcomeChecks + 1] = show
            y = -2
        end
        Label(row, 10, y - 5, name, 13, "white", 270)
        checks[key] = Greets(BareSwitch(row, 396, y, name, PrepTip(key), Field("readiness", prep, key)))
        if key == "water" or key == "food" then
            Amount(row, key, y, name .. " to carry", 400,
                "How many you want on you (20 is one full stack). Below this the orb turns yellow and starts to pulse; with none left it turns red.",
                Field("conjuring", function() return MB.db.conjuring end, key .. "Target"))
        elseif MB.db.reagents.items[key] then
            Amount(row, key, y, name .. ": warn at", 200,
                "With this many or fewer the orb turns yellow and starts to pulse; with none left it turns red. How many to restock up to is set on the Reagents page.",
                Field("reagents", function() return MB.db.reagents.items[key] end, "warn"))
        end
    end

    Section(page, "Where portals are announced")
    local SAYS = "Announce portals is switched off, further up."
    local function Where(title, note, key, where)
        local drop = DropCard(page, false, title, note,
            "Where your portal is announced " .. where .. ". Party and raid chat only reach your group.", 90,
            MB.Announce.CHANNELS, Field("announce", announce, key)).drop
        GreetsWhen(drop:GetParent(), function() return MB.db.announce.enabled end, SAYS)
        return Greets(drop)
    end
    welcome.channelInstance = Where("In dungeons", "And raids", "channelInstance", "inside a dungeon or raid")
    welcome.channelWorld = Where("In the world", "Anywhere else", "channelWorld", "out in the world")
    checks.atStart = Greets(SwitchCard(page, true, "In the world, say it as I start casting", "Off, a button to click appears when the portal opens",
        "Out in the world the game only lets an addon speak in /say or /yell at your own click. On, it is said as you click the destination in MageButler's menu. Off, a button appears when the portal opens, for you to click.",
        Field("announce", announce, "atStart")))
    GreetsWhen(checks.atStart, function() return MB.db.announce.enabled end, SAYS)
    NextRow(page)

    welcome.checks, welcome.amounts = checks, amounts
    welcome:SetHeight(TITLE - page.y + 40)

    local done = PanelButton(welcome, "Done", 84, nil, function()
        welcome:Hide()
    end, true)
    done:SetPoint("BOTTOMRIGHT", -10, 10)
    PanelButton(welcome, "All settings", 104, nil, function()
        welcome:Hide()
        Settings:Open("general")
    end):SetPoint("RIGHT", done, "LEFT", -GAP, 0)

    Settings.welcome = welcome
end

--- The first-run greeting. Shows itself once per character; `/mb welcome`
--- brings it back.
function Settings:ShowWelcome()
    if not MB.ready then return end
    if not welcome then CreateWelcome() end
    RefreshWelcome()
    welcome:Show()
end

function Settings:MaybeWelcome()
    if MB.db.general.welcomed then return end
    -- A few seconds in, so it does not land during the loading screen.
    C_Timer.After(4, function()
        if MB.ready and not MB.db.general.welcomed then
            Settings:ShowWelcome()
        end
    end)
end

-------------------------------------------------------------------------------
-- A shortcut in the game's own Options -> AddOns list
-------------------------------------------------------------------------------
--- Nothing of MageButler's is drawn in Blizzard's options window: every
--- setting lives in MageButler's own, so opening the entry there closes that
--- window and opens this one. The page keeps a button as well, for the case
--- where the game will not let its window be closed from here, in combat
--- above all.
local function RegisterGameOptions()
    local panel = CreateFrame("Frame")
    panel.name = "MageButler"

    local text = Theme:Text(panel, 13)
    text:SetPoint("TOPLEFT", 16, -16)
    text:SetWidth(420)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    text:SetText("MageButler keeps its settings in a window of its own, which opens as you come here. "
        .. "Type /mb to open it at any time.")

    local button = Theme:CreateButton(panel, "Open MageButler", 160, 24)
    button:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -14)
    button:SetScript("OnClick", function()
        Settings:Open()
    end)

    panel:SetScript("OnShow", function()
        -- A frame later: the options window is still laying itself out, and
        -- closing a window in the middle of its own show is asking for it.
        C_Timer.After(0, function()
            local options = _G.SettingsPanel
            if options and options:IsShown() and not InCombatLockdown() then
                if _G.HideUIPanel then _G.HideUIPanel(options) else options:Hide() end
            end
            Settings:Open()
        end)
    end)

    local api = _G.Settings   -- the game's own, not this module
    if api and api.RegisterCanvasLayoutCategory and api.RegisterAddOnCategory then
        local category = api.RegisterCanvasLayoutCategory(panel, "MageButler")
        category.ID = "MageButler"
        api.RegisterAddOnCategory(category)
    elseif _G.InterfaceOptions_AddCategory then
        _G.InterfaceOptions_AddCategory(panel)
    end
end

function Settings:OnEnable()
    Theme = MB.Theme
    local function All()
        Refresh()
        if welcome and welcome:IsShown() then RefreshWelcome() end
    end
    MB:On("SETTINGS_CHANGED", All)
    MB:On("SPELLS_UPDATED", All)
    RegisterGameOptions()
end
