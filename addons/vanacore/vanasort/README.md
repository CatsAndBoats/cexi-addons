# VanaSort

The game's own lists in your order, in a window opened with `/vanasort` or `/sort`.

Each tab is a page with its own switch. Only Items is on to begin with, since the other lists may be in an order you made
with the game's own Rearrange. That order is kept, and is back when you switch the page off.

| Page | Sorted by |
|---|---|
| **Items** | Item type, equipment slot, rarity, level, auction house category or name |
| **Magic** | Magic skill, element, level, MP cost or name |
| **Trusts** | Role, job, newest or oldest first, or name |
| **Abilities** | Your main job's first, level, recast or name. Weapon skills, job abilities, pet commands and traits |
| **Main Menu** | The game's order, A to Z, or your own, and a switch for each button that hides it. Your own buttons are placed among them |
| **Action Menu** | The same for the commands of the menu you get on a target, and your own buttons placed among them |

- **Then by** any other of the page's orders, for what ties, and last A to Z or the game's own order.
- **Your own order of types.** Item types, magic skills and trust roles: drag them, or use the arrows.
- **Your own categories.** Any items you pick, together under a name of yours (Items page, below).
- **Preview.** Your own bags, magic, trusts and abilities in the order you've picked, before you open them in the game.

A list takes a new order the next time you open it, or with the **Sort now** button beside the X while it's open. Only how
the lists are shown changes: nothing is sent to the server and no item moves from its slot.

While the Main Menu page is on, the game's two pages are one list, as with VanaCore's Single Main Menu. One button at
least has to stay. The Action Menu shows only the commands that fit what you target, in the order you've picked; the
buttons you add to it in /vana > Game Options > Menus are placed there too. While the Items page is on, its order goes
before VanaCore's own *Inventory sort order*.

**Minimise** (the button beside the X, or `/vanasort mini`) puts the window away as a small icon that stays on the
screen: click it to open VanaSort again, or drag it anywhere. It's still there after a reload or the next login, until you
open the window from it or close the window with the X.

**Settings** (the gear beside the X):

- **Minimised icon:** its picture, the picture's colour and size, its background (on or off, its colour and opacity), round
  or a rounded square, the glowing ring round it, how see-through it is, and **Put it back** to return it to the right
  edge of the screen. A preview shows it as you change it.
- **Main menu:** a VanaSort button in the game's own main menu, after its buttons, that opens this window. Its name is
  yours to change (letters, digits and spaces, as many as fit on the button; VanaSort when it's left empty). With *Sort my
  main menu* on, it's in the Main Menu tab's list too: drag it where you want it, or use its switch to take it out. It
  needs a VanaCore with menu buttons.

## Your own categories

On the Items page, **New category** makes one. Name it, then put items in it: search for them on its page, or right-click
an item in the preview and pick the category. The same menu takes an item out again, or starts a new category with it.

An item is in one category at most, and in it it's out of its own type. Its pen opens a category again, and the bin there
deletes it, which puts its items back in their own types.

- **Sorted by item type,** a category has its own place among the types: drag it, or use its arrows.
- **Sorted by anything else,** your categories come first, in the order you put them, and the rest after them.
- **In a category,** items go by the page's other orders.

Categories are shared by all your characters. There can be 50.

## Commands

`<page>` is `items`, `magic`, `trusts`, `abilities`, `menu` or `action`.

| | |
|---|---|
| `/vanasort`, or `/sort` | The window on or off. `/sort` works for all of these |
| `/vanasort mini` | The window minimised to its icon, or back |
| `/vanasort now` | Sorts the bag, Magic or Abilities list that's open, as the button beside the X does |
| `/vanasort <page>` | The window at that page |
| `/vanasort <page> on`, `off` | Your order for it, or the game's |
| `/vanasort <page> by <order>` | What it's sorted by; `/vanasort <page> orders` lists them |
| `/vanasort <page> then <order>` | The same but `name`, for what ties; or `none` |
| `/vanasort menu hide <button>`, `show <button>` | One main menu button; `/vanasort menu buttons` lists them |
| `/vanasort action hide <command>`, `show <command>` | One Action Menu command; `/vanasort action buttons` lists them |
| `/vanasort status` | What each is sorted by now |

## What it needs

A VanaCore newer than 0.9.55, the first with `vana.sort`. On an older one the window and the previews work, and the game's
lists stay as they are. It needs nothing from the server.

**Rarity** is the game's two flags: Rare/Ex first, then Rare, then Ex, then the rest. **A trust's role** goes by its main
job on CatsEyeXI's server (`trusts.lua`, written by `tools/make_vanasort_trusts.py`), so one that fights unlike its job is
under its job's role.

Item types, levels and the rest come from VanaCore's game data. The first load reads all of the items, over a couple of
seconds, and keeps what it needs in `settings\addons\vanasort\items.txt`; after that it's read from there, until
VanaCore brings newer data. That data is CatsEyeXI's, or retail's when you play there. Each item you have is looked up in
your own game's files too, and what they say goes first, so names, levels and slots are right on any server. The types lean on the
client's own item data; some (food, scrolls, materials, ninja tools) go by CatsEyeXI's auction house categories, so
another server's own items may be under *Everything else*.

## Files

`vanasort.lua` is the settings, what's handed to VanaCore, and the commands; `views.lua` the window, `icon.lua` its minimised icon, `settings.lua` the Settings page. `order.lua` and
`items.lua` are the bags' orders and index, `categories.lua` and `catviews.lua` the player's own categories and their
page, `lists.lua` and `trusts.lua` magic, trusts and abilities, `mainmenu.lua` the main menu and Action Menu. `ui.lua` is the family's drawing kit and `gfx.lua` the Vana addons' window and controls (both written by
`tools/make_ui.py`). `tools/vanasort_test.lua` runs it all outside the game:

```
luajit tools/vanasort_test.lua <VanaCore>\addons\vanacore\libs\gamedata
```
