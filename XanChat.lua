--[[
	XanChat chat pipeline
]]

local ADDON_NAME, private = ...
local addon = _G[ADDON_NAME]

addon.private = private or addon.private
addon.L = (private and private.L) or addon.L or {}

-- ============================================================================
-- SECRET VALUE HANDLING ARCHITECTURE
-- ============================================================================
--
-- CRITICAL: WoW protects certain values as "secret" during boss encounters
-- and other restricted contexts (chat messaging lockdown). Secret values cannot be:
--   - Modified with gsub() or other string functions
--   - Compared with other values (==, <, table keys)
--   - Measured with # or strlen
-- They CAN be concatenated, passed to string.format and passed to AddMessage.
--
-- In chat events the text (arg1), sender (arg2), arg5, guid (arg12), bnSenderID (arg13)
-- and discordInfo can be secret. Language (arg3), channel name/index/base name
-- (arg4/arg8/arg9), flags (arg6), zone channel id (arg7) and lineID (arg11) never are.
--
-- The codebase has two paths:
--   1. PROXY PATH: For normal messages (safe to process and modify)
--   2. DIRECT SAFE PATH: For secret payloads (concatenation and format only, no gsub)
--
-- When modifying this code, ensure secret value handling is preserved!
-- ============================================================================

local strsub = string.sub
local isSecretValue = addon.isSecretValue
local isSafeString = addon.isSafeString
local SafeType = addon.SafeType
local API = addon.API

-- ============================================================================
-- WOW PROJECT DETECTION
-- ============================================================================

local WOW_PROJECT_ID = _G.WOW_PROJECT_ID
local WOW_PROJECT_MAINLINE = _G.WOW_PROJECT_MAINLINE

-- IsRetail means the mainline chat UI (Edit Mode, minimal scroll bar, no scroll buttons).
-- WoW Forever loads that same UI under a different project, so it is detected by the
-- chat frame's ScrollBar, which only the mainline chat frame template has.
local chatFrame1 = _G.ChatFrame1
addon.IsRetail = WOW_PROJECT_ID == WOW_PROJECT_MAINLINE or (chatFrame1 ~= nil and chatFrame1.ScrollBar ~= nil)
addon.IsClassic = WOW_PROJECT_ID == _G.WOW_PROJECT_CLASSIC
addon.IsWLK_C = WOW_PROJECT_ID == _G.WOW_PROJECT_WRATH_CLASSIC

-- ============================================================================
-- EVENT CALLBACK SYSTEM
-- ============================================================================

local FRAME_EVENTS = {
	FRAME_MESSAGE = "XanChat_FrameMessage",
	PRE_ADDMESSAGE = "XanChat_PreAddMessage",
	POST_ADDMESSAGE = "XanChat_PostAddMessage",
	POST_ADDMESSAGE_BLOCKED = "XanChat_PostAddMessageBlocked",
}
addon.FRAME_EVENTS = FRAME_EVENTS

-- avoids building callback arguments when nobody listens
local function hasCallbacks(name)
	local registry = addon.callbacks
	local events = registry and registry.events
	-- rawget: the events table creates entries on plain lookups
	local list = events and rawget(events, name)
	return list ~= nil and next(list) ~= nil
end

-- ============================================================================
-- MESSAGE KINDS
-- ============================================================================
-- How the final line is built for each chat type:
--   PLAYER      [channel] CHAT_<TYPE>_GET with the player link, then the message
--   ARG1        the message only (system, loot, combat ...)
--   ACHIEVEMENT the message with %s replaced by the player link
--   GUILD_ITEM_LOOTED  the message with $s replaced by the player link
--   OUTPUT      Blizzard's own line (notices, emotes, NPC speech ...)

local OUTPUT_TYPES = {
	CHANNEL_NOTICE = true,
	CHANNEL_NOTICE_USER = true,
	CHANNEL_JOIN = true,
	CHANNEL_LEAVE = true,
	CHANNEL_LIST = true,
	EMOTE = true,
	TEXT_EMOTE = true,
	PING = true,
	IGNORED = true,
	FILTERED = true,
	RESTRICTED = true,
	VOICE_TEXT = true,
	PET_BATTLE_COMBAT_LOG = true,
	PET_BATTLE_INFO = true,
	BN_INLINE_TOAST_ALERT = true,
	BN_INLINE_TOAST_BROADCAST = true,
	BN_INLINE_TOAST_BROADCAST_INFORM = true,
	BN_INLINE_TOAST_CONVERSATION = true,
}

local function getTypeFormat(chatType)
	local key = "CHAT_"..chatType.."_GET"
	local fmt
	if _G.XCHT_DB and _G.XCHT_DB.shortNames then
		fmt = addon.L[key]
	end
	fmt = fmt or _G[key]
	if type(fmt) == "string" then
		return fmt
	end
	return nil
end

local function getMessageKind(chatType, typeFormat, isFromDiscord)
	if OUTPUT_TYPES[chatType] or addon.isNPCSpeechType(chatType) or isFromDiscord then
		return "OUTPUT"
	elseif addon.isArg1OnlyType(chatType) then
		return "ARG1"
	elseif addon.ACHIEVEMENT_TYPES[chatType] then
		return "ACHIEVEMENT"
	elseif chatType == "GUILD_ITEM_LOOTED" then
		return "GUILD_ITEM_LOOTED"
	elseif not typeFormat then
		return "OUTPUT"
	end
	return "PLAYER"
end

-- ============================================================================
-- HELPER FUNCTIONS
-- ============================================================================

local function isChatMessageEvent(event)
	return type(event) == "string" and strsub(event, 1, 8) == "CHAT_MSG"
end

local function lockAllChatFrames()
	for i = 1, addon.GetNumChatWindows() do
		local f = _G["ChatFrame"..i]
		if f then
			if _G.SetChatWindowLocked then
				_G.SetChatWindowLocked(i, true)
			end
			if _G.FCF_SetLocked then
				_G.FCF_SetLocked(f, true)
			end
		end
	end
end

local function parsePlayerName(name)
	if not isSafeString(name) then return nil, nil end
	return string.match(name, "([^%-]+)%-?(.*)")
end

local function printToChat(message)
	if _G.DEFAULT_CHAT_FRAME and _G.DEFAULT_CHAT_FRAME.AddMessage then
		_G.DEFAULT_CHAT_FRAME:AddMessage(message)
	end
end

-- \r in chat text breaks lines in the chat frame, the default UI does the same replace
local function cleanCarriageReturns(text)
	if not isSafeString(text) then return text end
	if string.find(text, "\r", 1, true) then
		return (string.gsub(text, "\r", " "))
	end
	return text
end

local function errorHandler(err)
	local handler = _G.geterrorhandler and _G.geterrorhandler()
	if handler then
		return handler(err)
	end
	return err
end

-- Blizzard's handler indexes discordInfo and compares its userID, so a secret or
-- inaccessible discordInfo keeps the line off the proxy path too
local function isDiscordInfoSecret(discordInfo)
	if not discordInfo then return false end
	if isSecretValue(discordInfo) then return true end
	if _G.canaccesstable and SafeType(discordInfo) == "table" and not _G.canaccesstable(discordInfo) then return true end
	return SafeType(discordInfo) == "table" and isSecretValue(discordInfo.userID)
