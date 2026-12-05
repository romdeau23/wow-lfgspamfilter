---@class Addon
local addon = select(2, ...)
local ui, private = addon.module(), {}
addon.ui = ui
local filterInverted = false

function ui.init()
    LFGSpamFilter_UnavailableResults:SetParent(LFGListFrame.SearchPanel)
    LFGSpamFilter_UnavailableResults:SetAllPoints(LFGListFrame.SearchPanel.ScrollBox)

    hooksecurefunc('LFGListFrame_SetActivePanel', private.resetUiState)
    LFGListFrame:HookScript('OnHide', private.resetUiState)

    LFGListFrame.SearchPanel.ScrollBox:RegisterCallback(
        ScrollBoxListMixin.Event.OnAcquiredFrame,
        function (_, frame) private.resetSearchEntryName(frame) end,
        ui
    )

    private.maybeReopenGroupFinder()
end

function ui.reloadAndReopenGroupFinder()
    addon.config.db.reopenGroupFinder = true
    ReloadUI()
end

---@param text string
---@param ... any
function ui.message(text, ...)
    SetBasicMessageDialogText(string.format(WHITE_FONT_COLOR_CODE .. text, ...), true)
end

---@param text string
---@param ... any
function ui.errorMessage(text, ...)
    SetBasicMessageDialogText(string.format(text, ...), true)
end

---@return boolean
function ui.isLfgSearchOpen()
    return LFGListFrame.SearchPanel:IsShown()
end

function ui.resetSearchEntryNames()
    LFGListFrame.SearchPanel.ScrollBox:ForEachFrame(private.resetSearchEntryName)
end

function ui.suspendSearchResults()
    local panel = LFGListFrame.SearchPanel
    local scrollBox = panel.ScrollBox

    panel.selectedResult = nil
    scrollBox:SetUpdateLocked(true) -- lock before flushing so provider updates cannot initialize more rows
    scrollBox:GetView():Flush()

    if panel:IsShown() then
        GameTooltip:Hide()
    end

    ui.showSearchResultsUnavailable()
end

function ui.showSearchResultsUnavailable()
    local panel = LFGListFrame.SearchPanel
    local scrollBox = panel.ScrollBox

    panel.SearchingSpinner:Hide()
    panel.SignUpButton:Disable()
    scrollBox.StartGroupButton:Hide()
    scrollBox.NoResultsFound:Hide()
    LFGSpamFilter_UnavailableResults:Show()
end

function ui.resumeSearchResults()
    local scrollBox = LFGListFrame.SearchPanel.ScrollBox

    scrollBox:RemoveDataProvider() -- discard the current provider so rendering resumes with a freshly rebuilt list
    scrollBox:SetUpdateLocked(false)
    LFGSpamFilter_UnavailableResults:Hide()
end

---@param frame table
function private.resetSearchEntryName(frame)
    if addon.restrictions.isRestricted() or not frame.Name or not frame.Name:IsAnchoringSecret() then
        return
    end

    -- secret text leaves secret geometry behind on pooled rows
    -- reset both before the LFG UI repopulates them
    frame.Name:ClearText()
    frame.Name:ClearAllPoints()
    frame.Name:SetPoint('TOPLEFT', frame, 'TOPLEFT', 10, -6)
end

---@param inverted boolean
function ui.setFilterInverted(inverted)
    filterInverted = inverted
end

---@return boolean
function ui.isFilterInverted()
    return filterInverted
end

---@return string
function ui.getCurrentLfgCategory()
    local suffix = ''

    if bit.band(LFGListFrame.baseFilters, Enum.LFGListFilter.PvE) ~= 0 then
        suffix = '-pve'
    elseif bit.band(LFGListFrame.baseFilters, Enum.LFGListFilter.PvP) ~= 0 then
        suffix = '-pvp'
    end

    return LFG_LIST_CATEGORY_TEXTURES[LFGListFrame.SearchPanel.categoryID] .. suffix
end

function ui.hidePopups()
    ui.options.toggle(false)
    ui.banButton.hide()
end

function private.resetUiState()
    ui.hidePopups()
    ui.setFilterInverted(false)
end

function private.maybeReopenGroupFinder()
    if addon.config.db.reopenGroupFinder then
        addon.config.db.reopenGroupFinder = nil

        addon.on('PLAYER_ENTERING_WORLD', function (_, isReloadingUi)
            if isReloadingUi then
                PVEFrame_ShowFrame('GroupFinderFrame', LFGListPVEStub)
            end

            return false
        end)
    end
end
