--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local DataStore = DataStoreService:GetDataStore("PlayerData_v1")

-- basic settings for retries and daily rewards
local RETRIES = 3
local RETRY_WAIT = 1.5
local SAVE_LOOP_TIME = 180
local DAY_SECONDS = 86400
local BASE_DAILY_COINS = 250

export type ItemData = {
	Name: string,
	Count: number,
	Equipped: boolean,
}

export type PlayerSave = {
	Coins: number,
	Gems: number,
	Level: number,
	Exp: number,
	LastDaily: number,
	Streak: number,
	Inventory: { [string]: ItemData },
	UsedCodes: { [string]: boolean },
}

-- default stats for new players
local DEFAULT_SAVE: PlayerSave = {
	Coins = 100,
	Gems = 10,
	Level = 1,
	Exp = 0,
	LastDaily = 0,
	Streak = 0,
	Inventory = {},
	UsedCodes = {},
}

local DataManager = {}
local Profiles: { [number]: PlayerSave } = {}
local BusyUsers: { [number]: boolean } = {}

-- copies tables so players dont share the same table
local function copyTable<T>(tbl: T): T
	if type(tbl) ~= "table" then
		return tbl
	end

	local newTbl = {}
	for k, v in pairs(tbl :: any) do
		newTbl[k] = copyTable(v)
	end

	return (newTbl :: any) :: T
end

-- fills in missing data if i add new stats later
local function fixOldData(saved: any): PlayerSave
	local fixed: PlayerSave = copyTable(DEFAULT_SAVE)
	if type(saved) ~= "table" then
		return fixed
	end

	for k, defaultVal in pairs(DEFAULT_SAVE :: any) do
		local val = saved[k]
		if val ~= nil and type(val) == type(defaultVal) then
			if type(defaultVal) == "table" then
				(fixed :: any)[k] = copyTable(val)
			else
				(fixed :: any)[k] = val
			end
		end
	end

	return fixed
end

-- updates attributes and leaderstats when values change
local function updateStats(player: Player, data: PlayerSave)
	player:SetAttribute("Coins", data.Coins)
	player:SetAttribute("Gems", data.Gems)
	player:SetAttribute("Level", data.Level)

	local statsFolder = player:FindFirstChild("leaderstats")
	if not statsFolder then
		return
	end

	local coinsVal = statsFolder:FindFirstChild("Coins")
	if coinsVal and coinsVal:IsA("IntValue") then
		coinsVal.Value = data.Coins
	end

	local levelVal = statsFolder:FindFirstChild("Level")
	if levelVal and levelVal:IsA("IntValue") then
		levelVal.Value = data.Level
	end
end

-- creates the leaderstats folder when player joins
local function makeLeaderstats(player: Player, data: PlayerSave)
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	folder.Parent = player

	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Value = data.Coins
	coins.Parent = folder

	local level = Instance.new("IntValue")
	level.Name = "Level"
	level.Value = data.Level
	level.Parent = folder
end

-- loads player data with pcall and retry loop
function DataManager.LoadData(player: Player): PlayerSave?
	local id = player.UserId
	if BusyUsers[id] then
		return nil
	end

	BusyUsers[id] = true
	local key = "Player_" .. tostring(id)
	local rawData: any = nil
	local success = false

	for i = 1, RETRIES do
		local ok, res = pcall(function()
			return DataStore:GetAsync(key)
		end)

		if ok then
			rawData = res
			success = true
			break
		end

		if i < RETRIES then
			task.wait(RETRY_WAIT * i)
		end
	end

	BusyUsers[id] = nil

	-- kick player if datastore is down so they dont lose progress
	if not success then
		player:Kick("Data failed to load, please rejoin.")
		return nil
	end

	if not player:IsDescendantOf(Players) then
		return nil
	end

	local profile = fixOldData(rawData)
	Profiles[id] = profile
	makeLeaderstats(player, profile)
	updateStats(player, profile)

	return profile
end