end

-- proxy call target for xpcall, WoW's xpcall forwards the extra arguments
local function callOriginalOnProxy(self, proxyFrame, event, ...)
	return addon.callOriginalMessageHandler(self, proxyFrame, event, ...)
end

local function getChatTypeInfo(infoType)
	local ChatTypeInfo = _G.ChatTypeInfo
	if ChatTypeInfo and ChatTypeInfo[infoType] then
		return ChatTypeInfo[infoType]
	end
	return ChatTypeInfo and ChatTypeInfo.SYSTEM or { r = 1, g = 1, b = 1, id = 0 }
end

local function isChannelType(chatType)
	return chatType == "COMMUNITIES_CHANNEL" or (strsub(chatType, 1, 7) == "CHANNEL" and chatType ~= "CHANNEL_LIST")
end

-- ============================================================================
-- PLAYER NAME EXTRACTION
-- ============================================================================

local function tryGetPlayerFromGUID(guid)
	if type(guid) ~= "string" or not _G.GetPlayerInfoByGUID then
		return nil
	end
	if not isSecretValue(guid) and guid == "" then
		return nil
	end

	local _, englishClass, _, _, _, name, realmName, level = _G.GetPlayerInfoByGUID(guid)
	if name then
		return {
			player_name = name,
			player_class = englishClass,
			player_level = level,
			server_name = realmName,
			player_guid = guid,
		}
	end
	return nil
end

local function tryGetPlayerFromLineID(lineID, skipGuidLookup)
	local C_ChatInfo = _G.C_ChatInfo
	if not C_ChatInfo or type(lineID) ~= "number" or lineID <= 0 then return nil end

	if C_ChatInfo.IsValidChatLine and not C_ChatInfo.IsValidChatLine(lineID) then
		return nil
	end

	local result = {}

	if C_ChatInfo.GetChatLineSenderName then
		local nameChk = C_ChatInfo.GetChatLineSenderName(lineID)
		if nameChk then
			result.player_name_with_realm = nameChk
		end
	end

	if not skipGuidLookup and C_ChatInfo.GetChatLineSenderGUID then
		local guidChk = C_ChatInfo.GetChatLineSenderGUID(lineID)
		if guidChk then
			result.player_guid = guidChk
			local playerInfo = tryGetPlayerFromGUID(guidChk)
			if playerInfo then
				result.player_name = playerInfo.player_name
				result.player_class = playerInfo.player_class
				result.server_name = playerInfo.server_name
			end
		end
	end

	return next(result) and result or nil
end

-- secret sender: look the player up from the guid or the chat line instead
local function extractSecretPlayerInfo(arg12, arg11)
	local playerInfo = tryGetPlayerFromGUID(arg12)
	if playerInfo then
		local lineInfo = tryGetPlayerFromLineID(arg11, true)
		if lineInfo and lineInfo.player_name_with_realm then
			playerInfo.player_name_with_realm = lineInfo.player_name_with_realm
		end
	else
		playerInfo = tryGetPlayerFromLineID(arg11)
	end
	return playerInfo or {}
end

-- ============================================================================
-- PARSING
-- ============================================================================

-- Parse WoW event args into chat sections
function addon:ParseChatEvent(frame, event, ...)
	if not isChatMessageEvent(event) then
		return nil, nil
	end

	local arg1, arg2, arg3, _, _, arg6, arg7, arg8, arg9, _, arg11, arg12, arg13, arg14, _, arg16, arg17, arg18 = ...
	local arg4 = (select(4, ...))

	local debugging = addon.debugChat
	if debugging then
		addon.dbg("ParseChatEvent: START event="..event)
	end

	-- hidden sender in letterbox: only shows in the cinematic frame
	if arg16 then
		if debugging then
			addon.dbg("ParseChatEvent: passthrough (hidden sender or not chat message)")
		end
		return nil, nil
	end

	local isArg1Secret = isSecretValue(arg1)
	local isArg2Secret = isSecretValue(arg2)
	if debugging then
		addon.dbg("ParseChatEvent: isSecret="..tostring(isArg1Secret or isArg2Secret))
	end
	local chatType = strsub(event, 10)
	local info = getChatTypeInfo(chatType)
	local infoType = chatType

	if isChannelType(chatType) and type(arg8) == "number" and not isSecretValue(arg8) and arg8 > 0 then
		infoType = "CHANNEL"..arg8
		local ChatTypeInfo = _G.ChatTypeInfo
		if ChatTypeInfo and ChatTypeInfo[infoType] then
			info = ChatTypeInfo[infoType]
		end
	end

	addon.resetSectionBuffer(addon.sectionOriginal)
	local s = addon.sectionOriginal

	local chatGroup = API.GetChatCategory(chatType)
	local chatTarget = API.GetChatTarget(chatGroup, arg2, arg8)

	s.FRAME = frame
	s.LINE_ID = arg11 or 0
	s.INFOTYPE = infoType
	s.CHATTYPE = chatType
	s.EVENT = event
	s.CHATGROUP = chatGroup
	s.CHATTARGET = chatTarget
	-- ChatHistory_GetAccessID writes Blizzard's history tables, only call it when nothing is secret.
	-- Secret lines are added without access IDs, as before.
	if isArg1Secret or isArg2Secret or isSecretValue(arg12) or isSecretValue(arg13) then
		s.ACCESSID = nil
		s.TYPEID = nil
	else
		s.ACCESSID = API.GetAccessID(chatGroup, chatTarget)
		s.TYPEID = API.GetAccessID(infoType, chatTarget, arg12 or arg13)
	end
	s.chat_type = chatType
	s.chat_target = chatTarget or ""
	s.arg11 = arg11 or 0
	s.arg13 = arg13

	-- discord relayed guild chat keeps Blizzard's own formatting.
	-- discordInfo is secret during lockdown, it can only be indexed when accessible.
	local isFromDiscord = false
	if not isSecretValue(arg18) and SafeType(arg18) == "table" and (not _G.canaccesstable or _G.canaccesstable(arg18)) then
		local userID = arg18.userID
		if not isSecretValue(userID) then
			isFromDiscord = userID ~= nil and userID ~= 0
		end
	end

	s.type_format = getTypeFormat(chatType) or ""
	s.FORMAT_KIND = getMessageKind(chatType, s.type_format ~= "" and s.type_format or nil, isFromDiscord)

	-- message text. Spaces and raid icons go through C functions that also take secret values.
	local text = arg1 or ""
	if isSafeString(text) then
		text = string.match(text, "^%s*(.-)%s*$") or text
	end
	if s.FORMAT_KIND == "PLAYER" then
		text = API.RemoveExtraSpaces(text)
		text = API.ReplaceIconExpressions(text, arg17, chatGroup)
	end
	s.message_text = text

	-- player information
	s.sender_name = arg2
	if isArg2Secret then
		-- these values can all be secret: assign only, never compare them
		local playerInfo = extractSecretPlayerInfo(arg12, arg11)
		-- with nothing better available the secret sender is shown as is
		s.player_name = playerInfo.player_name or arg2
		s.player_class = playerInfo.player_class
		s.player_level = playerInfo.player_level
		s.server_name = playerInfo.server_name or ""
		s.player_guid = playerInfo.player_guid or arg12
		s.player_name_with_realm = playerInfo.player_name_with_realm or ""
		s.sender_name = arg2 or s.player_name_with_realm
	elseif isSafeString(arg2) and arg2 ~= "" then
		local plr, svr = parsePlayerName(arg2)
		if plr then s.player_name = plr end
		if svr and svr ~= "" then
			s.server_separator = "-"
			s.server_name = svr
		end
		s.player_name_with_realm = arg2
		if _G.Ambiguate then
			s.player_name_display = _G.Ambiguate(arg2, chatType == "GUILD" and "guild" or "none")
		end
		if isSafeString(arg12) and arg12 ~= "" then
			s.player_guid = arg12
			local englishClass, level = API.GetClassAndLevelFromGUID(arg12)
			if isSafeString(englishClass) and englishClass ~= "" then
				s.player_class = englishClass
			end
			if type(level) == "number" and not isSecretValue(level) and level > 0 then
				s.player_level = level
			end
		end
	end

	-- language, only when it differs from the frame's default like the default UI
	if isSafeString(arg3) and arg3 ~= "" and arg3 ~= "Universal" then
		local defaultLanguage = frame and frame.defaultLanguage
		if (chatType == "SAY" or chatType == "YELL") and frame and frame.alternativeDefaultLanguage then
			defaultLanguage = frame.alternativeDefaultLanguage
		end
		if arg3 ~= defaultLanguage then
			s.language = arg3
		else
			s.LANGUAGE_NOSHOW = arg3
		end
	end

	addon.extractChannelInfo(s, arg4, arg7, arg8, arg9, chatGroup)
	s.player_flag = API.GetPFlag(arg6, arg7, arg8)

	-- arg14 is isMobile (a boolean, never test it before the secret check)
	if not isSecretValue(arg14) and arg14 then
		s.mobile_icon = API.GetMobileEmbeddedTexture(info.r or 1, info.g or 1, info.b or 1) or ""
	end

	s.INFO = info

	if debugging then
		addon.dbg("ParseChatEvent: event="..event.." kind="..tostring(s.FORMAT_KIND).." secret="..tostring(isArg1Secret or isArg2Secret))
	end

	addon.prepareWorkingSections()
	return addon.sectionWorking, info
