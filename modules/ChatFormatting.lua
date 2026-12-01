--[[
	ChatFormatting.lua - Builds the final chat line for XanChat

	Player chat lines are put together the same way the default UI does it:
	[timestamp][channel] format(CHAT_<TYPE>_GET, flag..player) [language] [mobile] message
	so "says:", "whispers:", "To" and the short name templates all come from the same strings.

	Do not call FormatChatMessage() for secret payloads. Secret messages use the
	lockdown path in XanChat.lua, which only concatenates.
]]

local ADDON_NAME, private = ...
local addon = _G[ADDON_NAME]

addon.private = private or addon.private
addon.L = (private and private.L) or addon.L or {}

-- All possible data keys that can be populated from a chat event
local CHAT_DATA_KEYS = {
	"prefix_text", "type_prefix", "type_format", "channel_link", "channel_number", "channel_name", "channel_full_name", "zone_name",
	"player_flag", "timerunner", "player_link", "player_guid", "player_name", "player_name_with_realm", "player_class", "non_player_name", "server_name", "server_separator",
	"type_postfix", "language", "mobile_icon", "message_text", "postfix_text", "styled_player_name", "PRE", "POST"
}

local sectionOriginal = {}
local sectionWorking = { ORG = sectionOriginal }

local function getSafeValue(m, field)
	local value = m and m[field]
	if type(value) ~= "string" or not addon.isSafeString(value) then return "" end
	return value
end

local function resetSectionBuffer(buffer)
	wipe(buffer)
	for i = 1, #CHAT_DATA_KEYS do
		buffer[CHAT_DATA_KEYS[i]] = ""
	end
end

local function prepareWorkingSections()
	wipe(sectionWorking)
	for k, v in pairs(sectionOriginal) do
		sectionWorking[k] = v
	end
	sectionWorking.ORG = sectionOriginal
	return sectionWorking
end

-- ============================================================================
-- PLAYER LINE PIECES
-- ============================================================================

local function getPlayerDisplay(m)
	local styled = getSafeValue(m, "styled_player_name")
	if styled ~= "" then return styled end

	local link = getSafeValue(m, "player_link")
	if link ~= "" then return link end

	local playerName = getSafeValue(m, "player_name")
	if playerName ~= "" then
		local serverName = getSafeValue(m, "server_name")
		if serverName ~= "" then
			return playerName..getSafeValue(m, "server_separator")..serverName
		end
		return playerName
	end
	return ""
end

-- "[Name] says: " / "|Hchannel:guild|h[G]|h [Name]: " etc.
local function buildTypeHeader(m, playerDisplay)
	local fmt = getSafeValue(m, "type_format")
	local nameText = getSafeValue(m, "player_flag")..playerDisplay

	if fmt ~= "" then
		local ok, header = pcall(string.format, fmt, nameText, nameText)
		if ok and header then
			return header
		end
	end

	if nameText ~= "" then
		return nameText..": "
	end
	return ""
end

-- Everything that goes in front of the message text for a player line
local function BuildMessagePrefix(m)
	if m == nil or m == false then
		m = sectionWorking
	end

	local parts = {
		addon.API.GetTimestamp(),
		addon.buildChannelPrefix and addon.buildChannelPrefix(m) or "",
		buildTypeHeader(m, getPlayerDisplay(m)),
	}

	local language = getSafeValue(m, "language")
	if language ~= "" then
		parts[#parts + 1] = "["..language.."] "
	end

	parts[#parts + 1] = getSafeValue(m, "mobile_icon")

	return table.concat(parts)
end

-- ============================================================================
-- FORMAT
-- ============================================================================

local function replaceFirstPlaceholder(text, replacement)
	local ok, result = pcall(string.format, text, replacement)
	if ok and result then
		return result
	end
	return (addon.SafeGSub(text, "%%[1-9]?%$?[sd]", (string.gsub(replacement, "%%", "%%%%")), 1))
end

local function FormatChatMessage(m)
	if m == nil or m == false then
		m = sectionWorking
	end

	local messageText = getSafeValue(m, "message_text")
	local kind = m.FORMAT_KIND

	if kind == "ARG1" then
		return messageText
	elseif kind == "ACHIEVEMENT" then
		local playerDisplay = getPlayerDisplay(m)
		if playerDisplay == "" then return messageText end
		return replaceFirstPlaceholder(messageText, playerDisplay)
	elseif kind == "GUILD_ITEM_LOOTED" then
		local playerDisplay = getPlayerDisplay(m)
		if playerDisplay == "" then return messageText end
		return (string.gsub(messageText, "%$s", (string.gsub(playerDisplay, "%%", "%%%%"))))
	end

	return BuildMessagePrefix(m)..messageText
end

-- ============================================================================
-- EXPORT FUNCTIONS TO ADDON
-- ============================================================================

addon.FormatChatMessage = FormatChatMessage
addon.BuildMessagePrefix = BuildMessagePrefix
addon.CHAT_DATA_KEYS = CHAT_DATA_KEYS
addon.resetSectionBuffer = resetSectionBuffer
addon.prepareWorkingSections = prepareWorkingSections
addon.sectionOriginal = sectionOriginal
addon.sectionWorking = sectionWorking
