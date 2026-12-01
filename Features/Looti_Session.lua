-- The session tracker: every item looted on this character, with its vendor value,
-- and the money looted. Money is always counted; the tickbox only shows or hides it.
local ADDON, L = ...

L.Session = {}

local CLEAR_DIALOG = "LOOTI_SESSION_CLEAR"

-- The refresh arrow: an atlas on Retail and Forever, a file on the Classic clients.
local REFRESH_ATLAS = "UI-RefreshButton"
local REFRESH_TEXTURE = "Interface\\Buttons\\UI-RefreshButton"
local REFRESH_SIZE = 16
local MINIMISE_TEXTURE = "Interface\\Buttons\\UI-MinusButton-Up"
-- The stopwatch's own pause and play icons.
local PAUSE_TEXTURE = "Interface\\TimeManager\\PauseButton"
local RESUME_TEXTURE = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up"
local MAXIMISE_TEXTURE = "Interface\\Buttons\\UI-PlusButton-Up"

-- The minimised bar: just the value and a maximise button, where the window's
-- top edge was and, until it is resized, as wide.
local BAR_HEIGHT = 30
-- The bar can be dragged wider or narrower at its corner, but not taller.
local BAR_MIN_WIDTH = 140
local BAR_MAX_WIDTH = 800
local SIZE_GRIP = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-"
local BAR_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
}

-- Where the close cross and the title sit. Without the border only the
-- background shows, which starts 8 pixels inside the frame, so both come in.
local CLOSE_OFFSET = { border = -2, bare = -4 }
local TITLE_OFFSET = { border = 12, bare = 2 }

-- How fast the window fades, in opacity per second.
local FADE_SPEED = 2

-- Space under the total, before its hairline, and under the money tickbox.
local TOTAL_GAP = 6
local TICKBOX_GAP = 10

-- How the list can be sorted, each highest first: the key of an entry to compare.
local SORT_KEYS = { total = "value", unit = "unitPrice", quantity = "count", rarity = "rarity" }
local SORT_ORDER = { "total", "unit", "quantity", "rarity" }

-- Drives the fade while the window is open. Our own frame, so nothing is left
-- on the AceGUI frame when it goes back to AceGUI.
local fader = CreateFrame("Frame")
local idle = 0

local window
local totalLabel
local scroll
local titleButtons
local bar

-- input: nothing
-- output: the session's entries sorted by vendor value, highest first
-- Puts the looted items into the order the window lists them.
local function SortedEntries()
    local entries = {}

    for itemID, entry in pairs(LootiSession.items) do
        -- Hides items with no vendor value.
        if entry.value > 0 then
            -- Rarity is unknown until the client has the item; those sort last.
            local _, _, rarity = L.Compat.GetItemInfo(itemID)
            entries[#entries + 1] = {
                itemID = itemID,
                count = entry.count,
                value = entry.value,
                unitPrice = entry.value / entry.count,
                rarity = rarity or -1,
            }
        end
    end

    local key = SORT_KEYS[LootiSession.sortBy] or SORT_KEYS.total
    table.sort(entries, function(a, b)
        if a[key] ~= b[key] then
            return a[key] > b[key]
        end
        return a.itemID < b.itemID
    end)

    return entries
end

-- input: nothing
-- output: the total line, "Value: 12g 30s", money included when ticked, and
--         marked when recording is paused
-- Adds up the session for the window and the minimised bar.
local function TotalText()
    local total = LootiSession.includeMoney and LootiSession.money or 0
    for _, entry in ipairs(SortedEntries()) do
        total = total + entry.value
    end

    local text = L.Text.SESSION_TOTAL:format(C_CurrencyInfo.GetCoinTextureString(total))
    if LootiSession.paused then
        text = text .. " " .. L.Text.SESSION_PAUSED
    end

    return text
end

