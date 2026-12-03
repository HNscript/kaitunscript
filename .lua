--[[
==========================================================================================
   ██╗  ██╗███╗   ██╗    ██╗  ██╗ █████╗ ██╗████████╗██╗   ██╗███╗   ██╗
   ██║  ██║████╗  ██║    ██║ ██╔╝██╔══██╗██║╚══██╔══╝██║   ██║████╗  ██║
   ███████║██╔██╗ ██║    █████╔╝ ███████║██║   ██║   ██║   ██║██╔██╗ ██║
   ██╔══██║██║╚██╗██║    ██╔═██╗ ██╔══██║██║   ██║   ██║   ██║██║╚██╗██║
   ██║  ██║██║ ╚████║    ██║  ██╗██║  ██║██║   ██║   ╚██████╔╝██║ ╚████║
   ╚═╝  ╚═╝╚═╝  ╚═══╝    ╚═╝  ╚═╝╚═╝  ╚═╝╚═╝   ╚═╝    ╚═════╝ ╚═╝  ╚═══╝
                        H N   K A I T U N   R A N K
              Pet Simulator 99  •  Auto Rank / Auto Farm  •  World 1 → 4
==========================================================================================
   Script      : HN KAITUN RANK
   Chức năng   : Auto Rank Quest, Auto Farm, Auto Teleport, Auto Buy Area,
                 Auto Hatch Egg, Auto Use (Boost/Fruit/Flag/Potion),
                 Anti-AFK, Lag Optimizer.
   Hiển thị     : Uptime • Zone Farm • Đang làm gì • Rank • Anti-AFK
   Tác giả     : HN (SuperNinja build)
   Dữ liệu vùng: biggamesapi.io (World 1 → World 4, 279 zones)
   Lưu ý       : Script dành cho môi trường executor Roblox (Delta, Fluxus,
                 Solara, Wave, ...). Hãy dùng tài khoản phụ / alt.
==========================================================================================
]]

--============================================================================
-- 0. KHỞI TẠO DỊCH VỤ & HẰNG SỐ
--============================================================================
local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")
local UserInputService  = game:GetService("UserInputService")
local VirtualUser       = game:GetService("VirtualUser")
local Lighting          = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace         = game:GetService("Workspace")
local StarterGui        = game:GetService("StarterGui")
local HttpService       = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")

local LocalPlayer = Players.LocalPlayer
local PlayerGui   = LocalPlayer:WaitForChild("PlayerGui")

--============================================================================
-- 0.5 NET — truy cập ĐÚNG container remote thật của PS99
--     Inspector xác nhận: ReplicatedStorage.Network.* (RemoteEvent/RemoteFunction)
--     Đây là các remote THẬT đã kiểm chứng:
--       Network.Zones_RequestPurchase        (RemoteFunction)  -> mua/mở khoá zone
--       Network.InstanceZones_RequestPurchase(RemoteFunction)  -> mua zone trong instance
--       Network.Ranks_ClaimReward            (RemoteEvent)     -> nhận thưởng rank
--       Network.Ranks_ClaimAll               (RemoteEvent)     -> nhận tất cả thưởng
--       Network.Map_GetReplicatedState       (RemoteFunction)  -> lấy state map/zone
--       Network.Travel to Main World         (RemoteFunction)  -> về main world
--============================================================================
local Net = {}
Net.root = nil

local function netRoot()
    if Net.root and Net.root.Parent then return Net.root end
    local n = ReplicatedStorage:FindFirstChild("Network")
    if n then Net.root = n; return n end
    return nil
end

-- Lấy remote theo tên chính xác (trong Network)
function Net.get(name)
    local root = netRoot()
    if root then
        local r = root:FindFirstChild(name)
        if r then return r end
    end
    return nil
end

-- Fire RemoteEvent theo tên
function Net.fire(name, ...)
    local r = Net.get(name)
    if r and r:IsA("RemoteEvent") then
        local args = {...}
        local ok = pcall(function() r:FireServer(table.unpack(args)) end)
        return ok
    end
    return false
end

-- Invoke RemoteFunction theo tên
function Net.invoke(name, ...)
    local r = Net.get(name)
    if r and r:IsA("RemoteFunction") then
        local args = {...}
        local ok, res = pcall(function() return r:InvokeServer(table.unpack(args)) end)
        if ok then return true, res end
    end
    return false, nil
end

-- Tìm remote đầu tiên trong Network có tên khớp pattern (fallback khi chưa biết tên)
function Net.find(pattern)
    local root = netRoot()
    if not root then return nil end
    for _, d in ipairs(root:GetDescendants()) do
        if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then
            if d.Name:lower():find(pattern) then return d end
        end
    end
    return nil
end

-- Gọi remote bất kỳ (event -> fire, function -> invoke) với tham số
function Net.call(remote, ...)
    if not remote then return false end
    local args = {...}
    if remote:IsA("RemoteEvent") then
        return (pcall(function() remote:FireServer(table.unpack(args)) end))
    elseif remote:IsA("RemoteFunction") then
        local ok = pcall(function() return remote:InvokeServer(table.unpack(args)) end)
        return ok
    end
    return false
end

--============================================================================
-- 1. CẤU HÌNH NGƯỜI DÙNG (có thể sửa trực tiếp)
--============================================================================
local CONFIG = {
    -- Tiến trình
    FarmAllWorlds       = false,  -- false = farm 1 lượt W1->W2->W3->W4 rồi DỪNG ở map cuối W4 farm rank
    W4FarmLastMap       = true,   -- khi vào W4 -> nhảy tới map cuối (Hollow Veil Castle) và farm rank tại đó
    StartWorld          = 1,      -- Bắt đầu từ world nào
    EndWorld            = 4,      -- Kết thúc ở world nào (đặt = StartWorld nếu chỉ farm 1 world)
    AutoRank            = true,   -- Tự làm quest rank
    AutoFarm            = true,   -- Tự farm breakables
    AutoTeleport        = true,   -- Tự teleport sang zone/area kế
    AutoBuyArea         = true,   -- Tự mở khoá area kế tiếp
    AutoHatch           = true,   -- Tự hatch egg nếu thiếu pet cho zone
    AutoUseBoost        = true,   -- Tự dùng boost khi quest yêu cầu
    AutoUseFruit        = true,   -- Tự ăn fruit khi quest yêu cầu
    AutoUseFlag         = true,   -- Tự cắm flag khi quest yêu cầu
    AutoUsePotion       = true,   -- Tự dùng potion khi quest yêu cầu
    AutoClaimRankReward = true,   -- Tự nhận thưởng rank
    AntiAFK             = true,   -- Chống kick 20 phút
    LagOptimizer        = true,   -- Giảm lag / tăng FPS

    -- Tốc độ vòng lặp (giây)
    FarmInterval        = 0.35,
    QuestInterval       = 1.0,
    HatchInterval       = 2.0,
    UseItemInterval     = 2.5,

    -- Hatch
    MaxEggSlots         = 50,     -- Số egg hatch song song tối đa
    HatchOnlyIfMissing  = true,   -- Chỉ hatch khi pet yếu / thiếu

    -- Anti-AFK
    AntiAFKInterval     = 55,     -- giây

    -- Teleport
    TeleportHeight      = 6,      -- độ cao khi dịch chuyển (tránh kẹt)
    WalkToBreakable     = true,   -- đi tới breakable gần nhất
    FarmRadius          = 150,    -- bán kính tìm breakable quanh nhân vật
    FarmStandDistance   = 18,     -- đứng yên nếu cách breakable <= khoảng này (để pet đánh)
    ZoneAdvanceInterval = 120,    -- farm 1 zone bao lâu thì sang zone kế (giây); 0 = chỉ sang khi hết breakable

    -- Debug
    Verbose             = false,
}

--============================================================================
-- 2. DATABASE VÙNG (World 1 → World 4) - nguồn: biggamesapi.io
--============================================================================
local Worlds = {}

Worlds[1] = {
  {n=1, name="Spawn", cur="Coins"},
  {n=2, name="Colorful Forest", cur="Coins"},
  {n=3, name="Castle", cur="Coins"},
  {n=4, name="Green Forest", cur="Coins"},
  {n=5, name="Autumn", cur="Coins"},
  {n=6, name="Cherry Blossom", cur="Coins"},
  {n=7, name="Farm", cur="Coins"},
  {n=8, name="Backyard", cur="Coins"},
  {n=9, name="Misty Falls", cur="Coins"},
  {n=10, name="Mine", cur="Coins"},
  {n=11, name="Crystal Caverns", cur="Coins"},
  {n=12, name="Dead Forest", cur="Coins"},
  {n=13, name="Dark Forest", cur="Coins"},
  {n=14, name="Mushroom Field", cur="Coins"},
  {n=15, name="Enchanted Forest", cur="Coins"},
  {n=16, name="Crimson Forest", cur="Coins"},
  {n=17, name="Jungle", cur="Coins"},
  {n=18, name="Jungle Temple", cur="Coins"},
  {n=19, name="Oasis", cur="Coins"},
  {n=20, name="Beach", cur="Coins"},
  {n=21, name="Coral Reef", cur="Coins"},
  {n=22, name="Shipwreck", cur="Coins"},
  {n=23, name="Atlantis", cur="Coins"},
  {n=24, name="Palm Beach", cur="Coins"},
  {n=25, name="Tiki", cur="Coins"},
  {n=26, name="Pirate Cove", cur="Coins"},
  {n=27, name="Pirate Tavern", cur="Coins"},
  {n=28, name="Shanty Town", cur="Coins"},
  {n=29, name="Desert Village", cur="Coins"},
  {n=30, name="Fossil Digsite", cur="Coins"},
  {n=31, name="Desert Pyramids", cur="Coins"},
  {n=32, name="Red Desert", cur="Coins"},
  {n=33, name="Wild West", cur="Coins"},
  {n=34, name="Grand Canyons", cur="Coins"},
  {n=35, name="Safari", cur="Coins"},
  {n=36, name="Mountains", cur="Coins"},
  {n=37, name="Snow Village", cur="Coins"},
  {n=38, name="Icy Peaks", cur="Coins"},
  {n=39, name="Ice Rink", cur="Coins"},
  {n=40, name="Ski Town", cur="Coins"},
  {n=41, name="Hot Springs", cur="Coins"},
  {n=42, name="Fire and Ice", cur="Coins"},
  {n=43, name="Volcano", cur="Coins"},
  {n=44, name="Obsidian Cave", cur="Coins"},
  {n=45, name="Lava Forest", cur="Coins"},
  {n=46, name="Underworld", cur="Coins"},
  {n=47, name="Underworld Bridge", cur="Coins"},
  {n=48, name="Underworld Castle", cur="Coins"},
  {n=49, name="Metal Dojo", cur="Coins"},
  {n=50, name="Fire Dojo", cur="Coins"},
  {n=51, name="Samurai Village", cur="Coins"},
  {n=52, name="Bamboo Forest", cur="Coins"},
  {n=53, name="Zen Garden", cur="Coins"},
  {n=54, name="Flower Field", cur="Coins"},
  {n=55, name="Fairytale Meadows", cur="Coins"},
  {n=56, name="Fairytale Castle", cur="Coins"},
  {n=57, name="Royal Kingdom", cur="Coins"},
  {n=58, name="Fairy Castle", cur="Coins"},
  {n=59, name="Cozy Village", cur="Coins"},
  {n=60, name="Rainbow River", cur="Coins"},
  {n=61, name="Colorful Mines", cur="Coins"},
  {n=62, name="Colorful Mountains", cur="Coins"},
  {n=63, name="Frost Mountains", cur="Coins"},
  {n=64, name="Ice Sculptures", cur="Coins"},
  {n=65, name="Snowman Town", cur="Coins"},
  {n=66, name="Ice Castle", cur="Coins"},
  {n=67, name="Polar Express", cur="Coins"},
  {n=68, name="Firefly Cold Forest", cur="Coins"},
  {n=69, name="Golden Road", cur="Coins"},
  {n=70, name="No Path Forest", cur="Coins"},
  {n=71, name="Ancient Ruins", cur="Coins"},
  {n=72, name="Runic Altar", cur="Coins"},
  {n=73, name="Wizard Tower", cur="Coins"},
  {n=74, name="Witch Marsh", cur="Coins"},
  {n=75, name="Haunted Forest", cur="Coins"},
  {n=76, name="Haunted Graveyard", cur="Coins"},
  {n=77, name="Haunted Mansion", cur="Coins"},
  {n=78, name="Dungeon Entrance", cur="Coins"},
  {n=79, name="Dungeon", cur="Coins"},
  {n=80, name="Treasure Dungeon", cur="Coins"},
  {n=81, name="Empyrean Dungeon", cur="Coins"},
  {n=82, name="Mythic Dungeon", cur="Coins"},
  {n=83, name="Cotton Candy Forest", cur="Coins"},
  {n=84, name="Gummy Forest", cur="Coins"},
  {n=85, name="Chocolate Waterfall", cur="Coins"},
  {n=86, name="Sweets", cur="Coins"},
  {n=87, name="Toys and Blocks", cur="Coins"},
  {n=88, name="Carnival", cur="Coins"},
  {n=89, name="Theme Park", cur="Coins"},
  {n=90, name="Clouds", cur="Coins"},
  {n=91, name="Cloud Garden", cur="Coins"},
  {n=92, name="Cloud Forest", cur="Coins"},
  {n=93, name="Cloud Houses", cur="Coins"},
  {n=94, name="Cloud Palace", cur="Coins"},
  {n=95, name="Heaven Gates", cur="Coins"},
  {n=96, name="Heaven", cur="Coins"},
  {n=97, name="Heaven Golden Castle", cur="Coins"},
  {n=98, name="Colorful Clouds", cur="Coins"},
  {n=99, name="Rainbow Road", cur="Coins"},
}

Worlds[2] = {
  {n=100, name="Tech Spawn", cur="TechCoins"},
  {n=101, name="Futuristic City", cur="TechCoins"},
  {n=102, name="Hologram Forest", cur="TechCoins"},
  {n=103, name="Robot Farm", cur="TechCoins"},
  {n=104, name="Bit Stream", cur="TechCoins"},
  {n=105, name="Neon Mine", cur="TechCoins"},
  {n=106, name="Mushroom Lab", cur="TechCoins"},
  {n=107, name="Virtual Garden", cur="TechCoins"},
  {n=108, name="Data Tree Farm", cur="TechCoins"},
  {n=109, name="Tech Jungle", cur="TechCoins"},
  {n=110, name="Lava Jungle", cur="TechCoins"},
  {n=111, name="Oasis Ruins", cur="TechCoins"},
  {n=112, name="Future Beach", cur="TechCoins"},
  {n=113, name="Tech Reef", cur="TechCoins"},
  {n=114, name="Robo Pirates", cur="TechCoins"},
  {n=115, name="Cyber Cove", cur="TechCoins"},
  {n=116, name="Runic Desert", cur="TechCoins"},
  {n=117, name="Charged Pyramids", cur="TechCoins"},
  {n=118, name="Fallout Desert", cur="TechCoins"},
  {n=119, name="Tech Wild West", cur="TechCoins"},
  {n=120, name="Cuboid Canyon", cur="TechCoins"},
  {n=121, name="Frozen Mountains", cur="TechCoins"},
  {n=122, name="Frostbyte Forest", cur="TechCoins"},
  {n=123, name="Forcefield Mine", cur="TechCoins"},
  {n=124, name="Cyber Base Camp", cur="TechCoins"},
  {n=125, name="Frosted City", cur="TechCoins"},
  {n=126, name="Cracked Iceberg", cur="TechCoins"},
  {n=127, name="Melted River", cur="TechCoins"},
  {n=128, name="Nexus", cur="TechCoins"},
  {n=129, name="Secure Coast", cur="TechCoins"},
  {n=130, name="Nuclear Forest", cur="TechCoins"},
  {n=131, name="Radiation Mine", cur="TechCoins"},
  {n=132, name="Exploded Reactor", cur="TechCoins"},
  {n=133, name="Spaceship Dock", cur="TechCoins"},
  {n=134, name="Rocky Planet", cur="TechCoins"},
  {n=135, name="Lunar Planet", cur="TechCoins"},
  {n=136, name="Mars Planet", cur="TechCoins"},
  {n=137, name="Saturn Planet", cur="TechCoins"},
  {n=138, name="Comet Planet", cur="TechCoins"},
  {n=139, name="Galaxy Port", cur="TechCoins"},
  {n=140, name="Electric Garden", cur="TechCoins"},
  {n=141, name="Mutated Forest", cur="TechCoins"},
  {n=142, name="Neon City", cur="TechCoins"},
  {n=143, name="Arcade Town", cur="TechCoins"},
  {n=144, name="Robot Factory", cur="TechCoins"},
  {n=145, name="Egg Incubator", cur="TechCoins"},
  {n=146, name="Hi-Tech Hive", cur="TechCoins"},
  {n=147, name="Spore Garden", cur="TechCoins"},
  {n=148, name="UFO Forest", cur="TechCoins"},
  {n=149, name="Alien Lab", cur="TechCoins"},
  {n=150, name="Alien Mothership", cur="TechCoins"},
  {n=151, name="Space Forge", cur="TechCoins"},
  {n=152, name="Space Factory", cur="TechCoins"},
  {n=153, name="Space Junkyard", cur="TechCoins"},
  {n=154, name="Steampunk Alley", cur="TechCoins"},
  {n=155, name="Steampunk Town", cur="TechCoins"},
  {n=156, name="Steampunk Clockwork", cur="TechCoins"},
  {n=157, name="Steampunk Airship", cur="TechCoins"},
  {n=158, name="Circuit Board", cur="TechCoins"},
  {n=159, name="Mothership Circuit Board", cur="TechCoins"},
  {n=160, name="Wizard Ruins", cur="TechCoins"},
  {n=161, name="Wizard Forest", cur="TechCoins"},
  {n=162, name="Wizard Tech Forest", cur="TechCoins"},
  {n=163, name="Wizard Tech Tower", cur="TechCoins"},
  {n=164, name="Wizard Dungeon", cur="TechCoins"},
  {n=165, name="Cyberpunk Undercity", cur="TechCoins"},
  {n=166, name="Cyberpunk Industrial", cur="TechCoins"},
  {n=167, name="Cyberpunk City", cur="TechCoins"},
  {n=168, name="Cyberpunk Road", cur="TechCoins"},
  {n=169, name="Tech Ninja Kyoto", cur="TechCoins"},
  {n=170, name="Tech Samurai", cur="TechCoins"},
  {n=171, name="Tech Ninja Village", cur="TechCoins"},
  {n=172, name="Tech Ninja City", cur="TechCoins"},
  {n=173, name="Dominus Dungeon", cur="TechCoins"},
  {n=174, name="Dominus Vault", cur="TechCoins"},
  {n=175, name="Dominus Lair", cur="TechCoins"},
  {n=176, name="Holographic Powerplant", cur="TechCoins"},
  {n=177, name="Holographic City", cur="TechCoins"},
  {n=178, name="Holographic Forest", cur="TechCoins"},
  {n=179, name="Holographic Mine", cur="TechCoins"},
  {n=180, name="Dark Tech Cove", cur="TechCoins"},
  {n=181, name="Dark Tech Ruins", cur="TechCoins"},
  {n=182, name="Dark Tech Castle", cur="TechCoins"},
  {n=183, name="Dark Tech Dungeon", cur="TechCoins"},
  {n=184, name="Dark Tech Forest", cur="TechCoins"},
  {n=185, name="Hacker Powerplant", cur="TechCoins"},
  {n=186, name="Hacker Compound", cur="TechCoins"},
  {n=187, name="Hacker Base", cur="TechCoins"},
  {n=188, name="Hacker Error", cur="TechCoins"},
  {n=189, name="Glitch Forest", cur="TechCoins"},
  {n=190, name="Glitch City", cur="TechCoins"},
  {n=191, name="Glitch Skyscrapers", cur="TechCoins"},
  {n=192, name="Glitch Town", cur="TechCoins"},
  {n=193, name="Glitch Quantum", cur="TechCoins"},
  {n=194, name="Quantum Forest", cur="TechCoins"},
  {n=195, name="Quantum Space Base", cur="TechCoins"},
  {n=196, name="Quantum Galaxy", cur="TechCoins"},
  {n=197, name="Void Atomic", cur="TechCoins"},
  {n=198, name="Void Fracture", cur="TechCoins"},
  {n=199, name="Void Spiral", cur="TechCoins"},
}

