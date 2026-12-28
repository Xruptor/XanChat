--[[
	Utilities.lua - Shared helpers, secret value checks and client API compatibility for XanChat
]]

local ADDON_NAME, private = ...
local addon = _G[ADDON_NAME]

addon.private = private or addon.private
addon.L = (private and private.L) or addon.L or {}

local type = type
local select = select

-- ============================================================================
-- CLIENT CONSTANTS
-- ============================================================================
-- NUM_CHAT_WINDOWS and MAX_WOW_CHAT_CHANNELS only exist as globals on newer clients when
-- the deprecation fallbacks are loaded, so always fall back to the Constants table.

local chatConstants = _G.Constants and _G.Constants.ChatFrameConstants

local function GetNumChatWindows()
	return _G.NUM_CHAT_WINDOWS or (chatConstants and chatConstants.MaxChatWindows) or 10
end

local function GetMaxChatChannels()
	return _G.MAX_WOW_CHAT_CHANNELS or (chatConstants and chatConstants.MaxChatChannels) or 20
end

-- ============================================================================
-- INSTANCE DETECTION
-- ============================================================================

local function isInAnyInstance()
	if not _G.IsInInstance then return false end
	return (_G.IsInInstance()) and true or false
end

-- ============================================================================
-- SECRET VALUE PROTECTION
-- ============================================================================
-- issecretvalue fails by raising an error on secret values on some builds, so both checks are
-- pcall-wrapped and fail closed (an error counts as secret / not accessible).
local function isSecretValue(v)
	local fn = _G.issecretvalue
	if type(fn) ~= "function" then
		return false
	end

	local ok, res = pcall(fn, v)
	return not (ok and not res)
end

local function canAccessValue(v)
	local fn = _G.canaccessvalue
	if type(fn) ~= "function" then
		return true
	end

	local ok, res = pcall(fn, v)
	return ok and res
end

local function SafeType(v)
	local ok, result = pcall(_G.type, v)
	return ok and result or nil
end

local function ApplyDefaults(target, defaults)
	if not target or not defaults then return end

	for key, value in pairs(defaults) do
		if target[key] == nil then
			target[key] = value
		end
	end
end

-- A string we are allowed to read, compare and run string functions on
local function isSafeString(v)
	return not isSecretValue(v) and canAccessValue(v) and SafeType(v) == "string"
end

local function safestr(v)
	if isSecretValue(v) then
		return "<secret-string>"
	end
	if not canAccessValue(v) then
		return "<inaccessible-string>"
	end
	if SafeType(v) ~= "string" then
		return ""
	end
	return v
end

-- true when the value cannot be treated as a normal string
local function safestr_bool(v)
	return not isSafeString(v)
end

-- ============================================================================
-- SAFE STRING OPERATIONS
-- ============================================================================

local function SafeMatch(str, pattern, init)
	if not isSafeString(str) then return nil end
	local ok, result = pcall(string.match, str, pattern, init)
	return ok and result or nil
end

local function SafeGSub(str, pattern, repl, n)
	if not isSafeString(str) then return str end
	local ok, result = pcall(string.gsub, str, pattern, repl, n)
	return ok and result or str
end

local function SafeFormat(fmt, args)
	if not isSafeString(fmt) then return fmt end
	if type(args) ~= "table" then return fmt end
	local ok, result = pcall(string.format, fmt, unpack(args))
	return ok and result or fmt
end

local function SafePack(...)
	if _G.SafePack then
		return _G.SafePack(...)
	end
	return { n = select("#", ...), ... }
end

-- ============================================================================
-- BLIZZARD CHAT API COMPATIBILITY
-- ============================================================================
-- Newer clients moved most chat helpers into ChatFrameUtil. Older frozen clients
-- (Wrath/Cata Classic) still use the global versions.

local ChatFrameUtil = _G.ChatFrameUtil
local API = {}

function API.GetChatCategory(chatType)
	if ChatFrameUtil and ChatFrameUtil.GetChatCategory then
		return ChatFrameUtil.GetChatCategory(chatType)
	elseif _G.Chat_GetChatCategory then
		return _G.Chat_GetChatCategory(chatType)
	end
	return chatType
end

function API.AddMessageEventFilter(event, func)
	if ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter then
		return ChatFrameUtil.AddMessageEventFilter(event, func)
	elseif _G.ChatFrame_AddMessageEventFilter then
		return _G.ChatFrame_AddMessageEventFilter(event, func)
	end
end

