local Config = {
    MapName = "Map",
    FillTransparency = 0.85,
    OutlineTransparency = 0,
    LinkColors = true,
    GeneratorHotEnabled = true,
    GeneratorProgressEnabled = true,
    PlayerNamesEnabled = false,
    PlayerDistanceEnabled = false,
    DaggerEnabled = false,
    Dagger = {
        ItemName = "Parrying Dagger",
        Attribute = "LowerBodyStabilize",
        ActiveValue = true,
        Distance = 9,
        FacingAngle = 45,
        WindupDuration = 0.2,
        AttackWindow = 0.8,
        PollInterval = 0.05,
        ClickDuration = 0.1,
    },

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

return Config
