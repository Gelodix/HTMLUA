--- Editor of a Lua table, built inside a frame. Used by the "tableEditor" element type
local modulePrefix = (...):match("^(.-)[^%./]+$") or ""
local TableModel = require(modulePrefix .. "tableModel")

local TableEditor = {}

--- Fields of the template used by the editor
TableEditor.FIELDS = {"data", "defaults", "schema", "title", "onClose"}

local MIN_WIDTH, MIN_HEIGHT = 26, 10

--- Give the path shown on the first line. When too long, its end is kept.
local function pathText(editor, width)
    local text = TableModel.pathString(editor.path):gsub("%.", "/")
    if editor.title then
        text = text == "" and editor.title or editor.title .. "/" .. text
    else
        text = "/" .. text
    end

    local mark = editor.dirty and " *" or ""
    local room = width - #mark

    if #text > room then text = "..." .. text:sub(-(room - 3)) end
    return text .. mark
end

--- Check if the table is one of the tables opened to reach the current level.
local function isAncestor(editor, value)
    local node = editor.working
    if node == value then return true end
    for _, key in ipairs(editor.path) do
        node = node[key]
        if node == value then return true end
    end
    return false
end

--- Text of the list line for one key
local function lineText(editor, key, value, inArray)
    local path = {table.unpack(editor.path)}
    path[#path+1] = key
    local rule = TableModel.findRule(editor.schema, path) or {}

    local name = inArray and ("[%s]"):format(tostring(key)) or tostring(key)
    local kind = type(value)

    if kind == "table" then
        return name .. (isAncestor(editor, value) and " <cycle>" or  " >")
    end

    local shown if value == false and rule.nullable then
        shown = "off"
    elseif rule.hidden then
        shown = "****"
    elseif kind == "string" then
        shown = '"' .. value:gsub("\n", " ") .. '"'
    elseif kind == "function" then
        shown = "<" .. kind .. ">"
    else
        shown = tostring(value)
    end
    return name .. " = " .. shown
end

-- types that have an edit widget
local EDITABLE = {number = true, integer = true, string = true, boolean = true}

--- Show a text on the message line
local function showMessage(editor, text, color)
    editor.message.foreground = color or colors.white
    editor.message:setText((text or ""):sub(1, editor.width))
end

--- Return info about the value of a key of the current level
--- @return table|nil info {key, value, rule, type}, nil if it can't be edited
local function describe(editor, key)
    if type(key) ~= "string" and type(key) ~= "number" then return nil end

    local value = TableModel.get(editor.working, editor.path)[key]
    local path = {table.unpack(editor.path)}
    path[#path+1] = key

    local rule = TableModel.findRule(editor.schema, path) or {}

    if value == false and rule.nullable then return nil end
    if type(value) == "table" or type(value) == "function" then return nil end

    local default = TableModel.get(editor.defaults or {}, path)
    local valueType = TableModel.typeOf(rule, value, default)
    if not EDITABLE[valueType] then return nil end

    return {key = key, value = value, rule = rule, type = valueType}
end

--- Show the widgets matching the value of a key, hide them if it can't be edited
local function showEdit(editor, key)
    local info
    if key ~= nil then info = describe(editor, key) end

    editor.edited = info

    local isBoolean = info ~= nil and info.type == "boolean"
    local isText = info ~= nil and not isBoolean
    local hasStep = isText and info.type ~= "string" and type(info.rule.step) == "number"

    editor.keyLabel.visible = info ~= nil
    editor.input.visible = isText
    editor.set.visible = isText
    editor.minus.visible = hasStep
    editor.plus.visible = hasStep
    editor.toggle.visible = isBoolean
    if not info then return end

    editor.keyLabel:setText(("%s (%s)"):format(tostring(info.key), info.type):sub(1, editor.width))

    if isBoolean then
        editor.toggle:setText(tostring(info.value))
    else
        editor.input.width = editor.width - (hasStep and 15 or 7)
        editor.input.replaceChar = info.rule.hidden and "*" or false
        editor.input:setText(info.rule.hidden and "" or tostring(info.value))
    end

end

--- Rebuild the path and the list of the current level
--- @param editor table
--- @param selectKey any Key to select, nil for none
local function render(editor, selectKey, offset)
    local node = TableModel.get(editor.working, editor.path)
    local inArray = TableModel.isArray(node)
    local shownKeys = TableModel.sortedKeys(node)

    local items = {}
    for index, key in ipairs(shownKeys) do
        items[index] = {text = lineText(editor, key, node[key], inArray)}
    end
    editor.keys = shownKeys

    editor.pathLabel:setText(pathText(editor, editor.width))
    editor.list:clearItemSelection(false)
    editor.list:setItems(items)
    editor.list:setOffset(offset or 0)

    for index, key in ipairs(shownKeys) do
        if key == selectKey then editor.list:selectItem(index, false) end
    end

    showEdit(editor, selectKey)
end

--- Write the new value of the edited key in the working copy
local function changeValue(editor, value)
    local key = editor.edited.key
    local node = TableModel.get(editor.working, editor.path)

    if node[key] == value then
        showMessage(editor)
        showEdit(editor, key)
        return
    end

    node[key] = value
    editor.dirty = #TableModel.changes(editor.reference, editor.working, editor.schema) > 0
    render(editor, key, editor.list.offset)

    if editor.dirty then
        showMessage(editor, "Changed (not saved)", colors.yellow)
    else
        showMessage(editor)
    end
end

local function submit(editor)
    local edited = editor.edited
    if not edited or edited.type == "boolean" then return end
    
    local ok, result = TableModel.validate(edited.rule, edited.type, editor.input:getText(), edited.value)
    if not ok then
        showMessage(editor, result, colors.red)
        return
    end

    changeValue(editor, result)
    editor.list:focus()
end

local function stepValue(editor, direction)
    local edited = editor.edited
    if not edited then return end

    local rule = edited.rule
    local value = (tonumber(edited.value) or 0) + direction * rule.step

    if rule.min and value < rule.min then value = rule.min end
    if rule.max and value > rule.max then value = rule.max end
    changeValue(editor, value)
end

local function openLine(editor, index)
    local key = editor.keys[index]
    if key == nil then return end

    local value = TableModel.get(editor.working, editor.path)[key]
    if type(value) ~= "table" or isAncestor(editor, value) then return end

    editor.path[#editor.path + 1] = key
    render(editor, TableModel.sortedKeys(value)[1])
    showMessage(editor)
end

--- One level up, or onClose on the root
local function goBack(self)
    local editor = self.editor
    if #editor.path > 0 then
        local left = table.remove(editor.path)
        render(editor, left)
        showMessage(editor)
    elseif editor.onClose then
        editor.onClose(self)
    end
end

--- Call a provider function of the template ("data", "defaults" or "schema")
--- @return boolean ok
--- @return any tableOrMesage The table, nil if the field is absent, or the error message
local function provide(self, templateData, field, manager)
    local call, actionError = self._resolveAction(templateData[field], manager)
    if call == nil then return false, field .. ": " .. actionError end
    if not call then return true, nil end

    local value = call(self)
    if type(value) ~= "table" then
        return false, field .. ": the function must return a table"
    end
    return true, value
end

--- Build the widgets inside the frame of the element
--- @param self Element The element being built
--- @param templateData table Part of the template
--- @param manager table Object with the 'functions' table
--- @return true|nil ok
--- @return string|nil message
function TableEditor.setup(self, templateData, manager)
    local frame = self.basaltElement
    local width, height = frame.width, frame.height
    if width < MIN_WIDTH or height < MIN_HEIGHT then
        return nil, "tableEditor too small"
    end

    local title = templateData.title
    if title ~= nil and type(title) ~= "string" then
        return nil, "title: string expected"
    end

    if templateData.data == nil then return nil, "data: function name expected" end

    local values = {}
    for _, field in ipairs({"data", "defaults", "schema"}) do
        local ok, result = provide(self, templateData, field, manager)
        if not ok then return nil, result end
        values[field] = result
    end

    if not values.data then return nil, "data: function name expected" end
    
    local onClose, closeError = self._resolveAction(templateData.onClose, manager)
    if onClose == nil then return nil, "onClose: " .. closeError end
    
    local editor = {
        working = TableModel.copy(values.data),
        defaults = values.defaults,
        schema = values.schema,
        title = title,
        onClose = onClose or nil,
        path = {},
        width = width,
        reference = TableModel.copy(values.data),
        dirty = false,
    }

    self.editor = editor
    editor.pathLabel = frame:addLabel({x = 1, y = 1, text = ""})
    editor.list = frame:addList({x = 1, y = 2, width = width, height = height - 6})
    editor.back = frame:addButton({
        x = 1, y = height, width = math.floor((width - 4) / 3), height = 1,
        text = "Back", background = colors.blue,
    })

    local row = height - 3
    local function button(x, buttonWidth, text, color)
        return frame:addButton({x = x, y = row, width = buttonWidth, height = 1, text = text, background = color})
    end

    editor.keyLabel = frame:addLabel({x = 1, y = height - 4, text = ""})
    editor.input = frame:addInput({x = 1, y = row, width = width - 7})
    editor.minus = button(width - 13, 3, "-", colors.gray)
    editor.plus = button(width - 9, 3, "+", colors.gray)
    editor.set = button(width - 5, 6, "Set", colors.green)
    editor.toggle = button(1, 10, "", colors.blue)
    editor.message = frame:addLabel({x = 1, y = height - 2, text = ""})

    editor.list:onChange(function(list)
        local index = list:getSelectedIndex()
        showMessage(editor)
        showEdit(editor, index and editor.keys[index])
    end)

    editor.set:onClick(function() submit(editor) end)
    editor.input:onEnter(function() submit(editor) end)
    editor.minus:onClick(function() stepValue(editor, -1) end)
    editor.plus:onClick(function() stepValue(editor, 1) end)
    editor.toggle:onClick(function() changeValue(editor, not editor.edited.value) end)

    editor.list:onClick(function(list, _, x, y)
        if list:getScrollInfo().show and x == list.width then return end
        openLine(editor, list.offset + y)
    end)

    editor.list:onKey(function(list, key)
        local edited = editor.edited
        if key == keys.enter and edited then 
            if edited.type == "boolean" then
                changeValue(editor, not edited.value)
            else
                editor.input:focus()
                editor.input:handleKey("key", keys["end"])
            end
        elseif key == keys.enter or key == keys.right then
            openLine(editor, list:getSelectedIndex()) 
        elseif key == keys.backspace or key == keys.left then
            goBack(self)
        end
    end)

    editor.input:onKey(function (_, key)
        if key == keys.tab then editor.list:focus() end
    end)

    editor.back:onClick(function () 
        editor.list:focus()
        goBack(self) 
    end)

    self.onPageShown = function () editor.list:focus() end

    render(editor)
    return true
end

return TableEditor