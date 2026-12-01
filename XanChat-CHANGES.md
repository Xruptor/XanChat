XanChat Cleanup and Bug Fixes

* Fixed chat on clients that still use the global ChatFrame_MessageEventHandler (Wrath/Cata/Titan style clients). The original handler was looked up as hooks._G, which AceHook never sets, so every chat line was swallowed. The handler is now hooked by name.
* Fixed [Common] (or the current language) being shown on every message. The language tag now only shows when it differs from the chat frame's default language, same as the default UI.
* Fixed raid icons ({skull}, {rt8}) and group expressions ({g1}) not being converted in chat. This now also works during boss encounters (chat lockdown), the conversion goes through C_ChatInfo.ReplaceIconAndGroupExpressions which accepts secret values.
* Long runs of spaces are cut to 4 like the default UI (C_StringUtil.RemoveContiguousSpaces, also works on secret text) instead of collapsing every double space.
* Fixed the mobile icon using the wrong event argument (subtitle flag instead of isMobile).
* Fixed messages being added with the wrong access/type IDs (extra "false" argument from very old clients and a misspelled ChatHistory_GetAccessId). Whisper popout windows can now pull the conversation over, and Blizzard's remove/report tools can find xanChat lines again.
* Fixed censored chat lines. The line ID was an undefined global so censoring never kicked in, and revealing a censored line now rebuilds it in the xanChat format.
* Fixed message event filters running twice on Blizzard's output, so filters that add text or icons no longer double them.
* Fixed whisper tabs never flashing when the whisper arrived in a hidden tab.
* Fixed the secret value (lockdown) path dropping lines for docked tabs that are not selected. Routing now uses the same channel checks as the default handler, with the arguments that are never secret (channel name, index, zone ID).
* Lockdown path: channel notices (whose notice type is secret) are skipped instead of printing raw tokens like YOU_CHANGED, emotes/channel join/leave use Blizzard's format strings, pings/ignored/filtered lines are built the same way the default UI does.
* Lockdown path: whispers from a secret sender no longer show in every whisper popout window, GM whispers are skipped, LOOT/SYSTEM style lines no longer get a player name in front, and boss/NPC emotes get their name filled in.
* Restored "says:", "yells:", "whispers:", "To" and the other chat type wording. Player lines are now built from the same CHAT_<TYPE>_GET strings as the default UI (or the short versions when short names are on).
* Restored chat timestamps on player lines when timestamps are turned on in the game options.
* Short channel names now use the zone channel ID first (General, Trade, Services, Local/World Defense, LookingForGroup, Newcomer), so they work in every language. Name patterns are only the fallback.
* Channel names now come straight from the event (channelName/channelBaseName). Custom channels, community channels and localized channel names now show correctly with and without short names.
* Channel links now use the default |Hchannel:channel:N|h format, so right clicking the channel tag opens the channel menu again.
* Fixed community channel player links (wrong link type for non Battle.net communities and nil club/stream IDs).
* LOOT, MONEY, CURRENCY, SKILL, COMBAT_*, monster/boss speech, emotes, notices and pings now use Blizzard's own line (with short channel names applied), the same way the default UI shows them.
* Fixed levels showing in front of player names when Stylized Player Names is turned off.
* Stylized Player Names now gets the level of any sender from GetPlayerInfoByGUID on Retail and Forever (also during lockdown, shown uncolored there). The player list cache is still used on clients that don't return the level.
* Sender name filters from other addons (ChatFrameUtil.ProcessSenderNameFilters) are applied to xanChat's player names, same as the default UI (outside lockdown only).
* Class colors now come from the sender's GUID, so names are colored even if the player is not in the cached player list.
* Restored saving and restoring chat window settings and positions (unlocked chat settings). The flag that allowed saving was lost in the March rewrite, so nothing was saved or restored since then. Data saved by older versions is replaced with the current windows on first login instead of being restored.
* Restored the window settings save of message groups and channels (they were saved as empty tables, and channels are now handled as name/ID pairs).
* Restored Ctrl + mouse wheel (fast scroll) and Alt + mouse wheel (top/bottom) on chat frames.
* Fixed Sticky Channels: settings were never applied at login, clicking a checkbox did nothing, and 0 was treated as on.
* Fixed the outgoing whisper color picker on current clients (uses SetupColorPickerAndShow) and the color now applies right away.
* Fixed option checkboxes that enable/disable each other (simple edit box style, copy button position) pointing at the wrong buttons and receiving the old value.
* Fixed /xanchat debugdump erroring (undefined self) and the debug log never being written.
* Fixed the guild roster being requested again from every GUILD_ROSTER_UPDATE.
* Removed UNIT_PORTRAIT_UPDATE and unfiltered UNIT_NAME_UPDATE roster scans, group units only now.
* Fixed Copy Chat paging: the last page is always a full page, pages no longer overlap, and the page limit keeps the most recent pages in order.
* Edit box history arrows do nothing while chat is in messaging lockdown.
* Protected (secure) slash commands like /cast, /use and /tm are no longer saved to the edit box history, and ones saved by older versions are removed.
* Edit box history now stores the exact line Blizzard records (slash commands included) and skips repeated lines.
* The enter/leave notice option no longer hides English-only "has joined/has left" system messages (party/raid roster lines).
* Temporary whisper windows are set up through hooksecurefunc instead of replacing FCF_OpenTemporaryWindow.
* Edit box history moved off the global HistoryDB name.
* NUM_CHAT_WINDOWS, MAX_WOW_CHAT_CHANNELS and the deprecated ChatFrame_* functions now fall back to Constants/ChatFrameUtil, so nothing breaks when the deprecation fallbacks are not loaded.
* WoW Forever is recognized by its chat frame and treated as retail (social button options, chat window settings, copy button position).
* Debug output is no longer built while debugging is off, and the lockdown/encounter probes only run while chat debugging is on.
* URL links no longer add an extra space in front of the link, and only real "url:" links open the copy popup.
* Lockdown (secret value) handling reviewed line by line: values that can be secret are never compared, tostring'd, indexed or used as table keys, the secret checks now also cover the sender GUID, Battle.net ID and arg5, a message filter returning secret text is handled, and Discord/community info is only read when it is accessible.
* Lockdown lines no longer hand Blizzard a table of secret event arguments (used later by censored line reveal and text to speech).
* Fixed an error during lockdown when a sender's class came back secret while the name did not.
* Lockdown lines no longer touch Blizzard's chat history tables or tab flashing, and a Discord info table that is secret keeps the line on the lockdown path.
* A chat line that Blizzard itself formats as secret is now shown as is instead of being dropped.
* Clicking links in lockdown lines, community channel names, guild roster names and the debug output no longer risk secret value errors.
* Removed dead code and the unused debugNoThrow setting.
