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
|`onClick`|[Action](#functions) run on click|

To catch spelling mistakes, an unknown field will make `build` fail.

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
|`confirmFormButton`|A button that submits its form, green by default|
|`tableEditor`|Browses and edits a Lua table. See [Table editor](#table-editor)|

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

A `dropdown` shows its `text` while nothing is selected. It only accepts `size.x`: its height follows its items.
A `list` does not accept `text`.

An item can also have `foreground`, `background`, `selectedForeground` and `selectedBackground` (color names) to color its line.

`paragraph` accepts the following fields:

|Field|Description|
|---|---|
|`margin`|Empty cells kept on the left, the top and the right. `1` by default, `0` for none.|

Unlike a `label`, a `paragraph` wraps its text on several lines. Without `position`, it starts at `margin` from the top left. Without `size.x`, its width goes to the right margin of its parent. Its height follows the number of line, unless `size.y` is given: the extra lines are then cut. A `\n` in the text starts a new line.

A `paragraph` can display [state values](#state) and its height follows the new text.

> The width is computed when the pages are built. It does not follow a later resize of the parent.
>
> A text longer than the page runs below the bottom. Set `size.y to cut it or make the page [scrollable](#scrolling)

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
|`{"filter", "listName"}`|Filters a `list` or a `dropdown` with the value of the input|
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
|Enter|Open a table, edit a value, switch a boolean, take the next choice, or add an entry|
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
|`manager:setState(key, value)`|Changes a [state](#state) value and updates the elements that display it. `nil` removes the value. Returns the manager|
|`manager:getState(key)`|Returns a state value|
|`manager:refresh()`|Updates the display of the current page. Only after `build`|
|`manager:find(name)`|Returns the first element found with this name in any page, or `nil`. Names are only unique in a page: with the same name on two pages, any of them can be returned. Only after `build`|
|`manager:confirm(message, onYes, onNo)`|Asks a Yes / No question above the page. `onNo` is optional. Enter answer Yes, Backspace answer No. Only after `build`|
|`manager:toast(key)`|Shows a notification for `duration` seconds, 3 by default. Only after `build`|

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
|`element:setData(data, defaults, schema)`,`element:open()` , `element:isDirty`, `element:getWorkingCopy()`|For a `tableEditor`. See [Lua API](#lua-api)|
|`element:setFilter(text)`|Only shows the items of a `list` or a `dropdown` containing `text`, ignoring case. The selected item stays shown. `""` or `nil` shows everything. Does not run `onChange`|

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