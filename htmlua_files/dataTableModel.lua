local DataTableModel = {}

local TYPES = {string = true, integer = true, number = true, boolean = true, button = true}

local COLUMN_FIELDS = {
    key = true, id = true, title = true, width = true, type = true, choices = true,
    required = true, min = true, max = true, minLength = true, maxLength = true,
    pattern = true, default = true, format = true, filter = true, compute = true,
    sort = true, onClick = true, text = true
}

--- Fields of a stored column, a computed column has none of them
local STORED_FIELDS = {
    "id", "key", "choices", "required", "min", "max", "minLength", "maxLength", "pattern", "default"
}

local BUTTON_FORBIDDEN = {"compute", "format", "sort", "filter"}

function DataTableModel.buttonText(text, width)
    if width < 3 then return text:sub(1, width) end
    return "[" .. text:sub(1, width - 2) .. "]"
end

--- Return the column showing the key of the map
function DataTableModel.idColumn(columns)
    for _, column in ipairs(columns) do
        if column.id then return column end
    end
end

--- Check the columns of the template
--- @param columns table
--- @return true|nil ok
--- @return string|nil message
function DataTableModel.checkColumns(columns)
    if type(columns) ~= "table" or #columns == 0 then
        return nil, "columns: list expected"
    end

    local keys, ids, flexible = {}, 0, 0
    for index, column in ipairs(columns) do
        local function fail(message)
            return nil, ("columns: #%d: %s"):format(index, message)
        end

        if type(column) ~= "table" then return fail("table expected") end
        for field in pairs(column) do
            if not COLUMN_FIELDS[field] then
                return fail(("unknown field '%s'"):format(tostring(field)))
            end
        end

        local button = column.type == "button" 
        if column.compute ~= nil or button then
            local kind = button and "a button column" or "a computed column"
            for _, field in ipairs(STORED_FIELDS) do
                if column[field] ~= nil then
                    return fail(("%s has no '%s'"):format(kind, field))
                end
            end
            for _, field in ipairs(button and BUTTON_FORBIDDEN or {}) do
                if column[field] ~= nil then
                    return fail(("%s has no '%s'"):format(kind, field))
                end
            end
            if button and column.onClick == nil then return fail("a button column needs an onClick") end
        elseif column.id then
            ids = ids + 1
            if column.key ~= nil then return fail("an id column has no key") end
            if column.type ~= nil and column.type ~= "string" and column.type ~= "integer" then
                return fail("an id column is a string or an integer")
            end
        else
            if type(column.key) ~= "string" then return fail("key expected") end
            if keys[column.key] then
                return fail(("duplicate key '%s'"):format(column.key))
            end
            keys[column.key] = true
        end

        if column.type ~= nil and not TYPES[column.type] then
            return fail(("unknown type '%s'"):format(tostring(column.type)))
        end

        if column.choices ~= nil and type(column.choices) ~= "table" and type(column.choices) ~= "string" then
            return fail("choices: list or function name expected")
        end

        if column.text ~= nil and (not button or type(column.text) ~= "string") then
            return fail(button and "text: string expected" or "text: only for a button column")
        end

        if column.onClick ~= nil then
            local editable = column.compute == nil and not button and (column.type ~= nil or column.choices ~= nil)
            if editable then return fail("onClick: the column must be read-only or a button") end
        end

        local width = column.width
        if width == nil then
            flexible = flexible + 1
        elseif type(width) ~= "number" or width < 1 or width % 1 ~= 0 then
            return fail("width: positive integer expected")
        end
    end

    if ids > 1 then return nil, "columns: only one id column" end
    if flexible > 1 then return nil, "columns: only one column can omit 'width'" end
    return true
end

--- Place the columns on a line.
--- @param columns table Checked columns
--- @param width number Width of the table
--- @param removable boolean Adds the "X" column at the end of the table
--- @return table|nil cells List of {column, x, width}, column is nil for "X"
--- @return string|nil message
function DataTableModel.layout(columns, width, removable)
    local cells, used, flexible = {}, 0, nil
    for index, column in ipairs(columns) do
        cells[index] = {column = column, width = column.width}
        if column.width then used = used + column.width else flexible = cells[index] end
    end
    if removable then 
        cells[#cells + 1] = {width = 1}
        used = used + 1
    end

    local room = width - 1 - used - (#cells - 1)
    if flexible then
        if room < 1 then return nil, "columns: too wide for the table" end
        flexible.width = room
    elseif room < 0 then
        return nil, "columns: too wide for the table"
    end

    local x = 1
    for _, cell in ipairs(cells) do
        cell.x = x
        x = x + cell.width + 1
    end
    return cells
end

--- Text of a value, before the 'format' function of the column
function DataTableModel.cellText(column, value)
    if column.type == "boolean" then return value and "[x]" or "[ ]" end
    if value == nil then return "" end
    return tostring(value)
end

--- Cut or pad a text to a width
function DataTableModel.fit(text, width)
    local oneLine = text:gsub("\n", " ")
    return (oneLine .. string.rep(" ", width)):sub(1, width)
end

--- Line of a row
--- @param cells table Result of layout
--- @param texts string[] Text of each cell
function DataTableModel.rowText(cells, texts)
    local line = ""
    for index, cell in ipairs(cells) do
        line = line .. string.rep(" ", cell.x - 1 - #line) .. DataTableModel.fit(texts[index] or "", cell.width)
    end
    return line
end

--- Tell if every word of the filter is in one of the texts, ignoring case
--- @param filter string
--- @param texts string[]
--- @return boolean
function DataTableModel.matches(filter, texts)
    for word in filter:lower():gmatch("%S+") do
        local found = false
        for _, text in ipairs(texts) do
            if text:lower():find(word, 1, true) then found = true end
        end
        if not found then return false end
    end
    return true
end

function DataTableModel.order(data, isMap, textOf)
    local ids = {}
    if not isMap then
        for index = 1, #data do ids[index] = index end
        return ids
    end

    local sortKeys = {}
    for id in pairs(data) do
        ids[#ids + 1] = id
        sortKeys[id] = tostring(textOf(id)):lower()
    end
    table.sort(ids, function(a, b)
        local numberA, numberB = tonumber(sortKeys[a]), tonumber(sortKeys[b])
        if (numberA ~= nil) ~= (numberB ~= nil) then return numberA ~= nil end
        if numberA and numberA ~= numberB then return numberA < numberB end
        if sortKeys[a] ~= sortKeys[b] then return sortKeys[a] < sortKeys[b] end
        return tostring(a) < tostring(b)
    end)
    return ids
end

function DataTableModel.sort(ids, keyOf, descending)
    descending = descending == true
    local entries = {}
    for position, id in ipairs(ids) do
        local key = keyOf(id)
        if type(key) == "boolean" then
            key = key and 0 or 1
        elseif key ~= nil and type(key) ~= "number" then
            key = tostring(key):lower()
        end
        if key == "" then key = nil end
        entries[position] = {id = id, key = key, position = position}
    end

    table.sort(entries, function(a,b)
        local x, y = a.key, b.key
        if x == y then return a.position < b.position end
        if x == nil or y == nil then return y == nil end

        local numberX, numberY = type(x) == "number", type(y) == "number"
        if numberX ~= numberY then return numberX ~= descending end
        if descending then return x > y end
        return x < y
    end)

    local sorted = {}
    for position, entry in ipairs(entries) do  sorted[position] = entry.id end
    return sorted
end

return DataTableModel