end

-- ============================================================================
-- OUTPUT HELPERS
-- ============================================================================

local function identityFormatter(text)
	return text
end

-- Streamer mode masking of whisper/party/raid text (live 12.1.7+), plain text only
local function maskMessageText(chatType, text, senderGUID, frame)
	local ChatFrameUtil = _G.ChatFrameUtil
	if not (ChatFrameUtil and ChatFrameUtil.GetMaskedMessageDisplayText) or not isSafeString(text) then
		return text
	end
	if not isSafeString(senderGUID) then
		senderGUID = nil
	end
	local ok, masked = pcall(ChatFrameUtil.GetMaskedMessageDisplayText, chatType, text, senderGUID, frame)
	if ok and isSafeString(masked) then
		return masked
	end
	return text
end

-- Function the chat frame keeps with the line. Blizzard calls it as (msg, refreshSenderName, maskFrame):
-- msg is the revealed text of a censored line, or nil when Blizzard rebuilds the line, which it does
-- on every dock/undock and masking change (live 12.1.7+). Returning nil keeps the line as it is.
-- Only used on the non-secret path, so everything captured here is plain.
local function createFormatter(frame, m, prefix, post)
	if not isSafeString(prefix) or prefix == "" then
		return identityFormatter
	end
	local chatType, messageText, senderGUID = m.CHATTYPE, m.message_text, m.player_guid
	if not isSafeString(messageText) then
		messageText = nil
	end
	if not isSafeString(post) then
		post = ""
	end
	return function(text, _, maskFrame)
		text = text or messageText
		if not text then
			return nil
		end
		-- the revealed text comes from C_ChatInfo.GetChatLineText, secret during lockdown
		if isSecretValue(text) then
			return prefix..text..post
		end
		return prefix..maskMessageText(chatType, text, senderGUID, maskFrame or frame)..post
	end
end

-- normal path only: eventArgs is kept by the frame for censored line reveal and text to speech
-- replay, and the tab flash goes through Blizzard's chat frame code
local function addLine(frame, text, r, g, b, id, m, event, eventArgs, formatter)
	frame:AddMessage(text, r, g, b, id, m.ACCESSID, m.TYPEID, event, eventArgs, formatter or identityFormatter)
	API.FlashTabIfNotShown(frame, m.INFO, m.CHATTYPE, m.CHATGROUP, m.CHATTARGET)
end

-- ============================================================================
-- SECRET PAYLOAD HANDLER (Direct Safe Path)
-- ============================================================================

-- Same routing checks the default handler does before it shows a line, done with
-- the arguments that are never secret. Messages from a secret sender cannot be matched
-- to a dedicated whisper window, so those show in the regular windows only.
local function frameAcceptsSecretMessage(frame, m, arg1, arg2, arg4, arg7, arg9)
	local chatType = m.CHATTYPE
	local chatGroup = m.CHATGROUP

	if isChannelType(chatType) then
		local isInvite = chatType == "CHANNEL_NOTICE_USER" and isSafeString(arg1) and arg1 == "INVITE"
		if not isInvite then
			local channelList = frame.channelList
			local zoneChannelList = frame.zoneChannelList
			if type(channelList) ~= "table" then return false end

			local nameLength = isSafeString(arg4) and #arg4 or 0
			local baseName = isSafeString(arg9) and string.upper(arg9) or nil
			local zoneID = (type(arg7) == "number" and not isSecretValue(arg7)) and arg7 or 0
			local found = false

			for index, value in pairs(channelList) do
				if type(value) == "string" and nameLength > #value then
					if (zoneID > 0 and zoneChannelList and zoneChannelList[index] == zoneID) or (baseName and string.upper(value) == baseName) then
						found = true
						break
					end
				end
			end
			if not found then return false end
		end
	end

	if chatGroup == "WHISPER" or chatGroup == "BN_WHISPER" then
		if isSafeString(arg2) then
			local sender = string.lower(arg2)
			if frame.privateMessageList and not frame.privateMessageList[sender] then
				return false
			end
			local whisperMode = addon.GetCVar and addon.GetCVar("whisperMode")
			if frame.excludePrivateMessageList and frame.excludePrivateMessageList[sender] and whisperMode ~= "popout_and_inline" then
				return false
			end
			if _G.FCFManager_ShouldSuppressMessage and isSafeString(m.CHATTARGET) and _G.FCFManager_ShouldSuppressMessage(frame, chatGroup, m.CHATTARGET) then
				return false
			end
		elseif frame.privateMessageList or frame.chatType then
			return false
		end
	elseif frame.privateMessageList and chatGroup == "SYSTEM" then
		-- whisper windows only take system lines about their own player
		return false
	end

	return true
end

local function safeFormat(fmt, ...)
	local ok, result = pcall(string.format, fmt, ...)
	if ok then return result end
	return nil
end