Worlds[3] = {
  {n=200, name="Prison Tower", cur="VoidCoins"},
  {n=201, name="Prison Block", cur="VoidCoins"},
  {n=202, name="Prison Cafeteria", cur="VoidCoins"},
  {n=203, name="Prison Yard", cur="VoidCoins"},
  {n=204, name="Prison HQ", cur="VoidCoins"},
  {n=205, name="Beach Island", cur="VoidCoins"},
  {n=206, name="Ocean Island", cur="VoidCoins"},
  {n=207, name="Tiki Island", cur="VoidCoins"},
  {n=208, name="Jungle Island", cur="VoidCoins"},
  {n=209, name="Volcano Island", cur="VoidCoins"},
  {n=210, name="Hacker Matrix", cur="VoidCoins"},
  {n=211, name="Hacker Fortress", cur="VoidCoins"},
  {n=212, name="Hacker Cave", cur="VoidCoins"},
  {n=213, name="Hacker Lab", cur="VoidCoins"},
  {n=214, name="Hacker Mainframe", cur="VoidCoins"},
  {n=215, name="Dirt Village", cur="VoidCoins"},
  {n=216, name="Stone Forts", cur="VoidCoins"},
  {n=217, name="Silver City", cur="VoidCoins"},
  {n=218, name="Golden Metropolis", cur="VoidCoins"},
  {n=219, name="Diamond Mega City", cur="VoidCoins"},
  {n=220, name="Kawaii Tokyo", cur="VoidCoins"},
  {n=221, name="Kawaii Village", cur="VoidCoins"},
  {n=222, name="Kawaii Grove", cur="VoidCoins"},
  {n=223, name="Kawaii Dreamland", cur="VoidCoins"},
  {n=224, name="Kawaii Temple", cur="VoidCoins"},
  {n=225, name="Grassy Plains", cur="VoidCoins"},
  {n=226, name="Rocky Ridge", cur="VoidCoins"},
  {n=227, name="Crystal Lake", cur="VoidCoins"},
  {n=228, name="Electro Forge", cur="VoidCoins"},
  {n=229, name="Elemental Realm", cur="VoidCoins"},
  {n=230, name="Elysium Fields", cur="VoidCoins"},
  {n=231, name="Ocean Paradise", cur="VoidCoins"},
  {n=232, name="Lost Library", cur="VoidCoins"},
  {n=233, name="Nebula Forest", cur="VoidCoins"},
  {n=234, name="Aether Colosseum", cur="VoidCoins"},
  {n=235, name="Doodle Meadow", cur="VoidCoins"},
  {n=236, name="Doodle Safari", cur="VoidCoins"},
  {n=237, name="Doodle Fairyland", cur="VoidCoins"},
  {n=238, name="Doodle Cave", cur="VoidCoins"},
  {n=239, name="Doodle Oasis", cur="VoidCoins"},
}

Worlds[4] = {
  {n=240, name="Fantasy Spawn", cur="FantasyCoins"},
  {n=241, name="Flora Falls", cur="FantasyCoins"},
  {n=242, name="Lantern Forest", cur="FantasyCoins"},
  {n=243, name="Honeycomb Hollow", cur="FantasyCoins"},
  {n=244, name="Fairy Glade", cur="FantasyCoins"},
  {n=245, name="Windmill Point", cur="FantasyCoins"},
  {n=246, name="Radiant Runestones", cur="FantasyCoins"},
  {n=247, name="Fogbound Forest", cur="FantasyCoins"},
  {n=248, name="Rune Graveyard", cur="FantasyCoins"},
  {n=249, name="Halo Spires", cur="FantasyCoins"},
  {n=250, name="Twilight Grove", cur="FantasyCoins"},
  {n=251, name="Moonlight Ridge", cur="FantasyCoins"},
  {n=252, name="Starroot Highlands", cur="FantasyCoins"},
  {n=253, name="Aether Archways", cur="FantasyCoins"},
  {n=254, name="Celestial Watchtower", cur="FantasyCoins"},
  {n=255, name="Whispering Hills", cur="FantasyCoins"},
  {n=256, name="Runestone Bluff", cur="FantasyCoins"},
  {n=257, name="Totem Trail", cur="FantasyCoins"},
  {n=258, name="Wyrmwatch Ridge", cur="FantasyCoins"},
  {n=259, name="Highcliff Sanctuary", cur="FantasyCoins"},
  {n=260, name="Ember Cliffs", cur="FantasyCoins"},
  {n=261, name="Charred Canyon", cur="FantasyCoins"},
  {n=262, name="Ember Chasm", cur="FantasyCoins"},
  {n=263, name="Molten Nest", cur="FantasyCoins"},
  {n=264, name="Obsidian Spire", cur="FantasyCoins"},
  {n=265, name="Crystalfall Hollow", cur="FantasyCoins"},
  {n=266, name="Glimmer Grottos", cur="FantasyCoins"},
  {n=267, name="Mirror Tome Path", cur="FantasyCoins"},
  {n=268, name="Scribes Terrace", cur="FantasyCoins"},
  {n=269, name="Archivists Tower", cur="FantasyCoins"},
  {n=270, name="Mystmire Bloom", cur="FantasyCoins"},
  {n=271, name="Lotus Fenlight", cur="FantasyCoins"},
  {n=272, name="Faerie Hex Glade", cur="FantasyCoins"},
  {n=273, name="Bloomcourt Terrace", cur="FantasyCoins"},
  {n=274, name="Toadstool Throne", cur="FantasyCoins"},
  {n=275, name="Bloomfade Crossing", cur="FantasyCoins"},
  {n=276, name="Duskwillow Path", cur="FantasyCoins"},
  {n=277, name="Wraithcap Grove", cur="FantasyCoins"},
  {n=278, name="Veilroot Depths", cur="FantasyCoins"},
  {n=279, name="Hollow Veil Castle", cur="FantasyCoins"},
}

--============================================================================
-- 3. BẢNG TÊN RANK (1 → 40)
--============================================================================
local RankTitles = {
    [1]="Noob",[2]="Beginner",[3]="Rookie",[4]="Adventurer",[5]="Experienced",
    [6]="Pro",[7]="Elite",[8]="Expert",[9]="Master",[10]="Legend",
    [11]="Champion",[12]="Superstar",[13]="Guardian",[14]="Titan",[15]="Sentinel",
    [16]="Vanguard",[17]="Crusader",[18]="Conqueror",[19]="Monarch",[20]="Ascendant",
    [21]="Awakened",[22]="Architect",[23]="Visionary",[24]="Prodigy",[25]="Seer",
    [26]="Celestial",[27]="Apex",[28]="Oracle",[29]="Voidborn",[30]="Cosmic",
    [31]="Demigod",[32]="Mythic",[33]="Realmlord",[34]="Ancient",[35]="Mythkeeper",
    [36]="Soulforge",[37]="Starbreaker",[38]="Timekeeper",[39]="Kingmaker",[40]="Herald",
}

--============================================================================
-- 4. TRẠNG THÁI TOÀN CỤC
--============================================================================
local STATE = {
    running      = false,
    startTime    = os.time(),
    currentWorld = CONFIG.StartWorld,
    zoneEnteredAt = 0,          -- lúc vào zone hiện tại (để biết khi nào nên sang zone kế)
    reachedEnd   = false,       -- đã tới map cuối W4 -> chỉ farm rank tại chỗ
    currentZone  = (Worlds[CONFIG.StartWorld] and Worlds[CONFIG.StartWorld][1])
                    and Worlds[CONFIG.StartWorld][1].n or 1,   -- số thứ tự zone (1..279)
    currentZoneName = (Worlds[CONFIG.StartWorld] and Worlds[CONFIG.StartWorld][1])
                    and Worlds[CONFIG.StartWorld][1].name or "Spawn",
    action       = "Đang khởi động...",
    rank         = 0,
    rankTitle    = "?",
    stars        = 0,
    antiAFK      = CONFIG.AntiAFK,
    hatched      = 0,
    areasBought  = 0,
    coins        = 0,
    diamonds     = 0,
    breakables   = 0,
    lastBuyAttempt = 0,
    lastHatch    = 0,
    lastUseItem  = 0,
    lastAntiAFK  = 0,
    quests       = {},          -- danh sách quest đang active
    questText    = "Đang đọc quest...",
    breakInfo    = "",
    forceHatch   = false,       -- quest yêu cầu hatch
    lagOptimized = false,
}

--============================================================================
-- 5. TIỆN ÍCH
--============================================================================
local function log(msg)
    if CONFIG.Verbose then
        print("[HN KAITUN] " .. tostring(msg))
    end
end

local function now() return os.time() end

local function fmtUptime(sec)
    sec = math.floor(sec or 0)
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if h > 0 then
        return string.format("%02d:%02d:%02d", h, m, s)
    end
    return string.format("%02d:%02d", m, s)
end

local function fmtNum(n)
    n = tonumber(n) or 0
    if n >= 1e12 then return string.format("%.2fT", n/1e12) end
    if n >= 1e9  then return string.format("%.2fB", n/1e9) end
    if n >= 1e6  then return string.format("%.2fM", n/1e6) end
    if n >= 1e3  then return string.format("%.1fK", n/1e3) end
    return tostring(math.floor(n))
end

-- Gửi thông báo trong game (an toàn)
local function notify(title, text, duration)
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = title,
            Text = text,
            Duration = duration or 4,
        })
    end)
end

-- Lấy danh sách zone của 1 world
local function getWorldZones(worldNum)
    return Worlds[worldNum] or {}
end

-- Tìm zone theo số thứ tự (1..279) -> trả về {world, data, indexInWorld}
local function findZoneByNumber(zoneNum)
    for w = 1, 4 do
        local list = Worlds[w]
        for i, z in ipairs(list) do
            if z.n == zoneNum then
                return w, z, i
            end
        end
    end
    return nil
end

-- Lấy zone kế tiếp (theo thứ tự n)
local function getNextZone(zoneNum)
    return findZoneByNumber(zoneNum + 1)
end

--============================================================================
-- 6. ĐỌC DỮ LIỆU NGƯỜI CHƠI (rank, tiền tệ, zone hiện tại)
--    PS99 lưu dữ liệu ở nhiều nơi tuỳ phiên bản -> thử nhiều chiến lược.
--============================================================================
local DataReader = {}

-- Tìm 1 TextLabel/TextBox chứa chuỗi khớp pattern trong PlayerGui
local function scanGuiForText(pattern)
    local found = nil
    pcall(function()
        for _, gui in ipairs(PlayerGui:GetDescendants()) do
            if (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) and gui.Text then
                local m = string.match(gui.Text, pattern)
                if m then found = m; return end
            end
        end
    end)
    return found
end

-- Dò thử Get Stats với nhiều dạng tham số, trả về báo cáo chi tiết (dùng cho Test)
function DataReader.probeGetStats()
    local out = {}
    local uid = LocalPlayer.UserId
    local nm  = LocalPlayer.Name
    local forms = {
        { "()",              {} },
        { "(player)",        { LocalPlayer } },
        { "(userId)",        { uid } },
        { "(name)",          { nm } },
        { "({userId})",      { { uid } } },
        { "({name})",        { { nm } } },
        { '("All")',         { "All" } },
        { "(userId,All)",    { uid, "All" } },
        { '("Coins")',       { "Coins" } },
        { '("Diamonds")',    { "Diamonds" } },
        { '("Rank")',        { "Rank" } },
        { '("Stars")',       { "Stars" } },
        { '("Stats")',       { "Stats" } },
        { '("Player")',      { "Player" } },
        { '("Get")',         { "Get" } },
        { '("Profile")',     { "Profile" } },
    }
    for _, f in ipairs(forms) do
        local ok, res = Net.invoke("Get Stats", table.unpack(f[2]))
        local desc
        if not ok then
            desc = "ERROR"
        elseif res == nil then
            desc = "nil"
        elseif type(res) == "table" then
            local n, sample = 0, {}
            for k, v in pairs(res) do
                n = n + 1
                if n <= 6 then
                    table.insert(sample, tostring(k) .. "=" .. (type(v) == "table" and "{table}" or tostring(v)))
                end
            end
            desc = "table(" .. n .. ") " .. table.concat(sample, ", ")
        else
            desc = type(res) .. " = " .. tostring(res)
        end
        table.insert(out, f[1] .. " -> " .. desc)
    end
    -- thử thêm Map_GetReplicatedState (có thể chứa zone/unlocked)
    local ok2, res2 = Net.invoke("Map_GetReplicatedState")
    if ok2 and type(res2) == "table" then
        local n, sample = 0, {}
        for k, v in pairs(res2) do
            n = n + 1
            if n <= 8 then table.insert(sample, tostring(k) .. "=" .. (type(v) == "table" and "{table}" or tostring(v))) end
        end
        table.insert(out, "Map_GetReplicatedState -> table(" .. n .. ") " .. table.concat(sample, ", "))
    else
        table.insert(out, "Map_GetReplicatedState -> " .. (ok2 and "nil" or "ERROR"))
    end
    return out
end

--============================================================================
-- 6.1 ĐỌC STATS TỪ HUD THẬT CỦA GAME
--     Remote "Get Stats" trả nil trên server thật -> KHÔNG dùng được.
--     PS99 hiển thị Coins / Diamonds / Rank / Stars bằng TextLabel trong HUD,
--     nên ta quét mọi label số + "ngữ cảnh" (tên label, tên parent, tên icon
--     ImageLabel nằm cạnh) rồi chấm điểm theo từ khoá. Đây là nguồn chính xác
--     nhất vì nó đúng bằng con số người chơi nhìn thấy trên màn hình.
--============================================================================
local HUD_KEYWORDS = {
    coins    = { "coin", "cash", "money", "gold", "buck" },
    diamonds = { "diamond", "gem", "crystal" },
    rank     = { "rank", "level" },
    stars    = { "star" },
}

-- "1,234,567" / "12.5K" / "3.4B" / "+250" -> number
local function parseNum(t)
    if t == nil then return nil end
    local s = tostring(t)
    -- PS99 hay dùng RichText -> bỏ hết tag <b>, <font ...>, </...>
    s = s:gsub("<[^>]->", "")
    s = s:gsub("&nbsp;", " ")
    s = s:gsub("\194\160", " ")
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    s = s:gsub("^%+", "")
    s = s:gsub("^[xX]%s*", "")
    s = s:gsub(",", "")
    s = s:gsub("%s+", "")
    local n = tonumber(s)
    if n then return n end
    local v, suf = string.match(s, "^(%d+%.?%d*)([KMBTkmbt]?)$")
    if v then
        local mult = ({ K = 1e3, M = 1e6, B = 1e9, T = 1e12 })[(suf or ""):upper()] or 1
        return tonumber(v) * mult
    end
    return nil
end

local function guiRoots()
    local roots, seen = {}, {}
    local function add(r)
        if r and not seen[r] then seen[r] = true; table.insert(roots, r) end
    end
    pcall(function() add(PlayerGui) end)
    pcall(function() if type(gethui) == "function" then add(gethui()) end end)
    pcall(function() add(game:GetService("CoreGui")) end)
    return roots
end

-- GUI của CHÍNH SCRIPT -> phải bỏ qua khi quét HUD (nếu không sẽ đọc
-- chính con số script tự in ra, và tên "HN_KAITUN_RANK" còn chứa chữ "rank")
local OWN_GUI_NAMES = { "hn_kaitun_rank", "hn_inspector", "hn_test" }
local function isOwnGui(obj)
    local o = obj
    for _ = 1, 12 do
        if not o then return false end
        local nm = tostring(o.Name):lower()
        for _, own in ipairs(OWN_GUI_NAMES) do
            if nm == own then return true end
        end
        if nm:find("hn_kaitun", 1, true) or nm:find("hn_inspector", 1, true) or nm:find("hn_test", 1, true) then
            return true
        end
        o = o.Parent
    end
    return false
end

-- Gom "ngữ cảnh" quanh 1 label theo 2 mức GẦN / XA để chấm điểm chính xác.
--  near = tên label + tên parent + tên các sibling của parent (gồm tên file icon)
--  far  = tên các ancestor phía trên (KHÔNG lấy sibling của chúng -> tránh nhiễu)
local function contextOf(label)
    local near, far = {}, {}
    table.insert(near, label.Name)
    local par = label.Parent
    if par then
        table.insert(near, par.Name)
        pcall(function()
            local n = 0
            for _, s in ipairs(par:GetChildren()) do
                n = n + 1
                if n > 16 then break end
                if s ~= label then
                    table.insert(near, s.Name)
                    if s:IsA("ImageLabel") or s:IsA("ImageButton") then
                        local img = s.Image or ""
                        local asset = string.match(img, "([%w_%-]+)%.png") or string.match(img, "([%w_%-]+)%.jpg")
                        if asset then table.insert(near, asset) end
                    elseif s:IsA("TextLabel") or s:IsA("TextButton") then
                        local tx = s.Text or ""
                        if #tx > 0 and #tx <= 24 and not parseNum(tx) then
                            table.insert(near, tx)
                        end
                    end
                end
            end
        end)
    end
    local o = par
    for _ = 1, 5 do
        o = o and o.Parent
        if not o then break end
        table.insert(far, o.Name)
    end
    return table.concat(near, "/"):lower(), table.concat(far, "/"):lower()
end

