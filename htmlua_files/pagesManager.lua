local modulePrefix = (...):match("^(.-)[^%./]+$") or ""
local Container = require(modulePrefix .. "container")
local Element = require(modulePrefix .. "element")


--- @class PageManager
--- @field basalt table Basalt instance used by the manager
--- @field basaltMainFrame table Basalt's main frame
--- @field root table|nil Basalt's frame containing all pages
--- @field template table
--- @field default string default page name
--- @field functions table<string, function> functions used in the template
--- @field pages table<string, table>|nil Pages by name
--- @field current string|nil Current page's name
--- @field built boolean true once the pages are builded
--- @field state table<string, any> State usable in any function
--- @field stateUsers table<string, table> Table of state's keys and elements using them
local PageManager = {}
PageManager.__index = PageManager

--- this is a first idea of how functions will be implemented to be used in the template
local BUILTIN_FUNCTIONS = {
    --- Change the current shown page. 
    --- Use in template : {"redirect", "pageName"}
    --- @param manager PageManager
    --- @param element Element Element triggering the action
    --- @param pageName string Name of the page to show
    redirect = function(manager, element, pageName)
        local shown, showError = manager:showPage(pageName)
        if not shown then error("redirect: " .. showError, 0)end
    end,

    --- Stop the Basalt's loop. 
    --- Use in template : {"exit"}
    --- @param manager any
    exit = function(manager)
        manager.basalt.stop()
    end,

    --- Default check for forms, only check if required inputs are filled
    --- @param manager PageManager
    --- @param form Container
    formConfirm = function(manager, form)
        return form:check()
    end,

    --- filter a list or a dropdown with the value of an input. 
    --- Use in template : {"filter", "listName"}
    --- @param manager PageManager
    --- @param element Element the input
    --- @param listName string Name of the list or dropdown to filter
    filter = function (manager, element, listName)
        local list = manager:find(listName)
        if not list then error("filter: no element named '" .. tostring(listName) .. "'", 0) end
        list:setFilter(element:getValue())
    end,

    --- run a function only if the user answers Yes.
    --- Use in template : {"confirm", "message", "functionName", args...}
    confirm = function (manager, element, message, actionName, ...)
        local task = manager.functions[actionName]
        if not task then error("confirm: unknwon function '" .. tostring(actionName) .. "'", 0) end
        
        local arguments = table.pack(...)
        manager:confirm(message, function ()
            task(manager, element, table.unpack(arguments, 1, arguments.n))
        end)
    end,

    toast = function(manager, element, message, level)
        manager:toast(message, level)
    end
}

--- Verify the template and build each pages in the root frame
--- @param root table Basalt frame on which pages will be added
--- @param manager PageManager Give the template, the default page and the functions
--- @return table<string, Container>|nil pages Pages by name
--- @return string|nil message Message if the template is invalid
local function buildPages(root, manager)
    local template = manager.template
    if type(template.pages) ~= "table" then
        return nil, "pages: table expected, got " .. type(template.pages)
    end

    local pages = {}
    for index, pageData in ipairs(template.pages) do
        if type(pageData) ~= "table" then
            return nil, ("page #%d: table expected, got %s"):format(index, type(pageData))
        end

        local name = pageData.name
        if type(name) ~= "string" or name == "" then
            return nil, ("page #%d: a page need a name"):format(index)
        end

        if pages[name] then return nil, ("page #%d: duplicate page name '%s'"):format(index, name) end

        local page, pageError = Container.new(root, pageData, manager)
        if not page then
            return nil, pageError
        end
        pages[name] = page
    end

    if not pages[manager.default] then
        return nil, ("default_page: no page named '%s'"):format(tostring(manager.default))
    end
    return pages
end

--- Create a manager. Don't build anything on the screen, you must call build().
--- 
--- The functions table is filled with the builtin functionsn then filled with the custom ones.
--- A custom function with the same as a builtin one will replace it.
--- @param basalt table The Basalt's instance used for run()
--- @param template table Loaded template
--- @param functions table<string, function>|nil Custom functions used in the template by name
--- @return PageManager manager
function PageManager.new(basalt, template, functions)
    local self = setmetatable({}, PageManager)
    self.functions = {}
    for name, task in pairs(BUILTIN_FUNCTIONS or {}) do
        self.functions[name] = task
    end
    for name, task in pairs(functions or {}) do
        self.functions[name] = task
    end

    self.state = {}
    self.stateUsers = {}
    self.basalt = basalt
    self.basaltMainFrame = basalt.getMainFrame()
    self.template = template
    self.default = template.default_page
    self.built = false
    return self
end

