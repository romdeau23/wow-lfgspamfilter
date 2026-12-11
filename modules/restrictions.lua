---@class Addon
local addon = select(2, ...)
local restrictions, private = addon.module(), {}
addon.restrictions = restrictions

local restricted

function restrictions.init()
    addon.on('PLAYER_ENTERING_WORLD', private.update)
    addon.on('ZONE_CHANGED_NEW_AREA', private.update)
    addon.on('ADDON_RESTRICTION_STATE_CHANGED', private.update)

    private.update()
end

---@return boolean
function restrictions.isRestricted()
    return restricted ~= false
end

function private.update()
    local currentlyRestricted = (
        C_RestrictedActions.GetAddOnRestrictionState(Enum.AddOnRestrictionType.Chat) ~= Enum.AddOnRestrictionState.Inactive
    )

    if currentlyRestricted == restricted then
        return
    end

    restricted = currentlyRestricted

    if restricted then
        addon.ui.setFilterInverted(false)
        addon.ui.banButton.hide()
        addon.ui.statusButton.showUnavailable()
    end

    addon.taint.onRestrictionsChanged(restricted)
    addon.search.onRestrictionsChanged(restricted)
end
