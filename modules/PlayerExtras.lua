-- Independent player options: name labels and a creator-only dagger playtest.
return function(Config, Store, HighlightService)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local UIS = game:GetService("UserInputService")
    local Workspace = game:GetService("Workspace")
    local localPlayer = Players.LocalPlayer
    local dagger = Config.Dagger

    local labels = {}
    local cones = {}
    local handled = setmetatable({}, { __mode = "k" })
    local attackStartedAt = setmetatable({}, { __mode = "k" })
    local virtualInput
    local clickInFlight = false
    local inputUnavailable = false
    local warnedScope = false
    local stopped = false

    local function isFacingPlayer(root, playerRoot)
        local offset = playerRoot.Position - root.Position
        local direction = Vector3.new(offset.X, 0, offset.Z)
        local look = root.CFrame.LookVector
        local facing = Vector3.new(look.X, 0, look.Z)
        local limit = math.cos(math.rad(Store.DaggerFacingAngle))
        return direction.Magnitude > 0 and facing.Magnitude > 0
            and facing.Unit:Dot(direction.Unit) >= limit
    end

    local function hasClearLine(root, playerRoot)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {
            root.Parent,
            playerRoot.Parent,
        }
        params.RespectCanCollide = true
    
        local direction = playerRoot.Position - root.Position
        return Workspace:Raycast(root.Position, direction, params) == nil
    end
    
    local function kindFor(player)
        local team = player.Team
        return team and Config.Teams[team.Name:lower()]
    end

    local function getRoot(character)
        if not character or not character.Parent then return nil end
        local root = character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
        if root and root:IsA("BasePart") then return root end
    end

    local function isAlive(character)
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        return humanoid and humanoid.Health > 0
    end

    local function removeName(player)
        local billboard = labels[player]
        labels[player] = nil
        if billboard then billboard:Destroy() end
    end

    local function updateName(player, character, kind, namesEnabled)
        local head = character and character:FindFirstChild("Head")
        if not namesEnabled or not kind or not isAlive(character)
            or not head or not head:IsA("BasePart") then
            removeName(player)
            return
        end
        local billboard = labels[player]
        if billboard and (billboard.Parent ~= character or billboard.Adornee ~= head) then
            removeName(player)
            billboard = nil
        end
        if not billboard then
            billboard = Instance.new("BillboardGui")
            billboard.Name = "VDPlayerName"
            billboard.Adornee = head
            billboard.Size = UDim2.fromOffset(190, 24)
            billboard.StudsOffsetWorldSpace = Vector3.new(0, kind == "Killer" and 3.7 or 2.4, 0)
            billboard.AlwaysOnTop = true
            local label = Instance.new("TextLabel")
            label.Name = "Username"
            label.Size = UDim2.fromScale(1, 1)
            label.BackgroundTransparency = 1
            label.TextColor3 = Color3.new(1, 1, 1)
            label.TextStrokeTransparency = 0.15
            label.Font = Enum.Font.GothamBold
            label.TextSize = 15
            label.Text = player.Name
            label.Parent = billboard
            billboard.Parent = character
            labels[player] = billboard
        else
            billboard.StudsOffsetWorldSpace = Vector3.new(0, kind == "Killer" and 3.7 or 2.4, 0)
        end
    end

    -- Studio/creator debug overlay. Draw the exact horizontal sector as a
    -- set of small non-interactive lines; nothing affects collision or gameplay.
    local function removeCone(player)
        local cone = cones[player]
        cones[player] = nil
        if cone then cone.Folder:Destroy() end
    end

    local function clearCones()
        for player in cones do removeCone(player) end
    end

    local function updateCone(player, character, kind)
        local show = Store.DaggerConeEnabled
            and HighlightService.GetMasterEnabled()
        local root = show and kind == "Killer" and isAlive(character) and getRoot(character)
        local distance = Store.DaggerDistance
        if not root or distance <= 0 then
            removeCone(player)
            return
        end
        local look = root.CFrame.LookVector
        local flat = Vector3.new(look.X, 0, look.Z)
        if flat.Magnitude < 0.0001 then
            removeCone(player)
            return
        end
        flat = flat.Unit

        local cone = cones[player]
        if cone and cone.Character ~= character then removeCone(player) cone = nil end
        if not cone then
            local folder = Instance.new("Folder")
            folder.Name = "DaggerPlaytestCone_" .. tostring(player.UserId)
            folder.Parent = Workspace
            cone = { Folder = folder, Parts = {}, Character = character }
            cones[player] = cone
        end
        local transparency = Store.DaggerConeTransparency
        local angle = Store.DaggerFacingAngle
        local center = root.Position - Vector3.new(0, 1.5, 0)
        local count = 0
        local function point(degrees)
            local rotated = CFrame.Angles(0, math.rad(degrees), 0):VectorToWorldSpace(flat)
            return center + rotated * distance
        end
        local function line(a, b)
            local length = (b - a).Magnitude
            if length < 0.001 then return end
            count += 1
            local part = cone.Parts[count]
            if not part then
                part = Instance.new("Part")
                part.Name = "SectorLine"
                part.Anchored = true
                part.CanCollide = false
                part.CanTouch = false
                part.CanQuery = false
                part.CastShadow = false
                part.Material = Enum.Material.Neon
                part.Color = Color3.fromRGB(255, 194, 75)
                part.Parent = cone.Folder
                cone.Parts[count] = part
            end
            part.Size = Vector3.new(0.08, 0.08, length)
            part.CFrame = CFrame.lookAt((a + b) * 0.5, b)
            part.Transparency = transparency
        end

        line(center, point(0))
        if angle > 0 then
            if angle < 180 then
                line(center, point(-angle))
                line(center, point(angle))
            end
            local segments = math.clamp(math.ceil(angle / 7.5), 4, 24)
            for i = 0, segments - 1 do
                local a = -angle + 2 * angle * i / segments
                local b = -angle + 2 * angle * (i + 1) / segments
                line(point(a), point(b))
            end
        end
        for i = #cone.Parts, count + 1, -1 do
            cone.Parts[i]:Destroy()
            cone.Parts[i] = nil
        end
    end

    local function clickOnce()
        if clickInFlight or inputUnavailable or stopped
            or UIS:GetFocusedTextBox()
            or UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
            return false
        end
        if not virtualInput then
            local ok, result = pcall(function()
                local input = UIS:CreateVirtualInput()
                input.ScreenInsets = Enum.ScreenInsets.None
                return input
            end)
            if not ok then
                inputUnavailable = true
                warn("[VD Visible] Dagger playtest input unavailable:", result)
                return false
            end
            virtualInput = result
        end
        clickInFlight = true
        task.spawn(function()
            local position = UIS:GetMouseLocation()
            local button = Enum.UserInputType.MouseButton2
            local pressed, pressError = pcall(function()
                virtualInput:SendMouseButton(position, button, true, 0)
            end)
            if pressed then
                task.wait(dagger.ClickDuration)
                local released, err = pcall(function()
                    virtualInput:SendMouseButton(position, button, false, 0)
                end)
                if not released then
                    warn("[VD Visible] Dagger playtest release failed:", err)
                    pcall(function() virtualInput:Destroy() end)
                    virtualInput = nil
                end
            else
                warn("[VD Visible] Dagger playtest press failed:", pressError)
            end
            clickInFlight = false
        end)
        return true
    end

    local elapsed = 0
    local connection = RunService.Heartbeat:Connect(function(dt)
        elapsed += dt
        if elapsed < dagger.PollInterval then return end
        elapsed = 0

        local namesEnabled = Store.PlayerNamesEnabled and HighlightService.GetMasterEnabled()
        local daggerEnabled = Store.DaggerEnabled
        if Store.DaggerEnabled and not warnedScope then
            warnedScope = true
            warn("[VD Visible] Dagger input is available only in Studio or the owner's own playtest.")
        end
        local myCharacter = localPlayer.Character
        local myRoot = daggerEnabled and isAlive(myCharacter) and getRoot(myCharacter)
        local equipped = myRoot and myCharacter:FindFirstChild(dagger.ItemName, true)

        for _, player in Players:GetPlayers() do
            if player == localPlayer then continue end
            local character = player.Character
            local kind = kindFor(player)
            updateName(player, character, kind, namesEnabled)
            updateCone(player, character, kind)
            if character then
                local active = kind == "Killer"
                    and character:GetAttribute(dagger.Attribute) == dagger.ActiveValue
                local now = os.clock()
                attackStartedAt[character] = active
                    and (attackStartedAt[character] or now) or nil
                local age = now - (attackStartedAt[character] or now)
                local inWindow = active
                    and age >= dagger.WindupDuration
                    and age < dagger.WindupDuration + dagger.AttackWindow
                if not active then
                    handled[character] = nil
                elseif inWindow and equipped and not handled[character] and isAlive(character) then
                    local root = getRoot(character)
                    if root then
                        local distance = (myRoot.Position - root.Position).Magnitude
                        local isFacing = isFacingPlayer(root, myRoot)
                        if distance <= Store.DaggerDistance and isFacing and hasClearLine(root, myRoot) then
                            if clickOnce() then handled[character] = true end
                        end
                    end
                end
            end
        end
    end)

    local leaving = Players.PlayerRemoving:Connect(function(player)
        removeName(player)
        removeCone(player)
    end)
    local function stop()
        if stopped then return end
        stopped = true
        connection:Disconnect()
        leaving:Disconnect()
        for player in labels do removeName(player) end
        clearCones()
    end
    return { Stop = stop }
end
