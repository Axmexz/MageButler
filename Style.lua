-- MageButler - Copyright (c) 2026 Padre Pidisc. All rights reserved. See LICENSE.txt.
-- MageButler: the look every window shares with Padre's Toolbox.
-- Flat midnight-blue surfaces, rounded cards without outlines, one accent
-- colour. The shapes in Media are white and take their colour here, so a
-- colour theme is a change of vertex colours and nothing else.

local _, MB = ...
local Style = {}
MB.Style = Style

local WHITE = "Interface\\Buttons\\WHITE8X8"

-- All ten were made from the first: each part is as bright as it is there and
-- only the tone differs, so text stands out equally well in every one.
Style.THEMES = {
    { name = "Mage", window = "141824", rail = "10131d", card = "1d2333", control = "2b3450", chosen = "28304a", edge = "2a3147", primary = "1c7ea3", accent = "3fc7eb", text = "d5daea", dim = "929bb5" },
    { name = "Blue", window = "121826", rail = "0e131e", card = "1b2335", control = "263554", chosen = "23314e", edge = "26324a", primary = "3366ca", accent = "74acff", text = "d3dbeb", dim = "8f9cb6" },
    { name = "Teal", window = "0d1b1b", rail = "0a1616", card = "142727", control = "183c3c", chosen = "173837", edge = "1d3737", primary = "00827a", accent = "46d8c4", text = "cfdede", dim = "88a2a1" },
    { name = "Green", window = "111b16", rail = "0d1611", card = "192720", control = "233c2f", chosen = "21372b", edge = "24372d", primary = "2d814d", accent = "6ed889", text = "d2ded7", dim = "8ea196" },
    { name = "Gold", window = "1c1810", rail = "17130d", card = "292318", control = "3f3422", chosen = "3a301f", edge = "393123", primary = "91650e", accent = "eec146", text = "dfdad1", dim = "a39a8c" },
    { name = "Orange", window = "1f1611", rail = "19120e", card = "2c211a", control = "453025", chosen = "402c22", edge = "3e2e25", primary = "b2511e", accent = "fd9c54", text = "e3d8d2", dim = "a9988e" },
    { name = "Red", window = "201515", rail = "1a1111", card = "2e1f1f", control = "472d2e", chosen = "422a2a", edge = "402c2c", primary = "b83642", accent = "f6787c", text = "e4d7d7", dim = "ac9595" },
    { name = "Pink", window = "20151a", rail = "191015", card = "2d1f25", control = "462d38", chosen = "402934", edge = "3f2b34", primary = "b53e7c", accent = "f68dc1", text = "e4d6dc", dim = "aa959e" },
    { name = "Purple", window = "1a1623", rail = "15111c", card = "262031", control = "3a2f4d", chosen = "352b47", edge = "352d45", primary = "7d4dbe", accent = "c499f9", text = "dcd8e7", dim = "9f97b0" },
    { name = "Grey", window = "17181b", rail = "121316", card = "222427", control = "33353b", chosen = "2f3137", edge = "303237", primary = "636975", accent = "c1c8d3", text = "d9dadd", dim = "999ca1" },
}

function Style.Hex(code)
    return tonumber(code:sub(1, 2), 16) / 255, tonumber(code:sub(3, 4), 16) / 255, tonumber(code:sub(5, 6), 16) / 255
end

-- The colours of the chosen theme. The tables stay the same ones when the
-- theme changes, so whoever holds one always has the current colour.
Style.COLORS = { white = { 1, 1, 1 } }

local function Take(theme)
    for part, code in pairs(theme) do
        if part ~= "name" then
            local colour = Style.COLORS[part] or {}
            Style.COLORS[part] = colour
            colour[1], colour[2], colour[3] = Style.Hex(code)
        end
    end
    Style.theme = theme
end
Take(Style.THEMES[1])

-------------------------------------------------------------------------------
-- Colouring, remembered so that a change of theme reaches everything
-------------------------------------------------------------------------------
local tints = {}     -- [object] = { colour name, alpha, method, fades }
local opacity = 1

