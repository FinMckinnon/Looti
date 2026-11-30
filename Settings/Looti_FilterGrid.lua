-- The scrolling list of items inside the filter editor.
local ADDON, L = ...

L.FilterGrid = {}

-- Rows shown before the list scrolls.
local MAX_VISIBLE_ROWS = 5

-- Gap AceGUI's Flow layout leaves under every row.
local ROW_GAP = 3

-- input: a table of item ids
-- output: a sorted array of those ids
-- Puts the item ids into a stable order.
local function SortedIDs(items)
    local ids = {}

    for itemID in pairs(items) do
        ids[#ids + 1] = itemID
    end

    table.sort(ids)
    return ids
end

-- input: a parent container, an item id, and a remove callback
-- output: nothing
-- Adds one row showing an item's icon, name and id, with a Remove button.
local function AddRow(parent, itemID, onRemove)
    local row = L.UI.ItemRow(parent, itemID, " |cff888888" .. itemID .. "|r")

    L.UI.Button(row, L.Text.BUTTON_REMOVE, 80, function()
        onRemove(itemID)
    end)
end

-- input: the scroll container, already laid out
-- output: nothing
-- Sizes the list to its rows, up to MAX_VISIBLE_ROWS rows.
local function FitHeight(container)
    local rowsHeight = container.content:GetHeight() or 0

    local first = container.children[1]
    local rowPitch = first and (first.frame:GetHeight() + ROW_GAP) or rowsHeight

    container:SetHeight(math.min(rowsHeight, rowPitch * MAX_VISIBLE_ROWS))
end

-- input: a scroll container, a staged filter list, and a remove callback
-- output: nothing
-- Rebuilds the item rows from a staged filter list and sizes the list to them.
function L.FilterGrid.Build(container, staged, onRemove)
    container:PauseLayout()
    container:ReleaseChildren()

    local ids = SortedIDs(staged.items)

    if #ids == 0 then
        local empty = L.AceGUI:Create("Label")
        empty:SetText(L.Text.ITEMS_EMPTY)
        empty:SetFullWidth(true)
        container:AddChild(empty)
    else
        for _, itemID in ipairs(ids) do
            AddRow(container, itemID, onRemove)
        end
    end

    container:ResumeLayout()
    container:DoLayout()

    FitHeight(container)
end