-- input: nothing
-- output: nothing
-- Rebuilds the list and the total in the open window, or the total on the bar.
local function Refresh()
    if bar and bar:IsShown() then
        bar.text:SetText(TotalText())
    end

    if not window then
        return
    end

    scroll:PauseLayout()
    scroll:ReleaseChildren()

    local entries = SortedEntries()

    if LootiSession.includeMoney then
        local money = L.AceGUI:Create("Label")
        money:SetText(L.Text.SESSION_MONEY:format(C_CurrencyInfo.GetCoinTextureString(LootiSession.money)))
        money:SetFullWidth(true)
        scroll:AddChild(money)
    end

    for _, entry in ipairs(entries) do
        local suffix = " x" .. entry.count .. "  " .. C_CurrencyInfo.GetCoinTextureString(entry.value)
        local _, label = L.UI.ItemRow(scroll, entry.itemID, suffix)
        label:SetRelativeWidth(0.85)
    end

    if #entries == 0 then
        local empty = L.AceGUI:Create("Label")
        empty:SetText(L.Text.SESSION_EMPTY)
        empty:SetFullWidth(true)
        scroll:AddChild(empty)
    end

    totalLabel:SetText(TotalText())

    scroll:ResumeLayout()
    scroll:DoLayout()
end

-- input: an item link and the quantity looted
-- output: nothing
-- Adds one loot to the session, valued at the item's vendor price. Items that
-- can't be sold, such as quest items, are left out.
function L.Session.Record(link, quantity)
    local itemID = L.ItemCache.ItemID(link)
    if not itemID or LootiSession.paused then
        return
    end

    quantity = quantity or 1
    local sellPrice = select(11, L.Compat.GetItemInfo(link)) or 0
    if sellPrice <= 0 then
        return
    end

    local entry = LootiSession.items[itemID] or { count = 0, value = 0 }
    entry.count = entry.count + quantity
    entry.value = entry.value + sellPrice * quantity
    LootiSession.items[itemID] = entry

    Refresh()
end

-- input: a copper amount
-- output: nothing
-- Adds looted money to the session.
function L.Session.RecordMoney(copper)
    if LootiSession.paused then
        return
    end

    LootiSession.money = LootiSession.money + copper
    Refresh()
end

-- input: nothing
-- output: nothing
-- Empties the session after the player confirms, and starts recording again.
function L.Session.Clear()
    L.Popup.Confirm(CLEAR_DIALOG, L.Text.SESSION_CLEAR_TITLE, L.Text.SESSION_CLEAR_MESSAGE, function()
        wipe(LootiSession.items)
        LootiSession.money = 0
        L.Session.SetPaused(false)
    end)
end

-- input: true to stop recording loot, false to record again
-- output: nothing
-- Pauses or resumes the session, and shows which on the pause button and total.
function L.Session.SetPaused(paused)
    LootiSession.paused = paused
    if titleButtons then
        titleButtons.pause:SetNormalTexture(paused and RESUME_TEXTURE or PAUSE_TEXTURE)
    end
    Refresh()
end

-- input: nothing
-- output: the close cross, new session, pause and minimise buttons
-- Builds the title bar buttons once. They are our own frames, shared by each
-- session window, because AceGUI hands its frames on to other addons.
local function TitleButtons()
    if titleButtons then
        return titleButtons
    end

    local close = CreateFrame("Button", nil, UIParent, "UIPanelCloseButton")
    close:SetScript("OnClick", L.Session.Close)

    local minimise = CreateFrame("Button", nil, UIParent)
    minimise:SetSize(REFRESH_SIZE, REFRESH_SIZE)
    minimise:SetNormalTexture(MINIMISE_TEXTURE)
    minimise:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    minimise:SetScript("OnClick", L.Session.Minimise)

    local reset = CreateFrame("Button", nil, UIParent)
    reset:SetSize(REFRESH_SIZE, REFRESH_SIZE)
    local icon = reset:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(REFRESH_ATLAS) then
        icon:SetAtlas(REFRESH_ATLAS)
    else
        icon:SetTexture(REFRESH_TEXTURE)
    end
    reset:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    reset:SetScript("OnClick", L.Session.Clear)
    reset:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L.Text.BUTTON_NEW_SESSION)
        GameTooltip:Show()
    end)
    reset:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    local pause = CreateFrame("Button", nil, UIParent)
    pause:SetSize(REFRESH_SIZE, REFRESH_SIZE)
    pause:SetNormalTexture(LootiSession.paused and RESUME_TEXTURE or PAUSE_TEXTURE)
    pause:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    pause:SetScript("OnClick", function(self)
        L.Session.SetPaused(not LootiSession.paused)
        self:GetScript("OnEnter")(self)
    end)
    pause:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(LootiSession.paused and L.Text.BUTTON_RESUME_SESSION or L.Text.BUTTON_PAUSE_SESSION)
        GameTooltip:Show()
    end)
    pause:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    titleButtons = { close = close, reset = reset, pause = pause, minimise = minimise }

    return titleButtons
