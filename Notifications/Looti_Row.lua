-- Pooled notification frames and the contents of one notification.
local ADDON, L = ...

L.Rows = {}

local BACKDROP = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    tile = true,
    tileSize = 32,
}

local free = {}
local generation = 0

-- Crops the default border off an icon texture.
local ICON_ZOOM = 0.08

-- input: an item link, its equip location and its item level
-- output: true when the item beats what is equipped
-- Compares an item against the slots it could occupy.
local function IsUpgrade(itemLink, equipLoc, itemLevel)
    if not itemLevel or not equipLoc or equipLoc == "" then
        return false
    end

    local slots = L.Const.EQUIP_SLOTS[equipLoc]
    if not slots or not L.Compat.IsEquippableItem(itemLink) then
        return false
    end

    for _, slotID in ipairs(slots) do
        local equippedLevel = L.Compat.EquippedItemLevel(slotID)
        if not equippedLevel or itemLevel > equippedLevel then
            return true
        end
    end

    return false
end

-- input: an item quantity
-- output: the quantity suffix, empty for a single item
-- Formats a stack count for display.
local function QuantityText(quantity)
    if quantity and quantity > 1 then
        return "x" .. quantity
    end

    return ""
end

-- input: an item link
-- output: the bag count suffix, empty when the item is not in the bags
-- Formats how many of the item the player now carries.
local function BagCountText(itemLink, previewCount)
    local itemID = L.ItemCache.ItemID(itemLink)
    local count = previewCount or (itemID and C_Item.GetItemCount(itemID))
    if count and count > 0 then
        return "|cFFAAAAAA" .. L.Text.BAG_COUNT:format(count) .. "|r"
    end

    return ""
end

-- input: an item link
-- output: the crafting quality icon as inline markup, empty when the item has none
-- Reads the reagent or crafted quality by item id. Only Retail and Forever items
-- carry one; any error from a client that rejects the call is treated as none.
local function CraftingQualityText(itemLink)
    local tradeSkill = C_TradeSkillUI
    local itemID = L.ItemCache.ItemID(itemLink)
    if not (tradeSkill and itemID) then
        return ""
    end

    local info
    for _, getter in ipairs({ tradeSkill.GetItemReagentQualityInfo, tradeSkill.GetItemCraftedQualityInfo }) do
        local ok, result = pcall(getter, itemID)
        if ok and result then
            info = result
            break
        end
    end

    if not (info and info.iconChat) then
        return ""
    end

    return CreateAtlasMarkupWithAtlasSize(info.iconChat, nil, 1, nil, nil, nil, 0.5)
end

-- input: nothing
-- output: a notification frame with its text, icon and upgrade regions attached
-- Builds one frame and its regions, which are then reused for every notification.
local function BuildRow()
    local row = CreateFrame("Frame", nil, L.Anchor.frame, L.Compat.BACKDROP_TEMPLATE)

    row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.iconBorder = row:CreateTexture(nil, "ARTWORK", nil, -1)
    row.iconBorder:SetColorTexture(0, 0, 0, 1)

    row.upgrade = row:CreateTexture(nil, "ARTWORK")
    row.upgrade:SetTexture(L.Const.UPGRADE_ICON)

    row.star = row:CreateTexture(nil, "ARTWORK")
    row.star:SetTexture(L.Const.WATCH_ICON)

    row.highlight = row:CreateTexture(nil, "ARTWORK", nil, -8)
    row.highlight:SetAllPoints(row)

    -- Set before ApplyLayout, which decides whether the mouse is on.
    row:SetScript("OnEnter", function(self) L.Rows.OnEnter(self) end)
    row:SetScript("OnLeave", function(self) L.Rows.OnLeave(self) end)

    return row
end

