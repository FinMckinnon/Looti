-- Settings panel, notification rows and watchlist checks against the mock client.
-- Run from the addon folder: node tests/run.js tests/ui.lua .
local M = dofile("tests/mocks.lua")
local check, allFrames, played = M.check, M.allFrames, M.played
local layouts, released, AceGUI = M.layouts, M.released, M.AceGUI
local LinkFor = M.LinkFor
local strings = dofile("tests/strings.lua").enUS
local L = M.LoadAddon(strings)

local function Find(w, pred, out)
    out = out or {}
    if pred(w) then out[#out + 1] = w end
    for _, c in ipairs(w.children or {}) do Find(c, pred, out) end
    return out
end

print("Settings panel")
LootiConfig.notificationFrameX, LootiConfig.notificationFrameY = 120, -40
L.Panel.Open()
local window
check(L.Panel.IsOpen(), "panel opens")

L.Panel.Close()
local created = {}
local realCreate = AceGUI.Create
AceGUI.Create = function(self, kind) local w = realCreate(self, kind); created[#created + 1] = w; return w end
L.Panel.Open()
window = created[1]
check(window.type == "Frame", "window is an AceGUI Frame")
check(window.statusBar.shown == false and window.closeButton.shown == false, "status bar and Close button hidden")
local bottom = window.content.points[#window.content.points]
check(bottom[1] == "BOTTOMRIGHT" and bottom[3] == 16, "content bottom moved down to 16px")
check(window.content.height == 675 - 27 - 16, "content height recorded as " .. tostring(window.content.height))
local tabGroup = window.children[1]
local footer = window.children[2]
check(tabGroup.height == 632 - 32, "tab group height " .. tostring(tabGroup.height))
check(footer.layout == "LootiCentredRow" and #footer.children == 3, "footer uses centred row with 3 buttons")

-- run the centred layout on the footer
for _, b in ipairs(footer.children) do b.frame.w, b.frame.h = b.width, 24 end
footer.content.width = 446
local finishedHeight
footer.LayoutFinished = function(_, _, h) finishedHeight = h end
layouts["LootiCentredRow"](footer.content, footer.children)
local xs = {}
for _, b in ipairs(footer.children) do xs[#xs + 1] = b.frame.points[1][4] end
check(xs[1] == 35 and xs[2] == 163 and xs[3] == 291, "buttons centred at x = " .. table.concat(xs, ", "))
check(finishedHeight == 24, "footer reports its height")

-- General tab: reset buttons side by side
tabGroup:SelectTab("general")
local scroll = tabGroup.children[1]
local resetButtons = Find(scroll, function(w) return w.type == "Button" and (w.text == L.Text.BUTTON_RESET or w.text == L.Text.BUTTON_RESET_POSITION) end)
check(#resetButtons == 2 and resetButtons[1].relWidth == 0.5 and resetButtons[2].relWidth == 0.5, "Reset all and Reset position share a row")
resetButtons[2]:Fire("OnClick")
check(LootiConfig.notificationFrameX == 0 and LootiConfig.notificationFrameY == 0, "Reset position saves the default position")
local anchorPoint = L.Anchor.frame.points[1]
check(anchorPoint and anchorPoint[4] == 0 and anchorPoint[5] == 0, "anchor frame moved to the centre")


-- Rarity slider: plain label, coloured name underneath that follows the slider
tabGroup:SelectTab("general")
scroll = tabGroup.children[1]
local slider = Find(scroll, function(w) return w.type == "Slider" end)[1]
local raritySection = Find(scroll, function(w) return w.title == L.Text.GROUP_MINIMUM_RARITY end)[1]
local nameLabel = raritySection.children[#raritySection.children]
check(slider.label == L.Text.LABEL_MINIMUM_RARITY, "rarity slider label is plain: " .. tostring(slider.label))
check(nameLabel.type == "Label" and nameLabel.justify == "CENTER", "coloured name label sits centred under the slider")
check(nameLabel.text == L.Const.RARITY_NAMES[LootiConfig.notificationThreshold], "name matches the current rarity: " .. tostring(nameLabel.text))
slider:Fire("OnValueChanged", 3)
check(nameLabel.text == ITEM_QUALITY3_DESC and nameLabel.color[1] == 0.3, "moving the slider to 3 shows Rare in its colour")

-- Every tab builds without errors
for _, tab in ipairs(L.SchemaTabs) do
    local ok, err = pcall(tabGroup.SelectTab, tabGroup, tab.value)
    check(ok, "tab '" .. tab.value .. "' builds" .. (ok and "" or (": " .. tostring(err))))
end

-- Filters tab: three list sections, watchlist toggles inside the watchlist section
tabGroup:SelectTab("filters")
scroll = tabGroup.children[1]
check(#scroll.children == 3, "filters tab has 3 sections")
local watchSection = scroll.children[3]
check(watchSection.title == L.Text.LIST_WATCHLIST, "third section is the watchlist")
local edit = Find(watchSection, function(w) return w.type == "Button" end)[1]
check(edit and not edit.disabled, "watchlist Edit button present")
local toggles = Find(watchSection, function(w) return w.type == "CheckBox" end)
check(#toggles == 4, "watchlist section has sound, mute in raid, star and highlight toggles")
check(toggles[1].label == L.Text.LABEL_WATCH_SOUND and toggles[1].value == true, "sound toggle defaults on")
toggles[1]:Fire("OnValueChanged", false)
L.Panel.Save()
check(L.Panel.IsOpen(), "Save leaves the window open")
check(LootiConfig.watchlistSound == false, "Save writes the watchlist toggle")
LootiConfig.watchlistSound = true

L.Panel.Close()
check(window.statusBar.shown and window.closeButton.shown, "bottom bar restored before release")
check(window.content.points[#window.content.points][3] == 40, "content bottom restored to 40px")
check(released[#released] == window, "window released after close")


print("Move notification area")
check(L.Anchor.frame.mouse == false, "notification area ignores the mouse outside move mode")
created = {}
L.Panel.Open()
local moveWindow = created[1]
local moveTabs = moveWindow.children[1]
moveTabs:SelectTab("layout")
local moveButton = Find(moveTabs.children[1], function(w) return w.type == "Button" and w.text == L.Text.BUTTON_MOVE_ANCHOR end)[1]
local ok, err = pcall(moveButton.Fire, moveButton, "OnClick")
check(ok, "clicking Move runs without error " .. tostring(err or ""))
check(L.Panel.IsOpen(), "settings window stays open")
check(L.Anchor.IsMoveMode(), "anchor in move mode")
L.Anchor.SetMoveMode(false)

print("Item data")
local captured = {}
local realAdd = L.Queue.Add
L.Queue.Add = function(item, money) captured[#captured + 1] = item or money end
local function present(id, forced)
    captured = {}
    L.Events.Present(LinkFor(id), 1, forced)
    return captured[1]
end
LootiConfig.notificationThreshold = 0
check(present(1001).itemLevel == nil, "junk has no item level")
check(present(1002).itemLevel == nil, "Tigerseye (gem) has no item level")
check(present(1003).itemLevel == 639, "gear uses its real level (639, base 580)")
LootiConfig.notificationThreshold = 2
check(present(1004) == nil, "grey item below threshold hidden")
LootiFilters.watchlist.items[1004] = true
local watchedGrey = present(1004)
check(watchedGrey and watchedGrey.itemWatched, "watched grey item shows and is flagged")
LootiFilters.blacklist.items[1005] = true
check(present(1005) == nil, "blacklisted item hidden")
LootiFilters.watchlist.items[1005] = true
check(present(1005) ~= nil, "watched item shows even when blacklisted")
check(present(1002, true).itemWatched, "preview can force the watched state")
check(present(1002).itemWatched == false, "unwatched item not flagged")
LootiConfig.notificationThreshold = 0

print("Rows")
local gear = present(1003, true)
local row = L.Rows.Acquire()
L.Rows.Fill(row, gear, nil)
check(row.text.text == "Sword |cFFFFFFFF(Lvl 639)|r", "text has no stray spaces: " .. row.text.text)
check(row.star.shown and row.upgrade.shown and row.highlight.shown, "star, upgrade arrow and highlight shown")
M.unusable[1003] = true
local unusable = L.Rows.Acquire(); L.Rows.Fill(unusable, gear, nil)
check(not unusable.upgrade.shown, "no upgrade arrow on gear this class cannot use")
M.unusable[1003] = nil
check(row.star.points[1][2] == row.text and row.star.points[1][3] == "RIGHT", "star sits after the text")
check(row.upgrade.points[1][2] == row.star, "upgrade arrow sits after the star")
check(row.highlight.color and row.highlight.color[1] == 1, "highlight tinted gold")

local junk = present(1001)
L.Rows.Fill(L.Rows.Acquire(), junk, nil)
local row2 = L.Rows.Acquire()
L.Rows.Fill(row2, junk, nil)
check(row2.text.text == "Broken Fang", "junk text is just the name: '" .. row2.text.text .. "'")
check(not row2.star.shown and not row2.highlight.shown, "unwatched row has no star or highlight")

LootiConfig.watchlistStar, LootiConfig.watchlistHighlight = false, false
local row3 = L.Rows.Acquire(); L.Rows.Fill(row3, gear, nil)
check(not row3.star.shown and not row3.highlight.shown and row3.upgrade.points[1][2] == row3.text, "star and highlight off; arrow moves up to the text")
LootiConfig.watchlistStar, LootiConfig.watchlistHighlight = true, true

LootiConfig.showText, LootiConfig.iconDisplay = false, "RIGHT"
local row4 = L.Rows.Acquire(); L.Rows.Fill(row4, gear, nil)
check(row4.star.points[1][2] == row4.icon and row4.star.points[1][3] == "LEFT", "no text, icon right: star sits left of the icon")
check(row4.upgrade.points[1][2] == row4.star and row4.upgrade.points[1][3] == "LEFT", "then the arrow left of the star")
LootiConfig.showText, LootiConfig.iconDisplay = true, "LEFT"

local row5 = L.Rows.Acquire(); L.Rows.Fill(row5, nil, L.Events.MoneyData(1030))
check(not row5.star.shown and not row5.highlight.shown and row5.icon.texture ~= nil, "money row: coin icon, no watch extras")


check(LootiConfig.colourByRarity == true, "rarity colour on by default")
local coloured = L.Rows.Acquire(); L.Rows.Fill(coloured, gear, nil)
check(coloured.text.textColor[1] == 0.3, "name in rarity colour when on")
LootiConfig.colourByRarity = false
local plain = L.Rows.Acquire(); L.Rows.Fill(plain, gear, nil)
check(plain.text.textColor[1] == 1 and plain.text.textColor[2] == 1 and plain.text.textColor[3] == 1, "name white when off")
LootiConfig.colourByRarity = true

M.bagCounts[1003] = 4
local counted = L.Rows.Acquire(); L.Rows.Fill(counted, gear, nil)
check(counted.text.text:find("|cFFAAAAAA(4)|r", 1, true), "bag count after the name: " .. counted.text.text)
LootiConfig.showBagCount = false
local uncounted = L.Rows.Acquire(); L.Rows.Fill(uncounted, gear, nil)
check(not uncounted.text.text:find("(4)", 1, true), "bag count hidden when off")
LootiConfig.showBagCount = true
M.bagCounts[1003] = nil

check(counted.text.font[3] == "", "no outline by default")
LootiConfig.textOutline = "THICKOUTLINE"
local outlined = L.Rows.Acquire()
check(outlined.text.font[3] == "THICKOUTLINE", "thick outline applied")
LootiConfig.textOutline = "NONE"
check(outlined.text.font[1] == "Fonts\\FRIZQT__.TTF", "game font by default")
LootiConfig.textFont = "Fonts\\MORPHEUS.TTF"
local styled = L.Rows.Acquire()
check(styled.text.font[1] == "Fonts\\MORPHEUS.TTF" and styled.text.font[2] == 12, "chosen font at the game's size")
LootiConfig.textFont = "Missing"
local missing = L.Rows.Acquire()
check(missing.text.font[1] == "Fonts\\FRIZQT__.TTF", "a font that won't load falls back to the game's")
LootiConfig.textFont = "DEFAULT"
check(#L.Const.FONT_ORDER == 18 and L.Const.FONT_NAMES["Fonts\\FRIZQT__.TTF"] == "Friz Quadrata", "every game font is listed")
local sharedMedia = { List = function() return { "Expressway", "Friz Copy" } end,
    Fetch = function(_, _, name) return name == "Expressway" and "Interface\\AddOns\\SharedMedia\\expressway.ttf" or "Fonts\\FRIZQT__.TTF" end }
local realLibStub = LibStub
LibStub = function(name, silent) if name == "LibSharedMedia-3.0" then return sharedMedia end return realLibStub(name, silent) end
L.Const.AddSharedFonts()
L.Const.AddSharedFonts()
check(#L.Const.FONT_ORDER == 19 and L.Const.FONT_NAMES["Interface\\AddOns\\SharedMedia\\expressway.ttf"] == "Expressway", "fonts shared by other addons are added once, game ones not twice")
LibStub = realLibStub

check(counted.icon.texCoord[1] == 0 and not counted.iconBorder.shown, "icon not zoomed and no border by default")
LootiConfig.iconZoom = true
local framed = L.Rows.Acquire()
check(framed.icon.texCoord[1] == 0.08 and framed.icon.texCoord[2] == 0.92, "icon zoomed in")
check(framed.iconBorder.shown and framed.iconBorder.points[1][2] == framed.icon, "border shown around the icon")
LootiConfig.iconZoom = false

local reagent = present(1005)
local tiered = L.Rows.Acquire(); L.Rows.Fill(tiered, reagent, nil)
check(tiered.text.text:find("Hated But Wanted|A:Tier2|a", 1, true), "crafting quality icon after the name: " .. tiered.text.text)
LootiConfig.showCraftingQuality = false
L.Rows.Fill(tiered, reagent, nil)
check(not tiered.text.text:find("|A:", 1, true), "crafting quality hidden when off")
LootiConfig.showCraftingQuality = true
local realTrade = C_TradeSkillUI
C_TradeSkillUI = nil
L.Rows.Fill(tiered, reagent, nil)
check(tiered.text.text == "Hated But Wanted", "no crafting quality API: plain name")
C_TradeSkillUI = { GetItemReagentQualityInfo = function() error("rejected") end, GetItemCraftedQualityInfo = function() error("rejected") end }
local ok = pcall(L.Rows.Fill, tiered, reagent, nil)
check(ok and tiered.text.text == "Hated But Wanted", "crafting quality call that errors: notification still shows")
C_TradeSkillUI = realTrade

local previewed = present(1003)
previewed.previewBagCount = 47
L.Rows.Fill(tiered, previewed, nil)
check(tiered.text.text:find("(47)", 1, true), "preview bag count shown")

print("Item names in the add box")
check(L.ItemCache.ItemIDFromText("Sword") == 1003 and L.ItemCache.ItemIDFromText("[Sword]") == 1003, "name and bracketed name resolve")
check(#L.ItemCache.ItemIDsFromText(link and "" or "") == 0, "empty text gives no ids")

print("Chat parsing (12.1 strings)")
local function link(id, name, colour) return (colour or "|cnIQ2|") .. "Hitem:" .. id .. "::::::::80:::::|h[" .. name .. "]|h|r" end
local cases = {
    { "You receive loot: " .. link(1003, "Sword") .. "x3", 1003, 3, "loot, |cnIQ link, x3" },
    { "You receive loot: " .. link(1003, "Sword", "|cnIQ2:|"), 1003, 1, "loot, |cnIQ2: link" },
    { "You receive loot: " .. link(1003, "Sword", "|cffffffff|") .. "x2.", 1003, 2, "loot, old |cff link with full stop" },
    { "You receive item: " .. link(1001, "Broken Fang"), 1001, 1, "pushed item (gathering, quest reward)" },
    { "You receive item: " .. link(1002, "Tigerseye") .. "x4", 1002, 4, "pushed item x4" },
    { "You receive bonus loot: " .. link(1003, "Sword"), 1003, 1, "bonus roll" },
    { "You create: " .. link(1002, "Tigerseye") .. "x5.", 1002, 5, "crafted x5" },
    { "You create: " .. link(1002, "Tigerseye") .. ".", 1002, 1, "crafted single" },
    { "You receive loot: |cnIQ3|Hitem:1003::::|h[Sword |A:Professions-ChatIcon-Quality-Tier3:17:15::1|a]|h|rx2", 1003, 2, "link text with a quality atlas" },
}
for _, c in ipairs(cases) do
    local l, q = L.Chat.ParseLoot(c[1])
    check(l and L.ItemCache.ItemID(l) == c[2] and q == c[3], c[4] .. " -> " .. tostring(l and L.ItemCache.ItemID(l)) .. " x" .. tostring(q))
end
check(L.Chat.ParseLoot("Bob receives loot: " .. link(1003, "Sword")) == nil, "another player's loot ignored")
check(L.Chat.ParseLoot("Bob receives item: " .. link(1003, "Sword") .. "x2") == nil, "another player's pushed item ignored")
local cl, cq = L.Chat.ParseCurrency("You receive currency: |cnIQ3|Hcurrency:3008:0|h[Valorstones]|h|rx25")
check(cl and cl:match("currency:3008") and cq == 25, "currency x25")
cl, cq = L.Chat.ParseCurrency("You receive currency: |cnIQ3|Hcurrency:3008:0|h[Valorstones]|h|rx10 (Bonus Objective)")
check(cq == 10, "currency bonus objective x10")
cl, cq = L.Chat.ParseCurrency("You receive currency: |cnIQ3|Hcurrency:3008:0|h[Valorstones]|h|r")
check(cl and cq == 1, "currency single")
local SECRET = "You receive loot: " .. link(1003, "Sword")
issecretvalue = function(v) return v == SECRET end
check(L.Chat.ParseLoot(SECRET) == nil, "secret message skipped without error")
issecretvalue = nil

print("Loot window and chat together")
local eventFrame
for _, f in ipairs(allFrames) do if f.events and f.events.CHAT_MSG_CURRENCY then eventFrame = f end end
check(eventFrame ~= nil, "CHAT_MSG_CURRENCY registered")
local fire = function(event, ...) eventFrame.scripts.OnEvent(eventFrame, event, ...) end
captured = {}
L.Queue.Add = function(item, money) captured[#captured + 1] = item or money end
L.Events.NotifyLoot("|cnIQ3|Hitem:1003::::::::80:257::::::|h[Sword]|h|r", 1)
fire("CHAT_MSG_LOOT", "You receive loot: |cnIQ3:|Hitem:1003::::::::80:::::::|h[Sword]|h|r")
check(#captured == 1, "same item from loot window and chat notifies once (" .. #captured .. ")")
captured = {}
fire("CHAT_MSG_LOOT", "You receive item: " .. link(1002, "Tigerseye") .. "x3")
check(#captured == 1 and captured[1].itemQuantity == 3, "pushed item with no loot window notifies")
captured = {}
fire("CHAT_MSG_CURRENCY", "You receive currency: |cnIQ3|Hcurrency:3008:0|h[Valorstones]|h|rx25")
check(#captured == 1 and captured[1].text == "Valorstones" and captured[1].quantity == 25 and captured[1].isCurrency, "currency event queues a notification")

check(LootiConfig.showPushedItems and LootiConfig.showCraftedItems, "bought and crafted toggles on by default")
LootiConfig.showPushedItems, LootiConfig.showCraftedItems = false, false
captured = {}
fire("CHAT_MSG_LOOT", "You receive item: " .. link(1002, "Tigerseye") .. "x2")
fire("CHAT_MSG_LOOT", "You create: " .. link(1002, "Tigerseye") .. "x3.")
check(#captured == 0, "bought and crafted lines skipped when their toggles are off")
fire("CHAT_MSG_LOOT", "You receive loot: " .. link(1001, "Broken Fang") .. "x4")
check(#captured == 1 and captured[1].itemQuantity == 4, "looted items still notify")
LootiConfig.showPushedItems, LootiConfig.showCraftedItems = true, true
L.Queue.Add = realAdd

local cur = { text = "Valorstones", icon = 1, quality = 3, quantity = 25, isCurrency = true }
local crow = L.Rows.Acquire(); L.Rows.Fill(crow, nil, cur)
check(crow.text.text == "Valorstones |cFFFFFFFFx25|r" and crow.text.textColor[1] == 0.3, "currency row: name, quantity, quality colour")
local shown = 0
local realAcquire = L.Rows.Acquire
L.Rows.Acquire = function(...) shown = shown + 1; return realAcquire(...) end
LootiConfig.showCurrencyNotifications = false
L.Queue.Add(nil, cur)
check(shown == 0, "currency toggle off hides currency")
LootiConfig.showCurrencyNotifications = true
L.Rows.Acquire = realAcquire


print("Row height follows the icon")
local tick
local realTicker = C_Timer.NewTicker
C_Timer.NewTicker = function(_, fn) tick = fn; return { Cancel = function() end } end
LootiConfig.iconSize, LootiConfig.notificationScale, LootiConfig.scrollDirection = 64, 1, "up"
check(L.Rows.Height() == 74, "64px icon gives a 74px row: " .. L.Rows.Height())
L.Queue.Add(gear, nil)
L.Queue.Add(junk, nil)
tick()
local rowsOnScreen = {}
for _, f in ipairs(allFrames) do if f.shown and f.generation and f.points[1] and f.points[1][2] == L.Anchor.frame then rowsOnScreen[#rowsOnScreen + 1] = f end end
table.sort(rowsOnScreen, function(a, b) return a.points[1][5] < b.points[1][5] end)
local gap = rowsOnScreen[2] and (rowsOnScreen[2].points[1][5] - rowsOnScreen[1].points[1][5])
check(#rowsOnScreen >= 2 and gap == 74 and rowsOnScreen[1].h == 74, "rows are 74px tall and stacked 74px apart: gap " .. tostring(gap))
LootiConfig.iconSize, LootiConfig.notificationScale = 16, 2
check(L.Rows.Height() == 70, "small icon keeps the 35px default, scaled x2: " .. L.Rows.Height())
LootiConfig.iconSize, LootiConfig.notificationScale = 32, 1

print("Hover")
local timers = {}
local function RunTimers() local due = timers; timers = {}; for _, fn in ipairs(due) do fn() end end
local realAfter, realGetTime = C_Timer.After, GetTime
local now = 0
C_Timer.After = function(_, fn) timers[#timers + 1] = fn end
GetTime = function() return now end
local hoverRow
local realAcq = L.Rows.Acquire
L.Rows.Acquire = function(...) local r, g = realAcq(...); hoverRow = r; return r, g end
check(not LootiConfig.showTooltip and not LootiConfig.pauseOnHover, "mouseover off by default")
local idle = L.Rows.Acquire()
check(idle.mouse == false, "row ignores the mouse when the tooltip is off")
hoverRow = nil
LootiConfig.showTooltip, LootiConfig.pauseOnHover = true, true
L.Queue.Add(gear, nil)
for _ = 1, 50 do if hoverRow then break end tick() end
L.Rows.Acquire = realAcq
check(hoverRow and hoverRow.mouse == true, "row reads the mouse")
hoverRow.scripts.OnEnter(hoverRow)
check(GameTooltip.owner == hoverRow and GameTooltip.link == gear.itemLink, "tooltip shows the item")
now = 3
RunTimers()
check(not hoverRow.expired and not hoverRow.fading, "clock frozen while hovered")
local arrived = 0
L.Rows.Acquire = function(...) arrived = arrived + 1; return realAcq(...) end
L.Queue.Add(junk, nil)
tick(); tick()
L.Rows.Acquire = realAcq
check(arrived == 0, "queue paused while hovered")
hoverRow.scripts.OnLeave(hoverRow)
check(not hoverRow.fading and hoverRow.remaining == LootiConfig.displayDuration, "full time left after a 3s hover: " .. tostring(hoverRow.remaining))
RunTimers()
check(hoverRow.expired and hoverRow.fading, "fades once its time runs out")
hoverRow.scripts.OnEnter(hoverRow)
check(not hoverRow.fading, "hovering mid-fade brings it back")
hoverRow.scripts.OnLeave(hoverRow)
for _ = 1, 5 do RunTimers() end
check(hoverRow.shown == false, "retired after the fade")
LootiConfig.showTooltip, LootiConfig.pauseOnHover = false, false
C_Timer.After, GetTime = realAfter, realGetTime
C_Timer.NewTicker = realTicker

print("Sound")
for k in pairs(played) do played[k] = nil end
L.Watchlist.OnNotify(gear)
check(#played == 1 and played[1][1] == 8959 and played[1][2] == "Master", "watched item plays the raid warning sound")
for k in pairs(played) do played[k] = nil end
M.customSound = true
L.Watchlist.OnNotify(gear)
check(#played == 1 and played[1][1] == L.Const.WATCH_SOUND_FILE, "Sounds\\watchlist.mp3 replaces it when present")
M.customSound = nil
for k in pairs(played) do played[k] = nil end
L.Watchlist.OnNotify(junk); L.Watchlist.OnNotify(nil)
check(#played == 0, "unwatched item and money are silent")
M.inRaid = true
L.Watchlist.OnNotify(gear)
check(#played == 1, "still plays in a raid group by default")
LootiConfig.watchlistMuteInRaid = true
for k in pairs(played) do played[k] = nil end
L.Watchlist.OnNotify(gear)
check(#played == 0, "muted in a raid group")
M.inRaid = nil
L.Watchlist.OnNotify(gear)
check(#played == 1, "mute in raid leaves solo play alone")
LootiConfig.watchlistMuteInRaid = false
for k in pairs(played) do played[k] = nil end
LootiConfig.watchlistSound = false
L.Watchlist.OnNotify(gear)
check(#played == 0, "sound toggle off silences it")
LootiConfig.watchlistSound = true

print("Session")
L.Queue.Add = realAdd
wipe(LootiSession.items)
M.sellPrices[1002], M.sellPrices[1001], M.sellPrices[1005] = 150, 4, 2
L.Events.NotifyLoot(LinkFor(1002), 7)
L.Events.NotifyLoot(LinkFor(1001), 1)
L.Events.NotifyLoot(LinkFor(1002), 6, true)
local tigerseye = LootiSession.items[1002]
check(tigerseye and tigerseye.count == 13 and tigerseye.value == 1950, "loot adds up count and vendor value")
L.Events.Present(LinkFor(1003), 1)
check(LootiSession.items[1003] == nil, "the preview is not recorded")
L.Events.NotifyLoot(LinkFor(1004), 3)
check(LootiSession.items[1004] == nil, "an item with no vendor price, like a quest item, is left out")
created = {}
SlashCmdList["LOOTISESSION"]()
local sessionWindow = created[1]
check(L.Session.IsOpen() and sessionWindow.type == "Frame", "/lootisession opens the window")
local total, totalGap, rule, sortBy, moneyBox, gap, list = table.unpack(sessionWindow.children)
check(sessionWindow.status == LootiSession.window and LootiSession.window.width == 360 and LootiSession.window.height == 300, "size and position kept in the saved session, starting at the default size")
check(totalGap.height == 6 and rule.type == "Heading" and gap.type == "SimpleGroup" and gap.height == 10, "a gap and hairline under the total, and a gap under the tickbox")
local newSession, closeCross
for _, f in ipairs(allFrames) do
    if f.scripts and f.scripts.OnClick == L.Session.Clear then newSession = f end
    if f.template == "UIPanelCloseButton" then closeCross = f end
end
check(newSession and newSession.shown and newSession.parent == sessionWindow.frame and closeCross and closeCross.shown, "close cross and new session button sit on the window")
check(total.text == "Value: 1954c", "total vendor value: " .. tostring(total.text))
check(list.type == "ScrollFrame" and list.height == nil, "list scrolls and fills the window")
local firstRow = list.children[1]
check(#list.children == 2 and firstRow.children[2].text == "Tigerseye x13  1950c", "most valuable first: " .. tostring(firstRow.children[2].text))
local rowName = firstRow.children[2]
check(rowName.type == "InteractiveLabel", "item names can be hovered and clicked")
rowName:Fire("OnEnter")
check(GameTooltip.link == "item:1002" and GameTooltip.owner == rowName.frame, "hovering an item shows its tooltip")
rowName:Fire("OnLeave")
firstRow.children[1]:Fire("OnClick", "LeftButton")
check(M.chatLink == LinkFor(1002), "clicking the icon passes the item link on, so shift-click puts it in chat")
M.chatLink = nil
rowName:Fire("OnClick", "LeftButton")
check(M.chatLink == LinkFor(1002), "and the name too")
L.Events.NotifyLoot(LinkFor(1005), 1)
check(#list.children == 3, "new loot appears while the window is open")
L.Session.RecordMoney(500)
check(LootiSession.money == 500 and total.text == "Value: 1956c", "money is counted but left out by default")
check(moneyBox.type == "CheckBox" and moneyBox.value == false, "money tickbox starts off")
moneyBox:Fire("OnValueChanged", true)
check(LootiSession.includeMoney and total.text == "Value: 2456c", "ticking adds money to the total, same wording")
check(list.children[1].text == "Money looted: 500c" and #list.children == 4, "money line at the top of the list")
moneyBox:Fire("OnValueChanged", false)
check(total.text == "Value: 1956c" and #list.children == 3, "unticking goes back to items only")
-- input: nothing
-- output: the item names in the list, in order
local function Order()
    local names = {}
    for _, row in ipairs(list.children) do names[#names + 1] = row.children[2].text:match("^(.-) x") end
    return table.concat(names, ", ")
end
check(sortBy.type == "Dropdown" and sortBy.value == "total" and Order() == "Tigerseye, Broken Fang, Hated But Wanted", "sorted by total value by default: " .. Order())
sortBy:Fire("OnValueChanged", "quantity")
check(LootiSession.sortBy == "quantity" and Order() == "Tigerseye, Broken Fang, Hated But Wanted", "by quantity: " .. Order())
sortBy:Fire("OnValueChanged", "rarity")
check(Order() == "Tigerseye, Hated But Wanted, Broken Fang", "by rarity: " .. Order())
L.Events.NotifyLoot(LinkFor(1001), 40)
sortBy:Fire("OnValueChanged", "unit")
check(Order() == "Tigerseye, Broken Fang, Hated But Wanted", "by price each, whatever the count: " .. Order())
sortBy:Fire("OnValueChanged", "quantity")
check(Order() == "Broken Fang, Tigerseye, Hated But Wanted", "by quantity after more fangs: " .. Order())
sortBy:Fire("OnValueChanged", "total")
newSession.scripts.OnClick(newSession)
check(LootiSession.items[1002] ~= nil, "nothing cleared before confirming")
StaticPopupDialogs.LOOTI_SESSION_CLEAR.OnAccept()
check(next(LootiSession.items) == nil and LootiSession.money == 0 and total.text == "Value: 0c", "new session clears items, money and total")
check(list.children[1].text == L.Text.SESSION_EMPTY, "empty list says so")
closeCross.scripts.OnClick(closeCross)
check(not L.Session.IsOpen() and not closeCross.shown and not newSession.shown, "the close cross closes the window and puts its buttons away")
print("Session window look")
created = {}
L.Session.Open()
local look = created[1].frame
local fader
for _, f in ipairs(allFrames) do if f.scripts and f.scripts.OnUpdate and f ~= look then fader = f end end
check(look.backdrop[4] == 1 and look.border[4] == 1, "solid background and border by default")
local header = CreateFrame("Texture"); header.kind, header.layer = "Texture", "OVERLAY"
header:SetPoint("TOP", 0, 12); header.points[1][2] = look
look.regions = { header }
local cross
for _, f in ipairs(allFrames) do if f.template == "UIPanelCloseButton" then cross = f end end
LootiConfig.sessionBackgroundAlpha, LootiConfig.sessionBorder = 0.4, false
L.Session.ApplyLook()
check(look.backdrop[4] == 0.4 and look.border[4] == 0, "background opacity and border follow the settings")
local function Last(f) return f.points[#f.points] end
check(not header.shown and Last(header)[3] == 2 and Last(cross)[4] == -4 and Last(cross)[5] == -4, "without the border, the header hides and the title and close cross come in")
fader.scripts.OnUpdate(fader, 4)
check(look:GetAlpha() == 1, "no fade before the delay")
fader.scripts.OnUpdate(fader, 2)
fader.scripts.OnUpdate(fader, 2)
check(look:GetAlpha() == 0.3, "fades to the set opacity after 5 s away")
look.mouseOver = true
fader.scripts.OnUpdate(fader, 0.1)
check(look:GetAlpha() == 1, "the mouse brings it straight back")
look.mouseOver = nil
LootiConfig.sessionFade = false
fader.scripts.OnUpdate(fader, 10)
check(look:GetAlpha() == 1, "no fading when turned off")
created[1]:Hide()
check(look.backdrop[4] == 1 and look.border[4] == 1 and look:GetAlpha() == 1 and fader.scripts.OnUpdate == nil, "the frame goes back to AceGUI as it was")
LootiConfig.sessionBackgroundAlpha, LootiConfig.sessionBorder, LootiConfig.sessionFade = 1, true, true

print("Session pause")
wipe(LootiSession.items)
LootiSession.money = 0
created = {}
L.Session.Open()
local pauseWindow = created[1]
local pauseButton
for _, f in ipairs(allFrames) do if f.normal == "Interface\\TimeManager\\PauseButton" then pauseButton = f end end
check(pauseButton and pauseButton.shown, "a pause button sits in the title bar")
pauseButton.scripts.OnClick(pauseButton)
check(LootiSession.paused and pauseButton.normal == "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up" and GameTooltip.text == L.Text.BUTTON_RESUME_SESSION, "pausing swaps it for a play button")
L.Events.NotifyLoot(LinkFor(1002), 9)
L.Session.RecordMoney(70)
check(next(LootiSession.items) == nil and LootiSession.money == 0, "nothing is recorded while paused")
check(pauseWindow.children[1].text == "Value: 0c (paused)", "the total says it's paused: " .. tostring(pauseWindow.children[1].text))
pauseButton.scripts.OnClick(pauseButton)
L.Events.NotifyLoot(LinkFor(1002), 8)
check(not LootiSession.paused and LootiSession.items[1002].count == 8 and pauseWindow.children[1].text == "Value: 1200c", "resuming records again")
L.Session.SetPaused(true)
L.Session.Clear()
StaticPopupDialogs.LOOTI_SESSION_CLEAR.OnAccept()
check(not LootiSession.paused and next(LootiSession.items) == nil, "a new session starts recording")
L.Session.Close()

print("Session bar")
local function Login()
    for _, f in ipairs(allFrames) do
        if f.events and f.events.PLAYER_LOGIN and f.scripts and f.scripts.OnEvent then f.scripts.OnEvent(f, "PLAYER_LOGIN") end
    end
end
created = {}
L.Session.Open()
check(LootiSession.shown, "opening is remembered")
local minimise
for _, f in ipairs(allFrames) do if f.scripts and f.scripts.OnClick == L.Session.Minimise then minimise = f end end
check(minimise and minimise.shown, "a minimise button sits in the title bar")
L.Events.NotifyLoot(LinkFor(1002), 2)
local openWindow = created[#created]
for _, w in ipairs(created) do if w.type == "Frame" then openWindow = w end end
openWindow.frame.top, openWindow.frame.left = 700, 120
minimise.scripts.OnClick(minimise)
local barFrame
for _, f in ipairs(allFrames) do if f.maximise then barFrame = f end end
check(not L.Session.IsOpen() and barFrame and barFrame.shown and LootiSession.minimised, "minimising swaps the window for the bar")
check(barFrame.text.text == "Value: 300c", "the bar shows the value: " .. tostring(barFrame.text.text))
L.Events.NotifyLoot(LinkFor(1002), 1)
check(barFrame.text.text == "Value: 450c", "and keeps it up to date")
check(barFrame.backdrop[4] == 1 and barFrame.border[4] == 1, "the bar follows the session look")
LootiConfig.sessionBorder, LootiConfig.sessionBackgroundAlpha = false, 0.5
L.Session.ApplyLook()
check(barFrame.backdrop[4] == 0.5 and barFrame.border[4] == 0, "background opacity and border apply to the bar too")
LootiConfig.sessionBorder, LootiConfig.sessionBackgroundAlpha = true, 1
local barFader
for _, f in ipairs(allFrames) do if f.scripts and f.scripts.OnUpdate and f.events and f.events.PLAYER_LOGIN then barFader = f end end
barFader.scripts.OnUpdate(barFader, 6); barFader.scripts.OnUpdate(barFader, 1)
check(barFrame:GetAlpha() == 0.3, "the bar fades like the window")
barFrame.mouseOver = true
barFader.scripts.OnUpdate(barFader, 0.1)
check(barFrame:GetAlpha() == 1, "and comes back under the mouse")
barFrame.mouseOver = nil
local barCloses = 0
for _, f in ipairs(allFrames) do if f.template == "UIPanelCloseButton" and f.parent == barFrame then barCloses = barCloses + 1 end end
check(barCloses == 0, "no close cross on the bar")
local barPoint = barFrame.points[#barFrame.points]
check(barPoint[1] == "TOPLEFT" and barPoint[4] == 120 and barPoint[5] == 700 and barFrame.w == LootiSession.window.width,
    "the bar takes the window's place and width")
barFrame.top, barFrame.left = 650, 90
barFrame.scripts.OnDragStop(barFrame)
check(LootiSession.window.top == 650 and LootiSession.window.left == 90, "moving the bar moves where the window opens")
LootiConfig.sessionExpand = "up"
barFrame:Hide()
L.Session.Minimise()
local upPoint = barFrame.points[#barFrame.points]
check(upPoint[5] == 650 - LootiSession.window.height + 30, "opening upwards, the bar sits along the window's bottom edge")
barFrame.bottom, barFrame.left = 100, 90
barFrame.scripts.OnDragStop(barFrame)
check(LootiSession.window.top == 100 + LootiSession.window.height, "and moving it keeps the window's bottom on the bar")
LootiConfig.sessionExpand = "down"
barFrame.grip.scripts.OnMouseDown(barFrame.grip)
barFrame.w = 200
barFrame.grip.scripts.OnMouseUp(barFrame.grip)
check(LootiSession.barWidth == 200 and LootiSession.window.width ~= 200, "the corner grip saves the bar's own width")
barFrame.shown = false
Login()
check(barFrame.shown and not L.Session.IsOpen(), "the next login brings the bar back, still minimised")
barFrame.maximise.scripts.OnClick(barFrame.maximise)
check(L.Session.IsOpen() and not barFrame.shown and not LootiSession.minimised, "maximise opens the window again")
L.Session.Close()
check(not L.Session.IsOpen() and not LootiSession.shown, "closing is remembered too")
Login()
check(not L.Session.IsOpen() and not barFrame.shown, "so a closed session stays closed at the next login")
wipe(LootiSession.items)

LootiSession.window.width, LootiSession.window.left = 500, 40
created = {}
L.Session.Open()
check(created[1].status == LootiSession.window and created[1].frame.w == 500 and LootiSession.window.left == 40, "reopens at the saved size and place")
created[1]:Hide()

print(M.failures == 0 and "ALL PASSED" or (M.failures .. " FAILED"))