local function Colour(object, its)
    local c = Style.COLORS[its[1]]
    object[its[3]](object, c[1], c[2], c[3], its[4] and its[2] * opacity or its[2])
end

--- Gives a texture one of the theme's colours. `fades` marks what lies behind
--- texts: only that follows the opacity setting.
function Style:Tint(texture, name, alpha, fades)
    local its = tints[texture] or {}
    tints[texture] = its
    its[1], its[2], its[3], its[4] = name, alpha or 1, "SetVertexColor", fades
    Colour(texture, its)
end

--- A texture that keeps whatever colour it is given from now on.
function Style:Release(texture)
    tints[texture] = nil
end

function Style:TintText(text, name)
    local its = tints[text] or {}
    tints[text] = its
    its[1], its[2], its[3] = name, 1, "SetTextColor"
    text:SetShadowColor(0, 0, 0, 0)   -- a surface of ours is behind it: no shadow needed
    Colour(text, its)
end

--- Switches to the theme of that name (the first where there is none) and to
--- that opacity, for all that was made so far and all that is made later.
function Style:Apply(name, alpha)
    local theme = self.THEMES[1]
    for i = 1, #self.THEMES do
        if self.THEMES[i].name == name then theme = self.THEMES[i] end
    end
    alpha = alpha or 1
    if theme == self.theme and alpha == opacity then return end
    Take(theme)
    opacity = alpha
    for object, its in pairs(tints) do Colour(object, its) end
end

-------------------------------------------------------------------------------
-- Shapes
-------------------------------------------------------------------------------
--- A texture whose corners keep their size however large it is drawn.
local function Slice(texture, file, margin)
    texture:SetTexture(MB.MEDIA .. file .. ".tga")
    texture:SetTextureSliceMargins(margin, margin, margin, margin)
    if Enum and Enum.UITextureSliceMode then
        texture:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    end
end

--- A rounded area over the whole of a frame. radius: 6, 8 or 12.
function Style:Cover(frame, layer, radius, name, alpha, sublevel)
    local cover = frame:CreateTexture(nil, layer, nil, sublevel)
    cover:SetAllPoints()
    Slice(cover, "round" .. radius, radius)
    self:Tint(cover, name, alpha)
    return cover
end

-- The game draws a sliced picture smaller, corners and all, where it has less
-- room than the picture is large, and then the hole in a shadow no longer fits
-- its box. So whatever can be low gets the small one, which fits from a height
-- of 32: picture, slice margin, then how far it reaches out at the sides, at the
-- top and at the bottom.
local SHADOWS = {
    large = { "shadow", 48, 24, 19, 29 },
    small = { "shadow-small", 28, 16, 13, 19 },
}

local KINDS = {
    window = { "window", 12, edge = true, shadow = "large", fades = true },
    panel = { "window", 8, edge = true, shadow = "small", fades = true },
    popup = { "window", 8, edge = true, shadow = "small" },
    alert = { "control", 8, edge = true, shadow = "small" },
    rail = { "rail", 8, fades = true },
    card = { "card", 8, fades = true },
    control = { "control", 6 },
    primary = { "primary", 6 },
    field = { "rail", 6, edge = true },
}

--- Paints a frame as one of the kinds above. `frame.fill` is its surface.
function Style:Paint(frame, kind)
    local look = KINDS[kind]
    if look.shadow then
        local its = SHADOWS[look.shadow]
        local shadow = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        Slice(shadow, its[1], its[2])
        shadow:SetPoint("TOPLEFT", -its[3], its[4])
        shadow:SetPoint("BOTTOMRIGHT", its[3], -its[5])
        shadow:SetVertexColor(0, 0, 0, 1)
        frame.shadow = shadow
    end
    frame.fill = self:Cover(frame, "BACKGROUND", look[2], look[1], 1, -7)
    self:Tint(frame.fill, look[1], 1, look.fades)
    if look.edge then
        frame.edge = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
        frame.edge:SetAllPoints()
        Slice(frame.edge, "edge" .. look[2], look[2])
        self:Tint(frame.edge, "edge")
    end
    return frame
end

--- What lies under the mouse.
function Style:Highlight(frame, radius, alpha)
    self:Cover(frame, "HIGHLIGHT", radius or 6, "white", alpha or 0.07)