-- Process secret payload messages (during boss encounters)
local function processSecretPayload(frame, event, ...)
	addon.resetCaptureState()

	local arg1, arg2, _, arg4, _, arg6, arg7, _, arg9 = ...

	local m = addon:ParseChatEvent(frame, event, ...)
	if type(m) ~= "table" then
		return true
	end

	local chatType = m.CHATTYPE

	-- GM whispers go to the GM chat frame
	if chatType == "WHISPER" and isSafeString(arg6) and arg6 == "GM" then
		return
	end

	local frameShouldReceive = frameAcceptsSecretMessage(frame, m, arg1, arg2, arg4, arg7, arg9)
	if addon.debugChat then
		addon.dbg("processSecretPayload: frame="..tostring(frame:GetName()).." event="..event.." channel="..tostring(m.channel_number)
			.." lockdown channel name="..tostring(addon.getChannelDisplayName(m)).." frameShouldReceive="..tostring(frameShouldReceive))
	end
	if not frameShouldReceive then
		return true
	end

	addon.StylePlayerSection(m)

	-- nameText is secret here, it is only concatenated or formatted, never compared
	local kind = m.FORMAT_KIND
	local nameText = m.styled_player_name
	if not isSecretValue(nameText) and (not nameText or nameText == "") then
		nameText = m.player_link or arg2 or ""
	end

	local textToDisplay
	local message = m.message_text or arg1

	if kind == "ARG1" then
		textToDisplay = arg1
	elseif kind == "ACHIEVEMENT" then
		textToDisplay = safeFormat(arg1, nameText) or arg1
	elseif kind == "PLAYER" then
		local header = safeFormat(m.type_format, m.player_flag..nameText, nameText) or (m.player_flag..nameText..": ")
		local language = m.language ~= "" and ("["..m.language.."] ") or ""
		textToDisplay = API.GetTimestamp()..addon.buildChannelPrefix(m)..header..language..(m.mobile_icon or "")..message
	elseif chatType == "CHANNEL_NOTICE" or chatType == "CHANNEL_NOTICE_USER" or chatType == "BN_INLINE_TOAST_ALERT" then
		-- the notice type in arg1 is secret, so the notice text cannot be looked up
		return true
	elseif addon.isNPCSpeechType(chatType) then
		-- NPC lines can carry their own %s for the NPC name, same as the default UI
		textToDisplay = safeFormat((m.type_format or "")..arg1, arg2, arg2) or arg1
	elseif chatType == "TEXT_EMOTE" or chatType == "CHANNEL_LIST" then
		textToDisplay = arg1
	elseif chatType == "PING" then
		textToDisplay = nameText..": "..arg1
	elseif chatType == "IGNORED" and _G.CHAT_IGNORED then
		textToDisplay = safeFormat(_G.CHAT_IGNORED, arg2) or arg1
	elseif chatType == "FILTERED" and _G.CHAT_FILTERED then
		textToDisplay = safeFormat(_G.CHAT_FILTERED, arg2) or arg1
	elseif chatType == "RESTRICTED" and _G.CHAT_RESTRICTED_TRIAL then
		textToDisplay = _G.CHAT_RESTRICTED_TRIAL
	elseif chatType == "BN_INLINE_TOAST_BROADCAST" and _G.BN_INLINE_TOAST_BROADCAST then
		textToDisplay = safeFormat(_G.BN_INLINE_TOAST_BROADCAST, nameText, arg1) or arg1
	elseif chatType == "BN_INLINE_TOAST_BROADCAST_INFORM" and _G.BN_INLINE_TOAST_BROADCAST_INFORM then
		textToDisplay = _G.BN_INLINE_TOAST_BROADCAST_INFORM
	elseif kind == "OUTPUT" and m.type_format ~= "" then
		-- emotes, channel join/leave and the rest of Blizzard's generic player format
		textToDisplay = addon.buildChannelPrefix(m)..(safeFormat(m.type_format, m.player_flag..nameText, nameText) or "")..arg1
	else
		-- GUILD_ITEM_LOOTED: $s cannot be replaced in secret text
		textToDisplay = arg1
	end

	-- boolean test only, a secret string cannot be compared to nil
	if not textToDisplay then
		return true
	end

	-- added directly, no eventArgs (Blizzard would later unpack secrets from an addon table),
	-- no access IDs and no tab flash: the secret path stays out of Blizzard's chat state
	local info = m.INFO or getChatTypeInfo(chatType)
	frame:AddMessage(textToDisplay, info.r or 1, info.g or 1, info.b or 1, info.id or 0)

	return true
end

-- ============================================================================
-- MAIN MESSAGE HANDLER
-- ============================================================================

function addon:DebugChatHandlerState(context)
	if not addon.debugChat then return end

	local handler = _G.ChatFrame_MessageEventHandler
	local orig = addon.getOriginalMessageHandler(addon, _G.DEFAULT_CHAT_FRAME)

	local stateKey = table.concat({
		tostring(context),
		tostring(addon._chatEventHooked),
		tostring(handler),
		tostring(orig),
	}, "|")

	if addon._chatHandlerStateLast == stateKey then return end
	addon._chatHandlerStateLast = stateKey

	self.dbg("ChatHandlerState: context="..tostring(context).." hookMode="..tostring(addon._chatEventHooked)
		.." handler="..addon.dbgSafeValue(handler).." orig="..addon.dbgSafeValue(orig))
end

