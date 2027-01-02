local ADDON_NAME, private = ...

local L = private:NewLocale("zhCN")
if not L then return end

L.WhoPlayer = "是玩家？"
L.GuildInvite = "公会邀请"
L.CopyName = "复制名字"
L.URLCopy = "复制 URL"
L.ApplyChanges = "xanChat: 必需重新加载界面才能更改！"
L.Yes = "是"
L.No = "否"
L.Page = "页"
L.CopyChat = "复制聊天"
L.Done = "完成"
L.CopyChatError = "在复制聊天时出现错误。"
L.AdditionalSettings = "附加设置"
L.ChangeOutgoingWhisperColor = "改变发出密语颜色"
L.EnableOutWhisperColor = "启用自定义发出密语颜色"
L.DisableChatEnterLeaveNotice = "禁用聊天频道 (|cFF99CC33进入/离开/更改|r) 通知。"

L.ProtectedChannel = "¡¡频道受暴雪保护，禁止插件修改。¡¡"
L.ProtectedSecretValue = "¡¡聊天消息包含<秘密值>。暴雪禁止访问。¡¡"

L.ChatFeaturesDisabledInstance = "xanChat：由于暴雪限制，在副本中可能会禁用部分功能。"
L.ChatFeaturesDisabledLockdown = "xanChat：由于暴雪战斗限制，部分聊天功能可能会被禁用。"
L.ChatFeaturesEnabled = "xanChat: 聊天功能已重新启用。"
L.ChatSettingsLockedRestricted = "xanChat: 在战斗/副本限制期间设置已锁定。"

