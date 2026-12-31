# Lock Inventory: Specification

This document is the source of truth for how Lock Inventory must behave.

- **No implementation may contradict it.** If the code, the README or a test disagrees with this document, they are wrong, not the spec.
- **To change a behavior, change the spec first**, in the same pull request or an earlier one, and say which rule changes and why.
- Every rule has an ID (`PIN-3`). Use it in pull requests, reviews and tests. Do not reuse the ID of a removed rule.
- A behavior that is not described here is undecided. Ask, and add a rule, instead of guessing.
- Rules say what the player gets, not how the code does it.

## 1. Terms

| Term | Meaning |
|---|---|
| **Pin** | Keeps an item in its slot. Pushpin icon. |
| **Lock** | Keeps an item from being sold, destroyed or disenchanted. Padlock icon. |
| **Protected** | Covered by any sale protection: a lock, an equipment set, the quest item rule or a kept quantity. |
| **Auto-Sell list** | Items the player marked to be sold. |
| **Grey** | Poor quality item. |
| **Ghost Pin** | A pinned slot whose item is not there. |
| **Temporary unlock** | A switch that suspends sale protection until the bags close. |
| **Disenchant** | Also covers Milling and Prospecting. |

## 2. Core rule: Pin and Lock are independent

| | Moved by the bag sort | Sold, destroyed or disenchanted |
|---|---|---|
| **Neither** | Yes | Yes |
| **Pin** | No | Yes |
| **Lock** | Yes | No |
| **Both** | No | No |

- **CORE-1** A pin only controls position. It never protects an item from being sold, destroyed or disenchanted.
- **CORE-2** A lock only controls sale, destruction and disenchanting. It never holds an item in its slot.
- **CORE-3** An item can have a pin, a lock, both or neither. Adding or removing one never changes the other.
- **CORE-4** Icons, tooltips, lists and messages must keep the two apart. A padlock never means "will not move", and a pushpin never means "will not be sold".
- **CORE-5** Protection always wins over selling, whatever list or scope the item is in.

## 3. Pins

- **PIN-1** A pin ties one item ID to one bag or bank slot. An item ID has at most one pin, and a slot has at most one pin.
- **PIN-2** Pins are saved per character.
- **PIN-3** A pin can be counted from the end of the bags or bank, so it keeps its place when a bag is replaced by a larger one.
- **PIN-4** A pinned slot stays reserved while it is empty (Ghost Pin). The addon never puts another item there.
- **PIN-5** Outside combat, a pinned item cannot be dragged out of its slot. The player must unpin it first, or turn off **Block accidental dragging of pinned slots**.
- **PIN-6** The temporary unlock never releases pins, in any mode.
- **PIN-7** Pinned items that are out of place go back to their slots on every sort: bag pins when the bags are sorted (SORT-1), bank pins when the bank is sorted (BSORT-1). There is no separate button for it in the bag or bank window. `/li fixpins` (**Fix Pins**) does only this, without sorting, for the bags and the open bank. It does not run in combat.

### Pins and equipment

- **PIN-8** When a pinned item is unequipped, it goes back to its pinned slot. If another item is there, the two swap places.
- **PIN-9** When a pinned item is equipped and the item it replaces lands in the pinned slot, the pin passes to the replaced item. Swapping back passes the pin back. The slot is where the player looks for the other item.
- **PIN-10** If the replaced item already has a pin of its own, PIN-9 does not apply: both items keep their pins, and the replaced item goes back to its own slot.
- **PIN-11** If a pinned item is equipped and replaces nothing, it keeps its pin.
- **PIN-12** These rules cover all equipment, not only weapons, and only pins in the bags, not in the bank. Only the pin passes between items, never a lock.
- **PIN-13** No item is moved in combat. A return under PIN-8 waits for combat to end. Passing a pin under PIN-9 moves nothing, so it also works in combat.
- **PIN-14** An automatic return never interferes with the player. It waits while a slot is busy, the cursor holds something, a spell is waiting for a target, or the addon is sorting, selling or moving items. It gives up after about 5 seconds, and the next sort or Fix Pins still returns the item.

## 4. Sale protection

### What is protected

- **PROT-1** These are protected: locked items, pieces of equipment sets (Blizzard and ItemRack), quest items, and quantities kept under KEEP-1 and KEEP-2. The default essentials (Hearthstone, profession tools and similar) come already locked.
- **PROT-2** Equipment sets, quest items and default essentials can each be turned off in the settings. A lock in a disabled category does not protect.
- **PROT-3** Only the copy that belongs to an equipment set is protected, when the game tells which one it is. When it cannot be told, or while a sort is moving items, all copies are protected.
- **PROT-4** Protected items stay protected while they are being moved.

### What protection does

- **PROT-5** With a vendor open, right-clicking a protected item does not sell it.
- **PROT-6** If a protected item is sold anyway, the addon buys it back.
- **PROT-7** Trying to destroy a protected item closes the confirmation and returns the item to the bag.
- **PROT-8** Disenchanting a protected item is blocked, and the spell is cancelled. Helpful spells, oils and sharpening stones are not affected.
- **PROT-9** Each of PROT-5 to PROT-8 is on by default and can be turned off in the settings.
- **PROT-10** Protection does not stop the player from moving an item, and does not stop bank transfers.