-- Quét HUD -> { coins=, diamonds=, rank=, stars= } + danh sách ứng viên (cho Test)
function DataReader.scanHud()
    local best = {}
    local candidates, candSeen = {}, {}
    for _, root in ipairs(guiRoots()) do
        pcall(function()
            for _, g in ipairs(root:GetDescendants()) do
                if (g:IsA("TextLabel") or g:IsA("TextButton") or g:IsA("TextBox")) and not isOwnGui(g) then
                    local txt = g.Text
                    if txt and #txt > 0 and #txt <= 40 then
                        local n = parseNum(txt)
                        local lowerTxt = txt:lower()
                        -- Text dạng "Rank 12" / "340 Stars" -> tách số ra
                        local inlineNum = nil
                        if not n then
                            local ns = string.match(txt, "([%d][%d,%.]*%s*[KMBTkmbt]?)")
                            inlineNum = ns and parseNum(ns)
                        end
                        if (n and n >= 0) or inlineNum then
                            local nearCtx, farCtx = contextOf(g)
                            local lname = g.Name:lower()
                            -- Ngữ cảnh "cửa hàng / nâng cấp / giá" -> KHÔNG phải HUD tiền tệ
                            local shopCtx = false
                            for _, bad in ipairs({ "shop", "store", "upgrade", "pass", "purchase",
                                                   "price", "cost", "buy", "offer", "deal", "robux" }) do
                                if nearCtx:find(bad, 1, true) then shopCtx = true; break end
                            end
                            for group, kws in pairs(HUD_KEYWORDS) do
                                local score, hitText = 0, false
                                for _, kw in ipairs(kws) do
                                    if lname:find(kw, 1, true) then score = score + 6 end
                                    if nearCtx:find(kw, 1, true) then score = score + 3 end
                                    if farCtx:find(kw, 1, true) then score = score + 1 end
                                    if lowerTxt:find(kw, 1, true) then hitText = true end
                                end
                                local val = n
                                if hitText and inlineNum then
                                    score = score + 10   -- "Rank 12": chữ + số ngay trong label
                                    val = inlineNum
                                end
                                if shopCtx and (group == "coins" or group == "diamonds") then
                                    score = score - 12   -- gần như loại khỏi HUD tiền tệ
                                end
                                if score > 0 and val then
                                    local cur = best[group]
                                    -- Với TIỀN TỆ: ưu tiên số LỚN (coin/diamond thật luôn lớn),
                                    -- bỏ qua "0" nếu đã có lựa chọn khác > 0.
                                    local better
                                    if not cur then
                                        better = true
                                    elseif group == "coins" or group == "diamonds" then
                                        if cur.value <= 0 and val > 0 then
                                            better = true
                                        elseif (val > 0) == (cur.value > 0) and val > cur.value * 1.5 then
                                            better = true
                                        elseif score >= cur.score + 8 then
                                            better = true
                                        end
                                    else
                                        better = score > cur.score
                                    end
                                    if better then
                                        best[group] = { score = score, value = val, text = txt, ctx = nearCtx }
                                    end
                                    if #candidates < 80 then
                                        local line = string.format("[%s] %q  <-  %s", group, tostring(txt), nearCtx)
                                        if not candSeen[line] then
                                            candSeen[line] = true
                                            table.insert(candidates, line)
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end)
    end
    local out = {}
    for group, v in pairs(best) do out[group] = v.value end
    return out, candidates
end

-- Dò TẤT CẢ label số trong HUD (kể cả không khớp từ khoá) — dùng khi PS99
-- đổi tên nhãn mà ta chưa biết. Trả về danh sách dòng "text <- ngữ cảnh".
function DataReader.probeHudAll()
    local lines, seen = {}, {}
    for _, root in ipairs(guiRoots()) do
        pcall(function()
            for _, g in ipairs(root:GetDescendants()) do
                if (g:IsA("TextLabel") or g:IsA("TextButton")) and not isOwnGui(g) then
                    local txt = g.Text
                    if txt and #txt > 0 and #txt <= 40 then
                        local n = parseNum(txt)
                        if not n then
                            local ns = string.match(txt, "([%d][%d,%.]*%s*[KMBTkmbt]?)")
                            n = ns and parseNum(ns)
                        end
                        if n then
                            local nearCtx = contextOf(g)
                            local key = txt .. "|" .. nearCtx
                            if not seen[key] then
                                seen[key] = true
                                table.insert(lines, string.format("%q  <-  %s", txt, nearCtx))
                            end
                        end
                    end
                end
            end
        end)
    end
    return lines
end

-- Cache 3s: HUD chỉ đổi khi nhặt tiền, không cần quét 23.000 object mỗi frame
function DataReader.getHudStats()
    if DataReader._hud and now() - (DataReader._hudAt or 0) < 3 then
        return DataReader._hud
    end
    local ok, hud = pcall(DataReader.scanHud)
    if ok and type(hud) == "table" then
        DataReader._hud = hud
        DataReader._hudAt = now()
        return hud
    end
    return nil
end

-- Giữ lại API cũ (1 số chỗ có thể gọi)
function DataReader.getCurrencyFromGUI()
    local hud = DataReader.getHudStats()
    if hud then return hud.coins, hud.diamonds end
    return nil, nil
end

-- Lấy Coins / Diamonds: remote -> HUD -> folder dữ liệu -> leaderstats
function DataReader.getCurrency()
    local coins, diamonds = 0, 0

    -- 1) Remote thật (nếu server có trả)
    local st = DataReader.getRemoteStats()
    if st then
        local c = st.Coins or st.coins or st.Money or st.money
        if c then coins = tonumber(c) or coins end
        local d = st.Diamonds or st.diamonds or st.Gems or st.gems
        if d then diamonds = tonumber(d) or diamonds end
    end

    -- 2) HUD thật của game (nguồn chính khi remote nil)
    if coins == 0 or diamonds == 0 then
        local hud = DataReader.getHudStats()
        if hud then
            if coins == 0 and hud.coins and hud.coins > 0 then coins = hud.coins end
            if diamonds == 0 and hud.diamonds and hud.diamonds > 0 then diamonds = hud.diamonds end
        end
    end

    -- 3) Folder dữ liệu local
    if coins == 0 or diamonds == 0 then
        local lc = DataReader.getLocalStats()
        if lc then
            if coins == 0 and lc.Coins then coins = tonumber(lc.Coins) or coins end
            if diamonds == 0 and (lc.Diamonds or lc.Gems) then
                diamonds = tonumber(lc.Diamonds or lc.Gems) or diamonds
            end
        end
    end

    -- 4) leaderstats
    if coins == 0 or diamonds == 0 then
        pcall(function()
            local ls = LocalPlayer:FindFirstChild("leaderstats")
            if ls then
                for _, v in ipairs(ls:GetChildren()) do
                    local nm = v.Name:lower()
                    if coins == 0 and nm:find("coin") then coins = tonumber(v.Value) or 0 end
                    if diamonds == 0 and (nm:find("diamond") or nm:find("gem")) then
                        diamonds = tonumber(v.Value) or 0
                    end
                end
            end
        end)
    end

    STATE.coins = coins
    STATE.diamonds = diamonds
    return coins, diamonds
end

-- Đọc state thật từ Network.Get Stats (RemoteFunction) — trả về bảng stats nếu có
-- Thử nhiều dạng tham số vì server có thể yêu cầu Player / userId / không tham số.
-- Chuẩn hoá kết quả Get Stats: có thể là table phẳng, hoặc {Stats={...}}, hoặc mảng
local function normalizeStats(res)
    if type(res) ~= "table" then return nil end
    local KEYS = {"Rank","rank","Stars","stars","Coins","coins","Diamonds","diamonds","Gems","gems"}
    local function hasKeys(t)
        if type(t) ~= "table" then return false end
        for _, k in ipairs(KEYS) do
            if t[k] ~= nil then return true end
        end
        return false
    end
    if hasKeys(res) then return res end
    for _, k in ipairs({"Stats","stats","Data","data","Profile","profile","Save","save","Player","player"}) do
        if hasKeys(res[k]) then return res[k] end
    end
    local uid = LocalPlayer and LocalPlayer.UserId
    local nm  = LocalPlayer and LocalPlayer.Name
    for _, k in ipairs({ uid, uid and tostring(uid), nm }) do
        if k ~= nil and hasKeys(res[k]) then return res[k] end
    end
    local flat = nil
    for _, v in pairs(res) do
        if type(v) == "table" then
            local kn = v.Name or v.Key or v.Stat or v[1]
            local vv = v.Value or v.Amount or v.Count or v[2]
            if type(kn) == "string" and vv ~= nil then
                flat = flat or {}
                flat[kn] = vv
            elseif hasKeys(v) then
                return v
            end
        end
    end
    if flat and hasKeys(flat) then return flat end
    return nil
end

function DataReader.getRemoteStats()
    if DataReader._lastStats and now() - (DataReader._lastStatsAt or 0) < 3 then
        return DataReader._lastStats
    end
    -- Server đã xác nhận remote trả nil -> tạm bỏ qua 2 phút rồi thử lại 1 lần
    if DataReader._remoteDead and now() - (DataReader._remoteDeadAt or 0) < 120 then
        return nil
    end
    local uid = LocalPlayer.UserId
    local nm  = LocalPlayer.Name
    local forms = {
        {},
        {LocalPlayer},
        {uid},
        {nm},
        {{uid}},
        {{nm}},
        {"All"},
        {uid, "All"},
    }
    local allNil = true
    for _, args in ipairs(forms) do
        local ok, res = Net.invoke("Get Stats", table.unpack(args))
        if ok and res ~= nil then
            allNil = false
            local st = normalizeStats(res)
            if st then
                DataReader._lastStats = st
                DataReader._lastStatsAt = now()
                return st
            end
        end
    end
    if allNil then
        DataReader._remoteDead = true
        DataReader._remoteDeadAt = now()
    else
        DataReader._remoteDead = false
    end
    return nil
end

-- Fallback: đọc số liệu từ các folder dữ liệu trong ReplicatedStorage / Player
local STAT_KEYS = { "Coins", "Diamonds", "Gems", "Rank", "Stars", "RankLevel" }
function DataReader.getLocalStats()
    local out = nil
    local function scan(container, depth)
        if out or not container or depth > 3 then return end
        for _, c in ipairs(container:GetChildren()) do
            pcall(function()
                if out then return end
                local n = c.Name
                for _, k in ipairs(STAT_KEYS) do
                    if n == k or n == k .. "s" then
                        if c:IsA("ValueBase") or c:IsA("NumberValue") then
                            out = out or {}
                            out[k] = c.Value
                        end
                    end
                end
                if c:IsA("Folder") or c:IsA("Model") then
                    scan(c, depth + 1)
                end
            end)
        end
    end
    pcall(function() scan(LocalPlayer, 0) end)
    pcall(function()
        for _, name in ipairs({"PlayerStats","Stats","PlayerData","SaveData","Data","Profiles"}) do
            local f = ReplicatedStorage:FindFirstChild(name)
            if f then scan(f, 0) end
        end
    end)
    return out
end

-- Lấy rank hiện tại (số) + số sao: remote -> HUD -> GUI text -> folder -> attribute
function DataReader.getRank()
    local rank, stars = STATE.rank, STATE.stars

    -- 1) Remote thật
    local st = DataReader.getRemoteStats()
    if st then
        local r = st.Rank or st.rank or st.RankLevel or st.RankNumber
        if r then rank = tonumber(r) or rank end
        local s = st.Stars or st.stars
        if s then stars = tonumber(s) or stars end
    end

    -- 2) HUD thật (label "Rank 12" / "12" cạnh icon Rank)
    local hud = DataReader.getHudStats()
    if hud then
        if hud.rank and hud.rank > 0 and hud.rank < 100000 then rank = hud.rank end
        if hud.stars and hud.stars >= 0 then stars = hud.stars end
    end

    -- 3) Quét text GUI "Rank 12" / "12 Stars"
    if not rank or rank <= 0 then
        pcall(function()
            for _, gui in ipairs(PlayerGui:GetDescendants()) do
                if (gui:IsA("TextLabel") or gui:IsA("TextButton")) and gui.Text then
                    local r = string.match(gui.Text, "[Rr]ank%s*(%d+)")
                    if r then rank = tonumber(r) end
                    local s = string.match(gui.Text, "(%d+)%s*[Ss]tar")
                    if s then stars = tonumber(s) end
                end
            end
        end)
    end

    -- 4) Folder dữ liệu local
    local ls = DataReader.getLocalStats()
    if ls then
        if rank == nil or rank <= 0 then
            rank = tonumber(ls.Rank or ls.RankLevel) or rank
        end
        if ls.Stars then stars = tonumber(ls.Stars) or stars end
    end

    -- 5) Attribute
    pcall(function()
        local v = LocalPlayer:GetAttribute("Rank") or LocalPlayer:GetAttribute("RankNumber")
        if v and (rank == nil or rank <= 0) then rank = tonumber(v) end
        local sv = LocalPlayer:GetAttribute("Stars")
        if sv then stars = tonumber(sv) end
    end)

    if rank and rank > 0 then
        STATE.rank = rank
        STATE.rankTitle = RankTitles[rank] or "?"
    end
    STATE.stars = stars or 0
    return STATE.rank, STATE.stars
end
-- Xác định zone hiện tại dựa trên vị trí nhân vật
-- Bảng tra tên zone (lowercase) -> {n=, w=} để đọc zone TỪ CHÍNH GUI CỦA GAME
local ZONE_NAME_INDEX = nil
local function buildZoneNameIndex()
    ZONE_NAME_INDEX = {}
    for w = 1, 4 do
        for _, z in ipairs(getWorldZones(w)) do
            local key = tostring(z.name):lower():gsub("%s+", " ")
            if not ZONE_NAME_INDEX[key] then ZONE_NAME_INDEX[key] = { n = z.n, w = w } end
        end
    end
end

-- Đọc tên zone từ text trên HUD (PS99 luôn hiện tên khu vực đang đứng).
-- Đây là cách CHÍNH XÁC NHẤT: khớp đúng chuỗi với 279 tên zone đã biết.
function DataReader.detectZoneFromGui()
    if not ZONE_NAME_INDEX then buildZoneNameIndex() end
    local best, bestLen = nil, 0
    for _, root in ipairs(guiRoots()) do
        pcall(function()
            for _, g in ipairs(root:GetDescendants()) do
                if (g:IsA("TextLabel") or g:IsA("TextButton")) and not isOwnGui(g) then
                    local txt = g.Text
                    if txt and #txt >= 3 and #txt <= 40 then
                        local key = txt:lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
                        local hit = ZONE_NAME_INDEX[key]
                        if not hit then
                            -- text có thể kèm tiền tố, vd "World 4 - Fantasy Spawn"
                            for zname, info in pairs(ZONE_NAME_INDEX) do
                                if #zname >= 4 and key:find(zname, 1, true) then
                                    if #zname > bestLen then bestLen = #zname; best = info end
                                end
                            end
                        else
                            if #key > bestLen then bestLen = #key; best = hit end
                        end
                    end
                end
            end
        end)
    end
    return best
end

function DataReader.detectCurrentZone()
    -- ƯU TIÊN 1: đọc tên zone từ HUD của game (khớp 279 tên đã biết) — chạy được cả khi chưa có char
    local guiZone = DataReader.detectZoneFromGui()
    if guiZone then
        STATE.currentZone = guiZone.n
        STATE.currentWorld = guiZone.w
        local _, zdg = findZoneByNumber(guiZone.n)
        if zdg then STATE.currentZoneName = zdg.name end
        return STATE.currentZone
    end

    local char = LocalPlayer.Character
    if not char then return STATE.currentZone end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return STATE.currentZone end
    local pos = hrp.Position
    local best, bestDist = STATE.currentZone, math.huge
    local insideZone = nil

    -- Hàm kiểm tra: nhân vật có nằm TRONG bounding box của model zone không?
    local function insideModel(model)
        local ok, cf, size = pcall(function() return model:GetBoundingBox() end)
        if not ok or not cf or not size then return false end
        local p = cf.Position
        local dx = math.abs(pos.X - p.X)
        local dz = math.abs(pos.Z - p.Z)
        local dy = math.abs(pos.Y - p.Y)
        return dx <= size.X * 0.5 + 5 and dz <= size.Z * 0.5 + 5 and dy <= size.Y * 0.5 + 30
    end

    local function scanWorld(w)
        for _, z in ipairs(getWorldZones(w)) do
            local model = ZoneFinder.findZoneModel(z.name)
            if model then
                local part = ZoneFinder.getModelPart(model)
                if part then
                    local d = (part.Position - pos).Magnitude
                    if d < bestDist then bestDist = d; best = z.n; STATE.currentWorld = w end
                    if not insideZone and insideModel(model) then
                        insideZone = z.n; STATE.currentWorld = w
                    end
                end
            end
        end
    end

    -- chỉ quét zone của world hiện tại (rẻ hơn nhiều so với quét cả 4 world)
    pcall(function() scanWorld(STATE.currentWorld) end)
    if insideZone then
        STATE.currentZone = insideZone
        local _, zd = findZoneByNumber(insideZone)
        if zd then STATE.currentZoneName = zd.name end
        return STATE.currentZone
    end
    -- Không khớp world hiện tại -> thử dò sang các world khác (vd acc đang đứng sẵn ở W4)
    if bestDist >= 400 then
        pcall(function()
            for w = 1, 4 do
                if w ~= STATE.currentWorld then scanWorld(w) end
            end
        end)
        if insideZone then
            STATE.currentZone = insideZone
            local _, zd2 = findZoneByNumber(insideZone)
            if zd2 then STATE.currentZoneName = zd2.name end
            return STATE.currentZone
        end
    end

    if bestDist < 400 then
        STATE.currentZone = best
        local _, zd = findZoneByNumber(best)
        if zd then STATE.currentZoneName = zd.name end
    end
    return STATE.currentZone
end

--============================================================================
-- 7. TÌM MODEL ZONE + INDEX (dùng cho teleport & detect)
--============================================================================
ZoneFinder = {}

local zoneCache = {}
local zoneIndex = nil
local zonePartCache = {}
local MAP_NAMES = {"Map","Map2","Map3","Map4","World1","World2","World3","World4","Zones","Areas","Worlds","Maps"}

local function buildZoneIndex()
    zoneIndex = {}
    local roots = {Workspace}
    for _, nm in ipairs(MAP_NAMES) do
        local m = Workspace:FindFirstChild(nm)
        if m then table.insert(roots, m) end
    end
    for _, root in ipairs(roots) do
        for _, child in ipairs(root:GetChildren()) do
            if child:IsA("Model") or child:IsA("Folder") then
                zoneIndex[child.Name] = child
            end
        end
    end
end

function ZoneFinder.findZoneModel(zoneName)
    if not zoneName then return nil end
    local cached = zoneCache[zoneName]
    if cached and cached.Parent then return cached end
    zoneCache[zoneName] = nil

    if not zoneIndex then buildZoneIndex() end
    local found = zoneIndex[zoneName]
    if found and found.Parent then
        zoneCache[zoneName] = found
        return found
    end

    -- fallback: deep search trong các map folder
    for _, nm in ipairs(MAP_NAMES) do
        local m = Workspace:FindFirstChild(nm)
        if m then
            for _, d in ipairs(m:GetDescendants()) do
                if d.Name == zoneName and (d:IsA("Model") or d:IsA("Folder")) then
                    zoneCache[zoneName] = d
                    return d
                end
            end
        end
    end
    return nil
end

function ZoneFinder.getModelPart(model)
    if not model then return nil end
    if model:IsA("BasePart") then return model end
    local cached = zonePartCache[model.Name]
    if cached and cached.Parent then return cached end
    local pref = {"Spawn","Center","Gate","Floor","Base","Main","Part"}
    for _, pn in ipairs(pref) do
        local p = model:FindFirstChild(pn, true)
        if p and p:IsA("BasePart") then
            zonePartCache[model.Name] = p
            return p
        end
    end
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("BasePart") then
            zonePartCache[model.Name] = d
            return d
        end
    end
    return nil
end

--============================================================================
-- 8. INTERACT — bộ công cụ tương tác THẬT (click GUI, fire prompt)
--    Đây là phần cốt lõi thay cho việc đoán tên remote.
--============================================================================
local Interact = {}

-- Lấy connections của 1 signal (getconnections có ở hầu hết executor)
local function safeConns(signal)
    if type(getconnections) ~= "function" then return {} end
    local ok, res = pcall(getconnections, signal)
    if ok and type(res) == "table" then return res end
    return {}
end

local function fireSignal(signal)
    local fired = false
    for _, c in ipairs(safeConns(signal)) do
        pcall(function()
            if c.Enabled == false and c.Enable then c:Enable() end
            c:Fire()
            fired = true
        end)
    end
    return fired
end

function Interact.isButton(o)
    return o and (o:IsA("GuiButton") or o:IsA("TextButton") or o:IsA("ImageButton"))
end

function Interact.isVisible(o)
    local v = o
    while v and v ~= PlayerGui and v ~= game do
        if v:IsA("GuiObject") and v.Visible == false then return false end
        v = v.Parent
    end
    return true
end

