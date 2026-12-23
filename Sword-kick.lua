local Players = game:GetService("Players")
local TARGET_TOOL = "Sword"

local function watchInventory(player: Player)
	local function onAdded(child: Instance)
		if child:IsA("Tool") and child.Name == TARGET_TOOL then
			print(player.Name, "picked up or equipped", child.Name)
		end
	end

	local backpack = player:WaitForChild("Backpack")
	backpack.ChildAdded:Connect(onAdded)

	player.CharacterAdded:Connect(function(character)
		character.ChildAdded:Connect(onAdded)
		for _, item in ipairs(character:GetChildren()) do
			onAdded(item)
		end
	end)

	if player.Character then
		player.Character.ChildAdded:Connect(onAdded)
	end
end

Players.PlayerAdded:Connect(watchInventory)
for _, player in ipairs(Players:GetPlayers()) do
	watchInventory(player)
end
