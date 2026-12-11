---@class Addon
local addon = select(2, ...)
local taint, private = addon.module(), {}
addon.taint = taint

local ui = addon.ui
local uiTainted = false
local degradedMode = false
local wrappedStartGroupButtons = {}

function taint.init()
    hooksecurefunc('LFGListSearchPanel_UpdateResults', private.onResultsUpdated)
    private.initScrollBox()
end

---@return boolean
function taint.isTainted()
    return uiTainted
end

function taint.markTainted()
    if uiTainted then
        return
    end

    uiTainted = true
    private.installTaintGuards()
    private.updateState()
end

---@param restricted boolean
function taint.onRestrictionsChanged(restricted)
    if restricted and not uiTainted and private.isSearchTainted() then
        -- detect taint from other addons when restrictions go into effect
        taint.markTainted()
    end

    private.updateState()
end

function private.initScrollBox()
    local scrollBox = LFGListFrame.SearchPanel.ScrollBox

    private.wrapStartGroupButton(scrollBox.StartGroupButton)
    scrollBox:RegisterCallback(
        ScrollBoxListMixin.Event.OnAcquiredFrame,
        private.onSearchFrameAcquired,
        taint
    )
    scrollBox:ForEachFrame(function (frame)
        private.onSearchFrameAcquired(taint, frame, frame:GetElementData())
    end)
end

---@param button table
function private.wrapStartGroupButton(button)
    if wrappedStartGroupButtons[button] then
        return
    end

    local originalOnClick = button:GetScript('OnClick')

    button:SetScript('OnClick', function (self, ...)
        -- hiding the click source during quest auto-creation loses hardware-event authorization on a tainted path
        -- keep it visible while the native handler hides SearchPanel, then restore its parent
        local parent = self:GetParent()

        self:SetParent(UIParent)
        xpcall(originalOnClick, CallErrorHandler, self, ...)
        self:SetParent(parent)
    end)

    wrappedStartGroupButtons[button] = true
end

function private.installTaintGuards()
    -- deferred quest searches can become tainted after Blizzard's secure check
    -- use the native confirmation popup to get a fresh click after delisting
    LFGListFrame_CheckPendingQuestIDSearch = function (frame)
        local questID = LFGListFrame_GetPendingQuestIDSearch(frame)

        if not questID or C_LFGList.HasActiveEntryInfo() then
            return
        end

        LFGListFrame_SetPendingQuestIDSearch(frame, nil)
        StaticPopup_Show('PREMADE_GROUP_INSECURE_SEARCH', QuestUtils_GetQuestName(questID), nil, questID)
    end

    -- stop sorting search results while suppressed
    local originalSort = LFGListUtil_SortSearchResults

    LFGListUtil_SortSearchResults = function (frame, ...)
        if not degradedMode or frame ~= LFGListFrame.SearchPanel then
            return originalSort(frame, ...)
        end
    end

    -- applicant sorting compares fields that can become secret
    local originalSortApplicants = LFGListUtil_SortApplicants

    LFGListUtil_SortApplicants = function (...)
        if not degradedMode then
            return originalSortApplicants(...)
        end
    end

    -- the native applicant tooltip compares comments with an empty string
    local originalGetApplicantInfo = C_LFGList.GetApplicantInfo

    ---@diagnostic disable-next-line: duplicate-set-field
    C_LFGList.GetApplicantInfo = function (...)
        local info = originalGetApplicantInfo(...)

        if degradedMode and info and issecretvalue(info.comment) then
            info = CopyTable(info, true)
            info.comment = ''
        end

        return info
    end

    -- keep applicant updates running without inspecting restricted listing details
    local originalUpdateInfo = LFGListApplicationViewer_UpdateInfo

    LFGListApplicationViewer_UpdateInfo = function (frame, ...)
        if degradedMode then
            return private.showRestrictedApplicationInfo(frame)
        end

        -- secret title geometry can outlive restrictions, including while the panel is hidden
        if frame.EntryName:IsAnchoringSecret() then
            private.resetApplicationTitle(frame)
        end

        return originalUpdateInfo(frame, ...)
    end

    hooksecurefunc('LFGListApplicationViewer_UpdateAvailability', function (frame)
        if degradedMode then
            private.showRestrictedApplicationActions(frame)
        end
    end)

    -- keep a fixed title width instead of sizing it from restricted text
    local entryName = LFGListFrame.ApplicationViewer.EntryName
    local originalSetWidth = entryName.SetWidth

    entryName.SetWidth = function (self, _)
        return originalSetWidth(self, 290)
    end

    entryName:SetWidth(290)

    local originalTitleMouseDown = entryName:GetScript('OnMouseDown')

    entryName:SetScript('OnMouseDown', function (frame, ...)
        if not degradedMode then
            return originalTitleMouseDown(frame, ...)
        end
    end)
