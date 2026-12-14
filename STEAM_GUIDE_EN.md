<!-- 指南網址：https://steamcommunity.com/sharedfiles/filedetails/?id=3817857742 -->
<!-- Steam guide source (English): the full reference for this mod; the Workshop description only summarizes. Format and sync: pz-family-docs/release.md「完整說明：Steam 指南」 -->
<!-- 標題：📖 Cleaner Mod Guide: Features, Settings & FAQ -->
<!-- 摘要：Illustrated guide to the Minidoracat Cleaner mod: right-click deletion, automatic cleanup of ground piles and animal numbers, who dropped or placed what, the cleanup log, the list manager, sandbox options and FAQ. -->
=== 🚀 Quick start
[b]繁體中文版：[/b][url=https://steamcommunity.com/sharedfiles/filedetails/?id=3817857645]清潔隊 MOD 完整說明[/url]

The mod on Steam Workshop:
https://steamcommunity.com/sharedfiles/filedetails/?id=3779823349
[list]
[*] [b]Game version[/b]: Build 42.23.0+, singleplayer and multiplayer.
[*] [b]UI languages[/b]: Traditional/Simplified Chinese, English, Japanese, Korean, Russian, Spanish, Portuguese, Turkish, French, Polish, German (please report any translation issues).
[*] [b]Required mod[/b]: [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3789836701]Minidoracat UI Library[/url] on server and clients, listed before this mod in the server's Mods line.
[/list]
[olist]
[*] [b]Delete[/b]: select items (multi-select works), right-click "Delete"; containers with items inside ask first.
[*] [b]Auto-cleanup[/b]: on by default; warning first, cleanup only if still over at the next check.
[*] [b]Admins[/b]: sandbox settings (new game, hosting, or admin panel), pages "Minidoracat Cleaner - General / Items / Animals / Rewards".
[*] [b]Lists[/b]: right-click the ground, "Cleaner: List Manager...".
[/olist]
=== 🧰 Manual deletion
{{img:01-ctx-delete.jpg}}
[list]
[*] [b]Where[/b]: anything within reach — inventory (nested bags too), cabinets, trunks and other vehicle containers, floor items.
[*] [b]Safehouses[/b]: safehouse loot permissions apply in multiplayer.
[*] [b]Cannot be deleted[/b]: favorites and items equipped, worn or on the hotbar/belt. With only these selected there is no "Delete" option; mixed with other items, you are told how many are skipped.
[*] [b]Limit[/b]: up to 100 items per deletion; select more and you are told how many are left this time.
[/list]
[h3]Confirmation[/h3]
{{img:02-confirm-contains.jpg}}
[list]
[*] [b]When it asks[/b]: ordinary items are deleted right away, with no dialog; if you selected favorites, equipped items, or more than 100 items, a notification at the top right says how many are not deleted this time. Only a container that still holds items, or a capsule loaded with a vehicle or animal, opens the dialog, which lists what is deleted (one line per item name; past 8 lines it says how many more kinds and items).
[*] [b]Does not block play[/b]: the dialog opens next to your mouse and does not darken the screen. With a mouse you can still attack and aim while it is open, so deal with the zombie first and answer it after. If what the dialog lists has changed when you press Delete (for example, you put a capsule into a bag you are deleting), the deletion is checked again: you are asked again if it still needs confirming; if only ordinary items are left, they are deleted right away.
[*] [b]Containers with items[/b]: if a selected container still holds items (parcel, bag, key ring with keys…), its line says how many are deleted with it.
[*] [b]Empty key rings[/b]: can be deleted.
[*] [b]Loaded capsules[/b]: with [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3820790323]Pack & Throw[/url] installed, if the selection (bags included) holds a loaded capsule or Pal Sphere, a second dialog names them after you press Delete. Only pressing Delete in both deletes; Cancel in the second keeps the whole selection. The second dialog also appears when a bag holds too many items to check completely.
[/list]
[h3]Multiplayer and logging[/h3]
[list]
[*] [b]Multiplayer[/b]: server-validated, no admin rights needed; "Allow manual deletion" can turn it off.
[*] [b]Singleplayer[/b]: always on.
[*] [b]Log[/b]: every manual deletion goes to the cleanup log.
[/list]
=== 🧰 Ground pile auto-cleanup
[list]
[*] [b]Scope[/b]: ground items only, counted per item type.
[*] [b]Two limits[/b]: per chunk (8×8 tiles) and per player's scan area; exceeding either triggers it.
[*] [b]Detected on drop[/b]: items are queued for checking as they land; periodic scans are the backstop.
[*] [b]Never auto-cleaned[/b]: favorites, items set down with "Place Item", containers holding items, the protected list.
[/list]
[h3]Warning first[/h3]
{{img:03-warn.jpg}}
[list]
[*] [b]Warning[/b]: red overhead text, chat message and sound for nearby players.
[*] [b]Cleanup[/b]: only if still over at the next scan.
[*] [b]Done[/b]: a green notice and an inventory panel refresh.
[/list]
{{img:04-cleaned.jpg}}
[h3]Newest pile first[/h3]
[list]
[*] Removed pile by pile (per tile), newest drop first.
[*] Items that were already there stay.
[/list]
[h3]Junk vs. scenery[/h3]
[list]
[*] [b]Player drops[/b]: items players dropped this playthrough use the normal limits.
[*] [b]Natural and old items[/b]: natural branches, logs and grass, and anything lying there before the mod was installed, have no dropper record and use separate high-tolerance limits.
[*] [b]Counted separately[/b]: 100 natural logs + 150 dumped = only excess among the 150 is cleaned.
[/list]
=== 🧰 Animal population control
Runaway rats, rabbits and chickens are a known B42 performance killer; this is what it is for.
[h3]Three limits[/h3]
[table]
[tr][th]Limit[/th][th]Counts[/th][/tr]
[tr][td]Near players[/td][td]Per group within each player's scan radius[/td][/tr]
[tr][td]Server-wide[/td][td]All loaded free-roaming animals, even far from players[/td][/tr]
[tr][td]Per farm[/td][td]One set of connected animal zones[/td][/tr]
[/table]
[list]
[*] [b]Per-species overrides[/b]: for every cap, e.g. rat=20,chicken=80.
[*] [b]Which animals[/b]: default rats, mice, rabbits, chickens; "Cleanable animal groups" accepts * or all for every animal, including other mods'.
[/list]
[h3]Warnings and removal[/h3]
[list]
[*] [b]Near-player cap[/b]: warns that player first and removes if still over next check, wild animals and babies first.
[*] [b]Server-wide cap[/b]: no warning, log only.
[*] [b]Batches[/b]: max 3 removals per game tick, so big cleanups run in batches; the notice shows how many remain nearby.
[/list]
[h3]Farm-safe[/h3]
[list]
[*] [b]Not free-roaming[/b]: animals in or next to an animal zone, or belonging to a hutch.
[*] [b]Farms off by default[/b]: farm caps default to 0.
[*] [b]Farm removal[/b]: skips animals inside hutches and takes geriatric animals first, then babies.
[*] [b]Protected[/b]: named, on a hook, leashed, held or in a vehicle — never counted or touched.
[/list]
[h3]Gentle mode[/h3]
[list]
[*] [b]How[/b]: set only the breeding cap, leave farm removal at 0.
[*] [b]Result[/b]: farms stop growing, nothing dies.
[*] [b]Over the cap[/b]: the newest pregnancies end and newest fertilised eggs become ordinary eggs; those closest to birth stay.
[*] [b]Geriatric animals don't count[/b]: they can't breed and will soon die of old age; leaving them out lets the farm raise young to replace them, so it may briefly hold a few extra old animals.
[/list]
=== 🧰 Who dropped it, who placed it
{{img:05-tooltip.jpg}}
[h3]Item tooltip[/h3]
[list]
[*] [b]What it shows[/b]: the last dropper and the last player who moved it between containers.
[*] [b]Time[/b]: your local time, to the hour (marked ~).
[*] [b]Not recorded[/b]: moves within your own bags.
[/list]
[h3]Placement record (multiplayer)[/h3]
[list]
[*] [b]How[/b]: right-click furniture or a built object, "Who placed this", and the placer and time appear over your head.
[*] [b]Traffic[/b]: kept on the server, sent only on request.
[/list]
=== 💰 Cleanup rewards (multiplayer, needs Economy)
[list]
[*] [b]What[/b]: on servers running [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3801482125]Minidoracat Economy[/url], players earn Survivor Coins for deleting junk on the floor with right-click "Delete". Off by default.
[*] [b]Turning it on[/b]: enable "Pay cleanup rewards" in sandbox settings, then give the "Minidoracat Cleaner" source a daily budget in the Economy admin panel (new sources start at 0, which pays nothing).
[*] [b]What counts[/b]: floor items the server has seen on the same tile for 30 minutes (adjustable). Favorites, placed objects, protected items, containers with items inside and items inside containers don't count; auto-cleanup and singleplayer never pay.
[*] [b]Timer resets[/b]: moving an item to another tile restarts its timer, and so does a server restart.
[*] [b]Amounts[/b]: by default 1 coin per item, up to 30 per player per day, resetting with Economy's daily reward; you can still delete after the cap.
[*] [b]What you see[/b]: hover "Delete" to see the rules, what's left today and how many selected floor items count now; counting items get a green outline. After deleting, a notice says what you earned, or why not.
[*] [b]Admin warnings[/b]: admins get a warning on join if Economy disabled this source, its daily budget is 0, Survivor Coins are off, or the server clock was changed so reward days don't line up.
[/list]
=== 🧰 Cleanup log
[list]
[*] [b]File[/b]: <start time>_MinidoracatCleanerFor42.txt in Zomboid\Logs.
[*] [b]Singleplayer[/b]: %USERPROFILE%\Zomboid\Logs\
[*] [b]Multiplayer[/b]: on the server (default ~/Zomboid/Logs/, or under -cachedir).
[*] [b]Each line[/b]: time, player, coordinates, details.
[/list]
[h3]Events[/h3]
[table]
[tr][th]Event[/th][th]What[/th][/tr]
[tr][td]warn[/td][td]Warning[/td][/tr]
[tr][td]auto_clean[/td][td]Item cleanup, with droppers[/td][/tr]
[tr][td]animal_clean[/td][td]Animal cleanup[/td][/tr]
[tr][td]manual_delete[/td][td]Manual deletion[/td][/tr]
[tr][td]moveable[/td][td]Servers: furniture pickup, place, scrap, repair, rotate[/td][/tr]
[tr][td]build[/td][td]Servers: build[/td][/tr]
[tr][td]sandbox_text[/td][td]Servers, at startup: a sandbox list entry is damaged or matches nothing[/td][/tr]
[tr][td]reward[/td][td]Servers: cleanup reward results[/td][/tr]
[tr][td]reward_error[/td][td]Servers: cleanup rewards paused or failed (once per place per boot)[/td][/tr]
[/table]
=== 🧰 List manager
{{img:06-picker-items.jpg}}
[list]
[*] [b]Open[/b]: "Cleaner: List Manager..." on the ground menu.
[*] [b]Who[/b]: always available in singleplayer. In multiplayer, sandbox permission lets you open the manager and apply changes. Moderators without that permission can still copy the list for an admin. Regular players do not see this menu.
[*] [b]Seven lists[/b]: switch on the left — protected, high tolerance, animal groups, three removal-cap overrides, breeding-cap override.
[/list]
[h3]Using it[/h3]
{{img:07-picker-override.jpg}}
[list]
[*] [b]Search[/b]: by name or item ID, tick and add in bulk; override lists take a value.
[*] [b]Bulk edit[/b]: bulk-edit values or remove entries in the current list.
[*] [b]Hand-written keywords[/b]: kept as they are.
[*] [b]Apply[/b]: for example, if your protected item list contains Base.Log, add Base.Nails and click "Apply to sandbox". This takes effect immediately in singleplayer.
[*] [b]Multiplayer sync[/b]: "List submitted" does not confirm a save. Wait for the previous change to sync before applying another. If it stalls, copy your draft before reconnecting. If the list has changed, copy your draft, reopen the list and compare before reapplying your edits. Avoid simultaneous edits: the game sends the entire sandbox configuration.
[*] [b]1/2/5-minute days on a dedicated server[/b]: game clients cannot represent these day lengths (DayLength 28–30 in the settings file), so applying from the list manager or the game's admin panel also changes the day length. Copy the list instead, stop the server, back up and edit the settings file directly.
[*] [b]If saving fails[/b]: an identical list is not sent again. Back up the settings, fix the write problem, then check and save the sandbox options in the game's admin panel. Verify the file below.
[*] [b]Server owners[/b]: after the next server restart, reconnect and check that Base.Log and Base.Nails are still listed. On a dedicated server, check ProtectList under MinidoracatCleanerFor42 in Server/YourServerName_SandboxVars.lua inside the server data folder. Stop the server and back up the file before editing it. Do not move it to Lua or mod_storage.
[/list]
=== ⚙️ Sandbox options and defaults
Defaults: normal play almost never triggers it, malicious dumping is stopped at once. 28 options, each explained in game.
[h3]General[/h3]
[table]
[tr][th]Option[/th][th]Default[/th][th]Notes[/th][/tr]
[tr][td]Allow manual deletion[/td][td]On[/td][td]Regular players can delete in multiplayer[/td][/tr]
[tr][td]Track who dropped and handled items[/td][td]On[/td][td]Off = no tracking[/td][/tr]
[tr][td]Show animal spawn debug menu[/td][td]Off[/td][td]Adds "Batch Spawn Animals", a cheat tool for testing limits[/td][/tr]
[/table]
[h3]Items[/h3]
[table]
[tr][th]Option[/th][th]Default[/th][th]Notes[/th][/tr]
[tr][td]Enable item cleanup[/td][td]On[/td][td]Master switch; off = no scanning[/td][/tr]
[tr][td]Per-Chunk Floor Item Limit (Normal)[/td][td]100[/td][td]Player drops only; 0 disables[/td][/tr]
[tr][td]Scan Area Floor Item Limit (Normal)[/td][td]400[/td][td]Same, per scan area[/td][/tr]
[tr][td]Per-Chunk Limit (High Tolerance)[/td][td]300[/td][td]0 = never clean[/td][/tr]
[tr][td]Scan Area Limit (High Tolerance)[/td][td]2000[/td][td]Same[/td][/tr]
[tr][td]High Tolerance Item List[/td][td]Empty[/td][td]Always use high-tolerance limits[/td][/tr]
[tr][td]Protected item list[/td][td]Empty[/td][td]Never auto-cleaned[/td][/tr]
[tr][td]Item scan radius[/td][td]80 (16–128)[/td][td]Squares around each player[/td][/tr]
[tr][td]Item scan interval[/td][td]60 s (10–3600)[/td][td]Real seconds; also the warning→cleanup gap[/td][/tr]
[/table]
Lists take item IDs (Base.Log) or English names, separated by commas or semicolons; part of a name is enough, but 1-2 letter entries must match a whole word (e.g. TV). Translated names work in singleplayer only (see Known limitations).
[h3]Animals[/h3]
[table]
[tr][th]Option[/th][th]Default[/th][th]Notes[/th][/tr]
[tr][td]Enable animal cleanup[/td][td]On[/td][td]Master switch[/td][/tr]
[tr][td]Cleanable animal groups (allowlist)[/td][td]Empty = rats, mice, rabbits, chickens[/td][td]Caps apply only to these; * or all = every animal[/td][/tr]
[tr][td]Removal cap: unranched (near players)[/td][td]50[/td][td]Has an override[/td][/tr]
[tr][td]Removal cap: unranched (server-wide)[/td][td]0[/td][td]Has an override[/td][/tr]
[tr][td]Removal cap: ranched (per farm)[/td][td]0[/td][td]Has an override[/td][/tr]
[tr][td]Breeding cap: ranched (per farm)[/td][td]0[/td][td]Has an override; cancels pregnancies and fertilised eggs, never kills; geriatric animals don't count[/td][/tr]
[tr][td]Animal scan radius[/td][td]64 (16–128)[/td][td]Only affects the near-player cap[/td][/tr]
[tr][td]Animal scan interval[/td][td]10 s (5–600)[/td][td]Free-roaming checks, confirmations, farm removal; breeding runs on game time, a few checks per game hour[/td][/tr]
[/table]
[list]
[*] [b]Cap 0[/b]: off.
[*] [b]Override format[/b]: like rat=20,rabbit=40, using group keys or English names.
[*] [b]Override 0[/b]: that group is exempt, [b]not "zero allowed"[/b].
[/list]
[h3]Cleanup rewards (multiplayer)[/h3]
[table]
[tr][th]Option[/th][th]Default[/th][th]Notes[/th][/tr]
[tr][td]Pay cleanup rewards[/td][td]Off[/td][td]Needs Minidoracat Economy; multiplayer only[/td][/tr]
[tr][td]Coins per item[/td][td]1 (0–1000)[/td][td]0 = pay nothing[/td][/tr]
[tr][td]Daily cap per player (coins)[/td][td]30 (0–100000)[/td][td]Resets with Economy's daily reward; 0 = no rewards[/td][/tr]
[tr][td]Minimum time on the floor (real minutes)[/td][td]30 (0–1440)[/td][td]Same tile; keep it well below the restart interval; 0 = no check[/td][/tr]
[/table]
=== ⚠️ Known limitations
[list]
[*] [b]Placement records[/b]:
[list]
[*] Within 8 tiles only
[*] None for objects placed before the feature
[*] Gone once removed or burned
[*] Multi-tile furniture (sofas) records only the placed tile
[/list]
[*] [b]Workstations[/b]: items put into a workstation (e.g. drying rack) lose their last-mover record.
[*] [b]Huge containers[/b]: with 20,000+ items in one container, a deletion may need a second press.
[*] [b]List manager entry[/b]: always shows in singleplayer; no option to hide it yet.
[*] [b]Cleanup reward timers[/b]: kept in server memory only, so they restart after a server restart; junk deleted right after a restart pays nothing.
[*] [b]Multiplayer lists must be in English[/b]: every server restart damages non-English text (Chinese, accented letters, etc.) in sandbox text options, and the original is lost; this is a game limitation. Use item IDs, animal group keys or English names. Damaged entries or entries matching nothing are logged at startup, and admins with sandbox permission get a chat warning when they join.
[/list]
=== ❓ FAQ
[h3]Deleted junk but got no coins?[/h3]
[list]
[*] Check the notice after deleting: not on the floor long enough, daily cap reached, the server hasn't enabled it, or the admin hasn't set a budget in the Economy admin panel.
[*] Items must lie on the floor first; deleting straight from a bag or container doesn't count.
[/list]
[h3]Can I turn off the debug features?[/h3]
[list]
[*] "Batch Spawn Animals" is hidden by default and separate from list management. In multiplayer, some admins may not see it even with "Show animal spawn debug menu" on. Use -debug in an isolated test game to show it. The server still requires AnimalCheats permission.
[/list]
[h3]Does scanning hurt performance?[/h3]
[list]
[*] Multiplayer scanning runs only on the server (in singleplayer your game is the server).
[*] Work per tick is capped.
[*] To lower it:
[list]
[*] Raise "Item scan interval" (300 s = every 5 minutes)
[*] Lower "Item scan radius"
[*] Raise "Animal scan interval" (matters with many animals)
[*] Turn off a category's master switch
[/list]
[/list]
[h3]Only right-click delete, no auto-cleanup?[/h3]
[list]
[*] Turn off "Enable item cleanup" and "Enable animal cleanup".
[/list]
[h3]Players don't see "Delete"?[/h3]
[list]
[*] In multiplayer check "Allow manual deletion".
[*] Favorites and equipped/worn items never show it.
[/list]
[h3]Want some items always cleaned (e.g. pinecones from chopping trees)?[/h3]
[list]
[*] This mod has no "always remove" list; it only removes the excess over a limit. Tree-chopping drops count as natural items and use the high-tolerance limits.
[*] For always-remove, use the vanilla "World Item Removal List" on the sandbox World page:
[list]
[*] Enter item IDs, e.g. Base.Pinecone
[*] "Hours for Removal List" sets how many in-game hours they stay after landing (default 24)
[*] Removal only happens when that part of the map loads again; nothing is removed while players stay nearby
[*] Safehouses aren't exempt: listed items left with "Drop" in a base are removed too; ones set down with "Place Item" are not
[/list]
[*] Both can be used together: the vanilla list for junk nobody wants, this mod for piles that grow too large.
[/list]
[h3]Why were my chickens removed?[/h3]
[list]
[*] Outside an animal zone they are free-roaming and use the near-player cap.
[*] Name them, keep them in a zone, or set chicken=0 in the override.
[/list]
[h3]Why does my farm have more animals than the breeding cap?[/h3]
[list]
[*] Geriatric animals don't count toward it: they can't breed and will soon die of old age, and counting them would leave a full farm with no young to replace them until it dies out.
[*] For a hard ceiling, also set the farm removal cap; it removes geriatric animals first.
[/list]
=== 💬 Reporting
[list]
[*] [b][url=https://github.com/Minidoracat/MinidoracatCleanerFor42/issues]GitHub Issues[/url][/b]: please include
[list]
[*] Singleplayer or multiplayer
[*] Full mod list
[*] Sandbox screenshots
[*] console.txt (plus server logs for multiplayer)
[/list]
[*] [b][url=https://discord.gg/Gur2V67]Discord community[/url][/b]
[/list]
