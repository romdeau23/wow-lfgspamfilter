---@class Addon
local addon = select(2, ...)
local search, private = addon.module(), {}
addon.search = search

local config = addon.config
local ui = addon.ui
local filter = addon.filter
local upstreamResults
local hasPublishedResults = false
local resultsSuppressed = false

function search.init()
    hooksecurefunc('LFGListSearchPanel_UpdateResults', private.onResultsUpdated)

    if C_AddOns.IsAddOnLoaded('PremadeGroupsFilter') and private.tryHookPgf() then
        return
    end

    hooksecurefunc('LFGListSearchPanel_UpdateResultList', private.onResultListUpdated)
end

---@param restricted boolean
function search.onRestrictionsChanged(restricted)
    upstreamResults = nil

    if restricted then
        -- addons are now restricted
        -- suspend search results only when the UI is tainted by a previous publication
        if hasPublishedResults then
            resultsSuppressed = true
            ui.suspendSearchResults()
        end

        return
    end

    -- addon restrictions are gone
    if resultsSuppressed then
        resultsSuppressed = false
        ui.resumeSearchResults()
    end

    if ui.isLfgSearchOpen() then
        ui.resetSearchEntryNames()
        LFGListSearchPanel_UpdateResultList(LFGListFrame.SearchPanel)
    end
end

function private.onResultsUpdated()
    if resultsSuppressed then
        ui.showSearchResultsUnavailable()
    end
end

---@param frame table
function private.onResultListUpdated(frame)
    if addon.restrictions.isRestricted() then
        return
    end
    private.setResults(frame.results or {})
end

---@param results number[]
function private.setResults(results)
    upstreamResults = CopyTable(results)
    search.refresh()
end

function search.refresh()
    if addon.restrictions.isRestricted() or not upstreamResults or not ui.isLfgSearchOpen() then
        return
    end

    local filteredResults

    if config.isIgnoredCategory(ui.getCurrentLfgCategory()) then
        ui.statusButton.updateInactive()

        if tCompare(upstreamResults, LFGListFrame.SearchPanel.results or {}) then
            -- don't republish unnecessarily
            return
        end

        filteredResults = CopyTable(upstreamResults)
    else
        local inverted = ui.isFilterInverted()
        local numAccepted, numRejected

        filteredResults, numAccepted, numRejected = filter.apply(upstreamResults, inverted)
        ui.statusButton.updateActive(numAccepted, numRejected, inverted)
    end

    private.publish(filteredResults)
end

---@param filteredResults number[]
function private.publish(filteredResults)
    if not hasPublishedResults then
        hasPublishedResults = true

        -- results will get tainted at this point - stop future sorts while in a suppressed state
        local originalSort = LFGListUtil_SortSearchResults
        LFGListUtil_SortSearchResults = function (frame, ...)
            if not resultsSuppressed or frame ~= LFGListFrame.SearchPanel then
                return originalSort(frame, ...)
            end
        end
    end

    local frame = LFGListFrame.SearchPanel
    frame.results = filteredResults
    frame.totalResults = private.getDisplayedResultCount(filteredResults, frame.applications)
    LFGListSearchPanel_UpdateResults(frame)
end

---@param results number[]
---@param applications number[]
---@return integer
function private.getDisplayedResultCount(results, applications)
    local count = #results
    local seen = {}

    for _, resultId in ipairs(results) do
        seen[resultId] = true
    end

    -- LFG UI appends pending applications even when they aren't in results
    -- include them so the empty-list controls don't overlap application rows
    for _, resultId in ipairs(applications) do
        if not seen[resultId] then
            count = count + 1
            seen[resultId] = true
        end
    end

    return count
end

---@return boolean
function private.tryHookPgf()
    -- PGF filters a working list in DoFilterSearchResults, then publishes it in FilterSearchResults
    -- if it skips filtering, use its cached unfiltered results instead
    local installed = false
    local filteredResults

    return (xpcall(
        function ()
            local PGF = PremadeGroupsFilter.Debug

            assert(type(PGF.currentSearchResults) == 'table', 'PGF search result cache unavailable')

            hooksecurefunc(PGF, 'DoFilterSearchResults', function (results)
                if installed then
                    if addon.restrictions.isRestricted() then
                        filteredResults = nil
                    else
                        filteredResults = CopyTable(results)
                    end
                end
            end)

            hooksecurefunc(PGF, 'FilterSearchResults', function ()
                if installed then
                    if addon.restrictions.isRestricted() then
                        filteredResults = nil
                        return
                    end

                    local results = filteredResults or PGF.currentSearchResults
                    filteredResults = nil
                    private.setResults(results)
                end
            end)

            installed = true
        end,
        CallErrorHandler
    ))
end
