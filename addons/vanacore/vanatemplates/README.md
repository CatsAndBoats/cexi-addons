# VanaTemplates

Starting points for a UI of your own, made to be copied and changed. The first template, **fullui**, takes the place of
the game's main menu, macro bar and inventory. It's basic on purpose. It needs VanaCore 0.9.109 or newer.

Load it with `/addon load vanatemplates`. The template comes on as it loads: `/vanatemplates off` gives the game's own
interface back.

| | |
|---|---|
| **Main menu** | Opens with your own menu key (`-`) or controller button. Anything not remade opens the game's own screen, and backing out of that comes back to this menu |
| **Macro bar** | Up while Ctrl or Alt is held, with your macros' names. The keys run the macros as before |
| **Inventory** | Every bag in one window: use, equip, move, drop, search, and `+` for Auto sort and the rest of the options |

| Keys | Controller | |
|---|---|---|
| Arrows | D-pad or left stick | Move the cursor |
| Enter, Escape | Your confirm and cancel | Choose, back |
| Left and Right, or Page Up and Down | LB, RB | Next bag |
| `+` | Your button for the game's `+` | In the inventory, Options: Auto sort, the order and which kinds are shown |
| `S`, `F` | | Change the order, or which kinds are shown |

## Commands

| | |
|---|---|
| `/vanatemplates` | What's on, and the templates there are |
| `/vanatemplates on`, `off` | The template, or the game's own interface |
| `/vanatemplates <name>` | Use that template |
| `/vanatemplates example <name>` | Open an example, or close it |

## Examples

Small windows that each show one job, to copy into your own. They work with a template or without.

| Example | |
|---|---|
| `treasure` | The treasure pool: time left, the highest lot, Lot and Pass on each item, **Pass all** and Lot all |
| `autosort` | One button stacks every bag on you, and the item lists go by type, A to Z or the game's order |
| `submenus` | Sub menus of your own that stay side by side in one window |
| `gamemenus` | The game's own sub menus (Magic, Party, Config, the lists' Options and more) drawn your way. The keys still work them |
| `menunames` | The names of the game's menus that are open, for hiding, reading or pressing them |

**[GUIDE.md](GUIDE.md)** has a recipe for each kind of thing you'd build, with the calls it takes.

## Making your own

1. Copy `templates\fullui` to `templates\<your name>`, and change `templates.fullui` to `templates.<your name>` in its files.
2. `/addon reload vanatemplates`, then `/vanatemplates <your name>`.
3. Start with `style.lua` (colours and sizes) and `menu.lua` (what's in the menu). `/addon reload vanatemplates` shows a change.

**To keep your work, make it an addon of its own:** installing a newer VanaTemplates replaces this folder. Copy
`addons\vanacore\vanatemplates` to `addons\vanacore\<your addon>`, rename `vanatemplates.lua` to `<your addon>.lua`, and
change every `vanatemplates` in its files to your addon's name. Load one of the two at a time.

A template is a `main.lua` that returns four functions: `start()`, `stop()`, `frame()` (once a frame) and
`key(key, state)` (true keeps the key from the game).

| In `lib\` | For |
|---|---|
| `gamemenu.lua` | The game's main menu, hidden but working: when it's up, closing it, opening the game's own screens |
| `macros.lua` | The macros' names and lines, and which bar is up |
| `items.lua` | The bags, and use, equip, move, drop, stack and the lists' order |
| `treasure.lua` | The treasure pool, and lot and pass |
| `send.lua` | Sending to the server, one packet a second at most |
| `keys.lua` | The keyboard and the controller |

## Good to know

- Auto sort puts part stacks together in the bag itself. The order and the filter change only the list on the screen.
- Items in the Mog House's storage can be looked at. Moving them is still done in the game's own menus.
- Equip and Use go by the item's name, so with two of the same name the game picks which.
- Moving, dropping, stacking, lotting and passing send the same packets the game's own menus do, only when you choose
  them, and one a second at most.
- Shops, trades, the auction house, delivery box and NPCs keep the game's own windows.
- If a template breaks, it turns itself off and the game's menus come back.
