-- HSV picker; depends only on the UI callbacks passed in by SettingsUI.
return function(ctx)
    local panel, theme, styles = ctx.Panel, ctx.Theme, ctx.Styles
    local make, round, label, smallButton = ctx.Make, ctx.Round, ctx.Label, ctx.SmallButton
    local beginDrag, colorToHex = ctx.BeginDrag, ctx.ColorToHex
    local getSelectedKind, changeStyle = ctx.GetSelectedKind, ctx.ChangeStyle

    local picker = make("Frame", panel, {
        Position = UDim2.fromOffset(176, 145),
        Size = UDim2.new(1, -188, 0, 215),
        BackgroundColor3 = theme.Card,
        BorderSizePixel = 0,
        ZIndex = 10,
        Visible = false,
        Active = true,
    })
    round(picker, 6)
    make("UIStroke", picker, { Color = theme.Muted, Thickness = 1 })
    local pickerTitle = label(picker, "Color picker", 10, 3, 235, 28)
    pickerTitle.Font = Enum.Font.GothamBold
    local closeColor = smallButton(picker, "X", 267, 5, 32, 24)
    closeColor.Position = UDim2.new(1, -42, 0, 5)

    local sv = make("TextButton", picker, {
        Position = UDim2.fromOffset(10, 37),
        Size = UDim2.new(1, -75, 0, 133),
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        BackgroundColor3 = Color3.new(1, 0, 0),
    })
    local white = make("Frame", sv, {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Active = false,
    })
    make("UIGradient", white, {
        Rotation = 0,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(1, 1),
        }),
    })
    local black = make("Frame", sv, {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BorderSizePixel = 0,
        Active = false,
        ZIndex = 2,
    })
    make("UIGradient", black, {
        Rotation = 90,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(1, 0),
        }),
    })
    local svMarker = make("Frame", sv, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(12, 12),
        BackgroundTransparency = 1,
        Active = false,
        ZIndex = 3,
    })
    round(svMarker, 6)
    make("UIStroke", svMarker, { Color = Color3.new(1, 1, 1), Thickness = 2 })

    local hue = make("TextButton", picker, {
        Position = UDim2.new(1, -53, 0, 37),
        Size = UDim2.fromOffset(24, 133),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
    })
    local points = {}
    for i = 0, 6 do
        table.insert(points, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6, 1, 1)))
    end
    make("UIGradient", hue, { Rotation = 90, Color = ColorSequence.new(points) })
    local hueMarker = make("Frame", hue, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.new(1, 6, 0, 5),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        ZIndex = 3,
        Active = false,
    })
    make("UIStroke", hueMarker, { Color = Color3.new(0, 0, 0), Thickness = 1 })
    local preview = make("Frame", picker, {
        Position = UDim2.fromOffset(10, 179),
        Size = UDim2.fromOffset(28, 26),
        BorderSizePixel = 0,
    })
    round(preview, 4)
    local previewText = label(picker, "", 46, 179, 180, 26)
    local doneColor = smallButton(picker, "DONE", 236, 179, 64, 26)
    doneColor.Position = UDim2.new(1, -74, 0, 179)
    local hueValue, saturationValue, brightnessValue = 0, 0, 1
    local pickerPrefix

    local function refreshPicker(apply)
        local color = Color3.fromHSV(hueValue, saturationValue, brightnessValue)
        sv.BackgroundColor3 = Color3.fromHSV(hueValue, 1, 1)
        svMarker.Position = UDim2.fromScale(saturationValue, 1 - brightnessValue)
        hueMarker.Position = UDim2.fromScale(0.5, hueValue)
        preview.BackgroundColor3 = color
        previewText.Text = colorToHex(color)

        if apply and pickerPrefix and getSelectedKind() then
            changeStyle(pickerPrefix .. "Color", color)
            ctx.Refresh()
        end
    end

    local function closePicker()
        picker.Visible = false
        pickerPrefix = nil
        ctx.ClearDrag()
    end

    local function openPicker(prefix)
        if not getSelectedKind() then return end
        pickerPrefix = prefix
        local color = styles[getSelectedKind()][prefix .. "Color"]
        hueValue, saturationValue, brightnessValue = color:ToHSV()
        pickerTitle.Text = getSelectedKind() .. " / " .. prefix
        picker.Visible = true
        refreshPicker(false)
    end

    sv.InputBegan:Connect(function(input)
        beginDrag(input, function(position)
            if not picker.Visible then return end
            saturationValue = math.clamp((position.X - sv.AbsolutePosition.X) / sv.AbsoluteSize.X, 0, 1)
            brightnessValue = 1 - math.clamp((position.Y - sv.AbsolutePosition.Y) / sv.AbsoluteSize.Y, 0, 1)
            refreshPicker(true)
        end)
    end)

    hue.InputBegan:Connect(function(input)
        beginDrag(input, function(position)
            if not picker.Visible then return end
            hueValue = math.clamp((position.Y - hue.AbsolutePosition.Y) / hue.AbsoluteSize.Y, 0, 1)
            refreshPicker(true)
        end)
    end)

    closeColor.Activated:Connect(closePicker)
    doneColor.Activated:Connect(closePicker)


    return { Open = openPicker, Close = closePicker }
end

