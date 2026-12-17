local modulePrefix = (...):match("^(.-)[^%./]+$") or ""
local TableEditor = require(modulePrefix .. "tableEditor")
local DataTable = require(modulePrefix .. "dataTable")
local Style = require(modulePrefix .. "style")

--- @class Element
--- @field name string Name of the element
--- @field type string Type from the template
--- @field basaltElement table Basalt's element
local Element = {}
Element.__index = Element

-- Template's fields accepted by every type
local COMMON_FIELDS = {
    "name", "type", "text", "position", "size", "foreground", "background", "onClick", "class",
}

-- Extra fields accepted by the inputs
local INPUT_FIELDS = {
    "inputType", "pattern", "maxLength", "onEnter", "onChange", "inForm","required",
}

-- Extra fields accepted by the checkboxes
local CHECKBOX_FIELDS = {
    "checked", "onChange", "inForm", "required",
}

-- Extra fields accepted by the number inputs
local NUMBER_FIELDS = {
    "decimals", "min", "max", "step", "maxLength", "onEnter", "onChange", "inForm", "required",
}

-- Extra fields accepted by the dropdowns and lists
local CHOICE_FIELDS = {
    "items", "selected", "onChange", "onSelect", "inForm", "required", "rowColors",
}

-- Extra fields accepted by the paragraphs
local PARAGRAPH_FIELDS = {
    "margin",
}

local PROGRESS_FIELDS = {
    "value", "max", "state", "barColor", "direction", "showPercentage",
}

-- getter and setter for text inputs
local TEXT_VALUE = {
    get = function(element) return element.basaltElement:getText() end,
    set = function(element, value) element.basaltElement:setText(value == nil and "" or tostring(value)) end,
}

-- getter and setter for checkboxes
local CHECKBOX_VALUE = {
    get = function(element) return element.basaltElement.checked end,
    set = function(element, value)
        if value ~= nil and type(value) ~= "boolean" then
            error("a checkbox value must be a boolean", 3)
        end
        element.basaltElement.checked = value == true
    end,
}

-- getter and setter for number inputs
local NUMBER_VALUE = {
    get = function(element) return tonumber(element.basaltElement:getText()) end,
    set = function(element, value)
        if value ~= nil and type(value) ~= "number" then
            error("a number input value must be a number", 3)
        end
        local text = ""
        if value ~= nil and element.decimals then
            text = ("%." .. element.decimals .. "f"):format(value)
        elseif value ~= nil then
            text = tostring(value)
        end
        element.basaltElement:setText(text)
    end
}

--- Find the index of the item holding a value
--- @param basaltElement table Basalt element with items table
--- @param value string Value to look for
--- @return number|nil index
local function indexOfValue(basaltElement, value)
    for i, entry in ipairs(basaltElement:getItems()) do
        if entry.value == value then return i end
    end
end

--- Tell if a list of items has one with this value
local function containsValue(items, value)
    for _, item in ipairs(items) do
        if item.value == value then return true end
    end
    return false
end

