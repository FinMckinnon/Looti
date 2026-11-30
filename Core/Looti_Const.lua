-- Fixed tables: frame sizes, equipment slots, item categories and rarity names.
local ADDON, L = ...

L.Const = {}

L.Const.FRAME = {
    NOTIFICATION_WIDTH = 300,
    NOTIFICATION_HEIGHT = 35,
    PANEL_WIDTH = 480,
    PANEL_HEIGHT = 675,
    EDITOR_WIDTH = 600,
    EDITOR_HEIGHT = 675,
    SESSION_WIDTH = 360,
    SESSION_HEIGHT = 300,
    MARGIN = 5,
}

L.Const.UPGRADE_ICON = "Interface\\AddOns\\Looti\\Media\\green_up_arrow_icon.tga"

-- Watchlist star (raid target 1), sound (SOUNDKIT.RAID_WARNING), the player's
-- own sound that replaces it, and highlight colour.
L.Const.WATCH_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"
L.Const.WATCH_SOUND = 8959
L.Const.WATCH_SOUND_FILE = "Interface\\AddOns\\Looti\\Sounds\\watchlist.mp3"
L.Const.WATCH_HIGHLIGHT = { red = 1, green = 0.82, blue = 0, alpha = 0.3 }

-- Every font the game ships on all of Looti's clients, in the order listed,
-- with its name. DEFAULT is the game's own text font, which follows the
-- client's language; the others show some letters as boxes in some languages.
local GAME_FONTS = {
    { "DEFAULT", L.Text.FONT_DEFAULT },
    { "Fonts\\FRIZQT__.TTF", L.Text.FONT_FRIZ },
    { "Fonts\\FRIZQT___CYR.TTF", L.Text.FONT_FRIZ_CYR },
    { "Fonts\\ARIALN.TTF", L.Text.FONT_ARIAL_NARROW },
    { "Fonts\\skurri.ttf", L.Text.FONT_SKURRI },
    { "Fonts\\SKURRI_CYR.TTF", L.Text.FONT_SKURRI_CYR },
    { "Fonts\\MORPHEUS.TTF", L.Text.FONT_MORPHEUS },
    { "Fonts\\MORPHEUS_CYR.TTF", L.Text.FONT_MORPHEUS_CYR },
    { "Fonts\\K_Pagetext.TTF", L.Text.FONT_K_PAGETEXT },
    { "Fonts\\K_Damage.ttf", L.Text.FONT_K_DAMAGE },
    { "Fonts\\2002.TTF", L.Text.FONT_2002 },
    { "Fonts\\ARHei.ttf", L.Text.FONT_AR_HEI },
    { "Fonts\\ARKai_C.TTF", L.Text.FONT_AR_KAI_C },
    { "Fonts\\ARKai_T.TTF", L.Text.FONT_AR_KAI_T },
    { "Fonts\\bHEI00M.TTF", L.Text.FONT_HEI },
    { "Fonts\\bHEI01B.TTF", L.Text.FONT_HEI_BOLD },
    { "Fonts\\bKAI00M.TTF", L.Text.FONT_KAI },
    { "Fonts\\BLEI00D.TTF", L.Text.FONT_LEI },
}

-- The font setting's choices, keyed by path, and their order.
L.Const.FONT_NAMES = {}
L.Const.FONT_ORDER = {}
for _, font in ipairs(GAME_FONTS) do
    L.Const.FONT_NAMES[font[1]] = font[2]
    L.Const.FONT_ORDER[#L.Const.FONT_ORDER + 1] = font[1]
end

-- input: nothing
-- output: nothing
-- Adds fonts other addons share through LibSharedMedia, when one has it loaded,
-- after the game's own. Run as the settings open, so late ones are caught too.
function L.Const.AddSharedFonts()
    local media = LibStub("LibSharedMedia-3.0", true)
    if not media then
        return
    end

    for _, name in ipairs(media:List("font")) do
        local path = media:Fetch("font", name)
        if path and not L.Const.FONT_NAMES[path] then
            L.Const.FONT_NAMES[path] = name
            L.Const.FONT_ORDER[#L.Const.FONT_ORDER + 1] = path
        end
    end
end

-- Rarity names in the client's language.
L.Const.RARITY_NAMES = {
    [0] = ITEM_QUALITY0_DESC,
    [1] = ITEM_QUALITY1_DESC,
    [2] = ITEM_QUALITY2_DESC,
    [3] = ITEM_QUALITY3_DESC,
    [4] = ITEM_QUALITY4_DESC,
    [5] = ITEM_QUALITY5_DESC,
}

-- Equipment slots an item type can occupy. Rings and trinkets have two.
L.Const.EQUIP_SLOTS = {
    INVTYPE_HEAD = { 1 },
    INVTYPE_NECK = { 2 },
    INVTYPE_SHOULDER = { 3 },
    INVTYPE_BODY = { 4 },
    INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 },
    INVTYPE_FEET = { 8 },
    INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 },
    INVTYPE_TRINKET = { 13, 14 },
    INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16 },
    INVTYPE_SHIELD = { 17 },
    INVTYPE_2HWEAPON = { 16 },
    INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 16 },
    INVTYPE_THROWN = { 16 },
    INVTYPE_RANGEDRIGHT = { 16 },
    INVTYPE_RELIC = { 16 },
}

-- classID values the filter categories match on.
L.Const.CLASS_CONSUMABLE = 0
L.Const.CLASS_GEM = 3
L.Const.CLASS_TRADE_GOODS = 7
L.Const.CLASS_RECIPE = 9
L.Const.CLASS_KEY = 13
L.Const.CLASS_MISC = 15
L.Const.CLASS_GLYPH = 16
L.Const.CLASS_TOKEN = 18
L.Const.CLASS_PROFESSION = 19

-- bindType values the filter categories match on.
L.Const.BIND_ON_EQUIP = 1
L.Const.BIND_ON_PICKUP = 2
L.Const.BIND_QUEST = 4

L.Const.CATEGORY_LABELS = {
    BoE = L.Text.CATEGORY_BOE,
    BoP = L.Text.CATEGORY_BOP,
    QuestItems = L.Text.CATEGORY_QUEST,
    Consumables = L.Text.CATEGORY_CONSUMABLES,
    Gear = L.Text.CATEGORY_GEAR,
    CraftingMats = L.Text.CATEGORY_CRAFTING,
    Miscellaneous = L.Text.CATEGORY_MISC,
}

-- Order the categories are listed in, so the filter editor is stable.
L.Const.CATEGORY_ORDER = {
    "BoE", "BoP", "QuestItems", "Consumables", "CraftingMats", "Gear", "Miscellaneous",
}

L.Const.FILTER_LISTS = { "whitelist", "blacklist", "watchlist" }
