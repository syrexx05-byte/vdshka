local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local Config = {
    MapName = "Map",
    FillTransparency = 0.85,
    OutlineTransparency = 0,
    LinkColors = true,

    Names = {
        hook = "Hook",
        gift = "Gift",
        generator = "Generator",
        newpallet = "Pallet",
        ["new pallet"] = "Pallet",
        window = "Window",
        beartrap = "BearTrap",
    },

    Contains = {
        scp = "SCP",
    },

    WorkspaceObjects = {
        wave = "Wave",
    },

    Teams = {
        survivors = "Survivors",
        killer = "Killer",
        ["tag survivors"] = "Survivors",
        ["tag killers"] = "Killer",
    },

    Colors = {
        Hook = Color3.fromRGB(255, 77, 77),
        Generator = Color3.fromRGB(0, 226, 255),
        GeneratorHot = Color3.fromRGB(255, 0, 0),
        Pallet = Color3.fromRGB(255, 207, 0),
        Window = Color3.fromRGB(255, 161, 0),
        Barrier = Color3.fromRGB(255, 0, 0),
        SCP = Color3.fromRGB(180, 0, 255),
        BearTrap = Color3.fromRGB(255, 58, 0),
        Gift = Color3.fromRGB(88, 255, 108),
        Survivors = Color3.fromRGB(70, 205, 255),
        Killer = Color3.fromRGB(255, 60, 80),
        Wave = Color3.fromRGB(0, 103, 155),
    },

    Attributes = {
        Progress = "RepairProgress",
        Broken = "PalletState",
    },

    Masks = {
        richter = "rat",
        richard = "chicken",
        alex = "duck",
        rabbit = "rabbit",
        cobra = "cobra",
        brandon = "panther",
        tony = "tiger",
        panther = "panther",
        tiger = "tiger",
    },

    HookHitBox = "HitBox",

    Window = {
        Trigger = "VaultTrigger",
        Bottom = "Bottom",
        Barrier = "Barrier",
    },
}

local sessions = {}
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
    if kind == "Generator" then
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

local function refreshCategory(kind)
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
        if obj:IsA("Highlight") then return end

        collect(obj, found)

        if found[obj] then
            process(obj, found[obj], session)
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
        local connection = session.Watched[obj]
        if connection then
            connection:Disconnect()
            session.Watched[obj] = nil
        end
        found[obj] = nil
        if obj:IsA("Highlight") then
            local kind = highlights[obj]
            if kind ~= "Survivors" and kind ~= "Killer" then highlights[obj] = nil end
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

    for _, obj in map:GetDescendants() do
        if obj:IsA("Highlight") and isOurHighlight(obj) then
            local kind = highlights[obj]
            if kind ~= "Survivors" and kind ~= "Killer" then
                highlights[obj] = nil
                obj:Destroy()
            end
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
    billboard.Enabled = styles.Killer.Enabled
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

