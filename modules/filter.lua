---@class Addon
local addon = select(2, ...)
local filter, private = addon.module(), {}
addon.filter = filter

local config = addon.config
local tempBan = addon.tempBan

---@param results number[]
---@param inverted boolean
---@return number[] results
---@return integer numAccepted
---@return integer numRejected
function filter.apply(results, inverted)
    local filtered = {}

    for _, resultId in ipairs(results) do
        local info = C_LFGList.GetSearchResultInfo(resultId)

        if info then
            local accepted = private.accept(info)

            if inverted then
                accepted = not accepted
            end

            if accepted then
                filtered[#filtered + 1] = resultId
            end
        end
    end

    return filtered, #filtered, #results - #filtered
end

---@param info LfgSearchResultData
---@return boolean
function private.accept(info)
    if config.db.maxAge and info.age > config.db.maxAge then
        return false -- max age exceeded
    end

    if info.leaderName then
        local leaderName = filter.normalizePlayerName(info.leaderName)

        if leaderName then
            if config.db.filterBanned and config.isBannedPlayer(leaderName) then
                return false -- banned player
            end

            if tempBan.isBanned(leaderName) then
                return false -- temp banned player
            end
        end
    end

    if config.db.noCarry and info.generalPlaystyle == Enum.LFGEntryGeneralPlaystyle.Expert then
        return false -- "carry offered"
    end

    -- all ok
    return true
end

---@param name string
---@return string?
function filter.normalizePlayerName(name)
    local dashPos = string.find(name, '-', 1, true)

    if not dashPos then
        local currentRealmName = GetNormalizedRealmName()

        if not currentRealmName then
            return nil -- might be unavailable during loading screens
        end

        name = name .. '-' .. currentRealmName
    end

    return name
end