--- Build every pages from the template and show the default page
--- Pages are built in a unique root which will be destroy if there is any error
--- @return boolean built true if the pages were built
--- @return string|nil message Message if the template is invalid
function PageManager:build()
    if self.built then
        error("PageManager:build: pages are already built", 2)
    end

    local root = self.basaltMainFrame:addFrame({
        width = self.basaltMainFrame.width,
        height = self.basaltMainFrame.height,
    })

    local pages, buildError = buildPages(root, self)
    if not pages then
        root:destroy()
        self.stateUsers = {}
        return false, buildError
    end

    self.root = root
    self.pages = pages
    self.built = true

    return self:showPage(self.default)
end

--- Add a new usable function for the template or replace one with the same name
--- @param name string The name of the function in the template
--- @param task function The function called with (manager, element, args from template)
--- @return PageManager self The manager to chain calls
function PageManager:addFunction(name, task)
    if self.built then error(("PageManager:addFunction: pages are already built, adding functions will not have any effect"), 2) end

    if type(task) ~= "function" then
        error("PageManager:addFunction: expected function, got" .. type(task), 2)
    end

    if type(name) ~= "string" then
        error("PageManager:addFunction: expected string, got" .. type(name), 2)
    end

    self.functions[name] = task
    return self
end

--- Show a page and hide every other ones. If page don't exist, don't change anything.
--- Throw a error if used before build()
--- @param pageName string The name of the page to show
--- @return boolean shown true if the page is shown
--- @return string|nil message Message if the page don't exist
function PageManager:showPage(pageName)
    if not self.built then error("PageManager:showPage: the pages aren't built yet", 2) end
    if not self.pages[pageName] then return false, ("no page named '%s'"):format(tostring(pageName)) end

    local previous = self.current
    for name, page in pairs(self.pages) do
        if name == pageName then
            Element.show(page)
        else
            Element.hide(page)
        end
    end

    self.current = pageName
    if pageName ~= previous then 
        if previous then self.pages[previous]:_pageHidden() end
        self.pages[pageName]:_pageShown() 
    end
    return true
end

--- Set a state value usable in functions
--- @param key string Key of the value in the state table
--- @param value any New value, nil removes the variable
--- @return PageManager self The manager to chain calls
function PageManager:setState(key, value)
    if type(key) ~= "string" or key == "" then
        error("PageManager:setState: key must be a non-empty string", 2)
    end
    self.state[key] = value
    if self.built then
        for _, element in ipairs(self.stateUsers[key] or {}) do
            if element:isShown() then element:refresh() end
        end
    end
    return self
end

--- @param key string Key of the value
--- @return any value
function PageManager:getState(key)
    return self.state[key]
end

--- Start the Basalt's event loop on the manager instance
function PageManager:run()
    if self.built then 
        self.basalt.run() 
    else
        error("PageManager:run: Can't start basalt, the pages aren't builded yet", 2)
    end
end

--- Update the display of the current page
function PageManager:refresh()
    if not self.built then error("PageManager:refresh: the pages aren't built yet", 2) end
    self.pages[self.current]:refresh()
end

--- Search an element by its name in every page
--- Throw a error if used before build()
--- @param name string Searched name
--- @return Element|nil element The first element found with this name
function PageManager:find(name)
    if not self.built then error("PageManager:find: the pages aren't built yet", 2) end
    for _, page in pairs(self.pages) do
        local found = page:find(name)
        if found then return found end
    end
    return nil
end

function PageManager:confirm(message, onYes, onNo)
    if not self.built then error("PageManager:confirm: the pages aren't built yet", 2) end
    if type(onYes) ~= "function" then error("PageManager:confirm: function expected", 2) end

    if not self.dialog then
        self.dialog = self.root:addDialog()
        self.dialog:onKey(function(dialog, key)
            local answer = self.dialogAnswer
            if not answer or (key ~= keys.enter and key ~= keys.backspace) then return end
            dialog:close(key == keys.enter)
            answer(key == keys.enter)
        end)
    end

    local previous = self.root:getRoot():getFocused()
    local function answer(yes)
        self.dialogAnswer = nil
        if previous then previous:focus() end
        if yes then
            onYes()
        elseif onNo then
            onNo()
        end
    end

    self.dialogAnswer = answer
    self.dialog:confirm("Confirm", tostring(message), answer)
    self.dialog:focus()
end

function PageManager:toast(message, level, duration)
    if not self.built then error("PageManager:toast: the pages aren't built yet", 2) end
    if not self.toastElement then self.toastElement = self.root:addToast() end
    self.toastElement:show(tostring(message), level, duration)
end

--- Register an element that displays a state key
--- @param key string The key used by the element
--- @param element Element The element to register
function PageManager:_watchState(key, element)
    local users = self.stateUsers[key]
    if not users then
        users = {}
        self.stateUsers[key] = users
    end
    users[#users + 1] = element
end

return PageManager