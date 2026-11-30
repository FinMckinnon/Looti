-- The watchlist sound.
local ADDON, L = ...

L.Watchlist = {}

-- input: item data for a notification that is being shown, or nil for money
-- output: nothing
-- Plays the watchlist sound when a watched item appears: the player's own
-- Sounds\watchlist.mp3 when there is one, otherwise the raid warning.
function L.Watchlist.OnNotify(itemData)
    if not (itemData and itemData.itemWatched and LootiConfig.watchlistSound) then
        return
    end

    if LootiConfig.watchlistMuteInRaid and IsInRaid() then
        return
    end

    if not PlaySoundFile(L.Const.WATCH_SOUND_FILE, "Master") then
        PlaySound(L.Const.WATCH_SOUND, "Master")
    end
end
