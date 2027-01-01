-- Distance display for developer playtests, independent of game actions and name labels.
return function(Config, Store, HighlightService)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local localPlayer = Players.LocalPlayer
    local labels = {}
    local stopped = false
    local canDisplay = RunService:IsStudio() or (
        game.CreatorType == Enum.CreatorType.User and game.CreatorId == localPlayer.UserId
    )
    if not canDisplay and game.CreatorType == Enum.CreatorType.Group then
        task.spawn(function()
            local ok, info = pcall(function()
                return game:GetService("GroupService"):GetGroupInfoAsync(game.CreatorId)
            end)
            if not stopped and ok and type(info) == "table" and type(info.Owner) == "table" then
                canDisplay = info.Owner.Id == localPlayer.UserId
            end
        end)
    end

    local function getRoot(character)
        if not character or not character.Parent then return nil end
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        if not humanoid or humanoid.Health <= 0 then return nil end
        local root = character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
        if root and root:IsA("BasePart") then return root end
    end

    local function remove(player)
        local billboard = labels[player]
        labels[player] = nil
        if billboard then billboard:Destroy() end
    end

    local function clear()
        for player in labels do remove(player) end
    end

    local function update(player, myRoot)
        local character = player.Character
        local kind = player.Team and Config.Teams[player.Team.Name:lower()]
        local root = getRoot(character)
        local head = character and character:FindFirstChild("Head")
        if not kind or not root or not head or not head:IsA("BasePart") then
            remove(player)
            return
        end

        local billboard = labels[player]
        if billboard and (billboard.Parent ~= character or billboard.Adornee ~= head) then
            remove(player)
            billboard = nil
        end
        if not billboard then
            billboard = Instance.new("BillboardGui")
            billboard.Name = "VDPlayerDistance"
            billboard.Adornee = head
            billboard.Size = UDim2.fromOffset(120, 24)
            billboard.AlwaysOnTop = true
            local text = Instance.new("TextLabel")
            text.Name = "DistanceText"
            text.Size = UDim2.fromScale(1, 1)
            text.BackgroundTransparency = 1
            text.TextColor3 = Color3.fromRGB(218, 231, 255)
            text.TextStrokeTransparency = 0.15
            text.Font = Enum.Font.GothamBold
            text.TextSize = 14
            text.Parent = billboard
            billboard.Parent = character
            labels[player] = billboard
        end
        -- Keep the distance above the username and/or Killer mask labels.
        local height = kind == "Killer" and 3.7 or 2.4
        if Store.PlayerNamesEnabled then height += 0.75 end
        billboard.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
        billboard.DistanceText.Text = string.format("%.1f studs", (myRoot.Position - root.Position).Magnitude)
    end

    local elapsed = 0
    local heartbeat = RunService.Heartbeat:Connect(function(dt)
        elapsed += dt
        if elapsed < 0.1 then return end
        elapsed = 0
        local myRoot = canDisplay and Store.PlayerDistanceEnabled
            and HighlightService.GetMasterEnabled() and getRoot(localPlayer.Character)
        if not myRoot then
            if next(labels) then clear() end
            return
        end
        for _, player in Players:GetPlayers() do
            if player ~= localPlayer then update(player, myRoot) end
        end
    end)
    local leaving = Players.PlayerRemoving:Connect(remove)

    return {
        Stop = function()
            if stopped then return end
            stopped = true
            heartbeat:Disconnect()
            leaving:Disconnect()
            clear()
        end,
    }
end
