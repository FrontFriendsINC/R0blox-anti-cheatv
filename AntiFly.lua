local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local RAY_DEPTH = 4.5
local MAX_AIR_TIME = 1.8
local STRIKE_LIMIT = 3
local SUPPRESS_DURATION = 2.0 -- Seconds the server locks physics ownership

local state = {}

local function isGrounded(character, root)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true

	local offsets = {
		Vector3.zero,
		Vector3.new(1.2, 0, 0),
		Vector3.new(-1.2, 0, 0),
		Vector3.new(0, 0, 1.2),
		Vector3.new(0, 0, -1.2),
	}

	for _, offset in ipairs(offsets) do
		if workspace:Raycast(root.Position + offset, Vector3.new(0, -RAY_DEPTH, 0), params) then
			return true
		end
	end
	return false
end

local function forceUnfly(player, character, humanoid, root, s)
	-- 1. Strip any replicated flight movers
	for _, obj in ipairs(character:GetDescendants()) do
		if obj:IsA("BodyMover")
			or obj:IsA("LinearVelocity")
			or obj:IsA("AlignPosition")
			or obj:IsA("VectorForce")
		then
			obj:Destroy()
		end
	end

	-- 2. Break fly/hover humanoid states
	humanoid.PlatformStand = false
	humanoid.Sit = false
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)

	-- 3. Take server physics ownership briefly so client fly loops fail
	if root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(nil)
	end

	-- 4. Zero velocity and snap back to last grounded spot
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	character:PivotTo(s.safeCFrame)

	s.suppressUntil = os.clock() + SUPPRESS_DURATION
end

RunService.Heartbeat:Connect(function()
	local now = os.clock()

	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")

		if humanoid and root and humanoid.Health > 0 then
			local s = state[player]
			if not s then
				s = {
					lastGround = now,
					safeCFrame = root.CFrame,
					strikes = 0,
					suppressUntil = 0,
				}
				state[player] = s
			end

			-- Restore normal player physics ownership once suppression ends
			if s.suppressUntil > 0 and now >= s.suppressUntil then
				s.suppressUntil = 0
				if root:CanSetNetworkOwnership() then
					root:SetNetworkOwner(player)
				end
			end

			-- Keep fighting flight states while suppressed
			if now < s.suppressUntil then
				humanoid.PlatformStand = false
				if humanoid:GetState() == Enum.HumanoidStateType.Physics then
					humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
				end
			end

			local exempt = humanoid.SeatPart ~= nil
				or humanoid:GetState() == Enum.HumanoidStateType.Climbing
				or humanoid:GetState() == Enum.HumanoidStateType.Swimming
				or char:GetAttribute("AllowFlight") == true

			if exempt then
				s.lastGround = now
				s.strikes = 0
			elseif isGrounded(char, root) then
				s.lastGround = now
				s.safeCFrame = root.CFrame
				s.strikes = math.max(0, s.strikes - 1)
			else
				local airborneFor = now - s.lastGround
				local vy = root.AssemblyLinearVelocity.Y

				-- Hovering, climbing air, or failing to fall normally
				if airborneFor > MAX_AIR_TIME and vy > -10 then
					s.strikes += 1
					if s.strikes >= STRIKE_LIMIT then
						forceUnfly(player, char, humanoid, root, s)
						s.strikes = 0
						s.lastGround = now
					end
				end
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	state[player] = nil
end)
