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
    if #text > width then text = "..." .. text:sub(-(width - 3)) end
    return text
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

--- Rebuild the path and the list of the current level
--- @param editor table
--- @param selectKey any Key to select, nil for none
local function render(editor, selectKey)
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
    editor.list:setOffset(0)

    for index, key in ipairs(shownKeys) do
        if key == selectKey then editor.list:selectItem(index, false) end
    end
end

local function openLine(editor, index)
    local key = editor.keys[index]
    if key == nil then return end

    local value = TableModel.get(editor.working, editor.path)[key]
    if type(value) ~= "table" or isAncestor(editor, value) then return end

    editor.path[#editor.path + 1] = key
    render(editor, TableModel.sortedKeys(value)[1])
end

--- One level up, or onClose on the root
local function goBack(self)
    local editor = self.editor
    if #editor.path > 0 then
        local left = table.remove(editor.path)
        render(editor, left)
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
    }

    self.editor = editor
    editor.pathLabel = frame:addLabel({x = 1, y = 1, text = ""})
    editor.list = frame:addList({x = 1, y = 2, width = width, height = height - 6})
    editor.back = frame:addButton({
        x = 1, y = height, width = math.floor((width - 4) / 3), height = 1,
        text = "Back", background = colors.blue,
    })

    editor.list:onClick(function(list, _, x, y)
        if list:getScrollInfo().show and x == list.width then return end
        openLine(editor, list.offset + y)
    end)

    editor.list:onKey(function(list, key)
        if key == keys.enter or key == keys.right then 
            openLine(editor, list:getSelectedIndex()) 
        elseif key == keys.backspace or key == keys.left then
            goBack(self)
        end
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