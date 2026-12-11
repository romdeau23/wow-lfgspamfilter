---@class Addon
local addon = select(2, ...)
local ui, private = addon.module(), {}
addon.ui = ui
local filterInverted = false

function ui.init()
    LFGSpamFilter_UnavailableResults:SetParent(LFGListFrame.SearchPanel)
    LFGSpamFilter_UnavailableResults:SetAllPoints(LFGListFrame.SearchPanel.ScrollBox)

    local applicationViewer = LFGListFrame.ApplicationViewer
    LFGSpamFilter_RestrictedApplicants:SetParent(applicationViewer)
    LFGSpamFilter_RestrictedApplicants:SetPoint('TOPLEFT', applicationViewer.Inset, 'TOPLEFT', 1, -3)
    LFGSpamFilter_RestrictedApplicants:SetPoint('TOPRIGHT', applicationViewer.Inset, 'TOPRIGHT', -4, -3)

    hooksecurefunc('LFGListFrame_SetActivePanel', private.resetUiState)
    LFGListFrame:HookScript('OnHide', private.resetUiState)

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

function ui.showSearchResultsUnavailable()
    local panel = LFGListFrame.SearchPanel
    local scrollBox = panel.ScrollBox

    panel.SearchingSpinner:Hide()
    panel.SignUpButton:Disable()
    scrollBox.StartGroupButton:Hide()
    scrollBox.NoResultsFound:Hide()
    LFGSpamFilter_UnavailableResults:Show()
end

function ui.hideSearchResultsUnavailable()
    LFGSpamFilter_UnavailableResults:Hide()
end

function ui.showApplicationRestrictions()
    LFGListFrame.ApplicationViewer.ScrollBox:SetPoint('TOPLEFT', LFGSpamFilter_RestrictedApplicants, 'BOTTOMLEFT', 0, -3)
    LFGSpamFilter_RestrictedApplicants:Show()
end

function ui.hideApplicationRestrictions()
    local frame = LFGListFrame.ApplicationViewer
    frame.ScrollBox:SetPoint('TOPLEFT', frame.Inset, 'TOPLEFT', 1, -3)
    LFGSpamFilter_RestrictedApplicants:Hide()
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
