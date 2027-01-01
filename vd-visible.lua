-- Entry point. Upload the modules folder before replacing this file.
local BASE_URL = "https://raw.githubusercontent.com/syrexx05-byte/vdshka/refs/heads/main/modules/"

local function loadModule(name)
    local url = BASE_URL .. name .. ".lua"
    local source = game:HttpGet(url)
    local chunk, err = loadstring(source)
    if not chunk then error("Failed to compile " .. name .. ": " .. tostring(err), 0) end
    return chunk()
end

-- Resolve every module before starting the application.
local Config = loadModule("Config")
local CreateHighlightService = loadModule("HighlightService")
local CreateMapTracker = loadModule("MapTracker")
local CreatePlayerTracker = loadModule("PlayerTracker")
local ProfileStore = loadModule("ProfileStore")
local CreateColorPicker = loadModule("ColorPicker")
local CreateSettingsUI = loadModule("SettingsUI")

local highlightService = CreateHighlightService(Config)
local profileStore = ProfileStore.new(Config, highlightService)
profileStore:Load()

local mapTracker = CreateMapTracker(Config, highlightService)
local playerTracker = CreatePlayerTracker(Config, highlightService, mapTracker)
CreateSettingsUI(highlightService, profileStore, playerTracker, CreateColorPicker)

