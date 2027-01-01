-- Validates, migrates, switches and saves local configs. No UI dependencies.
local ProfileStore = {}
ProfileStore.__index = ProfileStore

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

local function validDaggerDistance(value)
    return type(value) == "number" and value == value and value >= 0 and value <= 100
end

local function validFacingAngle(value)
    return type(value) == "number" and value == value and value >= 0 and value <= 180
end

local function encodeStyle(style)
    return {
        Enabled = style.Enabled,
        FillColor = encodeColor(style.FillColor),
        OutlineColor = encodeColor(style.OutlineColor),
        FillTransparency = style.FillTransparency,
        OutlineTransparency = style.OutlineTransparency,
        HotColor = style.HotColor and encodeColor(style.HotColor) or nil,
        HotEnabled = style.HotEnabled,
        ProgressEnabled = style.ProgressEnabled,
    }
end


function ProfileStore.new(Config, HighlightService)
    local self = setmetatable({}, ProfileStore)
    self.Config = Config
    self.Styles = HighlightService.Styles
    self.RefreshCategory = HighlightService.RefreshCategory
    self.HttpService = game:GetService("HttpService")
    self.Names = { "Survivor", "Killer", "Tag" }
    self.ActivePreset = "Survivor"
    self.LinkColors = Config.LinkColors
    self.PlayerNamesEnabled = Config.PlayerNamesEnabled == true
    self.PlayerDistanceEnabled = Config.PlayerDistanceEnabled == true
    self.DaggerEnabled = Config.DaggerEnabled == true
    self.DaggerDistance = validDaggerDistance(Config.Dagger.Distance) and Config.Dagger.Distance or 5
    self.DaggerFacingAngle = validFacingAngle(Config.Dagger.FacingAngle) and Config.Dagger.FacingAngle or 45
    self.DaggerConeEnabled = Config.Dagger.ConeEnabled == true
    self.DaggerConeTransparency = validTransparency(Config.Dagger.ConeTransparency) and Config.Dagger.ConeTransparency or 0.6
    self.FileName = "vd-visible-config.json"
    self.CanSave = type(writefile) == "function"
    self.CanLoad = type(readfile) == "function"
    self.Dirty = false
    self.Scheduled = false
    self.Closed = false
    self.Default = self:Snapshot()
    self.Presets = {}
    for _, name in self.Names do self.Presets[name] = self:Snapshot() end
    return self
end

function ProfileStore:Snapshot()
    local data = {
        Version = 1, Categories = {}, LinkColors = self.LinkColors,
        PlayerNamesEnabled = self.PlayerNamesEnabled,
        PlayerDistanceEnabled = self.PlayerDistanceEnabled,
        DaggerEnabled = self.DaggerEnabled,
        DaggerDistance = self.DaggerDistance,
        DaggerFacingAngle = self.DaggerFacingAngle,
        DaggerConeEnabled = self.DaggerConeEnabled,
        DaggerConeTransparency = self.DaggerConeTransparency,
    }
    for kind, style in self.Styles do
        data.Categories[kind] = encodeStyle(style)
    end
    return data
end