-- saves player data safely using UpdateAsync
function DataManager.SaveData(player: Player): boolean
	local id = player.UserId
	local profile = Profiles[id]
	if not profile or BusyUsers[id] then
		return false
	end

	BusyUsers[id] = true
	local key = "Player_" .. tostring(id)
	local saved = false

	for i = 1, RETRIES do
		local ok = pcall(function()
			DataStore:UpdateAsync(key, function()
				return profile
			end)
		end)

		if ok then
			saved = true
			break
		end

		if i < RETRIES then
			task.wait(RETRY_WAIT * i)
		end
	end

	BusyUsers[id] = nil
	return saved
end

-- gets current player profile for other scripts
function DataManager.GetData(player: Player): PlayerSave?
	return Profiles[player.UserId]
end

-- adds or removes coins/gems and checks if player has enough
function DataManager.ChangeCurrency(player: Player, kind: "Coins" | "Gems", amount: number): boolean
	local profile = Profiles[player.UserId]
	if not profile or type(amount) ~= "number" then
		return false
	end

	local newTotal = math.floor(profile[kind] + amount)
	if newTotal < 0 then
		return false
	end

	profile[kind] = newTotal
	updateStats(player, profile)
	return true
end

-- adds exp and handles level ups
function DataManager.GiveExp(player: Player, amount: number): boolean
	local profile = Profiles[player.UserId]
	if not profile or amount <= 0 then
		return false
	end

	profile.Exp += math.floor(amount)
	local needed = profile.Level * 100

	while profile.Exp >= needed do
		profile.Exp -= needed
		profile.Level += 1
		needed = profile.Level * 100
	end

	updateStats(player, profile)
	return true
end

-- adds an item to inventory or increases its count
function DataManager.GiveItem(player: Player, itemName: string, count: number): boolean
	local profile = Profiles[player.UserId]
	if not profile or itemName == "" or count <= 0 then
		return false
	end

	local item = profile.Inventory[itemName]
	if item then
		item.Count += math.floor(count)
	else
		profile.Inventory[itemName] = {
			Name = itemName,
			Count = math.floor(count),
			Equipped = false,
		}
	end

	return true
end

-- removes items from inventory when used or sold
function DataManager.TakeItem(player: Player, itemName: string, count: number): boolean
	local profile = Profiles[player.UserId]
	if not profile or count <= 0 then
		return false
	end

	local item = profile.Inventory[itemName]
	if not item or item.Count < count then
		return false
	end

	item.Count -= math.floor(count)
	if item.Count <= 0 then
		profile.Inventory[itemName] = nil
	end

	return true
end

-- daily reward logic with login streak bonus
function DataManager.ClaimDaily(player: Player): (boolean, string)
	local profile = Profiles[player.UserId]
	if not profile then
		return false, "Data not loaded"
	end

	local now = os.time()
	local diff = now - profile.LastDaily

	if diff < DAY_SECONDS then
		local left = DAY_SECONDS - diff
		return false, "Wait " .. tostring(left) .. "s"
	end

	if diff <= DAY_SECONDS * 2 and profile.LastDaily > 0 then
		profile.Streak += 1
	else
		profile.Streak = 1
	end

	local streakBonus = math.min(profile.Streak * 50, 500)
	local totalCoins = BASE_DAILY_COINS + streakBonus

	profile.LastDaily = now
	profile.Coins += totalCoins
	updateStats(player, profile)

	return true, "Got " .. tostring(totalCoins) .. " coins!"
end

-- load and save when players join or leave
Players.PlayerAdded:Connect(function(player: Player)
	DataManager.LoadData(player)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	DataManager.SaveData(player)
	Profiles[player.UserId] = nil
	BusyUsers[player.UserId] = nil
end)

-- auto-save loop every 3 minutes
task.spawn(function()
	while true do
		task.wait(SAVE_LOOP_TIME)
		for _, player in ipairs(Players:GetPlayers()) do
			task.spawn(DataManager.SaveData, player)
		end
	end
end)

-- save everyone before server closes
game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(DataManager.SaveData, player)
	end
	task.wait(2.5)
end)

return DataManager
