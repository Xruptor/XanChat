--[[
	ChannelShortening.lua - Channel information and short channel names for XanChat

	Channel info comes straight from the event arguments. channelName (arg4), zoneChannelID (arg7),
	channelIndex (arg8) and channelBaseName (arg9) are never secret, so the same code works during
	chat messaging lockdown.
]]

local ADDON_NAME, private = ...
local addon = _G[ADDON_NAME]

addon.private = private or addon.private
addon.L = (private and private.L) or addon.L or {}

local L = addon.L

-- ============================================================================
-- SHORT NAME TABLE
-- ============================================================================
-- Each entry: bracket pattern matched against "[N. Channel Name]", the lowercase
-- name with spaces/dashes removed for the fallback check, and the short name.
-- Trade services has to be checked before Trade.

local SHORT_CHANNELS = {
	{ "ChannelTradeServices", nil, "ShortTradeServices", "(%[%d+%. )Trade %([^()]*%).-%]", nil, "TRS" },
	{ "ChannelGeneral", "ChannelPatternShortGeneral", "ShortGeneral", "(%[%d+%. )General.-%]", "general", "GN" },
	{ "ChannelTrade", "ChannelPatternShortTrade", "ShortTrade", "(%[%d+%. )Trade.-%]", "trade", "TR" },
	{ "ChannelWorldDefense", "ChannelPatternShortWorldDefense", "ShortWorldDefense", "(%[%d+%. )WorldDefense.-%]", "worlddefense", "WD" },
	{ "ChannelLocalDefense", "ChannelPatternShortLocalDefense", "ShortLocalDefense", "(%[%d+%. )LocalDefense.-%]", "localdefense", "LD" },
	{ "ChannelLookingForGroup", "ChannelPatternShortLookingForGroup", "ShortLookingForGroup", "(%[%d+%. )LookingForGroup.-%]", "lookingforgroup", "LFG" },
	{ "ChannelGuildRecruitment", "ChannelPatternShortGuildRecruitment", "ShortGuildRecruitment", "(%[%d+%. )GuildRecruitment.-%]", "guildrecruitment", "GR" },
	{ "ChannelNewComerChat", "ChannelPatternShortNewcomerChat", "ShortNewComerChat", "(%[%d+%. )Newcomer Chat.-%]", "newcomer", "NC" },
}

-- Zone channel IDs (arg7) are the same in every language, so they are checked first.
-- Guild recruitment has no fixed ID here and is matched by name.
local ZONE_CHANNEL_SHORT_KEYS = {
	[1] = "ShortGeneral",
	[2] = "ShortTrade",
	[22] = "ShortLocalDefense",
	[23] = "ShortWorldDefense",
	[26] = "ShortLookingForGroup",
	[32] = "ShortNewComerChat",
	[42] = "ShortTradeServices",
}
local ZONE_CHANNEL_SHORT_DEFAULTS = {
	ShortGeneral = "GN",
	ShortTrade = "TR",
	ShortLocalDefense = "LD",
	ShortWorldDefense = "WD",
	ShortLookingForGroup = "LFG",
	ShortNewComerChat = "NC",
	ShortTradeServices = "TRS",
}

local resolvedShortChannels

local function getShortChannelTable()
	if resolvedShortChannels then return resolvedShortChannels end

	resolvedShortChannels = {}
	for i, entry in ipairs(SHORT_CHANNELS) do
		local bracketKey, normKey, shortKey, bracketDefault, normDefault, shortDefault = unpack(entry)
		local normalized = (normKey and L[normKey]) or normDefault
		if normalized then
			normalized = string.lower((string.gsub(normalized, "[%s%-]", "")))
		end
		resolvedShortChannels[i] = {
			bracket = L[bracketKey] or bracketDefault,
			normalized = normalized,
			short = L[shortKey] or shortDefault,
		}
	end
	return resolvedShortChannels
end

local shortNameCache = {}

-- Short name for a channel, or nil when the channel has no short name
local function lookupShortChannelName(fullName, channelNum, zoneChannelID)
	local zoneKey = type(zoneChannelID) == "number" and not addon.isSecretValue(zoneChannelID) and ZONE_CHANNEL_SHORT_KEYS[zoneChannelID]
	if zoneKey then
		if addon.debugChat then
			addon.dbg("lookupShortChannelName: zone channel id="..tostring(zoneChannelID).." mapped to '"..tostring(L[zoneKey] or ZONE_CHANNEL_SHORT_DEFAULTS[zoneKey]).."'")
		end
		return L[zoneKey] or ZONE_CHANNEL_SHORT_DEFAULTS[zoneKey]
	end

	if not addon.isSafeString(fullName) or fullName == "" then return nil end

	local cacheKey = fullName
	local cached = shortNameCache[cacheKey]
	if cached ~= nil then
		return cached or nil
	end

	local result = false
	local bracketed = "[" .. tostring(channelNum or 0) .. ". " .. fullName .. "]"
	local entries = getShortChannelTable()

	for i = 1, #entries do
		local entry = entries[i]
		local ok, found = pcall(string.find, bracketed, entry.bracket)
		if ok and found then
			result = entry.short
			break
		end
	end

	if not result then
		-- drop the " - Zone" part and compare the plain channel name
		local base = string.match(fullName, "^(.-)%s+%-%s+.+$") or fullName
		local normalized = string.lower((string.gsub(base, "[%s%-]", "")))
		for i = 1, #entries do
			local entry = entries[i]
			local key = entry.normalized
			if key and #key >= 4 and string.sub(normalized, 1, #key) == key then
				result = entry.short
				if addon.debugChat then
					addon.dbg("lookupShortChannelName: fallback lookup mapped to '"..tostring(result).."'")
				end
				break
			end
		end
	end

	shortNameCache[cacheKey] = result
	return result or nil
