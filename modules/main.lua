---@class Addon
local addon = select(2, ...)
local main, private = addon.module(), {}
addon.main = main

local config = addon.config
local ui = addon.ui
local tempBan = addon.tempBan
local search = addon.search
local filter = addon.filter

function main.init()
    hooksecurefunc(C_ReportSystem, 'SendReport', private.onReport)
    hooksecurefunc(C_LFGList, 'ReportGroupAsAdvertisement', private.onAdReport)
end

---@param name string
---@param temporary boolean
function main.banPlayer(name, temporary)
    local normalizedName = filter.normalizePlayerName(name)

    if not normalizedName then
        return
    end

    if temporary then
        tempBan.ban(normalizedName)
    else
        config.banPlayer(normalizedName)
    end

    search.refresh()

    if ui.options.isOpen() then
        ui.options.updateState()
    end
end

---@param reportInfo table see ReportInfoMixin
---@param reportPlayerLocation unknown unused
function private.onReport(reportInfo, reportPlayerLocation)
    if addon.restrictions.isRestricted() then
        return
    end

    if
        reportInfo.reportType == Enum.ReportType.GroupFinderPosting
        and reportInfo.groupFinderSearchResultID
        and reportInfo.minorCategoryFlags
        and bit.band(reportInfo.minorCategoryFlags, Enum.ReportMinorCategory.Advertisement) ~= 0
        and ReportFrame.playerName
    then
        main.banPlayer(ReportFrame.playerName, false)
    end
end

---@param searchResultId number
function private.onAdReport(searchResultId)
    if addon.restrictions.isRestricted() then
        return
    end

    local info = C_LFGList.GetSearchResultInfo(searchResultId)

    if info and info.leaderName then
        main.banPlayer(info.leaderName, false)
    end
end
