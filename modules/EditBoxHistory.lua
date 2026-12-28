--[[
	EditBoxHistory.lua - Saved chat edit box history for XanChat
]]

local ADDON_NAME, private = ...
local addon = _G[ADDON_NAME]

addon.private = private or addon.private
addon.L = (private and private.L) or addon.L or {}

local MAX_HISTORY_LINES = 40

-- protected commands are never stored, putting them back in the edit box is not ours to do
local COMMAND_BLACKLIST = {
	["/tm"] = true,
	["/targetmarker"] = true,
}

local function isProtectedLine(text)
	local command = string.match(text, "^%s*(/[^%s]+)")
	if not command then return false end
	command = string.lower(command)
	if COMMAND_BLACKLIST[command] then return true end
	if _G.IsSecureCmd then
		local ok, secure = pcall(_G.IsSecureCmd, command)
		if ok and secure then return true end
	end
	return false
end

local function getHistory(editBox)
	local db = addon.HistoryDB
	local name = editBox and editBox:GetName()
	if not db or not name then return nil end

	local lines = db[name]
	if not lines then
		lines = {}
		db[name] = lines
	end
	return lines
end

-- Up/Down walk through the saved lines, wrapping around at both ends
local function onArrowPressed(editBox, key)
	local lines = editBox.historyLines
	if not lines or #lines == 0 then
		return
	end

	-- leave the edit box alone while chat is in messaging lockdown
	local C_ChatInfo = _G.C_ChatInfo
	if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
		return
	end

	local index = editBox.historyIndex or 0
	if key == "DOWN" then
		index = index + 1
		if index > #lines then
			index = 1
		end
	elseif key == "UP" then
		index = index - 1
		if index < 1 then
			index = #lines
		end
	else
		return
	end

	editBox.historyIndex = index
	editBox:SetText(lines[index])
end