end

-- input: the session window, or nil to put the buttons away
-- output: nothing
-- Pins the title bar buttons to the window's top right.
local function AttachTitleButtons(target)
    local buttons = TitleButtons()
    for _, button in pairs(buttons) do
        button:SetParent(target and target.frame or UIParent)
        button:ClearAllPoints()
        button:SetShown(target ~= nil)
    end

    if target then
        local offset = CLOSE_OFFSET[LootiConfig.sessionBorder and "border" or "bare"]
        buttons.close:SetPoint("TOPRIGHT", target.frame, "TOPRIGHT", offset, offset)
        buttons.reset:SetPoint("RIGHT", buttons.close, "LEFT", -2, 0)
        buttons.pause:SetPoint("RIGHT", buttons.reset, "LEFT", -4, 0)
        buttons.minimise:SetPoint("RIGHT", buttons.pause, "LEFT", -4, 0)
        for _, button in pairs(buttons) do
            button:SetFrameLevel(target.frame:GetFrameLevel() + 5)
        end
    end
end

-- input: a container and a height in pixels
-- output: nothing
-- Adds a full width band of empty space.
local function Gap(parent, height)
    local gap = L.AceGUI:Create("SimpleGroup")
    gap:SetFullWidth(true)
    gap:SetAutoAdjustHeight(false)
    gap:SetHeight(height)
    parent:AddChild(gap)
end

-- input: a window frame and whether to show the Blizzard border
-- output: nothing
-- Shows or hides the dialog border and the title header around a window.
-- Without them the title moves down onto the background.
local function ShowBorder(frame, shown)
    frame:SetBackdropBorderColor(1, 1, 1, shown and 1 or 0)
    -- The header art is the only texture AceGUI draws on the frame's OVERLAY
    -- layer. Its middle piece, pinned to the frame's top, also places the title.
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "Texture" and region:GetDrawLayer() == "OVERLAY" then
            region:SetShown(shown)
            local point, relativeTo = region:GetPoint()
            if point == "TOP" and relativeTo == frame then
                region:SetPoint("TOP", 0, TITLE_OFFSET[shown and "border" or "bare"])
            end
        end
    end
end

-- input: nothing
-- output: nothing
-- Applies the background opacity and border from the settings to the open window.
function L.Session.ApplyLook()
    -- The bar follows the same settings; its edge counts as the border.
    if bar then
        bar:SetBackdropColor(0, 0, 0, LootiConfig.sessionBackgroundAlpha)
        bar:SetBackdropBorderColor(1, 1, 1, LootiConfig.sessionBorder and 1 or 0)
    end

    if not window then
        return
    end

    window.frame:SetBackdropColor(0, 0, 0, LootiConfig.sessionBackgroundAlpha)
    ShowBorder(window.frame, LootiConfig.sessionBorder)
    AttachTitleButtons(window)
end