-- Main chat frame message event handler
function addon:ChatFrame_MessageEventHandler(this, event, ...)
	local frameName = this and this.GetName and this:GetName()
	local debugging = addon.debugChat
	if debugging then
		addon.dbg("ChatFrame_MessageEventHandler: START event="..tostring(event).." frame="..tostring(frameName))
	end

	-- not a frame we manage, or not a chat line: let Blizzard handle it
	if not frameName or not addon.HookedFrames[frameName] or not isChatMessageEvent(event) then
		if debugging then
			addon.dbg("ChatFrame_MessageEventHandler: frame not managed, passthrough")
		end
		return addon.callOriginalMessageHandler(self, this, event, ...)
	end

	-- the FRIEND_ONLINE toast is added from an async callback, it cannot be captured
	if event == "CHAT_MSG_BN_INLINE_TOAST_ALERT" then
		if debugging then
			addon.dbg("ChatFrame_MessageEventHandler: BN_INLINE_TOAST_ALERT, passing to Blizzard handler")
		end
		return addon.callOriginalMessageHandler(self, this, event, ...)
	end

	-- Any secret in the arguments Blizzard compares or indexes keeps us off the proxy path,
	-- the original handler is never called with secret args from here.
	local arg1, arg2, _, _, arg5, _, _, _, _, _, _, arg12, arg13, _, _, _, _, arg18 = ...
	local isSecretPayload = isSecretValue(arg1) or isSecretValue(arg2) or isSecretValue(arg5) or isSecretValue(arg12) or isSecretValue(arg13)
		or isDiscordInfoSecret(arg18)
	local processMode = addon.EventIsProcessed(event)
	if debugging then
		addon.dbg("ChatFrame_MessageEventHandler: isSecretPayload="..tostring(isSecretPayload).." processMode="..tostring(processMode))
		self:DebugChatHandlerState(isSecretPayload and "secret-payload" or "normal")
	end
	if isSecretPayload then
		return processSecretPayload(this, event, ...)
	end

	arg1 = cleanCarriageReturns(arg1)
	local _, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18 = ...

	-- run the message filters once for our own copy of the line. Blizzard runs them
	-- again inside the proxy call below on the original arguments, so each output only
	-- gets filtered once.
	local shouldDiscard, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14 =
		addon.runFrameMessageFilters(this, event, arg1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14)

	if shouldDiscard then
		if debugging then
			addon.dbg("ChatFrame_MessageEventHandler: message discarded by Blizzard filters")
		end
		return true
	end

	-- a filter may hand back secret values, check before any comparison
	if isSecretValue(f1) or isSecretValue(f2) then
		return processSecretPayload(this, event, arg1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18)
	end
	if f1 == nil and f2 == nil then
		f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14 = arg1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14
	end

	if debugging then
		addon.dbg("ChatFrame_MessageEventHandler: NON-SECRET path, using proxy capture")
	end

	local m, info = addon:ParseChatEvent(this, event, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, a15, a16, a17, a18)
	if type(m) ~= "table" or not info then
		-- hidden sender: never shown in the chat frame
		if debugging then
			addon.dbg("ChatFrame_MessageEventHandler: ParseChatEvent failed, passthrough")
		end
		return true
	end
	m.ARGS = addon.SafePack(f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, a15, a16, a17, a18)

	local resolvedEvent = m.EVENT or event

	addon.resetCaptureState()
	m.OUTPUT = nil
	m.DONOTPROCESS = nil

	if addon.fireCallback and hasCallbacks(FRAME_EVENTS.FRAME_MESSAGE) then
		addon.fireCallback(FRAME_EVENTS.FRAME_MESSAGE, m, this, resolvedEvent)
	end

	-- Let Blizzard build its line on the proxy. This also runs everything else the default
	-- handler does (sounds, reply target, text to speech, channel bookkeeping).
	local proxyFrame = addon:CreateProxy(this)
	m.CAPTUREOUTPUT = proxyFrame
	addon.captureState.proxy = proxyFrame
	-- errors are reported through the normal error handler, the proxy is always restored
	local ok, handlerResult = xpcall(callOriginalOnProxy, errorHandler, self, proxyFrame, event, arg1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18)
	addon:RestoreProxy()
	m.CAPTUREOUTPUT = false
	addon.captureState.proxy = nil
	m.OUTPUT = addon.captureState.text

	if not ok then
		addon.resetCaptureState()
		return true
	end

	-- Blizzard decided not to show this line in this frame (wrong channel, suppressed whisper, ...)
	-- boolean test only, the captured text can be secret
	if not m.OUTPUT then
		if debugging then
			addon.dbg("ChatFrame_MessageEventHandler: capture miss, passthrough ("..event.." on "..frameName..")")
		end
		addon.resetCaptureState()
		return handlerResult
	end

	-- Blizzard's own line came back secret: show it unchanged, nothing can be done to it
	if not isSafeString(m.OUTPUT) then
		if debugging then
			addon.dbg("ChatFrame_MessageEventHandler: captured output is secret, added unchanged ("..event.." on "..frameName..")")
		end
		local color = addon.captureState.color
		local row = m.INFO or info
		this:AddMessage(m.OUTPUT, color.r or row.r or 1, color.g or row.g or 1, color.b or row.b or 1, color.id or row.id or 0)
		addon.resetCaptureState()
		return true
	end

	local capturedR = addon.captureState.color.r
	local capturedG = addon.captureState.color.g
	local capturedB = addon.captureState.color.b
	local capturedID = addon.captureState.color.id
	addon.resetCaptureState()

	local infoRow = m.INFO or info
	local outR, outG, outB, outID = capturedR or infoRow.r or 1, capturedG or infoRow.g or 1, capturedB or infoRow.b or 1, capturedID or infoRow.id or 0
	local applyPatterns = addon.shouldRunPatternPass(false, processMode) and m.FORMAT_KIND ~= "OUTPUT"

	if applyPatterns then
		m.message_text = addon.MatchPatterns(m, "FRAME")
	end

	if addon.fireCallback and hasCallbacks(FRAME_EVENTS.PRE_ADDMESSAGE) then
		addon.fireCallback(FRAME_EVENTS.PRE_ADDMESSAGE, m, this, resolvedEvent, addon.FormatChatMessage(m), outR, outG, outB, outID)
	end

	if applyPatterns then
		m.message_text = addon.ReplaceMatches(m, "FRAME")
	end

	addon.StylePlayerSection(m)
	addon.applyShortChannelNamesToSections(m)

	local textToDisplay
	local prefix = ""
	local pre, post = m.PRE or "", m.POST or ""

	if m.FORMAT_KIND == "OUTPUT" or processMode == addon.EventProcessingType.OutputOnly then
		textToDisplay = pre..m.OUTPUT..post
	elseif processMode == addon.EventProcessingType.PatternsOnly then
		textToDisplay = pre..(m.message_text or "")..post
	else
		if m.FORMAT_KIND == "PLAYER" then
			prefix = addon.BuildMessagePrefix(m)
			textToDisplay = pre..prefix..maskMessageText(m.CHATTYPE, m.message_text or "", m.player_guid, this)..post
		else
			textToDisplay = pre..addon.FormatChatMessage(m)..post
		end
	end

	if addon.shouldSuppressJoinLeaveMessage(resolvedEvent) then
		m.DONOTPROCESS = true
	end

	m.OUTPUT = textToDisplay

	if m.DONOTPROCESS then
		if addon.fireCallback and hasCallbacks(FRAME_EVENTS.POST_ADDMESSAGE_BLOCKED) then
			addon.fireCallback(FRAME_EVENTS.POST_ADDMESSAGE_BLOCKED, m, this, resolvedEvent, textToDisplay, outR, outG, outB, outID)
		end
		return handlerResult
	end

	if textToDisplay == "" then
		return handlerResult
	end

	-- censored lines show the original text until the player chooses to reveal them
	local lineID = a11
	local C_ChatInfo = _G.C_ChatInfo
	local isCensored = type(lineID) == "number" and C_ChatInfo and C_ChatInfo.IsChatLineCensored and C_ChatInfo.IsChatLineCensored(lineID)
	local visibleText = isCensored and (arg1 or "") or textToDisplay

	addLine(this, visibleText, outR, outG, outB, outID, m, event, m.ARGS, createFormatter(this, m, pre..prefix, post))

	if addon.fireCallback and hasCallbacks(FRAME_EVENTS.POST_ADDMESSAGE) then
		addon.fireCallback(FRAME_EVENTS.POST_ADDMESSAGE, m, this, resolvedEvent, textToDisplay, outR, outG, outB, outID)
	end

	-- frame mode handlers return true when the line was handled
	if handlerResult == nil and addon._chatEventHooked == "frame" then
		handlerResult = true
	end
	return handlerResult
end

-- ============================================================================
-- XANCHAT FEATURES INTEGRATION
-- ============================================================================

addon.HookedFrames = addon.HookedFrames or {}

