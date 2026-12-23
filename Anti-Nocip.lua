local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

-- Core character parts that must stay collidable
local REQUIRED_COLLIDE_PARTS = {
	"HumanoidRootPart",
	"Torso",
	"UpperTorso",
	"LowerTorso",
}

local function hasInvalidCharacterCollide(character)
	for _, partName in ipairs(REQUIRED_COLLIDE_PARTS) do
		local part = character:FindFirstChild(partName)
		if part and part:IsA("BasePart") and part.CanCollide == false then
			return true
		end
	end
	return false
end

local function passedThroughSolidWall(startPos, endPos, rayParams)
	local direction = endPos - startPos
	if direction.Magnitude < 0.05 then
		return false
	end

	local result = workspace:Raycast(startPos, direction, rayParams)
	if result and result.Instance then
		local hitPart = result.Instance
		-- Hit validation: only flag if the hit part is solid/collidable
		if hitPart:IsA("BasePart") and hitPart.CanCollide == true then
			return true
		end
	end

	return false
end

local function isOverlappingNonCollidable(hitbox, overlapParams)
	local overlappingParts = workspace:GetPartsInPart(hitbox, overlapParams)
	for _, part in ipairs(overlappingParts) do
		if part:IsA("BasePart") and part.CanCollide == false then
			return true
		end
	end
	return false
end

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(character)
		local rootPart = character:WaitForChild("HumanoidRootPart")
		local humanoid = character:WaitForChild("Humanoid")

		-- 1. Create the 1x1 invisible hitbox named "callT"
		local hitbox = Instance.new("Part")
		hitbox.Name = "callT"
		hitbox.Size = Vector3.new(1, 1, 1)
		hitbox.Transparency = 1
		hitbox.CanCollide = false -- Does not interfere with normal movement
		hitbox.CanQuery = true    -- Required for GetPartsInPart
		hitbox.Massless = true
		hitbox.CFrame = rootPart.CFrame
		hitbox.Parent = character

		-- 2. Weld it inside the HumanoidRootPart
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = rootPart
		weld.Part1 = hitbox
		weld.Parent = hitbox

		-- 3. Configure shared filter params (excludes the character and callT)
		local filterList = { character }

		local overlapParams = OverlapParams.new()
		overlapParams.FilterType = Enum.RaycastFilterType.Exclude
		overlapParams.FilterDescendantsInstances = filterList

		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.IgnoreWater = true
		rayParams.FilterDescendantsInstances = filterList

		local lastSafeCFrame = rootPart.CFrame
		local connection

		-- 4. Run all three checks every Heartbeat
		connection = RunService.Heartbeat:Connect(function()
			if not character.Parent or not rootPart.Parent or not hitbox.Parent or humanoid.Health <= 0 then
				if not character.Parent or not rootPart.Parent or not hitbox.Parent then
					connection:Disconnect()
				end
				return
			end

			local currentCFrame = rootPart.CFrame

			local tamperedCollide = hasInvalidCharacterCollide(character)
			local hitNonCollidable = isOverlappingNonCollidable(hitbox, overlapParams)
			local clippedWall = passedThroughSolidWall(lastSafeCFrame.Position, currentCFrame.Position, rayParams)

			if tamperedCollide or hitNonCollidable or clippedWall then
				-- Rubberband back and zero out velocity
				rootPart.AssemblyLinearVelocity = Vector3.zero
				rootPart.AssemblyAngularVelocity = Vector3.zero
				rootPart.CFrame = lastSafeCFrame
			else
				-- Only update safe position when all checks pass
				lastSafeCFrame = currentCFrame
			end
		end)
	end)
end)
