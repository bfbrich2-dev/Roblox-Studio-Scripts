--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RedeemEvent = ReplicatedStorage:WaitForChild("RedeemCodeEvent")

local button = script.Parent :: TextButton
local textBox = button.Parent:WaitForChild("CodeBox") :: TextBox
local busy = false

button.MouseButton1Click:Connect(function()
	if busy or textBox.Text == "" then
		return
	end

	busy = true
	RedeemEvent:FireServer(textBox.Text)
	task.wait(0.5)
	busy = false
end)

RedeemEvent.OnClientEvent:Connect(function(success: boolean, message: string)
	textBox.Text = ""
	textBox.PlaceholderText = message
	button.BackgroundColor3 = if success then Color3.fromRGB(70, 200, 100) else Color3.fromRGB(220, 70, 70)

	task.wait(1.5)
	textBox.PlaceholderText = "Enter code..."
	button.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
end)