-- Cache danh sách tất cả button (quét nặng nên chỉ làm mỗi 1.5s)
local _btnAllCache, _btnAllAt = nil, 0
local function allButtonsCached()
    if _btnAllCache and now() - _btnAllAt < 1.5 then return _btnAllCache end
    local list = {}
    for _, root in ipairs(guiRoots()) do
        local desc
        local ok = pcall(function() desc = root:GetDescendants() end)
        if ok and desc then
            for _, o in ipairs(desc) do
                pcall(function()
                    if Interact.isButton(o) and not isOwnGui(o) then
                        local rawTxt = o.Text
                        if rawTxt == nil or rawTxt == "" then rawTxt = o.Name end
                        table.insert(list, { obj = o, txt = tostring(rawTxt or ""):lower() })
                    end
                end)
            end
        end
    end
    _btnAllCache, _btnAllAt = list, now()
    return list
end

-- Tìm tất cả button có text/name khớp pattern (string.find, lower-case)
-- MỖI object được pcall riêng -> 1 object lỗi KHÔNG làm hỏng cả lần quét.
function Interact.findButtons(pattern, onlyVisible)
    local list = {}
    for _, e in ipairs(allButtonsCached()) do
        pcall(function()
            if (not pattern) or e.txt:find(pattern) then
                if (not onlyVisible) or Interact.isVisible(e.obj) then
                    table.insert(list, e.obj)
                end
            end
        end)
    end
    return list
end

-- Click 1 GuiButton theo nhiều cách (getconnections -> VirtualUser)
function Interact.click(btn)
    if not btn then return false end
    local ok = fireSignal(btn.Activated)
    if not ok then ok = fireSignal(btn.MouseButton1Click) end
    if not ok then
        pcall(function()
            fireSignal(btn.MouseButton1Down)
            fireSignal(btn.MouseButton1Up)
            ok = true
        end)
    end
    if not ok then
        pcall(function()
            local pos = btn.AbsolutePosition + (btn.AbsoluteSize * 0.5)
            VirtualUser:CaptureController()
            if VirtualUser.SetMouseLocation then
                pcall(function() VirtualUser:SetMouseLocation(pos.X, pos.Y) end)
            end
            VirtualUser:ClickButton1(Vector2.new(pos.X, pos.Y))
        end)
        ok = true
    end
    return ok
end

-- Click button đầu tiên khớp pattern; trả về button hoặc nil
function Interact.clickText(pattern, onlyVisible)
    local btns = Interact.findButtons(pattern, onlyVisible ~= false)
    table.sort(btns, function(a, b)
        return #tostring(a.Text or "") < #tostring(b.Text or "")
    end)
    for _, b in ipairs(btns) do
        if Interact.click(b) then return b end
    end
    return nil
end

-- ---- ProximityPrompt ----
local function promptPos(p)
    local parent = p.Parent
    if parent then
        if parent:IsA("BasePart") then return parent.Position end
        local ok, cf = pcall(function() return parent:GetPivot().Position end)
        if ok and cf then return cf end
        local ok2, p2 = pcall(function() return parent.Position end)
        if ok2 and p2 then return p2 end
    end
    return nil
end

local _promptCache, _promptCacheAt = {}, 0
function Interact.allPrompts(force)
    if not force and now() - _promptCacheAt < 3 and #_promptCache > 0 then
        -- lọc bỏ prompt đã mất
        local alive = {}
        for _, p in ipairs(_promptCache) do if p.Parent then table.insert(alive, p) end end
        if #alive > 0 then return alive end
    end
    local list = {}
    local desc
    local ok = pcall(function() desc = Workspace:GetDescendants() end)
    if ok and desc then
        for _, d in ipairs(desc) do
            pcall(function()
                if d:IsA("ProximityPrompt") and d.Enabled ~= false then
                    table.insert(list, d)
                end
            end)
        end
    end
    _promptCache, _promptCacheAt = list, now()
    return list
end

function Interact.promptText(p)
    return tostring((p.ActionText or "") .. " " .. (p.ObjectText or "") .. " " ..
        (p.Parent and p.Parent.Name or "")):lower()
end

function Interact.distToPrompt(p)
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return math.huge end
    local pos = promptPos(p)
    if not pos then return 0 end
    return (pos - hrp.Position).Magnitude
end

-- Dịch chuyển nhân vật tới sát prompt (để prompt kích hoạt được)
function Interact.moveToPrompt(p, height)
    local pos = promptPos(p)
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if pos and hrp then
        pcall(function()
            hrp.CFrame = CFrame.new(pos + Vector3.new(0, height or 5, 0))
        end)
        task.wait(0.12)
    end
end

-- Fire 1 prompt: ưu tiên fireproximityprompt, fallback InputHold
function Interact.firePrompt(p)
    if not p then return false end
    local fired = false
    pcall(function()
        if type(fireproximityprompt) == "function" then
            fireproximityprompt(p)
            fired = true
        end
    end)
    if not fired then
        pcall(function()
            local old = p.HoldDuration
            p.HoldDuration = 0
            p:InputHoldBegin()
            task.wait(0.05)
            p:InputHoldEnd()
            p.HoldDuration = old
            fired = true
        end)
    end
    return fired
end

-- ---- ClickDetector (nhiều object PS99 dùng ClickDetector thay ProximityPrompt) ----
local _cdCache, _cdCacheAt = {}, 0
function Interact.allClickDetectors(force)
    if not force and now() - _cdCacheAt < 3 and #_cdCache > 0 then
        local alive = {}
        for _, c in ipairs(_cdCache) do if c.Parent then table.insert(alive, c) end end
        if #alive > 0 then return alive end
    end
    local list = {}
    local desc
    local ok = pcall(function() desc = Workspace:GetDescendants() end)
    if ok and desc then
        for _, d in ipairs(desc) do
            pcall(function()
                if d:IsA("ClickDetector") then table.insert(list, d) end
            end)
        end
    end
    _cdCache, _cdCacheAt = list, now()
    return list
end

-- Bấm ClickDetector: ưu tiên fireclickdetector (executor), fallback getconnections
function Interact.clickDetector(cd)
    if not cd then return false end
    if type(fireclickdetector) == "function" then
        local ok = pcall(fireclickdetector, cd, 1)
        if ok then return true end
    end
    local ok2 = fireSignal(cd.MouseClick)
    if ok2 then return true end
    pcall(function()
        if type(getconnections) == "function" then
            for _, c in ipairs(getconnections(cd.MouseClick)) do
                pcall(function() c:Fire() end)
            end
        end
    end)
    return false
end

-- Tìm ClickDetector theo tên object/parent khớp pattern
function Interact.clickDetectorByText(patterns)
    for _, cd in ipairs(Interact.allClickDetectors()) do
        local par = cd.Parent
        local nm = (par and par.Name or ""):lower()
        local pn = (par and par.Parent and par.Parent.Name or ""):lower()
        for _, pat in ipairs(patterns) do
            if nm:find(pat) or pn:find(pat) then
                -- tới gần nếu cần (ClickDetector có MaxActivationDistance)
                local hrp = charHRP()
                if hrp and par and par:IsA("BasePart") then
                    local d = (par.Position - hrp.Position).Magnitude
                    if d > (cd.MaxActivationDistance or 32) then
                        pcall(function()
                            hrp.CFrame = CFrame.new(par.Position + Vector3.new(0, CONFIG.TeleportHeight, 0))
                        end)
                    end
                end
                if Interact.clickDetector(cd) then return true, cd end
            end
        end
    end
    return false, nil
end

-- Tìm prompt theo text (ActionText/ObjectText/tên parent) và fire (tự tới gần)
function Interact.firePromptByText(patterns, doMove)
    for _, p in ipairs(Interact.allPrompts()) do
        local txt = Interact.promptText(p)
        for _, pat in ipairs(patterns) do
            if txt:find(pat) then
                if doMove and Interact.distToPrompt(p) > (p.MaxActivationDistance or 10) then
                    Interact.moveToPrompt(p)
                end
                if Interact.firePrompt(p) then return true, p end
            end
        end
    end
    return false, nil
end

--============================================================================
-- 9. TELEPORT — nhiều chiến lược (model CFrame -> GUI -> remote)
--============================================================================
local Teleport = {}

local function charHRP()
    local char = LocalPlayer.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

-- Teleport thẳng tới zone nếu model đã load
local function teleportByModel(zd)
    local model = ZoneFinder.findZoneModel(zd.name)
    local part = model and ZoneFinder.getModelPart(model)
    local hrp = charHRP()
    if part and hrp then
        pcall(function()
            hrp.CFrame = CFrame.new(part.Position + Vector3.new(0, CONFIG.TeleportHeight, 0))
        end)
        return true
    end
    return false
end

-- Teleport bằng GUI của game (mở menu Teleport/World rồi bấm tên zone)
local function teleportByGUI(zd)
    -- mở menu
    Interact.clickText("teleport", true)
    task.wait(0.2)
    Interact.clickText("world", true)
    task.wait(0.2)
    -- thử bấm theo tên zone
    local btn = Interact.clickText(zd.name:lower(), true)
    if btn then return true end
    -- thử theo "zone <số>"
    btn = Interact.clickText("zone%s*" .. tostring(zd.n), true)
    if btn then return true end
    return false
end

-- Teleport bằng remote (nếu tìm thấy remote teleport/changezone)
local function teleportByRemote(zd)
    local fired = false
    pcall(function()
        for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
            if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then
                local nm = d.Name:lower()
                if nm:find("teleport") or nm:find("changezone") or nm:find("changearea") then
                    pcall(function()
                        if d:IsA("RemoteEvent") then
                            d:FireServer(zd.n, zd.name)
                        else
                            d:InvokeServer(zd.n, zd.name)
                        end
                        fired = true
                    end)
                end
            end
        end
    end)
    return fired
end

function Teleport.toZone(zoneNum)
    local w, zd = findZoneByNumber(zoneNum)
    if not zd then return false end
    local hrp = charHRP()
    if not hrp then return false end

    STATE.currentWorld = w
    STATE.currentZone = zoneNum
    STATE.currentZoneName = zd.name
    STATE.zoneEnteredAt = now()

    if teleportByModel(zd) then
        STATE.action = string.format("Teleport → W%d %s", w, zd.name)
        log(STATE.action)
        return true
    end
    if teleportByGUI(zd) then
        STATE.action = string.format("Teleport (GUI) → %s", zd.name)
        log(STATE.action)
        return true
    end
    if teleportByRemote(zd) then
        STATE.action = string.format("Teleport (remote) → %s", zd.name)
        log(STATE.action)
        return true
    end
    STATE.action = "Không teleport được tới " .. zd.name
    return false
end

--============================================================================
-- 9.5 TELEPORT SANG WORLD KHÁC (W1 -> W2 -> W3 -> W4)
--============================================================================
local WORLD_NAMES = {
    [1] = { "world 1", "world1", "w1", "spawn world" },
    [2] = { "world 2", "world2", "w2" },
    [3] = { "world 3", "world3", "w3" },
    [4] = { "world 4", "world4", "w4" },
}

-- 1) Bấm menu Worlds của game rồi chọn world
local function worldByGUI(w)
    local pats = WORLD_NAMES[w] or {}
    -- mở menu worlds / teleport
    Interact.clickText("^worlds?$", true)
    task.wait(0.15)
    Interact.clickText("teleport", true)
    task.wait(0.15)
    for _, pat in ipairs(pats) do
        if Interact.clickText(pat, true) then return true end
    end
    return false
end

-- 2) Prompt cổng dịch chuyển (portal) có chữ world
local function worldByPrompt(w)
    local pats = WORLD_NAMES[w] or {}
    for _, p in ipairs(Interact.allPrompts()) do
        local txt = Interact.promptText(p)
        for _, pat in ipairs(pats) do
            if txt:find(pat) then
                if Interact.distToPrompt(p) > (p.MaxActivationDistance or 10) then
                    Interact.moveToPrompt(p)
                end
                if Interact.firePrompt(p) then return true end
            end
        end
    end
    return false
end

-- 3) Remote travel/world
local function worldByRemote(w)
    local fired = false
    pcall(function()
        for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
            if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then
                local nm = d.Name:lower()
                if (nm:find("travel") or nm:find("world") or nm:find("teleport"))
                    and not nm:find("trading") and not nm:find("plaza") then
                    pcall(function()
                        if d:IsA("RemoteEvent") then
                            d:FireServer(w)
                            d:FireServer("World " .. w)
                        else
                            d:InvokeServer(w)
                        end
                        fired = true
                    end)
                end
            end
        end
    end)
    return fired
end

-- 4) Model của zone đầu tiên thuộc world đó (nếu server đã load sẵn)
local function worldByModel(w)
    local list = getWorldZones(w)
    if not list[1] then return false end
    local model = ZoneFinder.findZoneModel(list[1].name)
    local part = model and ZoneFinder.getModelPart(model)
    local hrp = charHRP()
    if part and hrp then
        pcall(function()
            hrp.CFrame = CFrame.new(part.Position + Vector3.new(0, CONFIG.TeleportHeight, 0))
        end)
        return true
    end
    return false
end

function Teleport.toWorld(w)
    w = tonumber(w)
    if not w or w < 1 or w > 4 then return false end
    local list = getWorldZones(w)
    if #list == 0 then return false end

    STATE.currentWorld = w
    STATE.currentZone = list[1].n
    STATE.currentZoneName = list[1].name
    CONFIG.StartWorld = w

    if worldByModel(w) then
        STATE.action = "Sang World " .. w .. " (model)"
        return true
    end
    if worldByGUI(w) then
        STATE.action = "Sang World " .. w .. " (menu)"
        return true
    end
    if worldByPrompt(w) then
        STATE.action = "Sang World " .. w .. " (portal)"
        return true
    end
    if worldByRemote(w) then
        STATE.action = "Sang World " .. w .. " (remote)"
        return true
    end
    STATE.action = "Không tới được World " .. w .. " (cần mở khoá trong game)"
    return false
end

-- Tìm breakable gần nhất trong zone hiện tại
local _lastBreakScan = 0
local _breakCache = {}
local _breakCacheZone = nil
local BREAK_WORDS = {"coin","breakable","chest","diamond","present","safe","gift",
    "pinata","piñata","crate","barrel","ore","crystal","pile","vault","reward"}

-- Tên KHÔNG phải breakable (biển quảng cáo, GUI 3D, hiệu ứng...) -> loại để không farm nhầm
local BREAK_BLACKLIST = {
    "billboard", "sign", "gui", "prompt", "display", "label", "text", "adornment",
    "surface", "decal", "particle", "beam", "highlight", "selection", "hitbox",
    "spawn", "portal", "teleport", "npc", "dialog", "shop", "button", "icon",
}
local function isBlacklisted(obj)
    local nm = obj.Name:lower()
    for _, w in ipairs(BREAK_BLACKLIST) do
        if nm:find(w) then return true end
    end
    local par = obj.Parent
    if par and par ~= Workspace then
        local pn = par.Name:lower()
        for _, w in ipairs(BREAK_BLACKLIST) do
            if pn:find(w) then return true end
        end
    end
    return false
end

-- Trả về 2 nếu CHẮC CHẮN breakable (Health attribute / tag / NumberValue), 1 nếu chỉ khớp tên
local function breakScore(obj)
    for _, a in ipairs({"Health","MaxHealth","Breakable","BreakableType","BreakableHealth","Damage"}) do
        if obj:GetAttribute(a) ~= nil then return 2 end
    end
    local tagged = false
    pcall(function()
        tagged = CollectionService:HasTag(obj, "Breakable") or CollectionService:HasTag(obj, "BreakableObject")
    end)
    if tagged then return 2 end
    for _, c in ipairs(obj:GetChildren()) do
        if c:IsA("NumberValue") and (c.Name == "Health" or c.Name == "MaxHealth") then return 2 end
    end
    if isBlacklisted(obj) then return 0 end
    local nm = obj.Name:lower()
    for _, w in ipairs(BREAK_WORDS) do
        if nm:find(w) then return 1 end
    end
    local par = obj.Parent
    if par and par ~= Workspace then
        local pn = par.Name:lower()
        for _, w in ipairs(BREAK_WORDS) do
            if pn:find(w) then return 1 end
        end
    end
    return 0
end

local function looksBreakable(obj)
    return breakScore(obj) > 0
end

-- Tìm 1 "phần đại diện" (BasePart) của 1 model breakable
local function modelPart(model)
    if model:IsA("BasePart") then return model end
    local prim = model.PrimaryPart
    if prim then return prim end
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("BasePart") then return d end
    end
    return nil
end

-- Quét sâu để tìm breakable: ưu tiên folder/map chứa chữ "breakable", rồi zone model,
-- rồi mới quét Workspace:GetDescendants() có giới hạn khoảng cách.
local function refreshBreakCache()
    _lastBreakScan = now()
    _breakCacheZone = STATE.currentZoneName
    _breakCache = {}
    local seen = {}
    local hrp = charHRP()
    local myPos = hrp and hrp.Position or nil
    local MAXDIST = 500
    local sureCount = 0   -- số breakable CHẮC CHẮN (score 2) đã tìm được

    local function consider(obj)
        if seen[obj] then return end
        if not (obj:IsA("BasePart") or obj:IsA("Model")) then return end
        local sc = breakScore(obj)
        if sc <= 0 then return end
        local part = modelPart(obj)
        if not part then return end
        if myPos and (part.Position - myPos).Magnitude > MAXDIST then return end
        seen[obj] = true
        if sc >= 2 then sureCount = sureCount + 1 end
        table.insert(_breakCache, { part = part, score = sc })
    end

    pcall(function()
        -- 1) Tìm container tên có "breakable" ở mọi nơi trong Workspace (nông)
        local containers = {}
        for _, d in ipairs(Workspace:GetDescendants()) do
            if (d:IsA("Folder") or d:IsA("Model")) and d.Name:lower():find("breakable") then
                table.insert(containers, d)
            end
            if #containers >= 6 then break end
        end
        for _, c in ipairs(containers) do
            for _, d in ipairs(c:GetDescendants()) do consider(d) end
        end

        -- 2) Zone model hiện tại
        if sureCount == 0 then
            local model = ZoneFinder.findZoneModel(STATE.currentZoneName)
            if model then
                for _, d in ipairs(model:GetDescendants()) do consider(d) end
            end
        end

        -- 3) Quét các Model/Folder con trực tiếp của Workspace (nơi PS99 đặt breakable)
        if sureCount == 0 then
            for _, d in ipairs(Workspace:GetChildren()) do
                if d:IsA("Model") then
                    consider(d)
                    -- quét cả part con của model
                    for _, p in ipairs(d:GetDescendants()) do
                        if p:IsA("BasePart") then consider(p) end
                    end
                elseif d:IsA("Folder") then
                    for _, p in ipairs(d:GetDescendants()) do consider(p) end
                end
            end
        end

        -- 4) Cuối cùng: quét rộng Workspace:GetDescendants() (giới hạn) — chắc chắn bắt được
        if sureCount == 0 then
            local n = 0
            for _, d in ipairs(Workspace:GetDescendants()) do
                if d:IsA("BasePart") or d:IsA("Model") then
                    consider(d)
                    n = n + 1
                    if n > 12000 then break end
                end
            end
        end
    end)
end

