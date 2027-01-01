<p align="center">
  <img src="Media/icon.png" alt="Lock Inventory Icon" width="128" height="128" />
</p>

# Lock Inventory

**Lock Inventory** is a lightweight, zero-dependency inventory protection and Auto-Sell addon built specifically for **World of Warcraft: Forever (`1.60.x` / Interface `16001+`)** on official Blizzard servers.

Never accidentally vendor, delete, or disenchant important gear, consumables, quest items, or profession tools again — while effortlessly selling grey junk **and** custom farmed items at any merchant.

---

## Features

- **Mouse-Lock & Unlock (`Alt + Left Click`):** Instantly lock or unlock any item directly from your bags.
- **Account-Wide vs. Per-Character Scopes (`LockInventoryCharDB`):**
  - Choose whether locked and Auto-Sell items apply **Account-wide** or **Per-Character**, and flip any item's scope with one click in the UI (`[Acc]` / `[Char]`).
  - **Protection always wins across scopes:** for example, keep BoE greens in Account Auto-Sell for your alts while locking them on your Enchanter (`Character` scope) without affecting other characters.
- **Category Grouping & Default Essentials:**
  - Automatically groups locked items by item type (*Equipment, Consumables, Reagents, Recipes, Quest, Containers, Essentials, Misc*) or routes them into **custom categories** you create (e.g., *Raid*, *PvP*, *Farm*).
  - Ships with a toggleable **Default Essentials** list (Hearthstone, profession tools, fishing poles, classic attunement keys) and automatic **Quest Item** protection.
- **Equipment Set Protection:** Automatically detects and protects items saved in Blizzard's **Equipment Manager** (`C_EquipmentSet`) as well as **ItemRack** sets, with exact bag-slot tracking so duplicate looted drops aren't falsely locked or falsely bought back when the set piece is already equipped.
- **Multi-Layer Protection (No Combat Taint):**
  - **Vendor Sale Protection:** Places a non-tainting click-blocker overlay over protected bag slots whenever a merchant window is open (passing `Left Click` through so you can still move, `Shift+Link`, `Ctrl+DressUp`, or `Alt+Unlock` items while blocking `Right Click` sales), **plus** an **Emergency Auto-Buyback** safety net if another addon or macro slips a protected item past the vendor.
  - **One-Click Temporary Lock / Unlock on Bag Window:** Docks a compact **Locked / Unlocked** padlock button directly inside the WoW bag window (Combined Backpack & Backpack) — `Left Click` toggles a full temporary unlock (`All`) to destroy, sell, or disenchant protected items anytime, while `Right Click` opens a quick menu to unlock specifically **All (General)**, **Quests only**, or **Protected items only**. Automatically re-locks when you close your bags while keeping Auto-Sell safe.
  - **Delete / Destroy Protection:** Intercepts `DELETE_ITEM`, `DELETE_GOOD_ITEM`, `DELETE_QUEST_ITEM`, and `DELETE_GOOD_QUEST_ITEM` dialogs, automatically closing the popup and returning the item to your bag.
  - **Disenchant / Milling / Prospecting Protection:** Detects destructive spell targeting (`Disenchant`, `Milling`, `Prospecting`) and activates a full slot blocker overlay that cancels spell targeting on accidental clicks — without interfering with helpful enchants, oils, or sharpening stones.
- **Minimum Keep Quantity (`Keep` / `minKeep` — Sell Excess Only):**
  - Configure a minimum quantity to keep in your bags on **both Protected and Auto-Sell items** (per-Account or per-Character).
  - On **Protected** items, copies above the minimum are automatically unlocked for manual selling while keeping full stacks protected.
  - On **Auto-Sell** items, the minimum reserve stays protected from accidental right-click sales while Auto-Sell sells **only the excess** — automatically splitting partial stacks (`SplitContainerItem` + `SellCursorItem`) when needed.
- **Configurable Auto-Sell & Per-Item Chat Log:**
  - Mark any item (white, green, blue, etc.) for automatic selling via **`Shift + Alt + Left Click`** in your bags or by dragging it into the **Auto-Sell** tab.
  - Covers Blizzard's **sell junk** button on `MerchantFrame`: one click sells greys **and** the Auto-Sell list. The button shows how many slots will be sold, and its hover tooltip shows the estimated total, Grey vs Auto-Sell subtotals, and queued stacks. Blizzard's confirmation is not shown.
  - **Logs every sold item in chat** (with hyperlink, stack count, tag, and gold earned) alongside the batch summary (toggleable in Settings).
  - Defaults to manual button selling with a single checkbox in Settings to enable **automatic selling on vendor open**.
  - **Protection always wins:** locked items, equipment sets, and quest items are **never** sold, even if they are grey or listed elsewhere.