function API.RemoveMessageEventFilter(event, func)
	if ChatFrameUtil and ChatFrameUtil.RemoveMessageEventFilter then
		return ChatFrameUtil.RemoveMessageEventFilter(event, func)
	elseif _G.ChatFrame_RemoveMessageEventFilter then
		return _G.ChatFrame_RemoveMessageEventFilter(event, func)
	end
end

-- Runs the registered message event filters once. Returns discard, arg1..argN
function API.ProcessMessageEventFilters(frame, event, ...)
	if ChatFrameUtil and ChatFrameUtil.ProcessMessageEventFilters then
		return ChatFrameUtil.ProcessMessageEventFilters(frame, event, ...)
	end

	local filters = _G.ChatFrame_GetMessageEventFilters and _G.ChatFrame_GetMessageEventFilters(event)
	if not filters then
		return false, ...
	end

	local args = SafePack(...)
	for _, filterFunc in next, filters do
		local results = SafePack(filterFunc(frame, event, unpack(args, 1, args.n)))
		if results[1] then
			return true
		end
		if results[2] then
			args = SafePack(unpack(results, 2, results.n))
		end
	end
	return false, unpack(args, 1, args.n)
end

function API.GetMobileEmbeddedTexture(r, g, b)
	if ChatFrameUtil and ChatFrameUtil.GetMobileEmbeddedTexture then
		return ChatFrameUtil.GetMobileEmbeddedTexture(r, g, b)
	elseif _G.ChatFrame_GetMobileEmbeddedTexture then
		return _G.ChatFrame_GetMobileEmbeddedTexture(r, g, b)
	end
	return ""
end

local function GetMentorChannelStatus(status, ruleset)
	if ChatFrameUtil and ChatFrameUtil.GetMentorChannelStatus then
		return ChatFrameUtil.GetMentorChannelStatus(status, ruleset)
	elseif _G.ChatFrame_GetMentorChannelStatus then
		return _G.ChatFrame_GetMentorChannelStatus(status, ruleset)
	end
end

-- AFK/DND/GM/Guide/Newcomer flag in front of the player name
function API.GetPFlag(specialFlag, zoneChannelID, channelIndex)
	if not isSafeString(specialFlag) or specialFlag == "" then
		return ""
	end

	if ChatFrameUtil and ChatFrameUtil.GetPFlag then
		local ok, flag = pcall(ChatFrameUtil.GetPFlag, specialFlag, zoneChannelID, channelIndex)
		if ok then return flag or "" end
	end

	if specialFlag == "GM" or specialFlag == "DEV" then
		return "|TInterface\\ChatFrame\\UI-ChatIcon-Blizz:12:20:0:0:32:16:4:28:0:16|t "
	elseif specialFlag == "GUIDE" or specialFlag == "NEWCOMER" then
		local Enum = _G.Enum
		if not (Enum and Enum.PlayerMentorshipStatus and _G.C_ChatInfo and _G.C_ChatInfo.GetChannelRulesetForChannelID) then
			return ""
		end
		local wanted = specialFlag == "GUIDE" and Enum.PlayerMentorshipStatus.Mentor or Enum.PlayerMentorshipStatus.Newcomer
		local status = GetMentorChannelStatus(wanted, _G.C_ChatInfo.GetChannelRulesetForChannelID(zoneChannelID))
		if status == Enum.PlayerMentorshipStatus.Mentor then
			return (_G.NPEV2_CHAT_USER_TAG_GUIDE or "") .. " "
		elseif status == Enum.PlayerMentorshipStatus.Newcomer then
			return _G.NPEV2_CHAT_USER_TAG_NEWCOMER or ""
		end
		return ""
	end

	return _G["CHAT_FLAG_" .. specialFlag] or ""
end

-- Timestamp text the default UI would put in front of a chat line, or ""
function API.GetTimestamp()
	local fmt
	if ChatFrameUtil and ChatFrameUtil.GetTimestampFormat then
		fmt = ChatFrameUtil.GetTimestampFormat()
	elseif _G.GetChatTimestampFormat then
		fmt = _G.GetChatTimestampFormat()
	end
	if not fmt then return "" end

	if _G.TimeUtil and _G.TimeUtil.BetterDate then
		return _G.TimeUtil.BetterDate(fmt, time())
	elseif _G.BetterDate then
		return _G.BetterDate(fmt, time())
	end
	return date(fmt)
end

