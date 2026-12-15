--- Editor of a Lua table, built inside a frame. Used by the "tableEditor" element type
local modulePrefix = (...):match("^(.-)[^%./]+$") or ""
local TableModel = require(modulePrefix .. "tableModel")
local ChoiceList = require(modulePrefix .. "choiceList")

local TableEditor = {}

--- Fields of the template used by the editor
TableEditor.FIELDS = {"data", "defaults", "schema", "title", "onClose", "onSave", "validate"}

local MIN_WIDTH, MIN_HEIGHT = 26, 10
local DELETE_DELAY = 3 -- seconds to confirm a deletion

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

--- Returns the path of a key of the current level
local function childPath(editor, key)
    local path = {table.unpack(editor.path)}
    path[#path+1] = key
    return path
end

--- Returns the keys of a table of the current level, without the hidden ones
local function visibleKeys(editor, node)
    local all = {}
    for key in pairs(node) do all[key] = true end

    local levelRule = TableModel.findRule(editor.schema, editor.path)
    for name, field in pairs(levelRule and levelRule.fields or {}) do
        if field.optional and node[name] == nil then all[name] = true end
    end


    local list = {}
    for _, key in ipairs(TableModel.sortedKeys(all)) do
        local rule = TableModel.findRule(editor.schema, childPath(editor, key))
        if not (rule and rule.hiddenKey) then list[#list+1] = key end
    end
    return list
end

--- Text of the list line for one key
local function lineText(editor, key, value, inArray)
    local rule = TableModel.findRule(editor.schema, childPath(editor, key)) or {}

    local name = rule.label or (inArray and ("[%s]"):format(tostring(key)) or tostring(key))
    local kind = type(value)

    if value == nil then return name .. " = (not set)" end

    if kind == "table" then
        local entryTitle = rule.title and value[rule.title]
        if type(entryTitle) == "string" or type(entryTitle) == "number" then
            name = name .. " " .. tostring(entryTitle)
        end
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
    editor.confirmDiscard = false
    editor.message.foreground = color or colors.white
    editor.message:setText((text or ""):sub(1, editor.width))
end

--- Return info about the value of a key of the current level
--- @return table|nil info {key, value, rule, type}, nil if it can't be edited
local function describe(editor, key)
    if type(key) ~= "string" and type(key) ~= "number" then return nil end

    local value = TableModel.get(editor.working, editor.path)[key]
    if type(value) == "function" then return nil end

    local path = childPath(editor, key)
    local rule = TableModel.findRule(editor.schema, path) or {}
    local default = TableModel.get(editor.defaults or {}, path)
    local info = {
        key = key, path = path, value = value, rule = rule, type = TableModel.typeOf(rule, value, default),
    }

    if TableModel.inherited(editor.schema, path, "readOnly") then
        info.widget = "readOnly"
    elseif value == nil then
        info.widget = "absent"
    elseif value == false and rule.nullable then
        info.widget = "off"
    elseif type(value) == "table" then
        if not rule.nullable then return nil end
        info.widget = "table"
    elseif rule.choices then
        info.widget, info.type = "choice", "choice"
    elseif info.type == "boolean" then
        info.widget = "toggle"
    elseif EDITABLE[info.type] then
        info.widget = "text"
    else
        return nil
    end
    return info
end

local function closeChoice(editor)
    if editor.picker and editor.picker:isOpen() then
        editor.picker:close()
        editor.list:focus()
    end
end

--- Show the widgets matching the value of a key, hide them if it can't be edited
local function showEdit(editor, key)
    closeChoice(editor)
    local info
    if key ~= nil then info = describe(editor, key) end

    editor.edited = info
    editor.selectedKey = key
    editor.pendingDelete = nil
    editor.adding = false
    editor.set:setText("Set")
    editor.del:setText("Del")

    
    local widget = info and info.widget
    local isText = widget == "text"
    local hasStep = isText and info.type ~= "string" and type(info.rule.step) == "number"
    local canBeOff = info ~= nil and info.rule.nullable == true and widget ~= "off" and widget ~= "readOnly"
    
    local siblings = TableModel.get(editor.working, editor.path)
    local keyRule = key ~= nil and TableModel.findRule(editor.schema, childPath(editor, key)) or {}
    local present = key ~= nil and siblings[key] ~= nil
    local locked = key ~= nil and TableModel.inherited(editor.schema, childPath(editor, key), "readOnly") == true
    local canBeDeleted = present and not locked and (editor.kind ~= nil or keyRule.optional == true)
    local canBeMoved = editor.ordered and type(key) == "number"
    

    editor.keyLabel.visible = info ~= nil or canBeDeleted
    editor.input.visible = isText
    editor.set.visible = isText
    editor.minus.visible = hasStep
    editor.plus.visible = hasStep
    editor.toggle.visible = widget == "toggle" or widget == "choice" or widget == "off" or widget == "absent"
    editor.off.visible = canBeOff
    editor.del.visible = canBeDeleted
    editor.up.visible = canBeMoved and key > 1
    editor.down.visible = canBeMoved and siblings[key + 1] ~= nil

    local right = editor.width
    local function place(button, buttonWidth)
        button.x = right - buttonWidth + 1
        right = right - buttonWidth - 1
    end
    if canBeOff then place(editor.off, 5) end
    if canBeDeleted then place(editor.del, 5) end

    if canBeMoved then
        place(editor.down, 3)
        place(editor.up, 3)
    end


    local room = right
    if not info then 
        if canBeDeleted then
            local value = TableModel.get(editor.working, editor.path)[key]
            local rule = TableModel.findRule(editor.schema, childPath(editor, key)) or {}
            local title = ("%s (%s)"):format(rule.label or tostring(key), rule.type or type(value))
            editor.keyLabel:setText(title:sub(1, room))
        end
        return 
    end

    local title = ("%s (%s)"):format(info.rule.label or tostring(info.key), info.type or "?")
    if widget == "readOnly" then title = title .. " read only" end
    if info.rule.help then title = title .. " - " .. info.rule.help end
    editor.keyLabel:setText(title:sub(1, editor.width - (canBeOff and 6 or 0)))

    if widget == "toggle" then
        editor.toggle.width = 10
        editor.toggle:setText(tostring(info.value))
    elseif widget == "choice" then
        editor.toggle.width = math.min(editor.width, 20)
        editor.toggle:setText(tostring(info.value))
    elseif widget == "off" then
        editor.toggle.width = 10
        editor.toggle:setText("On")
    elseif widget == "absent" then
        editor.toggle.width = 10
        editor.toggle:setText("Add")
    elseif isText then
        editor.input.width = editor.width - (hasStep and 15 or 7)
        editor.input.replaceChar = info.rule.hidden and "*" or false
        editor.input:setText(info.rule.hidden and "" or tostring(info.value))
    end

end

--- return "list" or "map" if entries can be added to the current level
local function entriesKind(editor)
    if TableModel.inherited(editor.schema, editor.path, "readOnly") then return nil end

    local default
    if editor.defaults then default = TableModel.get(editor.defaults, editor.path) end

    return TableModel.entriesKind(TableModel.findRule(editor.schema, editor.path), TableModel.get(editor.working, editor.path), default)
end

--- Rebuild the path and the list of the current level
--- @param editor table
--- @param selectKey any Key to select, nil for none
local function render(editor, selectKey, offset)
    local node = TableModel.get(editor.working, editor.path)
    local kind = entriesKind(editor)
    local inArray = kind == "list" or TableModel.isArray(node)
    local shownKeys = visibleKeys(editor, node)

    local items = {}
    for index, key in ipairs(shownKeys) do
        items[index] = {text = lineText(editor, key, node[key], inArray)}
    end
    editor.keys = shownKeys
    editor.kind = kind
    local levelRule = TableModel.findRule(editor.schema, editor.path)
    editor.ordered = kind == "list" and levelRule ~= nil and levelRule.ordered == true
    editor.addLine = nil
    if kind then
        editor.addLine = #items + 1
        items[editor.addLine] = {text = "[+ Add]", fg = colors.lime}
    end

    editor.pathLabel:setText(pathText(editor, editor.width))
    editor.list:clearItemSelection(false)
    editor.list:setItems(items)
    editor.list:setOffset(offset or 0)

    for index, key in ipairs(shownKeys) do
        if key == selectKey then editor.list:selectItem(index, false) end
    end
    if editor.addLine == 1 then editor.list:selectItem(1, false) end

    showEdit(editor, selectKey)
end

--- Redraw after a modification of the working copy, and select the modified key
local function afterChange(editor, key)
    editor.dirty = #TableModel.changes(editor.reference, editor.working, editor.schema) > 0
    render(editor, key, editor.list.offset)

    if editor.dirty then
        showMessage(editor, "Changed (not saved)", colors.yellow)
    else
        showMessage(editor)
    end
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
    afterChange(editor, key)
end

--- Add a new entry in the current level, from its definition in the schema
local function addEntry(editor, key)
    local node = TableModel.get(editor.working, editor.path)
    node[key] = TableModel.newValue(TableModel.findRule(editor.schema, childPath(editor, key)))
    afterChange(editor, key)
end

local function askName(editor)
    showEdit(editor, nil)
    showMessage(editor)
    editor.adding = true

    editor.keyLabel.visible = true
    editor.keyLabel:setText("New entry name")
    editor.input.visible = true
    editor.input.width = editor.width - 7
    editor.input.replaceChar = false
    editor.input:setText("")
    editor.set.visible = true
    editor.set:setText("OK")
    editor.input:focus()
end

local function submitName(editor)
    local name = editor.input:getText()
    local node = TableModel.get(editor.working, editor.path)

    if name == "" then
        showMessage(editor, "Name required", colors.red)
    elseif node[name] ~= nil or (tonumber(name) and node[tonumber(name)] ~= nil) then
        showMessage(editor, "Name already used", colors.red)
    else
        addEntry(editor, name)
        editor.list:focus()
    end
end

local function startAdd(editor)
    if editor.kind == "list" then
        addEntry(editor, #TableModel.get(editor.working, editor.path) + 1)
    else
        askName(editor)
    end
end

--- delete an entry of the current level, then select its neighbour
local function deleteEntry(editor, key)
    local node = TableModel.get(editor.working, editor.path)
    local position = 1
    for index, shown in ipairs(editor.keys) do
        if shown == key then position = index end
    end

    if editor.kind == "list" and type(key) == "number" then
        table.remove(node, key)
    else
        node[key] = nil
    end

    local remaining = visibleKeys(editor, node)
    afterChange(editor, remaining[math.min(position, #remaining)])
end

local function pressDelete(editor)
    local key = editor.selectedKey
    if key == nil then return end

    local now = editor.clock()
    local pending = editor.pendingDelete
    if pending and pending.key == key and now - pending.time <= DELETE_DELAY then
        deleteEntry(editor, key)
        return
    end

    editor.pendingDelete = {key = key, time = now}
    editor.del:setText("Sure?")
    showMessage(editor, "Click again to delete", colors.orange)
end

local function moveEntry(editor, direction)
    local key = editor.selectedKey
    if type(key) ~= "number" then return end

    local node = TableModel.get(editor.working, editor.path)
    local target = key + direction
    if node[target] == nil then return end

    node[key], node[target] = node [target], node[key]
    afterChange(editor, target)
end

local function submit(editor)
    if editor.adding then
        submitName(editor)
        return
    end

    local edited = editor.edited
    if not edited or edited.widget ~= "text" then return end
    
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

--- Choose the value following the current one, going back to the first after the last
local function openChoice(editor)
    local edited = editor.edited
    local choices = edited.rule.choices
    if type(choices) == "string" then
        choices = editor.providers[choices](editor.element, TableModel.copy(editor.working), TableModel.pathString(edited.path))
    end
    if type(choices) ~= "table" or #choices == 0 then
        showMessage(editor, "No choice available", colors.red)
        return
    end

    editor.list:focus()
    editor.picker:openFor(editor.toggle, choices, edited.value)
end

--- put back a copy of the default value
local function restoreDefault(editor)
    local default = TableModel.get(editor.defaults or {}, editor.edited.path)
    if default == nil or default == false then 
        showMessage(editor, "No default value to restore", colors.red)
        return
    end
    changeValue(editor, TableModel.copy(default))
end

local function activate(editor)
    local widget = editor.edited and editor.edited.widget
    if widget == "toggle" then 
        changeValue(editor, not editor.edited.value)
    elseif widget == "choice" then
        openChoice(editor)
    elseif widget == "off" then
        restoreDefault(editor)
    elseif widget == "absent" then
        addEntry(editor, editor.edited.key)
    end

end

local function openLine(editor, index)
    if index ~= nil and index == editor.addLine then
        startAdd(editor)
        return
    end

    local key = editor.keys[index]
    if key == nil then return end

    local value = TableModel.get(editor.working, editor.path)[key]
    if type(value) ~= "table" or isAncestor(editor, value) then return end

    editor.path[#editor.path + 1] = key
    render(editor, visibleKeys(editor, value)[1])
    showMessage(editor)
end

--- checks the data and give it to onSave
local function save(editor)
    if not editor.onSave then return end

    local changes = TableModel.changes(editor.reference, editor.working, editor.schema)
    if #changes == 0 then
        showMessage(editor, "Nothing to save")
        return
    end

    if editor.validate then
        local ok, message = editor.validate(editor.element, TableModel.copy(editor.working))
        if not ok then
            showMessage(editor, message or "Invalid data", colors.red)
            return
        end
    end

    local ok, message = editor.onSave(editor.element, TableModel.copy(editor.working), TableModel.copy(changes))
    if not ok then
        showMessage(editor, message or "Save failed", colors.red)
        return
    end

    editor.reference = TableModel.copy(editor.working)
    editor.dirty = false

    for _, change in ipairs(changes) do
        if change.restart then editor.restart.visible = true end
    end
    editor.pathLabel:setText(pathText(editor, editor.width))
    showMessage(editor, message or "Saved", colors.green)
end

--- go back to last saved data
local function discard(editor)
    editor.working = TableModel.copy(editor.reference)
    editor.dirty = false
    editor.path = {}
    render(editor)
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
        if editor.dirty and not editor.confirmDiscard then
            showMessage(editor, "Unsaved! Back to discard", colors.orange)
            editor.confirmDiscard = true
            return
        end
        if editor.dirty then discard(editor) end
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

local function findProviders(self, manager, rule, where, providers)
    if type(rule.choices) == "string" then
        local call, choicesError = self._resolveAction(rule.choices, manager)
        if not call then
            return ("schema '%s': choices: %s"):format(where, choicesError or "function name expected")
        end
        providers[rule.choices] = call
    end

    if rule.entry then
        local message = findProviders(self, manager, rule.entry, where .. ".*", providers)
        if message then return message end
    end

    for key, field in pairs(rule.fields or {}) do
        local message = findProviders(self, manager, field, where .. "." .. key, providers)
        if message then return message end
    end

end

--- resolve every "choices" function of a shema
--- @return table|nil providers
--- @return string|nil message
local function resolveProviders(self, manager, schema)
    local providers = {}
    for schemaPath, rule in pairs(schema or {}) do
        local message = findProviders(self, manager, rule, schemaPath, providers)
        if message then return nil, message end
    end
    return providers
end 

--- replace the edited data.
--- @return true|nil ok
--- @return string|nil message Nothing change when there is an error
function TableEditor.setData(self, data, defaults, schema)
    local editor = self.editor
    if type(data) ~= "table" then return nil, "data: table expected" end
    if defaults ~= nil and type(defaults) ~= "table" then return nil, "defaults: table expected" end
    if schema ~= nil and type(schema) ~= "table" then return nil, "schema: table expected" end

    schema = schema or editor.schema
    local providers, message = resolveProviders(self, editor.manager, schema)
    if not providers then return nil, message end

    editor.defaults = defaults or editor.defaults
    editor.schema = schema
    editor.providers = providers
    editor.reference = TableModel.copy(data)
    discard(editor)
    return true
end

--- go back to the root, unsaved changes are lost
function TableEditor.open(self)
    discard(self.editor)
end

function TableEditor.getWorkingCopy(self)
    return TableModel.copy(self.editor.working)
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
    
    local actions = {}
    for _, field in ipairs({"onClose", "onSave", "validate"}) do
        local call, actionError = self._resolveAction(templateData[field], manager)
        if call == nil then return nil, field .. ": " .. actionError end
        actions[field] = call or nil
    end

    local providers, providersMessage = resolveProviders(self, manager, values.schema) 
    if not providers then return nil, providersMessage end
    
    local editor = {
        working = TableModel.copy(values.data),
        defaults = values.defaults,
        schema = values.schema,
        title = title,
        onClose = actions.onClose,
        onSave = actions.onSave,
        validate = actions.validate,
        reboot = os.reboot,
        path = {},
        width = width,
        reference = TableModel.copy(values.data),
        dirty = false,
        providers = providers,
        element = self,
        clock = os.clock,
        manager = manager,
    }

    self.editor = editor
    editor.pathLabel = frame:addLabel({x = 1, y = 1, text = ""})
    editor.list = frame:addList({x = 1, y = 2, width = width, height = height - 6})

    local bottomWidth = math.floor((width - 4) / 3)
    local function bottomButton(position, text, color)
        return frame:addButton({x = 1 + (position - 1) * (bottomWidth + 1), y = height, width = bottomWidth, height = 1, text = text, background = color})
    end
    editor.back = bottomButton(1, "Back", colors.blue)
    editor.save = bottomButton(2, "Save", colors.green)
    editor.restart = bottomButton(3, "Restart", colors.orange)
    editor.save.visible = editor.onSave ~= nil
    editor.restart.visible = false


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
    editor.off = frame:addButton({x = width - 4, y = height - 4, width = 5, height = 1, text = "Off", background = colors.red})
    editor.message = frame:addLabel({x = 1, y = height - 2, text = ""})
    editor.del = frame:addButton({x = width - 4, y = height - 4, width = 5, height = 1, text = "Del", background = colors.red})
    editor.up = frame:addButton({x = width - 12, y = height - 4, width = 3, height = 1, text = "^", background = colors.gray})
    editor.down = frame:addButton({x = width - 8, y = height - 4, width = 3, height = 1, text = "v", background = colors.gray})
    ChoiceList.register(frame)
    editor.picker = frame:addChoiceList()
    editor.picker:onPick(function (_, value) changeValue(editor, value) end)

    editor.list:onChange(function(list)
        local index = list:getSelectedIndex()
        showMessage(editor)
        showEdit(editor, index and editor.keys[index])
    end)

    editor.set:onClick(function() submit(editor) end)
    editor.input:onEnter(function() submit(editor) end)
    editor.minus:onClick(function() stepValue(editor, -1) end)
    editor.plus:onClick(function() stepValue(editor, 1) end)
    editor.toggle:onClick(function() activate(editor) end)
    editor.off:onClick(function() changeValue(editor, false) end)
    editor.del:onClick(function() pressDelete(editor) end)
    editor.up:onClick(function() moveEntry(editor, -1) end)
    editor.down:onClick(function() moveEntry(editor, 1) end)
    editor.save:onClick(function() save(editor) end)
    editor.restart:onClick(function() editor.reboot() end)

    editor.list:onClick(function(list, _, x, y)
        if list:getScrollInfo().show and x == list.width then return end
        openLine(editor, list.offset + y)
    end)

    editor.list:onKey(function(list, key)
        local widget = editor.edited and editor.edited.widget
        if key == keys.enter and widget == "text" then 
            editor.input:focus()
            editor.input:handleKey("key", keys["end"])
        elseif key == keys.enter and (widget == "toggle" or widget == "choice" or widget == "off" or widget == "absent") then
            activate(editor)
        elseif key == keys.enter or key == keys.right then
            openLine(editor, list:getSelectedIndex()) 
        elseif key == keys.delete and editor.del.visible then
            pressDelete(editor)
        elseif key == keys.delete and editor.off.visible then
            changeValue(editor, false)
        elseif key == keys.s then
            save(editor)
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
    self.onPageHidden = function () editor.picker:close() end

    render(editor)
    return true
end

return TableEditor