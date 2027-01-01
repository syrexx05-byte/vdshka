-- Entry point. A session lock prevents duplicate modules, listeners and UI.
local Players = game:GetService("Players")
local player = Players.LocalPlayer
while not player do
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    player = Players.LocalPlayer
end
local playerGui = player:WaitForChild("PlayerGui")
local LOCK_ATTRIBUTE = "VDVisibleSessionState"

if playerGui:GetAttribute(LOCK_ATTRIBUTE) or playerGui:FindFirstChild("HighlightSettings") then
    print("[VD Visible] Already running or starting. Duplicate execution skipped.")
    return
end

-- Claim the lock before the first HTTP request can yield.
playerGui:SetAttribute(LOCK_ATTRIBUTE, "Starting")

local BASE_URL = "https://raw.githubusercontent.com/syrexx05-byte/vdshka/refs/heads/main/modules/"
local function loadModule(name)
    local url = BASE_URL .. name .. ".lua"
    local source = game:HttpGet(url)
    local chunk, err = loadstring(source)
    if not chunk then error("Failed to compile " .. name .. ": " .. tostring(err), 0) end
    return chunk()
end

local initialized = false
local success, err = pcall(function()
    local Config = loadModule("Config")
    local CreateHighlightService = loadModule("HighlightService")
    local CreateMapTracker = loadModule("MapTracker")
    local CreatePlayerTracker = loadModule("PlayerTracker")
    local CreatePlayerExtras = loadModule("PlayerExtras")
    local CreatePlayerDistance = loadModule("PlayerDistance")
    local ProfileStore = loadModule("ProfileStore")
    local CreateColorPicker = loadModule("ColorPicker")
    local CreateSettingsUI = loadModule("SettingsUI")

    -- From here onward, modules may register persistent connections.
    initialized = true
    local highlightService = CreateHighlightService(Config)
    local profileStore = ProfileStore.new(Config, highlightService)
    profileStore:Load()

    local mapTracker = CreateMapTracker(Config, highlightService)
    local playerTracker = CreatePlayerTracker(Config, highlightService, mapTracker)
    local playerExtras = CreatePlayerExtras(Config, profileStore, highlightService)
    local playerDistance = CreatePlayerDistance(Config, profileStore, highlightService)
    CreateSettingsUI(highlightService, profileStore, playerTracker, CreateColorPicker, playerExtras, playerDistance)
    playerGui:SetAttribute(LOCK_ATTRIBUTE, "Running")
end)

if not success then
    if not initialized then
        -- Safe to retry: no trackers or UI were created.
        playerGui:SetAttribute(LOCK_ATTRIBUTE, nil)
    else
        -- Partial startup may have registered listeners. Keep the lock so a
        -- retry cannot duplicate them. A fresh Roblox session clears it.
        playerGui:SetAttribute(LOCK_ATTRIBUTE, "Failed")
    end
    warn("[VD Visible] Startup failed: " .. tostring(err))
end
