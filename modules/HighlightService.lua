-- Owns Highlight instances, their styles, and registered labels.
return function(Config)
    local styles = {}
    local highlights = {}
    local killerLabels = {}

    for kind, color in Config.Colors do
        if kind ~= "GeneratorHot" then
            styles[kind] = {
                Enabled = true,
                FillColor = color,
                OutlineColor = color,
                FillTransparency = Config.FillTransparency,
                OutlineTransparency = Config.OutlineTransparency,
            }
        end
    end
    styles.Generator.HotColor = Config.Colors.GeneratorHot
    styles.Generator.HotEnabled = Config.GeneratorHotEnabled
    styles.Generator.ProgressEnabled = Config.GeneratorProgressEnabled
    local generatorLabels = {}

    local HIGHLIGHT_NAME = "MapHighlight"
    local ownedByModel = setmetatable({}, { __mode = "k" })
    local ownedInstances = setmetatable({}, { __mode = "k" })

    local function isOurHighlight(h)
        return ownedInstances[h] == true
    end

    local function destroyOwnedHighlight(h)
        if not h or not isOurHighlight(h) then return end
        local target = h.Adornee
        if target and ownedByModel[target] == h then ownedByModel[target] = nil end
        highlights[h] = nil
        -- Keep the weak ownership marker until the instance itself is collected,
        -- including during deferred DescendantAdded/Removing callbacks.
        h:Destroy()
    end

    local function applyStyle(h, kind)
        local style = styles[kind]
        if not style then return end
        local fill, outline = style.FillColor, style.OutlineColor
        if kind == "Generator" and style.HotEnabled ~= false then
            local heat = h:GetAttribute("Heat") or 0
            local hot = style.HotColor or Config.Colors.GeneratorHot
            fill = fill:Lerp(hot, heat)
            outline = outline:Lerp(hot, heat)
        end
        h.FillColor = fill
        h.OutlineColor = outline
        h.FillTransparency = style.FillTransparency
        h.OutlineTransparency = style.OutlineTransparency
        h.Enabled = style.Enabled
    end

    local function highlight(obj, kind, heat)
        if not (obj:IsA("Model") or obj:IsA("BasePart")) or not styles[kind] then return end
        local h = ownedByModel[obj]
        if h and h.Parent ~= obj then
            destroyOwnedHighlight(h)
            ownedByModel[obj] = nil
            h = nil
        end
        if not h then
            h = Instance.new("Highlight")
            h.Name = HIGHLIGHT_NAME
            h.Adornee = obj

            -- Register ownership BEFORE parenting. Foreign cleanup can never
            -- confuse a freshly created MapHighlight with another Highlight.
            ownedByModel[obj] = h
            ownedInstances[h] = true
            highlights[h] = kind
            h:SetAttribute("Category", kind)
            if heat ~= nil then h:SetAttribute("Heat", heat) end
            applyStyle(h, kind)

            local lastRestore = -math.huge
            h:GetPropertyChangedSignal("Enabled"):Connect(function()
                local category = highlights[h]
                local style = styles[category]
                if (category == "Survivors" or category == "Killer" or category == "SCP")
                    and style and style.Enabled and not h.Enabled
                    and h.Parent == obj and ownedByModel[obj] == h then
                    -- A small throttle prevents a feedback loop with another
                    -- script that writes Enabled in its own change callback.
                    local now = os.clock()
                    if now - lastRestore >= 0.02 then
                        lastRestore = now
                        task.defer(function()
                            local current = styles[highlights[h]]
                            if h.Parent == obj and ownedByModel[obj] == h
                                and current and current.Enabled and not h.Enabled then
                                h.Enabled = true
                            end
                        end)
                    end
                end
            end)

            h.Parent = obj
        end
        highlights[h] = kind
        h.Name = HIGHLIGHT_NAME
        h.Adornee = obj
        h:SetAttribute("Category", kind)
        if heat ~= nil then h:SetAttribute("Heat", heat) end
        applyStyle(h, kind)
        return h
    end

    local function removeHighlight(obj)
        local h = ownedByModel[obj]
        if h then
            ownedByModel[obj] = nil
            destroyOwnedHighlight(h)
        end
    end

    local function removeGeneratorProgress(model)
        local billboard = generatorLabels[model]
        if billboard then
            generatorLabels[model] = nil
            billboard:Destroy()
        end
    end

    local function updateGeneratorProgress(model, progress)
        if progress >= 100 then
            removeGeneratorProgress(model)
            return
        end
        local adornee = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
        if not adornee then return end
        local billboard = generatorLabels[model]
        if not billboard or not billboard.Parent then
            billboard = Instance.new("BillboardGui")
            billboard.Name = "GeneratorProgress"
            billboard.Size = UDim2.fromOffset(110, 30)
            billboard.AlwaysOnTop = true

            local text = Instance.new("TextLabel")
            text.Name = "ProgressText"
            text.Size = UDim2.fromScale(1, 1)
            text.BackgroundTransparency = 1
            text.TextColor3 = Color3.new(1, 1, 1)
            text.TextStrokeColor3 = Color3.new(0, 0, 0)
            text.TextStrokeTransparency = 0.15
            text.Font = Enum.Font.GothamBold
            text.TextSize = 16
            text.Parent = billboard

            billboard.Parent = model
            generatorLabels[model] = billboard
        end
        if billboard.Adornee ~= adornee then
            billboard.Adornee = adornee
            local bounds, size = model:GetBoundingBox()
            billboard.StudsOffsetWorldSpace = bounds.Position - adornee.Position
                + Vector3.new(0, size.Y / 2 + 0.6, 0)
        end
        billboard.ProgressText.Text = string.format("%d%%", math.floor(progress))
        local style = styles.Generator
        billboard.Enabled = style.Enabled and style.ProgressEnabled ~= false
    end

    local function refreshCategory(kind)
        if kind == "Generator" then
            for model, billboard in generatorLabels do
                if billboard.Parent and model.Parent then
                    billboard.Enabled = styles.Generator.Enabled and styles.Generator.ProgressEnabled ~= false
                else
                    removeGeneratorProgress(model)
                end
            end
        end
        if kind == "Killer" then
            for character, billboard in killerLabels do
                if billboard.Parent then billboard.Enabled = styles.Killer.Enabled
                else killerLabels[character] = nil end
            end
        end

        for h, category in highlights do
            if not h.Parent then
                highlights[h] = nil
            elseif category == kind then
                applyStyle(h, kind)
            end
        end
    end


    return {
        Styles = styles,
        Highlights = highlights,
        OwnedByModel = ownedByModel,
        KillerLabels = killerLabels,
        IsOurHighlight = isOurHighlight,
        ApplyStyle = applyStyle,
        Highlight = highlight,
        RemoveHighlight = removeHighlight,
        RefreshCategory = refreshCategory,
        UpdateGeneratorProgress = updateGeneratorProgress,
        RemoveGeneratorProgress = removeGeneratorProgress,
    }
end