local DEFAULTS = {
	hideSocial = false,
	addFontShadow = false,
	addFontOutline = false,
	hideScroll = false,
	shortNames = false,
	editBoxTop = false,
	hideTabs = false,
	hideVoice = false,
	hideEditboxBorder = false,
	enableSimpleEditbox = true,
	enableSEBDesign = false,
	enableCopyButton = true,
	enablePlayerChatStyle = true,
	enableChatTextFade = true,
	disableChatFrameFade = true,
	enableCopyButtonLeft = false,
	lockChatSettings = false,
	userChatAlpha = 0.25,
	enableEditboxAdjusted = false,
	enableOutWhisperColor = false,
	outWhisperColor = "FFF2307C",
	disableChatEnterLeaveNotice = false,
	keepUnsentChatText = true,
	hideChatMenuButton = false,
	moveSocialButtonToBottom = false,
	moveSocialButton = true,
	hideSideButtonBars = false,
	pageBufferLimit = 0,
	debugWrapper = false,
	debugChat = false,
}

local function initializeDatabase()
	if type(_G.XCHT_DB) ~= "table" then
		_G.XCHT_DB = {}
	end
	local db = _G.XCHT_DB
	addon.ApplyDefaults(db, DEFAULTS)

	-- options that are no longer used
	db.debugNoThrow = nil

	addon.wrapperDebug = db.debugWrapper
	addon.debugChat = db.debugChat and true or false

	local currentPlayer = (_G.UnitName and _G.UnitName("player")) or "Unknown"
	local currentRealm = (_G.GetRealmName and _G.GetRealmName()) or "Unknown"

	if type(_G.XCHT_HISTORY) ~= "table" then _G.XCHT_HISTORY = {} end
	_G.XCHT_HISTORY[currentRealm] = _G.XCHT_HISTORY[currentRealm] or {}
	_G.XCHT_HISTORY[currentRealm][currentPlayer] = _G.XCHT_HISTORY[currentRealm][currentPlayer] or {}
	addon.HistoryDB = _G.XCHT_HISTORY[currentRealm][currentPlayer]
end

local function rebuildHookedFrames()
	if not _G.CHAT_FRAMES then return end
	for i = 1, #_G.CHAT_FRAMES do
		local frameName = _G.CHAT_FRAMES[i]
		local frame = _G[frameName]
		if frame then
			addon.HookedFrames[frameName] = frame
		end
	end
end

function addon:IsRestricted()
	return _G.XCHT_DB and _G.XCHT_DB.lockChatSettings and _G.InCombatLockdown and _G.InCombatLockdown() or false
end

function addon:NotifyConfigLocked()
	printToChat("|cFF20ff20XanChat|r: "..(addon.L.LockChatSettingsAlert or "Settings are locked in combat."))
end

function addon:setOutWhisperColor()
	local ChatTypeInfo = _G.ChatTypeInfo
	if not ChatTypeInfo or not ChatTypeInfo.WHISPER or not _G.ChangeChatColor then return end

	local r, g, b = ChatTypeInfo.WHISPER.r, ChatTypeInfo.WHISPER.g, ChatTypeInfo.WHISPER.b
	local db = _G.XCHT_DB
	if db and db.enableOutWhisperColor and db.outWhisperColor then
		r, g, b = addon.HexToRGBA(db.outWhisperColor)
	end
	if r and g and b then
		_G.ChangeChatColor("WHISPER_INFORM", r, g, b)
	end
end

function addon:setUserAlpha()
	local db = _G.XCHT_DB
	if not db or not _G.CHAT_FRAMES or not _G.CHAT_FRAME_TEXTURES then return end

	local alpha = tonumber(db.userChatAlpha) or _G.DEFAULT_CHATFRAME_ALPHA or 0.25
	if not db.disableChatFrameFade then
		alpha = 0
	end

	for i = 1, #_G.CHAT_FRAMES do
		local frameName = _G.CHAT_FRAMES[i]
		for k = 1, #_G.CHAT_FRAME_TEXTURES do
			local tex = _G[frameName.._G.CHAT_FRAME_TEXTURES[k]]
			if tex then
				tex:SetAlpha(alpha)
			end
		end
	end
end

function addon:DumpDebugLog(maxLines)
	local log = _G.XCHT_DB and _G.XCHT_DB.debugLog
	local size = log and log.size or 0
	if size == 0 or type(log.data) ~= "table" then
		printToChat("|cFF20ff20XanChat|r: debug log empty")
		return
	end

	local count = math.min(tonumber(maxLines) or 60, size)
	local head = log.head or 0
	local limit = log.limit or 2000

	for i = count, 1, -1 do
		local idx = head - (i - 1)
		if idx <= 0 then idx = idx + limit end
		local line = log.data[idx]
		if line then printToChat(line) end
	end
end

-- alt-tabbing or a resolution change can resize the chat windows
function addon:UI_SCALE_CHANGED()
	if addon.IsConfigLocked and addon.IsConfigLocked() then return end
	if addon.restoreAllChatSettings then
		addon.restoreAllChatSettings()
	end
	lockAllChatFrames()
end

-- ============================================================================
-- SLASH COMMAND HANDLER
-- ============================================================================

local SLASH_COMMANDS = {
	debug = function()
		_G.XCHT_DB.debugWrapper = not _G.XCHT_DB.debugWrapper
		addon.wrapperDebug = _G.XCHT_DB.debugWrapper
		printToChat("|cFF20ff20XanChat|r: wrapper debug "..(_G.XCHT_DB.debugWrapper and "ON" or "OFF"))
	end,
	debugchat = function()
		_G.XCHT_DB.debugChat = not _G.XCHT_DB.debugChat
		addon.debugChat = _G.XCHT_DB.debugChat and true or false
		addon:UpdateDebugWatchers()
		printToChat("|cFF20ff20XanChat|r: chat debug "..(addon.debugChat and "ON" or "OFF"))
	end,
	debugdump = function()
		addon:DumpDebugLog(300)
	end,
	debugclear = function()
		_G.XCHT_DB.debugLog = nil
		printToChat("|cFF20ff20XanChat|r: debug log cleared")
	end,
}

local function openOptions()
	local Settings = _G.Settings
	if Settings and Settings.OpenToCategory then
		local categoryID = addon.settingsCategoryID or (addon.settingsCategory and addon.settingsCategory.GetID and addon.settingsCategory:GetID())
		Settings.OpenToCategory(categoryID or ADDON_NAME)
		return
	end

	if _G.InterfaceOptionsFrame_OpenToCategory and addon.aboutPanel then
		if _G.InCombatLockdown and _G.InCombatLockdown() then return end
		-- the first call only loads the panel list on these clients
		_G.InterfaceOptionsFrame_OpenToCategory(addon.aboutPanel)
		_G.InterfaceOptionsFrame_OpenToCategory(addon.aboutPanel)
	end
end

local function handleSlashCommand(msg)
	local cmd = string.lower((type(msg) == "string" and string.match(msg, "^%s*(%S+)")) or "")
	local handler = SLASH_COMMANDS[cmd]

	if handler then
		handler()
		return
	end

	if addon:IsRestricted() then
		addon:NotifyConfigLocked()
		return
	end

	openOptions()
end

-- ============================================================================
-- UI ELEMENT HELPERS
-- ============================================================================

local function noop() end

local function hideSocialButton()
	if addon.IsRetail and _G.XCHT_DB.hideSocial and _G.QuickJoinToastButton then
		_G.QuickJoinToastButton:Hide()
		_G.QuickJoinToastButton:SetScript("OnShow", noop)
	end
end