-- Trả về part breakable gần nhất trong bán kính (không teleport)
function Teleport.nearestBreakablePart(pos, radius)
    if now() - _lastBreakScan > 2.5 or #_breakCache == 0 or _breakCacheZone ~= STATE.currentZoneName then
        refreshBreakCache()
    end
    local r = radius or 150
    local bestSure, bestSureDist = nil, r   -- score == 2 (chắc chắn breakable)
    local bestMaybe, bestMaybeDist = nil, r -- score == 1 (chỉ khớp tên)
    for _, e in ipairs(_breakCache) do
        local part = e and e.part
        if part and part.Parent then
            local dist = (part.Position - pos).Magnitude
            if (e.score or 0) >= 2 then
                if dist < bestSureDist then bestSureDist = dist; bestSure = part end
            elseif dist < bestMaybeDist then
                bestMaybeDist = dist; bestMaybe = part
            end
        end
    end
    -- Ưu tiên breakable chắc chắn; chỉ dùng khớp-tên khi không có cái nào chắc chắn
    if bestSure then return bestSure, bestSureDist end
    return bestMaybe, bestMaybeDist
end

function Teleport.toNearestBreakable()
    local hrp = charHRP()
    if not hrp then return false end
    local best = Teleport.nearestBreakablePart(hrp.Position, 150)
    if best then
        pcall(function()
            hrp.CFrame = CFrame.new(best.Position + Vector3.new(0, CONFIG.TeleportHeight, 0))
        end)
        return true
    end
    return false
end

--============================================================================
-- 10. AUTO BUY AREA — mở khoá zone kế (prompt cổng / đập gate / remote)
--============================================================================
local AreaBuyer = {}

AreaBuyer._failAt = {}   -- [zoneNum] = thời điểm mua thất bại (tránh spam khi zone đã mở sẵn)

function AreaBuyer.buyNext()
    local nextNum = STATE.currentZone + 1
    local w, zd = findZoneByNumber(nextNum)
    if not zd then return false end

    -- Zone này vừa mua thất bại < 90s -> gần như chắc chắn đã mở sẵn (acc full map)
    -- => bỏ qua bước mua, chỉ cần teleport sang.
    if AreaBuyer._failAt[nextNum] and now() - AreaBuyer._failAt[nextNum] < 90 then
        return false
    end

    -- 0) REMOTE THẬT của PS99: Network.Zones_RequestPurchase (RemoteFunction)
    --    Thử nhiều dạng tham số để chắc chắn khớp server (số zone, tên zone, cả hai)
    local argForms = {
        {nextNum},
        {zd.name},
        {nextNum, zd.name},
        {zd.name, nextNum},
    }
    for _, args in ipairs(argForms) do
        local ok0, res0 = Net.invoke("Zones_RequestPurchase", table.unpack(args))
        if ok0 and res0 ~= false then
            STATE.action = "Mở khoá (Zones_RequestPurchase): " .. zd.name
            STATE.areasBought = STATE.areasBought + 1
            return true
        end
    end
    -- 0b) Zone trong instance (nếu đang ở chế độ instance)
    for _, args in ipairs(argForms) do
        local okI, resI = Net.invoke("InstanceZones_RequestPurchase", table.unpack(args))
        if okI and resI ~= false then
            STATE.action = "Mở khoá (InstanceZones_RequestPurchase): " .. zd.name
            STATE.areasBought = STATE.areasBought + 1
            return true
        end
    end

    -- 1) Prompt cổng: Buy / Unlock / Open / Pay
    local ok = Interact.firePromptByText({"unlock","buy","open","pay","purchase"}, true)
    if ok then
        STATE.action = "Mở khoá area: " .. zd.name
        STATE.areasBought = STATE.areasBought + 1
        return true
    end

    -- 2) Gate là breakable có health -> tới gần gate và đập
    local model = ZoneFinder.findZoneModel(zd.name)
    local gatePart = nil
    if model then
        for _, d in ipairs(model:GetDescendants()) do
            if d:IsA("BasePart") and (d:GetAttribute("Health") or d:GetAttribute("MaxHealth")) then
                gatePart = d; break
            end
        end
    end
    if gatePart then
        local hrp = charHRP()
        if hrp then
            pcall(function() hrp.CFrame = CFrame.new(gatePart.Position + Vector3.new(0, CONFIG.TeleportHeight, 0)) end)
        end
        STATE.action = "Đập cổng gate: " .. zd.name
        return true
    end

    -- 3) Remote buy/unlock nếu có
    local fired = false
    pcall(function()
        for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
            if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then
                local nm = d.Name:lower()
                if (nm:find("buy") or nm:find("unlock")) and (nm:find("zone") or nm:find("area") or nm:find("gate")) then
                    pcall(function()
                        if d:IsA("RemoteEvent") then d:FireServer(nextNum, zd.name)
                        else d:InvokeServer(nextNum, zd.name) end
                        fired = true
                    end)
                end
            end
        end
    end)
    if fired then
        STATE.action = "Mở khoá (remote): " .. zd.name
        STATE.areasBought = STATE.areasBought + 1
        return true
    end

    -- 4) Thử teleport tới zone kế rồi tìm prompt (giữ nguyên state + VỊ TRÍ nếu thất bại)
    local savedWorld, savedZone, savedName = STATE.currentWorld, STATE.currentZone, STATE.currentZoneName
    local hrp0 = charHRP()
    local savedCF = hrp0 and hrp0.CFrame or nil
    Teleport.toZone(nextNum)
    task.wait(0.3)
    if Interact.firePromptByText({"unlock","buy","open","pay"}, true) then
        STATE.action = "Mở khoá area: " .. zd.name
        STATE.areasBought = STATE.areasBought + 1
        return true
    end
    STATE.currentWorld, STATE.currentZone, STATE.currentZoneName = savedWorld, savedZone, savedName
    -- trả nhân vật về chỗ cũ để không bị "tele qua chỗ khác"
    if savedCF then
        pcall(function() hrp0.CFrame = savedCF end)
    end

    AreaBuyer._failAt[nextNum] = now()
    STATE.action = "Đang cố mở khoá: " .. zd.name
    return false
end

--============================================================================
-- 11. ANTI-AFK
--============================================================================
local AntiAFK = {}

function AntiAFK.start()
    if not CONFIG.AntiAFK then return end
    pcall(function()
        LocalPlayer.Idled:Connect(function()
            pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new())
            end)
            STATE.lastAntiAFK = now()
            log("Anti-AFK kích hoạt")
        end)
    end)
    task.spawn(function()
        while STATE.running do
            task.wait(CONFIG.AntiAFKInterval)
            if CONFIG.AntiAFK then
                pcall(function()
                    VirtualUser:CaptureController()
                    VirtualUser:ClickButton2(Vector2.new())
                end)
                STATE.lastAntiAFK = now()
            end
        end
    end)
end

--============================================================================
-- 12. LAG OPTIMIZER
--============================================================================
local LagOptimizer = {}

function LagOptimizer.apply()
    if STATE.lagOptimized then return end
    STATE.action = "Tối ưu hoá giảm lag..."
    pcall(function()
        settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
        Lighting.GlobalShadows = false
        Lighting.FogEnd = 1e6
        Lighting.Brightness = 1
        for _, d in ipairs(Workspace:GetDescendants()) do
            if d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Smoke")
               or d:IsA("Fire") or d:IsA("Sparkles") or d:IsA("Beam") then
                pcall(function() d.Enabled = false end)
            elseif d:IsA("Explosion") then
                pcall(function() d.Visible = false end)
            elseif d:IsA("Decal") or d:IsA("Texture") then
                pcall(function() d.Transparency = 1 end)
            end
        end
    end)
    task.spawn(function()
        while STATE.running do
            task.wait(15)
            if CONFIG.LagOptimizer then
                pcall(function()
                    settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
                    for _, d in ipairs(Workspace:GetDescendants()) do
                        if d:IsA("ParticleEmitter") and d.Enabled then d.Enabled = false end
                    end
                end)
            end
        end
    end)
    STATE.lagOptimized = true
    STATE.action = "Đã tối ưu giảm lag"
end

--============================================================================
-- 13. AUTO FARM — tới gần breakable (pet tự đánh) + tap
--============================================================================
local Farmer = {}

function Farmer.tick()
    if not CONFIG.AutoFarm then return end
    local hrp = charHRP()
    if not hrp then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")

    -- Tìm breakable gần nhất trong bán kính farm
    local target, dist = Teleport.nearestBreakablePart(hrp.Position, CONFIG.FarmRadius)

    if target then
        Farmer._anchor = target.Position
        STATE.breakInfo = string.format("%s @ %.0f", target.Name, dist or 0)

        -- Đứng trong tầm pet đánh: chỉ nhích khi quá xa
        if dist and dist > CONFIG.FarmStandDistance then
            local goal = target.Position + Vector3.new(0, CONFIG.TeleportHeight, 0)
            -- Đi tự nhiên trước (pet aggro + không bị coi là teleport)
            local moved = false
            if hum then
                pcall(function()
                    hum:MoveTo(target.Position)
                    moved = true
                end)
            end
            -- Nếu vẫn quá xa sau 1 nhịp -> dịch CFrame cho chắc
            if not moved or dist > CONFIG.FarmStandDistance * 3 then
                pcall(function() hrp.CFrame = CFrame.new(goal) end)
            end
            STATE.action = "Farm @ " .. STATE.currentZoneName .. " (tới breakable)"
        else
            -- Đứng yên, pet tự đánh
            if hum then pcall(function() hum:MoveTo(hrp.Position) end) end
            STATE.action = "Farm @ " .. STATE.currentZoneName .. " (đứng đánh)"
        end

        -- Bổ trợ: nếu breakable có ClickDetector thì bấm luôn (một số vật phải click)
        pcall(function()
            local cd = target:FindFirstChildOfClass("ClickDetector")
                or (target.Parent and target.Parent:FindFirstChildOfClass("ClickDetector"))
            if cd then Interact.clickDetector(cd) end
        end)
    else
        STATE.breakInfo = "không thấy"
        STATE.action = "Farm @ " .. STATE.currentZoneName .. " (chờ breakable)"
        -- Không thấy breakable -> về anchor, hoặc tới giữa zone để quét lại
        if Farmer._anchor then
            local d = (hrp.Position - Farmer._anchor).Magnitude
            if d > 30 then
                pcall(function() hrp.CFrame = CFrame.new(Farmer._anchor + Vector3.new(0, CONFIG.TeleportHeight, 0)) end)
            end
        else
            -- chưa có anchor: nhảy tới model zone hiện tại
            local model = ZoneFinder.findZoneModel(STATE.currentZoneName)
            local part = model and ZoneFinder.getModelPart(model)
            if part then
                pcall(function() hrp.CFrame = CFrame.new(part.Position + Vector3.new(0, CONFIG.TeleportHeight, 0)) end)
                Farmer._anchor = part.Position
            end
        end
    end

    -- tap nhẹ để kích hoạt đòn đánh
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton1(Vector2.new(0.5, 0.5))
    end)

    Farmer.equipBestPets()
end

function Farmer.equipBestPets()
    if Farmer._lastEquip and now() - Farmer._lastEquip < 30 then return end
    Farmer._lastEquip = now()
    -- ưu tiên bấm nút "Equip Best" thật trong GUI
    if Interact.clickText("equip%s*best", true) then return end
    -- fallback remote
    pcall(function()
        for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
            if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then
                local nm = d.Name:lower()
                if nm:find("equip") and nm:find("best") then
                    pcall(function()
                        if d:IsA("RemoteEvent") then d:FireServer() else d:InvokeServer() end
                    end)
                end
            end
        end
    end)
end

--============================================================================
-- 14. AUTO HATCH EGG
--============================================================================
local Hatcher = {}

function Hatcher.needsHatch()
    if STATE.forceHatch then return true end   -- quest yêu cầu hatch -> luôn hatch
    if not CONFIG.HatchOnlyIfMissing then return true end
    local petCount = nil
    pcall(function()
        local inv = LocalPlayer:FindFirstChild("Inventory")
            or LocalPlayer:FindFirstChild("Pets")
            or LocalPlayer:FindFirstChild("PetInventory")
        if inv then petCount = #inv:GetChildren() end
    end)
    if petCount == nil then return false end   -- không đọc được inventory -> KHÔNG spam hatch
    return petCount < 20
end

-- Bảng chọn trứng của PS99 (Auto Hatch / Charged Eggs / Golden Eggs) hay bị bật lên
-- mỗi lần script bấm prompt trứng. Hàm này nhận diện bảng đó có đang mở không.
local EGG_DIALOG_PATTERNS = { "charged eggs", "golden eggs" }
function Hatcher.eggDialogOpen()
    for _, e in ipairs(allButtonsCached()) do
        local t = e.txt or ""
        for _, pat in ipairs(EGG_DIALOG_PATTERNS) do
            if t:find(pat) then return true end
        end
    end
    return false
end

-- Đóng bảng chọn trứng (bấm Close / X / Cancel / Back...)
function Hatcher.closeEggDialog()
    for _, pat in ipairs({ "^close$", "close", "^x$", "✕", "^cancel$", "^back$", "đóng", "thoát" }) do
        if Interact.clickText(pat, true) then return true end
    end
    return false
end

-- Xử lý khi bảng chọn trứng đang mở: bật Auto Hatch của game (1 lần), hatch, rồi ĐÓNG bảng.
function Hatcher.handleEggDialog()
    -- KHÔNG bấm "Auto Hatch" của game (có thể là gamepass -> mở bảng mua Robux).
    -- Chỉ hatch thường: x99 / x8 / Hatch
    if Interact.clickText("x99", true) or Interact.clickText("x8", true) or Interact.clickText("^hatch$", true) then
        STATE.hatched = STATE.hatched + 1
    end
    -- 3) Đóng bảng để không che màn hình / không bật lại liên tục
    Hatcher.closeEggDialog()
    STATE.lastHatch = now() + 4   -- nghỉ 4s, không mở lại bảng trứng ngay
    STATE.action = "Đã hatch — đóng bảng trứng"
end

function Hatcher.tick()
    if not CONFIG.AutoHatch then return end

    -- 0) Bảng trứng đang mở -> xử lý & đóng, TUYỆT ĐỐI không bấm prompt mở lại
    if Hatcher.eggDialogOpen() then
        Hatcher.handleEggDialog()
        return
    end

    if now() - STATE.lastHatch < CONFIG.HatchInterval then return end

    -- Chỉ hatch khi thật sự cần (quest yêu cầu / thiếu pet).
    -- Nếu không rõ inventory, chỉ hatch nhử mỗi 45s để tránh bật bảng trứng liên tục.
    if not Hatcher.needsHatch() then
        if now() - (Hatcher._lastIdleHatch or 0) < 45 then return end
        Hatcher._lastIdleHatch = now()
    end
    STATE.lastHatch = now()

    STATE.action = "Hatch egg @ " .. STATE.currentZoneName

    -- 1) Fire prompt egg/hatch (tự tới gần)
    local ok = Interact.firePromptByText({"hatch","egg"}, true)
    if ok then
        task.wait(0.15)
        -- bảng trứng vừa hiện ra -> xử lý ngay (hatch + đóng)
        if Hatcher.eggDialogOpen() then
            Hatcher.handleEggDialog()
            return
        end
        if Interact.clickText("x99", true) or Interact.clickText("x8", true) then
            STATE.hatched = STATE.hatched + 1
            return
        end
        if Interact.clickText("^hatch$", true) then
            STATE.hatched = STATE.hatched + 1
            return
        end
        STATE.hatched = STATE.hatched + 1
        return
    end

    -- 2) ClickDetector trên trứng (nếu game dùng ClickDetector thay prompt)
    if Interact.clickDetectorByText({ "egg", "hatch" }) then
        task.wait(0.15)
        if Hatcher.eggDialogOpen() then Hatcher.handleEggDialog(); return end
        if Interact.clickText("x99", true) or Interact.clickText("x8", true) then
            STATE.hatched = STATE.hatched + 1
            return
        end
        STATE.hatched = STATE.hatched + 1
        return
    end

    -- 3) Thử bấm trực tiếp nút Hatch trong GUI egg
    if Interact.clickText("^hatch$", true) then
        STATE.hatched = STATE.hatched + 1
    end
end

--============================================================================
-- 15. AUTO USE ITEMS (Boost / Fruit / Flag / Potion)
--============================================================================
local ItemUser = {}

local ITEM_KEYWORDS = {
    boost  = {"boost","damage","coins","diamonds","lucky","speed"},
    fruit  = {"fruit","apple","banana","orange","pineapple","rainbow"},
    flag   = {"flag"},
    potion = {"potion","elixir","brew"},
}

local function useItemOfType(kind)
    local kws = ITEM_KEYWORDS[kind] or {}
    -- 1) Mở tab inventory/items/boosts nếu cần
    Interact.clickText("items", true)
    Interact.clickText("inventory", true)
    Interact.clickText("boosts", true)
    -- 2) Bấm item khớp keyword
    for _, kw in ipairs(kws) do
        local btn = Interact.clickText(kw, true)
        if btn then return true end
    end
    -- 3) fallback: prompt dùng item
    for _, kw in ipairs(kws) do
        if Interact.firePromptByText({kw}, false) then return true end
    end
    return false
end

function ItemUser.tick()
    if now() - STATE.lastUseItem < CONFIG.UseItemInterval then return end
    STATE.lastUseItem = now()

    if CONFIG.AutoUseBoost  and useItemOfType("boost")  then STATE.action = "Dùng Boost";  return end
    if CONFIG.AutoUseFruit  and useItemOfType("fruit")  then STATE.action = "Ăn Fruit";    return end
    if CONFIG.AutoUseFlag   and useItemOfType("flag")   then STATE.action = "Cắm Flag";     return end
    if CONFIG.AutoUsePotion and useItemOfType("potion") then STATE.action = "Dùng Potion";  return end
end

--============================================================================
-- 16. AUTO RANK QUEST ENGINE
--============================================================================
local QuestEngine = {}

local QUEST_WORDS = {
    "break","hatch","collect","use","earn","unlock","catch","find","defeat",
    "open","spin","upgrade","fuse","trade","damage","coins","diamonds",
    "merge","combine","level","win","survive","buy","sell","pet","egg","chest",
}

-- Text kiểu "Rank 12" / "340 Stars" / "1.25M" KHÔNG phải quest -> loại
local function looksLikeStatText(t)
    local low = t:lower():gsub("^%s+", ""):gsub("%s+$", "")
    if low:match("^rank%s*%d+$") then return true end
    if low:match("^%d+%s*stars?$") then return true end
    if low:match("^[%d,%.]+%s*[kmbt]?$") then return true end
    if low:match("^%d+%s*/%s*%d+$") then return false end   -- "0/50" là quest
    return false
end

function QuestEngine.readQuests()
    local texts, seen = {}, {}
    for _, root in ipairs(guiRoots()) do
        local desc
        local ok = pcall(function() desc = root:GetDescendants() end)
        if ok and desc then
            for _, gui in ipairs(desc) do
                pcall(function()
                    if (gui:IsA("TextLabel") or gui:IsA("TextButton")) and gui.Text then
                        local raw = gui.Text
                        if #raw >= 4 and #raw <= 120 and not isOwnGui(gui) and not looksLikeStatText(raw) then
                            local t = raw:lower()
                            -- Quest thật luôn có SỐ (vd "Break 100", "Hatch 5", "0/50")
                            local hasNum = t:find("%d") ~= nil
                            local hitWord = nil
                            for _, w in ipairs(QUEST_WORDS) do
                                if t:find(w, 1, true) then hitWord = w; break end
                            end
                            -- Ưu tiên: có số + có động từ quest; hoặc nằm trong khung "quest"
                            local inQuestPanel = false
                            local o = gui
                            for _ = 1, 5 do
                                o = o and o.Parent
                                if not o then break end
                                local pn = tostring(o.Name):lower()
                                if pn:find("quest", 1, true) or pn:find("rank", 1, true)
                                    or pn:find("mission", 1, true) or pn:find("task", 1, true) then
                                    inQuestPanel = true; break
                                end
                            end
                            if (hasNum and hitWord) or (inQuestPanel and hasNum) then
                                local key = raw:gsub("%s+", " ")
                                if not seen[key] then
                                    seen[key] = true
                                    table.insert(texts, key)
                                end
                            end
                        end
                    end
                end)
            end
        end
    end
    -- Ưu tiên dòng có thanh tiến trình "x / y" (quest đang làm), rồi dòng ngắn
    table.sort(texts, function(a, b)
        local pa = a:find("%d+%s*/%s*%d+") and 2 or 0
        local pb = b:find("%d+%s*/%s*%d+") and 2 or 0
        if pa ~= pb then return pa > pb end
        return #a < #b
    end)
    STATE.quests = texts
    return texts
