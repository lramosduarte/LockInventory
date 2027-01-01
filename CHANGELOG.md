# Changelog

## v0.10.0 (2027-01-01)
- **Sorting now returns pinned items to their slots:** every sort first sends misplaced pinned items back, then sorts the rest. The **Fix Pins** buttons in the bag and bank windows are gone, with the entry in the padlock menu. `/li fixpins` still works.
- **New bank sort:** the bank's clean-up button now runs the addon's sort, which keeps bank pins in place and follows bank tab filters. Also in `/li sort bank`. On the Warband bank, the button is still the game's own.
- **Sorting gathers matching items:** with the bank open, sorting the bank first deposits the items you have in both places, and sorting the bags takes them out of the bank. Pinned items stay on their side, and the Reagent Bag takes no part.
- **Fixed the Keyring being treated as the main bank:** on WoW: Forever, sorting the bank or moving items to it could send them to Keyring slots, and the game answered "That item doesn't go in that container." Profession and reagent bags placed in bank slots are now recognized too, and a sort no longer repeats a move the game refused.
- **Removed the colored squares** drawn over locked, pinned, equipment set and Auto-Sell items. The icons already show the state.
- **One sell button at vendors:** the **Sell** button and the gold preview at the top of the vendor window are gone. The game's sell junk button now sells greys and the Auto-Sell list, with the count on the button and the total in its tooltip. It sells without the game's confirmation. Right-click opens `/li`.

## v0.9.0 (2026-12-31)
- Same code as v0.8.0.

## v0.8.0 (2026-12-28)
- **Pin and Lock are now fully separate:** a pin keeps an item in its slot, a lock keeps it from being sold, destroyed or disenchanted. An item can have either, or both.
  - **Bag sort:** only pinned slots stay in place. Locked items, quest items and equipment sets are sorted like the rest and stay protected from sale. The **Keep locked items in place when sorting bags** setting is gone: pin the items you want to keep in place.
  - **Selling while a sort runs:** the vendor overlay follows protected items to their new slots, and equipment set pieces stay protected while they move. Until the sort ends, other copies of a set piece are protected too.
  - **Temporary unlock:** no longer releases pins for sorting, dragging or bank deposits. Unpin an item (or turn off the drag setting) to move it, or to drag it out to destroy it or onto a vendor. Right-click selling and disenchanting work on items that are only pinned.
  - **Icons:** new, larger pushpin icon for pins. It now also shows next to the padlock while a vendor is open or a destructive spell is targeting, and in Baganator, as a separate icon in the bottom-left corner.
  - **Tooltip:** separate lines for sale protection and for the pin.
  - **New Pinned tab** in `/li`, listing every pinned item, locked or not. Dropping an item there pins the stack you dragged.
- **Bag sort ignores the Reagent Bag:** nothing is moved into, out of or inside it. The sort used to send reagents there, and when the game refused an item it retried until it stopped halfway.
- **Fixed items to sell coming first after a sort:** with the game's right-to-left sort option on, the whole order was reversed. The sort now always goes from the first backpack slot to the last bag slot, so items to sell come last.
- **Pins follow equipment swaps:** when you equip a pinned item and the item it replaces lands in the pinned slot, that item takes over the pin, and swapping back returns it. An item with a pin of its own keeps it and goes back to its own slot.
- **Fixed pinned equipment losing its place:** unequipping a pinned item left it in the first free slot, without its pin icon. It now goes back to its pinned slot, swapping places with any item there. In combat, it goes back when the fight ends.

## v0.7.3 (2026-12-28)
- **Restored Native Bag Category Filters (`Core/ApiCompat.lua`, `Core/BagSort.lua`, `Core/Protection.lua`):**
  - Added support for modern `Enum.BagSlotFlags` `Class*` keys (`ClassEquipment`, `ClassConsumables`, `ClassProfessionGoods`, `ClassReagents`, `ClassJunk`, `ClassQuestItems`), `ExpansionCurrent` / `ExpansionLegacy`, and `ExcludeJunkSell`, while retaining fallbacks for `Priority*` and legacy `LE_BAG_FILTER_FLAG_*` constants.
  - Enabled bag filter detection on Backpack (`bagID == 0`) via safe `pcall`, kept `sortSellLast` items in unfiltered bags when space allows (instead of spilling into category bags), and respected `ExcludeJunkSell` when auto-selling grey junk.
