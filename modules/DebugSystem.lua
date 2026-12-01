--[[
	DebugSystem.lua - Debug logging and value inspection for XanChat

	Hot paths check addon.debugChat before building debug strings, so nothing is
	concatenated or formatted while debugging is off.
]]

local ADDON_NAME, private = ...
local addon = _G[ADDON_NAME]

addon.private = private or addon.private
addon.L = (private and private.L) or addon.L or {}

-- ============================================================================
-- DEBUG SYSTEM
-- ============================================================================

local DEBUG_PREFIX = "XanChatDebug"
local MAX_DEPTH = 5
local MAX_TABLE_ITEMS = 10
local LOG_LIMIT = 2000

local function isDebugging()
	return addon.debugChat and true or false
end

-- Keeps the last LOG_LIMIT debug lines in the saved variables for /xanchat debugdump
local function writeLog(line)
	local db = _G.XCHT_DB
	if not db then return end

	local log = db.debugLog
	if type(log) ~= "table" or type(log.data) ~= "table" then
		log = { head = 0, size = 0, limit = LOG_LIMIT, data = {} }
		db.debugLog = log
	end

	local limit = log.limit or LOG_LIMIT
	local head = (log.head or 0) + 1
	if head > limit then head = 1 end
	log.head = head
	log.data[head] = date("%H:%M:%S ") .. line
	if (log.size or 0) < limit then
		log.size = (log.size or 0) + 1
	end
end

local function dbg(msg)
	if not msg or not isDebugging() then return end

	local frame = _G.DEFAULT_CHAT_FRAME
	if frame and frame.AddMessage then
		pcall(frame.AddMessage, frame, DEBUG_PREFIX..": "..msg)
	end

	-- secret values must never end up in the saved variables
	if addon.isSafeString and addon.isSafeString(msg) then
		writeLog(msg)
	else
		writeLog("<line contains secret values>")
	end
end

local function safeToString(v)
	local ok, res = pcall(tostring, v)
	return ok and res or ""
end

