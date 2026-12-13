<p align="center">
  <img src="Media/icon.png" alt="Lock Inventory Icon" width="128" height="128" />
</p>

# Lock Inventory

**Lock Inventory** is a lightweight, zero-dependency inventory protection and Auto-Sell addon built specifically for **World of Warcraft: Forever (`1.60.x` / Interface `16001+`)** on official Blizzard servers.

Never accidentally vendor, delete, or disenchant important gear, consumables, quest items, or profession tools again — while effortlessly selling grey junk **and** custom farmed items at any merchant.

---

## Features

- **Mouse-Lock & Unlock (`Alt + Left Click`):** Instantly lock or unlock any item directly from your bags.
- **Category Grouping & Default Essentials:**
  - Automatically groups locked items by item type (*Equipment, Consumables, Reagents, Recipes, Quest, Containers, Essentials, Misc*) or routes them into **custom categories** you create (e.g., *Raid*, *PvP*, *Farm*).
  - Ships with a toggleable **Default Essentials** list (Hearthstone, profession tools, fishing poles, classic attunement keys) and automatic **Quest Item** protection.
- **Equipment Set Protection:** Automatically detects and protects items saved in Blizzard's **Equipment Manager** (`C_EquipmentSet`) as well as **ItemRack** sets, with exact bag-slot tracking so duplicate looted drops aren't falsely locked when the set piece is already equipped.
- **Multi-Layer Protection (No Combat Taint):**
  - **Vendor Sale Protection:** Places a non-tainting click-blocker overlay over protected bag slots whenever a merchant window is open (still allowing `Alt + Left Click` to unlock on the spot), includes a **one-click Temporary Lock Pause button** right next to `Sell (N)` on the Merchant frame (auto-resets when closing the NPC), **plus** an **Emergency Auto-Buyback** safety net if another addon or macro slips a protected item past the vendor.
  - **Delete / Destroy Protection:** Intercepts `DELETE_ITEM`, `DELETE_GOOD_ITEM`, `DELETE_QUEST_ITEM`, and `DELETE_GOOD_QUEST_ITEM` dialogs, automatically closing the popup and returning the item to your bag.
  - **Disenchant / Milling / Prospecting Protection:** Detects destructive spell targeting (`Disenchant`, `Milling`, `Prospecting`) and activates a slot blocker overlay that cancels spell targeting on accidental clicks — without interfering with helpful enchants, oils, or sharpening stones.
- **Configurable Auto-Sell (Grey Junk + Custom Sell List):**
  - Mark any item (white, green, blue, etc.) for automatic selling via **`Shift + Alt + Left Click`** in your bags or by dragging it into the **Auto-Sell** tab.
  - Docks a **`Sell (N)`** button and a live **gold preview badge** (`+ Xg Ys Zc`) onto `MerchantFrame`, with an itemized hover tooltip showing estimated total profit, Grey vs Auto-Sell subtotals, and queued stacks.
  - Defaults to manual button selling with a single checkbox in Settings to enable **automatic selling on vendor open**.
  - **Protection always wins:** locked items, equipment sets, and quest items are **never** sold, even if they are grey or listed elsewhere.
- **Blizzard Options Integration & Tooltips:** Accessible via `/li`, `/lockinv`, right-clicking the Merchant `Sell` button, or **Options > AddOns > Lock Inventory**. Displays protection and Auto-Sell status directly in item tooltips (`TooltipDataProcessor`).
- **Modular Localization API:** Ships in **English (`enUS`)** by default and supports live language switching with pluggable companion language-pack addons (e.g., `LockInventory_Locale_ptBR`).

---

## Screenshots

### Protected Items in Bags (Vendor Lock Overlay)
Protected items display a padlock icon and are safely locked while a merchant window is open (or when targeting Disenchant / Milling / Prospecting), preventing accidental right-click sales or destruction.

![Protected Items in Combined Backpack](screenshots/lock.png)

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
| **Sell queued items at vendor** | `Left Click` on `Sell (N)` button in Merchant window |
| **Open Lock Inventory from vendor** | `Right Click` on `Sell (N)` button in Merchant window |

*(Both mouse shortcuts can be customized or disabled in **Settings**.)*

### Slash Commands
| Command | Description |
| :--- | :--- |
| `/li` or `/lockinv` or `/lockinventory` | Open / close the main Lock Inventory window |
| `/li sell` | Sell all queued items (requires an open merchant window) |
| `/li sets` | Force-refresh Blizzard & ItemRack Equipment Set cache |
| `/li lock <ItemLink or ItemID>` | Lock an item into the active target category |
| `/li unlock <ItemLink or ItemID>` | Unlock an item |
| `/li autosell <ItemLink or ItemID>` | Toggle an item in the Auto-Sell list |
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

This repository includes a standalone Lua 5.1 / LuaJIT test suite with WoW: Forever `16001` API mocks:

```bash
luajit Tests/run_tests.lua
```

It syntax-checks every file declared in `LockInventory.toc` and verifies default essentials, mouse-lock auto-categorization, custom categories, Blizzard + ItemRack equipment sets, delete/disenchant/vendor guards, emergency auto-buyback, Auto-Sell priority rules, Blizzard Settings registration, and pluggable locale packs.

---

## License

Licensed under the [MIT License](LICENSE).