- **High-Performance Bag Cleanup (`Core/BagSort.lua`, `Bootstrap.lua`, `UI/BagOverlays.lua`):**
  - Replaced sequential $O(N^2)$ swaps with $O(N)$ **2-involution cycle decomposition** (any permutation cycle resolves in at most 2 parallel waves with exact minimum moves) and **disjoint wave batching** (`_batchSize = 6` moves per tick).
  - Switched from fixed `50ms` polling to **event-driven wakeup** (`ITEM_LOCK_CHANGED` / `BAG_UPDATE_DELAYED` with fallback timer) and direct Phase 2 placement into Reagent/Profession bags so incoming items move once straight into their final slot.
  - Eliminated wasted CPU during sorting: deferred `EquipmentSets` refresh via `MarkDirty()`, per-plan metadata/policy caching, `inFlight`-first pending slot checks, next-frame `BAGS_SORTED` refresh, and sorting guards on Bagnon/BetterBags hooks.
  - Added Test Z covering all `Class*`/`Expansion*`/`ExcludeJunkSell` flags, 2-wave cycle sorting, batching, direct Reagent Bag placement, and event-driven wakeup.

## v0.7.2 (2026-12-27)
- **Independent Position Pin & Item Lock (`Core/Database.lua`):**
  - Pinning a slot (`Ctrl + Shift + Click` / `/li pin`) now **only** pins the item's position (for bag sort, Ghost Pins, drag guard, and Fix Pins) without automatically adding a sell/delete Lock.
  - Unlocking an item (`Alt + Click` / `/li unlock`) no longer deletes its Position Pin — Pin and Lock can now be toggled and combined completely independently.
- **Restored `sortKeepLocked = true` Default (`Core/Database.lua`):**
  - Kept **Keep locked items in place when sorting bags** enabled by default (matching `v0.7.0`), while keeping all `v0.7.1` improvements: Reagent Bag empty-slot routing, Blizzard-aligned sort order, bag flags, reverse cleanup direction, and optional `sortSellLast`.

## v0.7.1 (2026-12-27)
- **Fixed Reagent Bag Routing & Blizzard-Aligned Bag Sort (`Core/BagSort.lua`, `Core/ApiCompat.lua`, `Core/Database.lua`):**
  - **Fixed Empty Reagent Bag Bug:** Crafting reagents (`isCraftingReagent` + `bagType` fallback) are now moved from general bags into empty Reagent Bag slots (`Enum.BagIndex.ReagentBag` or `NUM_TOTAL_EQUIPPED_BAG_SLOTS > NUM_BAG_SLOTS` on WoW: Forever), rather than only merging when a partial stack was already inside. Specific profession bags (Herb, Enchanting, Mining, etc.) still take priority over the Reagent Bag, with overflow going to the Reagent Bag.
  - **Compacts Empty Bag Spaces by Default:** Switched `sortKeepLocked` default to `false` (with a one-time v1→v2 migration) so only **pinned slots** (Position Lock / Ghost Pins) remain fixed while regular protected items compact cleanly into available slots. Re-enable **Keep locked items in place when sorting bags** in Settings if you prefer freezing all protected items.
  - **Optional Sell-Last Sorting:** Added the **Sort grey & Auto-Sell items into the last bag slots** (`sortSellLast`) setting (`false` by default) so items pack contiguously without leaving empty gaps in the middle of your bags, while still sorting greys neatly at the end of the packed block.
  - **Blizzard Sort Order, Bag Flags & Direction:** Updated sort comparator to place Hearthstone and essentials first, group equipment/consumables/reagents by `classID` → `subClassID` → `equipLoc` → `quality` → `iLevel`, respect Blizzard's **Ignore this bag** (`DisableAutoSort` / `GetBackpackAutosortDisabled`), bag category priorities (`PriorityEquipment`, `PriorityConsumables`, `PriorityTradeGoods`, `PriorityJunk`, `PriorityQuestItems`), and **Reverse Cleanup Bags** (`GetSortBagsRightToLeft`).
  - Full `enUS` / `ptBR` localization parity and expanded unit tests (Test Y).

