--- "ChoiceList" element for Basalt: a List that stays hidden until it is opened next to a cell
--- Basically a dropdown that can drop up when missing space below without having part of it out of screen
local ChoiceList = {}

--- Text of the cell being changed, ending with an arrow toward the list
--- @param text string
--- @param width number Width of the cell
--- @param up boolean The list is above the cell
function ChoiceList.mark(text, width, up)
    return (text .. string.rep(" ", width)):sub(1, width - 1) .. (up and "\30" or "\31")
end
local function new(List, props)
    local list = List.new()
    list.visible = false
    list.background, list.foreground = colors.lightGray, colors.black
    list.z = 1000
    list.maxRows = 6
    list.highlightedBackground = colors.orange
    list.highlightedForeground = colors.black

    local owner, saved, choices, previous

    local function hide()
        if not owner then return false end
        owner.background, owner.foreground = saved.background, saved.foreground
        if saved.text ~= nil then owner.text = saved.text end
        owner = nil
        list.visible = false
        return true
    end

    local function focusBack()
        if previous then previous:focus() end
    end

    local function cancel(byBlur)
        if not hide() then return end
        if not byBlur then focusBack() end
        list:fire("cancel", byBlur)
    end

    local function pick(index)
        local choice = choices and choices[index]
        if choice == nil or not hide() then return end
        focusBack()
        list:fire("pick", choice)
    end

    --- Open the list below the cell, or above if not enough room below
    --- @param cell table Element of the same container, with a text
    --- @param values any[] Choices
    --- @param current any Value selected at the opening
    function list:openFor(cell, values, current)
        hide()
        owner, choices = cell, values
        saved = {text = cell.text, background = cell.background, foreground = cell.foreground}
        previous = self:getRoot():getFocused()

        local parent = rawget(self, "parent")
        local below, above = parent.height - cell. y, cell.y - 1
        local wanted = math.min(#values, self.maxRows)
        local up = below < wanted and above > below
        local height = math.max(1, math.min(wanted, up and above or below))

        local width = cell.width
        local items, selected = {}, 1
        for index, value in ipairs(values) do
            width = math.max(width, #tostring(value) + 1)
            items[index] = {text = tostring(value)}
            if value == current then selected = index end
        end
        width = math.min(width, parent.width)

        self.x = math.min(cell.x, parent.width - width + 1)
        self.y = up and cell.y - height or cell.y + 1
        self.width, self.height = width, height
        self.up = up

        cell.background, cell.foreground = self.highlightedBackground, self.highlightedForeground
        if saved.text ~= nil then cell.text = ChoiceList.mark(tostring(saved.text), cell.width, up) end

        self.visible = true
        self:clearItemSelection(false)
        self:setItems(items)
        self:selectItem(selected, false)
        self:focus()
        return self
    end

    function list:close()
        hide()
        return self
    end

    function list:isOpen()
        return owner ~= nil
    end

    function list:onPick(fn) return self:on("pick", fn) end

    function list:onCancel(fn) return self:on("cancel", fn) end

    list:onClick(function(self, _, x, y)
        if self:getScrollInfo().show and x == self.width then return end
        pick(self.offset + y)
    end)
    list:onKey(function(self, key)
        if key == keys.enter or key == keys.numPadEnter then pick(self:getSelectedIndex())
        elseif key == keys.backspace then cancel(false) end
    end)
    list:on("blur", function() cancel(true) end)

    if props then list:apply(props) end
    return list
end

function ChoiceList.register(frame)
    if frame.addChoiceList then return end

    local Container = rawget(frame, "_class")
    while Container and Container.__name ~= "Container" do Container = Container.__parent end
    assert(Container, "ChoiceList.register: a Basalt container is expected")

    local probe = frame:addList()
    local List = rawget(probe, "_class")
    probe:destroy()

    Container.register("ChoiceList", {new = function(props) return new(List, props) end})
end

return ChoiceList