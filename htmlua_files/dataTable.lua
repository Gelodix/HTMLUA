local modulePrefix = (...):match("^(.-)[^%./]+$") or ""
local Model = require(modulePrefix .. "dataTableModel")
local TableModel = require(modulePrefix .. "tableModel")
local ChoiceList = require(modulePrefix .. "choiceList")
local Style = require(modulePrefix .. "style")

local DataTable = {}

--- Fields of the template used by the table
DataTable.FIELDS = {"data", "columns", "canAdd", "canRemove", "highlightedBackground", "highlightedForeground",
    "validate", "onRowAdd", "onRowChange", "onRowRemove", "onRowSelect", "rowColors",
    "headerBackground", "headerForeground", "footerBackground", "footerForeground",
}

local COLOR_FIELDS = {
    "highlightedBackground", "highlightedForeground", "headerBackground", "headerForeground", "footerBackground", "footerForeground",
}

local MIN_HEIGHT = 4
local DELETE_DELAY = 3
local DRAFT = {}

local TYPED = {string = true, integer = true, number = true}

local function isTyped(column)
    return column ~= nil and column.compute == nil and TYPED[column.type] == true and column.choices == nil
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

local function valueAt(view, id, column)
    local compute  = view.computes[column]
    if compute then
        local row = view.data[id]
        if id == DRAFT then id, row = view.draft.id, view.draft.row end
        return compute(view.element, id, TableModel.copy(row))
    end
    if id == DRAFT then
        if column.id then return view.draft.id end
        return view.draft.row[column.key]
    end
    return valueOf(column, id, view.data[id])
end

--- Text shown for a value: what 'format' returns, else the plain value
local function textOf(view, column, id, value)
    local format = view.formats[column]
    if not format or value == nil then return Model.cellText(column, value) end
    local row = view.data[id]
    if id == DRAFT then id, row = view.draft.id, view.draft.row end
    return tostring(format(view.element, value, id, TableModel.copy(row)) or "")
end

local function cellShown(view, cell, id)
    if not cell.column then return view.pending == id and "?" or "X" end
    return textOf(view, cell.column, id, valueAt(view, id, cell.column))
end

--- show a text on the message line
local function say(view, text, color)
    view.message.foreground = color or view.footerForeground or colors.white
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

    if not view.choosing then
        view.cursor:setText(Model.fit(cellShown(view, cell, view.current), cell.width))
    end
end

--- Scroll to the current row, then place the cursor
local function place(view)
    local index = indexOf(view.shown, view.current)
    if index then view.list:selectItem(index, false) end
    move(view)
end

local function sortKey(view, column, id)
    local value = valueAt(view, id, column)
    local sorter = view.sorters[column]
    if sorter then 
        local row = view.data[id]
        return sorter(view.element, value, id, TableModel.copy(row))
    end
    if column.type == "boolean" then return value == true end
    if type(value) == "string" then return textOf(view, column, id, value) end
    return value
end

local function headerText(view)
    local titles = {}
    for i, cell in ipairs(view.cells) do
        local column = cell.column
        local title = column and tostring(column.title or column.key or "") or ""
        if view.sort and column == view.sort.column then
            title = title:sub(1, cell.width - 1) .. (view.sort.descending and "\31" or "\30")
        end
        titles[i] = title
    end
    return Model.fit(Model.rowText(view.cells, titles), view.width)
end

