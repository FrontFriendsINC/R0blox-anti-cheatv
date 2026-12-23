local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

-- Configuration
local MAX_WALKSPEED = 16       -- Your game's default WalkSpeed
local BUFFER_MULTIPLIER = 1.45 -- Allows for normal network lag/ping spikes (45% leeway)
local TELEPORT_THRESHOLD = 60  -- Ignore massive sudden jumps (e.g., respawning or legitimate game teleports)
local RESET_SPEED_ON_FLAG = true

local playerData = {}

local function setupCharacter(player, character)
	local hrp = character:WaitForChild("HumanoidRootPart", 5)
	local humanoid = character:WaitForChild("Humanoid", 5)
	if not hrp or not humanoid then return end

	playerData[player.UserId] = {
		lastValidCFrame = hrp.CFrame,
		lastCheckTime = os.clock(),
		strikes = 0
	}
end

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(character)
		setupCharacter(player, character)
	end)
end)

Players.PlayerRemoving:Connect(function(player)
	playerData[player.UserId] = nil
end)

RunService.Heartbeat:Connect(function()
	local now = os.clock()

	for _, player in ipairs(Players:GetPlayers()) do
		local data = playerData[player.UserId]
		local character = player.Character
		if not data or not character then continue end

		local hrp = character:FindFirstChild("HumanoidRootPart")
		local humanoid = character:FindFirstChild("Humanoid")
		if not hrp or not humanoid or humanoid.Health <= 0 then continue end

		-- Skip check if the player is seated (vehicles/chairs move independently)
		if humanoid.Sit then
			data.lastValidCFrame = hrp.CFrame
			data.lastCheckTime = now
			continue
		end

		local deltaTime = now - data.lastCheckTime
		if deltaTime < 0.1 then continue end -- Check every ~0.1 seconds to smooth out packet jitter

		local currentPos = hrp.Position
		local lastPos = data.lastValidCFrame.Position

		-- Measure only horizontal (X, Z) distance so falling/jumping doesn't trigger false flags
		local horizontalDist = (Vector3.new(currentPos.X, 0, currentPos.Z) - Vector3.new(lastPos.X, 0, lastPos.Z)).Magnitude
		local currentSpeed = horizontalDist / deltaTime

		-- Use the server's authoritative WalkSpeed in case your game has sprint/powerup scripts
		local allowedSpeed = math.max(humanoid.WalkSpeed, MAX_WALKSPEED) * BUFFER_MULTIPLIER

		if horizontalDist > TELEPORT_THRESHOLD then
			-- Likely a legitimate server-side teleport or spawn; update baseline
			data.lastValidCFrame = hrp.CFrame
		elseif currentSpeed > allowedSpeed then
			-- Speed exploit / TPWalk detected: perform lagback
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = data.lastValidCFrame

			-- Force WalkSpeed back to normal in case a server-accessible value was altered
			if RESET_SPEED_ON_FLAG and humanoid.WalkSpeed > MAX_WALKSPEED then
				humanoid.WalkSpeed = MAX_WALKSPEED
			end
		else
			-- Movement is valid; update safe fallback position
			data.lastValidCFrame = hrp.CFrame
		end

		data.lastCheckTime = now
	end
end)