--- give Basalt the items mathing the filter, plus the selected one.
--- never run onChange
--- @param self Element A list or a dropdown
--- @param value any Value to select, nil for none
local function showItems(self, value)
    local shown = {}
    for _, item in ipairs(self.allItems) do
        local matches = not self.filter or item.text:lower():find(self.filter, 1, true)
        if matches or (value ~= nil and item.value == value) then
            shown[#shown+1] = item
        end
    end

    local basaltElement = self.basaltElement
    basaltElement:clearItemSelection(false)
    basaltElement:setItems(Style.stripe(shown, self.rowColors))

    local index = value ~= nil and indexOfValue(basaltElement, value)
    if index then basaltElement:selectItem(index, false) end
end

-- getter and setter for dropdowns and lists: the value of the selected item
local CHOICE_VALUE = {
    get = function(element)
        local entry = element.basaltElement:getSelectedItem()
        return entry and entry.value
    end,
    set = function(element, value)
        if value == nil then
            element.basaltElement:clearItemSelection(false)
            if element.filter then showItems(element, nil) end
            return
        end
        local index = indexOfValue(element.basaltElement, value)
        if index then
            element.basaltElement:selectItem(index, false)
        elseif element.filter and containsValue(element.allItems, value) then
            showItems(element, value)
        else
            error(("no item with the value '%s'"):format(tostring(value)), 3)
        end
    end,
}

--- clean a number input text to remove unwanted characters
--- @param text string The text to clean
--- @param decimals number Number of decimals allowed after the dot, nil if no limit
--- @param allowNegative boolean True if negative numbers are allowed
--- @return string cleanedText
local function cleanNumber(text, decimals, allowNegative)
    text = text:gsub(",", ".")
    local sign = (allowNegative and text:sub(1, 1) == "-") and "-" or ""
    local digits = text:gsub("[^%d%.]", "")
    local integer, dot, fraction = digits:match("^(%d*)(%.?)(%d*)")
    if decimals == 0 then
        dot, fraction = "", ""
    elseif decimals then
        fraction = fraction:sub(1, decimals)
    end
    return sign .. integer .. dot .. fraction
end

local function numberPattern(decimals, allowedNegative)
    return "[%d" .. (decimals ~= 0 and "%.," or "") .. (allowedNegative and "%-" or "") .. "]"
end

--- Add step * direction to a number input
--- @param self Element
--- @param direction number 1 to increase, -1 to decrease
local function stepNumber(self, direction)
    local value = (self:getValue() or 0) + direction * self.step
    if self.min and value < self.min then value = self.min end
    if self.max and value > self.max then value = self.max end
    self:setValue(value)
    self.basaltElement:fire("change", self.basaltElement:getText())
end

--- Setup a number input
--- @param self Element The element being built
--- @param data table Part of the template
--- @return true|nil ok
--- @return string|nil message
local function setupNumber(self, data)
    local decimals = data.decimals
    local min, max, step = data.min, data.max, data.step or 1
    if decimals ~= nil and (type(decimals) ~= "number" or decimals < 0 or decimals % 1 ~= 0) then
        return nil, "decimals: positive integer expected"
    end

    if min ~= nil and type(min) ~= "number" then
        return nil, "min: number expected"
    end

    if max ~= nil and type(max) ~= "number" then
        return nil, "max: number expected"
    end
    if min and max and min > max then
        return nil, "min: must not be greater than max"
    end

    if type(step) ~= "number" or step <= 0 then return nil, "step: positive number expected" end

    self.decimals, self.min, self.max, self.step = decimals, min, max, step

    local allowNegative = min == nil or min < 0

    self.basaltElement:setPattern(numberPattern(decimals, allowNegative))
    
    local text = self.basaltElement:getText()
    local cleaned = cleanNumber(text, decimals, allowNegative)
    if cleaned ~= text then self.basaltElement:setText(cleaned) end

    self.basaltElement:onKey(function(_, key)
        if key == keys.up then stepNumber(self, 1)
        elseif key == keys.down then stepNumber(self, -1) end
    end)

    self.basaltElement:onScroll(function (_, direction)
        stepNumber(self, -direction)
    end)

    self.basaltElement:onChange(function(basaltElement)
        local text = basaltElement:getText()
        local cleaned = cleanNumber(text, decimals, allowNegative)
        if cleaned ~= text then basaltElement:setText(cleaned) end
    end)
    return true
end

--- Convert a color's name as string into a CC color, also check if the result is a number
--- to avoid to return function from the colors table
--- @param name string|nil Name of the color
--- @param field string Name of the field for error messages
--- @return number|nil color The color, or nil if name is nil 
--- @return string|nil message Message if the color's name in unknown
local function resolveColor(name, field)
    if name == nil then return nil end
    local color = colors[name]
    if type(color) ~= "number" then
        return nil, ("%s: unknown color '%s'"):format(field, tostring(name))
    end
    return color
end

local DIRECTIONS = {right = true, left = true, up = true, down = true}

--- Set the value of a progress bar, kept between 0 and its max
--- @param self Element a progress bar
--- @param value number
local function setProgress(self, value)
    value = math.min(self.progressMax, math.max(0, value))
    self.progressValue = value
    self.basaltElement.progress = value * 100 / self.progressMax
end

-- getter and setter for progress bars
local PROGRESS_VALUE = {
    get = function(element) return element.progressValue end,
    set = function(element, value)
        if value == nil then value = 0 end
        if type(value) ~= "number" then
            error("a progress bar value must be a number", 3)
        end
        setProgress(element, value)
    end
}

local function setupProgress(self, data, manager)
    local max = data.max == nil and 100 or data.max
    if type(max) ~= "number" or max <= 0 then
        return nil, "max: positive number expected"
    end
    if data.value ~= nil and type(data.value) ~= "number" then
        return nil, "value: number expected"
    end
    if data.state ~= nil then
        if type(data.state) ~= "string" or data.state == "" then
            return nil, "state: non-empty string expected"
        end
        if data.value ~= nil then return nil, "value: can't be used with state" end
    end
    if data.direction ~= nil and not DIRECTIONS[data.direction] then
        return nil, "direction: 'right', 'left', 'up' or 'down' expected"
    end
    if data.showPercentage ~= nil and type(data.showPercentage) ~= "boolean" then
        return nil, "showPercentage: boolean expected"
    end
    local barColor, colorError = resolveColor(data.barColor, "barColor")
    if colorError then return nil, colorError end
    local bar = self.basaltElement
    bar.barColor = barColor or bar.barColor
    bar.direction = data.direction or bar.direction
    bar.showPercentage = data.showPercentage == true
    self.progressMax = max

    if data.state then
        self.manager = manager
        self.stateKey = data.state
        manager:_watchState(data.state, self)
        self:refresh()
    else
        setProgress(self, data.value or 0)
    end
    return true
end

local ITEM_COLORS = {
    foreground = "fg",
    background = "bg",
    selectedForeground = "selectedFg",
    selectedBackground = "selectedBg",
}

local function normalizeItems(items)
    if type(items) ~= "table" then
        return nil, "items: table expected"
    end

    local count = 0
    for key in pairs(items) do
        count = count + 1
        if type(key) ~= "number" then
            return nil, ("items: list expected, found the key '%s'"):format(tostring(key))
        end
    end
    if count ~= #items then
        return nil, "items: list expected with no holes"
    end

    local normalized, seen = {}, {}
    for i, item in ipairs(items) do
        if type(item) == "string" then
            item = {text = item}
        elseif type(item) ~= "table" or type(item.text) ~= "string" then
            return nil, ("items: #%d must be a string or {text, value}"):format(i)
        end
        local value = item.value
        if value == nil then value = item.text end
        if seen[value] then
            return nil, ("items: duplicate value '%s'"):format(tostring(value))
        end
        seen[value] = true

        local entry = {text = item.text, value = value}
        for field, target in pairs(ITEM_COLORS) do
            local color, colorError = resolveColor(item[field], ("items: #%d %s"):format(i, field))
            if colorError then return nil, colorError end
            entry[target] = color
        end

        normalized[i] = entry
    end
    return normalized
end

--- Setup a dropdown or a list
--- @param self Element The element being built
--- @param data table part of the template
--- @return true|nil ok
--- @return string|nil message
local function setupChoice(self, data)
    
    local items, errorItems = normalizeItems(data.items)

    if not items then return nil, errorItems end

    local rowColors, colorsError = Style.rowColors(data.rowColors)
    if not rowColors then return nil, colorsError end
    self.rowColors = rowColors
    
    self.basaltElement:setItems(Style.stripe(items, rowColors))
    self.allItems = items
    self.hasItems = true

    if data.selected ~= nil then
        local index = indexOfValue(self.basaltElement, data.selected)
        if not index then
            return nil, ("selected: no item with the value '%s'"):format(tostring(data.selected))
        end
        self.basaltElement:selectItem(index, false)
    end
    return true
end

-- Describe every element's types. For each type : 
--   add            Basalt function to create the element
--   defaults       default values for properties
--   fields         fields from the template exclusively used by this type
--   events         accepted events, in addition of onClick
--   fill           without 'size', take the size of the parent
--   value          gives the getter and setter for that element type
--   setup          function(self, data) called after the creation of the Basalt element
--   formRole       role in the parent form    
--   submitOnEnter  Define if the element can submit the form with an Enter event
--   pattern        pattern imposed by the type, used if the template gives none
--   stateText      the text can use state values
--   wrap           the text wraps, the width is taken from the parent
--   canDisable     accepts the 'enabled' field and setEnabled
Element.TYPES = {
    label             = {add = "addLabel", stateText = true},
    button            = {add = "addButton", defaults = {background = "blue"}, stateText = true, canDisable = true},
    input             = {add = "addInput", fields = INPUT_FIELDS, events = {"onEnter", "onChange"}, value = TEXT_VALUE, formRole = "input", submitOnEnter = true, canDisable = true},
    checkbox          = {add = "addCheckbox", fields = CHECKBOX_FIELDS, events = {"onChange"}, value = CHECKBOX_VALUE, formRole = "input", canDisable = true},
    number            = {add = "addInput", fields = NUMBER_FIELDS, events = {"onEnter", "onChange"}, value = NUMBER_VALUE, setup = setupNumber, formRole = "input", submitOnEnter = true, canDisable = true},
    confirmFormButton = {add = "addButton", defaults = {background = "green"}, formRole = "confirm", stateText = true, canDisable = true},
    dropdown          = {add = "addDropdown", fields = CHOICE_FIELDS, events = {"onChange", "onSelect"}, value = CHOICE_VALUE, setup = setupChoice, formRole = "input", canDisable = true},
    list              = {add = "addList", fields = CHOICE_FIELDS, events = {"onChange", "onSelect"}, value = CHOICE_VALUE, setup = setupChoice, formRole = "input", canDisable = true},
    paragraph         = {add = "addLabel", fields = PARAGRAPH_FIELDS, stateText = true, wrap = true},
    tableEditor       = {add = "addFrame", fields = TableEditor.FIELDS, fill = true, setup = TableEditor.setup},
    dataTable         = {add = "addFrame", fields = DataTable.FIELDS, fill = true, setup = DataTable.setup},
    progressBar       = {add = "addProgressBar", fields = PROGRESS_FIELDS, value = PROGRESS_VALUE, setup = setupProgress},
}

--- Describe a element for error messages
--- @param data table Piece of the template or element
--- @return string description
function Element._describe(data)
    local type = tostring(data.type)
    if data.name then
        return ("%s '%s'"):format(type, tostring(data.name))
    end
    return type
end

--- Treats an empty string as an absent value.
--- @param value any Read value in the template
--- @return any value The value, or nil if the string was empty
function Element._optional(value)
    if value == "" then return nil end
    return value
end

--- Verify if every fields from the template are known for the type
--- to ensure that there is no error in the template. 
--- @param data table Piece of the template
--- @param typeData table TYPES entries corresponding to data.type
--- @return true|nil ok true if every fields are known
--- @return string|nil message Message naming the unknown field
local function checkFields(data, typeData)
    local allowed = {}
    for _, field in ipairs(COMMON_FIELDS) do allowed[field] = true end
    for _, field in ipairs(typeData.fields or {}) do allowed[field] = true end
    if typeData.canDisable then allowed.enabled = true end
    for field in pairs(data) do
        if not allowed[field] then
            return nil, ("unknown field '%s'"):format(tostring(field))
        end
    end
    if typeData.canDisable then allowed.enabled = true end
    return true
end

--- Check a state text and prepare its format
---@return string|nil format The text with every %d replaced by %s
---@return table|string integers {[position] = true} for each %d, or the error message
local function checkStateText(text)
    if type(text[1]) ~= "string" then
        return nil, "text: the first item must be a string"
    end

    for i = 2, #text do
        if type(text[i]) ~= "string" then
            return nil, "text: state keys must be strings"
        end
    end

    local integers, count, invalid = {}, 0, false
    local format = text[1]:gsub("%%(.?)", function (speficier)
        if speficier == "%" then return "%%" end
        if speficier == "s" or speficier == "d" then
            count = count + 1
            if speficier == "d" then integers[count] = true end
            return "%s"
        end
        invalid = true
    end)

    if invalid then
        return nil, "text: only %s, %d and %% are supported"
    end
    if count ~= #text - 1 then
        return nil, ("text: %d placeholders for %d keys"):format(count, #text - 1)
    end
    return format, integers
end

--- Translate parts of the template into propertie table for Basalt 
--- used in add functions on parents
--- @param parent table Parent Basalt element
--- @param data table Part of the template
--- @param typeData table TYPES entries corresponding to data.type
--- @return table|nil properties Basalt properties
--- @return string|nil message Message if a field is invalid
local function buildProperties(parent, data, typeData, manager)
    local default = typeData.defaults or {}
    local style = manager and manager.template and manager.template.style

    local classOk, classError = Style.checkClass(style, data.class)
    if not classOk then return nil, classError end

    local text = data.text

    if type(text) == "table" and typeData.stateText then
        local format, textError = checkStateText(text)
        if not format then return nil, textError end
        text = nil
    elseif text ~= nil and type(text) ~= "string" then
        return nil, "text: string expected"
    end

    if data.text ~= nil and typeData.add == "addList" then
        return nil, "text: not used by a list"
    end

    if data.text ~= nil and typeData.add == "addProgressBar" then
        return nil, "text: not used by a progress bar"
    end

    local properties = {name = data.name, text = text}

    if data.position ~= nil then
        if type(data.position) ~= "table" then
            return nil, "position: table {x, y} expected"
        end
        properties.x = data.position.x
        properties.y = data.position.y
    end

    if data.size ~= nil then
        if type(data.size) ~= "table" then
            return nil, "size: table {x, y} expected"
        end
        
        if typeData.add == "addDropdown" and data.size.y ~= nil then
            return nil, "size: a dropdown only accepts x"
        end

        properties.width = data.size.x
        properties.height = data.size.y
    elseif typeData.fill then
        properties.width = parent.width
        properties.height = parent.height
    end

    if typeData.wrap then
        local margin = data.margin or 1
        if type(margin) ~= "number" or margin < 0 or margin % 1 ~= 0 then
            return nil, "margin: positive integer or 0 expected"
        end
        properties.x = properties.x or 1 + margin
        properties.y = properties.y or 1 + margin
        properties.width = properties.width
            or math.max(1, parent.width - properties.x + 1 - margin)
    end

    local colorError

    properties.foreground, colorError =
        resolveColor(data.foreground or Style.get(style, data, "foreground") or default.foreground, "foreground")
    if colorError then return nil, colorError end

    properties.background, colorError =
        resolveColor(data.background or Style.get(style, data, "background") or default.background, "background")
    if colorError then return nil, colorError end

    if typeData.add == "addInput" then
        local inputType = Element._optional(data.inputType)
        if inputType == "password" then
            properties.replaceChar = "*"
        elseif inputType ~= nil then
            return nil, ("inputType: unknown type '%s'"):format(tostring(inputType))
        end
        properties.pattern = Element._optional(data.pattern) or typeData.pattern
        properties.maxLength = data.maxLength
    end

    if typeData.add == "addCheckbox" then
        if data.checked ~= nil and type(data.checked) ~= "boolean" then
            return nil, "checked: boolean expected"
        end
        properties.checked = data.checked
    end

    if typeData.add == "addFrame" then
        if data.scrollable ~= nil and type(data.scrollable) ~= "boolean" then
            return nil, "scrollable: boolean expected"
        end

        local mode = data.scrollbar
        if mode ~= nil and mode ~= "auto" and mode ~= "always" and mode ~= "hidden" then
            return nil, "scrollbar: 'auto', 'always' or 'hidden' expected"
        end
        properties.scrollable = data.scrollable
        properties.scrollbar = mode
    end

    return properties
end

--- Transform a action from the template into a ready to call function
--- 
--- A action can be either a name, or a list which the first element 
--- is the name and next ones are arguments
--- @param value string|table|nil Action from the template
--- @param manager table Object with the 'functions' table
--- @return function|false|nil call The call function, false if there is no action or nil if its invalid
--- @return string|nil message Message if the action is invalid
function Element._resolveAction(value, manager)
    if value == nil then return false end

    local action
    if type(value) == "string" then
        action = {value}
    elseif type(value) == "table" then
        if value[1] == nil then return false end
        action = value
    end
    if not action or type(action[1]) ~= "string" then
        return nil, "function name expected"
    end

    local handler =  manager and manager.functions and manager.functions[action[1]]

    if type(handler) ~= "function" then
        return nil, ("unknown function '%s'"):format(action[1])
    end

    return function(element, ...)
        local arguments = table.pack(...)
        for index = 2, #action do
            arguments.n = arguments.n + 1
            arguments[arguments.n] = action[index]
        end
        return handler(manager, element, table.unpack(arguments, 1, arguments.n))
    end
end

--- Bind the events from the template with the manager functions 
--- @param self Element The element under construction
--- @param data table Part of the tempalte
--- @param typeData table TYPES entries corresponding to data.type
--- @param manager table Object with the 'functions' table
--- @return table|nil bound {eventName = true/false} : true if the template defines a action for the event
--- @return string|nil message Message if a action is invalid
local function bindEvents(self, data, typeData, manager)
    local bound = {}
    local fields = {"onClick"}
    for _, field in ipairs(typeData.events or {}) do
        fields[#fields+1] = field
    end

    for _, field in ipairs(fields) do
        local call, actionError = Element._resolveAction(data[field], manager)
        if call == nil then
            return nil, ("%s: %s"):format(field, actionError)
        end
        if call then
            self.basaltElement[field](self.basaltElement, function()
                call(self)
            end)
        end
        bound[field] = call ~= false
    end
    return bound
end


--- Attach a input or confirmFormButton to its form
--- @param self Element The element under construction
--- @param typeData table TYPES entries corresponding to data.type
--- @param form table|nil The parent form
--- @param bound table bindEvents result
--- @return true|nil ok
--- @return string|nil message Message if the element is out of the form, without name or in duplicate
local function joinForm(self, typeData, form, bound)
    if not form then
        if typeData.formRole == "input" then return true end
        return nil, "must be inside a form"
    end

    if typeData.formRole == "input" then
        if type(self.name) ~= "string" or self.name == "" then
            return nil, "a form input needs a name"
        end
        for _, other in ipairs(form.inputs) do
            if other.name == self.name then
                return nil, "duplicate input name in the form"
            end
        end
        form.inputs[#form.inputs + 1] = self
        self.basaltElement:onKey(function(_, key)
            if key ~= keys.tab then return end
            local inputs = form.inputs
            for i, input in ipairs(inputs) do
                if input == self then
                    for offset = 1, #inputs - 1 do
                        local nextElement = inputs[(i + offset - 1) % #inputs + 1].basaltElement
                        if nextElement.visible and not nextElement.disabled then
                            nextElement:focus()
                            local ancestor = rawget(nextElement, "parent")
                            while ancestor do
                                if ancestor.scrollable then ancestor:ensureVisible(nextElement) end
                                ancestor = rawget(ancestor, "parent")
                            end
                            return
                        end
                    end
                    return
                end
            end
        end)
        if typeData.submitOnEnter and not bound.onEnter then
            self.basaltElement:onEnter(function() form:confirm() end)
        end
    elseif not bound.onClick then
        self.basaltElement:onClick(function() form:confirm() end)
    end
    return true
end

--- Initialize the element
--- Check the template's fields, build the properties, create the Basalt element,
--- bind the events and attach a element to its form if it has a formRole except if its inForm field is set to false.
--- @param typeData table TYPES entries corresponding to data.type
--- @param parent table Basalt container element
--- @param data table part of the template
--- @param manager table Object with the 'functions' table
--- @param form table|nil Containing form
--- @return true|nil ok
--- @return string|nil message Message if the template is invalid
function Element:_init(typeData, parent, data, manager, form)
    local fieldsOk, fieldsError = checkFields(data, typeData)
    if not fieldsOk then return nil, fieldsError end

    local properties, propertiesError = buildProperties(parent, data, typeData, manager)
    if not properties then return nil, propertiesError end

    self.name = data.name
    self.type = data.type
    self.basaltElement = parent[typeData.add](parent, properties)

    if type(data.text) == "table" then
        self.manager = manager
        self.textFormat, self.textIntegers = checkStateText(data.text)
        self.textKeys = {table.unpack(data.text, 2)}
        for _, key in ipairs(self.textKeys) do manager:_watchState(key, self) end
        self:refresh()
    end

    self.valueAccess = typeData.value
    self.canDisable = typeData.canDisable

    if typeData.setup then
        local ready, setupError = typeData.setup(self, data, manager)
        if not ready then return nil, setupError end
    end

    if data.enabled ~= nil then
        if type(data.enabled) ~= "boolean" then
            return nil, "enabled: boolean expected"
        end
        self:setEnabled(data.enabled)
    end

    local bound, bindError = bindEvents(self, data, typeData, manager)
    if not bound then return nil, bindError end

    if data.required ~= nil and type(data.required) ~= "boolean" then
        return nil, "required: boolean expected"
    end

    if data.required ~= nil and (not form or data.inForm == false) then
        return nil, "required: only for inputs in a form"
    end

    self.required = data.required

    if data.inForm ~= nil and type(data.inForm) ~= "boolean" then
        return nil, "inForm: boolean expected"
    end

    if typeData.formRole then
        local parentForm = form
        if data.inForm == false then parentForm = nil end
        return joinForm(self, typeData, parentForm, bound)
    end

    return true

end

--- Create a simple element from the template 
--- @param parent table Basalt container element
--- @param data table part of the template
--- @param manager table Object with the 'functions' table
--- @param form table|nil Containing form given by Container
--- @return Element|nil element
--- @return string|nil message Message naming the faulty element if the template is invalid
function Element.new(parent, data, manager, form)
    if type(data) ~= "table" then
        return nil, "Element: table expected, got " .. type(data)
    end

    local typeData = Element.TYPES[data.type]
    if not typeData then
        return nil, ("Element: unknown element type '%s'"):format(tostring(data.type))
    end

    local self = setmetatable({}, Element)

    local ok, initError = self:_init(typeData, parent, data, manager, form)

    if not ok then
        return nil, ("%s: %s"):format(Element._describe(data), initError)
    end

    return self
end

--- Search an element by his name. A simple element can only find itself.
--- @param name string Searched name
--- @return Element|nil element The element if the name matches
function Element:find(name)
    if self.name == name then
        return self
    end
    return nil
end

--- Set the element visible and update its state texts
function Element:show()
    self.basaltElement:setVisible(true)
    self:refresh()
end

--- Set the element hidden
function Element:hide()
    self.basaltElement:setVisible(false)
end

--- Tell if the element and all its parents are visible
--- @return boolean shown
function Element:isShown()
    local node = self.basaltElement
    while node do
        if not node.visible then return false end
        node = rawget(node, "parent")
    end
    return true
end

--- Tell if the element reacts to the user
--- @return boolean enabled
function Element:isEnabled()
    return not self.basaltElement.disabled
end

function Element:setEnabled(enabled)
    if not self.canDisable then
        error(("Element:setEnabled: %s can't be disabled"):format(Element._describe(self)), 2)
    end
    if type(enabled) ~= "boolean" then
        error("Element:setEnabled: boolean expected")
    end

    if enabled == self:isEnabled() then return end 

    local basaltElement = self.basaltElement
    if enabled then
        basaltElement.foreground = self.enabledColors.foreground
        basaltElement.background = self.enabledColors.background
    else
        self.enabledColors = {
            foreground = basaltElement.foreground,
            background = basaltElement.background,
        }
        basaltElement.foreground = colors.lightGray
        if basaltElement.background then basaltElement.background = colors.gray end
    end
    basaltElement.disabled = not enabled
end

--- Get the text of the element
--- @return string text
function Element:getText()
    return self.basaltElement:getText()
end

--- Set the text of the element
--- @param text string New text
function Element:setText(text)
    self.basaltElement:setText(text)
end

--- Get the value of an input
--- @return any value
function Element:getValue()
    if not self.valueAccess then
        error(("Element:getValue: %s has no value"):format(Element._describe(self)), 2)
    end
    return self.valueAccess.get(self)
end

--- Set the value of an input
--- @param value any New value
function Element:setValue(value)
    if not self.valueAccess then
        error(("Element:setValue: %s has no value"):format(Element._describe(self)), 2)
    end
    self.valueAccess.set(self, value)
end

--- Fill a list or a dropdown with given items with the same format as for the template
--- @param items table A table of items to fill the element
function Element:setItems(items)
    if not self.hasItems then
        error(("Element:setItems: %s has no items"):format(Element._describe(self)), 2)
    end
    local normalized, itemsError = normalizeItems(items)
    if not normalized then error("Element:setItems: " .. itemsError, 2) end

    local value = self:getValue()
    self.allItems = normalized
    showItems(self, value)
end

function Element:setFilter(text)
    if not self.hasItems and not self.dataTable then
        error(("Element:setFilter: %s has no items"):format(Element._describe(self)), 2)
    end
    if text ~= nil and type(text) ~= "string" then
        error("Element:setFilter: string expected")
    end

    if self.dataTable then return DataTable.setFilter(self, text) end

    local value = self:getValue()
    self.filter = text ~= nil and text ~= "" and text:lower() or nil
    showItems(self, value)
    self.basaltElement:setOffset(0)
end

--- Tell if an input is empty
--- @return boolean
function Element:isEmpty()
    local value = self:getValue()
    if self.type == "checkbox" then return not value end
    return value == nil or value == ""
end

--- Update the display of the element.
function Element:refresh()
    if self.dataTable then return DataTable.refresh(self) end
    if self.stateKey then
        setProgress(self, tonumber(self.manager:getState(self.stateKey)) or 0)
        return
    end
    if not self.textKeys then return end

    local values = {}
    for i, key in ipairs(self.textKeys) do
        local value = self.manager:getState(key)
        local number = self.textIntegers[i] and tonumber(value)
        if number then
            values[i] = ("%.0f"):format(math.floor(number + 0.5))
        else
            values[i] = value == nil and "" or tostring(value)
        end
        
    end
    self:setText(self.textFormat:format(table.unpack(values)))
end

function Element:_tableEditor(method)
    if not self.editor then error(method .. ": not a tableEditor", 3) end
    return self.editor
end 

function Element:_dataTable(method)
    if not self.dataTable then error(method .. ": not a dataTable", 3) end
end

function Element:getData()
    self:_dataTable("getData")
    return DataTable.getData(self)
end

function Element:addRow(row, id)
    self:_dataTable("addRow")
    return DataTable.addRow(self, row, id)
end

function Element:removeRow(id)
    self:_dataTable("removeRow")
    return DataTable.removeRow(self, id)
end

--- replace the edited data, or the rows of a dataTable
function Element:setData(data, defaults, schema)
    if self.dataTable then return DataTable.setData(self, data) end
    self:_tableEditor("setData")
    return TableEditor.setData(self, data, defaults, schema)
end

--- go back to the root, from the last saved data
function Element:open()
    self:_tableEditor("open")
    TableEditor.open(self)
end

--- returns true if changes are not saved
function Element:isDirty()
    return self:_tableEditor("isDirty").dirty
end

--- returns a copy of the data being edited
function Element:getWorkingCopy()
    self:_tableEditor("getWorkingCopy")
    return TableEditor.getWorkingCopy(self)
end

function Element:_pageShown()
    if self.onPageShown then self:onPageShown() end
end

--- nothing to do for a simple element
function Element:_pageHidden()
    if self.onPageHidden then self:onPageHidden() end
end

return Element