## v0.7.0 (2026-12-27)
- **Lock-Aware Bag Sort (`Core/BagSort.lua` & `UI/BagSortButton.lua`):**
  - Sorts bags by category, quality and name without moving protected items (locked, equipment sets, quest items, `minKeep` reserves) or pinned slots, including empty Ghost Pins. Merges partial stacks and respects specialty bags.
  - Grey items and items on the Auto-Sell list go to the last bag slots (greys first, Auto-Sell items at the very end). Greys sort as normal items when `sellGreyItems` is off, and so do items a vendor will not buy.
  - Covers Blizzard's bag clean-up button, so clicking it runs this sorter instead. Also available as `/li sort` and `LockInventoryAPI.SortBags()`.
  - New **Keep locked items in place when sorting bags** setting (on by default). The temporary unlock also releases items for sorting, and the button tooltip says which ones.
  - Sorting stops in combat or while a spell is waiting for a target.
- **Blocked-Slot Padlock (`UI/BagOverlays.lua`):** The padlock shown on protected slots while a vendor is open or a destructive spell is targeting moved from the center to the top-left corner, so it no longer covers cooldown and stack count text.
- **Community Contribution:** Special thanks to **@mbodock** (via **@xetelbabot**) for reporting, implementing, and testing these improvements in PR #2!

## v0.6.6 (2026-12-26)
- **Compliance Cleanup:** Removed the in-game tip/support tab, popup card, Mailbox auto-fill, and README solicitation section to stay strictly compliant with game rules.

## v0.6.5 (2026-12-26)
- **Fixed Bank Move Self-Match Bug on WoW: Forever 1.60.1 (Reagent Bag `id=5` Collision) (`Core/ApiCompat.lua`, `Core/BankMove.lua`):**
  - Fixed `GetBankBagIDFromIndex` and `GetBankBagIndexFromBagID` using `NUM_BAG_SLOTS` (`4`) instead of `GetMaxBagIndex()` (`5` when a Reagent Bag is equipped) when `Enum.BagIndex.BankBag_1` is `nil`, which caused Reagent Bag (`bagID = 5`) to be read as both a Player Bag and `BANK_BAG_1` at the same time (causing items inside the Reagent Bag to self-match and loop inside bag 5).
  - Bank bags now strictly start after `GetMaxBagIndex()` (preferring `Enum.BagIndex.BankBag_N` / `CharacterBankTab_N` when `> maxPlayerBag`), guaranteeing zero overlap between Player Bags (including Reagent Bag) and Bank Bags.
  - Hardened `ExecuteQueue` to skip any same-container operation (`srcBag == dstBag`) and never count a failed drop (where the cursor remains occupied) as a completed move, logging any drop error to `LockInventoryDB.debugLog`.
  - Fixed duplicate `vv` prefix in version header when packaged (`ResolveVersion` now strips any leading `v`).

## v0.6.4 (2026-12-26)
- **Simplified Bank Footer Controls Matching the Inventory Bar (`UI/BankButton.lua`, `Media/Bank*.tga`):**
  - Moved Bank Move controls from the top tab-like bar into the **bottom-left footer of `BankFrame`**, matching the sleek `BackdropTemplate` style and alignment of the inventory `Fix Pins` / `Locked` buttons.
  - Unified the **Fix Pins** button on `BankFrame` to use the exact same compact icon (`Media/Reposition.tga`) and misplaced-count badge as the inventory window.
  - Simplified transfer modes to **Match** (`Items in Common`) and **All** (`Selected Bag / All Bags`), removed the redundant target button, added custom 64×64 icons (`BankMode.tga`, `BankTo.tga`, `BankFrom.tga`), and updated the bag filter popup to display `used/total` slots per bag.
