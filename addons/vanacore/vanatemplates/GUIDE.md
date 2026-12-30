# Building a UI from these

Say what you want, find it below, copy the file it names, change how it looks. Everything runs in Lua: after a change,
`/addon reload vanatemplates`.

VanaCore's own docs have every call: [the game's interface](https://github.com/CatsAndBoats/VanaCore/blob/main/docs/addons/07-game-interface.md),
[game data](https://github.com/CatsAndBoats/VanaCore/blob/main/docs/addons/04-game-data.md),
[drawing](https://github.com/CatsAndBoats/VanaCore/blob/main/docs/addons/06-drawing.md) and
[the whole list](https://github.com/CatsAndBoats/VanaCore/blob/main/docs/addons/15-api-reference.md).

## Pick the way first

| | When | Start from |
|---|---|---|
| **1. Reskin the game's menu** | The menu is fine, its look isn't. The game keeps doing the work, and the keys and controller work it already | `examples\gamemenus.lua` |
| **2. Your own window, the game's functions** | You want it laid out another way, or several menus made one | `examples\treasure.lua`, `autosort.lua`, `submenus.lua`, `templates\fullui\bag.lua` |
| **3. Open the game's screen** | Not worth remaking | `gamemenu.open('equipment')` |

Try 1 before 2: it's less to write and there's nothing to send to the server.

## Recipes

| I want | Do this |
|---|---|
| One more of the game's menus with my look | Add its name to `MENUS` in `examples\gamemenus.lua` |
| A menu's name, and its rows' numbers | `/vanatemplates example menunames`, then open the menu in the game |
| A button that presses a row in the game's menu | `vana.gameui.press('prty1', 2)`. It gives false while the menu is still opening: try again the next frame |
| Pass all, lot all | `treasure.pass_all()`, `treasure.lot_all()` from `lib\treasure.lua` |
| Auto sort | `items.stack_all()` puts the stacks together, `items.order('kind')` or `items.order('name')` sets the order of the game's lists |
| Use, equip, move or drop an item | `items.actions(item)` gives what can be done, each with a label and an `act()` |
| Options on `+`, as the game's lists have | `option_list()` in `templates\fullui\bag.lua`: a line there is one more option |
| A sub menu | A line in `MENU` in `examples\submenus.lua` |
| Cast, use an ability, target, emote | `vana.chat.run('/ma "Cure" <me>')`: the same as typing it |
| A line in the full UI's main menu | A line in `ENTRIES` in `templates\fullui\menu.lua`: `open`, `view` or `run` |
| Macro names on Ctrl or Alt | `macros.held()` and `macros.name('ctrl', 1)`, as `templates\fullui\macrobar.lua` |
| Hide something of the game's | `vana.gameui.hide('macro_bar')`, and `vana.gameui.show('macro_bar')` when you're done |
| Other colours and sizes | `templates\fullui\style.lua` |

## An example's shape

One file in `examples\` that returns a table. `/vanatemplates example <file name>` opens it.

```lua
local style = require('templates.fullui.style')
local example = { title = 'Mine' }

function example.draw(open)      -- once a frame. `open` gives the window its close button
    style.window('example_mine', example.title, { width = 300, x = 60, y = 480 }, function ()
        if vana.imgui.Button('Wave') then vana.chat.run('/wave') end
    end, open)
end

function example.open() end      -- both can be left out: when it's opened, and when it's closed
function example.close() end     -- give back anything hidden here

return example
```

To make it part of a template, call its `draw` from the template's `frame()`, or open it from a menu line with
`run = '/vanatemplates example mine'`.

## Some of the game's menus

| Name | Menu | Name | Menu |
|---|---|---|---|
| `menuwind`, `socialme` | Main menu, page 1 and 2 | `itmsortw`, `itmsort2` | Item lists' Options (Auto, Manual) |
| `mgcmenu` | Magic | `mgcsortw`, `abisortw` | Magic's and Abilities' Options |
| `abimenu` | Abilities | `sortyn` | The Yes and No that Auto asks |
| `prty1` | Party | `configwi` | Config |
| `statcom2` | Status | `searchma` | Search |
| `missionm` | Missions | `region` | Region Info |
| `cmbmenu` | Synthesis | `mogcont` | Mog House |
| `playermo` | Action Menu | `inventor` | Item list |

A list of items (`inventor`, `magic`, `ability`) has no labels on its rows: its text is in `window.lines`.

## Rules worth keeping

- **Never send packets yourself.** `send.now` and `send.later` (`lib\send.lua`) keep them a second apart. The server can
  log a player out for stacking too fast.
- **Look again before you send.** An item can move, or the pool slot can hold something else, by the time it's its turn.
  `lib\treasure.lua` shows how.
- **Ask first** for what can't be undone: dropping, lotting, passing.
- **Send only when the player presses something.** Nothing here plays the game by itself.
- **Give back what you hide**, in `example.close()` or the template's `stop()`.
- **Text to and from the game is Shift-JIS.** `vana.encoding.from_shift_jis` to draw it, `to_shift_jis` to run it.
- **Call `imgui.End()` and `EndChild()` always**, whatever `Begin` gave. `style.window` does it for you.
- **Only read what you need each frame.** Bags are read four times a second in `bag.lua`, not every frame.
