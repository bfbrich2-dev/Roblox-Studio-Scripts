--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local MainStore = DataStoreService:GetDataStore("MainPlayerStore_1")

export type PlayerData = {
	Cash: number,
	Level: number,
	Items: { string },
}

local DefaultData: PlayerData = {
	Cash = 50,
	Level = 1,
	Items = {},
}

local DataHandler = {}
local LoadedProfiles: { [number]: PlayerData } = {}

local function cloneTable(tbl: any): any
	if type(tbl) ~= "table" then
		return tbl
	end

	local result = {}
	for key, val in pairs(tbl) do
		result[key] = cloneTable(val)
	end
	return result
end

function DataHandler.Load(player: Player): PlayerData?
	local userKey = "User_" .. player.UserId
	local ok, saved = pcall(function()
		return MainStore:GetAsync(userKey)
	end)

	if not ok then
		player:Kick("Failed to load your data, please rejoin.")
		return nil
	end

	local data: PlayerData = cloneTable(DefaultData)
	if type(saved) == "table" then
		for key, val in pairs(saved) do
			if (data :: any)[key] ~= nil then
				(data :: any)[key] = val
			end
		end
	end

	LoadedProfiles[player.UserId] = data
	return data
end

function DataHandler.Save(player: Player): boolean
	local data = LoadedProfiles[player.UserId]
	if not data then
		return false
	end

	local userKey = "User_" .. player.UserId
	local ok = pcall(function()
		MainStore:UpdateAsync(userKey, function()
			return data
		end)
	end)

	return ok
end

function DataHandler.Get(player: Player): PlayerData?
	return LoadedProfiles[player.UserId]
end

Players.PlayerAdded:Connect(function(player: Player)
	local data = DataHandler.Load(player)
	if not data then
		return
	end

	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	stats.Parent = player

	local cash = Instance.new("IntValue")
	cash.Name = "Cash"
	cash.Value = data.Cash
	cash.Parent = stats

	cash.Changed:Connect(function(newVal: number)
		data.Cash = newVal
	end)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	DataHandler.Save(player)
	LoadedProfiles[player.UserId] = nil
end)

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(DataHandler.Save, player)
	end
	task.wait(2)
end)

return DataHandler