- **Export / Import & In-Game Sharing with Friends:**
  - Export individual categories/groups, your Auto-Sell list, or a full backup as a compact, chat-safe string with Adler-32 integrity checksum (`LI1;...#checksum`).
  - **Share directly in-game** via Whisper, Party, Raid, or Guild (`C_ChatInfo.SendAddonMessage` with automatic multi-chunk transport) — recipients receive a safe review banner in `/li → Share` to import into Account or Character scope (Merge or Replace mode).
- **Position Lock / Slot Pinning (`Core/PositionLock.lua`):**
  - **Pin and Lock are independent:** a **pin** (pushpin, bottom-left) keeps an item in its slot; a **lock** (padlock, top-left) keeps it from being sold, destroyed or disenchanted. An item can have either, or both.
  - Pin any item to a specific **Bag** or **Bank** slot (`Ctrl + Shift + Left Click` by default, in `/li → Pinned`, or via `/li pin <item> [end]`), including **From-End** pinning so items stay anchored to the end of your bags when upgrading bag sizes.
  - **Ghost Pins** reserve empty pinned slots visually and protect them during bank transfers; **Soft Drag Guard** prevents accidental moves until you unpin the item, even during a temporary unlock, so unpin it (or turn off **Block accidental dragging of pinned slots** in Settings) before dragging it out to destroy it or onto a vendor; every bag or bank sort returns misplaced pinned items to their slots. A pinned item that you equip goes back to its pinned slot when you unequip it (after combat, if you are fighting). If equipping it puts the item it replaces in the pinned slot, the pin passes to that item, unless it has a pin of its own.
- **Pin-Aware Bag Sort (`Core/BagSort.lua` & `UI/BagSortButton.lua`):**
  - Covers Blizzard's bag clean-up button with one that returns misplaced pinned items to their slots and sorts the rest around them. Locked items are sorted like any other and stay protected from sale. The temporary unlock does not release pins. The Reagent Bag is left as it is.
  - Sorts from the first backpack slot to the last bag slot, with greys after everything else. With **Sort grey & Auto-Sell items into the last bag slots** on (Settings, off by default), greys and then items on the Auto-Sell list go to the last bag slots instead, after the empty ones. Fully protected items, items without a vendor price, and greys while selling greys is turned off sort as normal items.
  - Also covers the bank's clean-up button, with the same rules for the bank and its pins. On the Warband bank, that button stays Blizzard's own.
  - With the bank open, a sort first gathers the items you have in both places: sorting the bank deposits them, and sorting the bags takes them out. Pinned items stay on their side, and the Reagent Bag takes no part.
  - Blizzard's own sort is not replaced, so another addon or macro that calls `C_Container.SortBags()` directly can still move pinned items.
- **Smart Bank Move (`Core/BankMove.lua` & `UI/BankButton.lua`):**
  - Docks a compact **Bank Bar** onto `BankFrame` with **`Move To (N)`**, **`Move From (N)`**, **Transfer Mode** (**`Match`** / **`All`** / **`Rules`**), and **Bag / Bank Filter** (**All Bags** or a specific **Inventory Bag** / **Bank Bag or Tab**), complete with itemized hover previews.
  - **`Match` (default):** 1-click moves all items in common between Inventory and Bank (any item type, either direction), stacking cleanly onto existing stacks first.
  - **`All`:** Move all items from a single selected Inventory/Bank bag or all bags in either direction (respecting pinned slots).
  - **`Rules`:** Routes items by per-item or category Bank Target rules, matches specialty bags, respects `minKeep` reserves (auto-splitting excess stacks), restocks Protected `minKeep` items from the bank, and handles unpurchased/full bank bags via configurable fallback (`ANY` or `SKIP`).
- **Bag Addon Integration, Blizzard Options & Addon Compartment:** Supports Blizzard Combined & Individual Bags plus visual hooks for **Baganator**, **ElvUI**, **Bagnon**, and **BetterBags**. Accessible via `/li`, `/lockinv`, the native minimap **Addon Compartment**, right-clicking the sell junk button at a vendor, or **Options > AddOns > Lock Inventory**. Displays protection and Auto-Sell status (with scope) in item tooltips (`TooltipDataProcessor`).
- **Modular Localization API:** Ships in **English (`enUS`)** by default and supports live language switching with pluggable companion language-pack addons (e.g., `LockInventory_Locale_ptBR`).