end

-- Dò toàn bộ text nghi là quest (cho nút Test) — giúp khoá đúng khung quest
function QuestEngine.probeQuestText()
    local lines, seen = {}, {}
    for _, root in ipairs(guiRoots()) do
        pcall(function()
            for _, gui in ipairs(root:GetDescendants()) do
                if (gui:IsA("TextLabel") or gui:IsA("TextButton")) and not isOwnGui(gui) then
                    local raw = gui.Text
                    if raw and #raw >= 4 and #raw <= 120 and raw:find("%d") then
                        local o, chain = gui, {}
                        for _ = 1, 4 do
                            o = o and o.Parent
                            if not o then break end
                            table.insert(chain, o.Name)
                        end
                        local key = raw .. "|" .. table.concat(chain, "/")
                        if not seen[key] then
                            seen[key] = true
                            table.insert(lines, string.format("%q  <-  %s", raw, table.concat(chain, "/")))
                        end
                    end
                end
            end
        end)
    end
    return lines
end

-- Mở menu Rank/Quest để đọc quest (nếu đang đóng)
function QuestEngine.openRankMenu()
    if QuestEngine._lastOpen and now() - QuestEngine._lastOpen < 5 then return end
    QuestEngine._lastOpen = now()
    -- thử bấm các nút/tab có thể mở bảng rank
    Interact.clickText("rank", true)
    Interact.clickText("quest", true)
    Interact.clickText("rewards", true)
end

function QuestEngine.analyze(quests)
    local need = {
        farm = false, hatch = false, buy = false,
        usePotion = false, useFruit = false, useFlag = false, useBoost = false,
    }
    for _, q in ipairs(quests) do
        local t = q:lower()
        if t:find("break") or t:find("diamond") or t:find("defeat") then need.farm = true end
        if t:find("hatch") then need.hatch = true end
        if t:find("unlock") or t:find("area") then need.buy = true end
        if t:find("potion") then need.usePotion = true end
        if t:find("fruit") then need.useFruit = true end
        if t:find("flag") then need.useFlag = true end
        if t:find("boost") then need.useBoost = true end
    end
    return need
end

function QuestEngine.tick()
    if not CONFIG.AutoRank then return end

    -- 1) Đọc quest (cache 2s để không lag với GUI lớn)
    local quests
    if QuestEngine._lastRead and now() - QuestEngine._lastRead < 2 then
        quests = STATE.quests
    else
        QuestEngine._lastRead = now()
        quests = QuestEngine.readQuests()
        if #quests == 0 then QuestEngine.openRankMenu() end
    end

    -- 2) Hiển thị quest hiện tại lên GUI
    if #quests > 0 then
        STATE.questText = tostring(quests[1]):sub(1, 45)
    else
        STATE.questText = "Không đọc được quest — vẫn farm/hatch/claim"
    end

    -- 3) Phân tích quest -> nhu cầu hành động
    local need = QuestEngine.analyze(quests)

    -- 4) LUÔN farm (đa số quest là break/collect/earn). Main loop cũng gọi Farmer,
    --    ở đây gọi thêm để chắc chắn có tiến độ kể cả khi quest đọc lỗi.
    if need.farm or #quests == 0 then
        pcall(Farmer.tick)
    end

    -- 5) Hatch: bật cờ ép hatch nếu quest cần, rồi gọi Hatcher
    STATE.forceHatch = need.hatch
    if need.hatch then pcall(Hatcher.tick) end
    -- Nếu KHÔNG đọc được quest, cứ 20s ép hatch 1 lần để quest hatch vẫn tiến
    if #quests == 0 and CONFIG.AutoHatch then
        if now() - (STATE.lastForceHatch or 0) > 20 then
            STATE.lastForceHatch = now()
            STATE.forceHatch = true
            pcall(Hatcher.tick)
            STATE.forceHatch = false
        end
    end

    -- 6) Dùng item: bật cờ + gọi ItemUser thật
    if need.usePotion then CONFIG.AutoUsePotion = true end
    if need.useFruit  then CONFIG.AutoUseFruit  = true end
    if need.useFlag   then CONFIG.AutoUseFlag   = true end
    if need.useBoost  then CONFIG.AutoUseBoost  = true end
    if need.usePotion or need.useFruit or need.useFlag or need.useBoost then
        pcall(ItemUser.tick)
    end

    -- 7) Mở khoá area nếu quest cần (bỏ qua khi đã tới map cuối W4 — farm rank tại chỗ)
    if need.buy and CONFIG.AutoBuyArea and not STATE.reachedEnd then
        if now() - STATE.lastBuyAttempt > 8 then
            STATE.lastBuyAttempt = now()
            pcall(AreaBuyer.buyNext)
        end
    end

    -- 8) Nhận thưởng rank (Ranks_ClaimAll) — tự động khi quest xong
    if CONFIG.AutoClaimRankReward then
        pcall(QuestEngine.claimRankRewards)
    end

    -- 9) Cập nhật mô tả hành động
    if #quests > 0 then
        STATE.action = (STATE.reachedEnd and "Farm rank: " or "Làm quest: ")
            .. tostring(quests[1]):sub(1, 36)
    elseif STATE.reachedEnd then
        STATE.action = "Farm rank @ map cuối W4 (đang đập breakable)"
    end
end

function QuestEngine.claimRankRewards()
    if QuestEngine._lastClaim and now() - QuestEngine._lastClaim < 10 then return end
    QuestEngine._lastClaim = now()

    -- 1) REMOTE THẬT: Network.Ranks_ClaimAll (RemoteEvent) - nhận tất cả
    local firedAll = Net.fire("Ranks_ClaimAll")
    -- 2) REMOTE THẬT: Network.Ranks_ClaimReward (RemoteEvent) - nhận từng cái
    local firedOne = Net.fire("Ranks_ClaimReward")
    if firedAll or firedOne then
        STATE.action = "Nhận thưởng rank (remote)"
        return
    end

    -- 3) Bấm nút Claim/Collect/Reward thật trong GUI
    if Interact.clickText("claim", true) or Interact.clickText("collect", true) then return end

    -- 4) fallback: quét remote bất kỳ có claim/reward + rank/quest
    pcall(function()
        for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
            if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then
                local nm = d.Name:lower()
                if (nm:find("claim") or nm:find("reward")) and (nm:find("rank") or nm:find("quest")) then
                    pcall(function()
                        if d:IsA("RemoteEvent") then d:FireServer() else d:InvokeServer() end
                    end)
                end
            end
        end
    end)
end

--============================================================================
-- 17. TIẾN TRÌNH WORLD 1 → 4
--============================================================================
local Progression = {}

function Progression.tick()
    if not CONFIG.AutoTeleport then return end

    local hrp = charHRP()
    local hasBreakable = false
    if hrp then
        local tgt = Teleport.nearestBreakablePart(hrp.Position, CONFIG.FarmRadius)
        hasBreakable = tgt ~= nil
    end

    -- Còn breakable -> đứng farm tiếp, TRỪ KHI đã farm zone này quá ZoneAdvanceInterval
    local dwell = now() - (STATE.zoneEnteredAt or now())
    local timeUp = CONFIG.ZoneAdvanceInterval and CONFIG.ZoneAdvanceInterval > 0
        and dwell >= CONFIG.ZoneAdvanceInterval

    -- ---- ĐÃ TỚI MAP CUỐI W4 -> ĐỨNG YÊN FARM RANK, KHÔNG ĐI ĐÂU NỮA ----
    local w4list = getWorldZones(4)
    local w4last = w4list[#w4list]
    if CONFIG.W4FarmLastMap and w4last and STATE.currentWorld == 4
        and STATE.currentZone == w4last.n then
        STATE.reachedEnd = true
        STATE.action = "Farm rank @ map cuối W4 (" .. w4last.name .. ")"
        return
    end

    if hasBreakable and not timeUp then return end
    if now() - STATE.lastBuyAttempt <= 15 then return end
    STATE.lastBuyAttempt = now()

    -- ---- Vào W4 mà bật W4FarmLastMap -> nhảy thẳng map cuối rồi farm rank ----
    if CONFIG.W4FarmLastMap and STATE.currentWorld == 4 and w4last
        and STATE.currentZone < w4last.n then
        if Teleport.toZone(w4last.n) then
            STATE.action = "W4 → map cuối (" .. w4last.name .. ") farm rank"
            notify("HN KAITUN RANK", "Đã tới map cuối W4 — farm rank tại đây", 5)
        end
        return
    end

    -- ---- Tính zone kế tiếp ----
    local TOTAL_ZONES = 279
    local nextNum = STATE.currentZone + 1
    if nextNum > TOTAL_ZONES then
        if CONFIG.FarmAllWorlds then
            nextNum = 1                       -- (tuỳ chọn) xoay vòng lại W1
        else
            STATE.reachedEnd = true
            STATE.action = "Đã farm hết 4 world — farm rank tại chỗ"
            return
        end
    end

    local nextW, nextZd = findZoneByNumber(nextNum)
    if not nextZd then return end
    if nextW < CONFIG.StartWorld or nextW > CONFIG.EndWorld then
        if not CONFIG.FarmAllWorlds then
            STATE.reachedEnd = true
            STATE.action = "Đã farm hết dải world — farm rank tại chỗ"
            return
        end
        nextNum = (Worlds[CONFIG.StartWorld] and Worlds[CONFIG.StartWorld][1])
                  and Worlds[CONFIG.StartWorld][1].n or 1
        nextW, nextZd = findZoneByNumber(nextNum)
        if not nextZd then return end
    end

    -- 1) Mua zone kế (acc full map -> fail = đã mở, bỏ qua)
    if CONFIG.AutoBuyArea then
        local ok = AreaBuyer.buyNext()
        if ok then task.wait(0.4) end
    end

    -- 2) Sang world mới nếu zone kế thuộc world khác
    if nextW ~= STATE.currentWorld then
        local okw = Teleport.toWorld(nextW)
        if okw then
            STATE.action = "Chuyển sang World " .. nextW
            notify("HN KAITUN RANK", "Đã sang World " .. nextW, 4)
            task.wait(1.2)
        else
            STATE.action = "World " .. nextW .. " chưa mở khoá — farm tiếp world hiện tại"
            return
        end
    end

    -- 3) Teleport tới zone kế
    local moved = Teleport.toZone(nextNum)
    if moved then
        STATE.action = string.format("Sang zone %d • W%d %s", nextNum, nextW, nextZd.name)
    else
        STATE.action = "Không tìm thấy zone " .. nextZd.name
    end
end

--============================================================================
-- 17.5 INSPECTOR — dump cấu trúc game thật để hiệu chỉnh script
--============================================================================
local Inspector = {}

function Inspector.dump()
    local lines = {}
    local function add(s) table.insert(lines, s) end
    add("===== HN KAITUN RANK - INSPECTOR =====")
    add("Game: " .. tostring(game.PlaceId) .. " | " .. tostring(game.JobId))
    add("Player: " .. LocalPlayer.Name)

    add("\n--- ReplicatedStorage Remotes ---")
    local rc = 0
    pcall(function()
        for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
            if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("UnreliableRemoteEvent") then
                rc = rc + 1
                if rc <= 250 then
                    add("  [" .. d.ClassName .. "] " .. d:GetFullName())
                end
            end
        end
    end)
    add("  (tổng: " .. rc .. ")")

    add("\n--- Workspace (top-level) ---")
    pcall(function()
        for _, d in ipairs(Workspace:GetChildren()) do
            add("  " .. d.ClassName .. ": " .. d.Name)
        end
    end)

    add("\n--- ProximityPrompts (tối đa 120) ---")
    local pc = 0
    pcall(function()
        for _, d in ipairs(Workspace:GetDescendants()) do
            if d:IsA("ProximityPrompt") then
                pc = pc + 1
                if pc <= 120 then
                    add(string.format("  %s | Action='%s' Object='%s' Dist=%s",
                        d:GetFullName(), tostring(d.ActionText), tostring(d.ObjectText),
                        tostring(d.MaxActivationDistance)))
                end
            end
        end
    end)
    add("  (tổng: " .. pc .. ")")

    add("\n--- PlayerGui Buttons (visible, tối đa 150) ---")
    local bc = 0
    pcall(function()
        for _, d in ipairs(PlayerGui:GetDescendants()) do
            if Interact.isButton(d) and Interact.isVisible(d) then
                bc = bc + 1
                if bc <= 150 then
                    add("  [" .. d.ClassName .. "] '" .. tostring(d.Text or "") .. "' (" .. d:GetFullName() .. ")")
                end
            end
        end
    end)
    add("  (tổng visible: " .. bc .. ")")

    add("\n--- Breakable candidates (tối đa 60) ---")
    local kc = 0
    pcall(function()
        for _, d in ipairs(Workspace:GetDescendants()) do
            if d:IsA("BasePart") and looksBreakable(d) then
                kc = kc + 1
                if kc <= 60 then
                    local attrs = {}
                    for _, a in ipairs({"Health","MaxHealth","Breakable","BreakableType","Type"}) do
                        local v = d:GetAttribute(a)
                        if v ~= nil then table.insert(attrs, a .. "=" .. tostring(v)) end
                    end
                    add("  " .. d:GetFullName() .. " [" .. table.concat(attrs, ",") .. "]")
                end
            end
        end
    end)
    add("  (tổng: " .. kc .. ")")

    add("\n--- Zone models tìm thấy ---")
    pcall(function()
        if not zoneIndex then buildZoneIndex() end
        local shown = 0
        for name, obj in pairs(zoneIndex) do
            if obj.Parent then
                shown = shown + 1
                if shown <= 80 then add("  " .. name) end
            end
        end
        add("  (tổng zone model: " .. shown .. ")")
    end)

    local text = table.concat(lines, "\n")
    print(text)
    pcall(function() if setclipboard then setclipboard(text) end end)
    return text, lines
end

-- Hiển thị inspector trong 1 cửa sổ cuộn
function Inspector.show()
    local text = Inspector.dump()
    local old = PlayerGui:FindFirstChild("HN_INSPECTOR")
    if old then old:Destroy() end
    local sg = Instance.new("ScreenGui")
    sg.Name = "HN_INSPECTOR"
    sg.ResetOnSpawn = false
    sg.IgnoreGuiInset = true
    sg.DisplayOrder = 999
    sg.Parent = PlayerGui

    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0, 520, 0, 420)
    frame.Position = UDim2.new(0.5, -260, 0.5, -210)
    frame.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
    frame.BorderSizePixel = 0
    frame.Parent = sg
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = frame

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -50, 0, 34)
    title.Position = UDim2.new(0, 12, 0, 6)
    title.BackgroundTransparency = 1
    title.Text = "INSPECTOR — đã copy vào clipboard"
    title.Font = Enum.Font.GothamBold
    title.TextColor3 = Color3.fromRGB(0, 200, 255)
    title.TextSize = 15
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = frame

    local close = Instance.new("TextButton")
    close.Size = UDim2.new(0, 28, 0, 28)
    close.Position = UDim2.new(1, -36, 0, 6)
    close.BackgroundColor3 = Color3.fromRGB(255, 80, 90)
    close.Text = "X"
    close.Font = Enum.Font.GothamBold
    close.TextColor3 = Color3.fromRGB(255, 255, 255)
    close.BorderSizePixel = 0
    close.Parent = frame
    local c2 = Instance.new("UICorner"); c2.CornerRadius = UDim.new(0, 6); c2.Parent = close
    close.MouseButton1Click:Connect(function() sg:Destroy() end)

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -24, 1, -52)
    scroll.Position = UDim2.new(0, 12, 0, 44)
    scroll.BackgroundColor3 = Color3.fromRGB(28, 28, 38)
    scroll.BorderSizePixel = 0
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.ScrollBarThickness = 6
    scroll.Parent = frame
    local c3 = Instance.new("UICorner"); c3.CornerRadius = UDim.new(0, 8); c3.Parent = scroll

    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 8); pad.PaddingRight = UDim.new(0, 8)
    pad.PaddingTop = UDim.new(0, 8); pad.PaddingBottom = UDim.new(0, 8)
    pad.Parent = scroll

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -8, 0, 0)
    lbl.AutomaticSize = Enum.AutomaticSize.Y
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.Code
    lbl.TextSize = 12
    lbl.TextColor3 = Color3.fromRGB(220, 220, 230)
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextYAlignment = Enum.TextYAlignment.Top
    lbl.TextWrapped = true
    lbl.Text = text
    lbl.Parent = scroll

    notify("HN KAITUN RANK", "Đã dump cấu trúc game (xem Console + clipboard)", 6)
end

--============================================================================
-- 17.6 DIAGNOSTICS — kiểm tra nhanh script có "ăn" trên PS99 thật không
--============================================================================
local Diagnostics = {}

--============================================================================
-- 16.5 CHỈ DÒ (không chạy full test) — để bấm 1 nút là copy được ngay
--============================================================================
function Diagnostics.probeOnly()
    local L = {}
    local function add(t) table.insert(L, t) end
    local function sec(title) add(""); add("===== " .. title .. " =====") end

    add("===== HN KAITUN RANK — DÒ DỮ LIỆU =====")
    add("Place: " .. tostring(game.PlaceId) .. " | Player: " .. tostring(LocalPlayer.Name))

    -- 1) HUD: coin / diamond / rank / star
    sec("DÒ HUD (tiền tệ + rank)")
    local hud, cand = DataReader.scanHud()
    if hud then
        for _, k in ipairs({ "coins", "diamonds", "rank", "stars" }) do
            if hud[k] ~= nil then add(string.format("  %-9s = %s", k, tostring(hud[k]))) end
        end
    end
    if cand and #cand > 0 then
        for i = 1, math.min(#cand, 25) do add("  " .. cand[i]) end
    else
        add("  (không thấy label số nào khớp coin/diamond/rank/star)")
    end

    -- 2) TẤT CẢ label số trên HUD
    sec("DÒ TẤT CẢ LABEL SỐ TRÊN HUD")
    local allNums = DataReader.probeHudAll()
    if #allNums > 0 then
        for i = 1, math.min(#allNums, 40) do add("  " .. allNums[i]) end
    else
        add("  (không có label số nào — HUD có thể dùng ImageLabel/RichText)")
    end

    -- 3) BREAKABLE
    sec("DÒ BREAKABLE (vật cần đập)")
    local hrp = charHRP()
    local myPos = hrp and hrp.Position
    local cands, listed = {}, 0
    pcall(function()
        for _, d in ipairs(Workspace:GetDescendants()) do
            if listed > 400 then break end
            if d:IsA("BasePart") or d:IsA("Model") then
                local sc = breakScore(d)
                if sc >= 2 then
                    local part = modelPart(d)
                    if part then
                        local dist = myPos and (part.Position - myPos).Magnitude or 0
                        local attrs = {}
                        for _, a in ipairs({ "Health", "MaxHealth", "Breakable", "BreakableType", "Damage" }) do
                            local v = d:GetAttribute(a)
                            if v ~= nil then table.insert(attrs, a .. "=" .. tostring(v)) end
                        end
                        table.insert(cands, { name = d.Name, cls = d.ClassName, dist = dist,
                                              attrs = table.concat(attrs, ",") })
                        listed = listed + 1
                    end
                end
            end
        end
    end)
    table.sort(cands, function(a, b) return a.dist < b.dist end)
    for i = 1, math.min(#cands, 15) do
        local c = cands[i]
        add(string.format("  %s [%s] @ %.0f  {%s}", tostring(c.name), tostring(c.cls or "?"), c.dist, c.attrs))
    end
    if #cands == 0 then add("  (KHÔNG có vật nào có Health/tag Breakable)") end
    local near, nd = nil, nil
    if hrp then near, nd = Teleport.nearestBreakablePart(hrp.Position, 9999) end
    add("  -> script đang nhắm: " .. (near and (tostring(near.Name) .. " @ " .. string.format("%.0f", nd or 0)) or "KHÔNG CÓ"))

    -- 4) QUEST
    sec("DÒ QUEST")
    local qs = QuestEngine.readQuests()
    if #qs > 0 then
        for i = 1, math.min(#qs, 10) do add("  [quest] " .. qs[i]) end
    else
        add("  (chưa đọc được quest) — text nghi là quest:")
        for i, line in ipairs(QuestEngine.probeQuestText()) do
            if i > 30 then break end
            add("  " .. line)
        end
    end

    -- 5) ZONE
    sec("DÒ ZONE")
    local gz = DataReader.detectZoneFromGui()
    if gz then
        add(string.format("  khớp tên zone trên HUD: %s (zone %d, W%d)",
            tostring(STATE.currentZoneName), gz.n, gz.w))
    else
        add("  (không thấy tên zone nào trong 279 tên trên HUD)")
    end
    add(string.format("  script đang coi: zone %d (%s) — W%d",
        STATE.currentZone, tostring(STATE.currentZoneName), STATE.currentWorld))
    if hrp then
        add(string.format("  vị trí nhân vật: %.0f, %.0f, %.0f",
            hrp.Position.X, hrp.Position.Y, hrp.Position.Z))
    end
    add("")
    add("===== HẾT =====")
    return table.concat(L, "\n")
