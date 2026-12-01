--[[
	PatternMatching.lua - Pattern matching system for XanChat

	Matched text is swapped for a token before the message is rebuilt and swapped
	back afterwards, so other processing never touches the matched text.
]]

local ADDON_NAME, private = ...
local addon = _G[ADDON_NAME]

addon.private = private or addon.private
addon.L = (private and private.L) or addon.L or {}

-- ============================================================================
-- PATTERN MATCHING SYSTEM
-- ============================================================================

local PatternRegistry = { patterns = {}, sortedList = {}, sorted = true }
local tokenCount = 0
local MatchTable = {}
local nextPatternID = 0

local function sortByPriority(a, b)
	return (a.priority or 50) < (b.priority or 50)
end

local function RegisterPattern(pattern, owner)
	nextPatternID = nextPatternID + 1
	local idx = "xcp"..nextPatternID

	PatternRegistry.patterns[idx] = pattern
	table.insert(PatternRegistry.sortedList, pattern)
	PatternRegistry.sorted = false

	pattern.owner = owner
	pattern.idx = idx

	if addon.debugChat then addon.dbg("RegisterPattern: idx="..idx) end
	return idx
end

local function UnregisterAllPatterns(owner)
	for i = #PatternRegistry.sortedList, 1, -1 do
		local pattern = PatternRegistry.sortedList[i]
		if pattern and pattern.owner == owner then
			table.remove(PatternRegistry.sortedList, i)
			PatternRegistry.patterns[pattern.idx] = nil
		end
	end
end

local function RegisterMatch(text, ptype)
	tokenCount = tokenCount + 1
	local token = "@##"..tokenCount.."##@"

	ptype = ptype or "FRAME"
	local mt = MatchTable[ptype]
	if not mt then
		mt = {}
		MatchTable[ptype] = mt
	end
	mt[token] = text

	return token
end

-- the message being processed, handed to every matchfunc as the last argument
local currentMessage
local currentMatchFunc

local function callMatchFunc(...)
	local n = select("#", ...)
	if n == 0 then
		return currentMatchFunc(currentMessage)
	elseif n == 1 then
		return currentMatchFunc(..., currentMessage)
	end
	local parms = { ... }
	parms[n + 1] = currentMessage
	return currentMatchFunc(unpack(parms, 1, n + 1))
end

local function MatchPatterns(m, ptype)
	local text = m.message_text or ""

	-- secret values cannot be pattern matched
	if not addon.isSafeString(text) then
		if addon.debugChat then addon.dbg("MatchPatterns: secret value, returning") end
		return text
	end
	if text == "" then
		return text
	end

	ptype = ptype or "FRAME"
	tokenCount = 0

	if not PatternRegistry.sorted then
		table.sort(PatternRegistry.sortedList, sortByPriority)
		PatternRegistry.sorted = true
	end

	currentMessage = m
	local list = PatternRegistry.sortedList
	for i = 1, #list do
		local pattern = list[i]
		if ptype == (pattern.type or "FRAME") and type(pattern.pattern) == "string" and pattern.pattern ~= "" and pattern.matchfunc then
			currentMatchFunc = pattern.matchfunc
			text = string.gsub(text, pattern.pattern, callMatchFunc)
		end
	end
	currentMessage = nil
	currentMatchFunc = nil

	if addon.debugChat then addon.dbg("MatchPatterns: result="..addon.dbgSafeValue(text)) end
	return text
end

local function ReplaceMatches(m, ptype)
	local text = m.message_text or ""

	if not addon.isSafeString(text) then
		if addon.debugChat then addon.dbg("ReplaceMatches: secret value, returning") end
		return text
	end

	ptype = ptype or "FRAME"
	local mt = MatchTable[ptype]

	-- newest token first, a match can contain an older token
	for i = tokenCount, 1, -1 do
		local token = "@##"..i.."##@"
		local match = mt and mt[token]

		if match then
			text = string.gsub(text, token, (string.gsub(match, "%%", "%%%%")))
			mt[token] = nil
		elseif addon.debugChat then
			addon.dbg("ReplaceMatches: token not found: "..token)
		end
	end
	tokenCount = 0

	if addon.debugChat then addon.dbg("ReplaceMatches: result="..addon.dbgSafeValue(text)) end
	return text
end

-- ============================================================================
-- EXPORT FUNCTIONS TO ADDON
-- ============================================================================

addon.MatchPatterns = MatchPatterns
addon.ReplaceMatches = ReplaceMatches
addon.RegisterPattern = RegisterPattern
addon.UnregisterAllPatterns = UnregisterAllPatterns
addon.RegisterMatch = RegisterMatch
