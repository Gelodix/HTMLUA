local modulePrefix = (...):match("^(.-)[^%./]+$") or ""
local Model = require(modulePrefix .. "dataTableModel")
local TableModel = require(modulePrefix .. "tableModel")

local DataTable = {}

--- Fields of the template used by the table
DataTable.FIELDS = {"data", "columns"}

local MIN_HEIGHT = 4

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

--- Draw the rows matching the filter
local function render(view)
    local ids = Model.order(view.data, view.idColumn ~= nil, function (id)
        return Model.cellText(view.idColumn, id)
    end)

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
end

--- Show only the rows matching every word of the text
--- @param self Element
--- @param text string|nil
function DataTable.setFilter(self, text)
    local view = self.dataTable
    view.filter = text or ""
    render(view)
    view.list:setOffset(0)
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

    local view = {
        data = TableModel.copy(data),
        idColumn = idColumn,
        cells = cells,
        filter = "",
    }

    local titles = {}
    for i, cell in ipairs(cells) do
        titles[i] = tostring(cell.column.title or cell.column.key or "")
    end
    frame:addLabel({x = 1, y = 1, width = width, background = colors.gray, text = Model.fit(Model.rowText(cells, titles), width)})

    view.list = frame:addList({x = 1, y = 2, width = width, height = height - 3})
    view.count = frame:addLabel({x = 11, y = height, text = ""})

    self.dataTable = view
    render(view)
    return true
end

return DataTable