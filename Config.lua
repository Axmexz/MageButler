-- MageButler - Copyright (c) 2026 Padre Pidisc. All rights reserved. See LICENSE.txt.
-- MageButler: defaults and SavedVariables.
-- Settings are stored per character inside one account-wide table, so a
-- profile can be copied from another character.

local _, MB = ...
local Config = MB:NewModule("Config")

-- Classes with their own row in the trade settings, in display order.
Config.CLASSES = { "WARRIOR", "ROGUE", "HUNTER", "PALADIN", "SHAMAN", "DRUID", "PRIEST", "MAGE", "WARLOCK" }

local function Row(water, food)
    return { water = water, food = food }
end

Config.defaults = {
    general = {
        enabled = true,
        showOrb = true,
        lockPositions = false,
        uiScale = 1.0,
        chatMessages = false,
        welcomed = false,   -- the first-run greeting has been seen
    },
    orb = { x = -340, y = -120 },
    radial = {
        radius = 78,
        buttonSize = 40,
        -- Which arrangement the menu uses. "classic" is the original circle
        -- and stays on its own code path; every other name is handled by
        -- Layout.lua. New keys, so no Remaster entry is needed: ApplyDefaults
        -- puts them into every existing profile on the next login.
        preset = "classic",
        -- Round or square, for the alternative arrangements only. The orb
        -- keeps its own shape: its sphere, halo and ripple are all radial
        -- art with no square counterpart.
        buttonShape = "round",
        gapX = 8,
        gapY = 8,
        columns = 3,               -- for the grid
        direction = "down",        -- "up", "down", "left" or "right"
        animations = true,
        showLabels = true,
        showCounts = true,
        closeAfterTravel = true,
        buttons = {
            portals = true,
            teleports = true,
            water = true,
            food = true,
            gem = true,
            trade = true,
        },
    },
    reagents = {
        enabled = true,
        items = {
            runeT = { enabled = true, target = 10, warn = 2, maxSpend = 5, confirm = false },
            runeP = { enabled = true, target = 10, warn = 2, maxSpend = 5, confirm = false },
            powder = { enabled = true, target = 20, warn = 5, maxSpend = 5, confirm = false },
        },
    },
    conjuring = {
        waterTarget = 20,
        foodTarget = 10,
        wantGem = true,
        warnMissing = true,
    },
    trade = {
        enabled = true,
        showFillButton = true,
        usableOnly = true,
        shiftSkips = true,
        blockedBuild = "",
        -- Items of water and food to offer, by who the player is to you and by
        -- their class (20 is one full stack). Standard numbers: two stacks of
        -- food and no water for the classes without mana, water and food for
        -- everyone else, and nothing at all for another Mage, who can conjure
        -- their own. A raid is longer than a dungeon, so it gets three stacks
        -- of water instead of two. UNKNOWN stands in when the client does not
        -- report the class.
        amounts = {
            party = {
                WARRIOR = Row(0, 40), ROGUE = Row(0, 40), HUNTER = Row(40, 20),
                PALADIN = Row(40, 20), SHAMAN = Row(40, 20), DRUID = Row(40, 20),
                PRIEST = Row(40, 20), MAGE = Row(0, 0), WARLOCK = Row(40, 20),
                UNKNOWN = Row(40, 20),
            },
            raid = {
                WARRIOR = Row(0, 40), ROGUE = Row(0, 40), HUNTER = Row(60, 20),
                PALADIN = Row(60, 20), SHAMAN = Row(60, 20), DRUID = Row(60, 20),
                PRIEST = Row(60, 20), MAGE = Row(0, 0), WARLOCK = Row(60, 20),
                UNKNOWN = Row(60, 20),
            },
            other = {
                WARRIOR = Row(0, 20), ROGUE = Row(0, 20), HUNTER = Row(20, 20),
                PALADIN = Row(20, 20), SHAMAN = Row(20, 20), DRUID = Row(20, 20),
                PRIEST = Row(20, 20), MAGE = Row(20, 20), WARLOCK = Row(20, 20),
                UNKNOWN = Row(20, 20),
            },
        },
    },
    buffwatch = {
        enabled = true,
        x = nil, y = nil,          -- set once the player list has been dragged
        party = true,
        raid = true,
        solo = true,
        orbIndicator = true,
        orbColors = true,
        showCounter = true,
        tooltipNames = true,
        notify = "toast",        -- "toast", "chat" or "off"
        partyThreshold = 3,
        raidThreshold = 3,
        preferBrilliance = true,
        fallbackIntellect = true,
        upgradeWeaker = true,    -- a weaker rank than the Mage could give counts as needing a rebuff
        matchLevel = true,
        scope = "auto",          -- what Arcane Brilliance covers: "auto", "group" or "raid"
        watchExpiry = true,
        rebuffMinutes = 5,
        ignoreOffline = true,
        ignoreDead = true,
        skipUnavailable = true,
        missingFirst = true,
        manaUsersOnly = true,     -- Intellect does nothing for a Warrior or a Rogue
    },
    readiness = {
        enabled = true,
        onReadyCheck = true,
        onInstance = true,
        x = nil, y = nil,          -- set once the checklist has been dragged
        -- What the check counts. A reagent or buff that is not being tracked
        -- stays out of it whatever this says.
        items = {
            water = true, food = true, gem = true, intellect = true,
            runeT = true, runeP = true, powder = true,
        },
    },
    announce = {
        enabled = false,
        -- Where it is said, in a dungeon or raid and out in the world:
        -- "SAY", "YELL", "PARTY", "RAID" or "GROUP" (party or raid).
        channelInstance = "SAY",
        channelWorld = "SAY",
        text = "Your personal MageButler has opened a portal to {portal}. Tips are appreciated, complaints go straight to the gnome!",
        teleports = false,       -- say so for the player's own teleports as well
        teleportText = "{player} is teleporting to {portal}.",
        atStart = false,         -- in /say and /yell out in the world: say it at the click that starts the cast
        startText = "Opening a portal to {portal}.",
    },
    appearance = {
        theme = "Mage",            -- colour theme, one of Style.THEMES
        strata = "MEDIUM",     -- which layer of the interface the addon draws on
        panelAlpha = 0.92,
        pipClicks = true,          -- the two status lights on the orb take clicks
        glow = true,
        statusAnimations = true,
        autoClose = 0,             -- seconds before the menu closes by itself; 0 is never
        tooltips = true,           -- MageButler's own tooltips in play; Shift shows them anyway
    },
    keybinds = {},
}

