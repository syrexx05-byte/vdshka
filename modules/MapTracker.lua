-- Tracks map models, attribute changes, windows and independent workspace objects.
return function(Config, HighlightService)
    local Workspace = game:GetService("Workspace")
    local Players = game:GetService("Players")
    local sessions = {}
    local highlights = HighlightService.Highlights
    local highlight = HighlightService.Highlight
    local removeHighlight = HighlightService.RemoveHighlight
    local isOurHighlight = HighlightService.IsOurHighlight

    local function collect(obj, found)
        if not obj:IsA("Model") or Players:GetPlayerFromCharacter(obj) then return end

        local name = obj.Name:lower()
        local kind = Config.Names[name]

        if not kind then
            for fragment, category in Config.Contains do
                if name:find(fragment, 1, true) then
                    kind = category
                    break
                end
            end
        end

        if not kind then return end

        if kind == "Window" and not obj:FindFirstChild(Config.Window.Trigger) then
            return
        end

        if kind == "Hook" and not obj:FindFirstChild(Config.HookHitBox, true) then
            return
        end

        if kind == "SCP" and not obj:FindFirstChildWhichIsA("Humanoid", true) then
            return
        end

        found[obj] = kind
    end

    local function processWindow(window)
        local bottom = window:FindFirstChild(Config.Window.Bottom)
        if not bottom then return end

        if bottom:IsA("BasePart") then
            bottom.Transparency = 0
        end

        highlight(bottom, "Window")

        for _, obj in bottom:GetChildren() do
            if obj.Name == Config.Window.Barrier and obj:IsA("Model") then
                highlight(obj, "Barrier")
            end
        end
    end

    local function updateGenerator(obj)
        local progress = math.clamp(
            tonumber(obj:GetAttribute(Config.Attributes.Progress)) or 0,
            0, 100
        )
        HighlightService.UpdateGeneratorProgress(obj, progress)

        if progress >= 100 then
            removeHighlight(obj)
            return
        end

        highlight(obj, "Generator", progress / 100)
    end

    local function updatePallet(obj)
        if obj:GetAttribute(Config.Attributes.Broken) == "Broken" then
            removeHighlight(obj)
        else
            highlight(obj, "Pallet")
        end
    end

    local function process(obj, kind, session)
        if kind == "Window" then
            processWindow(obj)
            return
        end

        if session.Watched[obj] then return end

        if kind == "Generator" then
            session.Watched[obj] = obj:GetAttributeChangedSignal(
                Config.Attributes.Progress
            ):Connect(function()
                updateGenerator(obj)
            end)
            updateGenerator(obj)

        elseif kind == "Pallet" then
            session.Watched[obj] = obj:GetAttributeChangedSignal(
                Config.Attributes.Broken
            ):Connect(function()
                updatePallet(obj)
            end)
            updatePallet(obj)

        else
            highlight(obj, kind)
        end
    end

    local function findWindow(obj, map)
        while obj and obj ~= map do
            if obj:IsA("Model") and obj.Name:lower() == "window" then
                return obj
            end
            obj = obj.Parent
        end
    end

    local function watchMap(map)
        if map.Name ~= Config.MapName or sessions[map] then return end

        local found = {}
        local session = {
            Found = found,
            Watched = {},
        }

        sessions[map] = session

        for _, obj in map:GetDescendants() do
            collect(obj, found)
        end

        for obj, kind in found do
            process(obj, kind, session)
        end

        session.Added = map.DescendantAdded:Connect(function(obj)
            if obj:IsA("Highlight") then
                if isOurHighlight(obj) then return end
                -- A native highlight may replicate after its model.
                local ancestor = obj.Parent
                while ancestor and ancestor ~= map do
                    local kind = found[ancestor]
                    if kind == "Generator" then updateGenerator(ancestor) break end
                    if kind == "Hook" then highlight(ancestor, kind) break end
                    ancestor = ancestor.Parent
                end
                return
            end

            collect(obj, found)

            if found[obj] then
                process(obj, found[obj], session)
            end

            if obj:IsA("BasePart") or obj.Name == "GeneratorBody" then
                local ancestor = obj.Parent
                while ancestor and ancestor ~= map do
                    if found[ancestor] == "Generator" then
                        updateGenerator(ancestor)
                        break
                    end
                    ancestor = ancestor.Parent
                end
            end

            -- Required marker descendants can replicate after their models.
            if obj:IsA("Humanoid") or obj.Name == Config.HookHitBox then
                local ancestor = obj.Parent
                while ancestor and ancestor ~= map do
                    collect(ancestor, found)
                    local kind = found[ancestor]
                    if kind == "SCP" or kind == "Hook" then
                        process(ancestor, kind, session)
                    end
                    ancestor = ancestor.Parent
                end
            end

            if obj.Name == Config.Window.Trigger
                or obj.Name == Config.Window.Bottom
                or obj.Name == Config.Window.Barrier then

                local window = findWindow(obj, map)

                if window then
                    collect(window, found)
                    if found[window] == "Window" then
                        processWindow(window)
                    end
                end
            end
        end)

        session.Removing = map.DescendantRemoving:Connect(function(obj)
            if obj:IsA("Highlight") then
                local ancestor = obj.Parent
                while ancestor and ancestor ~= map do
                    local kind = found[ancestor]
                    if kind == "Generator" or kind == "Hook" then
                        local target = ancestor
                        task.defer(function()
                            if not sessions[map] or not target:IsDescendantOf(map) then return end
                            if kind == "Generator" then updateGenerator(target)
                            else highlight(target, kind) end
                        end)
                        break
                    end
                    ancestor = ancestor.Parent
                end
            end
            local connection = session.Watched[obj]
            if connection then
                connection:Disconnect()
                session.Watched[obj] = nil
            end
            if found[obj] == "Generator" then HighlightService.RemoveGeneratorProgress(obj) end
            found[obj] = nil
            local owned = HighlightService.OwnedByModel[obj]
            local kind = owned and highlights[owned]
            if owned and kind ~= "Survivors" and kind ~= "Killer" then
                removeHighlight(obj)
            end
        end)
    end

    Workspace.ChildAdded:Connect(watchMap)

    Workspace.ChildRemoved:Connect(function(map)
        local session = sessions[map]
        if not session then return end

        session.Added:Disconnect()
        session.Removing:Disconnect()

        for _, connection in session.Watched do
            connection:Disconnect()
        end

        sessions[map] = nil
        for obj, kind in session.Found do
            if kind == "Generator" then HighlightService.RemoveGeneratorProgress(obj) end
        end

        for _, obj in map:GetDescendants() do
            local owned = HighlightService.OwnedByModel[obj]
            local kind = owned and highlights[owned]
            if owned and kind ~= "Survivors" and kind ~= "Killer" then
                removeHighlight(obj)
            end
        end
    end)

    for _, map in Workspace:GetChildren() do
        watchMap(map)
    end

    -- Direct Workspace objects are independent of Map.
    local workspaceSessions = {}

    local function watchWorkspaceObject(obj)
        if not obj:IsA("Model") or Players:GetPlayerFromCharacter(obj) or workspaceSessions[obj] then
            return
        end

        local kind = Config.WorkspaceObjects[obj.Name:lower()]
        if not kind then return end
        local session = {}
        workspaceSessions[obj] = session

        if kind == "Wave" then
            local function showPrimary()
                local primary = obj.PrimaryPart
                if primary then primary.Transparency = 0 end
            end

            session.Primary = obj:GetPropertyChangedSignal("PrimaryPart"):Connect(showPrimary)
            showPrimary()
        end

        highlight(obj, kind)
    end

    Workspace.ChildAdded:Connect(watchWorkspaceObject)
    Workspace.ChildRemoved:Connect(function(obj)
        local session = workspaceSessions[obj]
        if not session then return end
        if session.Primary then session.Primary:Disconnect() end
        workspaceSessions[obj] = nil
        removeHighlight(obj)
    end)

    for _, obj in Workspace:GetChildren() do
        watchWorkspaceObject(obj)
    end


    return { Sessions = sessions }
end