-- ============================================================================
-- SOCIAL BUTTON POSITION (Shift + drag)
-- ============================================================================
-- Retail/Forever: the social button (QuickJoinToastButton) is placed by ChatAlertFrame, the
-- container that also holds the toasts and re-anchors them, so the container is what moves.
-- Classic clients: FriendsMicroButton sits in ChatFrame1's button column, a layout frame that
-- re-anchors its children, so it is parented to UIParent while it has a saved position.

local socialState = {}

-- handle (what the player drags), mover (what moves), inColumn (classic layout column)
local function getSocialButtonFrames()
	local quickJoin, alertFrame = _G.QuickJoinToastButton, _G.ChatAlertFrame
	if quickJoin and alertFrame then
		return quickJoin, alertFrame, false
	end
	local friends = _G.FriendsMicroButton
	if friends then
		return friends, friends, true
	end
end

-- Blizzard's own placement, taken once before xanChat moves anything
local function captureSocialDefault(mover)
	if socialState.parent then return end
	socialState.parent = mover:GetParent()
	socialState.points = {}
	for i = 1, mover:GetNumPoints() do
		socialState.points[i] = { mover:GetPoint(i) }
	end
end

-- keeps the whole button on screen, the container is smaller than the button it holds
local function clampSocialMover(handle, mover)
	local extraW = math.max(0, (handle:GetWidth() or 0) - (mover:GetWidth() or 0))
	local extraH = math.max(0, (handle:GetHeight() or 0) - (mover:GetHeight() or 0))
	mover:SetClampRectInsets(-extraW, extraW, extraH, 0)
	mover:SetClampedToScreen(true)
end

local function socialButtonHidden(inColumn)
	if inColumn then
		-- the classic button is hidden with the side button bars
		return _G.XCHT_DB.hideSideButtonBars
	end
	return _G.XCHT_DB.hideSocial
end

local function moveSocialButtonToBottom()
	if not addon.IsRetail or not _G.XCHT_DB.moveSocialButtonToBottom then return end
	local handle, mover = getSocialButtonFrames()
	if mover == _G.ChatAlertFrame and _G.ChatFrame1 then
		mover:ClearAllPoints()
		mover:SetPoint("TOPLEFT", _G.ChatFrame1, "BOTTOMLEFT", -33, -60)
		-- the chat frame sits low in Edit Mode's default layout, keep the button on screen
		clampSocialMover(handle, mover)
	end
end

local function restoreSocialDefault(mover, inColumn)
	if not socialState.parent then return end
	mover:ClearAllPoints()
	if inColumn then
		mover:SetParent(socialState.parent)
		if socialState.parent.MarkDirty then
			socialState.parent:MarkDirty()
		end
		return
	end
	for _, pt in ipairs(socialState.points) do
		mover:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5])
	end
	moveSocialButtonToBottom()
end