-- input: a row and the badge textures to show, in order
-- output: nothing
-- Anchors the badges in order after the text, or in from the right edge when
-- the text is hidden, stepping past the icon when it is on that side.
local function PlaceBadges(row, badges)
    local config = LootiConfig
    local margin = L.Const.FRAME.MARGIN
    local iconOnRight = config.showIcon and config.iconDisplay == "RIGHT"
    local previous

    for _, badge in ipairs(badges) do
        badge:ClearAllPoints()

        if config.showText then
            local start = iconOnRight and row.icon or row.text
            badge:SetPoint("LEFT", previous or start, "RIGHT", margin, 0)
        elseif previous then
            badge:SetPoint("RIGHT", previous, "LEFT", -margin, 0)
        elseif iconOnRight then
            badge:SetPoint("RIGHT", row.icon, "LEFT", -margin, 0)
        else
            badge:SetPoint("RIGHT", row, "RIGHT", -margin, 0)
        end

        badge:Show()
        previous = badge
    end
end

-- input: a row
-- output: nothing
-- Sizes and anchors a row's regions from the current display settings.
local function ApplyLayout(row)
    local config = LootiConfig
    local margin = L.Const.FRAME.MARGIN
    local scale = config.notificationScale

    row:SetSize(L.Const.FRAME.NOTIFICATION_WIDTH * scale, L.Rows.Height())

    if config.displayBackground then
        L.Compat.SetBackdrop(row, BACKDROP, 0, 0, 0, config.backgroundAlpha)
    else
        L.Compat.SetBackdrop(row, nil)
    end

    row.text:ClearAllPoints()
    row.icon:ClearAllPoints()

    row.text:SetShown(config.showText)
    row.icon:SetShown(config.showIcon)
    row.iconBorder:SetShown(config.showIcon and config.iconZoom)

    -- Only the tooltip reads the mouse, and clicks still pass through to the world.
    -- SetPropagateMouseClicks is blocked in combat, so it is not used here.
    row:EnableMouse(config.showTooltip)
    row:SetMouseClickEnabled(false)
    row.upgrade:Hide()
    row.star:Hide()
    row.highlight:Hide()

    local iconSize = config.iconSize
    local initialMargin = iconSize + (margin * 2)

    if config.showText then
        local textMargin = 0
        if config.textDisplay == config.iconDisplay and config.showIcon then
            textMargin = config.iconDisplay == "LEFT" and initialMargin or -initialMargin
        end
        row.text:SetPoint(config.textDisplay, row, config.textDisplay, textMargin, 0)
        row.text:SetScale(scale)

        local font, size = GameFontHighlight:GetFont()
        if config.textFont ~= "DEFAULT" then
            font = config.textFont
        end
        local outline = config.textOutline ~= "NONE" and config.textOutline or ""
        -- A font from an addon that's since been removed fails to load (Retail
        -- raises an error, the rest return false); fall back to the game's so
        -- the text doesn't vanish.
        local ok, loaded = pcall(row.text.SetFont, row.text, font, size, outline)
        if not (ok and loaded) then
            row.text:SetFont(GameFontHighlight:GetFont(), size, outline)
        end
    end

    if config.showIcon then
        row.icon:SetSize(iconSize, iconSize)
        row.icon:SetAlpha(config.notificationAlpha)
        row.icon:SetScale(scale)

        local crop = config.iconZoom and ICON_ZOOM or 0
        row.icon:SetTexCoord(crop, 1 - crop, crop, 1 - crop)

        if config.showText then
            local modifier = config.iconDisplay == "LEFT" and -1 or 1
            local iconMargin = (iconSize + margin) * modifier
            row.icon:SetPoint(config.iconDisplay, row.text, config.iconDisplay, iconMargin, 0)
        else
            row.icon:SetPoint(config.iconDisplay, row, config.iconDisplay, 0, 0)
        end
    end

    row.iconBorder:ClearAllPoints()
    row.iconBorder:SetScale(scale)
    row.iconBorder:SetAlpha(config.notificationAlpha)
    row.iconBorder:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -1, 1)
    row.iconBorder:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 1, -1)

    row.upgrade:SetSize(iconSize / 2, iconSize / 2)
    row.upgrade:SetAlpha(config.notificationAlpha * 0.75)
    row.upgrade:SetScale(scale)

    row.star:SetSize(iconSize / 2, iconSize / 2)
    row.star:SetAlpha(config.notificationAlpha)
    row.star:SetScale(scale)

    local glow = L.Const.WATCH_HIGHLIGHT
    local glowAlpha = glow.alpha * config.notificationAlpha
    row.highlight:SetColorTexture(glow.red, glow.green, glow.blue, glowAlpha)