-- input: the fader frame and the seconds since the last frame
-- output: nothing
-- Fades the window, or the bar when minimised, once the mouse has been away for
-- the set time, and brings it back as soon as the mouse is over it.
local function Fade(_, elapsed)
    local frame = window and window.frame or bar
    if not frame then
        return
    end

    if not LootiConfig.sessionFade or frame:IsMouseOver() then
        idle = 0
        frame:SetAlpha(1)
        return
    end

    idle = idle + elapsed
    if idle >= LootiConfig.sessionFadeDelay then
        frame:SetAlpha(math.max(LootiConfig.sessionFadeAlpha, frame:GetAlpha() - FADE_SPEED * elapsed))
    end
end

-- input: nothing
-- output: true while the session window is open
-- Reports whether the session window is on screen.
function L.Session.IsOpen()
    return window ~= nil
end

-- input: nothing
-- output: the minimised bar, built on first use
-- Builds the bar: the session's value and a maximise button.
-- It is dragged by itself and saves where it was left.
local function Bar()
    if bar then
        return bar
    end

    bar = CreateFrame("Frame", "LootiSessionBar", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    bar:SetHeight(BAR_HEIGHT)
    bar:SetFrameStrata("MEDIUM")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetBackdrop(BAR_BACKDROP)
    bar:SetScript("OnDragStart", bar.StartMoving)
    -- Moving the bar moves the window too: they share one saved place.
    bar:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local saved = LootiSession.window
        saved.left = self:GetLeft()
        if LootiConfig.sessionExpand == "up" then
            saved.top = self:GetBottom() + (saved.height or L.Const.FRAME.SESSION_HEIGHT)
        else
            saved.top = self:GetTop()
        end
    end)

    bar:SetResizable(true)
    bar:SetResizeBounds(BAR_MIN_WIDTH, BAR_HEIGHT, BAR_MAX_WIDTH, BAR_HEIGHT)

    -- The corner grip sizes from the right edge only, so the height stays put.
    local grip = CreateFrame("Button", nil, bar)
    grip:SetSize(12, 12)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture(SIZE_GRIP .. "Up")
    grip:SetHighlightTexture(SIZE_GRIP .. "Highlight")
    grip:SetPushedTexture(SIZE_GRIP .. "Down")
    grip:SetScript("OnMouseDown", function()
        bar:StartSizing("RIGHT")
    end)
    grip:SetScript("OnMouseUp", function()
        bar:StopMovingOrSizing()
        LootiSession.barWidth = bar:GetWidth()
    end)
    bar.grip = grip

    bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bar.text:SetPoint("LEFT", 10, 0)

    local maximise = CreateFrame("Button", nil, bar)
    maximise:SetSize(REFRESH_SIZE, REFRESH_SIZE)
    maximise:SetPoint("RIGHT", -16, 0)
    maximise:SetNormalTexture(MAXIMISE_TEXTURE)
    maximise:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    maximise:SetScript("OnClick", L.Session.Maximise)
    bar.maximise = maximise

    return bar
end

-- input: nothing
-- output: nothing
-- Shows the minimised bar along the top of where the window sits, or along its
-- bottom when the window opens upwards from the bar, with the session's value.
local function ShowBar()
    local frame = Bar()
    local saved = LootiSession.window
    frame:SetWidth(LootiSession.barWidth or saved.width or L.Const.FRAME.SESSION_WIDTH)
    frame:ClearAllPoints()
    if saved.top and saved.left then
        local top = saved.top
        if LootiConfig.sessionExpand == "up" then
            top = top - (saved.height or L.Const.FRAME.SESSION_HEIGHT) + BAR_HEIGHT
        end
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.left, top)
    else
        frame:SetPoint("CENTER")
    end
    frame:SetAlpha(1)
    frame:Show()
    L.Session.ApplyLook()
    idle = 0
    fader:SetScript("OnUpdate", Fade)
    Refresh()
end

