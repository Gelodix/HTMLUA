local Style = {}

local FIELDS = {foreground = true, background = true}

local function checkRules(rules, where)
    if type(rules) ~= "table" then return nil, where .. ": table expected" end

    for field, value in pairs(rules) do
        if not FIELDS[field] then
            return nil, ("%s: unknown field '%s'"):format(where, tostring(field))
        end
        if type(value) ~= "string" or type(colors[value]) ~= "number" then
            return nil, ("%s.%s: unknown color '%s'"):format(where,field, tostring(value))
        end
    end
    return true
end

function Style.check(style, isType)
    if style == nil then return true end
    if type(style) ~= "table" then return nil, "style: table expected" end

    for key in pairs(style) do
        if key ~= "types" and key ~= "classes" then
            return nil, ("style: unknown field '%s'"):format(tostring(key))
        end
    end

    for _, section in ipairs({"types", "classes"}) do
        local rulesByName = style[section]
        if rulesByName ~= nil and type(rulesByName) ~= "table" then
            return nil, ("style.%s: table expected"):format(section)
        end

        for name, rules in pairs(rulesByName or {}) do
            if type(name) ~= "string" or name == "" then
                return nil, ("style.%s: names must be strings"):format(section)
            end
            if section == "types" and not isType(name) then
                return nil, ("style.types: unknown type '%s'"):format(name)
            end
            local ok, message = checkRules(rules, ("style.%s.%s"):format(section, name))
            if not ok then return nil, message end
        end
    end
    return true
end

function Style.checkClass(style, class)
    if class == nil then return true end
    local classes = style and style.classes
    if type(class) ~= "string" or not (classes and classes[class]) then
        return nil, ("class: unknown class '%s'"):format(tostring(class))
    end
    return true
end

function Style.get(style, data, field) 
    if not style then return nil end

    local rules = data.class and style.classes and style.classes[data.class]

    if rules and rules[field] ~= nil then
        return rules[field]
    end

    rules = style.types and style.types[data.type]
    return rules and rules[field]
end

return Style