---

## Screenshots

### Protected Items in Bags (Vendor Lock Overlay)
Protected items display a padlock icon and are safely locked while a merchant window is open (or when targeting Disenchant / Milling / Prospecting), preventing accidental right-click sales or destruction.

![Protected Items in Combined Backpack](screenshots/lock.png)

### Temporary Lock / Unlock Button on Bag Window
Left-click the padlock button in the bottom-left bar of your WoW bag to toggle a full temporary unlock (so you can destroy, sell, or disenchant protected items anytime), or right-click to choose a specific unlock scope (**All**, **Quests**, **Protected**). Pinned items must be unpinned before you can drag them out.

![Bag Lock / Unlock Button](screenshots/unlock-button-bag.png)

![Bag Lock / Unlock Scoped Menu](screenshots/unlock-button-bag-options.png)

### Items Marked for Auto-Sell
Items added to your custom **Auto-Sell** list (via `Shift + Alt + Left Click` or drag-and-drop) show a golden coin badge in the top-left corner of the slot so you always know what will be sold at the next vendor.

![Items Marked for Auto-Sell](screenshots/markedtosell.png)

### Protected List & Category Manager (`/li` → Protected)
View all locked items grouped by category, create custom categories, pick your mouse-lock target category, drag-and-drop items or paste ItemIDs/Links, and inspect live Equipment Set protections.

![Protected Items and Categories Manager](screenshots/lists.png)

### Settings & Shortcuts (`/li` → Settings & Options > AddOns)
Toggle every protection layer, enable or disable automatic selling on vendor open, customize mouse shortcuts, and switch languages live without reloading.

![Lock Inventory Settings Window](screenshots/config.png)

---

## Quick Start

### Mouse Shortcuts (Default)
| Action | Shortcut (in bags) |
| :--- | :--- |
| **Lock / Unlock item** | `Alt + Left Click` |
| **Add / Remove from Auto-Sell list** | `Shift + Alt + Left Click` |
| **Pin / Unpin slot (Position Lock)** | `Ctrl + Shift + Left Click` |
| **Toggle temporary protection Lock / Unlock (All)** | `Left Click` on `Locked` / `Unlocked` padlock button in Bag window |
| **Choose unlock mode (All / Quests / Protected)** | `Right Click` on `Locked` / `Unlocked` padlock button in Bag window |
| **Sort bags (pinned items stay in, or return to, their slots)** | `Left Click` on the bag clean-up (broom) button |
| **Sort bank (pinned items stay in, or return to, their slots)** | `Left Click` on the bank clean-up (broom) button |
| **Move items To / From Bank** | `Left Click` on `Move To (N)` / `Move From (N)` on Bank bar (`Right Click` to pick target bag/options) |
| **Sell queued items at vendor** | `Left Click` on the sell junk button in Merchant window |
| **Open Lock Inventory** | `Right Click` on the sell junk button in Merchant window (or via Bag padlock menu) |

*(Both mouse shortcuts can be customized or disabled in **Settings**.)*

### Slash Commands
| Command | Description |
| :--- | :--- |
| `/li` or `/lockinv` or `/lockinventory` | Open / close the main Lock Inventory window |
| `/li sell` | Sell all queued items (requires an open merchant window) |
| `/li sort [bank]` | Return misplaced pinned items to their slots and sort the rest of the bags, or of the open bank |
| `/li moveto [bag]` | Move matching/ruled items from bags to bank (optional target: `all`, `main`, `1`–`7`) |
| `/li movefrom [bag]` | Restock or pull items from bank to bags (optional target: `all`, `main`, `1`–`7`) |
| `/li pin <ItemLink or ItemID> [end]` | Pin an item to its current Bag/Bank slot (optional `end` for From-End pinning) |
| `/li fixpins [bags\|bank]` | Restore misplaced pinned items back to their pinned slots, without sorting |
| `/li bank <ItemLink or ItemID> <target>` | Set a bank destination rule (`main`, `1`–`7`, `any`, `none`) |
| `/li bypass [all\|quest\|protected\|off]` | Toggle or select temporary protection unlock mode anywhere |
| `/li sets` | Force-refresh Blizzard & ItemRack Equipment Set cache |
| `/li lock [char\|acc] <ItemLink or ItemID> [minKeep]` | Lock an item (optionally specifying `char`/`acc` scope and minimum quantity to keep) |
| `/li unlock [char\|acc] <ItemLink or ItemID>` | Unlock an item (optionally specifying `char` or `acc` scope) |
| `/li autosell [char\|acc] <ItemLink or ItemID> [minKeep]` | Toggle or configure an item in the Auto-Sell list (`char`/`acc` scope and optional minimum keep) |
| `/li share` or `/li import` | Open the Export / Import & In-Game Sharing tab |
| `/li share <group\|all\|autosell> <party\|raid\|guild\|player>` | Send a shared list directly in-game via addon channel |
| `/li cat add <CategoryName>` | Create a new custom category |