--Channel Config (Only change the actual english word, leave the characters.  It's case sensitive!)
--trailing dash is to check for things like [WorldDefense - Alterac Mountains] so it will remove location
L.ChannelGeneral = "(%[%d+%. )综合.-%]"
L.ChannelTrade = "(%[%d+%. )交易.-%]"
L.ChannelWorldDefense = "(%[%d+%. )世界防务.-%]"
L.ChannelLocalDefense = "(%[%d+%. )本地防务.-%]"
L.ChannelLookingForGroup = "(%[%d+%. )寻求组队.-%]"
L.ChannelGuildRecruitment = "(%[%d+%. )公会招募.-%]"
L.ChannelNewComerChat = "(%[%d+%. )新人聊天.-%]"
L.ChannelTradeServices  = "(%[%d+%. )交易 %([^()]*%).-%]"

-- Chinese (Simplified) channel name patterns for SHORT flexible matching
L.ChannelPatternShortGeneral = "综合"
L.ChannelPatternShortTrade = "交易"
L.ChannelPatternShortWorldDefense = "世界防务"
L.ChannelPatternShortLocalDefense = "本地防务"
L.ChannelPatternShortLookingForGroup = "寻求组队"
L.ChannelPatternShortGuildRecruitment = "公会招募"
L.ChannelPatternShortNewcomerChat = "新人聊天"

L.ShortGeneral = "综"
L.ShortTrade = "交"
L.ShortWorldDefense = "世防"
L.ShortLocalDefense = "本防"
L.ShortLookingForGroup = "组队"
L.ShortGuildRecruitment = "招募"
L.ShortNewComerChat = "新"
L.ShortTradeServices = "交服"

-- Channel name patterns for flexible matching
L.ChannelNameGeneral = "[综]合"
L.ChannelNameTrade = "[交]易"
L.ChannelNameWorldDefense = "[世]界防务"
L.ChannelNameLocalDefense = "[本]地防务"
L.ChannelNameLookingForGroup = "[寻]求组队"
L.ChannelNameGuildRecruitment = "[公]会招募"
L.ChannelNameNewcomerChat = "[新]人聊天"

-- Additional fallback patterns derived from locale channel names
-- These provide multiple match styles: partial, case-insensitive, prefix/suffix tolerant
L.ChannelPatternGeneral = "(%[%d+%. ]*综合[%s%-].-])"
L.ChannelPatternTrade = "(%[%d+%. ]*交易[%s%-].-])"
L.ChannelPatternWorldDefense = "(%[%d+%. ]*世界防务[%s%-].-])"
L.ChannelPatternLocalDefense = "(%[%d+%. ]*本地防务[%s%-].-])"
L.ChannelPatternLookingForGroup = "(%[%d+%. ]*寻求组队[%s%-].-])"
L.ChannelPatternGuildRecruitment = "(%[%d+%. ]*公会招募[%s%-].-])"
L.ChannelPatternNewcomerChat = "(%[%d+%. ]*新人聊天[%s%-].-])"

--short channel globals
--Example: "|Hchannel:  Channel Type   |h  [short channel name]   |h %s: " 
--Example Yell: "|Hchannel:  Yell  |h  [Y]  |h %s: "   Channel Type = Yell, short name = Y
L.CHAT_WHISPER_GET 				= "[W] %s: "
L.CHAT_WHISPER_INFORM_GET 		= "[W2] %s: "
L.CHAT_YELL_GET 				= "|Hchannel:yell|h[Y]|h %s: " 
L.CHAT_SAY_GET 					= "|Hchannel:say|h[S]|h %s: "
L.CHAT_BATTLEGROUND_GET			= "|Hchannel:battleground|h[BG]|h %s: "
L.CHAT_BATTLEGROUND_LEADER_GET 	= [[|Hchannel:battleground|h[BG|TInterface\GroupFrame\UI-Group-LeaderIcon:0|t]|h %s: ]]
L.CHAT_GUILD_GET   				= "|Hchannel:guild|h[G]|h %s: "
L.CHAT_OFFICER_GET 				= "|Hchannel:officer|h[O]|h %s: "
L.CHAT_PARTY_GET        			= "|Hchannel:party|h[P]|h %s: "
L.CHAT_PARTY_LEADER_GET 			= [[|Hchannel:party|h[P|TInterface\GroupFrame\UI-Group-LeaderIcon:0|t]|h %s: ]]
L.CHAT_PARTY_GUIDE_GET  			= [[|Hchannel:party|h[PG|TInterface\GroupFrame\UI-Group-LeaderIcon:0|t]|h %s: ]]
L.CHAT_RAID_GET         			= "|Hchannel:raid|h[R]|h %s: "
L.CHAT_RAID_LEADER_GET  			= [[|Hchannel:raid|h[R|TInterface\GroupFrame\UI-Group-LeaderIcon:0|t]|h %s: ]]
L.CHAT_RAID_WARNING_GET 			= [[|Hchannel:raidwarning|h[RW|TInterface\GroupFrame\UI-GROUP-MAINASSISTICON:0|t]|h %s: ]]
L.CHAT_BN_WHISPER_GET 				= "[BW] %s: "
L.CHAT_BN_WHISPER_INFORM_GET 		= "[BW2] %s: "
L.CHAT_INSTANCE_CHAT_GET 			= "|Hchannel:instance|h[战]|h %s: "
L.CHAT_INSTANCE_CHAT_LEADER_GET 	= "|Hchannel:instance|h[蟀]|h %s: "

L.EditFilterListHeader = "编辑过滤器列表"
L.EditFilterListInfo = "选中的事件将在聊天中样式化。"
L.EditStickyChannelsListHeader = "编辑频道列表"

L.SocialOn = "xanChat: 社交按钮现在是 [|cFF99CC33开|r]"
L.SocialOff = "xanChat: 社交按钮现在是 [|cFF99CC33关|r]"
L.SocialInfo = "隐藏社交按钮。"

L.ScrollOn = "xanChat: 滚动条现在是 [|cFF99CC33开|r]"
L.ScrollOff = "xanChat: 滚动条现在是 [|cFF99CC33关|r]"
L.ScrollInfo = "隐藏聊天滚动条。"

L.HideScrollBarsOn = "xanChat: 隐藏左侧和右侧栏按钮 [|cFF99CC33开|r]"
L.HideScrollBarsOff = "xanChat: 隐藏左侧和右侧栏按钮 [|cFF99CC33关|r]"
L.HideScrollBarsInfo = "隐藏聊天栏的左侧和右侧按钮。|cFFDF2B2B（隐藏所有按钮！）|r"

L.ShortNamesOn = "xanChat: 简写频道名 [|cFF99CC33开|r]"
L.ShortNamesOff = "xanChat: 简写频道名 [|cFF99CC33关|r]"
L.ShortNamesInfo = "使用简写频道名"

L.EditBoxBottom = "xanChat: 输入框位于 [|cFF99CC33底部|r]"
L.EditBoxTop = "xanChat: 输入框位于 [|cFF99CC33顶部|r]"
L.EditBoxInfo = "在顶部显示聊天输入框。"

L.TabsOn = "xanChat: 聊天选项 [|cFF99CC33开|r]"
L.TabsOff = "xanChat: 聊天选项 [|cFF99CC33关|r]"
L.TabsInfo = "隐藏聊天选项。"

L.ShadowOn = "xanChat: 字体阴影 [|cFF99CC33开|r]"
L.ShadowOff = "xanChat: 字体阴影 [|cFF99CC33关|r]"
L.ShadowInfo = "给聊天字体添加阴影。 |cFFDF2B2B（包含轮廓选项。）|r"

L.OutlineOn = "xanChat: 字体轮廓 [|cFF99CC33开|r]"
L.OutlineOff = "xanChat: 字体轮廓 [|cFF99CC33关|r]"
L.OutlineInfo = "为聊天字体添加轮廓。"

L.EditBoxBorderOn = "xanChat: 输入框边框 [|cFF99CC33开|r]"
L.EditBoxBorderOff = "xanChat: 输入框边框 [|cFF99CC33关|r]"
L.EditBoxBorderInfo = "隐藏输入框边框。"

L.SimpleEditBoxOn = "xanChat: 简化输入框 [|cFF99CC33开|r]"
L.SimpleEditBoxOff = "xanChat: 简化输入框 [|cFF99CC33关|r]"
L.SimpleEditBoxInfo = "显示提示边框的简化输入框。"

L.SEBDesignOn = "xanChat: 简化输入框交替框样式 [|cFF99CC33开|r]"
L.SEBDesignOff = "xanChat: 简化输入框交替框样式 [|cFF99CC33关|r]"
L.SEBDesignInfo = "启用简化输入框交替框样式"

L.CopyPasteOn = "xanChat:  复制和粘贴按钮 [|cFF99CC33开|r]"
L.CopyPasteOff = "xanChat: 复制和粘贴按钮 [|cFF99CC33关|r]"
L.CopyPasteInfo = "在聊天窗口中显示复制和粘贴按钮。"

L.CopyPasteLeftOn = "xanChat: 复制和粘贴按钮在左的位置 [|cFF99CC33开|r]"
L.CopyPasteLeftOff = "xanChat: 复制和粘贴按钮在左的位置 [|cFF99CC33关|r]"
L.CopyPasteLeftInfo = "在聊天框左侧显示复制和粘贴按钮。"

L.PlayerChatStyleOn = "xanChat: 玩家名字风格 [等级+颜色] [|cFF99CC33开|r]"
L.PlayerChatStyleOff = "xanChat: 玩家名字风格 [等级+颜色] [|cFF99CC33关|r]"
L.PlayerChatStyleInfo = "在聊天中风格显示玩家名称和等级 |cFF99CC33（需要编辑过滤器）|r"

L.ChatTextFadeOn = "xanChat: 聊天字体渐变 [|cFF99CC33开|r]"
L.ChatTextFadeOff = "xanChat: 聊天字体渐变 [|cFF99CC33关|r]"
L.ChatTextFadeInfo = "启用聊天字体渐变。"

L.ChatFrameFadeOn = "xanChat: 禁用聊天框渐变 [|cFF99CC33开|r]"
L.ChatFrameFadeOff = "xanChat: 禁用聊天框渐变 [|cFF99CC33关|r]"
L.ChatFrameFadeInfo = "禁用聊天框渐变。"

L.LockChatSettingsOn = "xanChat: 聊天设置锁定 [|cFF99CC33开|r]"
L.LockChatSettingsOff = "xanChat: 聊天设置锁定 [|cFF99CC33关|r]"
L.LockChatSettingsInfo = "锁定聊天设置和位置，禁止修改。"
L.LockChatSettingsAlert = "聊天设置 [|cFFFF6347锁定|r]."

L.ChatAlphaSet = "xanChat: 聊天透明度设置为 [|cFF20ff20%s|r]"
L.ChatAlphaSetInvalid = "xanChat: 透明度设置无效，数值不允许大于 2"
L.ChatAlphaInfo = "设置聊天透明度等级 (0-100)"
L.ChatAlphaText = "聊天透明度"

L.AdjustedEditboxOn = "xanChat: 间距调整 [|cFF99CC33开|r]"
L.AdjustedEditboxOff = "xanChat: 间距调整 [|cFF99CC33关|r]"
L.AdjustedEditboxInfo = "启用聊天框和输入框的间距。"

L.VoiceOn = "xanChat: 聊天频道/语音按钮现在是 [|cFF99CC33开|r]"
L.VoiceOff = "xanChat: 聊天频道/语音按钮现在是 [|cFF99CC33关|r]"
L.VoiceInfo = "隐藏聊天频道/语音按钮。"

L.ChatMenuButtonOn = "xanChat: 聊天菜单 [|cFF99CC33开|r]"
L.ChatMenuButtonOff = "xanChat: 聊天菜单 [|cFF99CC33关|r]"
L.ChatMenuButtonInfo = "隐藏聊天菜单。"

L.MoveSocialButtonOn = "xanChat: 社交和提示框移动到底部。 [|cFF99CC33开|r]"
L.MoveSocialButtonOff = "xanChat: 社交和提示框移动到底部。 [|cFF99CC33关|r]"
L.MoveSocialButtonInfo = "将社交和提示框移动到底部。"

L.PageLimitText = "复制聊天中显示的最近聊天页面。 |cFF99CC33（0 是无限制）|r"
L.KeepUnsentChatText = "点击聊天输入框外时保留未发送的文字。|cFF99CC33（按 Esc 或发送后清除）|r"
L.MoveSocialDragInfo = "移动社交按钮：按住 |cFF99CC33Shift|r 并拖动到任意位置。"
L.MoveSocialDragOn = "xanChat：Shift + 拖动移动社交按钮 [|cFF99CC33开启|r]"
L.MoveSocialDragOff = "xanChat：Shift + 拖动移动社交按钮 [|cFF99CC33关闭|r]"
L.ResetSocialButton = "重置社交按钮位置"
L.SocialButtonMoved = "xanChat：社交按钮已移动。在 xanChat 设置中点击“重置社交按钮位置”即可恢复。"
L.SocialButtonReset = "xanChat：社交按钮已回到默认位置。"
L.SocialButtonDragHint = "xanChat：拖动时按住 |cFF99CC33Shift|r 即可移动社交按钮。"