-- Called after the edit box stores a sent line. Blizzard passes the complete line,
-- including the /channel or /w name prefix and slash commands as typed.
local function addEditBoxHistoryLine(editBox, text)
	if type(text) ~= "string" or not addon.isSafeString(text) or text == "" then return end
	if isProtectedLine(text) then return end

	local lines = getHistory(editBox)
	if not lines then return end

	-- don't stack the same line over and over
	if lines[#lines] ~= text then
		lines[#lines + 1] = text
		while #lines > MAX_HISTORY_LINES do
			table.remove(lines, 1)
		end
	end

	editBox.historyLines = lines
	editBox.historyIndex = 0
end

local function clearEditBoxHistory(editBox)
	local lines = getHistory(editBox)
	if lines then
		wipe(lines)
	end
	editBox.historyIndex = 0
end

-- ============================================================================
-- UNSENT TEXT
-- ============================================================================
-- Blizzard empties the edit box when it loses focus (IM style) or opens it blank again
-- (classic style), so text typed but not sent is lost. It is kept per edit box and put
-- back the next time the box opens empty. Escape or sending a line drops it.
-- Only the box text is ever set: the chat type and targets are read, never written.

local drafts = setmetatable({}, { __mode = "k" })
local pendingRestore = setmetatable({}, { __mode = "k" })
local draftHooked = setmetatable({}, { __mode = "k" })

-- commands that put the text back on the chat type it was typed in
local CHAT_TYPE_COMMANDS = {
	SAY = "/s ",
	YELL = "/y ",
	EMOTE = "/e ",
	PARTY = "/p ",
	RAID = "/ra ",
	RAID_WARNING = "/rw ",
	INSTANCE_CHAT = "/i ",
	GUILD = "/g ",
	OFFICER = "/o ",
}

local function getEditBoxAttribute(editBox, key)
	if not editBox.GetAttribute then return nil end
	local value = editBox:GetAttribute(key)
	if addon.isSecretValue(value) then return nil end
	return value
end

local function getEditBoxText(editBox)
	local text = editBox:GetText()
	if not addon.isSafeString(text) then return nil end
	return text
end

local function keepDrafts()
	return _G.XCHT_DB and _G.XCHT_DB.keepUnsentChatText
end

local function saveDraft(editBox)
	if not keepDrafts() then
		drafts[editBox] = nil
		return
	end

	local text = getEditBoxText(editBox)
	if not text or not string.find(text, "%S") or isProtectedLine(text) then
		drafts[editBox] = nil
		return
	end

	local draft = drafts[editBox]
	if not draft then
		draft = {}
		drafts[editBox] = draft
	end
	draft.text = text
	draft.chatType = getEditBoxAttribute(editBox, "chatType")
	draft.tellTarget = getEditBoxAttribute(editBox, "tellTarget")
	draft.channelTarget = getEditBoxAttribute(editBox, "channelTarget")
end

-- the text to put back, with a command in front when the box is now on another chat type
local function getDraftText(editBox, draft)
	local text = draft.text
	if string.sub(text, 1, 1) == "/" then
		return text
	end

	local chatType = draft.chatType
	if chatType == getEditBoxAttribute(editBox, "chatType")
		and draft.tellTarget == getEditBoxAttribute(editBox, "tellTarget")
		and draft.channelTarget == getEditBoxAttribute(editBox, "channelTarget") then
		return text
	end

	if chatType == "WHISPER" or chatType == "BN_WHISPER" then
		local target = draft.tellTarget
		if type(target) == "string" and target ~= "" then
			return "/w "..target.." "..text
		end
		return nil
	end

	if chatType == "CHANNEL" then
		local channelNum = draft.channelTarget and _G.GetChannelName and _G.GetChannelName(draft.channelTarget)
		if type(channelNum) == "number" and not addon.isSecretValue(channelNum) and channelNum > 0 then
			return "/"..channelNum.." "..text
		end
		return nil
	end

	local command = CHAT_TYPE_COMMANDS[chatType]
	if command then
		return command..text
	end
	return nil
end

local function restoreDraft(editBox)
	local draft = drafts[editBox]
	if not draft or not keepDrafts() then return end

	local text = getDraftText(editBox, draft)
	if not text then return end

	pendingRestore[editBox] = nil
	editBox:SetText(text)
	if editBox.SetCursorPosition then
		editBox:SetCursorPosition(#text)
	end
end

local function dropDraft(editBox)
	drafts[editBox] = nil
	pendingRestore[editBox] = nil
end

local function onDraftTextChanged(editBox, userInput)
	if userInput then
		pendingRestore[editBox] = nil
		saveDraft(editBox)
		return
	end

	-- OpenChat("") blanks the box one update later, from OnUpdate while setText is still 1
	if pendingRestore[editBox] and editBox.setText == 1 then
		pendingRestore[editBox] = nil
		if getEditBoxText(editBox) == "" then
			restoreDraft(editBox)
		end
	end
end

local function onDraftFocusGained(editBox)
	if not drafts[editBox] or not keepDrafts() then return end

	if getEditBoxText(editBox) == "" then
		restoreDraft(editBox)
	end
	-- an OpenChat in progress applies its text on the next update, see onDraftTextChanged
	pendingRestore[editBox] = true
end

local function onDraftFocusLost(editBox)
	pendingRestore[editBox] = nil
end

local function setupEditBoxDraft(editBox)
	if not editBox or draftHooked[editBox] or not editBox.HookScript then return end

	editBox:HookScript("OnTextChanged", onDraftTextChanged)
	editBox:HookScript("OnEditFocusGained", onDraftFocusGained)
	editBox:HookScript("OnEditFocusLost", onDraftFocusLost)
	editBox:HookScript("OnEscapePressed", dropDraft)
	if editBox.AddHistoryLine then
		hooksecurefunc(editBox, "AddHistoryLine", dropDraft)
	end

	draftHooked[editBox] = true
end

local function setupEditBoxHistory(editBox)
	if not editBox then return end
	setupEditBoxDraft(editBox)
	if editBox.xanChatHistoryHooked then return end

	local lines = getHistory(editBox)
	if not lines then return end

	-- drop protected commands saved by older versions
	for i = #lines, 1, -1 do
		if type(lines[i]) ~= "string" or isProtectedLine(lines[i]) then
			table.remove(lines, i)
		end
	end

	editBox.historyLines = lines
	editBox.historyIndex = 0

	editBox:HookScript("OnShow", function(self)
		-- start from the most recent line again every time the edit box opens
		self.historyIndex = 0
	end)
	editBox:HookScript("OnArrowPressed", onArrowPressed)

	hooksecurefunc(editBox, "AddHistoryLine", addEditBoxHistoryLine)
	hooksecurefunc(editBox, "ClearHistory", clearEditBoxHistory)

	editBox.xanChatHistoryHooked = true
end

addon.OnArrowPressed = onArrowPressed
addon.AddEditBoxHistoryLine = addEditBoxHistoryLine
addon.ClearEditBoxHistory = clearEditBoxHistory
addon.SetupEditBoxHistory = setupEditBoxHistory
addon.ClearEditBoxDrafts = function()
	wipe(drafts)
	wipe(pendingRestore)
end
