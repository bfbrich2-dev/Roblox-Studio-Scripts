--!strict

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RedeemEvent = ReplicatedStorage:WaitForChild("RedeemCodeEvent")

export type CodeReward = {
	Cash: number,
	ExpiresAt: number?, -- Unix timestamp (необязательно)
}

local ACTIVE_CODES: { [string]: CodeReward } = {
	RELEASE2027 = { Cash = 250 },
	FREE500 = { Cash = 500 },
}

local WEBHOOK_URL = "" -- Вставить URL вебхука Discord (или оставить пустым)

local CodeService = {}
local RedeemedHistory: { [number]: { [string]: boolean } } = {}

local function sendDiscordLog(player: Player, code: string, reward: number)
	if WEBHOOK_URL == "" then
		return
	end

	local payload = HttpService:JSONEncode({
		embeds = {
			{
				title = "Promo Code Redeemed",
				color = 5763719,
				fields = {
					{ name = "Player", value = `{player.Name} ({player.UserId})`, inline = true },
					{ name = "Code", value = code, inline = true },
					{ name = "Reward", value = `+{reward} Cash`, inline = true },
				},
			},
		},
	})

	pcall(function()
		HttpService:PostAsync(WEBHOOK_URL, payload, Enum.HttpContentType.ApplicationJson)
	end)
end

function CodeService.Redeem(player: Player, rawCode: string): (boolean, string)
	if type(rawCode) ~= "string" then
		return false, "Invalid input"
	end

	local code = string.upper(string.gsub(rawCode, "%s+", ""))
	local rewardData = ACTIVE_CODES[code]

	if not rewardData then
		return false, "Code does not exist"
	end

	if rewardData.ExpiresAt and os.time() > rewardData.ExpiresAt then
		return false, "Code has expired"
	end

	RedeemedHistory[player.UserId] = RedeemedHistory[player.UserId] or {}
	if RedeemedHistory[player.UserId][code] then
		return false, "Already redeemed"
	end

	RedeemedHistory[player.UserId][code] = true

	local currentCash = (player:GetAttribute("Cash") :: number?) or 0
	player:SetAttribute("Cash", currentCash + rewardData.Cash)

	task.spawn(sendDiscordLog, player, code, rewardData.Cash)

	return true, `+{rewardData.Cash} Cash!`
end

RedeemEvent.OnServerEvent:Connect(function(player: Player, inputCode: unknown)
	if type(inputCode) ~= "string" or #inputCode > 32 then
		return
	end

	local success, message = CodeService.Redeem(player, inputCode)
	RedeemEvent:FireClient(player, success, message)
end)

return CodeService
