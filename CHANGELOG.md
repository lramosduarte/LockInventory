# Changelog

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
