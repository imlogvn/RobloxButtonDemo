------------------------
-- SERVICES
------------------------
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

------------------------
-- FOLDERS & OBJECTS
------------------------
local Workspace = workspace
local PadsFolder = Workspace:WaitForChild("Pads")
local StartPad = Workspace:WaitForChild("Pad")
local GoalDoor = Workspace:WaitForChild("Goal Door")
local OrderFolder = Workspace:WaitForChild("Order")

------------------------
-- SETTINGS
------------------------
local SETTINGS = {
	TimeLimit = 100, -- seconds
	ResetDelay = 5, -- seconds after success
	DefaultPadColor = Color3.fromRGB(163, 162, 165),
	ActivatedTransparency = 1,
	DoorTweenTime = 1,
	EnableSounds = true,
	EnableParticles = true,
}

local COLOR_PALETTE = {
	Color3.fromRGB(255, 60, 60),   -- Red
	Color3.fromRGB(60, 180, 75),   -- Green
	Color3.fromRGB(0, 130, 200),   -- Blue
	Color3.fromRGB(245, 130, 48),  -- Orange
	Color3.fromRGB(40, 8, 50),  -- Purple
	Color3.fromRGB(70, 240, 240),  -- Cyan
	Color3.fromRGB(255, 0, 251),  -- Pink
	Color3.fromRGB(210, 245, 60),  -- Lime
	Color3.fromRGB(250, 190, 212), -- Light Pink
	Color3.fromRGB(0, 128, 128),   -- Teal
}

------------------------
-- STATE VARIABLES
------------------------
local GameState = {
	InProgress = false,
	Timer = 0,
	PadsTouched = 0,
	CurrentIndex = 1,
	PadCount = #PadsFolder:GetChildren(),
}

------------------------
-- TWEENS
------------------------
local OpenTween = TweenService:Create(
	GoalDoor.Door,
	TweenInfo.new(
		SETTINGS.DoorTweenTime,
		Enum.EasingStyle.Linear,
		Enum.EasingDirection.In
	),
	{
		Size = GoalDoor.Open.Size,
		Position = GoalDoor.Open.Position
	}
)

local CloseTween = TweenService:Create(
	GoalDoor.Door,
	TweenInfo.new(
		SETTINGS.DoorTweenTime,
		Enum.EasingStyle.Linear,
		Enum.EasingDirection.In
	),
	{
		Size = GoalDoor.Closed.Size,
		Position = GoalDoor.Closed.Position
	}
)

------------------------
-- UTILITY FUNCTIONS
------------------------

local function GetRandomColors(count)
	assert(count <= #COLOR_PALETTE, "Not enough colors in palette!")

	-- Copy palette so we don’t modify original
	local pool = table.clone(COLOR_PALETTE)
	local selected = {}

	for i = 1, count do
		local index = math.random(1, #pool)
		table.insert(selected, pool[index])
		table.remove(pool, index)
	end

	return selected
end

local function ShuffleTable(tbl)
	for i = #tbl, 2, -1 do
		local j = math.random(1, i)
		tbl[i], tbl[j] = tbl[j], tbl[i]
	end
end

local function ClearFolder(folder)
	for _, obj in ipairs(folder:GetChildren()) do
		obj:Destroy()
	end
end

------------------------
-- VISUAL / FX
------------------------
local function PlayPadEffect(pad)
	if not SETTINGS.EnableParticles then return end

	local particle = Instance.new("ParticleEmitter")
	particle.Rate = 50
	particle.Lifetime = NumberRange.new(0.5)
	particle.Speed = NumberRange.new(2)
	particle.Parent = pad

	Debris:AddItem(particle, 0.6)
end

local function PlayDoorSound()
	if not SETTINGS.EnableSounds then return end

	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://9118828562" -- example
	sound.Volume = 1
	sound.Parent = GoalDoor.Door
	sound:Play()

	Debris:AddItem(sound, 3)
end

------------------------
-- PUZZLE GENERATION
------------------------
local function GeneratePuzzle()
	ClearFolder(OrderFolder)

	local pads = PadsFolder:GetChildren()
	local colors = GetRandomColors(#pads)

	for i, pad in ipairs(pads) do
		pad.Color = colors[i]
	end

	local order = {}
	for i = 1, #pads do
		order[i] = i
	end

	ShuffleTable(order)

	for i, padIndex in ipairs(order) do -- ex. i=1 padIndex=3
		GoalDoor[i].Color = workspace.Pads[padIndex].Color
		local value = Instance.new("NumberValue")
		value.Name = tostring(i)
		value.Value = padIndex
		value.Parent = OrderFolder
	end
end

------------------------
-- RESET FUNCTION
------------------------
local function ResetGame()
	GameState.InProgress = false
	GameState.Timer = 0
	GameState.PadsTouched = 0
	GameState.CurrentIndex = 1

	StartPad.Transparency = 0
	CloseTween:Play()

	for _, pad in ipairs(PadsFolder:GetChildren()) do
		pad.Transparency = 0
		pad.Color = SETTINGS.DefaultPadColor

		if pad:FindFirstChild("HasTouched") then
			pad.HasTouched:Destroy()
		end
	end

	for _, part in ipairs(GoalDoor:GetChildren()) do
		if part:IsA("BasePart") then
			part.Color = SETTINGS.DefaultPadColor
		end
	end

	ClearFolder(OrderFolder)
end

------------------------
-- GAME START
------------------------
local function StartGame()
	if GameState.InProgress then 
		return 
	end

	GameState.InProgress = true
	GameState.Timer = SETTINGS.TimeLimit
	GameState.PadsTouched = 0
	GameState.CurrentIndex = 1

	StartPad.Transparency = 1
	GeneratePuzzle()

	task.spawn(function()
		while GameState.Timer > 0 and GameState.InProgress do
			task.wait(1)
			GameState.Timer -= 1

			if GameState.PadsTouched >= GameState.PadCount then
				GameState.Timer = 0
				PlayDoorSound()
				OpenTween:Play()
				task.wait(SETTINGS.ResetDelay)
				ResetGame()
				return
			end
		end

		ResetGame()
	end)
end

------------------------
-- PAD TOUCH HANDLING
------------------------
for _, pad in ipairs(PadsFolder:GetChildren()) do
	pad.Touched:Connect(function(hit)
		if not GameState.InProgress then return end
		if pad:FindFirstChild("HasTouched") then return end

		local humanoid = hit.Parent:FindFirstChild("Humanoid")
		if not humanoid then return end

		local orderValue = OrderFolder:FindFirstChild(tostring(GameState.CurrentIndex))
		if not orderValue then return end

		if tonumber(pad.Name) == orderValue.Value then
			GameState.PadsTouched += 1
			GameState.CurrentIndex += 1

			pad.Transparency = SETTINGS.ActivatedTransparency
			PlayPadEffect(pad)

			local tag = Instance.new("BoolValue")
			tag.Name = "HasTouched"
			tag.Parent = pad
		end
	end)
end

------------------------
-- START PAD
------------------------
StartPad.Touched:Connect(function(hit)
	if hit.Parent:FindFirstChild("Humanoid") then
		StartGame()
	end
end)

------------------------
-- GUI TIMER UPDATE
------------------------
RunService.Heartbeat:Connect(function()
	if StartPad:FindFirstChild("BillboardGui") then
		local label = StartPad.BillboardGui:FindFirstChild("TextLabel")
		if label then
			if GameState.InProgress == true then
				label.Text = tostring(GameState.Timer)
			else
				label.Text = "BEGIN HERE"
			end
		end
	end
end)
