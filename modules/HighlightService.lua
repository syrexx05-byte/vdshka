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
    local borrowed = {}
    local heatByHighlight = setmetatable({}, { __mode = "k" })
    local lastNativeSearch = setmetatable({}, { __mode = "k" })
    local targetIntent = setmetatable({}, { __mode = "k" })
    local highlight
    local requestNativeReview = function() end
    local container = Instance.new("Folder")
    container.Name = "VDVisibleHighlights"
    container.Parent = Workspace

    local function isOurHighlight(h)
        return ownedInstances[h] == true
    end

    -- Foreign overlays are never destroyed. Suspend them only while an
    -- enabled, owned overlay competes with them; restore their prior state.
    local foreignHighlights = {}
    -- Remember creation/observation order even after a borrowed overlay is released.
    local nativeOrder = setmetatable({}, { __mode = "k" })
    local nativeSequence = 0
    local function orderNative(h)
        if nativeOrder[h] == nil then
            nativeSequence += 1
            nativeOrder[h] = nativeSequence
        end
        return nativeOrder[h]
    end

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
        orderNative(h)
        if foreignHighlights[h] then syncForeign(h) return end
        local record = { Suppressed = false, Writing = false, Connections = {} }
        foreignHighlights[h] = record
        record.Connections = {
            h:GetPropertyChangedSignal("Adornee"):Connect(function()
                syncForeign(h)
                requestNativeReview(h)
            end),
            h:GetPropertyChangedSignal("Enabled"):Connect(function() syncForeign(h) end),
            h.AncestryChanged:Connect(function()
                if not h:IsDescendantOf(Workspace) then clearForeignWatch(h, true)
                else
                    syncForeign(h)
                    requestNativeReview(h)
                end
            end),
            h.Destroying:Connect(function() clearForeignWatch(h, false) end),
        }
        syncForeign(h)
        requestNativeReview(h)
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
        return h ~= nil and isOurHighlight(h) and ownedByModel[target] == h
            and (h.Parent == container or (borrowed[h] ~= nil and h.Parent ~= nil))
    end

    -- Every tracked category can borrow its native Highlight instead of
    -- competing with it. Never take a native overlay from a separately
    -- tracked nested target (e.g. a Barrier inside a Window's Bottom).
    local borrowProperties = {
        "Enabled", "FillColor", "OutlineColor",
        "FillTransparency", "OutlineTransparency", "DepthMode", "Adornee",
    }

    local function independentlyTracked(instance, root)
        while instance and instance ~= root do
            if ownedByModel[instance] then return true end
            if instance:IsA("Model") then
                local name = instance.Name:lower()
                if Config.Names[name] or Config.WorkspaceObjects[name]
                    or instance.Name == Config.Window.Barrier then return true end
                for fragment in Config.Contains do
                    if name:find(fragment, 1, true) then return true end
                end
            end
            instance = instance.Parent
        end
        return false
    end

    local function isPlayerKind(kind)
        return kind == "Survivors" or kind == "Killer"
    end

    local function findNativeHighlight(obj, kind)
        local preferred = kind == "Generator" and obj:FindFirstChild("GeneratorBody", true) or obj

        local function usable(child, exactOnly)
            if not child:IsA("Highlight") or isOurHighlight(child) or not child.Parent then return false end
            local adorn = child.Adornee or child.Parent
            if not adorn then return false end
            if adorn == obj or adorn == preferred then return true end
            if exactOnly then return false end
            return adorn:IsDescendantOf(obj) and child:IsDescendantOf(obj)
                and not independentlyTracked(adorn, obj)
        end

        if isPlayerKind(kind) then
            -- A game may create an additional native overlay when a player
            -- is downed. Prefer the most recently observed native for this
            -- character, rather than keeping an older borrowed overlay forever.
            local newest, newestOrder
            local function consider(child)
                if usable(child, false) then
                    local order = orderNative(child)
                    if newestOrder == nil or order > newestOrder then
                        newest, newestOrder = child, order
                    end
                end
            end
            for _, child in obj:GetDescendants() do consider(child) end
            for child in foreignHighlights do
                if child.Adornee then consider(child) end
            end
            return newest
        end

        -- Prefer exact/native targets before considering nested geometry.
        for _, child in preferred:GetChildren() do
            if usable(child, true) then return child end
        end
        if preferred ~= obj then
            for _, child in obj:GetChildren() do
                if usable(child, true) then return child end
            end
        end
        for _, child in obj:GetDescendants() do
            if usable(child, true) then return child end
        end
        -- A game's overlay can be parented elsewhere with an explicit Adornee.
        for child in foreignHighlights do
            if child.Adornee and usable(child, true) then return child end
        end
        for _, child in obj:GetDescendants() do
            if usable(child, false) then return child end
        end
    end

    local function restoreBorrowed(h, record)
        if not record.Active then return end
        record.Active = false
        record.Writing = true
        if h.Parent then
            for _, property in borrowProperties do
                h[property] = record.Original[property]
            end
        end
        record.Writing = false
        record.Original = {}
        record.Desired = {}
    end

    local function unregisterBorrowed(h, record, restore)
        if restore then restoreBorrowed(h, record) end
        for _, connection in record.Connections do connection:Disconnect() end
        borrowed[h] = nil
        ownedInstances[h] = nil
    end

    local function destroyOwnedHighlight(h)
        if not h or not isOurHighlight(h) then return end
        local target = ownerByHighlight[h]
        if target and ownedByModel[target] == h then ownedByModel[target] = nil end
        ownerByHighlight[h] = nil
        highlights[h] = nil
        heatByHighlight[h] = nil
        local record = borrowed[h]
        if record then
            -- Never destroy or reparent a game-owned Highlight.
            unregisterBorrowed(h, record, true)
            if h.Parent then watchForeign(h) end
        else
            h:Destroy()
        end
        syncAllForeign()
    end

    local function applyStyle(h, kind)
        local style = styles[kind]
        if not style then return end
        local fill, outline = style.FillColor, style.OutlineColor
        if kind == "Generator" and style.HotEnabled ~= false then
            local heat = heatByHighlight[h] or 0
            local hot = style.HotColor or Config.Colors.GeneratorHot
            fill = fill:Lerp(hot, heat)
            outline = outline:Lerp(hot, heat)
        end
        local enabled = masterEnabled and style.Enabled
        local record = borrowed[h]
        if record then
            if not enabled then restoreBorrowed(h, record) return end
            if not record.Active then
                record.Active = true
                record.Original = {}
                for _, property in borrowProperties do record.Original[property] = h[property] end
            end
            record.Desired = {
                FillColor = fill, OutlineColor = outline,
                FillTransparency = style.FillTransparency,
                OutlineTransparency = style.OutlineTransparency,
                DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
                Enabled = true,
                Adornee = record.Original.Adornee,
            }
            -- For characters, use the full character during our overlay.
            -- The native Adornee (including nil) is restored afterward.
            if kind == "Survivors" or kind == "Killer" then
                record.Desired.Adornee = ownerByHighlight[h]
            end
            record.Writing = true
            for _, property in borrowProperties do
                local desired = record.Desired[property]
                if h[property] ~= desired then h[property] = desired end
            end
            record.Writing = false
            return
        end
        h.FillColor = fill
        h.OutlineColor = outline
        h.FillTransparency = style.FillTransparency
        h.OutlineTransparency = style.OutlineTransparency
        h.Enabled = enabled
    end

    highlight = function(obj, kind, heat, forceNativeSearch)
        if not (obj:IsA("Model") or obj:IsA("BasePart")) or not styles[kind] then return end
        local intent = targetIntent[obj]
        if not intent then
            intent = {}
            targetIntent[obj] = intent
        end
        intent.Kind = kind
        if heat ~= nil then intent.Heat = heat end
        local h = ownedByModel[obj]
        if h and not isAttached(h, obj) then
            destroyOwnedHighlight(h)
            ownedByModel[obj] = nil
            h = nil
        end
        local native
        local currentlyBorrowed = h and borrowed[h]
        if not currentlyBorrowed or isPlayerKind(kind) then
            local now = os.clock()
            -- Review a player even if an older native Highlight is borrowed.
            -- Returning an old overlay to the game must not cause ping-pong.
            if not h or forceNativeSearch or now - (lastNativeSearch[obj] or -math.huge) >= 0.5 then
                lastNativeSearch[obj] = now
                native = findNativeHighlight(obj, kind)
                if native and currentlyBorrowed and orderNative(native) <= orderNative(h) then
                    native = nil
                end
            end
        end
        if native then
            if h then destroyOwnedHighlight(h) end
            clearForeignWatch(native, true)
            h = native
            ownedByModel[obj] = h
            ownerByHighlight[h] = obj
            ownedInstances[h] = true
            highlights[h] = kind
            local record = { Active = false, Writing = false, Connections = {}, Original = {}, Desired = {} }
            borrowed[h] = record
            for _, property in borrowProperties do
                table.insert(record.Connections, h:GetPropertyChangedSignal(property):Connect(function()
                    if not record.Active or record.Writing or borrowed[h] ~= record then return end
                    local desired = record.Desired[property]
                    if h[property] == desired then return end
                    -- Preserve real changes requested by the game while borrowing.
                    record.Original[property] = h[property]
                    task.defer(function()
                        if borrowed[h] == record and record.Active and h.Parent then
                            applyStyle(h, highlights[h])
                        end
                    end)
                end))
            end
            table.insert(record.Connections, obj.AncestryChanged:Connect(function()
                if not obj:IsDescendantOf(Workspace) and ownedByModel[obj] == h then
                    destroyOwnedHighlight(h)
                end
            end))
            table.insert(record.Connections, h.Destroying:Connect(function()
                if ownedByModel[obj] == h then ownedByModel[obj] = nil end
                ownerByHighlight[h] = nil
                highlights[h] = nil
                heatByHighlight[h] = nil
                unregisterBorrowed(h, record, false)
                syncAllForeign()
                -- If a native overlay is genuinely destroyed while the target
                -- is still active, recreate our fallback. Players are handled
                -- by PlayerTracker, which also checks their current team.
                task.defer(function()
                    local current = targetIntent[obj]
                    if current ~= intent or ownedByModel[obj] or not obj:IsDescendantOf(Workspace) then return end
                    if current.Kind == "Killer" or current.Kind == "Survivors" then return end
                    if current.Kind == "Generator" and (tonumber(obj:GetAttribute(Config.Attributes.Progress)) or 0) >= 100 then return end
                    if current.Kind == "Pallet" and obj:GetAttribute(Config.Attributes.Broken) == "Broken" then return end
                    highlight(obj, current.Kind, current.Heat, true)
                end)
            end))
            syncForeignForNewTarget(obj)
        end
        if not h then
            h = Instance.new("Highlight")
            h.Name = HIGHLIGHT_NAME
            h.Adornee = obj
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
            if heat ~= nil then
                heatByHighlight[h] = heat
                h:SetAttribute("Heat", heat)
            end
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
        if heat ~= nil then heatByHighlight[h] = heat end
        if not borrowed[h] then
            h.Name = HIGHLIGHT_NAME
            h.Adornee = obj
            h:SetAttribute("Category", kind)
            if heat ~= nil then h:SetAttribute("Heat", heat) end
        end
        applyStyle(h, kind)
        return h
    end

    local pendingReview = setmetatable({}, { __mode = "k" })
    requestNativeReview = function(native)
        if pendingReview[native] then return end
        pendingReview[native] = true
        task.defer(function()
            pendingReview[native] = nil
            if isOurHighlight(native) or not native.Parent or not foreignHighlights[native] then return end
            local target = native.Adornee or native.Parent
            while target and target ~= Workspace do
                local owned = ownedByModel[target]
                if owned then
                    local intent = targetIntent[target]
                    if intent and (not borrowed[owned] or isPlayerKind(intent.Kind)) then
                        highlight(target, intent.Kind, intent.Heat, true)
                    end
                    return
                end
                target = target.Parent
            end
        end)
    end

    local function removeHighlight(obj)
        targetIntent[obj] = nil
        lastNativeSearch[obj] = nil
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
