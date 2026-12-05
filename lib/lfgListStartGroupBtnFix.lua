-- Standalone fix for taint issues with the LFG "Start a Group" button

if _LFGListStartGroupBtnFix then
    return -- load only once
end

local fix = {}
local wrappedButtons = {}

_LFGListStartGroupBtnFix = fix

local function WrapButton(button)
    if wrappedButtons[button] then
        return
    end

    local originalOnClick = button:GetScript('OnClick')
    button:SetScript('OnClick', function (self, ...)
        -- LFG UI hides the SearchPanel before quest auto-creation. Hiding the click source loses hardware-event authorization on a tainted path.
        -- The original handler does not use this parent, so detach temporarily and restore it after.
        local parent = self:GetParent()

        self:SetParent(UIParent)
        xpcall(originalOnClick, CallErrorHandler, self, ...)
        self:SetParent(parent)
    end)
    wrappedButtons[button] = true
end

local function OnAcquiredFrame(_, frame, elementData)
    if elementData.startGroup then
        -- LFGStartGroupButtonListTemplate contains one child button
        local button = frame:GetChildren()
        WrapButton(button)
    end
end

local function Initialize()
    local scrollBox = LFGListFrame.SearchPanel.ScrollBox

    WrapButton(scrollBox.StartGroupButton)
    scrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnAcquiredFrame, OnAcquiredFrame, fix)
    scrollBox:ForEachFrame(function (frame)
        OnAcquiredFrame(fix, frame, frame:GetElementData())
    end)
end

if C_AddOns.IsAddOnLoaded('Blizzard_GroupFinder') then
    Initialize()
else
    local loader = CreateFrame('Frame')

    loader:RegisterEvent('ADDON_LOADED')
    loader:SetScript('OnEvent', function (self, _, addonName)
        if addonName == 'Blizzard_GroupFinder' then
            self:UnregisterEvent('ADDON_LOADED')
            Initialize()
        end
    end)
end
