---@class Addon
local addon = select(2, ...)
local banButton, private = addon.module(), {}
addon.ui.banButton = banButton

---@type table<table, true>
local hookedEntries = {}

function banButton.init()
    hooksecurefunc('LFGListSearchEntry_Update', private.onLfgSearchEntryUpdate)
    hooksecurefunc('LFGListSearchPanel_UpdateResults', private.onLfgSearchResultsUpdate)
end

function banButton.hide()
    LFGSpamFilter_BanButton:Hide()
end

---@param button string
function banButton.onClick(button)
    if addon.restrictions.isRestricted() then
        banButton.hide()
        return
    end

    local resultId = LFGSpamFilter_BanButton.resultId

    if resultId then
        local info = C_LFGList.GetSearchResultInfo(resultId)

        if info and info.leaderName then
            if button == 'LeftButton' then
                -- report/ban
                if addon.config.db.openReportWindow and not InCombatLockdown() then
                    LFGList_ReportListing(resultId, info.leaderName)
                else
                    addon.main.banPlayer(info.leaderName, false)
                end
            elseif button == 'RightButton' then
                -- temporary ban
                addon.main.banPlayer(info.leaderName, true)
            end
        end
    end

    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
end

---@param entry table
function private.onLfgSearchEntryUpdate(entry)
    if addon.restrictions.isRestricted() then
        return
    end

    if not hookedEntries[entry] then
        entry:HookScript('OnEnter', private.onLfgSearchEntryEnter)
        entry:HookScript('OnLeave', private.onLfgSearchEntryLeave)
        hookedEntries[entry] = true
    end
end

---@param entry table
function private.onLfgSearchEntryEnter(entry)
    if addon.restrictions.isRestricted() then
        banButton.hide()
        return
    end

    if
        addon.config.db.banButton
        and not addon.ui.isFilterInverted()
        and not ReportFrame:IsShown()
        and not addon.config.isIgnoredCategory(addon.ui.getCurrentLfgCategory())
    then
        LFGSpamFilter_BanButton.resultId = entry.resultID
        LFGSpamFilter_BanButton:ClearAllPoints()
        LFGSpamFilter_BanButton:SetPoint('LEFT', entry, 'LEFT', -23, 0)
        LFGSpamFilter_BanButton:Show()
    end
end

function private.onLfgSearchEntryLeave()
    if addon.restrictions.isRestricted() then
        banButton.hide()
        return
    end

    if addon.config.db.banButton and not LFGSpamFilter_BanButton:IsMouseOver(5, -5, 5, 5) then
        banButton.hide()
    end
end

function private.onLfgSearchResultsUpdate()
    -- hide the ban button when results are updated (as the groups might change order etc.)
    banButton.hide()
end