-- input: nothing
-- output: nothing
-- Opens the session window: a close cross, new session and minimise buttons in
-- the title bar, then the total and the money tickbox above a scrolling list
-- that stretches to the bottom as the window is resized.
local function OpenWindow()
    if window then
        return
    end

    local AceGUI = L.AceGUI

    window = L.UI.Window(L.Text.SESSION_TITLE, nil,
        L.Const.FRAME.SESSION_WIDTH, L.Const.FRAME.SESSION_HEIGHT, function(self)
            window, totalLabel, scroll = nil, nil, nil
            AttachTitleButtons(nil)
            fader:SetScript("OnUpdate", nil)
            -- Put the frame back as AceGUI made it, for whoever uses it next.
            self.frame:SetAlpha(1)
            self.frame:SetBackdropColor(0, 0, 0, 1)
            ShowBorder(self.frame, true)
            AceGUI:Release(self)
        end, LootiSession.window)
    L.Session.ApplyLook()
    idle = 0
    fader:SetScript("OnUpdate", Fade)

    totalLabel = AceGUI:Create("Label")
    totalLabel:SetFullWidth(true)
    totalLabel:SetFontObject(GameFontHighlightLarge)
    window:AddChild(totalLabel)
    Gap(window, TOTAL_GAP)

    -- An AceGUI heading with no text is a plain hairline.
    local rule = AceGUI:Create("Heading")
    rule:SetText("")
    rule:SetFullWidth(true)
    window:AddChild(rule)

    local sortNames = {
        total = L.Text.SORT_TOTAL, unit = L.Text.SORT_UNIT,
        quantity = L.Text.SORT_QUANTITY, rarity = L.Text.SORT_RARITY,
    }
    local sortBy = SORT_KEYS[LootiSession.sortBy] and LootiSession.sortBy or "total"
    L.UI.Select(window, L.Text.LABEL_SESSION_SORT, sortBy, sortNames, SORT_ORDER, function(value)
        LootiSession.sortBy = value
        Refresh()
    end):SetRelativeWidth(0.5)

    local moneyBox = L.UI.Toggle(window, L.Text.LABEL_SESSION_MONEY, LootiSession.includeMoney, function(value)
        LootiSession.includeMoney = value
        Refresh()
    end)
    moneyBox:SetRelativeWidth(0.5)

    Gap(window, TICKBOX_GAP)

    scroll = L.UI.Scroll(window)

    Refresh()
end

-- input: nothing
-- output: nothing
-- Opens the session as it was last left: the window, or the minimised bar.
-- Remembered between logins, so it comes back at the next one.
function L.Session.Open()
    LootiSession.shown = true
    if LootiSession.minimised then
        ShowBar()
    else
        OpenWindow()
    end
end

-- input: nothing
-- output: nothing
-- Closes the window or bar, so it stays closed at the next login.
function L.Session.Close()
    LootiSession.shown = false
    if window then
        window:Hide()
    end
    if bar then
        bar:Hide()
        fader:SetScript("OnUpdate", nil)
    end
end

-- input: nothing
-- output: nothing
-- Shrinks the window to the bar.
function L.Session.Minimise()
    LootiSession.minimised = true
    if window then
        -- AceGUI only saves the place after a drag, so take it now for the bar.
        LootiSession.window.top, LootiSession.window.left = window.frame:GetTop(), window.frame:GetLeft()
        window:Hide()
    end
    ShowBar()
end

-- input: nothing
-- output: nothing
-- Opens the window again from the bar.
function L.Session.Maximise()
    LootiSession.minimised = false
    if bar then
        bar:Hide()
        fader:SetScript("OnUpdate", nil)
    end
    OpenWindow()
end

-- Brings the session back at login if it was open at logout.
fader:RegisterEvent("PLAYER_LOGIN")
fader:SetScript("OnEvent", function()
    if LootiSession.shown then
        L.Session.Open()
    end
end)

-- The settings panel button and /lootisession both open the window.
L.Actions.openSession = L.Session.Open

SLASH_LOOTISESSION1 = "/lootisession"
SlashCmdList["LOOTISESSION"] = L.Session.Open