-- {skull} / {rt1} raid icons and {g1} group expressions, same as the default formatter.
-- The C function accepts secret values, so this also works during chat lockdown.
function API.ReplaceIconExpressions(msg, suppressRaidIcons, chatGroup)
	local secret = isSecretValue(msg)
	if not secret and SafeType(msg) ~= "string" then return msg end
	if not secret and not string.find(msg, "{", 1, true) then
		return msg
	end

	local C_ChatInfo = _G.C_ChatInfo
	if C_ChatInfo and C_ChatInfo.ReplaceIconAndGroupExpressions then
		local noExpansion = false
		if ChatFrameUtil and ChatFrameUtil.CanChatGroupPerformExpressionExpansion then
			noExpansion = not ChatFrameUtil.CanChatGroupPerformExpressionExpansion(chatGroup)
		end
		local ok, result = pcall(C_ChatInfo.ReplaceIconAndGroupExpressions, msg, suppressRaidIcons and true or false, noExpansion)
		if ok and result then return result end
		return msg
	end

	if secret or suppressRaidIcons or not (_G.ICON_TAG_LIST and _G.ICON_LIST) then
		return msg
	end
	return (string.gsub(msg, "%b{}", function(tag)
		local term = string.lower(string.sub(tag, 2, -2))
		local index = _G.ICON_TAG_LIST[term]
		if index and _G.ICON_LIST[index] then
			return _G.ICON_LIST[index] .. "0|t"
		end
	end))
end

-- Long runs of spaces are cut to 4 like the default UI. The C function accepts secret values.
function API.RemoveExtraSpaces(msg)
	local secret = isSecretValue(msg)
	if not secret and SafeType(msg) ~= "string" then return msg end
	local C_StringUtil = _G.C_StringUtil
	if C_StringUtil and C_StringUtil.RemoveContiguousSpaces then
		local ok, result = pcall(C_StringUtil.RemoveContiguousSpaces, msg, 4)
		if ok and result then return result end
		return msg
	end
	if secret then return msg end
	return (string.gsub(msg, "     +", "    "))
end

-- Other addons can decorate sender names through Blizzard's sender name filters.
-- The registry itself skips filters that cannot read a secret name.
-- Never called with a secret name: addon filters can't read secrets anyway, and the
-- lockdown path stays out of Blizzard code.
function API.ProcessSenderNameFilters(event, decoratedName, args)
	if not (ChatFrameUtil and ChatFrameUtil.ProcessSenderNameFilters) or not args then
		return decoratedName
	end
	if not isSafeString(decoratedName) then
		return decoratedName
	end
	local ok, result = pcall(ChatFrameUtil.ProcessSenderNameFilters, event, decoratedName, unpack(args, 1, args.n))
	if ok and result ~= nil then
		return result
	end
	return decoratedName
end

-- class, level (level only on clients that return it, it can be secret during lockdown)
function API.GetClassAndLevelFromGUID(guid)
	if not isSafeString(guid) or guid == "" or not _G.GetPlayerInfoByGUID then return nil, nil end
	local ok, _, englishClass, _, _, _, _, _, level = pcall(_G.GetPlayerInfoByGUID, guid)
	if not ok then return nil, nil end
	return englishClass, level
end

-- Same chat target the default UI uses for access IDs and dedicated windows
function API.GetChatTarget(chatGroup, playerTarget, channelTarget)
	if chatGroup == "CHANNEL" or chatGroup == "BN_CONVERSATION" then
		if isSecretValue(channelTarget) then return "" end
		return tostring(channelTarget or "")
	elseif chatGroup == "WHISPER" or chatGroup == "BN_WHISPER" then
		if not isSafeString(playerTarget) then
			return playerTarget
		end
		if string.sub(playerTarget, 1, 2) ~= "|K" then
			return string.upper(playerTarget)
		end
		return playerTarget
	end
	return nil
end

function API.GetAccessID(chatType, chatTarget, chanSender)
	if not _G.ChatHistory_GetAccessID then return 0 end
	if isSecretValue(chatTarget) or isSecretValue(chanSender) then
		local ok, id = pcall(_G.ChatHistory_GetAccessID, chatType, nil, nil)
		return ok and id or 0
	end
	local ok, id = pcall(_G.ChatHistory_GetAccessID, chatType, chatTarget, chanSender)
	return ok and id or 0
end

