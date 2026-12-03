# HTMLUA
This project aim to simplify the creation of multi-pages UIs with [Basalt](https://github.com/Pyroxenium/Basalt2/tree/basalt2.5) on CC: Tweaked.

Your pages are described in a template, your logic is written in Lua functions, and HTMLUA handles building the Basalt elements, switching between pages and handling forms. 

## Requirements

- CC: Tweaked
- Basalt 2.5

## Installation

Copy `htmlua.lua` and the `htmlua_files` folder into the same directory.

An auto-installer is planed in the futur.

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

By default, HTMLUA looks for a basalt install in the execution folder. If Basalt is located somewhere else, give your instance to HTMLUA before  calling  `HTMLUA.newPageManager`:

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
|`text`|Text of the element|
|`position`|`{x = 1, y = 1}`, relative to the parent|
|`size`|`{x = width, y = height}`|
|`foreground`|Text color: a `colors` API name like `"red"`|
|`background`|Text color: a `colors` API name like `"black"`|
|`onClick`|[Action](#functions) run on click|

To catch spelling mistakes, an unknown fied will make `build` fail.

### Containers

Containers hold other elements listed in their `content` field. Positions are relative to the container and containers can be interlocked.

|Type|Description|
|---|---|
|`page`|A full page. Without `size`, it takes the size of its parent|
|`container`|Groups elements to organize a page|
|`form`|A container that collects and checks [user inputs](#forms)| 

A `container` or a `form` without `size` gets the default size of a Basalt frame.
So you might want to define it.

### Elements

|Type|Description|
|---|---|
|`label`| A simple text element|
|`button`| A button, blue by default|
|`input`|A text field|
|`confirmFormButton`|A button that submits its form, green by default|

`input` also accept the following fields:

|Field|Description|
|---|---|
|`inputType`|`"password"` hides the characters. Leave it empty or remove it for a normal field. Other values are rejected.|
|`pattern`| A [Lua pattern](https://www.lua.org/manual/5.4/manual.html#6.4.1), each typed character must match it.|
|`maxLength`|Maximum number of characters|
|`onEnter`|Action to run when Enter is pressed|
|`onChange`|Action to run when the value changes|
|`inForm`|`boolean`; inForm = false allow to not join a input to its form| 

`inputType` and `pattern` are ignored when they are empty strings.

## Functions

### Actions

An action is the name of a function, optionally followed by arguments:

```lua
onClick = "exit"
onClick = {"redirect", "loginPage"}
onClick = {"hello", "world", "cyan"}
```

### Built-in functions

These are ready-made functions ready to be used in a template.

|Action|Description|
|---|---|
|`{"redirect", "pageName"}`|Shows the page with the mentioned name|
|`"exit"`|Stops the Basalt event loop|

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

## Forms

A form collect values from its `inputs` elements, verify them, and then runs an action.

|Field|Description|
|---|---|
|`confirmFunction`| Action that checks the values. Not needed, if absent, the form is always accepted.|
|`onConfirm`| Action to run if the form is accepted|
|`messageLabel`|Name of an element of the form used to displays messages, mainly when the values are refused|

The form is submitted when the user clicks a `confirmFormButton` or presses Enter in a `input` inside the form.

Every inputs inside a form joins it, unless it has `inForm = false`. Inpurs in a form need a unique name.

Both of these types must be placed inside a form.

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

`confirmFunction` receives `manager`, `form`, `values`, then the arguments written in the template. `value` is a table with the text of each `input` inside the form indexed by the inputs names.

It must return :
- `true` to validate the form.
- `false, message` to refuse it.

> A function that returns nothing refuse the form.

The returned message is written in `messageLabel`, even when the form is accepted. Without a message, the label is cleared.


`onConfirm` receives `manager`, `form`, then the arguments written in the template.

> The example above is only for demonstration. A clear password written in a program can be read by anyone who have access to the file.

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
|`element:show()`|Shows the element|
|`element:hide()`|Hides the element|
|`element:getText()`|Returns the text. For elements that have text|
|`element:setText(text)`|Changes the text. For elements that have text|

Forms also have these methods:

|Method|Description|
|---|---|
|`form:isForm()`|Returns `true` for a form. Available on every `Container`|
|`form:getValues()`|Returns the values of the inputs, indexed by name|
|`form:confirm()`|Submits the form. Returns `true` or `false, message`|

For anything that HTMLUA does not cover, `element.basaltElement` gives access to the Basalt element.