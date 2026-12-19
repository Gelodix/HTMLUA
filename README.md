# HTMLUA
This project aims to simplify the creation of multi-pages UIs with [Basalt](https://github.com/Pyroxenium/Basalt2/tree/basalt2.5) on CC: Tweaked.

Your pages are described in a template, your logic is written in Lua functions, and HTMLUA handles building the Basalt elements, switching between pages and handling forms. 

## Requirements

- CC: Tweaked
- Basalt 2.5

## Installation

Copy `htmlua.lua` and the `htmlua_files` folder into the same directory.

An auto-installer is planned in the futur.

## Simple example

`template.htmlua`:

```lua
{
    pages = {
        {
            name = "HomePage",
            type = "page",
            content = {
                {
                    name = "HomeLabel",
                    text = "Hello world!",
                    type = "label",
                    position = {x = 2, y = 2},
                },
                {
                    name = "HomeButton",
                    text = "Get info",
                    type = "button",
                    position = {x = 2, y = 4},
                    size = {x = 12, y = 3},
                    onClick = {"redirect", "InfoPage"},
                },
            },
        },
        {
            name = "InfoPage",
            type = "page",
            content = {
                {
                    type = "label",
                    text = "Lorem ipsum dolor sit amet,",
                    position = {x = 2, y = 2},
                },
                {
                    type = "label",
                    text = "consectetur adipiscing elit,",
                    position = {x = 2, y = 3},
                },
                {
                    type = "label",
                    text = "sed do eiusmod tempor incididunt",
                    position = {x = 2, y = 4},
                },
                {
                    type = "label",
                    text = "ut labore et dolore magna aliqua.",
                    position = {x = 2, y = 5},
                },
                {
                    type = "button",
                    text = "Exit",
                    position = {x = 2, y = 7},
                    size = {x = 6, y = 3},
                    onClick = "exit",
                },
            },
        },
    },
    default_page = "HomePage",
}
```

`main.lua`:

```lua
local HTMLUA = require("htmlua")

local manager = HTMLUA.newPageManager("template.htmlua")

local built, message = manager:build()

if not built then
    error(message, 0)
end

manager:run()
```

In this example, the page manager builds every page and its elements, and binds functions to the events for which they are specified. It then shows the Home page, which is the default one, and hides all the other pages.

## Using another Basalt location

By default, HTMLUA looks for a Basalt install in the execution folder. If Basalt is located somewhere else, give your instance to HTMLUA before  calling  `HTMLUA.newPageManager`:

```lua
local basalt = require("lib.basalt")
HTMLUA.setBasalt(basalt)
```

Your program and HTMLUA must use the same Basalt instance.

## Template format

A template is a Lua table. It can be stored as a file or passed directly to `newPageManager`.

A template file only contains the table without `return` at the end. The file is read with `textutils.unserialize`, so it cannot use variables or functions. Functions are referenced [by name](#functions).

|Field|Description|
|---|---|
|`default_page`|Name of the page to show after `build`|
|`pages`|List of pages|
|`style`|Optional. Colors shared by types and classes of elements. See [Style](#style)|

Each page must have a unique `name` and should have the type `page`.

### Common fields

Every element and container accepts the following fields. Only `type` is always required.

|Field|Description|
|---|---|
|`type`|Type of the element|
|`name`|Name used to find the element|
|`text`|Text of the element. A `label` or a button can use [state values](#state)|
|`position`|`{x = 1, y = 1}`, relative to the parent|
|`size`|`{x = width, y = height}`|
|`foreground`|Text color: a `colors` API name like `"red"`|
|`background`|Background color: a `colors` API name like `"black"`|
|`class`|Name of a class of the [style](#style) section|
|`onClick`|[Action](#functions) run on click|

To catch spelling mistakes, an unknown field will make `build` fail.

### Style

The `style` field of the template allow to define colors of elements only once and centralize every color definition in a single field of the template:

```lua
{
    default_page = "home",
    style = {
        types = {
            button = {foreground = "white", background = "gray"},
        },
        classes = {
            danger = {foreground = "white", background = "red"},
            safe = {foreground = "white", background = "lime"},
        },
    },
    pages = {
        {
            name = "home",
            type = "page",
            content = {
                {type = "button", text = "open", onClick = {"redirect", "other"}},
                {type = "button", text = "delete", class = "danger", onClick = "delete"},
            },
        },
    },
}
```

|Field|Description|
|---|---|
|`types`|Define the colors of element or container by their type|
|`classes`|Define the colors of element or container by their class field|

For each color, the first value found is used:

1. the field written in the element field;
2. the rule of its `class`;
3. the rule of its `type`;
4. the default color of its type.

Each field is looked up on its own, a class with only `background` leaves the `foreground` to the type.

An element can only have one class. A class can be used on any type of element or container.
A template without `style` work as before.

`build` fails and names the faulty rule if:

- `style` is not a table, or contains something else than `types` and `classes`;
- `types` names an unknown type;
- a rule is not a table, has another field than `foreground` or `background`, or an unknown color;
- an element has a `class` that is not in `classes`, even if the template has no `style`.

### Containers

Containers hold other elements listed in their `content` field. Positions are relative to the container and containers can be interlocked.

|Type|Description|
|---|---|
|`page`|A full page. Without `size`, it takes the size of its parent|
|`container`|Groups elements to organize a page|
|`form`|A container that collects and checks [user inputs](#forms)| 

A `container` or a `form` without `size` gets the default size of a Basalt frame.
So you might want to define it.

|Field|Description|
|---|---|
|`onShow`|[Action](#functions) run when it becomes visible: page change (including the default page at build)  or `element:show()`|
|`onHide`|[Action](#functions) run when it stop being visible|

A hidden container is not notified when its page is shown.

### Scrolling

A `page`, a `container` or a `form` taller than its content area does not scroll by default. The part outside is cut.

|Field|Description|
|---|---|
|`scrollable`|`boolean`; the user can scroll the content with the mouse wheel or the scrollbar|
|`scrollbar`|`"auto"` (default) shows the bar only when the content overflows, `"always"` or `"hidden"`|

```lua
{type = "container", position = {x = 2, y = 2}, size = {x = 30, y = 10}, scrollable = true, content = {...}}
```

THe container that scrolls is the one that holds the content, not the tall element inside. To scroll a long page, make the `page` scrollable.

In a scrollable form, `Tab` scrolls to the focused input.

### Elements

|Type|Description|
|---|---|
|`label`| A simple text element|
|`paragraph`|A text that wraps by itself and fits the width of its parent.|
|`button`| A button, blue by default|
|`input`|A text field|
|`number`|A field for numbers|
|`checkbox`|A box that can be checked|
|`dropdown`|A closed list that can be opened to choose an item|
|`list`|A list of items, shown entirely|
|`progressBar`|A bar filled in proportion to a value. See [Progress Bar](#progress-bar)|
|`confirmFormButton`|A button that submits its form, green by default|
|`tableEditor`|Browses and edits a Lua table. See [Table editor](#table-editor)|
|`dataTable`|A searchable and editable table of records. See [Data table](#data-table)|

`input` accepts the following fields:

|Field|Description|
|---|---|
|`inputType`|`"password"` hides the characters. Leave it empty or remove it for a normal field. Other values are rejected.|
|`pattern`| A [Lua pattern](https://www.lua.org/manual/5.4/manual.html#6.4.1), each typed character must match it.|
|`maxLength`|Maximum number of characters|
|`onEnter`|Action to run when Enter is pressed|
|`onChange`|Action to run when the value changes|
|`inForm`|`boolean`; inForm = false keeps the input out of its form|
|`required`|`boolean`: the input must be filled for the form to be accepted|

`inputType` and `pattern` are ignored when they are empty strings.

`number` accepts the following fields:

|Field|Description|
|---|---|
|`decimals`|Maximum number of decimals. `0` for integer, `nil` or no field for no limit |
|`min`, `max`|Bounds applied by the arrows and the mouse wheel. They do not limit the typed value except if `min` is equal or greater than 0, then the type value can't be negative. They are also checked by `form:check()`|
|`step`|Amount added by the arrows and the mouse wheel, `1` by default|
|`maxLength`, `onEnter`, `onChange`, `inForm`|Like `input`|
|`required`|Like `input`|

The up and down arrows and the mouse wheel change the value by `step` when focused.
On an empty field, they start from 0.

`checkbox` accepts the following fields:

|Field|Description|
|---|---|
|`checked`|`boolean`, default state when building the pages|
|`onChange`, `inForm`|Like `input`|
|`required`|Like `input`. A `checkbox` must be checked|

`dropdown` and `list` accept the following fields:

|Field|Description|
|---|---|
|`items`|List of items. Each item is a string, or `{text = "Text", value = "value"}`. Values must be unique. Without a value, the text is the value.|
|`selected`|The **value** of the item selected at the start|
|`onChange`|Action to run when the selection changes|
|`onSelect`|Action to run when the user clicks an item or presses Enter|
|`inForm`|Like `input`|
|`required`|Like `input`|
|`rowColors`|List of background colors given to the lines in turn, like `{"black", "gray"}`|

A `dropdown` shows its `text` while nothing is selected. It only accepts `size.x`: its height follows its items.
A `list` does not accept `text`.

An item can also have `foreground`, `background`, `selectedForeground` and `selectedBackground` (color names) to color its line.

`rowColors` alternates the backgrounds of the lines, to make a long list easier to read:

```lua
{type = "list", name = "machines", size = {x = 20, y = 8}, rowColors = {"black", "gray"}, items = {"Press", "Furnace", "Mixer"}}
```

`paragraph` accepts the following fields:

|Field|Description|
|---|---|
|`margin`|Empty cells kept on the left, the top and the right. `1` by default, `0` for none.|

Unlike a `label`, a `paragraph` wraps its text on several lines. Without `position`, it starts at `margin` from the top left. Without `size.x`, its width goes to the right margin of its parent. Its height follows the number of line, unless `size.y` is given: the extra lines are then cut. A `\n` in the text starts a new line.

A `paragraph` can display [state values](#state) and its height follows the new text.

> The width is computed when the pages are built. It does not follow a later resize of the parent.
>
> A text longer than the page runs below the bottom. Set `size.y to cut it or make the page [scrollable](#scrolling)

#### Progress bar

`progressBar` shows how full something is.

```lua
{type = "progressBar", name = "progress", position = {x = 2, y = 3}, size = {x = 30, y = 1}, state = "progress", max = 100, barColor = "orange", showPercentage = true}
```
|Field|Description|
|---|---|
|`value`|Value at the start, `0` by default|
|`max`|Value that fills the bar, `100` by default. It must be above 0|
|`state`|Key of a [state](#state) value: the bar follows it. Can't be used with `value`|
|`barColor`|Color name of the filled part, `lime` by default|
|`direction`|`"right"` (default), `"left"`, `"up"` or `"down"`: the side which towards the bar fills|
|`showPercentage`|`boolean`, shows the percentage in the middle of the bar|

`foreground`, `background`, `position`, `size` and `onClick` work like on any other elements. `background` is used for the empty part, gray by default. A `progressBar` has no `text`, and the template is rejected if it has one.

With `state`, the bar is update each time `setState` update the key. A missing value or one that is not a number empties the bar. The bar follow the [refresh delay](#refresh-delay) like the state texts.

Without `state`, change the bar from lua:

```lua
local bar = manager:find("progress")
bar:setValue(50)
bar:getValue()
```

> The percentage is the part of `max` that is filled, not the value.

#### Disabling

`button`, `confirmFormButton`, `input`, `number`, `checkbox`, `dropdown` and `list` accept the following field:

|Field|Description|
|---|---|
|`enabled`|`boolean`, `true` by default. A disabled element is greyed out and ignores the mouse and the keyboard.|

Tab skips disabled inputs. THeyr value can still be changed from lua.

> A disabled input stays in its form: if it is `required` and empty, the form can't be accepted

#### Values

Inputs have a value, read with `element:getValue()` and updated with `element:setValue(value)`.

|Type|Value|
|---|---|
|`input`|`string`|
|`number`|`number`, or `nil` if the field is empty|
|`checkbox`|`boolean`|
|`dropdown`, `list`|Value of the selected item, or `nil`|

`setValue` does not run `onChange`. It throws an error if a `number` receives something else than a number or `nil`, a `checkbox` receive something else than a boolean, or if no item of a `dropdown` or a `list` has this value.

## Functions

### Actions

An action is the name of a function, optionally followed by arguments:

```lua
onClick = "exit"
onClick = {"redirect", "loginPage"}
onClick = {"hello", "world", "cyan"}
```

### Built-in functions

These are ready-made functions usable in a template.

|Action|Description|
|---|---|
|`{"redirect", "pageName"}`|Shows the page with the mentioned name|
|`"exit"`|Stops the Basalt event loop|
|`"formConfirm"`|Default `confirmFunction` of forms. Runs `form:check()`|
|`{"filter", "name"}`|Filters a `list`, a `dropdown` or a `dataTable` with the value of the input|
|`{"confirm", "message", "functionName", ...}`|Asks the question, then runs the function if the answer is Yes|
|`{"toast", "message", "level"}`|Shows a notification. `level`: `"success"`, `"error"`, `"warning"`, `"info"` or nothing|

### Custom functions

You can either pass your functions to `newPageManager`:

```lua
local manager = HTMLUA.newPageManager("template.htmlua", {
    hello = function(manager, element, who, color)
        element:setText(("Hello %s!"):format(who))
        element.basaltElement:setForeground(colors[color])
    end,
})
```

Or add them with `addFunction`:

```lua
manager:addFunction("hello", function(manager, element, who, color)
    element:setText(("Hello %s!"):format(who))
    element.basaltElement:setForeground(colors[color])
end)
```

Every function receives the `pageManager`, the `element` that triggered the action and the arguments written in the template.

All functions must be added before `build`, which fails if the template uses an unknown function name. A custom function named like a built-in function overwrites it.

## State

The manager keeps a state: values identified by a key, that texts can display.

A `label`, a `paragraph`, a `button` or a `confirmFormButton` accepts a list as `text`: a format followed by state keys.

```lua
{type = "label", text = {"Hello %s, you have %s messages", "user", "messageCount"}}
```

```lua
manager:setState("user", "John"):setState("messageCount", 4)
```

Each `%s` or `%d` gets replaced by the value of the matching key. `%d` rounds a number to the nearest integer. A missing value is shown as empty. Use `%%` to write a `%`. No other format is supported, and the number of `%s` must match the number of keys.

`setState` can be used before or after `build`. It updates the elements that display the key. An element that is not shown (hidden, or on another page) is updated when it is shown again, so its `getText()` can be outdated until then.

> Always change the state with `setState`: writing in `manager.state` directly does not update the display.
>
> `element:setText` on a state text is overwritten by the next refresh.

### Refresh delay

By default, `setState` redraws the texts at once. If a state changes very often (see [Background tasks](#background-tasks)), delay the redrawing with `manager:setRefreshDelay(1)`.

The value of `getState` changes at once. With a delay, the texts are update a tmost once per delay, the first change is drawn immediately, the following one are grouped and drawn at the end of the delay. Every change made during the delay is displayed together, and an element that uses several changed keys is redrawn only once. `manager:setRefreshDelay(0)` goes back to the default behavior. The delay applies to all the state texts of the manager.

Some changes must stay reactive. Give `true` as third argument of `setState` to redraw at one, ignoring the delay.

The other changes keep following the delay. Without a delay, the third argument has no effect.

## Background tasks

`manager:every` and `manager:onEvent` run a function without  waiting for a click. They can be used once the pages are built, and run in the Basalt loop: the program must run `manager:run()` for them to work.

```lua
manager:addFunction("tick", function(manager)
    manager:setState("seconds", (manager:getState("seconds") or 0) + 1)
end)
:addFunction("onRedstone", function(manager)
    manager:toast("Redstone signal updated")
end)

local built, message = manager:build()
if not built then error(message, 0) end

manager:every(1, "tick")
manager:onEvent("redstone", "onRedstone")
manager:run()
```

The function are the ones given to `addFunction`, like for the actions of a template.
They receive the manager, then `nil` (there is no element), then the arguments of the event for `onEvent`.

|Method|Description|
|---|---|
|`manager:every(seconds, functioName, stopOnError)`|Calls the function every `seconds`. The first call comes after the first delay|
|`manager:onEvent(eventName, functioName, stopOnError)`|Calls the function each time the event is received, for exemple `"redstone"` or `"rednet_message"`|

Both return a task. `task.stop()` ends it: the task stops at its next wake up, which is the next delay for `every` and the next event for `onEvent`.

If the function throwns an error, a red toast shows `name: message` and the task keeps running. With `stopOnError` = true, the toast is shown and the task ends. Any value other than a boolean or `nil` throws an error.

## Forms

A form collects values from its `inputs` elements, checks them, and then runs an action.

|Field|Description|
|---|---|
|`confirmFunction`| Action that checks the values. If absent, `formConfirm` is used.|
|`onConfirm`| Action to run if the form is accepted|
|`messageLabel`|Name of an element of the form used to display messages, mainly when the values are refused|
|`clearOnConfirm`|`boolean`; empties the inputs after `onConfirm` when the form is accepted. The message is kept|

The form is submitted when the user clicks a `confirmFormButton` or presses Enter in an `input` or `number` inside the form.

Every inputs inside a form joins it, unless it has `inForm = false`. Inpurs in a form need a unique name.

### Example

```lua
{
    pages = {
        {
            name = "loginPage",
            type = "page",
            position = {x = 1, y = 1},
            size = {x = 51, y = 19},
            content = {
                {
                    name = "loginForm",
                    type = "form",
                    position = {x = 6, y = 2},
                    size = {x = 41, y = 17},
                    confirmFunction = {"loginConfirm"},
                    onConfirm = {"redirect", "homePage"},
                    messageLabel = "messageLoginLabel",
                    content = {
                        {
                            name = "nameLoginLabel",
                            type = "label",
                            text = "Name:",
                            position = {x = 6, y = 2},
                        },
                        {
                            name = "nameLoginInput",
                            type = "input",
                            inputType = "",
                            pattern = "",
                            text = "",
                            position = {x = 6, y = 3},
                            size = {x = 31, y = 1},
                        },
                        {
                            name = "passwordLoginLabel",
                            type = "label",
                            text = "Password:",
                            position = {x = 6, y = 5},
                        },
                        {
                            name = "passwordLoginInput",
                            type = "input",
                            inputType = "password",
                            pattern = "",
                            text = "",
                            position = {x = 6, y = 6},
                            size = {x = 31, y = 1},
                        },
                        {
                            name = "messageLoginLabel",
                            type = "label",
                            text = "",
                            position = {x = 6, y = 10},
                        },
                        {
                            name = "loginButton",
                            type = "confirmFormButton",
                            text = "Login",
                            position = {x = 6, y = 13},
                            size = {x = 31, y = 3},
                        },
                    },
                },
            },
        },
        {
            name = "homePage",
            type = "page",
            content = {
                {
                    name = "home page label",
                    type = "label",
                    text = "Home page",
                    position = {x = 2, y = 2},
                },
                {
                    name = "logout button",
                    type = "button",
                    text = "Log out",
                    position = {x = 2, y = 4},
                    size = {x = 9, y = 3},
                    onClick = {"redirect", "loginPage"},
                },
            },
        },
    },
    default_page = "loginPage",
}
```

`main.lua`:

```lua
local HTMLUA = require("htmlua")

local manager = HTMLUA.newPageManager("template.htmlua")

local CREDENTIALS = {
    Root = "root",
    Gelo = "1234",
    Guest = "",
}

manager:addFunction("loginConfirm", function(_, _, values)
    if values.nameLoginInput == "" then
        return false, "Name is required"
    end
    if CREDENTIALS[values.nameLoginInput] ~= values.passwordLoginInput then
        return false, "Invalid credentials"
    end
    return true
end)

local built, message = manager:build()

if not built then
    error(message, 0)
end

manager:run()
```

`confirmFunction` receives `manager`, `form`, `values`, then the arguments written in the template. `value` is a table with the value of each `input` inside the form indexed by the inputs names.

It must return :
- `true` to validate the form.
- `false, message` to refuse it.

> A function that returns nothing refuses the form.

> A custom `confirmFunction` replace the default check. Call `form:check()` in it to keep the use of `required`, `min` and `max`.

The returned message is written in `messageLabel`, even when the form is accepted. Without a message, the label is cleared.


`onConfirm` receives `manager`, `form`, then the arguments written in the template.

> The example above is only for demonstration. A clear password written in a program can be read by anyone who has access to the file.

## Table editor

A `tableEditor` element allows the user to browse and edit a LUA table like a program's settings. It shows one level on the table at a time, and works with the mouse and the keyboard.

The editor works on a copy: the table you give is never modified. It does not write any file either, saving is done by your `onSave` function.

```lua
{
    name = "editor",
    type = "tableEditor",
    title = "Settings",
    data = "getSettings",
    defaults = "getDefaults",
    schema = "getSchema",
    onSave = "saveSettings",
    onClose = "exit",
}
```

|Field|Description|
|---|---|
|`data`|Required. Name of a function returning the table to edit|
|`defaults`|Name of a function returning the default values|
|`schema`|Name of a function returning the [schema](#schema)|
|`onSave`|[Action](#functions) run by **Save**. Without it, the button is hidden|
|`validate`|[Action](#functions) checking the whole table before `onSave`|
|`onClose`|[Action](#functions) run by **Back** on the first level|
|`title`|Text shown in front of the path|

Without `size`, the editor fill its parent. It need at least 26 x 10, and its layout is computed when the pages are built.

### Saving

```lua
manager:addFunction("saveSettings", function(manager, element, newData, changes)
    local file = fs.open("settings.cfg", "w")
    if not file then return false, "Cannot write the file" end
    file.write(textutils.serialize(newData))
    file.close()
    return true
end)
```

`newData` is a copy of the edited table. `changes` lists the modified values: `{path = "speed", old = 5, new = 8, restart = false}`.

`onSave` must return:
- `true` or `true, message` when the data is saved
- `false, message` when it is not. The changes stay unsaved

> A function that return nothing count as a failure.

`validate` receives `manager`, `element` and `newData`, and returns `true` or `false, message`. Use it for checks that involve several values.

When a saved change has `restart = true` in the schema, a **Restart** button will show up. It reboots the computer.

Leaving with unsaved changes  takes two clicks on **Back**. The first one showing a warning and the second one discarding the changes and runs `onClose`.

### Controls

|Key|Effect|
|---|---|
|Up, Down|Select a line|
|Enter|Open a table, edit a value, switch a boolean, open the list of choices, or add an entry|
|Right|Open a table|
|Left, Backspace|Go back one level|
|Delete|Delete the entry (press twice), or swtich the value off|
|S|Save|
|Tab|Leave the input and return to the list|

With the mouse, clicking a table opens it. To delete or switch of a table, open it and go **Back**: it stays selected and its buttons are showns.

**Del** ask for a second click within 3 seconds.

### Schema

The schema is optional. Without it, the type of each value is the type of its current value, and a table that is empty in `defaults` accepts new entries.

It is a table of rules indexed by paths written with dots. `*` matches one level.

```lua
{
    ["speed"] = {type = "integer", min = 1, max = 10, step = 1},
    ["sides.*"] = {choices = {"top", "bottom", "left", "right", "front", "back"}},
    ["password"] = {hidden = true, minLength = 4},
}
```

When several paths match, an exact key wins over `*`. Keys containing a dot cannot be targeted.

#### Values

|Field|Description|
|---|---|
|`type`|`"number"`, `"integer"`, `"string"` or `"boolean"`|
|`min`, `max`|Bounds of a number|
|`step`|Adds `-` and `+` buttons to a number|
|`minLength`, `maxLength`, `pattern`|Checks of a string. `Pattern` is a Lua pattern|
|`choices`|List of the allowed values, or the name of a function returning it|
|`hidden`|The value is masked. An empty input keeps it unchanged|
|`nullable`|The value can be switched **Off** (`false`), and back **On** with its default value|

A `choices` function receives `manager`, `element`, a copy of the edited table and the path of the value.

#### Display

|Field|Description|
|---|---|
|`label`|Text shown instead of the key|
|`help`|Short text shown when the value is selected|
|`readOnly`|Shown but not editable, including everything inside a table|
|`hiddenKey`|Not shown|
|`restart`|Saving a changes shows the **Restart** button. Applies to everything inside a table|

#### Lists, maps and tables

|Field|Description|
|---|---|
|`type = "list"`|Numbered entries. The user can add and delete them|
|`type = "map"`|Named entries. THe user can chooses the name of a new one, and can delete them|
|`type = "table"`|Fixed properties, described in `fields`|
|`entry`|Rule of every entry of a list or a map|
|`fields`|Rules of the properties of a table, by name|
|`ordered`|THe entries of a list can be moved with `^` and `v`|
|`optional`|A property that can be added and deleted|
|`title`|Property of an entry shown next to its key|
|`default`|Value of a new entry or property|

```lua
{
    ["machines"] = {
        type = "list",
        ordered = true,
        entry = {
            type = "table",
            title = "name",
            fields = {
                id = {type = "integer", min = 1},
                name = {type = "string", maxLength = 16},
                uses = {type = "list", entry = {type = "string"}},
                note = {type = "string", optional = true},
            },
        },
    },
}

```

A new entry is built from its rule: `default` it given, otherwise an empty string, `false`, `0` (or `min`), the first choice, an empty list or map, or a table with its non optional fields.

A rule written with a path, such as `["machines.*.name"]`, replaces the whole rule found in `entry` or `fields` for that value. The path "" targets the edited table itself.

### Lua API

```lua
local editor = manager:find("editor")
editor:setData(data, defaults, schema)
editor:open()
editor:isDirty()
editor:getWorkingCopy()
```

|Method|Description|
|---|---|
|`editor:setData(data, defaults, schema)`|Replaces the edited table. Omitted `defaults` and `schema` are kept. Returns `true`, or `nil, message`|
|`editor:open()`|Goes back to the first level and drops the unsaved changes|
|`editor:isDirty()`|Returns `true` if there are unsaved changes|
|`editor:getWorkingCopy()`|Returns a copy of the table being edited|

These methods throw an error on other elements. `open` restarts from the last saved data, it does not call the `data` function again.

## Data table

A `dataTable` element shows a collection of records, one per line, and lets the user search, edit and remove them.

The table works on a copy. It does not write any file, saving is done by your functions.

`template.htmlua`:

```lua
{
    default_page = "mainPage",
    pages = {
        {
            name = "mainPage",
            type = "page",
            content = {
                {type = "label", text = "Filter:", position = {x = 1, y = 1}},
                {
                    type = "input",
                    position = {x = 9, y = 1},
                    size = {x = 34, y = 1},
                    onChange = {"filter", "items"},
                },
                {
                    name = "items",
                    type = "dataTable",
                    position = {x = 1, y = 3},
                    size = {x = 51, y = 17},
                    data = "getItems",
                    columns = {
                        {id = true, title = "Item", type = "string", format = "itemName"},
                        {key = "min", title = "Min", width = 4, type = "integer", min = 0, default = 0, required = true},
                        {key = "max", title = "Max", width = 4, type = "integer", min = 0, default = 0, required = true},
                        {key = "enabled", title = "On", width = 3, type = "boolean", default = true},
                    },
                    validate = "checkItem",
                    onRowAdd = "saveItems",
                    onRowChange = "saveItems",
                    onRowRemove = "saveItems",
                },
            },
        },
    },
}
```

`main.lua`:

```lua
local HTMLUA = require("htmlua")
local manager = HTMLUA.newPageManager("template.htmlua")
local FILE = "items.cfg"

manager:addFunction("getItems", function()
    if not fs.exists(FILE) then
        return {["minecraft:iron_ingot"] = {min = 100, max = 200, enabled = true}}
    end
    local file = fs.open(FILE, "r")
    local items = textutils.unserialize(file.readAll())
    file.close()
    if type(items) ~= "table" then error(FILE .. " is unreadable, fix or delete it", 0) end
    return items
end)

:addFunction("itemName", function(_,_, value)
    local name = value:gsub("^.-:", ""):gsub("_", " ")
    return (name:gsub("^%l", string.upper))
end)

:addFunction("checkItem", function(_, _, id, row)
    if row.min > row.max then return false, "Min can't be above max" end
    return true
end)

:addFunction("saveItems", function(_, _, id, row, newData)
    local file = fs.open(FILE, "w")
    if not file then return false, "Cannot write " .. FILE end
    file.write(textutils.serialize(newData))
    file.close()
    return true
end)

local built, message = manager:build()

if not built then
    error(message, 0)
end

manager:run()
```

### Fields

|Field|Description|
|---|---|
|`data`|Required. Name of a function returning the records. Called once by `build`|
|`columns`|Required. List of [columns](#columns)|
|`canAdd`|`boolean`, `true` by default. `false` hides the **Add** button|
|`canRemove`|`boolean`, `true` by default. `false` hides the **X** column|
|`validate`|[Action](#functions) checking a row before it is added or changed|
|`onRowAdd`, `onRowChange`, `onRowRemove`|[Actions](#functions) run before the table keeps the change.|
|`onRowSelect`|[Action](#functions) run when the cursor goes to another row|
|`highlightedBackground`, `highlightedForeground`|Colors of the cell while its list of choices is open, `"orange"` and `"black"` by default|
|`rowColors`|List of background colors given to the lines in turn, like `{"black", "gray"}`; They follow the rows on screen, filtered or not|
|`headerdBackground`, `headerForeground`|Colors of the header. The background is gray by default|
|`footerBackground`, `footerForeground`|Colors of the two lines under the rows. The **Add** button and the colored messages keep their colors|

> The default color of the table's header is gray: with `gray` in `rowColors`, the first row on screen can blend into it.

Without `size`, the table fill its parent. It needs at least for lines.

### Data

With an `id` column, the data is a map: the key of each record is its id, and the rows are sorted by the shown id

```lua
{["minecraft:iron_ingot"] = {min = 32, max = 128}}
```

Without it, the data is a list, shown in its order.

```lua
{{name = "press", side = "left"}, {name = "furnace", side = "top"}}
```

### Columns

|Field|Description|
|---|---|
|`key`|Field of the record shown by the column. Not used by the `id` column|
|`id`|`true`: the column shows the key of the map. Only one|
|`title`|Text of the header|
|`width`|Width of the column. Only one column can omit it, it takes the remaining room|
|`type`|`"string"`, `"integer"`, `"number"`, `"boolean"` or `"button"`. Without `type` or `choices`, the column is read-only. See [Click on a cell](#click-on-a-cell) for `"button"`|
|`choices`|List of the allowed values, or the name of a function returning it|
|`required`|The value can't be empty|
|`min`, `max`|Bounds of a number|
|`minLength`, `maxLength`, `pattern`|Checks of a string. `pattern` is a Lua pattern|
|`default`|Value in a new row|
|`format`|Name of a function returning the text to show|
|`compute`|Name of a function returning the value of a computed column. See below|
|`filter`|`false`: The filter ignores this column|
|`sort`|`false`: a click on the title does not sort.Or the name of a function returning the key to sort by. See [Sort](#sort)|
|`onClick`|Name of a function called when the user clicks the cell. Only for read-only columns, computed columns or `button` columns. See [Click on a cell](#click-on-a-cell)|
|`text`| Text of a `button` column, its `title` by default|

A `format` function receives `manager`, `element`, the value, the `id` and a copy of the row, and returns the text. It only changes the display: inputs, choices and your functions get the real value.

A `choices` function receives `manager`, `element`, the `id` and a copy of the row. It is called each time the list is opened.

> In a new row, `id` is `nil` until the user types it.

An `id` without `type` nor `choices` can't be filled by the user.

### Computed columns

A column with `compute` shows a value calculated from the row, such as a stock or a state. The value is never stored in the records, so there is nothing to remove before saving the file.

```lua
{id = true, title = "Item", type = "string"},
{key = "min", title = "Min", width = 4, type = "integer"},
{key = "max", title = "Max", width = 4, type = "integer"},
{title = "Gap", width = 4, compute = "getGap"},
```

```lua
manager:addFunction("getGap", function(manager, element, id, row)
    return (row.max or 0) - (row.min or 0)
end)
```

A `compute` function receives `manager`, `element`, the `id` and a copy of the row. It returns the value to show. Then the `format` of the column, if there is one, gives the text, and the filter searches in it.

A computed column is in read-only and only accepts `title`, `width`, `type`, `format`, `filter` and `computer`.

> In a new row, some fields can be missing: the compute function must accept it.

The function is called twice per row each time the table is drawn. The table draws itself again after each change of its rows. If the value comes from somewhere else, call `element:refresh()`.

### Click on a cell

A column with `onClick` calls a function when the user clicks one of its cells, or presses Enter or Space on it. It work on a read-only column, on a [computed column](#computed-columns), and on a `button` column.

```lua
{id = true, title = "Item"},
{key = "max", title = "Max", width = 5},
{type = "button", title = "", text = "Edit", width = 6, onClick = "editItem"},
```

```lua
manager:addFunction("editItem",function(manager, element, id, row)
    manager:setState("editing", id)
    manager:setState("editingRow", row)
    manager:showPage("editItemPage")
)
```

An `onClick` function receives `manager`, `element`, the `id` and a copy of the row. It can return `false, message` to show the message under the table, in red. Returning nothing shows nothing.

A `button` column shows `[Text]` in each row, cut to the width of the column. It has no value and it only accepts `title`, `text`, `width` and `onClick`, and it is neither sorted nor searched by the filter. `onClick` is required.

A column that the user can edit refuses `onClick`. Use a ``
`button` column next to it. Tab skips the column. On a row being added, the click does nothing, the row has no id yet.

### Row actions

|Field|Arguments after `manager`, `element`|
|---|---|
|`validate`|`id`, `row`|
|`onRowAdd`|`id`, `row`, `newData`|
|`onRowChange`|`id`, `row`, `newData`, `key`, `oldValue`|
|`onRowRemove`|`id`, `row`, `newData`|
|`onRowSelect`|`id`, `row`|



`newData` is a copy of the data with the change applied: this is what will be saved.

`validate`, `onRowAdd`, `onRowChange`, `onRowRemove` must return `true` to accept, or `false, message` to refuse. A refused change is not kept, and the message is shown under the table.

> A function that returns nothing refuses the change.

A new row is added once its `id` and `required` values are filled. It is discarded if the cursor leaves it before.

### Controls

|Key|Effect|
|---|---|
|Arrows, Page up, Page down, Home, End|Move the cursor|
|Enter|Edit the cell, switch a boolean, open the choices, call the `onClick` of the column, or delete the row on the **X** column|
|Space|Same as Enter, except on a cell that is typed|
|Tab|While typing, apply and edit the next typed cell of the row|
|Insert|Add a row|
|Delete|Delete the row (press twice)|
|Backspace|Close the list of choices|

With the mouse, a click on cell does the same as Enter. **X** and Delete ask for a second time within 3 seconds.

A click on a title sorts the table, see [Sort](#sort).

### Filter

The table has no filter on its own: declare an `input` with `onChange = {"filter", "tableName"}`, or call `element:setFilter(text)`.

A row is shown if every typed word is found in one of its columns, ignoring case. The search uses both the value and the text given by `format`.

### Sort

A click on a title sorts the rows by that column: first ascending, then descending, then a third click reset the sort. An arrow shows the sorted column and the direction. On a narrow column, the arrow replaces the last character of the title.

A click on another title start again from ascending on that column. After each click, the cursor goes back to the first row.

|Column|Order|
|---|---|
|Number|By size|
|Text|Alphabetical, ignoring case. A column with `format` is sorted on the shown text|
|Boolean|`true` first when ascending|
|Computed column|By its value, like the others|

Empty values stay at the botom in both directions and rows that are equal keep the order of the data.

The sort only changes the display. The data, `element:getData()` and the arguments of your functions are not changed.

> If the user changes a value of ther sorted column, the row moves to its new place at once, and the cursor follows it.

The same applies to a computed column refreshed by a task.

#### Custom order

Without a `sort` function, the column is sorted as descripted above. With one, it returns the key used to sort, a number, a text or a boolean:

```lua
{key = "side", title = "Side", width = 6, choices = {"top", "bottom", "left", "right", "front", "back"}, sort = "sideOrder"}
```

```lua
local SIDE_ORDER = {top = 1, front = 2, left = 3, right = 4, back = 5, bottom = 6}

manager:addFunction("sideOrder", function(manager, element, value, id, row)
    return SIDE_ORDER[value]
end)
```

A `sort` function receives `manager`, `element`, the value, `id` and a copy of the row. A value without key (`nil`) goes at the end.
Set `sort = false` on a column that must be not sorted.

### Lua API

```lua
local items = manager:find("items")
items:addRow({min = 1, max = 100}, "minecraft:coal")
items:removeRow("minecraft:coal")
items:setData({})
local data = items:getData()
```

|Method|Description|
|---|---|
|`element:setData(data)`|Replaces every records. Returns `true`, or `nil, message`|
|`element:getData()`|Returns a copy of the records|
|`element:addRow(row, id)`|Add a row. Missing values take their `default`. `id` is the key of a map or a position in a list (the end if omitted). Returns `true, id` or `nil, message`|
|`element:removeRow(id)`|Removes a row. Returns `true` or `nil, message`|
|`element:setFilter(text)`|Filters the rows|
|`element:refresh()`|Draws the rows again, to compute the computed columns again. Keeps the input being edited, the new row, the open choices and the scroll|

These methods do not run `validate` nor the row actions: you must save the result of getData() yourself.

`element:refresh()` is also called when the element is shown and by `manager:refresh()`. To follow a value that changes over time, call it from a [background task](#background-tasks)

`setData` closes the cell being edited. For a table refreshed every few seconds, use a different element than the editable one, or use `refresh` if only computed values change.

## Choice list

The list of choices of the `dataTable` is a Basalt element that you can use in your own interfaces. It is a dropdown that opens above its cell when there is not enough room below.

```lua
local ChoiceList = require("htmlua_files.choiceList")
ChoiceList.register(frame) -- add frame:addChoiceList to every Basalt container

local cell = frame:addLabel({x = 2, y = 2, width = 10, height = 1, text = "top", background = colors.gray})
local picker = frame:addChoiceList()

picker:onPick(function(_, value) cell:setText(value) end)
cell:onClick(function() picker:openFor(cell, {"top", "bottom", "front", "back", "left", "right"}, cell:getText()) end)
```

|Member|Description|
|---|---|
|`picker:openFor(cell, values, current)`|Opens next to `cell`, an element of the same container with a text. `current` is selected|
|`picker:close()`|Closes without picking|
|`picker:isOpen()`|Returns `true` while open|
|`picker:onPick(function(picker, value))`|Called when a value is chosen|
|`picker:onCancel(function(picker, byBlur))`|Called when the list is left with Backspace (`byBlur` is `false`) or by clicking somewhere else (`true`)|
|`maxRows`|Highest number of lines, 6 by default|
|`highlightedBackground`, `highlightedForeground`|Colors of the cell while the list is open|

> `register` relies on Basalt's internals, a new version of Basalt could break it.

## API

### HTMLUA

|Function|Description|
|---|---|
|`HTMLUA.setBasalt(instance)`|Sets the Basalt instance to use|
|`HTMLUA.newPageManager(template, functions)`|Returns a pageManager. `template` is the file path or a table, `functions` is optional|

`newPageManager` throws an error if the template file can't be read or parsed,
or if Basalt cannot be found.

### PageManager

|Method|Description|
|---|---|
|`manager:addFunction(name, function)`| Adds or replaces a function. Returns the manager to be able to chain calls. Only before `build`|
|`manager:build()`|Builds the pages. Returns `true`, or `false, message` if the pages could not be built.|
|`manager:showPage(name)`|Shows a page and hides the others. Returns `true` or `false, message` if the page does not exist. Only after `build`|
|`manager:run()`|Starts the Basalt event loop. Only after `build`|
|`manager:setState(key, value, immediate)`|Changes a [state](#state) value and updates the elements that display it. `nil` removes the value. `immediate = true` redraws at once, ignoring the [refresh delay](#refresh-delay). Returns the manager|
|`manager:getState(key)`|Returns a state value|
|`manager:refresh()`|Updates the display of the current page. Only after `build`|
|`manager:find(name)`|Returns the first element found with this name in any page, or `nil`. Names are only unique in a page: with the same name on two pages, any of them can be returned. Only after `build`|
|`manager:confirm(message, onYes, onNo)`|Asks a Yes / No question above the page. `onNo` is optional. Enter answer Yes, Backspace answer No. Only after `build`|
|`manager:toast(message, level, duration)`|Shows a notification for `duration` seconds, 3 by default. Only after `build`|
|`manager:setRefreshDelay(seconds)`|Limits the redrawing of the [state](#refresh-delay) texts to once per `seconds`. `0` (default) redraws at once. Returns the manager|
|`manager:every(seconds, functionName, stopOnError)`|Calls a function every `seconds`. Returns a task with `task:stop()`. See [Background tasks](#background-tasks). Only after `build`|
|`manager:onEvent(eventName, functionName, stopOnError)`|Calls a function each time a CC event is received. Returns a task with `task:stop()`. Only after `build`|

Calling a method at the wrong time throws an error.

After `build`, you can also read:

|Property|Description|
|---|---|
|`manager.pages`|Pages indexed by name|
|`manager.current`|Name of the shown page|

### Elements and containers

|Method|Description|
|---|---|
|`element:find(name)`|Returns the first element found with this name, searching the element and its content, or `nil`|
|`element:show()`|Shows the element and updates the texts that use the state|
|`element:hide()`|Hides the element|
|`element:getText()`|Returns the text. For elements that have text|
|`element:setText(text)`|Changes the text. For elements that have text|
|`element:getValue()`|Returns the value. For elements that have one. See [Values](#values)|
|`element:setValue(value)`|Changes the value. For elements that have one. See [values](#values)|
|`element:setItems(items)`|Replaces the items of a `dropdown` or a `list`. `items` has the same format as the [`items` field](#elements). The selected value is kept if its item still exists. Does not run `onChange`|
|`element:isShown()`|Returns `true` if the element and all its parents are visible|
|`element:setEnabled(enabled)`|Enables or disables a button or an input. Throws an error on the other elements. See [Disabling](#disabling)|
|`element:isEnabled()`|Returns `false` if the element is disabled|
|`element:setData(data, defaults, schema)`,`element:open()` , `element:isDirty()`, `element:getWorkingCopy()`|For a `tableEditor`. See [Lua API](#lua-api)|
|`element:setData(data)`,`element:getData()` , `element:addRow(row, id)`, `element:removeRow(id)`|For a `dataTable`. See [Lua API](#lua-api-1)|
|`element:setFilter(text)`|Only shows the items of a `list` or a `dropdown` containing `text`, ignoring case. The selected item stays shown. `""` or `nil` shows everything. On a `dataTable`, filters its rows. Does not run `onChange`|
|`element:refresh()`|Updates the display of the element: its texts that use the state, the bar of a `progressBar` or the rows of a `dataTable`|

Forms also have these methods:

|Method|Description|
|---|---|
|`form:isForm()`|Returns `true` for a form. Available on every `Container`|
|`form:getValues()`|Returns the values of the inputs, indexed by name|
|`form:confirm()`|Submits the form. Returns `true` or `false, message`|
|`form:setValues(values)`|Changes the values of the inputs named in `values`. The others are unchanged. An unknown name throws an error|
|`form:clear()`|Empties the inputs and the message label|
|`form:check()`|Checks the required inputs and the bounds of the numbers. Hidden inputs are ignored. Returns `true` or `false, message`|

For anything that HTMLUA does not cover, `element.basaltElement` gives access to the Basalt element.