### Temporary unlock

- **UNLOCK-1** It suspends sale, destruction and disenchant protection. Modes: **All**, **Quests** only, or **Protected** only (everything except quest items).
- **UNLOCK-2** It ends when the bags close.
- **UNLOCK-3** Auto-Sell still never sells protected items while it is on.

### Kept quantity

- **KEEP-1** A locked item can have a minimum quantity. That many units are protected, and the excess can be sold by hand.
- **KEEP-2** An Auto-Sell item can have a minimum quantity. That many units are protected, and only the excess is sold, splitting a stack when needed.

## 5. Scopes

- **SCOPE-1** Locks and Auto-Sell entries belong to the account or to one character. New entries use the scope chosen in the settings.
- **SCOPE-2** A lock in either scope wins over an Auto-Sell entry in the other scope.
- **SCOPE-3** Within one scope, an item is either locked or on the Auto-Sell list. Adding it to one removes it from the other.

## 6. Selling

- **SELL-1** The addon sells items on the Auto-Sell list and, if **Include Grey items** is on, greys.
- **SELL-2** It never sells protected units, items without a vendor price, or greys in a bag that the game's settings exclude from junk selling.
- **SELL-3** Selling starts when the player clicks the sell junk button (SELL-7) or uses `/li sell`. Selling when a vendor opens is optional and off by default.
- **SELL-4** Pieces of an equipment set cannot be added to the Auto-Sell list while set protection is on.
- **SELL-5** A pin does not stop a sale (CORE-1). The slot then stays reserved as a Ghost Pin.
- **SELL-6** Selling does not run in combat.
- **SELL-7** The addon's button covers the game's sell junk button, and the vendor window has no other sell button. A click sells everything in SELL-1, by the addon's settings and protections, without the game's confirmation. The number on it counts the slots to be sold, and its tooltip lists them with the total value. It looks available whenever there is something to sell, even with no greys. Right-click opens `/li`. Where the game does not show its button, `/li sell` remains.

## 7. Bag sort

### What moves

- **SORT-1** A sort first returns misplaced pinned items to their slots, then sorts the rest around them. An item already in its pinned slot never moves. If several stacks exist outside the slot, the largest one returns.
- **SORT-17** The item found in a pinned slot makes way for the pinned one. It is not put in a slot reserved for another item, or in a bag that does not accept it. If there is no room for that, the pinned item stays where it is.
- **SORT-18** A pinned slot whose item is not in the sorted bags is left as it is (PIN-4). A pinned item is never returned to or from the bank, the Reagent Bag (SORT-3) or a bag excluded from clean-up (SORT-4).
- **SORT-2** Locked items, quest items and equipment sets are sorted like any other item, and stay protected (PROT-4). There is no setting to hold them in place: pin them instead.
- **SORT-3** The Reagent Bag is ignored. Nothing goes in, comes out, merges or moves inside it. Reagents in other bags are sorted where they are.
- **SORT-4** Bags that the game's settings exclude from clean-up are ignored.
- **SORT-5** Profession bags (herbs, enchanting and similar) receive matching items from general bags. An item is never sent to a bag that does not accept it. A bag stored as an item only goes in general bags, whatever it holds.
- **SORT-19** If the game refuses to put an item in a bag, that bag is left out of the rest of the sort, and the player is told once. The same move is not tried again.
- **SORT-6** Partial stacks of the same item are merged. No item is lost or duplicated.

### Order

- **SORT-7** The sort always goes from the first backpack slot to the last bag slot. The game's right-to-left option is not followed.
- **SORT-8** Normal items follow this order: Hearthstone, essentials, equipment, consumables, reagents, recipes, quest items, containers, everything else.
- **SORT-9** With **Sort grey & Auto-Sell items into the last bag slots** off (default): normal items, then greys, then empty slots. Auto-Sell items are sorted as normal items.
- **SORT-10** With that setting on: normal items, then empty slots, then greys, then Auto-Sell items in the last slots.
- **SORT-11** For SORT-10, an item counts as "to sell" only if the addon would sell it. Fully protected items, items without a vendor price, and greys while selling greys is off are sorted as normal items.
- **SORT-12** A bag with a category filter set in the game receives matching items first. This can change the order above.
- **SORT-13** Sorting bags that are already sorted moves nothing.

### Running

- **SORT-14** A sort does not start in combat, with an item on the cursor, with a spell waiting for a target, or while the addon is moving or selling items. If combat or a spell interrupts it, it stops where it is and tells the player.
- **SORT-15** It runs from the game's bag clean-up button and from `/li sort`. The game's own sort function is not replaced, so other addons and macros that call it can still move pinned items.
- **SORT-16** There is no separate Shift + Sort mode. A normal sort already moves locked items, and returns and keeps pinned ones.

### Bank sort