local function applySocialButtonPosition()
	local handle, mover, inColumn = getSocialButtonFrames()
	if not mover or socialButtonHidden(inColumn) then return end
	local pos = _G.XCHT_DB.socialButtonPos
	if type(pos) ~= "table" or not pos.point then return end

	if inColumn and mover:GetParent() ~= _G.UIParent then
		mover:SetParent(_G.UIParent)
		if socialState.parent and socialState.parent.MarkDirty then
			socialState.parent:MarkDirty()
		end
	end
	mover:ClearAllPoints()
	mover:SetPoint(pos.point, _G.UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
	clampSocialMover(handle, mover)
end

local function onSocialDragStart()
	if not _G.XCHT_DB.moveSocialButton then return end
	local handle, mover, inColumn = getSocialButtonFrames()
	if not mover or socialButtonHidden(inColumn) then return end

	if not _G.IsShiftKeyDown() then
		if not socialState.hinted then
			socialState.hinted = true
			DEFAULT_CHAT_FRAME:AddMessage(addon.L.SocialButtonDragHint)
		end
		return
	end

	-- leave the layout column at the same spot on screen before moving
	if inColumn and mover:GetParent() ~= _G.UIParent then
		local left, bottom = mover:GetLeft(), mover:GetBottom()
		local scale = mover:GetEffectiveScale() / _G.UIParent:GetEffectiveScale()
		mover:SetParent(_G.UIParent)
		mover:ClearAllPoints()
		if left and bottom then
			mover:SetPoint("BOTTOMLEFT", _G.UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
		end
		if socialState.parent and socialState.parent.MarkDirty then
			socialState.parent:MarkDirty()
		end
	end

	clampSocialMover(handle, mover)
	mover:SetMovable(true)
	mover:StartMoving()
	socialState.dragging = true
end

local function onSocialDragStop()
	if not socialState.dragging then return end
	socialState.dragging = nil
	local _, mover = getSocialButtonFrames()
	if not mover then return end

	mover:StopMovingOrSizing()
	-- keep it out of WoW's layout cache, the position is saved by xanChat
	if mover.SetUserPlaced then
		mover:SetUserPlaced(false)
	end

	local point, _, relPoint, x, y = mover:GetPoint(1)
	if not point or addon.isSecretValue(x) or addon.isSecretValue(y) then return end
	x, y = math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5)
	_G.XCHT_DB.socialButtonPos = { point = point, relPoint = relPoint or point, x = x, y = y }
	mover:ClearAllPoints()
	mover:SetPoint(point, _G.UIParent, relPoint or point, x, y)
	DEFAULT_CHAT_FRAME:AddMessage(addon.L.SocialButtonMoved)
end

local function setupSocialButtonMoving()
	local handle, mover = getSocialButtonFrames()
	if not handle or not mover then return end
	captureSocialDefault(mover)

	if not socialState.hooked and handle.HookScript then
		handle:RegisterForDrag("LeftButton")
		handle:HookScript("OnDragStart", onSocialDragStart)
		handle:HookScript("OnDragStop", onSocialDragStop)
		socialState.hooked = true
	end
end

function addon.ResetSocialButtonPosition()
	_G.XCHT_DB.socialButtonPos = nil
	local _, mover, inColumn = getSocialButtonFrames()
	if mover then
		restoreSocialDefault(mover, inColumn)
	end
	DEFAULT_CHAT_FRAME:AddMessage(addon.L.SocialButtonReset)
end

local function hideChatMenuButton()
	if not _G.XCHT_DB.hideChatMenuButton then return end
	if _G.ChatFrameMenuButton then
		_G.ChatFrameMenuButton:Hide()
		_G.ChatFrameMenuButton:SetScript("OnShow", noop)
	end
end

local function hideVoiceButtons()
	if not _G.XCHT_DB.hideVoice then return end

	if _G.ChatFrameToggleVoiceDeafenButton then
		_G.ChatFrameToggleVoiceDeafenButton:Hide()
	end
	if _G.ChatFrameToggleVoiceMuteButton then
		_G.ChatFrameToggleVoiceMuteButton:Hide()
	end
	if _G.ChatFrameChannelButton then
		_G.ChatFrameChannelButton:Hide()
	end
end

local function setupClassColors()
	if not _G.ToggleChatColorNamesByClassGroup then return end

	if _G.CHAT_CONFIG_CHAT_LEFT then
		for _, v in pairs(_G.CHAT_CONFIG_CHAT_LEFT) do
			_G.ToggleChatColorNamesByClassGroup(true, v.type)
		end
	end

	-- global channels are not part of CHAT_CONFIG_CHAT_LEFT
	for i = 1, addon.GetMaxChatChannels() do
		_G.ToggleChatColorNamesByClassGroup(true, "CHANNEL"..i)
	end
end

-- ============================================================================
-- MESSAGE HANDLER HOOKS
-- ============================================================================

local function frameMessageEventHandler(this, event, ...)
	return addon:ChatFrame_MessageEventHandler(this, event, ...)
end

-- Frame mode: replace MessageEventHandler on a chat frame, keeping the original for the proxy call
local function hookFrameHandler(frameName, frame)
	if addon._chatEventHooked ~= "frame" or not frame or not frame.MessageEventHandler then return false end
	if addon._hooks[frameName] then return false end

	addon._hooks[frameName] = frame.MessageEventHandler
	frame.MessageEventHandler = frameMessageEventHandler
	addon._rawHooks[frameName] = true
	return true
end

-- whisper/conversation windows are created after login
local function onTemporaryWindowOpened()
	rebuildHookedFrames()
	if addon._addonEnabled and addon._chatEventHooked == "frame" then
		for frameName, frame in pairs(addon.HookedFrames) do
			hookFrameHandler(frameName, frame)
		end
	end
	if addon.setupTemporaryFrames then
		addon.setupTemporaryFrames()
	end
end

function addon.installTempWindowHook()
	if addon._tempWindowHookInstalled or not _G.FCF_OpenTemporaryWindow then return end
	hooksecurefunc("FCF_OpenTemporaryWindow", onTemporaryWindowOpened)
	addon._tempWindowHookInstalled = true
end

-- ============================================================================
-- LOADERS
-- ============================================================================

function addon:OnLoad()
	initializeDatabase()

	if addon.debugChat then
		addon.dbg("OnLoad: START xanChat initialization")
	end

	rebuildHookedFrames()
	addon.ensureCaptureProxyFrame()
	addon.registerUrlPatterns()
	addon.installUrlCopyHook()
	addon.installTempWindowHook()
	addon.setDisableChatEnterLeaveNotice()
	self:setOutWhisperColor()

	self:EnableFilterList()
	self:EnableStickyChannelsList()

	if addon.initPlayerInfo then
		addon.initPlayerInfo()
	end

	-- Turn off profanity filter
	if addon.SetCVar then
		addon.SetCVar("profanityFilter", "0")
	end

	setupClassColors()

	if _G.XCHT_DB.disableChatFrameFade then
		self:setUserAlpha()
	end

	hideSocialButton()
	setupSocialButtonMoving()
	moveSocialButtonToBottom()
	applySocialButtonPosition()
	hideChatMenuButton()
	hideVoiceButtons()

	addon.setupAllChatFrames()

	self:RegisterEvent("UI_SCALE_CHANGED")

	local ver = (addon.GetAddOnMetadata and addon.GetAddOnMetadata(ADDON_NAME, "Version")) or "1.0"
	if _G.XCHT_DB.dbVer ~= ver then
		lockAllChatFrames()
		_G.XCHT_DB.dbVer = ver
	end

	_G.SLASH_XANCHAT1 = "/xanchat"
	_G.SLASH_XANCHAT2 = "/xc"
	_G.SlashCmdList["XANCHAT"] = handleSlashCommand

	if addon.configFrame then
		addon.configFrame:EnableConfig()
	end

	if _G.XCHT_DB.lockChatSettings then
		printToChat("|cFF20ff20XanChat|r: "..(addon.L.LockChatSettingsAlert or ""))
	end
	printToChat(string.format("|cFF99CC33%s|r [v|cFF20ff20%s|r] loaded:   /xanchat", ADDON_NAME, ver))
end

function addon:OnEnable()
	if addon.debugChat then
		addon.dbg("OnEnable: installing message hooks")
	end

	rebuildHookedFrames()
	self:EnableAddon()

	if addon.InitInstanceWarning then
		addon.InitInstanceWarning()
		if addon.debugChat then
			addon.dbg("OnEnable: Instance Warning module initialized")
		end
	end

	if addon.hookupAutoSave then
		addon.hookupAutoSave()
	end
	if addon.initChatSettings then
		addon.initChatSettings()
	end

	self:UpdateDebugWatchers()
end

function addon:OnDisable()
	if addon.unregisterAllCallbacks then
		addon.unregisterAllCallbacks()
	end

	if addon.ShutdownInstanceWarning then
		addon.ShutdownInstanceWarning()
		if addon.debugChat then
			addon.dbg("OnDisable: Instance Warning module shut down")
		end
	end

	if addon.uninstallUrlCopyHook then
		addon.uninstallUrlCopyHook()
	end

	self:DisableAddon()
	self:UpdateDebugWatchers()

	if addon.unregisterUrlPatterns then
		addon.unregisterUrlPatterns()
	end
end

function addon:EnableAddon()
	if self._addonEnabled then return end

	self._hooks = self._hooks or {}
	self._rawHooks = self._rawHooks or {}

	addon.ensureCaptureProxyFrame()
	addon.installUrlCopyHook()
	addon.installTempWindowHook()

	if _G.ChatFrame_MessageEventHandler then
		-- older clients: one global handler for every chat frame
		self:RawHook("ChatFrame_MessageEventHandler", frameMessageEventHandler, true)
		self._rawHooks.ChatFrame_MessageEventHandler = true
		self._chatEventHooked = "global"
		if addon.debugChat then
			addon.dbg("EnableAddon: global ChatFrame_MessageEventHandler RawHooked")
		end
	elseif _G.ChatFrameMixin and _G.ChatFrameMixin.MessageEventHandler then
		self._chatEventHooked = "frame"
		for frameName, frame in pairs(addon.HookedFrames) do
			if hookFrameHandler(frameName, frame) and addon.debugChat then
				addon.dbg("EnableAddon: hooked "..frameName)
			end
		end
	elseif addon.debugChat then
		addon.dbg("EnableAddon: ERROR - no message handler available")
	end

	self._addonEnabled = true
	if addon.debugChat then
		addon.dbg("EnableAddon: COMPLETE hooks installed")
	end
end

function addon:DisableAddon()
	if not self._addonEnabled then return end

	if addon.uninstallUrlCopyHook then
		addon.uninstallUrlCopyHook()
	end

	if self._chatEventHooked == "global" and self._rawHooks and self._rawHooks.ChatFrame_MessageEventHandler then
		self:Unhook("ChatFrame_MessageEventHandler")
		self._rawHooks.ChatFrame_MessageEventHandler = nil
		if addon.debugChat then
			addon.dbg("DisableAddon: unhooked global ChatFrame_MessageEventHandler")
		end
	elseif self._chatEventHooked == "frame" and self._hooks then
		for frameName, originalFunc in pairs(self._hooks) do
			local frame = addon.HookedFrames[frameName]
			if frame then
				frame.MessageEventHandler = originalFunc
			end
			self._hooks[frameName] = nil
			self._rawHooks[frameName] = nil
		end
	end

	if self._rawHooks and self._rawHooks.DummyFrame and addon.captureProxyFrame then
		self:Unhook(addon.captureProxyFrame, "AddMessage")
		self._rawHooks.DummyFrame = nil
	end

	self._chatEventHooked = nil
	self._addonEnabled = false
end