-- Whisper tab flashing for windows that are not currently visible
function API.FlashTabIfNotShown(frame, info, chatType, chatGroup, chatTarget)
	if not frame or not info or isSecretValue(chatTarget) then return end
	if chatType ~= "WHISPER" and chatType ~= "BN_WHISPER" then return end

	if ChatFrameUtil and ChatFrameUtil.FlashTabIfNotShown then
		pcall(ChatFrameUtil.FlashTabIfNotShown, frame, info, chatType, chatGroup, chatTarget)
		return
	end

	if frame:IsShown() then return end
	local flash = (frame == _G.DEFAULT_CHAT_FRAME and info.flashTabOnGeneral) or (frame ~= _G.DEFAULT_CHAT_FRAME and info.flashTab)
	if not flash then return end
	if _G.FCFManager_ShouldSuppressMessageFlash and _G.FCFManager_ShouldSuppressMessageFlash(frame, chatGroup, chatTarget) then
		return
	end
	if _G.FCF_StartAlertFlash then
		_G.FCF_StartAlertFlash(frame)
	end
end

-- "1. General - Elwynn Forest" or resolved community channel name
function API.ResolvePrefixedChannelName(channelArg)
	if not isSafeString(channelArg) or channelArg == "" then return "" end
	local resolver = (ChatFrameUtil and ChatFrameUtil.ResolvePrefixedChannelName) or _G.ChatFrame_ResolvePrefixedChannelName
	if resolver then
		-- the resolver reads community names, keep the plain name unless the result is a safe string
		local ok, result = pcall(resolver, channelArg)
		if ok and isSafeString(result) then return result end
	end
	return channelArg
end

-- ============================================================================
-- CHAT EVENT CLASSIFICATION
-- ============================================================================

-- The default UI shows these as plain arg1 text with no sender in front
local ARG1_ONLY_TYPES = {
	SYSTEM = true,
	SKILL = true,
	CURRENCY = true,
	MONEY = true,
	OPENING = true,
	TRADESKILLS = true,
	PET_INFO = true,
	TARGETICONS = true,
	BN_WHISPER_PLAYER_OFFLINE = true,
	LOOT = true,
	COLLECTED_APPEARANCE = true,
}

local function isArg1OnlyType(chatType)
	if type(chatType) ~= "string" then return false end
	if ARG1_ONLY_TYPES[chatType] then return true end
	local p6, p7, p10 = string.sub(chatType, 1, 6), string.sub(chatType, 1, 7), string.sub(chatType, 1, 10)
	return p7 == "COMBAT_" or p6 == "SPELL_" or p10 == "BG_SYSTEM_"
end

-- Achievement style messages where arg1 carries a %s for the player link
local ACHIEVEMENT_TYPES = {
	ACHIEVEMENT = true,
	GUILD_ACHIEVEMENT = true,
}

-- NPC speech: the format string has %s for the NPC name and the text can carry its own %s
local function isNPCSpeechType(chatType)
	if type(chatType) ~= "string" then return false end
	return string.sub(chatType, 1, 7) == "MONSTER" or string.sub(chatType, 1, 9) == "RAID_BOSS"
end

-- System-only events: no user typed text in these
local SYSTEM_ONLY_CHAT_EVENTS = {
	ACHIEVEMENT = true,
	GUILD_ACHIEVEMENT = true,
	SYSTEM = true,
	AFK = true,
	DND = true,
	IGNORED = true,
	ERRORS = true,
	ADDON = true,
	CHANNEL_NOTICE = true,
	CHANNEL_NOTICE_USER = true,
	COMBAT_MISC_INFO = true,
	COMBAT_XP_GAIN = true,
	COMBAT_FACTION_CHANGE = true,
	COMBAT_HONOR_GAIN = true,
	TRADESKILLS = true,
	LOOT = true,
	MONEY = true,
	CURRENCY = true,
	PET_INFO = true,
	PET_BATTLE_COMBAT_LOG = true,
	PET_BATTLE_INFO = true,
	MONSTER_SAY = true,
	MONSTER_YELL = true,
	MONSTER_WHISPER = true,
	MONSTER_EMOTE = true,
	MONSTER_PARTY = true,
	MONSTER_RAID = true,
	RAID_BOSS_EMOTE = true,
	RAID_BOSS_WHISPER = true,
	OPENING = true,
	BG_SYSTEM_ALLIANCE = true,
	BG_SYSTEM_HORDE = true,
	BG_SYSTEM_NEUTRAL = true,
	BN_INLINE_TOAST_ALERT = true,
	BN_INLINE_TOAST_BROADCAST = true,
	BN_INLINE_TOAST_BROADCAST_INFORM = true,
	BN_INLINE_TOAST_CONVERSATION = true,
	BN_WHISPER_PLAYER_OFFLINE = true,
}

