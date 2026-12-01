--[[
	ChatSettings.lua - Saves and restores chat window settings and positions for XanChat

	While "Lock chat settings" is OFF, xanChat stores each chat window's layout, message
	groups, channels and colors and puts them back at login and after UI scale changes
	(alt-tab can resize the chat windows). While it is ON, xanChat leaves them alone.
]]

local ADDON_NAME, private = ...
local addon = _G[ADDON_NAME]

addon.private = private or addon.private
addon.L = (private and private.L) or addon.L or {}

-- bump when the stored layout format changes, older data is replaced instead of restored
local LAYOUT_VERSION = 2

local function isConfigLocked()
	return _G.XCHT_DB and _G.XCHT_DB.lockChatSettings and true or false
end

-- saving is skipped until login finished and while a restore is running,
-- otherwise the FCF hooks below would save half restored windows
local function canSave()
	return addon.addonLoaded and not addon._restoringSettings and _G.XCHT_DB and not isConfigLocked()
end

local function isStoredFrame(chatFrame)
	return chatFrame == _G.DEFAULT_CHAT_FRAME or chatFrame.isDocked or chatFrame:IsShown()
end

local function getFrameDB(chatFrame, create)
	local db = _G.XCHT_DB
	if not db then return nil end

	local frameID = chatFrame:GetID()
	if not frameID then return nil end

	if not create then
		return db.frames and db.frames[frameID]
	end

	db.frames = db.frames or {}
	if isStoredFrame(chatFrame) then
		db.frames[frameID] = db.frames[frameID] or {}
		return db.frames[frameID]
	end

	db.frames[frameID] = nil
	return nil
end

-- ============================================================================
-- LAYOUT SETTINGS
-- ============================================================================

local function saveLayout(chatFrame)
	if not chatFrame or not canSave() then return end

	local db = getFrameDB(chatFrame, true)
	if not db then return end

	local point, relativeTo, relativePoint, xOffset, yOffset = chatFrame:GetPoint()

	if relativeTo == nil then
		relativeTo = "UIParent"
	elseif type(relativeTo) == "table" then
		relativeTo = relativeTo:GetName() or "UIParent"
	end

	db.point = point
	db.relativeTo = relativeTo
	db.relativePoint = relativePoint
	db.xOffset = xOffset
	db.yOffset = yOffset
	db.width = chatFrame:GetWidth()
	db.height = chatFrame:GetHeight()
end

local function restoreLayout(chatFrame)
	if not chatFrame then return end

	local db = getFrameDB(chatFrame)
	if not db then return end

	-- setting anything on DEFAULT_CHAT_FRAME in retail taints Edit Mode
	if addon.IsRetail and chatFrame == _G.DEFAULT_CHAT_FRAME then
		return
	end

	if db.width and db.height then
		if not addon.IsRetail then
			chatFrame:SetSize(db.width, db.height)
		end
		if _G.SetChatWindowSavedDimensions then
			_G.SetChatWindowSavedDimensions(chatFrame:GetID(), db.width, db.height)
		end
		if not chatFrame.isTemporary and not chatFrame.isDocked and _G.FCF_RestorePositionAndDimensions then
			_G.FCF_RestorePositionAndDimensions(chatFrame)
		end
	end

	local wasMovable = chatFrame:IsMovable()
	if not wasMovable then
		chatFrame:SetMovable(true)
	end
	if not chatFrame:IsMouseEnabled() then
		chatFrame:EnableMouse(true)
	end

	if db.point and db.xOffset then
		chatFrame:SetUserPlaced(true)

		if type(db.relativeTo) ~= "string" then
			db.relativeTo = "UIParent"
		end

		local docked = db.windowInfo and db.windowInfo[9]
		if chatFrame == _G.DEFAULT_CHAT_FRAME or not chatFrame.isDocked or not docked then
			chatFrame:ClearAllPoints()
			chatFrame:SetPoint(db.point, _G[db.relativeTo] or _G.UIParent, db.relativePoint, db.xOffset, db.yOffset)
		elseif _G.FCF_DockFrame then
			_G.FCF_DockFrame(chatFrame, docked)
		end
	end

	if not wasMovable then
		chatFrame:SetMovable(false)
	end
end

-- ============================================================================
-- CHAT SETTINGS
-- ============================================================================