local function removeForeignPlayerHighlights(character)
    for _, obj in character:GetDescendants() do
        if obj:IsA("Highlight") and not isOurHighlight(obj) then
            obj:Destroy()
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
                obj:Destroy()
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

    removeForeignPlayerHighlights(character)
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
                    removeForeignPlayerHighlights(model)
                end
                record.Highlight = highlight(model, "SCP")

                if not record.Added then
                    record.Added = model.DescendantAdded:Connect(function(obj)
                        if not obj:IsA("Highlight") then return end
                        task.defer(function()
                            if candidates[model] == record and record.Highlight
                                and obj:IsDescendantOf(model) and not isOurHighlight(obj) then
                                obj:Destroy()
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

-- Settings UI
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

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
                    removeForeignPlayerHighlights(character)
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
    Size = UDim2.fromOffset(640, 410),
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

local presetNames = { "Me", "Survivor", "Killer", "Tag" }
local activePreset = "Me"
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
        Size = UDim2.new(0.25, -5, 1, 0),
        LayoutOrder = i,
        BackgroundColor3 = name == activePreset and theme.Accent or theme.Card,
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
local linkColors = Config.LinkColors
local queueConfigSave = function() end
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

local function refreshHotButton()
    hotButton.Visible = selectedKind == "Generator"
    if not hotButton.Visible then return end
    local hot = styles.Generator.HotColor
    hotButton.BackgroundColor3 = hot
    local luma = hot.R * 0.299 + hot.G * 0.587 + hot.B * 0.114
    hotButton.TextColor3 = luma > 0.55 and theme.Input or theme.Text
end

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
    linkButton.Text = linkColors and "LINK: ON" or "LINK: OFF"
    linkButton.BackgroundColor3 = linkColors and theme.On or theme.Header
end

linkButton.Activated:Connect(function()
    -- Enabling the link does not overwrite the current colors.
    linkColors = not linkColors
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
    if linkColors then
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
        local height = math.clamp(startHeight + position.Y - startY, 370, math.max(370, maxHeight))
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

local refreshFill = makeSection("Fill", 111)
local refreshOutline = makeSection("Outline", 222)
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
        if selectedKind == kind and lastClickPreset == activePreset and now - lastClick <= 0.35 then
            lastClick = -math.huge
            toggleCategory(kind)
        else
            lastClick = now
            lastClickPreset = activePreset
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

local picker = make("Frame", panel, {
    Position = UDim2.fromOffset(176, 111),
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

    if apply and pickerPrefix and selectedKind then
        changeStyle(pickerPrefix .. "Color", color)
        refreshFill()
        refreshOutline()
        refreshHotButton()
    end
end

closePicker = function()
    picker.Visible = false
    pickerPrefix = nil
    drag = nil
end

openPicker = function(prefix)
    if not selectedKind then return end
    pickerPrefix = prefix
    local color = styles[selectedKind][prefix .. "Color"]
    hueValue, saturationValue, brightnessValue = color:ToHSV()
    pickerTitle.Text = selectedKind .. " / " .. prefix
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

-- Config export/import: standard Roblox LocalScripts cannot access PC files.
-- Copy the exported JSON to a .json file and paste it back to load.
local HttpService = game:GetService("HttpService")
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

local function encodeColor(color)
    return {
        math.round(color.R * 255),
        math.round(color.G * 255),
        math.round(color.B * 255),
    }
end

local function decodeColor(data)
    if type(data) ~= "table" then return nil end
    for i = 1, 3 do
        if type(data[i]) ~= "number" or data[i] ~= data[i] or data[i] < 0 or data[i] > 255 then
            return nil
        end
    end
    return Color3.fromRGB(data[1], data[2], data[3])
end

local function validTransparency(number)
    return type(number) == "number" and number == number and number >= 0 and number <= 1
end

local function encodeStyle(style)
    return {
        Enabled = style.Enabled,
        FillColor = encodeColor(style.FillColor),
        OutlineColor = encodeColor(style.OutlineColor),
        FillTransparency = style.FillTransparency,
        OutlineTransparency = style.OutlineTransparency,
        HotColor = style.HotColor and encodeColor(style.HotColor) or nil,
    }
end

local function snapshotConfig()
    local data = { Version = 1, Categories = {}, LinkColors = linkColors }
    for kind, style in styles do
        data.Categories[kind] = encodeStyle(style)
    end
    return data
end

local function serializeConfig()
    return HttpService:JSONEncode(snapshotConfig())
end

local function exportConfig()
    jsonBox.Text = serializeConfig()
    configStatus.Text = "Exported " .. activePreset .. " · Ctrl+A, Ctrl+C"
end

-- Validate recognized categories before making any live changes.
local function validateConfig(data)
    if type(data) ~= "table" or data.Version ~= 1 or type(data.Categories) ~= "table" then
        return nil, "Invalid config."
    end
    if data.LinkColors ~= nil and type(data.LinkColors) ~= "boolean" then
        return nil, "Invalid LinkColors setting."
    end

    local staged = {}
    local count = 0
    for savedKind, raw in data.Categories do
        local kind = savedKind == "Survivor" and "Survivors" or savedKind
        if styles[kind] then
            if type(raw) ~= "table" then return nil, "Invalid category: " .. kind end
            local fillColor = decodeColor(raw.FillColor)
            local outlineColor = decodeColor(raw.OutlineColor)
            if not fillColor or not outlineColor or type(raw.Enabled) ~= "boolean"
                or not validTransparency(raw.FillTransparency)
                or not validTransparency(raw.OutlineTransparency) then
                return nil, "Invalid category: " .. kind
            end
            local hotColor
            if kind == "Generator" then
                hotColor = Config.Colors.GeneratorHot
                if raw.HotColor ~= nil then
                    hotColor = decodeColor(raw.HotColor)
                    if not hotColor then return nil, "Invalid Generator Hot Color." end
                end
            end
            staged[kind] = {
                HotColor = hotColor,
                Enabled = raw.Enabled,
                FillColor = fillColor,
                OutlineColor = outlineColor,
                FillTransparency = raw.FillTransparency,
                OutlineTransparency = raw.OutlineTransparency,
            }
            count += 1
        end
    end
    if count == 0 then return nil, "No recognized categories." end
    return staged, nil, count
end

local function applyConfig(data)
    local staged, err, count = validateConfig(data)
    if not staged then return false, err end
    for kind, style in staged do
        styles[kind] = style
        refreshCategory(kind)
    end
    if data.LinkColors ~= nil then
        linkColors = data.LinkColors
        refreshLinkButton()
    end
    if selectedKind then selectCategory(selectedKind) end
    return true, "Loaded " .. count .. " categories."
end

local function importConfig()
    local ok, data = pcall(function()
        return HttpService:JSONDecode(jsonBox.Text)
    end)
    if not ok then configStatus.Text = "Invalid config." return end
    local success, message = applyConfig(data)
    configStatus.Text = message
    if success then queueConfigSave() end
    return success
end

-- Four independent profiles. The old Version 1 config is migrated into Me.
local defaultSnapshot = snapshotConfig()
local presetData = {}
for _, name in presetNames do presetData[name] = snapshotConfig() end

local function normalizePreset(data)
    local staged = validateConfig(data)
    if not staged then return nil end
    local merged = { Version = 1, Categories = table.clone(defaultSnapshot.Categories),
        LinkColors = defaultSnapshot.LinkColors }
    if data.LinkColors ~= nil then merged.LinkColors = data.LinkColors end
    for kind, style in staged do merged.Categories[kind] = encodeStyle(style) end
    return merged
end

local function refreshPresetButtons()
    for name, button in presetButtons do
        button.BackgroundColor3 = name == activePreset and theme.Accent or theme.Card
    end
    configTitle.Text = "CONFIG / JSON · " .. activePreset
end

-- Optional local persistence: manual JSON export/import is still supported.
local configFile = "vd-visible-config.json"
local canSave = type(writefile) == "function"
local canLoad = type(readfile) == "function"
local saveDirty = false
local saveScheduled = false
local persistenceClosed = false
local loadingSavedConfig = false

local function flushConfigSave()
    if not canSave or not saveDirty then return end
    local ok, err = pcall(function()
        presetData[activePreset] = snapshotConfig()
        writefile(configFile, HttpService:JSONEncode({
            Version = 2,
            ActivePreset = activePreset,
            Presets = presetData,
        }))
    end)
    if ok then saveDirty = false
    else warn("[MapHighlights] Config save failed:", err) end
end

queueConfigSave = function()
    if not canSave or loadingSavedConfig or persistenceClosed then return end
    saveDirty = true
    if saveScheduled then return end
    saveScheduled = true
    task.delay(0.4, function()
        saveScheduled = false
        if not persistenceClosed then flushConfigSave() end
    end)
end

switchPreset = function(name)
    if name == activePreset or not presetData[name] then return end
    -- Commit focused edits to the old profile before changing it.
    local focused = UIS:GetFocusedTextBox()
    if focused and focused:IsDescendantOf(panel) then focused:ReleaseFocus() end
    if closePicker then closePicker() end
    drag = nil
    presetData[activePreset] = snapshotConfig()
    local ok = applyConfig(presetData[name])
    if not ok then return end
    activePreset = name
    refreshPresetButtons()
    if configPanel.Visible then exportConfig() end
    queueConfigSave()
end

if canLoad then
    local ok, raw = pcall(readfile, configFile)
    if ok and type(raw) == "string" and #raw > 0 then
        loadingSavedConfig = true
        local decoded, saved = pcall(function() return HttpService:JSONDecode(raw) end)
        if decoded and type(saved) == "table" then
            if saved.Version == 2 and type(saved.Presets) == "table" then
                for _, name in presetNames do
                    local normalized = normalizePreset(saved.Presets[name])
                    if normalized then presetData[name] = normalized end
                end
                if type(saved.ActivePreset) == "string" and presetData[saved.ActivePreset] then
                    activePreset = saved.ActivePreset
                end
                applyConfig(presetData[activePreset])
            elseif saved.Version == 1 then
                local normalized = normalizePreset(saved)
                if normalized then
                    presetData.Me = normalized
                    applyConfig(normalized)
                end
            end
        end
        loadingSavedConfig = false
    end
end
refreshPresetButtons()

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
    persistenceClosed = true
    flushConfigSave()
    RunService:UnbindFromRenderStep(survivorGuardName)
    RunService:UnbindFromRenderStep(bindingName)
    if cursorOverride ~= nil then
        UIS.MouseBehavior = Enum.MouseBehavior.Default
        UIS.MouseIconEnabled = true
    end
end)