--- Draw the rows matching the filter
local function render(view)
    local ids = Model.order(view.data, view.idColumn ~= nil, function (id)
        return textOf(view, view.idColumn, id, id)
    end)

    if view.sort then
        ids = Model.sort(ids, function(id) return sortKey(view, view.sort.column, id) end, view.sort.descending)
    end

    local function lineText(id)
        local texts = {}
        for i, cell in ipairs(view.cells) do texts[i] = cellShown(view, cell, id) end
        return Model.rowText(view.cells, texts)
    end

    local previous = indexOf(view.shown, view.current)
    local items = {}
    view.shown = {}
    for _, id in ipairs(ids) do
        local searched = {}
        for i, cell in ipairs(view.cells) do
            local column = cell.column
            if column and column.filter ~= false then
                local value = valueAt(view, id, column)
                searched[#searched+1] = textOf(view, column, id, value)
                if value ~= nil then searched[#searched+1] = tostring(value) end
            end
        end
        if Model.matches(view.filter, searched) then
            view.shown[#view.shown+1] = id
            items[#items+1] = {text = lineText(id)}
        end
    end

    view.count:setText(("%d/%d rows"):format(#view.shown, #ids))

    if view.draft then
        view.shown[#view.shown+1] = DRAFT
        items[#items+1] = {text = lineText(DRAFT)}
    end

    local offset = view.list.offset
    view.list:clearItemSelection(false)
    view.list:setItems(Style.stripe(items, view.rowColors))
    view.list:setOffset(offset)
    

    if not indexOf(view.shown, view.current) then
        view.current = view.shown[math.max(1, math.min(previous or 1, #view.shown))]
    end
    place(view)
end



--- Copy the collection, with the records shared
local function shallow(data)
    local result = {}
    for id, record in pairs(data) do result[id] = record end
    return result
end

--- Tell if every required cell of the row being added has a value
local function isComplete(view)
    for _, cell in ipairs(view.cells) do
        local column = cell.column
        if column and (column.id or column.required) then
            local value = valueAt(view, DRAFT, column)
            if value == nil or value == "" then return false end
        end
    end
    return true
end

--- Add the draft of the data when it is complete and accepted
--- @return any id Id of the new row
local function tryCreate(view)
    if not isComplete(view) then
        render(view)
        return DRAFT
    end

    local id = view.idColumn and view.draft.id or #view.data + 1
    local row = view.draft.row

    local function refuse(message)
        say(view, message or "Refused", colors.red)
        render(view)
        return DRAFT
    end

    if view.data[id] ~= nil then return refuse(("'%s' already exists"):format(tostring(id))) end

    if view.validate then
        local ok, message = view.validate(view.element, id, TableModel.copy(row))
        if not ok then return refuse(message) end
    end

    local data = shallow(view.data)
    data[id] = row

    if view.onRowAdd then
        local ok, message = view.onRowAdd(view.element, id, TableModel.copy(row), TableModel.copy(data))
        if not ok then return refuse(message) end
    end

    view.data = data
    view.draft = nil
    if view.current == DRAFT then view.current = id end
    say(view, "Row added", colors.lime)
    render(view)
    return id
end

--- Remove a row, once confirmed
local function remove(view, id)
    local data = shallow(view.data)
    if view.idColumn then data[id] = nil else table.remove(data, id) end
    view.pending = nil

    if view.onRowRemove then
        local ok, message = view.onRowRemove(view.element, id, TableModel.copy(view.data[id]), TableModel.copy(data))
        if not ok then
            say(view, message or "Refused", colors.red)
            return render(view)
        end
    end

    view.data = data
    say(view, "Row deleted", colors.lime)
    render(view)
end

local function delete(view)
    local id = view.current
    if not view.removable or id == nil then return end

    if id == DRAFT then
        view.draft = nil
        say(view, "New row discarded", colors.orange)
        return render(view)
    end

    if view.pending == id and view.clock() - view.pendingAt <= DELETE_DELAY then
        return remove(view, id)
    end
    view.pending, view.pendingAt = id, view.clock()
    say(view, "Delete again to confirm", colors.orange)
    render(view)
end

--- Ask the validation and the action, then keep the new value
--- @return any id Id of the row after the change
local function change(view, id, column, value)
    view.pending = nil

    if id == DRAFT then
        if column.id then
            if view.data[value] ~= nil then
                say(view, ("'%s' already exists"):format(tostring(value)), colors.red)
                return DRAFT
            end
            view.draft.id = value
        else
            view.draft.row[column.key] = value
        end
        return tryCreate(view)
    end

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

    local data = shallow(view.data)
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

local function closeChoice(view)
    if not view.choosing then return end
    view.choosing = nil
    view.picker:close()
    move(view)
end

local function choicesOf(view, column, id)
    if type(column.choices) == "table" then
        return column.choices
    end

    local row = view.data[id]
    if id == DRAFT then id, row = view.draft.id, view.draft.row end
    return view.providers[column](view.element, id, TableModel.copy(row))
end

local function openChoices(view)
    local id, index = view.current, view.column

    local last = view.lastCancelled
    view.lastCancelled = nil
    if last and last.id == id and last.column == index and os.clock() - last.time <= 0.1 then return end

    local column =view.cells[index].column
    local choices = choicesOf(view, column, id)
    if type(choices) ~= "table" or #choices == 0 then
        return say(view, "No choice available", colors.red)
    end

    place(view)
    view.choosing = {id = id, column = index}
    view.picker:openFor(view.cursor, choices, valueAt(view, id, column))
end

local function startEdit(view)
    local column = view.cells[view.column].column
    local value = valueAt(view, view.current, column)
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
    if not column then return delete(view) end
    if column.compute then return end

    if column.choices then
        openChoices(view)
    elseif column.type == "boolean" then
        change(view, view.current, column, not valueAt(view, view.current, column))
        move(view)
    elseif isTyped(column) then
        startEdit(view)
    end
end

local function goTo(view, index, column, keepMessage)
    if #view.shown == 0 then return end
    local id = view.shown[math.max(1, math.min(#view.shown, index))]
    local otherRow = id ~= view.current
    local otherCell = otherRow or column ~= view.column

    view.current, view.column = id, column
    if not keepMessage then say(view) end

    local redraw = false
    if view.pending ~= nil and otherCell then
        view.pending, redraw = nil, true
    end
    if view.draft and id ~= DRAFT then
        view.draft, redraw = nil, true
        if not keepMessage then say(view, "New row discarded", colors.orange) end
    end
    if redraw then render(view) else place(view) end

    if otherRow and id ~= DRAFT and view.onRowSelect then
        view.onRowSelect(view.element, id, TableModel.copy(view.data[id]))
    end
end

local function onHeaderClick(view, x)
    for _, cell in ipairs(view.cells) do
        local column = cell.column
        if column and column.sort ~= false and x >= cell.x and x < cell.x + cell.width then
            local sort = view.sort
            if not sort or sort.column ~= column then
                view.sort = {column = column}
            elseif not sort.descending then
                sort.descending = true
            else
                view.sort = nil
            end

            view.pending, view.blurred = nil, nil
            view.header:setText(headerText(view))
            render(view)

            if view.draft then say(view, "New row discarded", colors.orange) end
            view.list:setOffset(0)
            goTo(view, 1, view.column, true)
        end
    end
end

local function newRow(view, values)
    local row = TableModel.copy(values or {})
    for _, cell in ipairs(view.cells) do
        local column = cell.column
        if column and not column.id and not column.compute and row[column.key] == nil then
            row[column.key] = TableModel.copy(column.default)
            if row[column.key] == nil and column.type == "boolean" then row[column.key] = false end
        end
    end
    return row
end

--- Start a new row with the default values
local function add(view)
    if not view.addable then return end

    if not view.draft then
        view.draft = {row = newRow(view)}
    end

    view.pending = nil
    view.current = DRAFT
    say(view, "New row")
    if tryCreate(view) ~= DRAFT then return view.list:focus() end

    for index, cell in ipairs(view.cells) do
        local column = cell.column
        if column and (column.id or column.required) and (isTyped(column) or column.choices) then
            local value = valueAt(view, DRAFT, column)
            if value == nil or value == "" then
                view.column = index
                view.list:focus()
                return activate(view)
            end
        end
    end
    view.list:focus()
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
    elseif key == keys.delete then delete(view)
    elseif key == keys.insert then add(view)
    elseif key == keys.space then
        if not isTyped(view.cells[column].column) then activate(view) end
    else place(view) end
end

local function onClick(view, x, y)
    local list = view.list

    view.lastCancelled = nil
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

    local function scrolled()
        if view.choosing then
            closeChoice(view)
            list:focus()
        end
        move(view)
    end

    list:onScroll(scrolled)
    list:on("drag", scrolled)

    view.picker = frame:addChoiceList(view.highlight)
    view.picker:onPick(function (_, value)
        local choosing = view.choosing
        view.choosing = nil
        change(view, choosing.id, view.cells[choosing.column].column, value)
        move(view)
    end)

    view.picker:onCancel(function (_, byBlur)
        local choosing = view.choosing
        view.choosing = nil
        if byBlur then
            view.lastCancelled = {id = choosing.id, column = choosing.column, time = os.clock()}
        end
        move(view)
    end)

    view.cursor:onClick(function ()
        list:focus()
        say(view)
        activate(view)
    end)

    view.cursor:onScroll(function (_, direction)
        list:setOffset(list.offset + direction)
        scrolled()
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

--- Prepare a change of the data made by the program
--- @param dropInput boolean The row of the input is removed or replaced
local function beforeChange(view, dropInput)
    if view.choosing then
        closeChoice(view)
        view.list:focus()
    end
    if view.editing and dropInput then
        view.editing = false
        view.list:focus()
    end
    view.blurred, view.pending = nil, nil
end

local function shift(view, first, delta)
    local function follow(id)
        if type(id) == "number" and id >= first then return id + delta end
        return id
    end
    view.current = follow(view.current)
    if view.editing then view.edit.id = follow(view.edit.id) end
end

--- Replace every row
--- @param self Element
--- @param data table
--- @return true|nil ok
--- @return string|nil message
function DataTable.setData(self, data)
    local view = self.dataTable
    if type(data) ~= "table" then return nil, "data: table expected" end
    local valid, message = checkData(data, view.idColumn ~= nil)
    if not valid then return nil, message end

    beforeChange(view, true)
    view.draft = nil
    view.data = TableModel.copy(data)
    say(view)
    render(view)
    return true
end

--- Return a copy of the table data
function DataTable.getData(self)
    return TableModel.copy(self.dataTable.data)
end

--- Add a row
--- @param self Element
--- @param row table Missing values take the default of their column
--- @param id any Key of a map, or position in a list (at the end if nil)
--- @return true|nil ok
--- @return any idOrMessage
function DataTable.addRow(self, row, id)
    local view = self.dataTable
    if type(row) ~= "table" then return nil, "row: table expected" end

    if view.idColumn then
        if type(id) ~= "string" and type(id) ~= "number" then return nil, "id: string or number expected" end
        if view.data[id] ~= nil then return nil, ("'%s' already exists"):format(tostring(id)) end
    else
        local last = #view.data + 1
        if id == nil then id = last end
        if type(id) ~= "number" or id % 1 ~= 0 or id < 1 or id > last then
            return nil, ("id: position from 1 to %d expected"):format(last)
        end
    end

    beforeChange(view)
    local data = shallow(view.data)
    if view.idColumn then
        data[id] = newRow(view, row)
    else
        table.insert(data, id, newRow(view, row))
        shift(view, id, 1)
    end

    view.data = data
    render(view)
    return true, id
end

function DataTable.removeRow(self, id)
    local view = self.dataTable
    if view.data[id] == nil then return nil, ("no row '%s'"):format(tostring(id)) end

    beforeChange(view, view.editing and view.edit.id == id)
    local data = shallow(view.data)

    if view.idColumn then
        data[id] = nil
    else
        table.remove(data, id)
        shift(view, id + 1, -1)
    end

    view.data = data
    render(view)
    return true
end

function DataTable.refresh(self)
    local view = self.dataTable
    local offset = view.list.offset
    render(view)
    view.list:setOffset(offset)
    move(view)
end

--- Show only the rows matching every word of the text
--- @param self Element
--- @param text string|nil
function DataTable.setFilter(self, text)
    local view = self.dataTable
    view.filter = text or ""
    view.blurred = nil
    view.pending = nil
    closeChoice(view)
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

    for _, field in ipairs({"canAdd", "canRemove"}) do
        if templateData[field] ~= nil and type(templateData[field]) ~= "boolean" then
            return nil, field .. ": boolean expected"
        end
    end
    local addable, removable = templateData.canAdd ~= false, templateData.canRemove ~= false

    local idColumn = Model.idColumn(columns)
    if addable and idColumn and not idColumn.type and not idColumn.choices then
        return nil, "columns: the id column needs a type to add rows, or set canAdd to false"
    end

    local cells, layoutMessage = Model.layout(columns, width, removable)
    if not cells  then return nil, layoutMessage end

    local call, actionError = self._resolveAction(templateData.data, manager)
    if call == nil then return nil, "data: " .. actionError end
    if not call then return nil, "data: function name expected" end

    local formats = {}
    for index, column in ipairs(columns) do
        local format, formatError = self._resolveAction(column.format, manager)
        if format == nil then
            return nil, ("columns: #%d: format: %s"):format(index, formatError)
        end
        formats[column] = format or nil
    end

    local computes = {}
    for index, column in ipairs(columns) do
        if column.compute ~= nil then
            local compute, computeError = self._resolveAction(column.compute, manager)
            if not compute then
                return nil, ("columns: #%d: compute: %s"):format(index, computeError or "function name expected")
            end
            computes[column] = compute
        end
    end

    local sorters = {}
    for index, column in ipairs(columns) do
        if column.sort ~= nil and column.sort ~= false then
            local sorter, sortError = self._resolveAction(column.sort, manager)
            if not sorter then
                return nil, ("columns: #%d: sort: %s"):format(index, sortError or "function name expected")
            end
            sorters[column] = sorter
        end
    end

    local providers = {}
    for index, column in ipairs(columns) do
        if type(column.choices) == "string" then
            local choices, choicesError = self._resolveAction(column.choices, manager)
            if not choices then
                return nil, ("columns: #%d: choices: %s"):format(index, choicesError or "function name expected")
            end
            providers[column] = choices
        elseif column.choices ~= nil and type(column.choices) ~= "table" then
            return nil, ("columns: #%d: choices: list or function name expected"):format(index)
        end
    end

    local chosen = {}
    for _, field in ipairs(COLOR_FIELDS) do
        local name = templateData[field]
        if name ~= nil then
            if type(colors[name]) ~= "number" then
                return nil, ("%s: unknown color '%s'"):format(field, tostring(name))
            end
            chosen[field] = colors[name]
        end
    end

    local highlight = {
        highlightedBackground = chosen.highlightedBackground,
        highlightedForeground = chosen.highlightedForeground,
    }

    local rowColors, colorsError = Style.rowColors(templateData.rowColors)
    if not rowColors then return nil, colorsError end

    local data = call(self)
    local valid, dataMessage = checkData(data, idColumn ~= nil)
    if not valid then return nil, dataMessage end

    local actions = {}
    for _, field in ipairs({"validate", "onRowAdd", "onRowChange", "onRowRemove", "onRowSelect"}) do
        local action, actionMessage = self._resolveAction(templateData[field], manager)
        if action == nil then return nil, field .. ": " .. actionMessage end
        actions[field] = action or nil
    end

    local view = {
        element = self,
        providers = providers,
        formats = formats,
        computes = computes,
        sorters = sorters,
        highlight = highlight,
        rowColors = rowColors,
        footerForeground = chosen.footerForeground,
        data = TableModel.copy(data),
        idColumn = idColumn,
        cells = cells,
        width = width,
        filter = "",
        shown = {},
        column = 1,
        editing = false,
        addable = addable,
        removable = removable,
        clock = os.clock,
        validate = actions.validate,
        onRowAdd = actions.onRowAdd,
        onRowChange = actions.onRowChange,
        onRowRemove = actions.onRowRemove,
        onRowSelect = actions.onRowSelect,
    }

    view.header = frame:addLabel({x = 1, y = 1, width = width, background = chosen.headerBackground or colors.gray, foreground = chosen.headerForeground, text = headerText(view)})
    view.header:onClick(function(_, _, x)
        closeChoice(view)
        commit(view)
        onHeaderClick(view, x)
        view.list:focus()
    end)

    view.list = frame:addList({x = 1, y = 2, width = width, height = height - 3})
    view.message = frame:addLabel({x = 1, y = height - 1, width = width, height = 1, text = "", background = chosen.footerBackground, foreground = chosen.footerForeground})
    if chosen.footerBackground then
        frame:addLabel({x = 1, y = height, width = width, height = 1, text = string.rep(" ", width), background = chosen.footerBackground})
    end
    view.count = frame:addLabel({x = 11, y = height, text = "", background = chosen.footerBackground, foreground = chosen.footerForeground})
    ChoiceList.register(frame)
    bindWidgets(view, frame)

    if addable then
        frame:addButton({x = 1, y = height, width = 9, height = 1, text = "+ Add", background = colors.green}):onClick(function () add(view) end)
    end

    self.dataTable = view
    self.onPageShown = function () view.list:focus() end
    self.onPageHidden = function () 
        closeChoice(view)
        commit(view)
        view.pending, view.draft, view.blurred = nil, nil, nil
        render(view)
    end
    render(view)
    return true
end

return DataTable