local function DeepCopy(source)
    local copy = {}
    for key, value in pairs(source) do
        if type(value) == "table" then
            copy[key] = DeepCopy(value)
        else
            copy[key] = value
        end
    end
    return copy
end

--- Fills in keys missing from `target`; values of the wrong type are replaced.
local function ApplyDefaults(target, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(target[key]) ~= "table" then
                target[key] = {}
            end
            ApplyDefaults(target[key], value)
        elseif type(target[key]) ~= type(value) then
            target[key] = value
        end
    end
    return target
end

--- Earlier versions stored trade amounts as three presets (party, raid, other)
--- plus a per-class scale. A profile that changed those keeps its numbers,
--- worked out into the per-class table; an untouched one gets the standard
--- numbers. The old keys are removed either way.
local function MigrateTrade(profile)
    local trade = profile.trade
    if type(trade) ~= "table" then return end
    local presets, classes = trade.presets, trade.classes

    if type(presets) == "table" and type(trade.amounts) ~= "table" then
        local oldPresets = { party = Row(40, 20), raid = Row(20, 0), other = Row(20, 20) }
        local function Scale(class)
            local scale = type(classes) == "table" and classes[class] or nil
            local water = (class == "WARRIOR" or class == "ROGUE") and 0 or 1
            local food = 1
            local changed = false
            if type(scale) == "table" then
                if type(scale.water) == "number" and scale.water ~= water then water, changed = scale.water, true end
                if type(scale.food) == "number" and scale.food ~= food then food, changed = scale.food, true end
            end
            if trade.classAware == false and water == 0 then water, changed = 1, true end
            return water, food, changed
        end

        local customised = false
        for relation, old in pairs(oldPresets) do
            local preset = presets[relation]
            if type(preset) ~= "table" or preset.water ~= old.water or preset.food ~= old.food then
                customised = true
            end
        end
        for _, class in ipairs(Config.CLASSES) do
            local _, _, changed = Scale(class)
            if changed then customised = true end
        end

        if customised then
            local amounts = {}
            for relation, old in pairs(oldPresets) do
                local preset = presets[relation]
                local water = type(preset) == "table" and type(preset.water) == "number" and preset.water or old.water
                local food = type(preset) == "table" and type(preset.food) == "number" and preset.food or old.food
                amounts[relation] = { UNKNOWN = Row(water, food) }
                for _, class in ipairs(Config.CLASSES) do
                    local waterScale, foodScale = Scale(class)
                    amounts[relation][class] = Row(math.floor(water * waterScale + 0.5), math.floor(food * foodScale + 0.5))
                end
            end
            trade.amounts = amounts
        end
    end

    trade.presets, trade.classes, trade.classAware = nil, nil, nil
end

--- Keeps a number inside the range its slider allows. A value outside it can
--- only come from a damaged or hand-edited settings file, and some of them
--- (a UI scale of 0) would leave the orb unplaced.
local function Clamp(section, key, low, high, default)
    local value = section[key]
    if type(value) ~= "number" or value ~= value or value < low or value > high then
        section[key] = (type(value) == "number" and value == value)
            and math.min(high, math.max(low, value)) or default
    end
end

--- Called on a profile once the defaults are in. A valid profile is untouched.
local function Sanitise(profile, defaults)
    Clamp(profile.general, "uiScale", 0.6, 1.6, defaults.general.uiScale)
    Clamp(profile.radial, "radius", 50, 140, defaults.radial.radius)
    Clamp(profile.radial, "buttonSize", 28, 56, defaults.radial.buttonSize)
    Clamp(profile.radial, "gapX", 0, 40, defaults.radial.gapX)
    Clamp(profile.radial, "gapY", 0, 40, defaults.radial.gapY)
    Clamp(profile.radial, "columns", 1, 6, defaults.radial.columns)
    Clamp(profile.appearance, "panelAlpha", 0.5, 1, defaults.appearance.panelAlpha)
    Clamp(profile.appearance, "autoClose", 0, 30, defaults.appearance.autoClose)
    for _, name in ipairs({ "buffwatch", "readiness" }) do
        local section = profile[name]
        if type(section.x) ~= "number" or type(section.y) ~= "number" then
            section.x, section.y = nil, nil
        end
    end
    return profile
end

--- Settings that no longer exist are dropped, so a profile written by an
--- older version does not carry them around for ever.
---   * The inventory HUD was removed: its stored position, its per-counter
---     list and the two settings that drove it.
---   * "Accept lower ranks" became "Upgrade weaker ranks", and what used to
---     be switched off out of the box is now switched on. The old setting is
---     not carried over: a profile cannot say whether it held the old default
---     or a choice, and the old default is what let a weaker rank from another
---     Mage pass as everyone being buffed.
---   * One announcement channel became two, for dungeons and for the open
---     world. A channel already chosen is kept for both.
---
--- Those are safe to run on every login because the keys they clear are
--- written by nothing: once gone they stay gone. A setting that is still
--- live and has merely changed its default is a different matter, and is
--- handled by `Remaster` below.
local function DropRetired(profile)
    profile.hud = nil
    if type(profile.general) == "table" then
        profile.general.showHUD = nil
    end
    if type(profile.appearance) == "table" then
        profile.appearance.hudLabels = nil
    end
    if type(profile.buffwatch) == "table" then
        profile.buffwatch.acceptLowerRanks = nil
    end
    local announce = profile.announce
    if type(announce) == "table" and type(announce.channel) == "string" then
        if type(announce.channelInstance) ~= "string" then announce.channelInstance = announce.channel end
        if type(announce.channelWorld) ~= "string" then announce.channelWorld = announce.channel end
        announce.channel = nil
    end
end

--- Settings whose default changed, applied once to a profile that predates
--- the change.
---
--- `ApplyDefaults` writes every default into the saved profile the first
--- time it is loaded, so a new default never reaches a character that
--- already exists: it has to be cleared here first. But this runs on every
--- login, and these keys are live settings the player can set themselves,
--- so an unguarded clear would be a standing rule rather than a migration -
--- "Mana users only" could never be switched off again. `profile.schema` is
--- what makes it happen once.
---
--- The numbers are cleared only where the profile still holds the old
--- default exactly, so a figure the player chose is left alone. A boolean
--- cannot say whether it holds a choice or the old default, so it is
--- cleared outright, as "Accept lower ranks" was.
local SCHEMA = 3

local function Remaster(profile)
    if profile.schema == SCHEMA then return end
    local before = profile.schema or 1

    if before < 2 then
        -- Arcane Brilliance is raid-wide on this client, so one cast serves
        -- the whole raid: waiting for six players to need Intellect meant
        -- buffing a raid one at a time most of the time. Three now.
        -- Watching Warriors and Rogues only ever reported them as unbuffed.
        if type(profile.buffwatch) == "table" then
            if profile.buffwatch.raidThreshold == 6 then
                profile.buffwatch.raidThreshold = nil
            end
            if profile.buffwatch.manaUsersOnly == false then
                profile.buffwatch.manaUsersOnly = nil
            end
        end
        -- Forty water and twenty food is more than a run asks for and left
        -- the preparation check calling stocks short that were plainly fine.
        if type(profile.conjuring) == "table" then
            if profile.conjuring.waterTarget == 40 then profile.conjuring.waterTarget = nil end
            if profile.conjuring.foodTarget == 20 then profile.conjuring.foodTarget = nil end
        end
    end

    if before < 3 then
        -- Three accent colours became ten colour themes: the nearest of them.
        local look = profile.appearance
        if type(look) == "table" then
            local nearest = { violet = "Purple", frost = "Grey" }
            look.theme = nearest[look.accent] or look.theme
            look.accent = nil
        end
    end

    profile.schema = SCHEMA
end

function Config:Init()
    if type(MageButlerDB) ~= "table" then
        MageButlerDB = {}
    end
    local root = MageButlerDB
    root.version = 1
    if type(root.chars) ~= "table" then
        root.chars = {}
    end

    self.root = root
    self.key = (UnitName("player") or "Unknown") .. " - " .. (GetRealmName() or "Unknown")

    if type(root.chars[self.key]) ~= "table" then
        root.chars[self.key] = {}
    end
    MigrateTrade(root.chars[self.key])
    DropRetired(root.chars[self.key])
    Remaster(root.chars[self.key])
    MB.db = Sanitise(ApplyDefaults(root.chars[self.key], self.defaults), self.defaults)
end

function Config:ResetTradeAmounts()
    MB.db.trade.amounts = DeepCopy(self.defaults.trade.amounts)
    MB:Fire("SETTINGS_CHANGED", "trade")
end

--- Names of the other characters that have a stored profile.
function Config:GetOtherProfiles()
    local list = {}
    for key in pairs(self.root.chars) do
        if key ~= self.key then
            list[#list + 1] = key
        end
    end
    table.sort(list)
    return list
end

function Config:CopyFrom(key)
    local source = self.root.chars[key]
    if type(source) ~= "table" or key == self.key then return false end
    local copy = DeepCopy(source)
    MigrateTrade(copy)
    DropRetired(copy)
    Remaster(copy)
    self.root.chars[self.key] = copy
    MB.db = Sanitise(ApplyDefaults(copy, self.defaults), self.defaults)
    MB:Fire("SETTINGS_CHANGED", "all")
    return true
end

function Config:Reset()
    local fresh = DeepCopy(self.defaults)
    self.root.chars[self.key] = fresh
    MB.db = fresh
    MB:Fire("SETTINGS_CHANGED", "all")
end

function Config:ResetPositions()
    MB.db.orb.x, MB.db.orb.y = self.defaults.orb.x, self.defaults.orb.y
    -- Back to following the orb.
    MB.db.buffwatch.x, MB.db.buffwatch.y = nil, nil
    MB.db.readiness.x, MB.db.readiness.y = nil, nil
end
