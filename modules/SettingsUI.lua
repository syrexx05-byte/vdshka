-- Menu, category list, resizing, keyboard controls and profile selection.
return function(HighlightService, Store, PlayerTracker, CreateColorPicker)
    local Workspace = game:GetService("Workspace")
    local Players = game:GetService("Players")
    local UIS = game:GetService("UserInputService")
    local RunService = game:GetService("RunService")
    local styles = HighlightService.Styles
    local refreshCategory = HighlightService.RefreshCategory

    local gui = Instance.new("ScreenGui")
    gui.Name = "HighlightSettings"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 50
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

    local theme = {
        Base = Color3.fromRGB(24, 26, 31),
        Header = Color3.fromRGB(32, 35, 42),
        Card = Color3.fromRGB(37, 40, 47),
        Input = Color3.fromRGB(22, 24, 29),
        Text = Color3.fromRGB(239, 241, 246),
        Muted = Color3.fromRGB(166, 174, 185),
        Accent = Color3.fromRGB(78, 145, 224),
        On = Color3.fromRGB(48, 107, 77),
        Off = Color3.fromRGB(106, 53, 53),
    }

    local function make(class, parent, properties)
        local instance = Instance.new(class)
        for key, value in properties do instance[key] = value end
        instance.Parent = parent
        return instance
    end

    local function round(instance, radius)
        make("UICorner", instance, { CornerRadius = UDim.new(0, radius or 5) })
    end

    local function label(parent, text, x, y, w, h, color)
        return make("TextLabel", parent, {
            Position = UDim2.fromOffset(x, y),
            Size = UDim2.fromOffset(w, h),
            BackgroundTransparency = 1,
            Text = text,
            TextColor3 = color or theme.Text,
            Font = Enum.Font.Gotham,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left,
        })
    end

    local function field(parent, x, y, w, h)
        local box = make("TextBox", parent, {
            Position = UDim2.fromOffset(x, y),
            Size = UDim2.fromOffset(w, h),
            BackgroundColor3 = theme.Input,
            BorderSizePixel = 0,
            TextColor3 = theme.Text,
            Font = Enum.Font.Gotham,
            TextSize = 12,
            ClearTextOnFocus = false,
        })
        round(box)
        return box
    end

    local panel = make("Frame", gui, {
        Size = UDim2.fromOffset(640, 450),
        Position = UDim2.fromOffset(30, 130),
        BackgroundColor3 = theme.Base,
        BorderSizePixel = 0,
    })
    round(panel, 8)
    make("UIStroke", panel, { Color = Color3.fromRGB(58, 63, 72), Thickness = 1 })

    local header = make("Frame", panel, {
        Size = UDim2.new(1, 0, 0, 36),
        BackgroundColor3 = theme.Header,
        BorderSizePixel = 0,
        Active = true,
    })
    round(header, 8)
    local title = label(header, "HIGHLIGHT SETTINGS", 12, 0, 300, 36)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 14
    local dragLabel = label(header, "DRAG", 410, 0, 52, 36, theme.Muted)
    dragLabel.Position = UDim2.new(1, -60, 0, 0)

    local presetNames = Store.Names
    local switchPreset
    local presetButtons = {}
    local presetBar = make("Frame", panel, {
        Position = UDim2.fromOffset(10, 42),
        Size = UDim2.new(1, -20, 0, 28),
        BackgroundTransparency = 1,
    })
    make("UIListLayout", presetBar, {
        FillDirection = Enum.FillDirection.Horizontal,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 6),
    })
    for i, name in presetNames do
        local button = make("TextButton", presetBar, {
            Size = UDim2.new(1 / #presetNames, -5, 1, 0),
            LayoutOrder = i,
            BackgroundColor3 = name == Store.ActivePreset and theme.Accent or theme.Card,
            BorderSizePixel = 0,
            Text = name,
            TextColor3 = theme.Text,
            Font = Enum.Font.GothamBold,
            TextSize = 12,
        })
        round(button, 4)
        presetButtons[name] = button
        button.Activated:Connect(function()
            if switchPreset then switchPreset(name) end
        end)
    end

    local sidebar = make("ScrollingFrame", panel, {
        Position = UDim2.fromOffset(10, 80),
        Size = UDim2.new(0, 154, 1, -120),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.fromOffset(0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 3,
        ScrollingDirection = Enum.ScrollingDirection.Y,
    })
    make("UIListLayout", sidebar, {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 4),
    })

    local selectedKind
    local function queueConfigSave()
        Store:QueueSave()
    end
    local refreshColorEditors
    local openPicker, closePicker
    local buttons = {}
    local editorTitle = label(panel, "", 178, 76, 170, 30)
    editorTitle.Font = Enum.Font.GothamBold
    editorTitle.TextSize = 15

    local toggleButton = make("TextButton", panel, {
        Position = UDim2.new(1, -98, 0, 79),
        Size = UDim2.fromOffset(86, 26),
        BorderSizePixel = 0,
        Font = Enum.Font.GothamBold,
        TextColor3 = theme.Text,
        TextSize = 12,
    })
    round(toggleButton)

    local hotButton = make("TextButton", panel, {
        Position = UDim2.new(1, -215, 0, 79),
        Size = UDim2.fromOffset(109, 26),
        Text = "HOT COLOR",
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        BorderSizePixel = 0,
        Visible = false,
    })
    round(hotButton)
    hotButton.Activated:Connect(function()
        if openPicker and selectedKind == "Generator" then openPicker("Hot") end
    end)

    local generatorOptions = make("Frame", panel, {
        Position = UDim2.fromOffset(176, 111),
        Size = UDim2.new(1, -188, 0, 28),
        BackgroundTransparency = 1,
        Visible = false,
    })
    local heatToggle = make("TextButton", generatorOptions, {
        Size = UDim2.new(0.5, -3, 1, 0),
        BorderSizePixel = 0, Font = Enum.Font.GothamBold,
        TextColor3 = theme.Text, TextSize = 12,
    })
    round(heatToggle, 4)
    local progressToggle = make("TextButton", generatorOptions, {
        Position = UDim2.new(0.5, 3, 0, 0),
        Size = UDim2.new(0.5, -3, 1, 0),
        BorderSizePixel = 0, Font = Enum.Font.GothamBold,
        TextColor3 = theme.Text, TextSize = 12,
    })
    round(progressToggle, 4)

    local function refreshHotButton()
        hotButton.Visible = selectedKind == "Generator"
        generatorOptions.Visible = hotButton.Visible
        if not hotButton.Visible then return end
        local style = styles.Generator
        heatToggle.Text = style.HotEnabled ~= false and "HEAT: ON" or "HEAT: OFF"
        heatToggle.BackgroundColor3 = style.HotEnabled ~= false and theme.On or theme.Off
        progressToggle.Text = style.ProgressEnabled ~= false and "PROGRESS: ON" or "PROGRESS: OFF"
        progressToggle.BackgroundColor3 = style.ProgressEnabled ~= false and theme.On or theme.Off
        local hot = styles.Generator.HotColor
        hotButton.BackgroundColor3 = hot
        local luma = hot.R * 0.299 + hot.G * 0.587 + hot.B * 0.114
        hotButton.TextColor3 = luma > 0.55 and theme.Input or theme.Text
    end

    heatToggle.Activated:Connect(function()
        local style = styles.Generator
        style.HotEnabled = style.HotEnabled == false
        refreshCategory("Generator")
        refreshHotButton()
        queueConfigSave()
    end)
    progressToggle.Activated:Connect(function()
        local style = styles.Generator
        style.ProgressEnabled = style.ProgressEnabled == false
        refreshCategory("Generator")
        refreshHotButton()
        queueConfigSave()
    end)

    local footer = label(panel, "X: Cursor   Z: Menu", 12, 299, 230, 22, theme.Muted)
    footer.Position = UDim2.new(0, 12, 1, -31)
    footer.TextSize = 11

    local linkButton = make("TextButton", panel, {
        Position = UDim2.new(1, -221, 1, -32),
        Size = UDim2.fromOffset(115, 25),
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextColor3 = theme.Text,
        BorderSizePixel = 0,
    })
    round(linkButton)

    local function refreshLinkButton()
        linkButton.Text = Store.LinkColors and "LINK: ON" or "LINK: OFF"
        linkButton.BackgroundColor3 = Store.LinkColors and theme.On or theme.Header
    end

    linkButton.Activated:Connect(function()
        -- Enabling the link does not overwrite the current colors.
        Store.LinkColors = not Store.LinkColors
        refreshLinkButton()
        queueConfigSave()
    end)
    refreshLinkButton()

    local function colorToHex(color)
        return string.format("#%02X%02X%02X",
            math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255))
    end

    local function parseColor(value)
        local hex = value:gsub("%s+", ""):gsub("^#", "")
        if #hex == 6 and hex:match("^%x+$") then
            return Color3.fromRGB(tonumber(hex:sub(1, 2), 16),
                tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16))
        end
        local r, g, b = value:match("^%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*$")
        if r and g and b then
            return Color3.fromRGB(math.clamp(tonumber(r), 0, 255),
                math.clamp(tonumber(g), 0, 255), math.clamp(tonumber(b), 0, 255))
        end
    end

    local function changeStyle(property, value)
        if not selectedKind then return end
        local style = styles[selectedKind]
        style[property] = value
        if Store.LinkColors then
            if property == "FillColor" then
                style.OutlineColor = value
            elseif property == "OutlineColor" then
                style.FillColor = value
            end
        end
        refreshCategory(selectedKind)
        queueConfigSave()
    end

    local drag
    local function beginDrag(input, callback)
        if drag then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            drag = { Input = "Mouse", Callback = callback }
        elseif input.UserInputType == Enum.UserInputType.Touch then
            drag = { Input = "Touch", Touch = input, Callback = callback }
        else
            return
        end
        callback(input.Position)
    end

    header.InputBegan:Connect(function(input)
        local original = panel.Position
        local start = input.Position
        beginDrag(input, function(position)
            local delta = position - start
            panel.Position = original + UDim2.fromOffset(delta.X, delta.Y)
        end)
    end)

    local resizeGrip = make("TextButton", panel, {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -2),
        Size = UDim2.fromOffset(84, 7),
        Text = "",
        BackgroundColor3 = theme.Muted,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        ZIndex = 30,
    })
    round(resizeGrip, 4)

    resizeGrip.InputBegan:Connect(function(input)
        local startHeight = panel.AbsoluteSize.Y
        local startY = input.Position.Y
        beginDrag(input, function(position)
            local camera = Workspace.CurrentCamera
            local maxHeight = camera and camera.ViewportSize.Y - panel.AbsolutePosition.Y - 12 or 850
            local height = math.clamp(startHeight + position.Y - startY, 410, math.max(410, maxHeight))
            panel.Size = UDim2.fromOffset(panel.AbsoluteSize.X, height)
        end)
    end)

    -- Both edges resize horizontally; the opposite edge stays fixed.
    for _, side in { "Left", "Right" } do
        local left = side == "Left"
        local grip = make("TextButton", panel, {
            AnchorPoint = Vector2.new(left and 0 or 1, 0.5),
            Position = UDim2.new(left and 0 or 1, left and 1 or -1, 0.5, 0),
            Size = UDim2.fromOffset(7, 84),
            Text = "",
            BackgroundColor3 = theme.Muted,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            ZIndex = 30,
        })
        round(grip, 4)
        grip.InputBegan:Connect(function(input)
            local startX = input.Position.X
            local startWidth = panel.AbsoluteSize.X
            local startPos = panel.Position
            local startLeft = panel.AbsolutePosition.X
            local startRight = startLeft + startWidth
            beginDrag(input, function(position)
                local camera = Workspace.CurrentCamera
                local viewport = camera and camera.ViewportSize.X or 1920
                local delta = position.X - startX
                local maxWidth = left and startRight - 8 or viewport - startLeft - 8
                local width = math.clamp(startWidth + (left and -delta or delta), 530, math.max(530, maxWidth))
                panel.Size = UDim2.fromOffset(width, panel.AbsoluteSize.Y)
                if left then panel.Position = startPos + UDim2.fromOffset(startWidth - width, 0) end
            end)
        end)
    end

    UIS.InputChanged:Connect(function(input)
        if not drag then return end
        if (drag.Input == "Mouse" and input.UserInputType == Enum.UserInputType.MouseMovement)
            or (drag.Input == "Touch" and input == drag.Touch) then
            drag.Callback(input.Position)
        end
    end)

    UIS.InputEnded:Connect(function(input)
        if not drag then return end
        if (drag.Input == "Mouse" and input.UserInputType == Enum.UserInputType.MouseButton1)
            or (drag.Input == "Touch" and input == drag.Touch) then
            drag = nil
        end
    end)

    local function makeSection(prefix, y)
        local colorKey = prefix .. "Color"
        local transparencyKey = prefix .. "Transparency"

        local card = make("Frame", panel, {
            Position = UDim2.fromOffset(176, y),
            Size = UDim2.new(1, -188, 0, 104),
            BackgroundColor3 = theme.Card,
            BorderSizePixel = 0,
        })
        round(card)
        local heading = label(card, prefix, 10, 4, 260, 20)
        heading.Font = Enum.Font.GothamBold

        local swatch = make("TextButton", card, {
            Text = "",
            AutoButtonColor = false,
            Position = UDim2.fromOffset(10, 29),
            Size = UDim2.fromOffset(25, 25),
            BorderSizePixel = 0,
        })
        round(swatch, 4)
        swatch.Activated:Connect(function()
            if openPicker then openPicker(prefix) end
        end)

        local colorInput = field(card, 42, 29, 150, 25)
        colorInput.Size = UDim2.new(1, -162, 0, 25)
        colorInput.PlaceholderText = "#RRGGBB or R,G,B"
        local colorHint = label(card, "HEX / RGB · picker", 200, 29, 102, 25, theme.Muted)
        colorHint.Position = UDim2.new(1, -112, 0, 29)
        label(card, "Transparency", 10, 59, 106, 22, theme.Muted)

        local track = make("TextButton", card, {
            Position = UDim2.fromOffset(111, 62),
            Size = UDim2.new(1, -175, 0, 16),
            Text = "",
            AutoButtonColor = false,
            BackgroundColor3 = theme.Input,
            BorderSizePixel = 0,
        })
        round(track, 5)
        local fill = make("Frame", track, {
            Size = UDim2.fromScale(0, 1),
            BorderSizePixel = 0,
            BackgroundColor3 = theme.Accent,
            Active = false,
        })
        round(fill, 5)
        local value = field(card, 255, 56, 45, 28)
        value.Position = UDim2.new(1, -55, 0, 56)

        local function refreshTransparency()
            if not selectedKind then return end
            local amount = styles[selectedKind][transparencyKey]
            fill.Size = UDim2.fromScale(amount, 1)
            value.Text = string.format("%.2f", amount)
        end

        local function setTransparency(amount)
            changeStyle(transparencyKey, math.round(math.clamp(amount, 0, 1) * 100) / 100)
            refreshTransparency()
        end

        track.InputBegan:Connect(function(input)
            beginDrag(input, function(position)
                if track.AbsoluteSize.X > 0 then
                    setTransparency((position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X)
                end
            end)
        end)

        value.FocusLost:Connect(function()
            local amount = tonumber(value.Text)
            if amount then setTransparency(amount) else refreshTransparency() end
        end)

        colorInput.FocusLost:Connect(function()
            if not selectedKind then return end
            local color = parseColor(colorInput.Text)
            if color then changeStyle(colorKey, color) end
            local current = styles[selectedKind][colorKey]
            swatch.BackgroundColor3 = current
            colorInput.Text = colorToHex(current)
            if refreshColorEditors then refreshColorEditors() end
        end)

        return function()
            if not selectedKind then return end
            local color = styles[selectedKind][colorKey]
            swatch.BackgroundColor3 = color
            colorInput.Text = colorToHex(color)
            refreshTransparency()
        end
    end

    local refreshFill = makeSection("Fill", 145)
    local refreshOutline = makeSection("Outline", 256)
    refreshColorEditors = function()
        refreshFill()
        refreshOutline()
    end

    local function refreshButtons()
        for kind, button in buttons do
            local on = styles[kind].Enabled
            button.Text = (on and "● " or "○ ") .. kind
            button.TextColor3 = on and theme.Text or theme.Muted
            button.BackgroundColor3 = kind == selectedKind and theme.Accent or theme.Card
        end
    end

    local function selectCategory(kind)
        if closePicker then closePicker() end
        selectedKind = kind
        editorTitle.Text = kind
        local active = styles[kind].Enabled
        toggleButton.Text = active and "ENABLED" or "DISABLED"
        toggleButton.BackgroundColor3 = active and theme.On or theme.Off
        refreshFill()
        refreshOutline()
        refreshHotButton()
        refreshButtons()
    end

    local function toggleCategory(kind)
        if not kind or not styles[kind] then return end
        local style = styles[kind]
        style.Enabled = not style.Enabled
        refreshCategory(kind)
        selectCategory(kind)
        queueConfigSave()
    end

    toggleButton.Activated:Connect(function()
        toggleCategory(selectedKind)
    end)

    -- Group related categories without changing saved config keys.
    local groups = {
        { Name = "PLAYERS", Items = { "Killer", "Survivors" } },
        { Name = "KILLER ITEMS", Items = { "SCP", "Wave", "BearTrap" } },
        { Name = "WINDOWS", Items = { "Window", "Barrier" } },
        { Name = "MAP", Items = { "Generator", "Hook", "Pallet", "Gift" } },
    }

    local displayed = {}
    local order = 0
    local firstKind

    local function addCategory(kind)
        if displayed[kind] or not styles[kind] then return end
        displayed[kind] = true
        firstKind = firstKind or kind
        order += 1

        local button = make("TextButton", sidebar, {
            Size = UDim2.new(1, -5, 0, 27),
            BackgroundColor3 = theme.Card,
            BorderSizePixel = 0,
            TextColor3 = theme.Text,
            Font = Enum.Font.Gotham,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = order,
        })
        round(button)
        make("UIPadding", button, { PaddingLeft = UDim.new(0, 10) })
        buttons[kind] = button
        local lastClick = -math.huge
        local lastClickPreset
        button.Activated:Connect(function()
            local now = os.clock()
            if selectedKind == kind and lastClickPreset == Store.ActivePreset and now - lastClick <= 0.35 then
                lastClick = -math.huge
                toggleCategory(kind)
            else
                lastClick = now
                lastClickPreset = Store.ActivePreset
                selectCategory(kind)
            end
        end)
    end

    local function addGroup(name, items)
        local hasItem = false
        for _, kind in items do
            if styles[kind] and not displayed[kind] then
                hasItem = true
                break
            end
        end
        if not hasItem then return end

        order += 1
        make("TextLabel", sidebar, {
            Size = UDim2.new(1, -5, 0, 20),
            BackgroundTransparency = 1,
            Text = "  " .. name,
            TextColor3 = theme.Muted,
            Font = Enum.Font.GothamBold,
            TextSize = 10,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = order,
        })
        for _, kind in items do addCategory(kind) end
    end

    for _, group in groups do addGroup(group.Name, group.Items) end

    local other = {}
    for kind in styles do
        if not displayed[kind] then table.insert(other, kind) end
    end
    table.sort(other)
    addGroup("OTHER", other)

    if firstKind then selectCategory(firstKind) end

    -- Photoshop-style HSV picker: click either color swatch.
    local function smallButton(parent, text, x, y, w, h)
        local button = make("TextButton", parent, {
            Position = UDim2.fromOffset(x, y),
            Size = UDim2.fromOffset(w, h),
            Text = text,
            Font = Enum.Font.GothamBold,
            TextColor3 = theme.Text,
            TextSize = 12,
            BackgroundColor3 = theme.Header,
            BorderSizePixel = 0,
        })
        round(button, 4)
        return button
    end

    local colorPicker = CreateColorPicker({
        Panel = panel, Theme = theme, Styles = styles,
        Make = make, Round = round, Label = label, SmallButton = smallButton,
        BeginDrag = beginDrag, ClearDrag = function() drag = nil end,
        ColorToHex = colorToHex, GetSelectedKind = function() return selectedKind end,
        ChangeStyle = changeStyle,
        Refresh = function()
            refreshFill()
            refreshOutline()
            refreshHotButton()
        end,
    })
    openPicker, closePicker = colorPicker.Open, colorPicker.Close

    -- Config export/import: standard Roblox LocalScripts cannot access PC files.
    -- Copy the exported JSON to a .json file and paste it back to load.
    local configButton = smallButton(panel, "CONFIG", 372, 298, 86, 25)
    configButton.Position = UDim2.new(1, -98, 1, -32)
    local configPanel = make("Frame", panel, {
        Position = UDim2.fromOffset(10, 78),
        Size = UDim2.new(1, -20, 1, -118),
        BackgroundColor3 = theme.Card,
        BorderSizePixel = 0,
        Visible = false,
        Active = true,
        ZIndex = 20,
    })
    round(configPanel, 6)
    make("UIStroke", configPanel, { Color = theme.Muted, Thickness = 1 })
    local configTitle = label(configPanel, "CONFIG / JSON", 10, 3, 360, 26)
    configTitle.Font = Enum.Font.GothamBold
    local closeConfig = smallButton(configPanel, "X", 405, 5, 32, 24)
    closeConfig.Position = UDim2.new(1, -42, 0, 5)

    local jsonBox = make("TextBox", configPanel, {
        Position = UDim2.fromOffset(10, 35),
        Size = UDim2.new(1, -20, 1, -98),
        BackgroundColor3 = theme.Input,
        TextColor3 = theme.Text,
        Font = Enum.Font.Code,
        TextSize = 11,
        TextWrapped = true,
        MultiLine = true,
        ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        BorderSizePixel = 0,
        PlaceholderText = "Paste saved JSON here, then LOAD",
        Text = "",
    })
    round(jsonBox, 4)
    make("UIPadding", jsonBox, {
        PaddingLeft = UDim.new(0, 6),
        PaddingRight = UDim.new(0, 6),
        PaddingTop = UDim.new(0, 5),
    })
    local exportButton = smallButton(configPanel, "EXPORT", 10, 194, 95, 27)
    local importButton = smallButton(configPanel, "LOAD", 112, 194, 95, 27)
    local configStatus = label(configPanel, "", 10, 223, 428, 22, theme.Muted)
    configStatus.TextSize = 11
    exportButton.Position = UDim2.new(0, 10, 1, -56)
    importButton.Position = UDim2.new(0, 112, 1, -56)
    configStatus.Position = UDim2.new(0, 10, 1, -27)
    configStatus.Size = UDim2.new(1, -20, 0, 22)


    local function refreshPresetButtons()
        for name, button in presetButtons do
            button.BackgroundColor3 = name == Store.ActivePreset and theme.Accent or theme.Card
        end
        configTitle.Text = "CONFIG / JSON · " .. Store.ActivePreset
    end

    local function refreshEditor()
        refreshLinkButton()
        refreshPresetButtons()
        if selectedKind then selectCategory(selectedKind) end
    end

    local function exportConfig()
        jsonBox.Text = Store:Export()
        configStatus.Text = "Exported " .. Store.ActivePreset .. " · Ctrl+A, Ctrl+C"
    end

    local function importConfig()
        local ok, message = Store:Import(jsonBox.Text)
        configStatus.Text = message
        if ok then refreshEditor() end
    end

    switchPreset = function(name)
        if name == Store.ActivePreset then return end
        local focused = UIS:GetFocusedTextBox()
        if focused and focused:IsDescendantOf(panel) then focused:ReleaseFocus() end
        closePicker()
        if Store:Switch(name) then
            refreshEditor()
            if configPanel.Visible then exportConfig() end
        end
    end
    refreshEditor()

    configButton.Activated:Connect(function()
        closePicker()
        configPanel.Visible = not configPanel.Visible
        if configPanel.Visible then exportConfig() end
    end)
    closeConfig.Activated:Connect(function() configPanel.Visible = false end)
    exportButton.Activated:Connect(exportConfig)
    importButton.Activated:Connect(importConfig)

    -- X toggles cursor capture. Z only hides the settings panel.
    local cursorOverride
    local function applyCursor()
        if cursorOverride == nil then return end
        -- Let the standard Roblox camera capture the cursor during right-click rotation.
        if cursorOverride and UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
            return
        end
        UIS.MouseBehavior = cursorOverride and Enum.MouseBehavior.Default or Enum.MouseBehavior.LockCenter
        UIS.MouseIconEnabled = cursorOverride
    end
    local bindingName = "MapHighlightsCursor"
    RunService:BindToRenderStep(bindingName, Enum.RenderPriority.Camera.Value + 1, applyCursor)

    UIS.InputBegan:Connect(function(input)
        if UIS:GetFocusedTextBox() or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
        if input.KeyCode == Enum.KeyCode.X then
            if cursorOverride == nil then
                cursorOverride = UIS.MouseBehavior ~= Enum.MouseBehavior.Default
            else
                cursorOverride = not cursorOverride
            end
            applyCursor()
        elseif input.KeyCode == Enum.KeyCode.Z then
            gui.Enabled = not gui.Enabled
            drag = nil
        end
    end)

    gui.Destroying:Connect(function()
        Store:Close()
        PlayerTracker.StopGuard()
        RunService:UnbindFromRenderStep(bindingName)
        if cursorOverride ~= nil then
            UIS.MouseBehavior = Enum.MouseBehavior.Default
            UIS.MouseIconEnabled = true
        end
    end)

    return gui
end