local function safeValue(v, depth)
	depth = depth or 0
	if depth > MAX_DEPTH then
		return "<max-depth-reached>"
	end

	local t = type(v)

	if t == "string" then
		if addon.isSecretValue and addon.isSecretValue(v) then
			return "<secret-string> ¦¦¦ "..safeToString(v)
		end
		if addon.canAccessValue and not addon.canAccessValue(v) then
			return "<inaccessible-string>"
		end
		return v
	end

	if t == "number" or t == "boolean" then
		if addon.isSecretValue and addon.isSecretValue(v) then
			return "<secret-"..t..">"
		end
		return tostring(v)
	end
	if t == "nil" then
		return "nil"
	end

	if t == "table" then
		-- secret tables (discordInfo, community line info) cannot be indexed or iterated
		if addon.isSecretValue and addon.isSecretValue(v) then
			return "<secret-table>"
		end
		if _G.canaccesstable and not _G.canaccesstable(v) then
			return "<inaccessible-table>"
		end
		if v.GetObjectType then
			local name = v.GetName and v:GetName()
			return name and "<Frame:"..name..">" or "<Frame:anonymous>"
		end

		local mt = getmetatable(v)
		if mt and mt.__index then
			return "<table-with-metatable>"
		end

		local parts = {}
		local count = 0
		for k, val in pairs(v) do
			count = count + 1
			if count > MAX_TABLE_ITEMS then
				parts[#parts + 1] = "...<truncated>"
				break
			end
			parts[#parts + 1] = "["..safeValue(k, depth + 1).."]="..safeValue(val, depth + 1)
		end
		return "{"..table.concat(parts, ", ").."}"
	end

	if t == "function" then return "<function>" end
	if t == "userdata" then return "<userdata>" end

	return "<"..t..">"
end

local function safeLength(v)
	if type(v) ~= "string" then return 0 end
	if addon.isSafeString and not addon.isSafeString(v) then return 0 end
	return #v
end

local function safeSub(v, startPos, length)
	if type(v) ~= "string" then
		return "<non-string>"
	end
	if addon.isSafeString and not addon.isSafeString(v) then
		return "<secret-string> ¦¦¦ "..safeToString(v)
	end
	if length then
		return string.sub(v, startPos or 1, (startPos or 1) + length - 1)
	end
	return string.sub(v, startPos or 1)
end

local function safeBool(v)
	if addon.isSecretValue and addon.isSecretValue(v) then return "<secret-boolean>" end
	if v == true then return "true" end
	if v == false then return "false" end
	return safeValue(v)
end

local function debugPrint(...)
	if not isDebugging() then return end

	local out = {}
	for i = 1, select("#", ...) do
		out[i] = safeValue((select(i, ...)))
	end

	local ok, line = pcall(table.concat, out, " ")
	dbg(ok and line or "<error: failed to concatenate values>")
end

-- ============================================================================
-- CHAT LOCKDOWN AND ENCOUNTER DEBUG FUNCTIONS
-- ============================================================================
-- There is no event for chat messaging lockdown changes, so while debugging the
-- state is polled. Nothing here runs when chat debugging is off.

local _chatLockdownLast = nil

function addon:CheckChatLockdownState()
	if not isDebugging() or not (_G.C_ChatInfo and _G.C_ChatInfo.InChatMessagingLockdown) then return end

	local isLocked = _G.C_ChatInfo.InChatMessagingLockdown()
	if _chatLockdownLast == isLocked then return end

	_chatLockdownLast = isLocked
	self.dbg("ChatLockdown: state="..safeBool(isLocked))
	if self.DebugChatHandlerState then
		self:DebugChatHandlerState("chat-lockdown-change")
	end
end

function addon:OnEncounterStart()
	if not isDebugging() then return end
	self.dbg("OnEncounterStart: encounter started")
	if self.DebugChatHandlerState then
		self:DebugChatHandlerState("encounter-start")
	end
end

function addon:OnEncounterEnd()
	if not isDebugging() then return end
	self.dbg("OnEncounterEnd: encounter ended")
	if self.DebugChatHandlerState then
		self:DebugChatHandlerState("encounter-end")
	end
end

-- Starts or stops the lockdown probe and encounter events to match the debug setting
function addon:UpdateDebugWatchers()
	local wanted = isDebugging() and self._addonEnabled

	if wanted then
		if not self._debugWatchers then
			self:RegisterEvent("ENCOUNTER_START", "OnEncounterStart")
			self:RegisterEvent("ENCOUNTER_END", "OnEncounterEnd")
			if _G.C_ChatInfo and _G.C_ChatInfo.InChatMessagingLockdown then
				self._chatLockdownTicker = self:NewTicker(0.5, function()
					addon:CheckChatLockdownState()
				end)
			end
			self._debugWatchers = true
		end
		_chatLockdownLast = nil
		self:CheckChatLockdownState()
		if _G.IsEncounterInProgress and _G.IsEncounterInProgress() then
			self:OnEncounterStart()
		end
	elseif self._debugWatchers then
		self:UnregisterEvent("ENCOUNTER_START", "OnEncounterStart")
		self:UnregisterEvent("ENCOUNTER_END", "OnEncounterEnd")
		if self._chatLockdownTicker then
			self:CancelTicker(self._chatLockdownTicker)
			self._chatLockdownTicker = nil
		end
		self._debugWatchers = nil
	end
end

-- ============================================================================
-- EXPORT FUNCTIONS TO ADDON
-- ============================================================================

addon.dbg = dbg
addon.dbgValue = safeValue
addon.dbgSafeValue = safeValue
addon.dbgSafeLength = safeLength
addon.dbgSafeSub = safeSub
addon.dbgSafeBool = safeBool
addon.DebugPrint = debugPrint
addon.DebugValue = safeValue