You can also open settings anytime via **Game Menu → Options → AddOns → Lock Inventory**.

---

## Installation

### Option 1: Install via WowUp (Recommended — Automatic Updates)
1. Open **WowUp** (or **WowUpCf**) and select your **World of Warcraft: Forever** (`_forever_`) installation.
2. Go to **Get Addons → Install from URL**.
3. Paste the repository URL and confirm:
   ```text
   https://github.com/lramosduarte/LockInventory
   ```
4. WowUp reads the automated GitHub Release (`release.json` + `.zip`) and will notify you whenever new versions are released.

### Option 2: Manual Installation
1. Download the latest `LockInventory-*.zip` from [GitHub Releases](https://github.com/lramosduarte/LockInventory/releases/latest).
2. Extract the `LockInventory` folder into your WoW: Forever AddOns directory:
   - **Windows:**
     ```text
     C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\LockInventory
     ```
   - **macOS:**
     ```text
     /Applications/World of Warcraft/_forever_/Interface/AddOns/LockInventory
     ```
   - **Linux (Steam / Proton):**
     ```text
     ~/.local/share/Steam/steamapps/compatdata/<APP_ID>/pfx/drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/LockInventory
     ```
3. Restart World of Warcraft completely so the client detects the newly installed addon.

---

## Localization & Language Packs

**Lock Inventory** is English-first (`enUS`) by default — all core code, comments, and built-in strings are in English. Additional languages are installed as lightweight, independent companion addons (e.g., `LockInventory_Locale_ptBR`) so the core addon stays lean and community translations can be updated independently.

### Switching Languages In-Game
1. Install any `LockInventory_Locale_<code >` addon into `_forever_\Interface\AddOns\`.
2. Open **Settings** (`/li` → *Settings*, or **Options → AddOns → Lock Inventory**).
3. Click the **Language** selector to switch between **Auto (Client)**, **English (US)**, and any installed language pack — changes apply immediately without `/reload`.

### Creating a New Language Pack Addon
Anyone can add a new language in two files:

1. **`LockInventory_Locale_esES.toc`**
   ```text
   ## Interface: 16001, 16002, 16003
   ## Title: Lock Inventory — Locale (esES)
   ## Notes: Spanish language pack for Lock Inventory.
   ## Dependencies: LockInventory

   esES.lua
   ```
2. **`esES.lua`**
   ```lua
   if not LockInventoryAPI or not LockInventoryAPI.RegisterLocale then
       return
   end

   LockInventoryAPI.RegisterLocale("esES", "Espanol (ES)", {
       TAB_PROTECTED = "Protegidos",
       TAB_AUTOSELL = "Venta Auto",
       TAB_SETTINGS = "Opciones",
       -- Copy remaining keys from LockInventory/Locales/enUS.lua
       -- Any omitted key automatically falls back to English (enUS).
   })
   ```

---

## Development & Automated Tests

**[SPEC.md](SPEC.md) is the source of truth for how the addon must behave.** Read it before changing any behavior. A change that contradicts it must update the spec first.

This repository includes a standalone Lua 5.1 / LuaJIT test suite with WoW: Forever `16001` API mocks:

```bash
luajit Tests/run_tests.lua
```

It syntax-checks every file declared in `LockInventory.toc` and verifies default essentials, mouse-lock auto-categorization, custom categories, Blizzard + ItemRack equipment sets, delete/disenchant/vendor guards, emergency auto-buyback, Auto-Sell priority rules, Blizzard Settings registration, and pluggable locale packs.

---

## License

Licensed under the [MIT License](LICENSE).