- **Persistent Debug Log & Copyable Support Window (`Init.lua`, `Core/BankMove.lua`, `UI/DebugLogFrame.lua`):**
  - Persists up to 300 clean timestamped debug entries into `LockInventoryDB.debugLog` (saved automatically to `WTF/Account/<ACCOUNT>/SavedVariables/LockInventory.lua` on `/reload` or logout).
  - Added `/li bankdebug` (logs client build, `Enum.BagIndex`, `C_Bank`, player/bank containers, raw container probe `-3..16`, common items, and scan results) and `/li log` (plus a **View / Copy Debug Log** button in **Settings**) with one-click `Ctrl+C` copy and `/li log clear`.
  - Full `enUS` and `ptBR` localization parity verified across all 22 Lua files and Tests A–X.

## v0.6.3 (2026-12-25)
- Added feedback UI and enUS/ptBR localization updates (later removed in v0.6.6 for game policy compliance).

## v0.6.2 (2026-12-25)
- **Dedicated Fix Pins (Reposition) Button on WoW Bag Window (`UI/BagLockButton.lua`):**
  - Added a standalone **Fix Pins** button directly to the left of the `Locked / Unlocked` button on both Combined Backpack and Separate Backpack frames, using a custom circular reposition icon (`Media/Reposition.tga`).
  - Stays compact (`22×20`) when all pinned items are in place, and highlights in mint-green with a live misplaced count badge whenever pinned items are out of position.
  - Clicking restores misplaced pinned items immediately (bags, or bags + bank while bank is open), with a detailed hover tooltip listing misplaced slots, while keeping the `Fix Pins` entry in the right-click menu as well.

## v0.6.1 (2026-12-25)
- **Fixed Bank Move on Modern / WoW: Forever Bank UI & Added 1-Click Matching + Single/All Bag Modes:**
  - **Fixed Bank Container Detection (`Core/ApiCompat.lua`):** Now uses `Enum.BagIndex.BankBag_1..7` (fixing ReagentBag index offsets) and supports modern Character Bank Tabs (`C_Bank.FetchPurchasedBankTabData` + `BANK_TABS_CHANGED`), as well as detecting any bank bag with slots even when `GetNumBankSlots()` is unavailable.
  - **Fixed Server-Lock & Uncached Stack Transfers (`Core/BankMove.lua`):** Retries locked slots automatically via `ITEM_LOCK_CHANGED` / timer instead of skipping items during server latency, verifies cursor state before dropping onto destination slots, and prevents uncached `GetItemInfo` stacks from splitting into 1-unit pieces.
  - **New Default `Match` Mode (Items in Common — Both Directions, Any Item Type):** With 1 click on **Move To (N)** or **Move From (N)**, moves every item that already exists on both sides (regardless of item type) between Inventory and Bank, stacking cleanly onto existing stacks first.
  - **New `All` Mode + Player Bag & Bank Bag Selectors (`UI/BankButton.lua`):** Cycle between **`Match`** (items in common), **`All`** (all items from 1 selected bag or all bags), and **`Rules`** (Bank Target rules & `minKeep`), and pick either a specific Inventory Bag (`Backpack`, `Bag #1`–`#4`), a specific Bank Bag/Tab (`Main Bank`, `Bank Bag #1`–`#7`), or `All` directly from the Bank Bar menu.
  - Expanded automated test suite with **Test W** covering `Match` (both directions, all item types), `All` (single bag & all bags), server-lock retry, uncached stacks, `Enum.BagIndex` offsets, and `C_Bank` tabs.

## v0.6.0 (2026-12-25)
- **Position Lock / Slot Pinning (`Core/PositionLock.lua`):**
  - Pin any item to a specific Bag or Bank slot via configurable mouse shortcut (`Ctrl + Shift + Left Click` by default), the **Protected** tab UI, or `/li pin <item> [end]`.
  - Supports **From-End (`fromEnd`)** slot pinning so pinned items keep their relative position at the end of your bags/bank even when equipping larger bags.
  - **Ghost Pins** visually reserve empty pinned slots and prevent Bank Move transfers from occupying another item's reserved slot.
  - **Soft Drag Guard** blocks accidental dragging of pinned items while Locked (respects temporary Unlock).
  - **Fix Pins** button in the Bag Lock menu, Bank bar, or `/li fixpins [bags|bank]` automatically moves misplaced pinned items back to their pinned slots.