- **BSORT-1** The bank has its own sort, with the same rules as the bag sort: misplaced pinned items return to their bank slots first, pinned slots stay reserved, and the rest is sorted around them (SORT-1, SORT-2, SORT-4 to SORT-8, SORT-12 to SORT-14, SORT-17, SORT-18).
- **BSORT-2** A sort only reorders its own side: the bank sort does not reorder the bags, and the bag sort does not reorder the bank. Items cross over only under BSORT-7.
- **BSORT-3** It goes from the first bank slot to the last. Greys come after the other items, and empty slots at the end. The setting of SORT-10 applies only to the bags.
- **BSORT-4** It runs from the game's bank clean-up button and from `/li sort bank`. It needs the bank open, and stops if the bank closes.
- **BSORT-5** The Warband bank is not covered. While it is shown, the clean-up button is the game's own, and a bag sort takes nothing from the bank.
- **BSORT-6** The filters and the clean-up exclusion set in a bank tab's settings are followed, as SORT-4 and SORT-12 do for bags.
- **BSORT-11** The bank is only what the bank window shows. On WoW: Forever that is its tabs, and the Keyring is not part of it: nothing is moved into or out of it, and its slots cannot be pinned.
- **BSORT-12** A profession bag placed in a bank slot only receives what it accepts (SORT-5). A reagent bag placed there is ignored, like the Reagent Bag (SORT-3).
- **BSORT-7** With the bank open, a sort first brings the items found in both places to its side: sorting the bank deposits the copies in the bags, and sorting the bags takes the copies in the bank. All copies move, as far as there is room, and the rest stays. The mode and bag filters of the bank bar do not apply.
- **BSORT-8** Under BSORT-7, a pinned item never leaves its side, whether it is in its pinned slot or out of place. Other copies of it do.
- **BSORT-9** Under BSORT-7, bags that a sort ignores (SORT-3, SORT-4, BSORT-6) take no part: nothing enters or leaves them, and an item found only there does not count as being on that side.
- **BSORT-10** If combat, a spell or closing the bank interrupts the transfer, the sort does not run.

## 8. Bank transfers

- **BANK-1** An item in its pinned bag slot is never deposited.
- **BANK-2** An item in its pinned bank slot is not withdrawn, unless the player chose that specific bank bag.
- **BANK-3** An item with a pin at the destination goes to its pinned slot when possible. Slots reserved for other items are not used (PIN-4).
- **BANK-4** **Match** moves the items that exist on both sides. **All** moves everything from the selected bags. Both can be limited to one bag.
- **BANK-5** Transfers do not run in combat.

## 9. Icons, tooltip and window

- **UI-1** The padlock, the equipment set icon and the Auto-Sell coin share the top-left corner. The pushpin has the bottom-left corner. The bank rule icon has the bottom-right corner.
- **UI-2** An item that is locked and pinned shows both icons, including with a vendor open or while disenchanting.
- **UI-3** The pushpin shows only in the pinned slot, not on other copies of the item. A Ghost Pin shows a faded item icon and the pushpin.
- **UI-4** Icons must not cover the stack count or the cooldown text.
- **UI-8** The icons alone show the state of a slot. The addon draws no colored frame or glow on it, so the item art and the game's own borders stay visible. The dimmed slot of a blocked item (PROT-5, PROT-8) is the exception.
- **UI-5** The tooltip has separate lines for sale protection and for the pin. Copies outside the pinned slot only show where the pin is.
- **UI-6** `/li` has the tabs **Protected**, **Pinned**, **Auto-Sell**, **Share** and **Settings**, in this order. **Pinned** lists every pinned item, locked or not. Dropping an item there pins the stack that was dragged.
- **UI-7** Every text exists in English and in Brazilian Portuguese.

## 10. Default shortcuts

| Action | Shortcut |
|---|---|
| Lock / unlock | `Alt + Left Click` |
| Pin / unpin | `Ctrl + Shift + Left Click` |
| Add to / remove from Auto-Sell | `Shift + Alt + Left Click` |

- **KEY-1** These defaults do not change without a decision recorded here.
- **KEY-2** Two actions must never offer the same shortcut.

## 11. Known limits

These are accepted. A fix is welcome, but the behavior is not a bug report on its own.

- **LIMIT-1** If a pinned item is equipped into an empty equipment slot and, within about 5 seconds, another item taken off lands in the pinned slot, that item takes the pin.
- **LIMIT-2** With separate bag windows, items sorted to the end are in the last bag's window, which may appear above the backpack.
- **LIMIT-3** Baganator shows one icon per corner, so another of its icons can hide the padlock or the pushpin.
- **LIMIT-4** In Baganator the addon cannot block the click that sells an item, so PROT-5 depends on the buyback (PROT-6).

## 12. Open questions

Nothing here is decided. Do not change these behaviors before a rule is added above.

- **OPEN-1** Should the bank bar's transfers also ignore the Reagent Bag, as the sort does (SORT-3)? Today they can take items from it and try to put items in it.
- **OPEN-2** Should the bank's **Rules** mode stay? The README offers it, but the addon switches it back to **Match** at every login, and the mode button only alternates **Match** and **All**.
