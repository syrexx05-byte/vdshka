-- Owns Highlight instances, their styles, and registered labels.
return function(Config)
    local Workspace = game:GetService("Workspace")
    local styles = {}
    -- Runtime master switch; never serialized into any profile.
    local masterEnabled = true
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
    local ownerByHighlight = setmetatable({}, { __mode = "k" })
    local container = Instance.new("Folder")
    container.Name = "VDVisibleHighlights"
    container.Parent = Workspace

    local function isOurHighlight(h)
        return ownedInstances[h] == true
    end

    -- Foreign overlays are never destroyed. Suspend them only while an
    -- enabled, owned overlay competes with them; restore their prior state.
    local foreignHighlights = {}

    local function setForeignEnabled(h, record, value)
        if h.Enabled == value then return end
        record.Writing = true
        h.Enabled = value
        record.Writing = false
    end

    local function releaseForeign(h, record)
        if not record.Suppressed then return end
        record.Suppressed = false
        -- Restore an overlay that was originally enabled or that the game
        -- attempted to enable while it was temporarily suppressed.
        setForeignEnabled(h, record, record.RestoreEnabled == true)
        record.RestoreEnabled = nil
    end

    local function clearForeignWatch(h, restore)
        local record = foreignHighlights[h]
        if not record then return end
        foreignHighlights[h] = nil
        for _, connection in record.Connections do connection:Disconnect() end
        if restore and h.Parent then releaseForeign(h, record) end
    end

    local function findEnabledOwnedTarget(instance)
        if not masterEnabled then return nil end
        while instance and instance ~= Workspace do
            local owned = ownedByModel[instance]
            local style = owned and styles[highlights[owned]]
            if style and style.Enabled then return instance end
            instance = instance.Parent
        end
    end

    local function syncForeign(h)
        local record = foreignHighlights[h]
        if not record or record.Writing or isOurHighlight(h) then return end
        if not h.Parent or not h:IsDescendantOf(Workspace) then return end
        local target = findEnabledOwnedTarget(h.Adornee) or findEnabledOwnedTarget(h.Parent)
        if target then
            if not record.Suppressed then
                record.RestoreEnabled = h.Enabled
                record.Suppressed = true
            elseif h.Enabled then
                record.RestoreEnabled = true
            end
            setForeignEnabled(h, record, false)
        else
            releaseForeign(h, record)
        end
    end

    local function watchForeign(h)
        if not h:IsA("Highlight") or isOurHighlight(h) then return end
        if foreignHighlights[h] then syncForeign(h) return end
        local record = { Suppressed = false, Writing = false, Connections = {} }
        foreignHighlights[h] = record
        record.Connections = {
            h:GetPropertyChangedSignal("Adornee"):Connect(function() syncForeign(h) end),
            h:GetPropertyChangedSignal("Enabled"):Connect(function() syncForeign(h) end),
            h.AncestryChanged:Connect(function()
                if not h:IsDescendantOf(Workspace) then clearForeignWatch(h, true)
                else syncForeign(h) end
            end),
            h.Destroying:Connect(function() clearForeignWatch(h, false) end),
        }
        syncForeign(h)
    end

    local function syncAllForeign()
        for h in foreignHighlights do syncForeign(h) end
    end

    Workspace.DescendantAdded:Connect(watchForeign)
    for _, instance in Workspace:GetDescendants() do
        if instance:IsA("Highlight") then watchForeign(instance) end
    end

    local function syncForeignForNewTarget(target)
        syncAllForeign()
        for _, instance in target:GetDescendants() do
            if instance:IsA("Highlight") and not isOurHighlight(instance) then
                watchForeign(instance)
            end
        end
    end

    local function isAttached(h, target)
        return h ~= nil and isOurHighlight(h) and h.Parent == container
            and ownedByModel[target] == h
    end

    local function resolveAdornee(obj, kind)
        if kind == "Generator" then
            local body = obj:FindFirstChild("GeneratorBody", true)
            if body and (body:IsA("Model") or body:IsA("BasePart")) then return body end
        end
        return obj
    end

    local function destroyOwnedHighlight(h)
        if not h or not isOurHighlight(h) then return end
        local target = ownerByHighlight[h]
        if target and ownedByModel[target] == h then ownedByModel[target] = nil end
        ownerByHighlight[h] = nil
        highlights[h] = nil
        -- Keep the weak ownership marker until the instance itself is collected,
        -- including during deferred DescendantAdded/Removing callbacks.
        h:Destroy()
        syncAllForeign()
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
        h.Enabled = masterEnabled and style.Enabled
    end

    local function highlight(obj, kind, heat)
        if not (obj:IsA("Model") or obj:IsA("BasePart")) or not styles[kind] then return end
        local h = ownedByModel[obj]
        if h and not isAttached(h, obj) then
            destroyOwnedHighlight(h)
            ownedByModel[obj] = nil
            h = nil
        end
        if not h then
            h = Instance.new("Highlight")
            h.Name = HIGHLIGHT_NAME
            h.Adornee = resolveAdornee(obj, kind)
            h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop

            -- Register ownership BEFORE parenting. Foreign cleanup can never
            -- confuse a freshly created MapHighlight with another Highlight.
            ownedByModel[obj] = h
            ownerByHighlight[h] = obj
            ownedInstances[h] = true
            highlights[h] = kind
            syncForeignForNewTarget(obj)
            local ancestry = obj.AncestryChanged:Connect(function()
                if not obj:IsDescendantOf(Workspace) and ownedByModel[obj] == h then
                    destroyOwnedHighlight(h)
                end
            end)
            h.Destroying:Connect(function()
                ancestry:Disconnect()
                if ownedByModel[obj] == h then ownedByModel[obj] = nil end
                ownerByHighlight[h] = nil
                highlights[h] = nil
                syncAllForeign()
            end)
            h:SetAttribute("Category", kind)
            if heat ~= nil then h:SetAttribute("Heat", heat) end
            applyStyle(h, kind)

            local lastRestore = -math.huge
            h:GetPropertyChangedSignal("Enabled"):Connect(function()
                local category = highlights[h]
                local style = styles[category]
                if masterEnabled and style and style.Enabled and not h.Enabled
                    and isAttached(h, obj) then
                    -- A small throttle prevents a feedback loop with another
                    -- script that writes Enabled in its own change callback.
                    local now = os.clock()
                    if now - lastRestore >= 0.02 then
                        lastRestore = now
                        task.defer(function()
                            local current = styles[highlights[h]]
                            if isAttached(h, obj)
                                and masterEnabled and current and current.Enabled and not h.Enabled then
                                h.Enabled = true
                            end
                        end)
                    end
                end
            end)

            h.Parent = container
        end
        highlights[h] = kind
        h.Name = HIGHLIGHT_NAME
        h.Adornee = resolveAdornee(obj, kind)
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
                + Vector3.new(0, size.Y * 0.25, 0)
        end
        billboard.ProgressText.Text = string.format("%d%%", math.floor(progress))
        local style = styles.Generator
        billboard.Enabled = masterEnabled and style.Enabled and style.ProgressEnabled ~= false
    end

    local function refreshCategory(kind)
        if kind == "Generator" then
            for model, billboard in generatorLabels do
                if billboard.Parent and model.Parent then
                    billboard.Enabled = masterEnabled and styles.Generator.Enabled and styles.Generator.ProgressEnabled ~= false
                else
                    removeGeneratorProgress(model)
                end
            end
        end
        if kind == "Killer" then
            for character, billboard in killerLabels do
                if billboard.Parent then billboard.Enabled = masterEnabled and styles.Killer.Enabled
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
        syncAllForeign()
    end


    local function setMasterEnabled(enabled)
        masterEnabled = enabled == true
        for kind in styles do refreshCategory(kind) end
        syncAllForeign()
    end

    return {
        GetMasterEnabled = function() return masterEnabled end,
        SetMasterEnabled = setMasterEnabled,
        Styles = styles,
        Highlights = highlights,
        OwnedByModel = ownedByModel,
        KillerLabels = killerLabels,
        IsOurHighlight = isOurHighlight,
        IsAttached = isAttached,
        SyncForeignHighlight = watchForeign,
        ApplyStyle = applyStyle,
        Highlight = highlight,
        RemoveHighlight = removeHighlight,
        RefreshCategory = refreshCategory,
        UpdateGeneratorProgress = updateGeneratorProgress,
        RemoveGeneratorProgress = removeGeneratorProgress,
    }
end