- **Smart Bank Move (`Core/BankMove.lua` & `UI/BankButton.lua`):**
  - Docks a compact **Bank Bar** directly onto `BankFrame` with **`Move To (N)`**, **`Move From (N)`**, target container selector (**All / Main Bank / Bank Bag 1–7**), and **`Fix Pins`** with live itemized hover tooltips.
  - **Move To Bank:** routes items according to per-item or per-category Bank Target rules (`MAIN`, `BANK_BAG_1`–`7`, `ANY`), respects `minKeep` reserves (splitting excess stacks automatically), matches specialty bags (Herb/Mining/Soul), deposits items already present in the bank (`bankMatchExisting`), routes to Bank Position Pins first, and supports configurable fallback (`ANY` vs `SKIP`) when a target bag is unpurchased, unequipped, or full.
  - **Move From Bank:** in `All` mode restocks Protected items up to `minKeep` and pulls matching items already in player bags; in single-bag mode pulls all items from the selected bank bag (`bankMoveFromAllInBag`), routing items to their Bag Position Pins first.
  - Added slash commands (`/li moveto [bag]`, `/li movefrom [bag]`, `/li bank <item> <target>`, `/li pin <item> [end]`, `/li fixpins [bags|bank]`) and public `LockInventoryAPI` extensions (`PinSlot`, `UnpinItem`, `FixPins`, `SetBankTarget`, `MoveToBank`, `MoveFromBank`).
- **Performance Optimizations:**
  - Defers redundant `BAG_UPDATE_DELAYED` / Equipment Set scans while in combat or when all bags/bank/merchant windows are closed (`MarkDirty` / `RefreshIfDirty` / `FlushIfDirty`).
  - Added per-button dirty-signature caching, `refreshGen` deduplication, and shared `planCache` across bag refresh passes.
- **Localization, Docs & Tests:**
  - Full `enUS` and `ptBR` translations with 100% key and format parity.
  - Expanded automated test suite with Tests **R–V** (20 Lua files syntax-checked, all Tests A–V passing).

## v0.5.0 (2026-12-24)
- **Temporary Protection Lock / Unlock Button Moved to WoW Bag Window (`UI/BagLockButton.lua`):**
  - Moved the temporary protection toggle from the Merchant frame directly into the bottom-left bar of the WoW bag window (supports both **Combined Backpack** and **Separate Backpack** `ContainerFrame1`, cleanly aligned with `MoneyFrame`).
  - Uses custom **closed padlock** (`Media/LockClosed.tga`) and **open padlock** (`Media/LockOpen.tga`) icons paired with localized status labels (`Locked` / `Unlocked` in `enUS`, `Bloqueado` / `Desbloqueado` in `ptBR`).
  - **Left-Click** toggles a full temporary unlock (`All`) or immediately re-locks all protections; **Right-Click** opens a quick popup menu to choose the temporary unlock scope:
    - **Lock All (Active)**
    - **Unlock: All (General)** — pauses all guards (sell, destroy/delete, disenchant/milling/prospecting, emergency buyback)
    - **Unlock: Quests** — unlocks only Quest Items while keeping manually locked items, equipment sets, defaults, and `minKeep` reserves protected
    - **Unlock: Protected** — unlocks only protected/locked/set items while keeping Quest Items protected
    - Quick shortcut to open **Lock Inventory** settings
  - Now pauses **Delete / Destroy** and **Disenchant / Milling / Prospecting** guards in addition to vendor selling so you can destroy or disenchant protected items anytime without opening a vendor, while **Auto-Sell** always continues skipping protected items.
  - Automatically re-locks protection when closing your bags, and extended `/li bypass [all|quest|protected|off]` to work anywhere.
  - Cleaned up `MerchantFrame` layout (`Sell (N)` now docks neatly at the top-right corner with the live gold preview pill to its left).