end

-- Hiện panel có nút COPY to + text
function Diagnostics.showCopy(text, titleText)
    local old = PlayerGui:FindFirstChild("HN_COPY")
    if old then old:Destroy() end
    local sg = Instance.new("ScreenGui")
    sg.Name = "HN_COPY"; sg.ResetOnSpawn = false; sg.DisplayOrder = 1100
    sg.Parent = PlayerGui

    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0, 600, 0, 440)
    frame.Position = UDim2.new(0.5, -300, 0.5, -220)
    frame.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
    frame.BorderSizePixel = 0
    frame.Parent = sg
    local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(0, 10); fc.Parent = frame

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -160, 0, 32); title.Position = UDim2.new(0, 12, 0, 6)
    title.BackgroundTransparency = 1
    title.Text = titleText or "📋 DÒ DỮ LIỆU"
    title.Font = Enum.Font.GothamBold; title.TextColor3 = Color3.fromRGB(0, 200, 255)
    title.TextSize = 14; title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = frame

    -- Nút COPY TO
    local copyBtn = Instance.new("TextButton")
    copyBtn.Size = UDim2.new(0, 110, 0, 28); copyBtn.Position = UDim2.new(1, -152, 0, 8)
    copyBtn.BackgroundColor3 = Color3.fromRGB(60, 220, 120)
    copyBtn.Text = "📋 COPY"
    copyBtn.Font = Enum.Font.GothamBold; copyBtn.TextColor3 = Color3.fromRGB(10, 20, 14)
    copyBtn.TextSize = 13; copyBtn.BorderSizePixel = 0
    copyBtn.Parent = frame
    local cb = Instance.new("UICorner"); cb.CornerRadius = UDim.new(0, 7); cb.Parent = copyBtn

    local close = Instance.new("TextButton")
    close.Size = UDim2.new(0, 28, 0, 28); close.Position = UDim2.new(1, -36, 0, 8)
    close.BackgroundColor3 = Color3.fromRGB(255, 80, 90); close.Text = "X"
    close.Font = Enum.Font.GothamBold; close.TextColor3 = Color3.fromRGB(255, 255, 255)
    close.BorderSizePixel = 0; close.Parent = frame
    local cc = Instance.new("UICorner"); cc.CornerRadius = UDim.new(0, 6); cc.Parent = close
    close.MouseButton1Click:Connect(function() sg:Destroy() end)

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -24, 1, -92); scroll.Position = UDim2.new(0, 12, 0, 44)
    scroll.BackgroundColor3 = Color3.fromRGB(26, 28, 38); scroll.BorderSizePixel = 0
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y; scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.ScrollBarThickness = 6; scroll.Parent = frame
    local sc = Instance.new("UICorner"); sc.CornerRadius = UDim.new(0, 8); sc.Parent = scroll

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -12, 0, 0); lbl.AutomaticSize = Enum.AutomaticSize.Y
    lbl.BackgroundTransparency = 1; lbl.Font = Enum.Font.Code; lbl.TextSize = 12
    lbl.TextColor3 = Color3.fromRGB(220, 220, 230)
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextYAlignment = Enum.TextYAlignment.Top; lbl.TextWrapped = true
    lbl.Text = text; lbl.Parent = scroll

    local status = Instance.new("TextLabel")
    status.Size = UDim2.new(1, -24, 0, 24); status.Position = UDim2.new(0, 12, 1, -42)
    status.BackgroundTransparency = 1; status.Font = Enum.Font.GothamMedium
    status.TextColor3 = Color3.fromRGB(150, 150, 170); status.TextSize = 11
    status.TextXAlignment = Enum.TextXAlignment.Left
    status.Text = "Bấm 📋 COPY rồi dán (Ctrl+V) vào chat gửi mình."
    status.Parent = frame

    local function doCopy()
        local ok = pcall(function() setclipboard(text) end)
        if ok then
            copyBtn.Text = "✅ ĐÃ COPY"
            status.Text = "Đã copy! Giờ dán (Ctrl+V) vào chat gửi mình nhé."
            status.TextColor3 = Color3.fromRGB(60, 220, 120)
            notify("HN KAITUN RANK", "Đã copy dữ liệu dò vào clipboard.", 4)
            task.delay(2, function()
                if copyBtn.Parent then
                    copyBtn.Text = "📋 COPY"
                    status.Text = "Bấm 📋 COPY rồi dán (Ctrl+V) vào chat gửi mình."
                    status.TextColor3 = Color3.fromRGB(150, 150, 170)
                end
            end)
        else
            copyBtn.Text = "❌ LỖI"
            status.Text = "Executor không cho setclipboard — bạn bôi đen text bên trên để copy."
            status.TextColor3 = Color3.fromRGB(255, 80, 90)
        end
    end
    copyBtn.MouseButton1Click:Connect(doCopy)
    -- tự copy luôn 1 lần cho tiện
    pcall(function() setclipboard(text) end)
    return sg
end

-- Nút 📋 Dò: chỉ dò, hiện panel có nút copy
function Diagnostics.showProbe()
    local text = Diagnostics.probeOnly()
    pcall(function() setclipboard(text) end)
    print(text)
    Diagnostics.showCopy(text, "📋 DÒ DỮ LIỆU (đã copy)")
    notify("HN KAITUN RANK", "Đã dò xong — bấm COPY nếu cần copy lại.", 5)
end

function Diagnostics.run()
    local L = {}
    local function add(s) table.insert(L, s) end
    local okCount, failCount = 0, 0
    local function mark(cond, label, extra)
        if cond then okCount = okCount + 1 else failCount = failCount + 1 end
        add(string.format("[%s] %s%s", cond and "OK " or "FAIL", label, extra and ("  -> " .. tostring(extra)) or ""))
    end

    add("===== HN KAITUN RANK — TEST =====")
    add("Place: " .. tostring(game.PlaceId) .. " | Player: " .. LocalPlayer.Name)

    -- 1) Container Network
    local root = netRoot()
    mark(root ~= nil, "ReplicatedStorage.Network tồn tại", root and root.Name or "KHÔNG THẤY")

    -- 2) Các remote thật cần thiết
    local needRemotes = {
        "Zones_RequestPurchase", "InstanceZones_RequestPurchase",
        "Ranks_ClaimReward", "Ranks_ClaimAll", "Get Stats", "Map_GetReplicatedState",
    }
    for _, nm in ipairs(needRemotes) do
        local r = Net.get(nm)
        mark(r ~= nil, "Remote '" .. nm .. "'", r and (r.ClassName or r.Name) or "KHÔNG THẤY")
    end

    -- 3) Đọc stats THẬT: remote -> HUD -> folder dữ liệu
    local st = DataReader.getRemoteStats()
    local hud, hudCand = DataReader.scanHud()
    local hudParts = {}
    if hud then
        for _, k in ipairs({ "coins", "diamonds", "rank", "stars" }) do
            if hud[k] ~= nil then
                table.insert(hudParts, k .. "=" .. tostring(hud[k]))
            end
        end
    end

    if st then
        local parts = {}
        for k, v in pairs(st) do
            if type(v) ~= "table" then table.insert(parts, tostring(k) .. "=" .. tostring(v)) end
        end
        mark(true, "Đọc stats (remote Get Stats)", table.concat(parts, ", "))
    elseif #hudParts > 0 then
        mark(true, "Đọc stats (HUD thật của game)", table.concat(hudParts, ", "))
    else
        local lc = DataReader.getLocalStats()
        if lc then
            local parts = {}
            for k, v in pairs(lc) do table.insert(parts, tostring(k) .. "=" .. tostring(v)) end
            mark(true, "Đọc stats (folder dữ liệu)", table.concat(parts, ", "))
        else
            mark(false, "Đọc stats", "KHÔNG thấy Coins/Diamonds trên HUD — gửi mục 'Dò HUD' cho dev")
        end
    end

    -- 3b) Dò HUD: in ra các label số + ngữ cảnh để khoá đúng nhãn
    add("--- Dò HUD (gửi phần này cho dev) ---")
    if hudCand and #hudCand > 0 then
        for i = 1, math.min(#hudCand, 40) do add("  " .. hudCand[i]) end
    else
        add("  (không thấy TextLabel số nào khớp coin/diamond/rank/star)")
    end
    add("--- Dò TẤT CẢ label số trên HUD (nếu mục trên trống) ---")
    local allNums = DataReader.probeHudAll()
    if #allNums > 0 then
        for i = 1, math.min(#allNums, 30) do add("  " .. allNums[i]) end
    else
        add("  (không có label số nào — có thể HUD dùng ImageLabel/RichText)")
    end
    add("--- Dò Get Stats (remote) ---")
    for _, line in ipairs(DataReader.probeGetStats()) do
        add("  " .. line)
    end

    -- 4) GUI / prompt / breakable hiện có
    local guiDesc = 0
    pcall(function() guiDesc = #PlayerGui:GetDescendants() end)
    local btns = Interact.findButtons(".", false)
    local btnCount = #btns
    local sample = {}
    for i = 1, math.min(6, btnCount) do
        local b = btns[i]
        local t = (b.Text ~= nil and b.Text ~= "") and b.Text or b.Name
        table.insert(sample, tostring(t))
    end
    mark(btnCount > 0, "Nút GUI tìm thấy",
        btnCount .. " (PlayerGui có " .. guiDesc .. " object)" ..
        (btnCount > 0 and (" [" .. table.concat(sample, ", ") .. "]") or ""))
    local prompts = Interact.allPrompts(true)
    local cds = Interact.allClickDetectors(true)
    mark(#prompts + #cds > 0, "Prompt / ClickDetector",
        string.format("%d prompt + %d clickdetector", #prompts, #cds))
    -- breakable: dùng đúng bộ quét sâu của script
    local hrp = charHRP()
    local brkPart, brkDist = nil, nil
    if hrp then brkPart, brkDist = Teleport.nearestBreakablePart(hrp.Position, 9999) end
    mark(brkPart ~= nil, "Breakable tìm thấy",
        brkPart and (tostring(brkPart.Name) .. " @ " .. string.format("%.0f", brkDist or 0) .. " studs") or "0")

    -- 4b) Liệt kê breakable thật (kèm Attribute) để khoá đúng vật cần đập
    add("--- Dò Breakable (gửi phần này cho dev) ---")
    local listed = 0
    pcall(function()
        local hrp2 = charHRP()
        local myPos = hrp2 and hrp2.Position
        local cands = {}
        for _, d in ipairs(Workspace:GetDescendants()) do
            if listed > 300 then break end
            if d:IsA("BasePart") or d:IsA("Model") then
                local sc = breakScore(d)
                if sc >= 2 then
                    local part = modelPart(d)
                    if part then
                        local dist = myPos and (part.Position - myPos).Magnitude or 0
                        local attrs = {}
                        for _, a in ipairs({ "Health", "MaxHealth", "Breakable", "BreakableType", "Damage" }) do
                            local v = d:GetAttribute(a)
                            if v ~= nil then table.insert(attrs, a .. "=" .. tostring(v)) end
                        end
                        table.insert(cands, { name = d.Name, dist = dist, attrs = table.concat(attrs, ",") })
                        listed = listed + 1
                    end
                end
            end
        end
        table.sort(cands, function(a, b) return a.dist < b.dist end)
        for i = 1, math.min(#cands, 12) do
            local c = cands[i]
            add(string.format("  %s  @ %.0f  [%s]", tostring(c.name), c.dist, c.attrs))
        end
        if #cands == 0 then add("  (không có vật nào có Health/tag Breakable)") end
    end)

    -- 4c) Quest đọc được
    local qs = QuestEngine.readQuests()
    add("--- Dò Quest (gửi phần này cho dev) ---")
    if #qs > 0 then
        for i = 1, math.min(#qs, 8) do add("  [quest] " .. qs[i]) end
    else
        add("  (chưa đọc được quest — liệt kê text nghi là quest bên dưới)")
        for i, line in ipairs(QuestEngine.probeQuestText()) do
            if i > 25 then break end
            add("  " .. line)
        end
    end

    -- 5) Zone hiện tại đọc được
    local z = DataReader.detectCurrentZone()
    mark(z ~= nil and z > 0, "Zone hiện tại", tostring(z) .. " (" .. tostring(STATE.currentZoneName) .. ")")
    local gz = DataReader.detectZoneFromGui()
    add("--- Dò Zone từ HUD ---")
    if gz then
        add(string.format("  khớp tên zone: %s (zone %d, W%d)", tostring(STATE.currentZoneName), gz.n, gz.w))
    else
        add("  (không thấy tên zone nào trong 279 tên trên HUD — dùng toạ độ)")
    end

    add("---------------------------------")
    add(string.format("KẾT QUẢ: %d OK / %d FAIL", okCount, failCount))
    if failCount == 0 then
        add("=> Cấu trúc khớp! Script sẽ chạy được trên PS99 thật.")
    else
        add("=> Có mục FAIL: game có thể đổi tên/khác server. Bấm 🔍 Inspector gửi lại để mình khoá chính xác.")
    end

    local text = table.concat(L, "\n")
    print(text)
    pcall(function() setclipboard(text) end)

    -- hiện bảng kết quả
    local old = PlayerGui:FindFirstChild("HN_TEST")
    if old then old:Destroy() end
    local sg = Instance.new("ScreenGui")
    sg.Name = "HN_TEST"; sg.ResetOnSpawn = false; sg.DisplayOrder = 1000
    sg.Parent = PlayerGui
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0, 560, 0, 400)
    frame.Position = UDim2.new(0.5, -280, 0.5, -200)
    frame.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
    frame.BorderSizePixel = 0
    frame.Parent = sg
    local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(0, 10); fc.Parent = frame
    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -50, 0, 32); title.Position = UDim2.new(0, 12, 0, 6)
    title.BackgroundTransparency = 1; title.Text = "🧪 TEST KẾT QUẢ — đã copy clipboard"
    title.Font = Enum.Font.GothamBold; title.TextColor3 = Color3.fromRGB(0,200,255); title.TextSize = 14
    title.TextXAlignment = Enum.TextXAlignment.Left; title.Parent = frame
    local close = Instance.new("TextButton")
    close.Size = UDim2.new(0, 28, 0, 28); close.Position = UDim2.new(1, -36, 0, 6)
    close.BackgroundColor3 = Color3.fromRGB(255,80,90); close.Text = "X"; close.Font = Enum.Font.GothamBold
    close.TextColor3 = Color3.fromRGB(255,255,255); close.BorderSizePixel = 0; close.Parent = frame
    local cc = Instance.new("UICorner"); cc.CornerRadius = UDim.new(0, 6); cc.Parent = close
    close.MouseButton1Click:Connect(function() sg:Destroy() end)

    local testCopy = Instance.new("TextButton")
    testCopy.Size = UDim2.new(0, 96, 0, 24); testCopy.Position = UDim2.new(1, -140, 0, 8)
    testCopy.BackgroundColor3 = Color3.fromRGB(60, 220, 120)
    testCopy.Text = "📋 COPY"
    testCopy.Font = Enum.Font.GothamBold; testCopy.TextColor3 = Color3.fromRGB(10, 20, 14)
    testCopy.TextSize = 12; testCopy.BorderSizePixel = 0; testCopy.Parent = frame
    local tc = Instance.new("UICorner"); tc.CornerRadius = UDim.new(0, 6); tc.Parent = testCopy
    testCopy.MouseButton1Click:Connect(function()
        local ok = pcall(function() setclipboard(text) end)
        testCopy.Text = ok and "✅ ĐÃ COPY" or "❌ LỖI"
        task.delay(2, function()
            if testCopy.Parent then testCopy.Text = "📋 COPY" end
        end)
    end)

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -24, 1, -50); scroll.Position = UDim2.new(0, 12, 0, 42)
    scroll.BackgroundColor3 = Color3.fromRGB(26, 28, 38); scroll.BorderSizePixel = 0
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y; scroll.CanvasSize = UDim2.new(0,0,0,0)
    scroll.ScrollBarThickness = 6; scroll.Parent = frame
    local sc = Instance.new("UICorner"); sc.CornerRadius = UDim.new(0, 8); sc.Parent = scroll
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -12, 0, 0); lbl.AutomaticSize = Enum.AutomaticSize.Y
    lbl.BackgroundTransparency = 1; lbl.Font = Enum.Font.Code; lbl.TextSize = 12
    lbl.TextColor3 = Color3.fromRGB(220,220,230); lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextYAlignment = Enum.TextYAlignment.Top; lbl.TextWrapped = true
    lbl.Text = text; lbl.Parent = scroll

    notify("HN KAITUN RANK", string.format("Test xong: %d OK / %d FAIL", okCount, failCount), 6)
    return okCount, failCount
end

--============================================================================
-- 17. GIAO DIỆN (GUI) - hiển thị stat & điều khiển
--============================================================================
local GUI = {}

local COLORS = {
    bg      = Color3.fromRGB(18, 18, 24),
    panel   = Color3.fromRGB(28, 28, 38),
    panel2  = Color3.fromRGB(36, 36, 50),
    accent  = Color3.fromRGB(0, 200, 255),
    accent2 = Color3.fromRGB(140, 90, 255),
    green   = Color3.fromRGB(60, 220, 120),
    red     = Color3.fromRGB(255, 80, 90),
    text    = Color3.fromRGB(235, 235, 245),
    dim     = Color3.fromRGB(150, 150, 170),
}

local statLabels = {}   -- lưu label để update
local toggleButtons = {}

local function corner(parent, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 8)
    c.Parent = parent
    return c
