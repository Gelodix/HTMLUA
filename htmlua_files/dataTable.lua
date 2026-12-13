local modulePrefix = (...):match("^(.-)[^%./]+$") or ""
local Model = require(modulePrefix .. "dataTableModel")
local TableModel = require(modulePrefix .. "tableModel")

local DataTable = {}

--- Fields of the template used by the table
DataTable.FIELDS = {"data", "columns", "validate", "onRowChange", "onRowSelect"}

local MIN_HEIGHT = 4

local TYPED = {string = true, integer = true, number = true}

local function isTyped(column)
    return column ~= nil and TYPED[column.type] == true and column.choices == nil
end

local function indexOf(list, value)
    for index, other in ipairs(list) do
        if other == value then return index end
    end
end

--- Value shown by a column
local function valueOf(column, id, record)
    if column.id then return id end
    return record[column.key]
end

--- Check the shape of the records returned by 'data' function
local function checkData(data, isMap)
    if type(data) ~= "table" then return nil, "data: the function must return a table" end

    local count = 0
    for id, record in pairs(data) do
        count = count + 1
        if type(record) ~= "table" then
            return nil, ("data: the record '%s' is not a table"):format(tostring(id))
        end
    end
    if not isMap and count ~= #data then
        return nil, "data: list expected, or add an id column"
    end
    return true
end

--- show a text on the message line
local function say(view, text, color)
    view.message.foreground = color or colors.white
    view.message:setText(tostring(text or ""):sub(1, view.width))
end

--- Put the cursor, or the input, on the current cell, Does not scroll
local function move(view)
    local index = indexOf(view.shown, view.current)
    local y = index and index - view.list.offset
    local visible = y ~= nil and y >= 1 and y <= view.list.height

    view.cursor.visible = visible and not view.editing
    view.input.visible = visible and view.editing
    if not visible then return end

    local cell =  view.cells[view.column]
    for _, widget in ipairs({view.cursor, view.input}) do
        widget.x, widget.y, widget.width = cell.x, y + 1, cell.width
    end

    local value = valueOf(cell.column, view.current, view.data[view.current])
    view.cursor:setText(Model.fit(Model.cellText(cell.column, value), cell.width))
end

--- Scroll to the current row, then place the cursor
local function place(view)
    local index = indexOf(view.shown, view.current)
    if index then view.list:selectItem(index, false) end
    move(view)
end