end

--- One of the white shapes in Media, in a colour of the theme.
function Style:Icon(frame, file, size, name, layer)
    local icon = frame:CreateTexture(nil, layer or "ARTWORK", nil, 3)
    icon:SetTexture(MB.MEDIA .. file .. ".tga")
    icon:SetSize(size, size)
    self:Tint(icon, name or "white")
    return icon
end

--- One of the game's own icons, its corners rounded off by covering them in
--- the colour of what is behind it.
function Style:Picture(frame, path, size, behind)
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    icon:SetTexture(path)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local corners = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    corners:SetAllPoints(icon)
    Slice(corners, "corners6", 6)
    self:Tint(corners, behind)
    return icon
end

-------------------------------------------------------------------------------
-- Movement
-------------------------------------------------------------------------------
local moving = {}    -- [key] = { began, seconds, step }
local mover = CreateFrame("Frame")
mover:Hide()
mover:SetScript("OnUpdate", function(self)
    local now = GetTime()
    for key, its in pairs(moving) do
        local rest = math.max(1 - (now - its[1]) / its[2], 0)
        if rest == 0 then moving[key] = nil end
        its[3](1 - rest ^ 3)
    end
    if not next(moving) then self:Hide() end
end)

--- Calls `step` with 0 to 1 over that time, fast at first. The same key again
--- replaces the movement before.
function Style:Animate(key, seconds, step)
    moving[key] = { GetTime(), seconds, step }
    step(0)
    mover:Show()
end

function Style:FadeIn(frame, seconds)
    self:Animate(frame, seconds or 0.18, function(progress) frame:SetAlpha(progress) end)
end

-------------------------------------------------------------------------------
-- Controls
-------------------------------------------------------------------------------
--- A switch drawn on a button: the track, and what moves the knob.
function Style:Switch(frame)
    local track = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    track:SetSize(26, 14)
    Slice(track, "round6", 6)
    local knob = self:Icon(frame, "dot", 10, "white")
    local before
    return track, function(on)
        on = on and true or false
        if on == before then return end
        Style:Tint(track, on and "primary" or "control")
        local from, to = on and 2 or 14, on and 14 or 2
        if before == nil or not frame:IsVisible() then
            moving[knob] = nil
            knob:ClearAllPoints()
            knob:SetPoint("LEFT", track, "LEFT", to, 0)
        else
            Style:Animate(knob, 0.14, function(progress)
                knob:ClearAllPoints()
                knob:SetPoint("LEFT", track, "LEFT", from + (to - from) * progress, 0)
            end)
        end
        before = on
    end
end

--- A page taller than its window: returns the scroll frame, the frame to put
--- things on, and what to call with its height once that is known.
function Style:Scroll(parent, width, onScroll)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    local page = CreateFrame("Frame", nil, scroll)
    page:SetSize(width, 1)
    scroll:SetScrollChild(page)

    local bar = CreateFrame("Slider", nil, scroll)
    bar:SetOrientation("VERTICAL")
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 8, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 8, 0)
    bar:SetWidth(6)
    bar:SetThumbTexture(WHITE)
    local thumb = bar:GetThumbTexture()
    self:Tint(thumb, "control")
    bar:SetMinMaxValues(0, 0)
    bar:SetScript("OnValueChanged", function(_, value)
        scroll:SetVerticalScroll(value)
        if onScroll then onScroll() end
    end)
    bar:Hide()

    local range, goal = 0, 0
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        if range <= 0 then return end
        local from = bar:GetValue()
        if not moving[bar] then goal = from end
        goal = math.max(0, math.min(range, goal - delta * 52))
        local to = goal
        Style:Animate(bar, 0.14, function(progress) bar:SetValue(from + (to - from) * progress) end)
    end)

    return scroll, page, function(height, seen)
        page:SetHeight(height)
        range = math.max(0, math.ceil(height - seen))
        bar:SetMinMaxValues(0, range)
        bar:SetValue(0)
        bar:SetShown(range > 0)
        thumb:SetSize(6, math.max(24, seen * seen / math.max(height, 1)))
    end
end