local function saveSettings(chatFrame)
	if not chatFrame or not canSave() then return end
	if chatFrame.isMoving or chatFrame.isDragging then return end

	local db = getFrameDB(chatFrame, true)
	if not db or not _G.GetChatWindowInfo then return end

	local frameID = chatFrame:GetID()
	local name, fontSize, r, g, b, alpha, shown, locked, docked, uninteractable = _G.GetChatWindowInfo(frameID)
	local windowMessages = _G.GetChatWindowMessages and { _G.GetChatWindowMessages(frameID) } or {}
	local windowChannels = _G.GetChatWindowChannels and { _G.GetChatWindowChannels(frameID) } or {}
	local windowMessageColors = {}

	for k = 1, #windowMessages do
		local group = windowMessages[k]
		if group and _G.ChatTypeGroup and _G.ChatTypeGroup[group] and _G.GetMessageTypeColor then
			local colorR, colorG, colorB = _G.GetMessageTypeColor(group)
			if colorR and colorG and colorB then
				windowMessageColors[#windowMessageColors + 1] = { colorR, colorG, colorB, group }
			end
		end
	end

	local parent = chatFrame:GetParent()
	db.chatParent = parent and parent:GetName() or nil
	db.windowInfo = { name, fontSize, r, g, b, alpha, shown, locked, docked, uninteractable }
	db.windowMessages = windowMessages
	db.windowChannels = windowChannels
	db.windowMessageColors = windowMessageColors
	db.windowChannelColors = nil
	db.fadingDuration = chatFrame:GetTimeVisible() or 120
	db.defaultFrameAlpha = _G.DEFAULT_CHATFRAME_ALPHA
end

local function restoreSettings(chatFrame)
	if not chatFrame then return end

	local db = getFrameDB(chatFrame)
	if not db then return end

	local frameID = chatFrame:GetID()

	-- GetChatWindowChannels returns name, zoneChannelID pairs
	if db.windowMessages and _G.GetChatWindowMessages and _G.RemoveChatWindowMessages and _G.AddChatWindowMessages then
		local current = { _G.GetChatWindowMessages(frameID) }
		for k = 1, #current do
			_G.RemoveChatWindowMessages(frameID, current[k])
		end
		for k = 1, #db.windowMessages do
			_G.AddChatWindowMessages(frameID, db.windowMessages[k])
		end
	end

	if db.windowMessageColors and _G.ChangeChatColor then
		for k = 1, #db.windowMessageColors do
			local colorData = db.windowMessageColors[k]
			if colorData and colorData[4] then
				_G.ChangeChatColor(colorData[4], colorData[1], colorData[2], colorData[3])
			end
		end
	end

	if db.windowChannels and _G.GetChatWindowChannels and _G.RemoveChatWindowChannel and _G.AddChatWindowChannel then
		local current = { _G.GetChatWindowChannels(frameID) }
		for k = 1, #current, 2 do
			if type(current[k]) == "string" then
				_G.RemoveChatWindowChannel(frameID, current[k])
			end
		end
		for k = 1, #db.windowChannels, 2 do
			if type(db.windowChannels[k]) == "string" then
				_G.AddChatWindowChannel(frameID, db.windowChannels[k])
			end
		end
	end

	local channelColors = _G.XCHT_DB and _G.XCHT_DB.channelColors
	if channelColors and _G.ChangeChatColor then
		for k = 1, #channelColors do
			local colorData = channelColors[k]
			if colorData and colorData.channelNum then
				_G.ChangeChatColor("CHANNEL"..colorData.channelNum, colorData.r, colorData.g, colorData.b)
			end
		end
	end

	local info = db.windowInfo
	if info and info[1] then
		if _G.SetChatWindowName then _G.SetChatWindowName(frameID, info[1]) end
		if _G.SetChatWindowSize then _G.SetChatWindowSize(frameID, info[2]) end
		if _G.SetChatWindowColor then _G.SetChatWindowColor(frameID, info[3], info[4], info[5]) end
		if _G.SetChatWindowAlpha then _G.SetChatWindowAlpha(frameID, info[6]) end
		if _G.SetChatWindowShown then _G.SetChatWindowShown(frameID, info[7]) end
		if _G.SetChatWindowLocked then _G.SetChatWindowLocked(frameID, info[8]) end
		if _G.SetChatWindowDocked then _G.SetChatWindowDocked(frameID, info[9]) end
		if _G.SetChatWindowUninteractable then _G.SetChatWindowUninteractable(frameID, info[10]) end
	end

	if type(db.chatParent) == "string" and _G[db.chatParent] then
		chatFrame:SetParent(_G[db.chatParent])
	end

	if _G.XCHT_DB then
		chatFrame:SetFading(_G.XCHT_DB.enableChatTextFade and true or false)
		if _G.XCHT_DB.enableChatTextFade then
			chatFrame:SetTimeVisible(db.fadingDuration or 120)
		end
	end
end

-- ============================================================================
-- CHANNEL COLORS
-- ============================================================================

local function saveChannelColors()
	if not canSave() or not _G.GetChannelList or not _G.GetMessageTypeColor then return end

	local colors = {}
	local channelData = { _G.GetChannelList() }

	for i = 1, #channelData, 3 do
		local channelNum = channelData[i]
		local channelName = channelData[i + 1]
		local tag = "CHANNEL"..tostring(channelNum)

		if _G.ChatTypeInfo and _G.ChatTypeInfo[tag] then
			local colorR, colorG, colorB = _G.GetMessageTypeColor(tag)
			if colorR and colorG and colorB then
				colors[#colors + 1] = { r = colorR, g = colorG, b = colorB, channelNum = channelNum, channelName = channelName, tag = tag }
			end
		end
	end

	_G.XCHT_DB.channelColors = colors
end

-- ============================================================================
-- DEBUG INFO
-- ============================================================================

local function saveDebugInfo(chatFrame)
	if not chatFrame or not canSave() then return end

	local db = _G.XCHT_DB
	local frameID = chatFrame:GetID()
	if not frameID then return end

	db.debugChannels = nil
	db.debugInfo = db.debugInfo or {}

	if not isStoredFrame(chatFrame) then
		db.debugInfo[frameID] = nil
		return
	end

	local channelList = chatFrame.channelList
	if type(channelList) ~= "table" or #channelList < 1 or not _G.GetChannelList then
		return
	end

	local channelIndexByName = {}
	for i = 1, #channelList do
		channelIndexByName[channelList[i]] = i
	end

	local debugDB = {}
	local channels = { _G.GetChannelList() }
	for i = 1, #channels, 3 do
		local channelNum = channels[i]
		local channelName = channels[i + 1]
		if channelNum and channelName then
			debugDB[channelName] = { channelNum = channelNum, checked = channelIndexByName[channelName] ~= nil }
		end
	end
	db.debugInfo[frameID] = debugDB
end

-- ============================================================================
-- COMPOSITE FUNCTIONS
-- ============================================================================

local function saveChatSettings(f)
	if not f or not canSave() then return end
	saveLayout(f)
	saveSettings(f)
	saveDebugInfo(f)
	saveChannelColors()
end

local function restoreChatSettings(f)
	if not f or isConfigLocked() then return end

	addon._restoringSettings = true
	local ok, err = pcall(function()
		restoreSettings(f)
		restoreLayout(f)
	end)
	addon._restoringSettings = nil

	if not ok and addon.debugChat then
		addon.dbg("restoreChatSettings failed: "..tostring(err))
	end
end

local function forEachChatWindow(func)
	for i = 1, addon.GetNumChatWindows() do
		local f = _G["ChatFrame"..i]
		if f then
			func(f, i)
		end
	end
end

local function saveAllChatSettings()
	forEachChatWindow(saveChatSettings)
end

local function restoreAllChatSettings()
	forEachChatWindow(restoreChatSettings)
end

-- Runs once at login. Data stored by an older version is replaced with the current
-- windows instead of being restored, so nothing stale is put back.
local function initChatSettings()
	local db = _G.XCHT_DB
	if not db then return end

	addon.addonLoaded = true

	if db.layoutVer ~= LAYOUT_VERSION then
		db.frames = nil
		db.channelColors = nil
		db.layoutVer = LAYOUT_VERSION
		saveAllChatSettings()
		return
	end

	restoreAllChatSettings()
end

local function doSaveCurrentChatFrame()
	if _G.FCF_GetCurrentChatFrame then
		local chatFrame = _G.FCF_GetCurrentChatFrame()
		if chatFrame then
			saveChatSettings(chatFrame)
		end
	end
end

-- ============================================================================
-- AUTO-SAVE HOOKS
-- ============================================================================

local function hookupAutoSave()
	if addon._autoSaveHooked then return end
	addon._autoSaveHooked = true

	local currentFrameFuncs = {
		"ToggleChatMessageGroup", "ToggleMessageSource", "ToggleMessageDest",
		"ToggleMessageTypeGroup", "ToggleMessageType", "ToggleChatColorNamesByClassGroup",
		"FCF_ToggleLock", "FCF_ToggleLockOnDockedFrame", "FCF_ToggleUninteractable",
	}
	for _, funcName in ipairs(currentFrameFuncs) do
		if _G[funcName] then
			hooksecurefunc(funcName, doSaveCurrentChatFrame)
		end
	end

	local frameFuncs = {
		"FCF_SavePositionAndDimensions",
		"FCF_RestorePositionAndDimensions",
		"FCF_Close",
		"FCF_DockFrame",
		"FCF_StopDragging",
	}
	for _, funcName in ipairs(frameFuncs) do
		if _G[funcName] then
			hooksecurefunc(funcName, saveChatSettings)
		end
	end

	if _G.FCF_Tab_OnClick then
		hooksecurefunc("FCF_Tab_OnClick", function(tab)
			local chatFrame = tab and tab.GetID and _G["ChatFrame"..tab:GetID()]
			if chatFrame then
				saveChatSettings(chatFrame)
			end
		end)
	end

	if _G.ChatConfigFrame and _G.ChatConfigFrame.HookScript then
		_G.ChatConfigFrame:HookScript("OnHide", saveAllChatSettings)
	end
end

-- ============================================================================
-- EXPORT FUNCTIONS TO ADDON
-- ============================================================================

addon.IsConfigLocked = isConfigLocked
addon.SaveLayout = saveLayout
addon.RestoreLayout = restoreLayout
addon.SaveSettings = saveSettings
addon.RestoreSettings = restoreSettings
addon.SaveChannelColors = saveChannelColors
addon.SaveDebugInfo = saveDebugInfo
addon.saveChatSettings = saveChatSettings
addon.restoreChatSettings = restoreChatSettings
addon.saveAllChatSettings = saveAllChatSettings
addon.restoreAllChatSettings = restoreAllChatSettings
addon.initChatSettings = initChatSettings
addon.doSaveCurrentChatFrame = doSaveCurrentChatFrame
addon.hookupAutoSave = hookupAutoSave
