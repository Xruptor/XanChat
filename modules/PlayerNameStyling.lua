--[[
	PlayerNameStyling.lua - Player name styling and formatting for XanChat
]]

local ADDON_NAME, private = ...
local addon = _G[ADDON_NAME]

addon.private = private or addon.private
addon.L = (private and private.L) or addon.L or {}

-- ============================================================================
-- COLOR UTILITIES
-- ============================================================================

local function clamp01(v)
	v = tonumber(v) or 1
	if v < 0 then return 0 elseif v > 1 then return 1 end
	return v
end

local function RGBAToHex(r, g, b, a)
	return string.format("%02X%02X%02X%02X", clamp01(a) * 255, clamp01(r) * 255, clamp01(g) * 255, clamp01(b) * 255)
end

local function HexToRGBA(hex)
	if type(hex) ~= "string" or #hex < 8 then
		return 1, 1, 1, 1
	end
	local a = tonumber(string.sub(hex, 1, 2), 16)
	local r = tonumber(string.sub(hex, 3, 4), 16)
	local g = tonumber(string.sub(hex, 5, 6), 16)
	local b = tonumber(string.sub(hex, 7, 8), 16)
	if not (a and r and g and b) then
		return 1, 1, 1, 1
	end
	return r / 255, g / 255, b / 255, a / 255
end

local function wrapInColor(text, r, g, b)
	if not text or text == "" or not r or not g or not b then return text end
	return "|c"..RGBAToHex(r, g, b, 1)..text.."|r"
end

-- ============================================================================
-- TIMERUNNING ICON HANDLING
-- ============================================================================

local function addTimeRunningIcon(guid, stylizedName, isSecret)
	if not stylizedName then
		return ""
	end
	if isSecret or type(guid) ~= "string" or addon.isSecretValue(guid) then
		return stylizedName
	end

	local C_ChatInfo = _G.C_ChatInfo
	if not (C_ChatInfo and C_ChatInfo.IsTimerunningPlayer and _G.TimerunningUtil and _G.TimerunningUtil.AddSmallIcon) then
		return stylizedName
	end
	if not C_ChatInfo.IsTimerunningPlayer(guid) then
		return stylizedName
	end

	return _G.TimerunningUtil.AddSmallIcon(stylizedName)
end

-- ============================================================================
-- EVENT TYPE FILTERING
-- ============================================================================

local SKIP_STYLING_EVENTS = {
	BN_INLINE_TOAST_ALERT = true,
	BN_INLINE_TOAST_BROADCAST = true,
	BN_INLINE_TOAST_BROADCAST_INFORM = true,
	BN_INLINE_TOAST_CONVERSATION = true,
	BN_WHISPER_PLAYER_OFFLINE = true,
	SYSTEM = true,
	AFK = true,
	DND = true,
	ADDON = true,
	ERRORS = true,
	CHANNEL_NOTICE = true,
	CHANNEL_NOTICE_USER = true,
	CHANNEL_LIST = true,
	TRADESKILLS = true,
	PET_INFO = true,
	COMBAT_MISC_INFO = true,
	COMBAT_XP_GAIN = true,
	COMBAT_FACTION_CHANGE = true,
	COMBAT_HONOR_GAIN = true,
	IGNORED = true,
	FILTERED = true,
	RESTRICTED = true,
	PING = true,
	EMOTE = true,
	TEXT_EMOTE = true,
	-- NPC/non-player messages
	MONSTER_SAY = true,
	MONSTER_YELL = true,
	MONSTER_WHISPER = true,
	MONSTER_EMOTE = true,
	MONSTER_PARTY = true,
	MONSTER_RAID = true,
	RAID_BOSS_EMOTE = true,
	RAID_BOSS_WHISPER = true,
	OPENING = true,
	PET_BATTLE_COMBAT_LOG = true,
	PET_BATTLE_INFO = true,
	BG_SYSTEM_ALLIANCE = true,
	BG_SYSTEM_HORDE = true,
	BG_SYSTEM_NEUTRAL = true,
	VOICE_TEXT = true,
	-- plain text lines, the default UI never puts a player in front of these
	LOOT = true,
	MONEY = true,
	CURRENCY = true,
	SKILL = true,
	TARGETICONS = true,
	COLLECTED_APPEARANCE = true,
}

local function shouldSkipStyling(chatType)
	return SKIP_STYLING_EVENTS[chatType] or false
end

-- ============================================================================
-- HELPER FUNCTIONS
-- ============================================================================

local function getClassColor(playerClass)
	if type(playerClass) ~= "string" or playerClass == "" then return nil end
	local colors = _G.CUSTOM_CLASS_COLORS or _G.RAID_CLASS_COLORS
	local color = colors and colors[playerClass]
	if not color and _G.RAID_CLASS_COLORS then
		color = _G.RAID_CLASS_COLORS[playerClass]
	end
	return color
end