function ProfileStore:Validate(data)
    local Config = self.Config
    local styles = self.Styles
    if type(data) ~= "table" or data.Version ~= 1 or type(data.Categories) ~= "table" then
        return nil, "Invalid config."
    end
    if data.LinkColors ~= nil and type(data.LinkColors) ~= "boolean" then
        return nil, "Invalid LinkColors setting."
    end

    for _, key in { "PlayerNamesEnabled", "PlayerDistanceEnabled", "DaggerEnabled", "DaggerConeEnabled" } do
        if data[key] ~= nil and type(data[key]) ~= "boolean" then
            return nil, "Invalid " .. key .. " setting."
        end
    end

    if data.DaggerDistance ~= nil and not validDaggerDistance(data.DaggerDistance) then
        return nil, "Invalid DaggerDistance setting."
    end

    if data.DaggerFacingAngle ~= nil and not validFacingAngle(data.DaggerFacingAngle) then
        return nil, "Invalid DaggerFacingAngle setting."
    end

    if data.DaggerConeTransparency ~= nil and not validTransparency(data.DaggerConeTransparency) then
        return nil, "Invalid DaggerConeTransparency setting."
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
            local hotColor, hotEnabled, progressEnabled
            if kind == "Generator" then
                if raw.HotEnabled ~= nil and type(raw.HotEnabled) ~= "boolean" then
                    return nil, "Invalid Generator HotEnabled."
                end
                if raw.ProgressEnabled ~= nil and type(raw.ProgressEnabled) ~= "boolean" then
                    return nil, "Invalid Generator ProgressEnabled."
                end
                hotEnabled = Config.GeneratorHotEnabled
                progressEnabled = Config.GeneratorProgressEnabled
                if raw.HotEnabled ~= nil then hotEnabled = raw.HotEnabled end
                if raw.ProgressEnabled ~= nil then progressEnabled = raw.ProgressEnabled end
                hotColor = Config.Colors.GeneratorHot
                if raw.HotColor ~= nil then
                    hotColor = decodeColor(raw.HotColor)
                    if not hotColor then return nil, "Invalid Generator Hot Color." end
                end
            end
            staged[kind] = {
                HotColor = hotColor,
                HotEnabled = hotEnabled,
                ProgressEnabled = progressEnabled,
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


function ProfileStore:Apply(data)
    local staged, err, count = self:Validate(data)
    if not staged then return false, err end
    for kind, style in staged do
        self.Styles[kind] = style
        self.RefreshCategory(kind)
    end
    if data.LinkColors ~= nil then self.LinkColors = data.LinkColors end
    self.PlayerNamesEnabled = data.PlayerNamesEnabled == true
    self.PlayerDistanceEnabled = data.PlayerDistanceEnabled == true
    self.DaggerEnabled = data.DaggerEnabled == true
    self.DaggerDistance = data.DaggerDistance or self.Default.DaggerDistance
    self.DaggerFacingAngle = data.DaggerFacingAngle or self.Default.DaggerFacingAngle
    self.DaggerConeEnabled = data.DaggerConeEnabled == true
    self.DaggerConeTransparency = data.DaggerConeTransparency or self.Default.DaggerConeTransparency
    return true, "Loaded " .. count .. " categories."
end

function ProfileStore:Normalize(raw)
    local staged = self:Validate(raw)
    if not staged then return nil end
    local merged = {
        Version = 1,
        Categories = table.clone(self.Default.Categories),
        LinkColors = self.Default.LinkColors,
        PlayerNamesEnabled = raw.PlayerNamesEnabled == true,
        PlayerDistanceEnabled = raw.PlayerDistanceEnabled == true,
        DaggerEnabled = raw.DaggerEnabled == true,
        DaggerDistance = raw.DaggerDistance or self.Default.DaggerDistance,
        DaggerFacingAngle = raw.DaggerFacingAngle or self.Default.DaggerFacingAngle,
        DaggerConeEnabled = raw.DaggerConeEnabled == true,
        DaggerConeTransparency = raw.DaggerConeTransparency or self.Default.DaggerConeTransparency,
    }
    if raw.LinkColors ~= nil then merged.LinkColors = raw.LinkColors end
    for kind, style in staged do merged.Categories[kind] = encodeStyle(style) end
    return merged
end

function ProfileStore:SetDaggerDistance(value)
    if not validDaggerDistance(value) then return false end
    self.DaggerDistance = value
    self:QueueSave()
    return true
end

function ProfileStore:SetDaggerFacingAngle(value)
    if not validFacingAngle(value) then return false end
    self.DaggerFacingAngle = value
    self:QueueSave()
    return true
end

function ProfileStore:SetDaggerConeTransparency(value)
    if not validTransparency(value) then return false end
    self.DaggerConeTransparency = value
    self:QueueSave()
    return true
end

function ProfileStore:Export()
    return self.HttpService:JSONEncode(self:Snapshot())
end

function ProfileStore:Import(raw)
    local ok, data = pcall(function()
        return self.HttpService:JSONDecode(raw)
    end)
    if not ok then return false, "Invalid config." end
    local success, message = self:Apply(data)
    if success then self:QueueSave() end
    return success, message
end

function ProfileStore:Switch(name)
    if name == self.ActivePreset or not self.Presets[name] then return false end
    self.Presets[self.ActivePreset] = self:Snapshot()
    local ok = self:Apply(self.Presets[name])
    if not ok then return false end
    self.ActivePreset = name
    self:QueueSave()
    return true
end

function ProfileStore:Load()
    if not self.CanLoad then return end
    local ok, raw = pcall(readfile, self.FileName)
    if not ok or type(raw) ~= "string" or #raw == 0 then return end
    local decoded, saved = pcall(function() return self.HttpService:JSONDecode(raw) end)
    if not decoded or type(saved) ~= "table" then return end
    if saved.Version == 2 and type(saved.Presets) == "table" then
        for _, name in self.Names do
            -- The former Me profile becomes Survivor.
            local rawPreset = name == "Survivor" and (saved.Presets.Me or saved.Presets.Survivor) or saved.Presets[name]
            local normalized = self:Normalize(rawPreset)
            if normalized then self.Presets[name] = normalized end
        end
        local formerActive = saved.ActivePreset == "Me" and "Survivor" or saved.ActivePreset
        if type(formerActive) == "string" and self.Presets[formerActive] then
            self.ActivePreset = formerActive
        end
        self:Apply(self.Presets[self.ActivePreset])
    elseif saved.Version == 1 then
        local normalized = self:Normalize(saved)
        if normalized then
            self.Presets.Survivor = normalized
            self:Apply(normalized)
        end
    end
end

function ProfileStore:Flush()
    if not self.CanSave or not self.Dirty then return end
    local ok, err = pcall(function()
        self.Presets[self.ActivePreset] = self:Snapshot()
        writefile(self.FileName, self.HttpService:JSONEncode({
            Version = 2,
            ActivePreset = self.ActivePreset,
            Presets = self.Presets,
        }))
    end)
    if ok then self.Dirty = false
    else warn("[MapHighlights] Config save failed:", err) end
end

function ProfileStore:QueueSave()
    if not self.CanSave or self.Closed then return end
    self.Dirty = true
    if self.Scheduled then return end
    self.Scheduled = true
    task.delay(0.4, function()
        self.Scheduled = false
        if not self.Closed then self:Flush() end
    end)
end

function ProfileStore:Close()
    self.Closed = true
    self:Flush()
end

return ProfileStore
