--[[
	URLDetection.lua - URL detection and linking for XanChat
]]

local ADDON_NAME, private = ...
local addon = _G[ADDON_NAME]

addon.private = private or addon.private
addon.L = (private and private.L) or addon.L or {}

-- ============================================================================
-- URL DETECTION AND LINKING
-- ============================================================================

local function buildUrlLink(url)
	return "|cff99FF33|Hurl:"..url.."|h["..url.."]|h|r"
end

-- the trailing space is captured so it can be put back after the link
local URL_PATTERNS = {
	{
		pattern = "(%a+)://(%S+)(%s?)",
		matchfunc = function(scheme, remainder, space)
			return addon.RegisterMatch(buildUrlLink(scheme.."://"..remainder), "FRAME")..space
		end,
		priority = 50,
		type = "FRAME",
	},
	{
		pattern = "www%.([_A-Za-z0-9-]+)%.(%S+)(%s?)",
		matchfunc = function(domain, tail, space)
			return addon.RegisterMatch(buildUrlLink("www."..domain.."."..tail), "FRAME")..space
		end,
		priority = 50,
		type = "FRAME",
	},
	{
		pattern = "([_A-Za-z0-9-%.]+)@([_A-Za-z0-9-]+)(%.+)([_A-Za-z0-9-%.]+)(%s?)",
		matchfunc = function(user, domain, dots, tld, space)
			return addon.RegisterMatch(buildUrlLink(user.."@"..domain..dots..tld), "FRAME")..space
		end,
		priority = 50,
		type = "FRAME",
	},
	{
		pattern = "(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?):(%d%d?%d?%d?%d?)(%s?)",
		matchfunc = function(a, b, c, d, port, space)
			return addon.RegisterMatch(buildUrlLink(a.."."..b.."."..c.."."..d..":"..port), "FRAME")..space
		end,
		priority = 50,
		type = "FRAME",
	},
	{
		pattern = "(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)(%s?)",
		matchfunc = function(a, b, c, d, space)
			return addon.RegisterMatch(buildUrlLink(a.."."..b.."."..c.."."..d), "FRAME")..space
		end,
		priority = 50,
		type = "FRAME",
	},
}

local function registerUrlPatterns()
	if not addon or addon._urlPatternsRegistered then return end

	for _, pattern in ipairs(URL_PATTERNS) do
		addon.RegisterPattern(pattern, "xanChat-URL")
	end
	addon._urlPatternsRegistered = true
end

local function unregisterUrlPatterns()
	if not addon or not addon._urlPatternsRegistered then return end

	addon.UnregisterAllPatterns("xanChat-URL")
	addon._urlPatternsRegistered = false
end

local function installUrlCopyHook()
	if not addon or addon._urlCopyHookInstalled or not _G.ItemRefTooltip or not _G.ItemRefTooltip.SetHyperlink then
		return
	end

	-- Create or get the static popup dialog
	_G.StaticPopupDialogs["XANCHAT_LINKME"] = _G.StaticPopupDialogs["XANCHAT_LINKME"] or {
		text = addon.L and addon.L.URLCopy or "Copy URL",
		button2 = _G.CANCEL,
		hasEditBox = true,
		hasWideEditBox = true,
		timeout = 0,
		exclusive = 1,
		hideOnEscape = 1,
		EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
		whileDead = 1,
		maxLetters = 255,
	}

	addon._origItemRefTooltipSetHyperlink = addon._origItemRefTooltipSetHyperlink or _G.ItemRefTooltip.SetHyperlink
	local originalSetHyperlink = addon._origItemRefTooltipSetHyperlink

	_G.ItemRefTooltip.SetHyperlink = function(self, link, ...)
		-- links clicked in lockdown lines can be secret, those go straight to the original
		if addon.isSafeString(link) and string.sub(link, 1, 4) == "url:" then
			local url = string.sub(link, 5)
			local dialog = _G.StaticPopup_Show("XANCHAT_LINKME")
			if dialog then
				local dialogName = dialog:GetName()
				local editbox = (dialog.GetEditBox and dialog:GetEditBox()) or dialog.editBox or (dialogName and _G[dialogName.."EditBox"])
				if editbox then
					editbox:SetText(url)
					editbox:SetFocus()
					editbox:HighlightText()
					-- older popups have no layout system, put the cancel button under the edit box
					if not dialog.GetButton and dialogName then
						local button = _G[dialogName.."Button2"]
						if button then
							button:ClearAllPoints()
							button:SetPoint("CENTER", editbox, "CENTER", 0, -30)
						end
					end
				end
			end
			return
		end
		return originalSetHyperlink(self, link, ...)
	end

	addon._urlCopyHookInstalled = true
end

local function uninstallUrlCopyHook()
	if not addon or not addon._urlCopyHookInstalled then return end

	if _G.ItemRefTooltip and addon._origItemRefTooltipSetHyperlink then
		_G.ItemRefTooltip.SetHyperlink = addon._origItemRefTooltipSetHyperlink
	end
	addon._urlCopyHookInstalled = false
end

-- ============================================================================
-- EXPORT FUNCTIONS TO ADDON
-- ============================================================================

addon.registerUrlPatterns = registerUrlPatterns
addon.unregisterUrlPatterns = unregisterUrlPatterns
addon.installUrlCopyHook = installUrlCopyHook
addon.uninstallUrlCopyHook = uninstallUrlCopyHook
addon.buildUrlLink = buildUrlLink