local function getColoredLevel(level)
	if type(level) ~= "number" or level <= 0 then return "" end

	local colorFunc = _G.GetQuestDifficultyColor or _G.GetDifficultyColor
	if not colorFunc then return tostring(level) end

	local difficultyColor = colorFunc(level)
	if not difficultyColor then return tostring(level) end

	return wrapInColor(tostring(level), difficultyColor.r, difficultyColor.g, difficultyColor.b)
end

-- ============================================================================
-- PLAYER LINK GENERATION
-- ============================================================================
-- Link parts can be secret during lockdown (sender, chat target, bnSenderID).
-- string.format accepts secret values from tainted code, tostring and comparisons do not,
-- so every part goes through format with an "or" default and is never compared.

local function createPlayerLink(m, linkTarget, displayText)
	if not linkTarget or not displayText then return nil end

	local chatType = m.chat_type or ""

	if chatType == "ACHIEVEMENT" or chatType == "GUILD_ACHIEVEMENT" then
		return string.format("|Hplayer:%s|h[%s]|h", linkTarget, displayText)
	end

	if chatType == "COMMUNITIES_CHANNEL" then
		-- the community line info is secret during lockdown and cannot be indexed
		local C_Club = _G.C_Club
		local messageInfo, clubId, streamId
		if C_Club and C_Club.GetInfoFromLastCommunityChatLine then
			messageInfo, clubId, streamId = C_Club.GetInfoFromLastCommunityChatLine()
		end
		if not messageInfo or addon.isSecretValue(messageInfo) or (_G.canaccesstable and not _G.canaccesstable(messageInfo)) then
			return "[" .. displayText .. "]"
		end

		local messageId = messageInfo.messageId
		if not messageId or addon.isSecretValue(messageId) or (_G.canaccesstable and not _G.canaccesstable(messageId)) then
			return "[" .. displayText .. "]"
		end

		local bnetID = m.arg13
		local isBattleNetCommunity = addon.isSecretValue(bnetID) or (bnetID ~= nil and bnetID ~= 0)
		if isBattleNetCommunity then
			return string.format("|HBNplayerCommunity:%s:%s:%s:%s:%s:%s|h[%s]|h",
				linkTarget, bnetID, clubId or "", streamId or "", messageId.epoch or "", messageId.position or "", displayText)
		end
		return string.format("|HplayerCommunity:%s:%s:%s:%s:%s|h[%s]|h",
			linkTarget, clubId or "", streamId or "", messageId.epoch or "", messageId.position or "", displayText)
	end

	if chatType == "BN_WHISPER" or chatType == "BN_WHISPER_INFORM" or chatType == "BN_CONVERSATION" then
		if m.arg13 then
			return string.format("|HBNplayer:%s:%s:%s:%s:%s|h[%s]|h", linkTarget, m.arg13, m.LINE_ID or 0, m.CHATGROUP or 0, m.chat_target or "", displayText)
		end
		return "[" .. displayText .. "]"
	end

	return string.format("|Hplayer:%s:%s:%s:%s|h[%s]|h", linkTarget, m.LINE_ID or 0, m.CHATGROUP or 0, m.chat_target or "", displayText)
end

-- ============================================================================
-- PLAYER SECTION FORMATTING
-- ============================================================================

