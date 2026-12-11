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

--- Check if a shema key (already split) match a path. A "*" matches one level.
--- @param pattern any
--- @param path any
--- @return boolean
local function matches(pattern, path)
    if #pattern ~= #path then return false end
    for index, part in ipairs(pattern) do
        if part ~= "*" and part ~= tostring(path[index]) then return false end
    end
    return true
end

--- Check if the pattern `a` is more precise than `b`.
--- Both must match the same path, and onlty differ by the use of "*" 
local function morePrecise(a, b)
    for index = 1, #a do
        if a[index] ~= b[index] then return a[index] ~= "*" end
    end
    return false
end

local function pathRule(schema, path)
    local bestRule, bestPattern
    for key, rule in pairs(schema) do
        local pattern = TableModel.parsePath(key)
        if matches(pattern, path) and (not bestPattern or morePrecise(pattern, bestPattern)) then
            bestRule, bestPattern = rule, pattern
        end
    end
    return bestRule
end

--- Find the rule of the schema for a path. An exact path beats a wildcard, 
--- and when two wildcard rules match, the one with the exact key on the left wins.
--- @param schema table|nil Keys are paths written with dots, "*" is one level
--- @param path any[]
--- @return table|nil rule
function TableModel.findRule(schema, path)
    if not schema then return nil end

    local rule = pathRule(schema, path)
    if rule or #path == 0 then return rule end

    local parent = TableModel.findRule(schema, {table.unpack(path, 1, #path - 1)})
    if not parent then return nil end
    if parent.fields then return parent.fields[path[#path]] end
    return parent.entry
end

--- Find the value of a rule field for a path.
--- @param schema table|nil
--- @param path any[]
--- @param field string
--- @return any value
function TableModel.inherited(schema, path, field)
    for length = #path, 0, -1 do
        local parent = {table.unpack(path, 1, length)}
        local rule = TableModel.findRule(schema, parent)
        if rule and rule[field] ~= nil then return rule[field] end
    end
    return nil
end

--- get the type used to edit a value: "number", "integer", "string", "boolean" or "table".
--- @param rule table|nil
--- @param value any
--- @param default any
--- @return string|nil type nil if nothing tells it
function TableModel.typeOf(rule, value,default)
    if rule and rule.type then return rule.type end

    if value == false and rule and rule.nullable and default ~= nil then
        return type(default)
    end

    if value ~= nil then return type(value) end
    if default ~= nil then return type(default) end
    return nil
end


--- Tell if entries can be added to a table, and how
--- Without a type in the schema, a table that is empty in the defaults accepts entries
--- @param rule table|nil
--- @param value any
--- @param default any
--- @return string|nil kind "list", "map"
function TableModel.entriesKind(rule, value, default)
    if type(value) ~= "table" then return nil end

    if rule and (rule.type or rule.fields) then
        if rule.type == "list" or rule.type == "map" then return rule.type end
        return nil
    end

    if type(default) ~= "table" or next(default) ~= nil then return nil end
    if TableModel.isArray(value) then return "list" end
    return "map"
end

--- Create the value of a new entry from its definition
--- @param rule table|nil Without definition, the value is an empty string
--- @return any value
function TableModel.newValue(rule)
    rule = rule or {}
    if rule.default ~= nil then return TableModel.copy(rule.default) end

    local kind = rule.type or (rule.fields and "table") or "string"
    if kind == "list" or kind == "map" then return {} end
    if kind == "table" then
        local value = {}
        for key, field in pairs(rule.fields or {}) do
            if not field.optional then
                value[key] = TableModel.newValue(field)
            end
        end
        return value
    end

    if type(rule.choices) == "table" and rule.choices[1] ~= nil then
        return rule.choices[1]
    end

    if kind == "number" or kind == "integer" then
        local number = 0
        if rule.min and number < rule.min then number = rule.min end
        if rule.max and number > rule.max then number = rule.max end
        return number
    end
    if kind == "boolean" then return  false end
    return ""
end

--- Parse a number, refusing hexadecimal, NaN and infinity.
--- "," is accepted as decimal separator
--- @param text string
--- @return number|nil number
local function parseNumber(text)
    text = text:match("^%s*(.-)%s*$"):gsub(",", ".")
    if text == "" or text:find("[xX]") then return nil end

    local number = tonumber(text)
    if number == nil or number ~= number then return nil end
    if number == math.huge or number == -math.huge then return nil end
    return number
end

--- Check a text typed by the user and convert it to the value to store
--- Returns true and the new value, or false and an error message.
--- @param rule table|nil Schema rule of the value (min, max, minLength, ...)
--- @param valueType string "number", "integer" or "string"
--- @param text string Text of the input
--- @param current any Current value, returned when nothing changes
--- @return boolean ok
--- @return any ValueOrMessage
function TableModel.validate(rule, valueType, text, current)
    rule = rule or {}

    if rule.hidden and text == "" then return true, current end
    if valueType == "number" or valueType == "integer" then
        local number = parseNumber(text)
        if number == nil then return false, "Number expected" end
        if valueType == "integer" and number % 1 ~= 0 then 
            return false, "Integer expected"
        end
        if rule.min and number < rule.min then
            return false, "Minimum is " .. rule.min
        end

        if rule.max and number > rule.max then
            return false, "Maximum is " .. rule.max
        end
        return true, number
    end

    if valueType == "string" then
        if rule.minLength and #text < rule.minLength then
            return false, "At least " .. rule.minLength .. " characters"
        end

        if rule.maxLength and #text > rule.maxLength then
            return false, "At most " .. rule.maxLength .. " characters"
        end

        if rule.pattern then
            local ok, found = pcall(string.find, text, rule.pattern)
            if not ok then return false, "Invalid pattern in the schema" end
            if not found then return false, "Invalid format" end
        end
        return true, text
     end

     return false, "Cannot edit a " .. tostring(valueType)
end

--- Check if a non empty table is a branch.
local function isBranch(value)
    return type(value) == "table" and next(value) ~= nil
end

--- check if both values are the same leaf, empty tables are the same.
local function sameLeaf(a, b)
    if type(a) == "table" and type(b) == "table" then 
        return next(a) == nil and next(b) == nil 
    end
    return a == b
end

--- get the value of a key in a branch, nil if not a branch
local function child(value, branch, key)
    if branch then return value[key] end
    return nil
end

local function addChange(out, path, schema, old, new)
    out[#out + 1] = {
        path = TableModel.pathString(path),
        old = old,
        new = new,
        restart = TableModel.inherited(schema, path, "restart") == true,
    }
end

local function diff(old, new, path, schema, out, stack)
    local oldBranch, newBranch = isBranch(old), isBranch(new)

    if (oldBranch and stack[old]) or (newBranch and stack[new]) then return end
    if not oldBranch and not newBranch then
        if not sameLeaf(old, new) then addChange(out, path, schema, old, new) end
        return
    end

    if not oldBranch and old ~= nil and type(old) ~= "table" then addChange(out, path, schema, old, nil) end
    if not newBranch and new ~= nil and type(new) ~= "table" then addChange(out, path, schema, nil, new) end

    local keys = {}
    if oldBranch then
        stack[old] = true
        for key in pairs(old) do keys[key] = true end
    end

    if newBranch then
        stack[new] = true
        for key in pairs(new) do keys[key] = true end
    end

    for _, key in ipairs(TableModel.sortedKeys(keys)) do
        path[#path + 1] = key
        diff(child(old, oldBranch, key), child(new, newBranch, key), path, schema, out, stack)
        path[#path] = nil
    end

    if oldBranch then stack[old] = nil end
    if newBranch then stack[new] = nil end
end

--- Returns a list of the leaf values that differ between two tables, in key order.
--- `restart` comes from the schema of the value or of one if its parents.
--- @param old table
--- @param new table
--- @param schema table|nil
--- @return table[] changes {path = "a.b", old = ..., new = ..., restart = boolean}
function TableModel.changes(old, new, schema)
    local out = {}
    diff(old, new, {}, schema, out, {})
    return out
end

return TableModel