## v0.4.0 (2026-12-20)
- **Minimum Keep Quantity (`minKeep`) for Protected & Auto-Sell Items:**
  - Configure a minimum quantity to keep in your bags directly in both the **Protected** tab (`Keep: All` by default, or any number to unlock excess stacks for manual selling) and the **Auto-Sell** tab (`Keep: 0` by default, or a minimum reserve so Auto-Sell only sells excess copies while protecting the minimum from accidental sales).
  - **Automatic Partial Stack Splitting in Auto-Sell:** When excess quantity falls inside a partial stack (e.g., 1 stack of 20 with `Keep: 15`), Auto-Sell sells whole excess stacks first and automatically splits & sells the exact remaining excess (`SplitContainerItem` + `SellCursorItem`) while keeping the slot protected against accidental manual right-click sales of the whole stack.
  - **Smart Reserve Allocation & Emergency Buyback:** Deterministically prioritizes keeping larger/full stacks in earlier bag slots, updates Emergency Auto-Buyback to ignore external excess sales while immediately recovering drops below `minKeep`, and respects cross-scope rules (e.g., Character `minKeep` override over Account Auto-Sell).
  - **Tooltips, Merchant Preview, Slash Commands & Sharing:**
    - Item tooltips and the Merchant `Sell (N)` preview tooltip display active `minKeep` reserves, unlocked excess counts, and partial Auto-Sell quantities.
    - Extended `/li lock [char|acc] <item> [minKeep]`, `/li autosell [char|acc] <item> [minKeep]`, and `LockInventoryAPI.SetMinKeep`.
    - Backward-compatible Export / Import & In-Game Sharing (`itemID=minKeep` in `LI1` strings) and full `enUS` / `ptBR` localization.
  - Expanded automated test suite with Tests **O–Q** covering reserve protection, partial stack splitting, multi-stack excess, Emergency Buyback, sharing, slash commands, and UI editing.

## v0.3.0 (2026-12-19)
- **Account-Wide vs. Per-Character Scopes (`LockInventoryCharDB`):**
  - Choose whether locked and Auto-Sell items are saved **Account-wide** or **Per-Character**, filter lists by scope, and switch any existing item between `Acc` and `Char` with one click in the UI (or via `/li lock|unlock|autosell [char|acc] <item>`).
  - Protection always wins across scopes (e.g., lock items per-character on an Enchanter while keeping them in Account Auto-Sell for alts).
- **Export / Import by Groups & In-Game Sharing (`Core/Share.lua`):**
  - Added a new **Share** tab to export individual categories, the Auto-Sell list, or a full backup as a compact, chat-safe string with Adler-32 checksum validation (`LI1;...#checksum`).
  - Added direct **in-game sharing** with friends via Whisper, Party, Raid, or Guild (`C_ChatInfo.SendAddonMessage` with automatic multi-chunk splitting/reassembly) and a safe incoming review banner to import into Account or Character scope (Merge or Replace mode).
- **Per-Item Sale Chat Log & Reliable Merchant Button Sync:**
  - Logs every item sold during Auto-Sell individually in chat (item link, stack count, `[Junk]`/`[List]` tag, and gold earned; toggleable in Settings) in addition to the batch total.
  - Fixed Merchant `Sell (N)` button desyncs by hooking `MerchantFrame` `OnShow`/`OnHide`, tracking merchant open state reliably across `MERCHANT_SHOW`, and debouncing resyncs on `ITEM_LOCK_CHANGED`, `GET_ITEM_INFO_RECEIVED`, and post-sale completion.
- **Performance, UX & Bag Addon Compatibility:**
  - Debounced bag overlay refreshes (`ScheduleRefresh()`), eliminated double `UpdateItems` hooks, and paused redundant full scans mid-Auto-Sell.
  - Enabled `LeftButton` pass-through (`SetPassThroughButtons`) on the vendor lock overlay in `SELL` mode so you can still move, `Shift+Link`, `Ctrl+DressUp`, or `Alt+Unlock` protected items while blocking `RightButton` sales (full block preserved for Disenchant/Milling/Prospecting).
  - Added visual integration hooks for **Baganator** (native corner widget), **ElvUI**, **Bagnon**, and **BetterBags**, plus native minimap **Addon Compartment** support.
  - Dynamic version resolution from `.toc` (`@project-version@`), expanded public `LockInventoryAPI`, and full UTF-8 accented `ptBR` localization.
