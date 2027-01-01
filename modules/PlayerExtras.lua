-- Independent player options: name labels and a creator-only dagger playtest.
return function(Config, Store, HighlightService)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local UIS = game:GetService("UserInputService")
    local localPlayer = Players.LocalPlayer
    local dagger = Config.Dagger

    local labels = {}
    local handled = setmetatable({}, { __mode = "k" })
    local virtualInput
    local clickInFlight = false
    local inputUnavailable = false
    local warnedScope = false
    local stopped = false

    local offset = myRoot.Position - root.Position
    local direction = Vector3.new(offset.X, 0, offset.Z)
    local look = root.CFrame.LookVector
    local facing = Vector3.new(look.X, 0, look.Z)
    
    local isFacing = direction.Magnitude > 0
        and facing.Magnitude > 0
        and facing.Unit:Dot(direction.Unit)
            >= math.cos(math.rad(dagger.FacingAngle))
    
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
            if character then
            local value = character:GetAttribute(dagger.Attribute)
            local active = kind == "Killer"
                and value == dagger.ActiveValue

                print("[Dagger] Player:", player.Name, "Team:", kind)
                print("[Dagger] Attribute:", value, "Active:", active)
            
                if not active then
                    handled[character] = nil
                    print("[Dagger] Not active")
                elseif not equipped then
                    print("[Dagger] Dagger not equipped")
                elseif handled[character] then
                    print("[Dagger] Already handled")
                elseif not isAlive(character) then
                    print("[Dagger] Killer not alive")
                else
                    local root = getRoot(character)
                    if not root then
                        print("[Dagger] Root not found")
                    else
                        local distance = (myRoot.Position - root.Position).Magnitude
                        print("[Dagger] Distance:", distance, "Max:", dagger.Distance)
                        print("[Dagger] Facing:", isFacing)
                        if distance <= dagger.Distance and isFacing then
                            print("[Dagger] Attempting click")
                            if clickOnce() then
                                handled[character] = true
                                print("[Dagger] Click requested")
                            else
                                print("[Dagger] Click rejected")
                            end
                        else
                            print("[Dagger] Too far")
                        end
                    end
                end
            else
                print("[Dagger] Character not found")
            end
        end
    end)

    local leaving = Players.PlayerRemoving:Connect(removeName)
    local function stop()
        if stopped then return end
        stopped = true
        connection:Disconnect()
        leaving:Disconnect()
        for player in labels do removeName(player) end
    end
    return { Stop = stop }
end
