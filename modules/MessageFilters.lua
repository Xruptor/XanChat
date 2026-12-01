--[[
	MessageFilters.lua - Channel join/leave/changed suppression for XanChat

	The notice filter registered in PlayerNameStyling.lua normally drops these first.
	This check covers lines that reach the output step anyway.
]]

local ADDON_NAME, private = ...
local addon = _G[ADDON_NAME]

addon.private = private or addon.private
addon.L = (private and private.L) or addon.L or {}

local FILTER_EVENTS = {
	CHAT_MSG_CHANNEL_NOTICE = true,
	CHAT_MSG_CHANNEL_JOIN = true,
	CHAT_MSG_CHANNEL_LEAVE = true,
}

local function shouldSuppressJoinLeaveMessage(event)
	if not (_G.XCHT_DB and _G.XCHT_DB.disableChatEnterLeaveNotice) then
		return false
	end
	return FILTER_EVENTS[event] or false
end

addon.shouldSuppressJoinLeaveMessage = shouldSuppressJoinLeaveMessage