-- Events where players type the text
local USER_CHAT_EVENTS = {
	SAY = true,
	YELL = true,
	EMOTE = true,
	TEXT_EMOTE = true,
	WHISPER = true,
	WHISPER_INFORM = true,
	GUILD = true,
	OFFICER = true,
	PARTY = true,
	PARTY_LEADER = true,
	RAID = true,
	RAID_LEADER = true,
	RAID_WARNING = true,
	INSTANCE_CHAT = true,
	INSTANCE_CHAT_LEADER = true,
	CHANNEL = true,
	BN_WHISPER = true,
	BN_WHISPER_INFORM = true,
	BN_CONVERSATION = true,
	BN_CONVERSATION_NOTICE = true,
	COMMUNITIES_CHANNEL = true,
}

local function isSystemOnlyEvent(chatType)
	return SYSTEM_ONLY_CHAT_EVENTS[chatType] or false
end

local function isUserChatEvent(chatType)
	return USER_CHAT_EVENTS[chatType] or false
end

-- ============================================================================
-- EXPORT FUNCTIONS TO ADDON
-- ============================================================================

addon.API = API
addon.GetNumChatWindows = GetNumChatWindows
addon.GetMaxChatChannels = GetMaxChatChannels
addon.isInAnyInstance = isInAnyInstance
addon.ApplyDefaults = ApplyDefaults
addon.isSecretValue = isSecretValue
addon.canAccessValue = canAccessValue
addon.isSafeString = isSafeString
addon.safestr = safestr
addon.safestr_bool = safestr_bool
addon.SafeType = SafeType
addon.SafeMatch = SafeMatch
addon.SafeGSub = SafeGSub
addon.SafeFormat = SafeFormat
addon.SafePack = SafePack
addon.isArg1OnlyType = isArg1OnlyType
addon.isNPCSpeechType = isNPCSpeechType
addon.ACHIEVEMENT_TYPES = ACHIEVEMENT_TYPES
addon.isSystemOnlyEvent = isSystemOnlyEvent
addon.isUserChatEvent = isUserChatEvent
addon.SYSTEM_ONLY_CHAT_EVENTS = SYSTEM_ONLY_CHAT_EVENTS
addon.USER_CHAT_EVENTS = USER_CHAT_EVENTS

-- ============================================================================
-- SHARED UI HELPERS (used by filter.lua, stickychannels.lua)
-- ============================================================================

local function isRestricted()
	return addon.IsRestricted and addon:IsRestricted()
end

local function guardRestricted()
	if isRestricted() then
		if addon.NotifyConfigLocked then
			addon:NotifyConfigLocked()
		end
		return true
	end
	return false
end

local function createDialogFrame(frameName, titleText)
	local frame = _G.CreateFrame("Frame", frameName, _G.UIParent, _G.BackdropTemplateMixin and "BackdropTemplate")
	frame:SetFrameStrata("DIALOG")
	frame:SetToplevel(true)
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	frame:SetWidth(380)
	frame:SetHeight(570)

	frame:SetBackdrop({
		bgFile = "Interface/Tooltips/UI-Tooltip-Background",
		edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
		tile = true,
		tileSize = 16,
		edgeSize = 32,
		insets = { left = 5, right = 5, top = 5, bottom = 5 }
	})
	frame:SetBackdropColor(0, 0, 0, 1)
	frame:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 0)

	local closeButton = _G.CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	closeButton:SetPoint("TOPRIGHT", frame, -15, -8)

	local header = frame:CreateFontString("$parentHeaderText", "ARTWORK", "GameFontNormal")
	header:SetJustifyH("LEFT")
	header:SetPoint("CENTER", frame, "TOP", 0, -20)
	header:SetText(titleText)

	return frame
end

local function createScrollFrame(parent, yOffset)
	local scrollFrame = _G.CreateFrame("ScrollFrame", parent:GetName().."_Scroll", parent, "UIPanelScrollFrameTemplate")
	local scrollChild = _G.CreateFrame("Frame", parent:GetName().."_ScrollChild", scrollFrame, _G.BackdropTemplateMixin and "BackdropTemplate")
	scrollFrame:SetPoint("TOPLEFT", 10, yOffset)
	scrollFrame:SetPoint("BOTTOMRIGHT", -40, 70)
	scrollFrame:SetScrollChild(scrollChild)

	return scrollFrame, scrollChild
end

addon.isRestricted = isRestricted
addon.guardRestricted = guardRestricted
addon.createDialogFrame = createDialogFrame
addon.createScrollFrame = createScrollFrame
