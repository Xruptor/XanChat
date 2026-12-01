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

local function setupEditBoxHistory(editBox)
	if not editBox or editBox.xanChatHistoryHooked then return end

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