end

-- ============================================================================
-- CHANNEL INFORMATION
-- ============================================================================

local function useShortNames()
	return _G.XCHT_DB and _G.XCHT_DB.shortNames
end

-- Fills channel_number, channel_full_name and channel_name on the section table
local function extractChannelInfo(s, arg4, arg7, arg8, arg9, chatGroup)
	if not s then return end

	s.channel_number = ""
	s.channel_full_name = ""
	s.channel_name = ""
	s.zone_channel_id = (type(arg7) == "number" and not addon.isSecretValue(arg7)) and arg7 or 0

	if chatGroup == "BN_CONVERSATION" then
		local bnChannelNum = tonumber(arg8) or 0
		s.channel_number = tostring(addon.GetMaxChatChannels() + bnChannelNum)
		if _G.CHAT_BN_CONVERSATION_SEND then
			s.channel_full_name = string.match(_G.CHAT_BN_CONVERSATION_SEND, "%d%.%s+(.-)%]") or ""
		end
		s.channel_name = s.channel_full_name
		return
	end

	if type(arg8) ~= "number" or addon.isSecretValue(arg8) or arg8 <= 0 then
		return
	end

	local fullName = ""
	if addon.isSafeString(arg4) and arg4 ~= "" then
		local resolved = addon.API.ResolvePrefixedChannelName(arg4)
		fullName = string.match(resolved, "^%d+%.%s*(.*)$") or resolved
	end
	if fullName == "" and addon.isSafeString(arg9) then
		fullName = arg9
	end
	if fullName == "" then
		return
	end

	s.channel_number = tostring(arg8)
	s.channel_full_name = fullName
	s.channel_name = fullName
end

-- Name shown inside the channel bracket
local function getChannelDisplayName(m)
	local fullName = m.channel_full_name
	if not fullName or fullName == "" then
		fullName = m.channel_name or ""
	end
	if fullName == "" then return "" end

	if useShortNames() then
		local shortName = lookupShortChannelName(fullName, m.channel_number, m.zone_channel_id)
		if addon.debugChat then
			local lockdown = _G.C_ChatInfo and _G.C_ChatInfo.InChatMessagingLockdown and _G.C_ChatInfo.InChatMessagingLockdown()
			if shortName then
				addon.dbg("getChannelDisplayName: '"..fullName.."' -> '"..shortName.."' lockdown="..tostring(lockdown))
			else
				addon.dbg("getChannelDisplayName: no match for '"..fullName.."', returning original lockdown="..tostring(lockdown))
			end
		end
		return shortName or fullName
	end
	return fullName
end

-- "[2. Trade - City]" or "[2] [TR]" as a clickable channel link, with a trailing space
local function buildChannelPrefix(m)
	local channelNum = m.channel_number
	if not channelNum or channelNum == "" or channelNum == "0" then return "" end

	local displayName = getChannelDisplayName(m)
	if displayName == "" then return "" end

	if useShortNames() then
		return "|Hchannel:channel:"..channelNum.."|h["..channelNum.."] ["..displayName.."]|h "
	end
	return "|Hchannel:channel:"..channelNum.."|h["..channelNum..". "..displayName.."]|h "
end

-- Shortens the channel bracket inside Blizzard's own output (used for output-only events)
local function applyShortChannelNamesToSections(m)
	if not m then return end

	local channelNum = m.channel_number
	if channelNum and channelNum ~= "" then
		m.channel_name = getChannelDisplayName(m)
	end

	if not useShortNames() or not channelNum or channelNum == "" then
		if addon.debugChat then
			addon.dbg("applyShortChannelNamesToSections: shortNames disabled or no channel")
		end
		return
	end

	local output = m.OUTPUT
	if not addon.isSafeString(output) or output == "" then
		if addon.debugChat then
			addon.dbg("applyShortChannelNamesToSections: no OUTPUT to process")
		end
		return
	end

	local shortName = lookupShortChannelName(m.channel_full_name, channelNum, m.zone_channel_id)
	if not shortName then return end

	local replacement = "["..channelNum.."] ["..string.gsub(shortName, "%%", "%%%%").."]"
	local newOutput, count = string.gsub(output, "%["..channelNum.."%. [^%]]*%]", replacement, 1)
	if count > 0 then
		m.OUTPUT = newOutput
		if addon.debugChat then
			addon.dbg("applyShortChannelNamesToSections: replaced bracket with '"..replacement.."'")
		end
	end
end

-- ============================================================================
-- EXPORT FUNCTIONS TO ADDON
-- ============================================================================

addon.extractChannelInfo = extractChannelInfo
addon.lookupShortChannelName = lookupShortChannelName
addon.getChannelDisplayName = getChannelDisplayName
addon.buildChannelPrefix = buildChannelPrefix
addon.applyShortChannelNamesToSections = applyShortChannelNamesToSections
