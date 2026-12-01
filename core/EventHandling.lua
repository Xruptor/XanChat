--[[
	EventHandling.lua - Calling into the original Blizzard chat handler for XanChat
]]

local ADDON_NAME, private = ...
local addon = _G[ADDON_NAME]

addon.private = private or addon.private
addon.L = (private and private.L) or addon.L or {}

-- ============================================================================
-- EVENT PROCESSING TYPES
-- ============================================================================

local EventProcessingType = {
	Full = 1,          -- Apply all processing: patterns + sections + formatting
	PatternsOnly = 2,  -- Apply only pattern matching on captured text
	OutputOnly = 3,    -- Use only captured Blizzard output, no xanChat processing
}

local function EventIsProcessed(event)
	if type(event) == "string" and string.sub(event, 1, 8) == "CHAT_MSG" then
		return EventProcessingType.Full
	end
	return EventProcessingType.OutputOnly
end

-- ============================================================================
-- ORIGINAL HANDLER
-- ============================================================================

-- Global mode (older clients): AceHook stored ChatFrame_MessageEventHandler.
-- Frame mode (current clients): the frame's own MessageEventHandler saved before we replaced it.
local function getOriginalMessageHandler(self, frame)
	if self._chatEventHooked == "global" then
		-- RawHook by string name stores the original at hooks.ChatFrame_MessageEventHandler.
		-- An object form hook (RawHook(_G, ...)) would be keyed by the table, hooks[_G], never hooks._G.
		local hooks = self.hooks
		if not hooks then return nil end
		return hooks.ChatFrame_MessageEventHandler or (hooks[_G] and hooks[_G].ChatFrame_MessageEventHandler)
	end

	local frameName = frame and frame.GetName and frame:GetName()
	local original = frameName and self._hooks and self._hooks[frameName]
	if not original and _G.ChatFrameMixin then
		original = _G.ChatFrameMixin.MessageEventHandler
	end
	return original
end

local function callOriginalMessageHandler(self, frame, event, ...)
	local original = getOriginalMessageHandler(self, frame)
	if not original then
		return nil
	end
	return original(frame, event, ...)
end

local function shouldRunPatternPass(isSecretPayload, mode)
	return not isSecretPayload and (mode == EventProcessingType.Full or mode == EventProcessingType.PatternsOnly)
end

local function runFrameMessageFilters(frame, event, ...)
	if type(event) ~= "string" or string.sub(event, 1, 8) ~= "CHAT_MSG" then
		return false, ...
	end
	return addon.API.ProcessMessageEventFilters(frame, event, ...)
end

-- ============================================================================
-- EXPORT FUNCTIONS TO ADDON
-- ============================================================================

addon.getOriginalMessageHandler = getOriginalMessageHandler
addon.callOriginalMessageHandler = callOriginalMessageHandler
addon.shouldRunPatternPass = shouldRunPatternPass
addon.runFrameMessageFilters = runFrameMessageFilters
addon.EventIsProcessed = EventIsProcessed
addon.EventProcessingType = EventProcessingType