end

function private.updateState()
    local shouldDegrade = uiTainted and addon.restrictions.isRestricted()

    if shouldDegrade == degradedMode then
        return
    end

    degradedMode = shouldDegrade

    local applicationViewer = LFGListFrame.ApplicationViewer

    if degradedMode then
        -- entered degraded mode
        private.suspendSearchResults()
        ui.showApplicationRestrictions()

        if applicationViewer:IsShown() then
            LFGListApplicationViewer_UpdateInfo(applicationViewer)
        end

        return
    end

    -- left degraded mode
    private.resumeSearchResults()
    ui.hideApplicationRestrictions()

    if applicationViewer:IsShown() then
        LFGListApplicationViewer_UpdateInfo(applicationViewer)
        LFGListApplicationViewer_UpdateAvailability(applicationViewer)
    end

    if ui.isLfgSearchOpen() then
        LFGListFrame.SearchPanel.ScrollBox:ForEachFrame(private.resetSearchEntryName)
    end
end

---@return boolean
function private.isSearchTainted()
    local panel = LFGListFrame.SearchPanel
    local view = panel.ScrollBox:GetView()

    return not issecurevariable(panel, 'results')
        or not issecurevariable(panel, 'totalResults')
        or not issecurevariable(view, 'dataProvider')
        or not issecurevariable(view, 'elementExtent')
end

function private.onResultsUpdated()
    -- detect taint introduced by other addons
    if not uiTainted and private.isSearchTainted() then
        taint.markTainted()
    end

    if degradedMode then
        ui.showSearchResultsUnavailable()
    end
end

---@param frame table
---@param elementData table
function private.onSearchFrameAcquired(_, frame, elementData)
    private.resetSearchEntryName(frame)

    if elementData.startGroup then
        -- LFGStartGroupButtonListTemplate contains one child button
        private.wrapStartGroupButton(frame:GetChildren())
    end
end

function private.suspendSearchResults()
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

function private.resumeSearchResults()
    local scrollBox = LFGListFrame.SearchPanel.ScrollBox

    scrollBox:RemoveDataProvider() -- discard the current provider so rendering resumes with a freshly rebuilt list
    scrollBox:SetUpdateLocked(false)
    ui.hideSearchResultsUnavailable()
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

---@param frame table
function private.resetApplicationTitle(frame)
    frame.EntryName:ClearText()
    frame.EntryName:ClearAllPoints()
    frame.EntryName:SetPoint('TOPLEFT', frame.InfoBackground, 'TOPLEFT', 12, -10)
end

---@param frame table
function private.showRestrictedApplicationInfo(frame)
    local info = C_LFGList.GetActiveEntryInfo()
    local activity = info and C_LFGList.GetActivityInfoTable(info.activityIDs[1])
    local activityName = activity and activity.fullName or ''

    -- clear any secret geometry left by the previously displayed listing text
    private.resetApplicationTitle(frame)
    frame.EntryName:SetText(info and info.name)

    local description = frame.DescriptionFrame
    description.Text:ClearText()
    description.Text:ClearAllPoints()
    description.Text:SetAllPoints(description)
    description.Text:SetText(activityName)
    description.activityName = activityName
    description.comment = ''

    frame.PrivateGroup:SetText('')
    frame.ItemLevel:SetText('')
    frame.VoiceChatFrame:Hide()
    frame.AutoAcceptButton:Hide()
    frame.RatingColumnHeader:SetShown(activity and (activity.isMythicPlusActivity or activity.isRatedPvpActivity) or false)

    private.showRestrictedApplicationActions(frame)
end

---@param frame table
function private.showRestrictedApplicationActions(frame)
    frame.EditButton:Hide()
    frame.BrowseGroupsButton:Hide()
    frame.RemoveEntryButton:ClearAllPoints()
    frame.RemoveEntryButton:SetPoint('BOTTOMLEFT', frame, 'BOTTOMLEFT', -3, 4)
    frame.RemoveEntryButton:SetShown(UnitIsGroupLeader('player', LE_PARTY_CATEGORY_HOME))
end