end

-- input: nothing
-- output: the height of one notification in pixels
-- Fits the icon and its margins, never below the default height, at the current scale.
function L.Rows.Height()
    local config = LootiConfig
    local iconHeight = config.iconSize + L.Const.FRAME.MARGIN * 2

    return math.max(L.Const.FRAME.NOTIFICATION_HEIGHT, iconHeight) * config.notificationScale
end

-- input: nothing
-- output: a row ready to be filled, and the generation it was acquired with
-- Takes a row from the pool or builds one, then stamps it.
function L.Rows.Acquire()
    local row = table.remove(free) or BuildRow()

    generation = generation + 1
    row.generation = generation

    ApplyLayout(row)
    row:Show()

    return row, generation
end

-- input: a row and the generation it was acquired with
-- output: nothing
-- Hides a row and returns it to the pool, ignoring an expiry from an earlier use.
function L.Rows.Release(row, atGeneration)
    if row.generation ~= atGeneration then
        return
    end

    row:Hide()
    row:ClearAllPoints()
    free[#free + 1] = row
end

-- input: a row, item data, and currency data
-- output: nothing
-- Writes one notification's text, icon, badges and highlight into a row.
function L.Rows.Fill(row, itemData, currencyData)
    local config = LootiConfig
    local text, icon, red, green, blue

    row.itemData, row.currencyData = itemData, currencyData
    local showUpgrade = false
    local watched = itemData and itemData.itemWatched

    if itemData then
        if config.colourByRarity then
            red, green, blue = L.Compat.QualityColor(itemData.itemRarity)
        else
            red, green, blue = 1, 1, 1
        end

        local parts = { itemData.itemName }

        local quality = config.showCraftingQuality and CraftingQualityText(itemData.itemLink) or ""
        if quality ~= "" then
            parts[1] = parts[1] .. quality
        end

        local quantity = config.showQuantity and QuantityText(itemData.itemQuantity) or ""
        if quantity ~= "" then
            parts[#parts + 1] = "|cFFFFFFFF" .. quantity .. "|r"
        end

        if config.showItemLevel and itemData.itemLevel then
            parts[#parts + 1] = "|cFFFFFFFF" .. L.Text.ITEM_LEVEL:format(itemData.itemLevel) .. "|r"
        end

        local bagCount = config.showBagCount and BagCountText(itemData.itemLink, itemData.previewBagCount) or ""
        if bagCount ~= "" then
            parts[#parts + 1] = bagCount
        end

        text = table.concat(parts, " ")
        icon = itemData.itemIcon

        showUpgrade = config.showItemLevelUpgradeIcon
            and IsUpgrade(itemData.itemLink, itemData.itemEquipLoc, itemData.itemLevel)
    else
        red, green, blue = 1, 1, 1
        if currencyData.quality and config.colourByRarity then
            red, green, blue = L.Compat.QualityColor(currencyData.quality)
        end

        text, icon = currencyData.text, currencyData.icon

        local quantity = config.showQuantity and QuantityText(currencyData.quantity) or ""
        if quantity ~= "" then
            text = text .. " |cFFFFFFFF" .. quantity .. "|r"
        end
    end

    if config.showText then
        row.text:SetTextColor(red, green, blue, config.notificationAlpha)
        row.text:SetText(text)
    end

    if config.showIcon then
        row.icon:SetTexture(icon)
    end

    local badges = {}
    if watched and config.watchlistStar then
        badges[#badges + 1] = row.star
    end
    if showUpgrade then
        badges[#badges + 1] = row.upgrade
    end
    PlaceBadges(row, badges)

    row.highlight:SetShown((watched and config.watchlistHighlight) and true or false)
end

-- input: a row
-- output: nothing
-- Shows the tooltip for the item or currency in a row; money has none.
function L.Rows.ShowTooltip(row)
    local itemData, currencyData = row.itemData, row.currencyData
    local currencyID = currencyData and currencyData.currencyID

    if not (itemData or currencyID) then
        return
    end

    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    if itemData then
        GameTooltip:SetHyperlink(itemData.itemLink)
    else
        GameTooltip:SetCurrencyByID(currencyID)
    end
    GameTooltip:Show()
end
