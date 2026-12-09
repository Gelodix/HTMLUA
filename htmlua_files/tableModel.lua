--- Pure helpers to browse and edit a lua table
local TableModel = {}

---Deep copy of a value. Shared and circular references are kept as they are
---in the copy
---Metatables are not copied
---@param value any Value to copy
---@param seen table|nil Tables already copied, used by the recursion
---@return any copy
function TableModel.copy(value, seen)
    if type(value) ~= "table" then return value end
    
    seen = seen or {}
    if seen[value] then return seen [value] end

    local result = {}
    seen[value] = result

    for key, item in pairs(value) do
        result[key] = TableModel.copy(item, seen)
    end
    return result
end

--- Order the key types: numbers, then string, then anything
local function rank(key)
    local kind = type(key)
    if kind == "number" then return 1 end
    if kind == "string" then return 2 end
    return 3
end

--- Keys of a table in the display order
--- @param tbl table
function TableModel.sortedKeys(tbl)
    local keys = {}
    for key in pairs(tbl) do keys[#keys + 1] = key end

    table.sort(keys, function(a,b)
        local rankA, rankB = rank(a), rank(b)
        if rankA ~= rankB then return rankA < rankB end
        if rankA == 1 then return a < b end

        local textA, textB = tostring(a), tostring(b)
        local lowerA, lowerB = textA:lower(), textB:lower()
        if lowerA ~= lowerB then return lowerA < lowerB end
        return textA < textB
    end)
    return keys
end

--- A non empty table whose keys are exactly one 1..n
--- @param tbl table
--- @return boolean isArray
function TableModel.isArray(tbl)
    local count = 0
    for _ in pairs(tbl) do count = count + 1 end
    if count == 0 then return false end

    for index = 1, count do
        if tbl[index] == nil then return false end
    end
    return true
end

--- Path as text: {"steering", "maxYawRate"} -> "steering.maxYawRate"
--- Number keys are written as they are: {"list", 3} -> "list.3"
--- @param path any[] List of keys from the root
--- @return string text
function TableModel.pathString(path)
    local parts = {}
    for index, key in ipairs(path) do parts[index] = tostring(key) end
    return table.concat(parts, ".")
end

--- Split a path written with dots into a list
--- @param text string
--- @return string[] path
function TableModel.parsePath(text)
    local path = {}
    if text == "" then return path end
    for part in (text .. "."):gmatch("(.-)%.") do
        path[#path + 1] = part
    end
    return path
end

--- get the Value at a path, or nil if a step is missing or is not a table.
--- A path part given as a stirng also finds the number key with the same text (the path "list.3" finds list[3])
--- @param root table
--- @param path any[]
--- @return nil value
function TableModel.get(root, path)
    local node = root
    for _, key in ipairs(path) do
        if type(node) ~= "table" then return nil end
        local item = node[key]
        if item == nil and type(key) == "string" and tonumber(key) then
            item = node[tonumber(key)]
        end
        node = item
    end
    return node
end

return TableModel