- **Bug Fixes & CI:**
  - Fixed saved manual language preference (e.g., `ptBR` on an `enUS` client) being reset on `/reload` before external locale packs load, and updated `RefreshLocale()` to live-translate all tabs.
  - Fixed false-positive Emergency Auto-Buyback when selling an unprotected duplicate of an equipped Equipment Set piece, plus improved 12-slot buyback cap and rapid multi-sale recovery.
  - Fixed `HandleModifiedItemClick` fallback incorrectly matching `RightButton` keybinds.
  - Made `Tests/run_tests.lua` portable, expanded coverage (Tests A–N including `enUS`/`ptBR` parity), and added GitHub Actions CI (`.github/workflows/ci.yml`).

## v0.2.0 (2026-12-13)
- **Feature Milestone Release** consolidating all post-0.1.0 additions:
  - Added **Temporary Vendor Lock Bypass** toggle button (`[🔒]` next to `Sell (N)` + `/li bypass`) that pauses the vendor lock overlay and emergency buyback for the current NPC visit only (auto-resets on merchant close).
  - Added live **gold preview badge** (`+ Xg Ys Zc`) next to `Sell (N)` with Grey vs Auto-Sell subtotals in the hover tooltip.
  - Added custom WoW-style **backpack + padlock addon icon** (`Media/Icon.tga` & `IconTexture` in AddOn List, Options > AddOns, and `/li`).
  - Bundled `LockInventory_Locale_ptBR` inside the repository as a modular loadable companion sub-addon via `.pkgmeta` `move-folders`.
  - Added **MIT License**, `CHANGELOG.md`, `.previews/` gallery for WowUp Hub, and automated **CurseForge** publishing (`X-Curse-Project-ID: 1872605`).

## v0.1.5 (2026-12-13)
- Bundled `LockInventory_Locale_ptBR` inside the repository as a modular companion sub-addon via `.pkgmeta` `move-folders` (packaged as a separate loadable addon folder alongside `LockInventory` in a single WowUp / CurseForge download).

## v0.1.4 (2026-12-13)
- Added MIT License (`LICENSE` and `X-License: MIT`).
- Configured CurseForge automated release publishing (`X-Curse-Project-ID: 1872605`).

## v0.1.3 (2026-12-13)
- Added a **Temporary Vendor Lock Bypass** toggle button (`[🔒]` next to `Sell (N)` on the Merchant window) to pause the vendor lock overlay and emergency buyback for the current NPC visit only — allowing you to freely move or sell protected items without editing your lists. Automatically re-enables as soon as you close the merchant window.

## v0.1.2 (2026-12-13)
- Added `CHANGELOG.md` integration (`manual-changelog`) for rich release notes in GitHub Releases and WowUp.
- Added `.previews/` screenshots folder for native WowUp Hub preview gallery support.

## v0.1.1 (2026-12-13)
- Added custom World of Warcraft style backpack + padlock addon icon (`Media/Icon.tga` and `Media/icon.png`).
- Wired `## IconTexture` into `.toc` for the in-game AddOn List, Blizzard **Options > AddOns**, and `/li` title bar.

## v0.1.0 (2026-12-13)
- Initial release for **World of Warcraft: Forever (`1.60.x` / Interface `16001+`)**.
- **Mouse-Lock (`Alt + Left Click`)** with persistent category grouping (built-in WoW item types + custom user categories) and Default Essentials list.
- **Equipment Set protection** (Blizzard `C_EquipmentSet` exact bag-slot tracking + `ItemRack` support).
- **Multi-layer guards:** vendor slot click-blocker overlay + emergency Auto-Buyback, delete/destroy confirmation interception, and Disenchant / Milling / Prospecting targeting blocker.
- **Configurable Auto-Sell:** sells grey junk and custom Auto-Sell list items (`Shift + Alt + Left Click`), with a docked Merchant `Sell (N)` button, live gold preview badge, and itemized hover tooltip.
- **Pluggable localization API (`LockInventoryAPI`)** with English (`enUS`) built-in and live language switching for separate language packs (e.g., `LockInventory_Locale_ptBR`).