--- Draw the rows matching the filter
local function render(view)
    local ids = Model.order(view.data, view.idColumn ~= nil, function (id)
        return Model.cellText(view.idColumn, id)
    end)

    local previous = indexOf(view.shown, view.current)
    local items = {}
    view.shown = {}
    for _, id in ipairs(ids) do
        local texts, searched = {}, {}
        for i, cell in ipairs(view.cells) do
            local column = cell.column
            local value = valueOf(column, id, view.data[id])
            texts[i] = Model.cellText(column, value)
            if column.filter ~= false then
                searched[#searched+1] = texts[i]
                if value ~= nil then searched[#searched+1] = tostring(value) end
            end
        end
        if Model.matches(view.filter, searched) then
            view.shown[#view.shown+1] = id
            items[#items+1] = {text = Model.rowText(view.cells, texts)}
        end
    end

    local offset = view.list.offset
    view.list:clearItemSelection(false)
    view.list:setItems(items)
    view.list:setOffset(offset)
    view.count:setText(("%d/%d rows"):format(#view.shown, #ids))

    if not indexOf(view.shown, view.current) then
        view.current = view.shown[math.max(1, math.min(previous or 1, #view.shown))]
    end
    place(view)
end

--- Ask the validation and the action, then keep the new value
--- @return any id Id of the row after the change
local function change(view, id, column, value)
    local record = view.data[id]
    local row = TableModel.copy(record)
    local newId, key, oldValue = id, column.key, nil

    if column.id then
        if value == id then return id end
        if view.data[value] ~= nil then
            say(view, ("'%s' already exists"):format(tostring(value)), colors.red)
            return id
        end

        newId, key, oldValue = value, nil, id
    else
        if record[key] == value then return id end
        oldValue, row[key] = record[key], value
    end

    if view.validate then
        local ok, message = view.validate(view.element, newId, TableModel.copy(row))
        if not ok then
            say(view, message or "Refused", colors.red)
            return id
        end
    end

    local data = {}
    for otherId, other in pairs(view.data) do data[otherId] = other end
    data[id] = nil
    data[newId] = row

    if view.onRowChange then
        local ok, message = view.onRowChange(view.element, newId, TableModel.copy(row), TableModel.copy(data), key, oldValue)
        if not ok then
            say(view, message or "Refused", colors.red)
            return id
        end
        say(view, "Saved " .. tostring(column.title or column.key or ""), colors.lime)
    end

    view.data = data
    if view.current == id then view.current = newId end
    render(view)
    return newId
end

--- Check the text of the input and convert it
--- @return boolean ok
--- @return any valueOrMessage
local function parse(column, text)
    if text == "" then
        if column.id or column.required then return false, "Value required" end
        if column.type ~= "string" then return true, nil end
    end
    return TableModel.validate(column, column.type, text)
end

--- Close the input and apply what was typed
--- @return any id Id of the edited row, nil when nothing was edited
local function commit(view)
    if not view.editing then return end
    view.editing = false

    local edit = view.edit
    local column = view.cells[edit.column].column
    local text, id = view.input.text, edit.id
    if text ~= edit.text then
        local ok, result = parse(column, text)
        if ok then
            id = change(view, edit.id, column, result)
        else
            say(view, result, colors.red)
        end
    end
    move(view)
    return id
end

local function startEdit(view)
    local column = view.cells[view.column].column
    local value = valueOf(column, view.current, view.data[view.current])
    local text = value == nil and "" or tostring(value)

    view.editing = true
    view.edit = {id = view.current, column = view.column, text = text}
    view.blurred = nil
    view.input:setText(text)
    place(view)
    view.input:focus()
    view.input:handleKey("key", keys["end"])
end

local function activate(view)
    if view.current == nil then return end
    local column = view.cells[view.column].column

    if column.type == "boolean" and not column.choices then
        change(view, view.current, column, not view.data[view.current][column.key])
        move(view)
    elseif isTyped(column) then
        startEdit(view)
    end
end

local function goTo(view, index, column, keepMessage)
    if #view.shown == 0 then return end
    local id = view.shown[math.max(1, math.min(#view.shown, index))]
    local otherRow = id ~= view.current

    view.current, view.column = id, column
    if not keepMessage then say(view) end
    place(view)
    if otherRow and view.onRowSelect then
        view.onRowSelect(view.element, id, TableModel.copy(view.data[id]))
    end
end

local function nextTyped(view, from)
    for offset = 1, #view.cells do
        local index = (from + offset - 1) % #view.cells + 1
        if isTyped(view.cells[index].column) then return index end
    end
end

local function onKey(view, key)
    if view.editing then return end
    view.blurred = nil

    local index = indexOf(view.shown, view.current) or 1
    local column, page = view.column, view.list.height

    if key == keys.up then goTo(view, index - 1, column)
    elseif key == keys.down then goTo(view, index + 1, column)
    elseif key == keys.left then goTo(view, index, math.max(1, column - 1))
    elseif key == keys.right then goTo(view, index, math.min(#view.cells, column + 1))
    elseif key == keys.pageUp then goTo(view, index - page, column)
    elseif key == keys.pageDown then goTo(view, index + page, column)
    elseif key == keys.home then goTo(view, 1, column)
    elseif key == keys["end"] then goTo(view, #view.shown, column)
    elseif key == keys.enter or key == keys.numPadEnter then activate(view)
    elseif key == keys.space then
        if not isTyped(view.cells[column].column) then activate(view) end
    else place(view) end
end

local function onClick(view, x, y)
    local list = view.list

    local blurred = view.blurred
    view.blurred = nil
    if blurred and os.clock() - blurred.time > 0.1 then blurred = nil end

    if list:getScrollInfo().show and x == list.width then return move(view) end

    local id
    if blurred then
        id = blurred.shown[blurred.offset + y]
        if id == blurred.id then id = blurred.newId end
    else
        id = view.shown[list.offset + y]
    end

    local index = indexOf(view.shown, id)
    if index then
        for i, cell in ipairs(view.cells) do
            if x >= cell.x and x < cell.x + cell.width then
                goTo(view, index, i, blurred ~= nil)
                return activate(view)
            end
        end
    end
    place(view)
end

local function bindWidgets(view, frame)
    local list = view.list

    view.cursor = frame:addLabel({x = 1, y = 2, width = 1, height = 1, text = "", background = colors.white, foreground = colors.black})
    view.input = frame:addInput({x = 1, y = 2, width = 1, background = colors.lightGray, foreground = colors.black})
    view.cursor.z, view.input.z = 10, 10
    view.input.visible = false

    list:onClick(function(_,_, x, y) onClick(view, x, y) end)
    list:onKey(function(_, key) onKey(view, key) end)
    list:onScroll(function () move(view) end)
    list:on("drag", function () move(view) end)

    view.cursor:onClick(function ()
        list:focus()
        say(view)
        activate(view)
    end)

    view.cursor:onScroll(function (_, direction)
        list:setOffset(list.offset + direction)
        move(view)
    end)

    view.input:onEnter(function()
        commit(view)
        list:focus()
    end)

    view.input:onKey(function (_, key)
        if key ~= keys.tab or not view.editing then return end
        local from = view.edit.column
        local id = commit(view)
        if view.current ~= id then return list:focus() end
        view.column = nextTyped(view, from)
        startEdit(view)
    end)

    view.input:on("blur", function ()
        if not view.editing then return end
        local shown, offset, id = view.shown, list.offset, view.edit.id
        local newId = commit(view)
        view.blurred = {time = os.clock(), shown = shown, offset = offset, id = id, newId = newId}
    end)
end

--- Show only the rows matching every word of the text
--- @param self Element
--- @param text string|nil
function DataTable.setFilter(self, text)
    local view = self.dataTable
    view.filter = text or ""
    view.blurred = nil
    render(view)
    view.list:setOffset(0)
    move(view)
end

function DataTable.setup(self, templateData, manager)
    local frame = self.basaltElement
    local width, height = frame.width, frame.height
    if height < MIN_HEIGHT then
        return nil, ("height: at least %d expected"):format(MIN_HEIGHT)
    end

    local columns = templateData.columns
    local ok, message = Model.checkColumns(columns)
    if not ok then return nil, message end

    local cells, layoutMessage = Model.layout(columns, width, false)
    if not cells  then return nil, layoutMessage end

    local call, actionError = self._resolveAction(templateData.data, manager)
    if call == nil then return nil, "data: " .. actionError end
    if not call then return nil, "data: function name expected" end

    local data = call(self)
    local idColumn = Model.idColumn(columns)
    local valid, dataMessage = checkData(data, idColumn ~= nil)
    if not valid then return nil, dataMessage end

    local actions = {}
    for _, field in ipairs({"validate", "onRowChange", "onRowSelect"}) do
        local action, actionMessage = self._resolveAction(templateData[field], manager)
        if action == nil then return nil, field .. ": " .. actionMessage end
        actions[field] = action or nil
    end

    local view = {
        element = self,
        data = TableModel.copy(data),
        idColumn = idColumn,
        cells = cells,
        width = width,
        filter = "",
        shown = {},
        column = 1,
        editing = false,
        validate = actions.validate,
        onRowChange = actions.onRowChange,
        onRowSelect = actions.onRowSelect,
    }

    local titles = {}
    for i, cell in ipairs(cells) do
        titles[i] = tostring(cell.column.title or cell.column.key or "")
    end
    frame:addLabel({x = 1, y = 1, width = width, background = colors.gray, text = Model.fit(Model.rowText(cells, titles), width)})

    view.list = frame:addList({x = 1, y = 2, width = width, height = height - 3})
    view.message = frame:addLabel({x = 1, y = height - 1, width = width, height = 1, text = ""})
    view.count = frame:addLabel({x = 11, y = height, text = ""})
    bindWidgets(view, frame)

    self.dataTable = view
    self.onPageShown = function () view.list:focus() end
    self.onPageHidden = function () commit(view) end
    render(view)
    return true
end

return DataTable