end

local function stroke(parent, color, thickness)
    local s = Instance.new("UIStroke")
    s.Color = color or COLORS.accent
    s.Thickness = thickness or 1
    s.Transparency = 0.4
    s.Parent = parent
    return s
end

local function makeLabel(parent, text, size, pos, color, bold)
    local l = Instance.new("TextLabel")
    l.BackgroundTransparency = 1
    l.Size = size
    l.Position = pos
    l.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
    l.Text = text
    l.TextColor3 = color or COLORS.text
    l.TextSize = 14
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Parent = parent
    return l
end

function GUI.build()
    local old = PlayerGui:FindFirstChild("HN_KAITUN_RANK")
    if old then old:Destroy() end

    local sg = Instance.new("ScreenGui")
    sg.Name = "HN_KAITUN_RANK"
    sg.ResetOnSpawn = false
    sg.IgnoreGuiInset = true
    sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    sg.Parent = PlayerGui

    -- Main frame
    local main = Instance.new("Frame")
    main.Name = "Main"
    main.Size = UDim2.new(0, 660, 0, 0)
    main.AutomaticSize = Enum.AutomaticSize.Y
    main.Position = UDim2.new(0, 24, 0, 24)
    main.BackgroundColor3 = COLORS.bg
    main.BorderSizePixel = 0
    main.Active = true
    main.Draggable = true
    main.Parent = sg
    corner(main, 12)
    stroke(main, COLORS.accent, 1.5)

    -- Header
    local header = Instance.new("Frame")
    header.Size = UDim2.new(1, 0, 0, 46)
    header.BackgroundColor3 = COLORS.panel
    header.BorderSizePixel = 0
    header.Parent = main
    corner(header, 12)

    local title = makeLabel(header, "HN KAITUN RANK", UDim2.new(0, 200, 0, 22), UDim2.new(0, 14, 0, 6), COLORS.accent, true)
    title.TextSize = 17

    local subtitle = makeLabel(header, "PS99 • W1→W4 • Auto Rank", UDim2.new(0, 260, 0, 18), UDim2.new(0, 14, 0, 25), COLORS.dim, false)
    subtitle.TextSize = 11

    -- Nút minimize
    local minBtn = Instance.new("TextButton")
    minBtn.Size = UDim2.new(0, 26, 0, 26)
    minBtn.Position = UDim2.new(1, -64, 0, 10)
    minBtn.BackgroundColor3 = COLORS.panel2
    minBtn.Text = "—"
    minBtn.Font = Enum.Font.GothamBold
    minBtn.TextColor3 = COLORS.text
    minBtn.TextSize = 16
    minBtn.BorderSizePixel = 0
    minBtn.Parent = header
    corner(minBtn, 6)

    -- Nút close
    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.new(0, 26, 0, 26)
    closeBtn.Position = UDim2.new(1, -34, 0, 10)
    closeBtn.BackgroundColor3 = COLORS.red
    closeBtn.Text = "X"
    closeBtn.Font = Enum.Font.GothamBold
    closeBtn.TextColor3 = COLORS.text
    closeBtn.TextSize = 14
    closeBtn.BorderSizePixel = 0
    closeBtn.Parent = header
    corner(closeBtn, 6)

    -- Body
    local body = Instance.new("Frame")
    body.Name = "Body"
    body.Size = UDim2.new(1, 0, 0, 0)
    body.AutomaticSize = Enum.AutomaticSize.Y
    body.BackgroundTransparency = 1
    body.Position = UDim2.new(0, 0, 0, 50)
    body.Parent = main

    local bodyPad = Instance.new("UIPadding")
    bodyPad.PaddingLeft = UDim.new(0, 12)
    bodyPad.PaddingRight = UDim.new(0, 12)
    bodyPad.PaddingTop = UDim.new(0, 6)
    bodyPad.PaddingBottom = UDim.new(0, 12)
    bodyPad.Parent = body

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 8)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = body

    -- ---- Khối STAT ----
    local statPanel = Instance.new("Frame")
    statPanel.Size = UDim2.new(1, 0, 0, 0)
    statPanel.AutomaticSize = Enum.AutomaticSize.Y
    statPanel.BackgroundColor3 = COLORS.panel
    statPanel.BorderSizePixel = 0
    statPanel.LayoutOrder = 1
    statPanel.Parent = body
    corner(statPanel, 10)

    local statPad = Instance.new("UIPadding")
    statPad.PaddingLeft = UDim.new(0, 12)
    statPad.PaddingRight = UDim.new(0, 12)
    statPad.PaddingTop = UDim.new(0, 10)
    statPad.PaddingBottom = UDim.new(0, 10)
    statPad.Parent = statPanel

    -- Lưới NGANG: mỗi stat là 1 "chip" nhỏ (4 cột) -> gọn hơn nhiều so với 11 hàng dọc
    local statGrid = Instance.new("UIGridLayout")
    statGrid.CellSize = UDim2.new(0.32, 0, 0, 36)
    statGrid.CellPadding = UDim2.new(0.02, 0, 0, 5)
    statGrid.SortOrder = Enum.SortOrder.LayoutOrder
    statGrid.Parent = statPanel

    local statRowCount = 0
    local function addStatRow(key, label, color)
        statRowCount = statRowCount + 1
        local chip = Instance.new("Frame")
        chip.BackgroundColor3 = COLORS.panel2
        chip.BackgroundTransparency = 0.35
        chip.BorderSizePixel = 0
        chip.LayoutOrder = statRowCount
        chip.Parent = statPanel
        corner(chip, 7)

        local nameLbl = makeLabel(chip, label, UDim2.new(1, -12, 0, 13), UDim2.new(0, 6, 0, 3), COLORS.dim, false)
        nameLbl.TextSize = 10
        nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

        local valLbl = makeLabel(chip, "—", UDim2.new(1, -12, 0, 16), UDim2.new(0, 6, 0, 16), color or COLORS.text, true)
        valLbl.TextSize = 12
        valLbl.TextTruncate = Enum.TextTruncate.AtEnd

        statLabels[key] = valLbl
        return chip
    end

    addStatRow("uptime",  "⏱ Uptime",      COLORS.accent)
    addStatRow("zone",    "🗺 Zone Farm",   COLORS.text)
    addStatRow("rank",    "🏆 Rank",        COLORS.accent2)
    addStatRow("antiafk", "🛡 Anti-AFK",    COLORS.green)
    addStatRow("action",  "⚡ Đang làm gì",  COLORS.green)
    addStatRow("quest",   "📜 Quest",       COLORS.accent)
    addStatRow("coins",   "💰 Coins",       COLORS.accent2)
    addStatRow("diamonds","💎 Diamonds",    COLORS.accent)
    addStatRow("hatch",   "🐾 Hatch",       COLORS.text)
    addStatRow("area",    "🏠 Area",        COLORS.text)
    addStatRow("progress","📈 Tiến trình",   COLORS.dim)

    -- ---- Khối TOGGLE ----
    local togglePanel = Instance.new("Frame")
    togglePanel.Size = UDim2.new(1, 0, 0, 0)
    togglePanel.AutomaticSize = Enum.AutomaticSize.Y
    togglePanel.BackgroundColor3 = COLORS.panel
    togglePanel.BorderSizePixel = 0
    togglePanel.LayoutOrder = 2
    togglePanel.Parent = body
    corner(togglePanel, 10)

    local tPad = Instance.new("UIPadding")
    tPad.PaddingLeft = UDim.new(0, 12)
    tPad.PaddingRight = UDim.new(0, 12)
    tPad.PaddingTop = UDim.new(0, 10)
    tPad.PaddingBottom = UDim.new(0, 10)
    tPad.Parent = togglePanel

    local tTitle = makeLabel(togglePanel, "TÍNH NĂNG", UDim2.new(1, 0, 0, 18), UDim2.new(0, 0, 0, 0), COLORS.accent, true)
    tTitle.TextSize = 12

    local grid = Instance.new("Frame")
    grid.Size = UDim2.new(1, 0, 0, 0)
    grid.AutomaticSize = Enum.AutomaticSize.Y
    grid.BackgroundTransparency = 1
    grid.Position = UDim2.new(0, 0, 0, 24)
    grid.Parent = togglePanel

    local gridLayout = Instance.new("UIGridLayout")
    gridLayout.CellSize = UDim2.new(0.485, 0, 0, 30)
    gridLayout.CellPadding = UDim2.new(0.03, 0, 0, 6)
    gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
    gridLayout.Parent = grid

    local function addToggle(key, label, cfgKey)
        local btn = Instance.new("TextButton")
        btn.BackgroundColor3 = CONFIG[cfgKey] and COLORS.accent2 or COLORS.panel2
        btn.Text = (CONFIG[cfgKey] and "✓ " or "✕ ") .. label
        btn.Font = Enum.Font.GothamMedium
        btn.TextColor3 = COLORS.text
        btn.TextSize = 12
        btn.BorderSizePixel = 0
        btn.AutoButtonColor = false
        btn.TextTruncate = Enum.TextTruncate.AtEnd
        btn.Parent = grid
        corner(btn, 7)
        toggleButtons[key] = {btn = btn, cfgKey = cfgKey, label = label}
        btn.MouseButton1Click:Connect(function()
            CONFIG[cfgKey] = not CONFIG[cfgKey]
            btn.BackgroundColor3 = CONFIG[cfgKey] and COLORS.accent2 or COLORS.panel2
            btn.Text = (CONFIG[cfgKey] and "✓ " or "✕ ") .. label
        end)
    end

    addToggle("rank",    "Auto Rank",    "AutoRank")
    addToggle("farm",    "Auto Farm",    "AutoFarm")
    addToggle("tp",      "Auto Teleport","AutoTeleport")
    addToggle("buy",     "Auto Buy Area","AutoBuyArea")
    addToggle("hatch",   "Auto Hatch",   "AutoHatch")
    addToggle("boost",   "Auto Boost",   "AutoUseBoost")
    addToggle("fruit",   "Auto Fruit",   "AutoUseFruit")
    addToggle("flag",    "Auto Flag",    "AutoUseFlag")
    addToggle("potion",  "Auto Potion",  "AutoUsePotion")
    addToggle("antiafk", "Anti-AFK",     "AntiAFK")
    addToggle("lag",     "Lag Optimizer","LagOptimizer")
    addToggle("claim",   "Claim Reward", "AutoClaimRankReward")
    addToggle("allworld","Farm 4 World", "FarmAllWorlds")

    -- Hàng chọn World: W1 / W2 / W3 / W4
    local worldBtns = {}
    for w = 1, 4 do
        local wb = Instance.new("TextButton")
        wb.BackgroundColor3 = (STATE.currentWorld == w) and COLORS.accent or COLORS.panel2
        wb.Text = "W" .. w
        wb.Font = Enum.Font.GothamBold
        wb.TextColor3 = COLORS.text
        wb.TextSize = 12
        wb.BorderSizePixel = 0
        wb.AutoButtonColor = false
        wb.LayoutOrder = 100 + w
        wb.Parent = grid
        corner(wb, 7)
        worldBtns[w] = wb
        wb.MouseButton1Click:Connect(function()
            local ok = Teleport.toWorld(w)
            for i, b in ipairs(worldBtns) do
                b.BackgroundColor3 = (i == STATE.currentWorld) and COLORS.accent or COLORS.panel2
            end
            notify("HN KAITUN RANK",
                ok and ("Đã chuyển World " .. w) or ("World " .. w .. ": chưa mở khoá / không tìm thấy cổng"), 4)
        end)
    end

    GUI.worldBtns = worldBtns

    -- Nút Inspector: dump cấu trúc game thật (remotes, prompts, buttons, breakables)
    local inspectBtn = Instance.new("TextButton")
    inspectBtn.Size = UDim2.new(1, 0, 0, 26)
    inspectBtn.LayoutOrder = 200
    inspectBtn.BackgroundColor3 = COLORS.panel2
    inspectBtn.Text = "🔍 Inspector"
    inspectBtn.TextTruncate = Enum.TextTruncate.AtEnd
    inspectBtn.Font = Enum.Font.GothamMedium
    inspectBtn.TextColor3 = COLORS.accent
    inspectBtn.TextSize = 12
    inspectBtn.BorderSizePixel = 0
    inspectBtn.AutoButtonColor = false
    inspectBtn.Parent = grid
    corner(inspectBtn, 7)
    inspectBtn.MouseButton1Click:Connect(function()
        pcall(Inspector.show)
    end)

    -- Nút Test: kiểm tra nhanh script có "ăn" trên PS99 thật không
    local testBtn = Instance.new("TextButton")
    testBtn.Size = UDim2.new(1, 0, 0, 26)
    testBtn.LayoutOrder = 201
    testBtn.BackgroundColor3 = COLORS.panel2
    testBtn.Text = "🧪 Test remote"
    testBtn.TextTruncate = Enum.TextTruncate.AtEnd
    testBtn.Font = Enum.Font.GothamMedium
    testBtn.TextColor3 = COLORS.green
    testBtn.TextSize = 12
    testBtn.BorderSizePixel = 0
    testBtn.AutoButtonColor = false
    testBtn.Parent = grid
    corner(testBtn, 7)
    testBtn.MouseButton1Click:Connect(function()
        pcall(Diagnostics.run)
    end)

    -- Nút 📋 Dò: chỉ dò Quest/Breakable/HUD/Zone + panel có nút COPY
    local probeBtn = Instance.new("TextButton")
    probeBtn.Size = UDim2.new(1, 0, 0, 26)
    probeBtn.LayoutOrder = 202
    probeBtn.BackgroundColor3 = COLORS.panel2
    probeBtn.Text = "📋 Dò + Copy"
    probeBtn.TextTruncate = Enum.TextTruncate.AtEnd
    probeBtn.Font = Enum.Font.GothamMedium
    probeBtn.TextColor3 = COLORS.accent2
    probeBtn.TextSize = 12
    probeBtn.BorderSizePixel = 0
    probeBtn.AutoButtonColor = false
    probeBtn.Parent = grid
    corner(probeBtn, 7)
    probeBtn.MouseButton1Click:Connect(function()
        pcall(Diagnostics.showProbe)
    end)

    -- Minimize / close logic
    local minimized = false
    minBtn.MouseButton1Click:Connect(function()
        minimized = not minimized
        body.Visible = not minimized
        main.Size = minimized and UDim2.new(0, 660, 0, 46) or UDim2.new(0, 660, 0, 0)
        minBtn.Text = minimized and "+" or "—"
    end)
    closeBtn.MouseButton1Click:Connect(function()
        STATE.running = false
        sg:Destroy()
        notify("HN KAITUN RANK", "Đã dừng script.", 4)
    end)

    GUI.sg = sg
    GUI.main = main
    notify("HN KAITUN RANK", "Đã khởi động! Chúc bạn farm vui vẻ 🎉", 5)
end

-- Cập nhật GUI mỗi frame
function GUI.update()
    if not statLabels.uptime then return end
    local up = now() - STATE.startTime
    statLabels.uptime.Text = fmtUptime(up)
    -- đồng bộ tên zone với số zone (tránh hiện sai tên)
    local _, zsync = findZoneByNumber(STATE.currentZone)
    if zsync and STATE.currentZoneName ~= zsync.name then
        STATE.currentZoneName = zsync.name
    end
    statLabels.zone.Text = string.format("W%d • %s", STATE.currentWorld, STATE.currentZoneName)
    statLabels.action.Text = (STATE.breakInfo and STATE.breakInfo ~= "")
        and (tostring(STATE.action) .. " • " .. tostring(STATE.breakInfo))
        or tostring(STATE.action)
    statLabels.quest.Text = STATE.questText or "Đang đọc quest..."
    statLabels.rank.Text = string.format("%d • %s", STATE.rank, STATE.rankTitle)
    statLabels.coins.Text = fmtNum(STATE.coins)
    statLabels.diamonds.Text = fmtNum(STATE.diamonds)
    statLabels.hatch.Text = fmtNum(STATE.hatched)
    statLabels.area.Text = fmtNum(STATE.areasBought)
    statLabels.antiafk.Text = CONFIG.AntiAFK and "BẬT ✓" or "TẮT ✕"
    statLabels.antiafk.TextColor3 = CONFIG.AntiAFK and COLORS.green or COLORS.red
    local loopTxt
    if STATE.reachedEnd then
        loopTxt = " • FARM RANK"
    elseif CONFIG.FarmAllWorlds then
        loopTxt = " • vòng 4 world"
    else
        loopTxt = ""
    end
    statLabels.progress.Text = string.format("Zone %d/279%s • Farm %d lượt",
        STATE.currentZone, loopTxt, STATE.breakables)
    -- tô sáng nút World đang đứng
    if GUI.worldBtns then
        for i, b in ipairs(GUI.worldBtns) do
            b.BackgroundColor3 = (i == STATE.currentWorld) and COLORS.accent or COLORS.panel2
        end
    end
end

--============================================================================
-- 18. VÒNG LẶP CHÍNH
--============================================================================
local Main = {}

function Main.start()
    STATE.running = true
    STATE.startTime = now()

    -- khởi tạo dữ liệu ban đầu
    DataReader.getRank()
    DataReader.detectCurrentZone()
    local _, curZoneData = findZoneByNumber(STATE.currentZone)
    if curZoneData then
        STATE.currentZoneName = curZoneData.name
    end

    -- Chỉ sang StartWorld nếu world đang đứng KHÁC StartWorld.
    -- (Nếu acc đã đứng sẵn trong W4 thì giữ nguyên zone hiện tại, không kéo về Fantasy Spawn.)
    if CONFIG.StartWorld and CONFIG.StartWorld > 1 and STATE.currentWorld ~= CONFIG.StartWorld then
        task.spawn(function()
            task.wait(2)
            pcall(function() Teleport.toWorld(CONFIG.StartWorld) end)
        end)
    end
    STATE.zoneEnteredAt = now()

    -- bật anti-afk & lag optimizer
    AntiAFK.start()
    if CONFIG.LagOptimizer then
        task.spawn(function() task.wait(2); LagOptimizer.apply() end)
    end

    -- vòng lặp chính
    task.spawn(function()
        local lastFarm = 0
        local lastQuest = 0
        local lastDetect = 0
        local lastProgress = 0

        while STATE.running do
            local t = now()

            -- cập nhật rank & zone mỗi 3s
            if t - lastDetect >= 3 then
                lastDetect = t
                pcall(DataReader.getRank)
                pcall(DataReader.getCurrency)
                pcall(DataReader.detectCurrentZone)
            end

            -- farm liên tục
            if t - lastFarm >= CONFIG.FarmInterval then
                lastFarm = t
                pcall(Farmer.tick)
            end

            -- quest engine mỗi QuestInterval
            if t - lastQuest >= CONFIG.QuestInterval then
                lastQuest = t
                pcall(QuestEngine.tick)
            end

            -- hatch & use item (đã có interval riêng bên trong)
            pcall(Hatcher.tick)
            pcall(ItemUser.tick)

            -- tiến trình world
            if t - lastProgress >= 5 then
                lastProgress = t
                pcall(Progression.tick)
            end

            RunService.RenderStepped:Wait()
        end
    end)

    -- vòng lặp cập nhật GUI
    task.spawn(function()
        while STATE.running do
            pcall(GUI.update)
            task.wait(0.2)
        end
    end)
end

--============================================================================
-- 19. KHỞI CHẠY
--============================================================================
local ok, err = pcall(function()
    GUI.build()
    Main.start()
end)

if not ok then
    warn("[HN KAITUN RANK] Lỗi khởi chạy: " .. tostring(err))
    notify("HN KAITUN RANK", "Lỗi: " .. tostring(err), 6)
end
