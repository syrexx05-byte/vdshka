-- Tracks player characters, their team, mask/ability labels and Cured copies.
return function(Config, HighlightService, MapTracker)
    local Workspace = game:GetService("Workspace")
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local sessions = MapTracker.Sessions
    local styles = HighlightService.Styles
    local highlights = HighlightService.Highlights
    local killerLabels = HighlightService.KillerLabels
    local ownedByModel = HighlightService.OwnedByModel
    local isOurHighlight = HighlightService.IsOurHighlight
    local highlight = HighlightService.Highlight
    local applyStyle = HighlightService.ApplyStyle
    local removeHighlight = HighlightService.RemoveHighlight

    -- Player highlights and Killer mask labels are independent of Map.
    local playerSessions = {}
    local localPlayer = Players.LocalPlayer

    local function removeMaskLabel(character)
        local billboard = killerLabels[character]
        if billboard then
            killerLabels[character] = nil
            billboard:Destroy()
        end
    end

    local function updateMaskLabel(player, session)
        local character = session.Character
        if not character then return end
        local team = player.Team
        local kind = team and Config.Teams[team.Name:lower()]
        if player == localPlayer or kind ~= "Killer" then
            removeMaskLabel(character)
            return
        end

        local mask = character:GetAttribute("mask") or character:GetAttribute("Mask")
        local text = type(mask) == "string" and Config.Masks[mask:lower()]
        local ability
        if character:GetAttribute("FrenzyEnding") == true then
            ability = "ABILITY END"
        elseif character:GetAttribute("Frenzy") == true then
            ability = "ABILITY"
        end

        local head = character:FindFirstChild("Head")

        if (not text and not ability) or not head or not head:IsA("BasePart") then
            removeMaskLabel(character)
            return
        end

        local billboard = killerLabels[character]
        if not billboard or not billboard.Parent then
            billboard = Instance.new("BillboardGui")
            billboard.Name = "KillerMaskLabel"
            billboard.Size = UDim2.fromOffset(160, 48)
            billboard.StudsOffsetWorldSpace = Vector3.new(0, 2.4, 0)
            billboard.AlwaysOnTop = true

            local label = Instance.new("TextLabel")
            label.Name = "MaskText"
            label.Size = UDim2.new(1, 0, 0, 24)
            label.BackgroundTransparency = 1
            label.Font = Enum.Font.GothamBold
            label.TextColor3 = Color3.new(1, 1, 1)
            label.TextStrokeColor3 = Color3.new(0, 0, 0)
            label.TextStrokeTransparency = 0.15
            label.TextSize = 16
            label.Parent = billboard

            local abilityLabel = label:Clone()
            abilityLabel.Name = "AbilityText"
            abilityLabel.TextColor3 = Color3.fromRGB(255, 222, 90)
            abilityLabel.Parent = billboard

            billboard.Parent = character
            killerLabels[character] = billboard
        end

        billboard.Adornee = head
        billboard.Enabled = HighlightService.GetMasterEnabled() and styles.Killer.Enabled
        local maskLabel = billboard.MaskText
        local abilityLabel = billboard.AbilityText
        maskLabel.Visible = text and true or false
        abilityLabel.Visible = ability and true or false
        maskLabel.Text = text or ""
        abilityLabel.Text = ability or ""
        maskLabel.Position = UDim2.fromOffset(0, ability and 24 or 12)
        abilityLabel.Position = UDim2.fromOffset(0, text and 0 or 12)
        abilityLabel.TextColor3 = ability == "ABILITY END"
            and Color3.fromRGB(255, 145, 80) or Color3.fromRGB(255, 222, 90)
    end

    local function removePlayerHighlight(character)
        local h = character and ownedByModel[character]
        local kind = h and highlights[h]
        if kind == "Survivors" or kind == "Killer" then
            removeHighlight(character)
        end
    end

    local function clearSurvivorHighlight(session)
        local h = session.SurvivorHighlight
        session.SurvivorHighlight = nil
        if h and highlights[h] == "Survivors" and ownedByModel[session.Character] == h then
            removeHighlight(session.Character)
        end
    end

    local function getPlayerKind(player, session)
        local team = player.Team
        local name = team and team.Name:lower()
        if name == "spectator" or name == "spectators" then return nil end
        local kind = name and Config.Teams[name]
        -- A transient missing/unknown team must not erase an existing survivor.
        return kind or (session.LastKind == "Survivors" and "Survivors" or nil)
    end

    local function clearCharacter(session)
        clearSurvivorHighlight(session)
        session.LastKind = nil
        if session.CharacterConnections then
            for _, connection in session.CharacterConnections do
                connection:Disconnect()
            end
        end
        session.CharacterConnections = {}
        if session.Character then
            removePlayerHighlight(session.Character)
            removeMaskLabel(session.Character)
            session.Character = nil
        end
    end

    local function syncForeignPlayerHighlights(character)
        for _, obj in character:GetDescendants() do
            if obj:IsA("Highlight") and not isOurHighlight(obj) then
                HighlightService.SyncForeignHighlight(obj)
            end
        end
    end

    local function watchCharacter(player, session, character)
        clearCharacter(session)
        session.Character = character
        if not character then return end

        table.insert(session.CharacterConnections, character.DescendantAdded:Connect(function(obj)
            if not obj:IsA("Highlight") then return end

            -- Our Highlight is registered immediately after its Parent is assigned.
            task.defer(function()
                if session.Character ~= character or not obj:IsDescendantOf(character) then return end
                if getPlayerKind(player, session) and not isOurHighlight(obj) then
                    HighlightService.SyncForeignHighlight(obj)
                    -- Restore our own overlay after the foreign one is removed.
                    local h = ownedByModel[character]
                    local kind = h and highlights[h]
                    if h and h.Parent == character and kind then applyStyle(h, kind) end
                end
            end)
        end))

        for _, attribute in { "mask", "Mask", "Frenzy", "FrenzyEnding" } do
            table.insert(session.CharacterConnections,
                character:GetAttributeChangedSignal(attribute):Connect(function()
                    updateMaskLabel(player, session)
                end))
        end

        table.insert(session.CharacterConnections, character.ChildAdded:Connect(function(obj)
            if obj.Name == "Head" then updateMaskLabel(player, session) end
        end))

        table.insert(session.CharacterConnections, character.ChildRemoved:Connect(function(obj)
            if obj.Name == "Head" then removeMaskLabel(character) end
        end))
    end

    local function updatePlayer(player, session)
        local character = player.Character
        if character == session.RemovingCharacter then character = nil end
        if session.Character ~= character then
            watchCharacter(player, session, character)
        end
        if not character then return end
        local kind = getPlayerKind(player, session)
        session.LastKind = kind

        if player == localPlayer or not kind then
            clearSurvivorHighlight(session)
            removePlayerHighlight(character)
            removeMaskLabel(character)
            return
        end

        syncForeignPlayerHighlights(character)
        local h = highlight(character, kind)
        session.SurvivorHighlight = kind == "Survivors" and h or nil
        updateMaskLabel(player, session)
    end

    local function watchPlayer(player)
        if player == localPlayer or playerSessions[player] then return end
        local session = { Connections = {}, CharacterConnections = {} }
        playerSessions[player] = session

        table.insert(session.Connections, player:GetPropertyChangedSignal("Team"):Connect(function()
            updatePlayer(player, session)
        end))

        table.insert(session.Connections, player.CharacterAdded:Connect(function()
            session.RemovingCharacter = nil
            updatePlayer(player, session)
        end))

        table.insert(session.Connections, player.CharacterRemoving:Connect(function(character)
            session.RemovingCharacter = character
            if session.Character == character then
                clearCharacter(session)
            else
                removePlayerHighlight(character)
                removeMaskLabel(character)
            end
        end))

        updatePlayer(player, session)
    end

    local function unwatchPlayer(player)
        local session = playerSessions[player]
        if not session then return end
        for _, connection in session.Connections do
            connection:Disconnect()
        end
        clearCharacter(session)
        playerSessions[player] = nil
    end

    Players.PlayerAdded:Connect(watchPlayer)
    Players.PlayerRemoving:Connect(unwatchPlayer)
    for _, player in Players:GetPlayers() do
        watchPlayer(player)
    end

    -- Cured copies are direct children of Workspace.Map, named after a player.
    local refreshCuredCopies
    do
        local maps, candidates = {}, {}
        local queued = false

        local function ownerFor(model)
            local name = model.Name:lower()
            local displayMatch
            local ambiguous = false
            for _, player in Players:GetPlayers() do
                if player.Name:lower() == name then return player end
                if player.DisplayName:lower() == name then
                    if displayMatch then ambiguous = true end
                    displayMatch = player
                end
            end
            if not ambiguous then return displayMatch end
        end

        local function isActiveCharacter(model, owner)
            if owner.Character ~= model and not Players:GetPlayerFromCharacter(model) then
                return false
            end
            local linked = Players:GetPlayerFromCharacter(model) or owner
            local team = linked.Team
            local name = team and team.Name:lower()
            return name ~= "spectator" and name ~= "spectators"
        end

        local function clearCopy(model, record)
            if record.Added then
                record.Added:Disconnect()
                record.Added = nil
            end
            local h = record.Highlight
            record.Highlight = nil
            if h and ownedByModel[model] == h and highlights[h] == "SCP" then
                local mapSession = sessions[record.Map]
                if not (mapSession and mapSession.Found[model] == "SCP"
                    and model.Parent == record.Map) then
                    removeHighlight(model)
                end
            end
        end

        local function refresh()
            queued = false
            for model, record in candidates do
                local owner = ownerFor(model)
                if maps[record.Map] and model.Parent == record.Map
                    and record.Map.Parent == Workspace
                    and model:GetAttribute("Cured") == 3
                    and owner and not isActiveCharacter(model, owner) then

                    if not record.Highlight or record.Highlight.Parent ~= model
                        or ownedByModel[model] ~= record.Highlight then
                        syncForeignPlayerHighlights(model)
                    end
                    record.Highlight = highlight(model, "SCP")

                    if not record.Added then
                        record.Added = model.DescendantAdded:Connect(function(obj)
                            if not obj:IsA("Highlight") then return end
                            task.defer(function()
                                if candidates[model] == record and record.Highlight
                                    and obj:IsDescendantOf(model) and not isOurHighlight(obj) then
                                    HighlightService.SyncForeignHighlight(obj)
                                    local h = ownedByModel[model]
                                    if h and h.Parent == model and highlights[h] == "SCP" then
                                        applyStyle(h, "SCP")
                                    end
                                end
                            end)
                        end)
                    end
                else
                    clearCopy(model, record)
                end
            end
        end

        refreshCuredCopies = refresh

        local function scheduleRefresh()
            if queued then return end
            queued = true
            task.defer(refresh)
        end

        local function watchModel(map, state, model)
            if not model:IsA("Model") or state.Models[model] then return end
            local record = { Map = map }
            state.Models[model] = record
            local function update()
                if maps[map] ~= state or state.Models[model] ~= record then return end
                if model:GetAttribute("Cured") == 3 then
                    candidates[model] = record
                    scheduleRefresh()
                else
                    candidates[model] = nil
                    clearCopy(model, record)
                end
            end
            record.Attribute = model:GetAttributeChangedSignal("Cured"):Connect(update)
            record.Name = model:GetPropertyChangedSignal("Name"):Connect(scheduleRefresh)
            update()
        end

        local function unwatchModel(state, model)
            local record = state.Models[model]
            if not record then return end
            state.Models[model] = nil
            candidates[model] = nil
            record.Attribute:Disconnect()
            record.Name:Disconnect()
            clearCopy(model, record)
        end

        local function watchCuredMap(map)
            if map.Name ~= Config.MapName or maps[map] then return end
            local state = { Models = {} }
            maps[map] = state
            state.Added = map.ChildAdded:Connect(function(obj)
                watchModel(map, state, obj)
            end)
            state.Removing = map.ChildRemoved:Connect(function(obj)
                unwatchModel(state, obj)
            end)
            for _, obj in map:GetChildren() do watchModel(map, state, obj) end
        end

        local function unwatchCuredMap(map)
            local state = maps[map]
            if not state then return end
            maps[map] = nil
            state.Added:Disconnect()
            state.Removing:Disconnect()
            for model in state.Models do unwatchModel(state, model) end
        end

        local playerConnections = {}
        local function watchTransition(player)
            if playerConnections[player] then return end
            playerConnections[player] = {
                player:GetPropertyChangedSignal("Character"):Connect(scheduleRefresh),
                player:GetPropertyChangedSignal("Team"):Connect(scheduleRefresh),
                player:GetPropertyChangedSignal("DisplayName"):Connect(scheduleRefresh),
            }
        end
        Players.PlayerAdded:Connect(watchTransition)
        Players.PlayerRemoving:Connect(function(player)
            for _, connection in playerConnections[player] or {} do connection:Disconnect() end
            playerConnections[player] = nil
            scheduleRefresh()
        end)
        for _, player in Players:GetPlayers() do watchTransition(player) end

        Workspace.ChildAdded:Connect(watchCuredMap)
        Workspace.ChildRemoved:Connect(unwatchCuredMap)
        for _, map in Workspace:GetChildren() do watchCuredMap(map) end
    end


    -- Reassert our registered Highlight immediately before rendering. User UI
    -- toggles remain authoritative; Cured is never used to style a live survivor.
    local survivorGuardName = "MapHighlightsSurvivorGuard"
    local curedCheckTime = 0
    RunService:BindToRenderStep(survivorGuardName, Enum.RenderPriority.Last.Value + 1, function(dt)
        for player, session in playerSessions do
            local character = session.Character
            if character and character.Parent and player.Character == character
                and character ~= session.RemovingCharacter then

                local kind = getPlayerKind(player, session)
                if kind == "Survivors" or kind == "Killer" then
                    local h = ownedByModel[character]
                    if not h or h.Parent ~= character or not isOurHighlight(h) then
                        syncForeignPlayerHighlights(character)
                    end
                    h = highlight(character, kind)
                    session.SurvivorHighlight = kind == "Survivors" and h or nil
                else
                    removePlayerHighlight(character)
                    session.SurvivorHighlight = nil
                end
            end
        end

        -- Only known Cured candidates are retried, not the entire map.
        curedCheckTime += dt
        if curedCheckTime >= 0.2 then
            curedCheckTime = 0
            if refreshCuredCopies then refreshCuredCopies() end
        end
    end)


    return {
        StopGuard = function()
            RunService:UnbindFromRenderStep(survivorGuardName)
        end,
    }
end
