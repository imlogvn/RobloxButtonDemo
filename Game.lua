------------------------
-- SERVICES
------------------------
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")

------------------------
-- OBJECTS
------------------------
local Workspace = workspace
local StartPad = Workspace:WaitForChild("Pad")
local GoalDoor = Workspace:WaitForChild("Goal Door")
local OrderFolder = Workspace:WaitForChild("Order")

------------------------
-- SETTINGS
------------------------
local SETTINGS = table.freeze({
	TimeLimit = 100,
	ResetDelay = 5,
	DefaultPadColor = Color3.fromRGB(163,162,165),
	ActivatedTransparency = 1,
	DoorTweenTime = 1,
	EnableSounds = true,
	EnableParticles = true,
})

local COLOR_PALETTE = {
	Color3.fromRGB(255,60,60),
	Color3.fromRGB(60,180,75),
	Color3.fromRGB(0,130,200),
	Color3.fromRGB(245,130,48),
	Color3.fromRGB(40,8,50),
	Color3.fromRGB(70,240,240),
	Color3.fromRGB(255,0,251),
	Color3.fromRGB(210,245,60),
	Color3.fromRGB(250,190,212),
	Color3.fromRGB(0,128,128),
}

------------------------
-- STATE
------------------------
local GameState = {
	InProgress = false,
	Timer = 0,
	PadsTouched = 0,
	CurrentIndex = 1,
}

local RNG = Random.new()

------------------------
-- COLLISION GROUPS (ADVANCED)
------------------------
pcall(function()
	PhysicsService:CreateCollisionGroup("Players")
	PhysicsService:CreateCollisionGroup("PuzzlePads")
end)

PhysicsService:CollisionGroupSetCollidable("Players", "PuzzlePads", true)
PhysicsService:CollisionGroupSetCollidable("PuzzlePads", "PuzzlePads", false)

------------------------
-- GET SORTED PADS
------------------------
local function GetSortedPads()
	local pads = CollectionService:GetTagged("PuzzlePad")

	table.sort(pads, function(a, b)
		return (tonumber(a.Name) or 0) < (tonumber(b.Name) or 0)
	end)

	return pads
end

------------------------
-- TWEENS
------------------------
local DoorTweenInfo = TweenInfo.new(
	SETTINGS.DoorTweenTime,
	Enum.EasingStyle.Linear,
	Enum.EasingDirection.In
)

local OpenTween = TweenService:Create(GoalDoor.Door, DoorTweenInfo, {
	Size = GoalDoor.Open.Size,
	Position = GoalDoor.Open.Position
})

local CloseTween = TweenService:Create(GoalDoor.Door, DoorTweenInfo, {
	Size = GoalDoor.Closed.Size,
	Position = GoalDoor.Closed.Position
})

------------------------
-- UTIL
------------------------
local function Shuffle(tbl)
	for i = #tbl, 2, -1 do
		local j = RNG:NextInteger(1, i)
		tbl[i], tbl[j] = tbl[j], tbl[i]
	end
end

local function ClearFolder(folder)
	for _, obj in ipairs(folder:GetChildren()) do
		obj:Destroy()
	end
end

------------------------
-- FX
------------------------
local function PlayPadEffect(pad)
	if not SETTINGS.EnableParticles then return end

	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 50
	emitter.Lifetime = NumberRange.new(0.5)
	emitter.Speed = NumberRange.new(2)
	emitter.Parent = pad

	Debris:AddItem(emitter, 0.6)
end

local function PlayDoorSound()
	if not SETTINGS.EnableSounds then return end

	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://9118828562"
	sound.Volume = 1
	sound.Parent = GoalDoor.Door
	sound:Play()

	Debris:AddItem(sound, 3)
end

------------------------
-- CHARACTER COLLISION (ADVANCED)
------------------------
local function SetCharacterCollision(character)
	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") then
			PhysicsService:SetPartCollisionGroup(part, "Players")
		end
	end
end

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(SetCharacterCollision)
end)

------------------------
-- PUZZLE GENERATION
------------------------
local function GeneratePuzzle()
	ClearFolder(OrderFolder)

	local pads = GetSortedPads()
	local colors = table.clone(COLOR_PALETTE)
	Shuffle(colors)
	
	table.sort(pads, function(a, b)
		return (tonumber(a.Name) or 0) < (tonumber(b.Name) or 0)
	end)
	
	for i, pad in ipairs(pads) do
		pad.Color = colors[i]
		pad.Transparency = 0
		pad:SetAttribute("HasTouched", false)
		PhysicsService:SetPartCollisionGroup(pad, "PuzzlePads")
	end

	local order = {}
	for i = 1, #pads do
		order[i] = i
	end
	Shuffle(order)

	for i, padIndex in ipairs(order) do
		GoalDoor[i].Color = pads[padIndex].Color

		local value = Instance.new("IntValue")
		value.Name = tostring(i)
		value.Value = padIndex
		value.Parent = OrderFolder
	end

	GameState.PadCount = #pads
end

------------------------
-- RESET
------------------------
local function ResetGame()
	GameState.InProgress = false
	GameState.Timer = 0
	GameState.PadsTouched = 0
	GameState.CurrentIndex = 1

	StartPad.Transparency = 0
	CloseTween:Play()

	for _, pad in ipairs(GetSortedPads()) do
		pad.Color = SETTINGS.DefaultPadColor
		pad.Transparency = 0
		pad:SetAttribute("HasTouched", false)
	end

	for _, part in ipairs(GoalDoor:GetChildren()) do
		if part:IsA("BasePart") then
			part.Color = SETTINGS.DefaultPadColor
		end
	end

	ClearFolder(OrderFolder)
end

------------------------
-- START GAME
------------------------
local function StartGame()
	if GameState.InProgress then return end

	GameState.InProgress = true
	GameState.Timer = SETTINGS.TimeLimit
	GameState.PadsTouched = 0
	GameState.CurrentIndex = 1

	StartPad.Transparency = 1
	GeneratePuzzle()

	task.spawn(function()
		for _ = 1, SETTINGS.TimeLimit do
			if not GameState.InProgress then break end
			task.wait(1)
			GameState.Timer -= 1

			if GameState.PadsTouched >= GameState.PadCount then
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
-- PAD TOUCH LOGIC (SECURE)
------------------------
for _, pad in ipairs(GetSortedPads()) do
	pad.Touched:Connect(function(hit)
		if not GameState.InProgress then return end
		if pad:GetAttribute("HasTouched") then return end

		local character = hit:FindFirstAncestorOfClass("Model")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then return end

		local orderValue = OrderFolder:FindFirstChild(tostring(GameState.CurrentIndex))
		if not orderValue then return end

		if tonumber(pad.Name) == orderValue.Value then
			GameState.PadsTouched += 1
			GameState.CurrentIndex += 1

			pad.Transparency = SETTINGS.ActivatedTransparency
			pad:SetAttribute("HasTouched", true)
			PlayPadEffect(pad)
		end
	end)
end

------------------------
-- START PAD
------------------------
StartPad.Touched:Connect(function(hit)
	local character = hit:FindFirstAncestorOfClass("Model")
	if character and character:FindFirstChildOfClass("Humanoid") then
		StartGame()
	end
end)

------------------------
-- TIMER GUI
------------------------
RunService.Heartbeat:Connect(function()
	local gui = StartPad:FindFirstChild("BillboardGui")
	if not gui then return end

	local label = gui:FindFirstChild("TextLabel")
	if not label then return end

	label.Text = GameState.InProgress and tostring(GameState.Timer) or "BEGIN HERE"
end)