local function StylePlayerSection(m)
	if not m then return end

	local chatType = m.chat_type or ""
	if shouldSkipStyling(chatType) then
		if addon.debugChat then
			addon.dbg("StylePlayerSection: skipping special event: "..addon.dbgSafeValue(chatType))
		end
		return
	end

	local playerName = m.player_name
	local isSecret = addon.isSecretValue(playerName)
	if not playerName or (not isSecret and playerName == "") then
		return
	end

	local debugging = addon.debugChat
	local db = _G.XCHT_DB
	local styleEnabled = db and db.enablePlayerChatStyle
	local shouldStyle = false
	if styleEnabled and addon.isFilterListEnabled then
		shouldStyle = addon:searchFilterList(m.EVENT)
	end
	local fullStyle = styleEnabled and shouldStyle and not isSecret

	if debugging then
		addon.dbg("StylePlayerSection: enablePlayerChatStyle="..tostring(styleEnabled).." isSecret="..tostring(isSecret).." shouldStyle="..tostring(shouldStyle))
	end

	local playerInfo
	if not isSecret and addon.getPlayerInfo then
		playerInfo = addon.getPlayerInfo(m.player_guid, m.player_name_with_realm, playerName, m.server_name)
		if debugging then
			addon.dbg("-->player list lookup: guid="..addon.dbgSafeValue(m.player_guid).." found="..tostring(playerInfo and "yes" or "no"))
		end
	end

	local playerClass = m.player_class
	local coloredPlayerName = playerName

	-- the name can come back plain from the chat line lookup while the class from the
	-- guid lookup is secret, a secret class is only ever passed to C_ClassColor
	if isSecret or addon.isSecretValue(playerClass) then
		-- secret fallback: class from the guid, GetPlayerInfoByGUID accepts secret guids
		if not playerClass and m.player_guid and _G.GetPlayerInfoByGUID then
			playerClass = select(2, _G.GetPlayerInfoByGUID(m.player_guid))
		end
		if debugging then
			addon.dbg("StylePlayerSection: secret fallback guid="..addon.dbgSafeValue(m.player_guid).." class="..addon.dbgSafeValue(playerClass))
		end
		if playerClass and _G.C_ClassColor then
			local classColor = _G.C_ClassColor.GetClassColor(playerClass)
			if classColor then
				coloredPlayerName = classColor:WrapTextInColorCode(coloredPlayerName)
			end
		end
	else
		if (not playerClass or playerClass == "") and playerInfo and playerInfo.class then
			playerClass = playerInfo.class
		end

		local colorApplied = false
		if fullStyle and addon.isSafeString(m.OUTPUT) then
			-- prefer the color Blizzard used for the name, it respects class color settings
			local escaped = string.gsub(playerName, "([%-%^%$%(%)%%%[%]%.%*%+%?])", "%%%1")
			local output = m.OUTPUT
			local colorMatch = string.match(output, "|c[fF][fF](%x%x%x%x%x%x)%["..escaped.."%]|r")
				or string.match(output, "|c[fF][fF](%x%x%x%x%x%x)"..escaped.."|r")
				or string.match(output, "|c[fF][fF](%x%x%x%x%x%x)%|"..escaped.."|h")
			if colorMatch then
				coloredPlayerName = "|cff"..colorMatch..playerName.."|r"
				colorApplied = true
				if debugging then
					addon.dbg("StylePlayerSection: Extracted class color from Blizzard output extractedColor="..colorMatch.." coloredPlayerName="..addon.dbgSafeValue(coloredPlayerName))
				end
			end
		end

		if not colorApplied then
			local classColor = getClassColor(playerClass)
			if classColor then
				coloredPlayerName = wrapInColor(playerName, classColor.r, classColor.g, classColor.b)
			end
		end
	end

	-- levels are part of the stylized names option. Newer clients return the level with
	-- the guid lookup (secret during lockdown, then it can only be shown as is).
	local displayText = coloredPlayerName
	if styleEnabled and shouldStyle then
		local level = m.player_level
		if addon.isSecretValue(level) then
			-- no comparisons or colors possible, show it as is
			displayText = level..":"..coloredPlayerName
		else
			if (type(level) ~= "number" or level <= 0) and playerInfo then
				level = tonumber(playerInfo.level)
			end
			local coloredLevel = getColoredLevel(level)
			if coloredLevel ~= "" then
				displayText = coloredLevel..":"..coloredPlayerName
			end
		end
	end
	displayText = addTimeRunningIcon(m.player_guid, displayText, isSecret)
	if not isSecret then
		displayText = addon.API.ProcessSenderNameFilters(m.EVENT, displayText, m.ARGS)
	end

	-- Ambiguate cannot be called on secret values
	local linkTarget = m.sender_name
	if linkTarget and not isSecret and addon.isSafeString(linkTarget) and _G.Ambiguate then
		linkTarget = _G.Ambiguate(linkTarget, "none")
	end

	local playerLink = createPlayerLink(m, linkTarget, displayText)
	if playerLink then
		m.player_link = playerLink
		m.styled_player_name = playerLink
		if debugging then
			addon.dbg("-->clickable player_link created: "..addon.dbgSafeValue(playerLink).." isSecret="..tostring(isSecret))
		end
	else
		m.styled_player_name = "["..displayText.."]"
		if debugging then
			addon.dbg("-->stylized_player_name (non-clickable): "..addon.dbgSafeValue(m.styled_player_name))
		end
	end
end

-- ============================================================================
-- CHANNEL ENTER/LEAVE NOTICES
-- ============================================================================

local NOTICE_EVENTS = {
	"CHAT_MSG_CHANNEL_NOTICE",
	"CHAT_MSG_CHANNEL_JOIN",
	"CHAT_MSG_CHANNEL_LEAVE",
}

local function checkNoticeFilter()
	return (_G.XCHT_DB and _G.XCHT_DB.disableChatEnterLeaveNotice) and true or false
end

-- The filter is always registered and reads the setting on every call, so toggling the option needs no reload
local function setDisableChatEnterLeaveNotice()
	if addon._noticeFilterRegistered then return end

	for i = 1, #NOTICE_EVENTS do
		addon.API.AddMessageEventFilter(NOTICE_EVENTS[i], checkNoticeFilter)
	end
	addon._noticeFilterRegistered = true
end

-- ============================================================================
-- EXPORT FUNCTIONS TO ADDON
-- ============================================================================

addon.StylePlayerSection = StylePlayerSection
addon.createPlayerLink = createPlayerLink
addon.checkNoticeFilter = checkNoticeFilter
addon.setDisableChatEnterLeaveNotice = setDisableChatEnterLeaveNotice
addon.RGBAToHex = RGBAToHex
addon.HexToRGBA = HexToRGBA
addon.wrapInColor = wrapInColor
addon.SKIP_STYLING_EVENTS = SKIP_STYLING_EVENTS
