------------------------
-- SERVICES
------------------------
-- Using GetService is the canonical way to access singletons; it handles service 
-- creation if they don't exist yet and prevents errors if a service is renamed.
local Players = game:GetService("Players") -- Manages player objects and join/leave events
local TweenService = game:GetService("TweenService") -- Used for smooth, hardware-accelerated interpolation
local RunService = game:GetService("RunService") -- Provides access to frame-based events like Heartbeat
local Debris = game:GetService("Debris") -- Allows scheduling object destruction without blocking threads
local CollectionService = game:GetService("CollectionService") -- Handles "Tags" for group-based object logic
local PhysicsService = game:GetService("PhysicsService") -- Manages collision groups and physical interactions

------------------------
-- OBJECTS
------------------------
-- Establishing local references to instances in the DataModel to speed up access 
-- and ensure the script waits for objects to load before proceeding.
local Workspace = workspace -- Global reference to the 3D environment
local StartPad = Workspace:WaitForChild("Pad") -- The activation platform for the game
local GoalDoor = Workspace:WaitForChild("Goal Door") -- The primary puzzle objective model
local OrderFolder = Workspace:WaitForChild("Order") -- Container for dynamic sequence data

------------------------
-- SETTINGS
------------------------
-- table.freeze makes the table immutable (read-only) at runtime.
-- This prevents accidental logic changes and allows the Luau VM to optimize lookups.
local SETTINGS = table.freeze({
	TimeLimit = 100, -- Maximum seconds allowed to complete the puzzle
	ResetDelay = 5, -- Wait time (in seconds) after a win before the game resets
	DefaultPadColor = Color3.fromRGB(163,162,165), -- The neutral "inactive" color
	ActivatedTransparency = 1, -- The transparency value applied when a pad is correctly touched
	DoorTweenTime = 1, -- Duration of the door's opening/closing animation
	EnableSounds = true, -- Global toggle for audio feedback
	EnableParticles = true, -- Global toggle for visual particle effects
})

-- An array of RGB colors used to visually represent the puzzle steps.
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
-- A central table to track the current game session's dynamic data.
local GameState = {
	InProgress = false, -- Boolean flag to check if a round is currently active
	Timer = 0, -- Current countdown integer
	PadsTouched = 0, -- Counter for correctly activated pads
	CurrentIndex = 1, -- The current step number the player needs to complete
}

-- Creating a new Random object is more performant and predictable than math.random.
local RNG = Random.new()

------------------------
-- COLLISION GROUPS (ADVANCED)
------------------------
-- Using pcall (Protected Call) to wrap group creation.
-- This ensures the script doesn't crash if the groups were already created by another script.
pcall(function()
	PhysicsService:CreateCollisionGroup("Players") -- Group for all player character parts
	PhysicsService:CreateCollisionGroup("PuzzlePads") -- Group for the interactive pads
end)

-- Defining the relationship: Players can hit pads, but pads won't collide with each other.
PhysicsService:CollisionGroupSetCollidable("Players", "PuzzlePads", true)
PhysicsService:CollisionGroupSetCollidable("PuzzlePads", "PuzzlePads", false)

------------------------
-- GET SORTED PADS
------------------------
-- Function to retrieve all pads and organize them based on their numeric naming convention.
local function GetSortedPads()
	-- GetTagged returns an array of all parts with the "PuzzlePad" CollectionService tag.
	local pads = CollectionService:GetTagged("PuzzlePad")

	-- Sorts the table based on the result of the comparison function.
	table.sort(pads, function(a, b)
		-- tonumber() handles cases where the Part.Name is a string but represents a number.
		return (tonumber(a.Name) or 0) < (tonumber(b.Name) or 0)
	end)

	return pads -- Returns the now-ordered array of pad instances
end

------------------------
-- TWEENS
------------------------
-- TweenInfo defines the "how" of the animation: duration, easing style, and direction.
local DoorTweenInfo = TweenInfo.new(
	SETTINGS.DoorTweenTime, -- Use the time from our settings table
	Enum.EasingStyle.Linear, -- Constant speed movement
	Enum.EasingDirection.In -- Direction of the easing curve
)

-- Create() builds the tween object but does not play it yet.
-- OpenTween: Moves the door part to the 'Open' reference position/size.
local OpenTween = TweenService:Create(GoalDoor.Door, DoorTweenInfo, {
	Size = GoalDoor.Open.Size,
	Position = GoalDoor.Open.Position
})

-- CloseTween: Returns the door part to the 'Closed' reference position/size.
local CloseTween = TweenService:Create(GoalDoor.Door, DoorTweenInfo, {
	Size = GoalDoor.Closed.Size,
	Position = GoalDoor.Closed.Position
})

------------------------
-- UTIL
------------------------
-- Implements the Fisher-Yates shuffle to ensure the puzzle sequence is mathematically random.
local function Shuffle(tbl)
	-- Loop backwards from the end of the table to the second element.
	for i = #tbl, 2, -1 do
		-- Pick a random index between 1 and the current loop index.
		local j = RNG:NextInteger(1, i)
		-- Perform a Luau tuple swap to exchange the values at index i and j.
		tbl[i], tbl[j] = tbl[j], tbl[i]
	end
end

-- Efficiently wipes the OrderFolder of all children (IntValues).
local function ClearFolder(folder)
	-- GetChildren returns an array of all direct descendants.
	for _, obj in ipairs(folder:GetChildren()) do
		-- Calling Destroy() clears the object and removes it from memory/parent.
		obj:Destroy()
	end
end

------------------------
-- FX
------------------------
-- Logic for creating temporary visual particle effects.
local function PlayPadEffect(pad)
	-- Return early if settings have particles disabled to save client performance.
	if not SETTINGS.EnableParticles then return end

	-- Dynamically instantiate a new ParticleEmitter on the fly.
	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 50 -- Number of particles spawned per second
	emitter.Lifetime = NumberRange.new(0.5) -- How long each particle stays visible
	emitter.Speed = NumberRange.new(2) -- Velocity of emitted particles
	emitter.Parent = pad -- Attach the emitter to the specific pad touched

	-- Schedule the emitter for removal in 0.6 seconds so it doesn't clutter the workspace.
	Debris:AddItem(emitter, 0.6)
end

-- Logic for creating 3D spatial audio feedback.
local function PlayDoorSound()
	-- Return early if sound is disabled in global settings.
	if not SETTINGS.EnableSounds then return end

	-- Create a new Sound object and configure its properties.
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://9118828562" -- Asset ID for the door opening sound
	sound.Volume = 1 -- Maximum volume setting
	sound.Parent = GoalDoor.Door -- Parent to the door for 3D positional audio tracking
	sound:Play() -- Start the audio playback immediately

	-- Schedule the sound instance to be destroyed after the clip finishes (3 seconds).
	Debris:AddItem(sound, 3)
end

------------------------
-- CHARACTER COLLISION (ADVANCED)
------------------------
-- Function to set a character's collision group so the PhysicsService logic applies to them.
local function SetCharacterCollision(character)
	-- GetDescendants finds every child, grandchild, etc. (Limbs, Accessories, Tools).
	for _, part in ipairs(character:GetDescendants()) do
		-- Only apply to instances that inherit from BasePart (Parts, MeshParts, etc).
		if part:IsA("BasePart") then
			PhysicsService:SetPartCollisionGroup(part, "Players")
		end
	end
end

-- Listen for new players joining the server.
Players.PlayerAdded:Connect(function(player)
	-- Listen for whenever that player's character spawns or respawns.
	player.CharacterAdded:Connect(SetCharacterCollision)
end)

------------------------
-- PUZZLE GENERATION
------------------------
-- The main engine for creating a new randomized puzzle sequence.
local function GeneratePuzzle()
	-- Clear out the previous round's sequence keys.
	ClearFolder(OrderFolder)

	-- Get the list of pads and a fresh copy of the color palette.
	local pads = GetSortedPads()
	local colors = table.clone(COLOR_PALETTE) -- Clone the table to avoid modifying the original constant.
	Shuffle(colors) -- Randomize the color order.

	-- Re-sort the physical pads to ensure we map colors 1-to-1 with pad IDs.
	table.sort(pads, function(a, b)
		return (tonumber(a.Name) or 0) < (tonumber(b.Name) or 0)
	end)

	-- Apply colors and reset physical properties for all pads.
	for i, pad in ipairs(pads) do
		pad.Color = colors[i] -- Assign a random color from the shuffled palette.
		pad.Transparency = 0 -- Make sure the pad is visible.
		pad:SetAttribute("HasTouched", false) -- Set a custom attribute to track pad state.
		PhysicsService:SetPartCollisionGroup(pad, "PuzzlePads") -- Assign to the collision group.
	end

	-- Create a list of indices representing the order players must step.
	local order = {}
	for i = 1, #pads do
		order[i] = i -- Fill array with [1, 2, 3...]
	end
	Shuffle(order) -- Shuffle the numeric order.

	-- Store the solution on the server using IntValues inside a folder.
	for i, padIndex in ipairs(order) do
		-- Update the visual hint on the Goal Door.
		GoalDoor[i].Color = pads[padIndex].Color

		-- Create a data object to represent this step of the puzzle.
		local value = Instance.new("IntValue")
		value.Name = tostring(i) -- Name is the sequence step (1, 2, 3...)
		value.Value = padIndex -- Value is the ID of the pad they must touch.
		value.Parent = OrderFolder
	end

	-- Update GameState with the total number of pads for win detection.
	GameState.PadCount = #pads
end

------------------------
-- RESET
------------------------
-- Returns the game to its "Ready" state after a round ends or a timeout occurs.
local function ResetGame()
	-- Revert logical state variables.
	GameState.InProgress = false
	GameState.Timer = 0
	GameState.PadsTouched = 0
	GameState.CurrentIndex = 1

	-- Re-visualize the start pad and close the goal door.
	StartPad.Transparency = 0
	CloseTween:Play() -- Trigger the closing animation.

	-- Reset every interactive pad to its default gray color.
	for _, pad in ipairs(GetSortedPads()) do
		pad.Color = SETTINGS.DefaultPadColor
		pad.Transparency = 0
		pad:SetAttribute("HasTouched", false)
	end

	-- Clear the color indicators on the Goal Door parts.
	for _, part in ipairs(GoalDoor:GetChildren()) do
		if part:IsA("BasePart") then
			part.Color = SETTINGS.DefaultPadColor
		end
	end

	-- Wipe the solution data from the folder.
	ClearFolder(OrderFolder)
end

------------------------
-- START GAME
------------------------
-- Handles the transition from Idle to In-Progress.
local function StartGame()
	-- If a game is already running, exit the function immediately.
	if GameState.InProgress then return end

	-- Update state to lock out other start attempts.
	GameState.InProgress = true
	GameState.Timer = SETTINGS.TimeLimit
	GameState.PadsTouched = 0
	GameState.CurrentIndex = 1

	-- Hide the start pad and generate the randomized sequence.
	StartPad.Transparency = 1
	GeneratePuzzle()

	-- task.spawn runs the timer loop in a separate "thread" so the script doesn't freeze here.
	task.spawn(function()
		-- Loop for the duration of the time limit.
		for _ = 1, SETTINGS.TimeLimit do
			-- If the game was reset or won elsewhere, kill this timer thread.
			if not GameState.InProgress then break end

			task.wait(1) -- Yield the thread for 1 second.
			GameState.Timer -= 1 -- Decrement the countdown.

			-- Check if the player has touched all required pads.
			if GameState.PadsTouched >= GameState.PadCount then
				PlayDoorSound() -- Play the victory sound.
				OpenTween:Play() -- Play the door opening tween.
				task.wait(SETTINGS.ResetDelay) -- Keep the door open for the set delay.
				ResetGame() -- Reset for the next round.
				return -- End the thread.
			end
		end
		-- Reaching this point means the timer hit zero without a win.
		ResetGame()
	end)
end

------------------------
-- PAD TOUCH LOGIC (SECURE)
------------------------
-- Connecting events to every pad instance.
for _, pad in ipairs(GetSortedPads()) do
	-- Listen for any physical contact with the pad.
	pad.Touched:Connect(function(hit)
		-- Guard: Only proceed if a game is active.
		if not GameState.InProgress then return end
		-- Guard: Only proceed if this specific pad hasn't been activated yet.
		if pad:GetAttribute("HasTouched") then return end

		-- Check if the thing that touched the pad is part of a Character.
		local character = hit:FindFirstAncestorOfClass("Model")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")

		-- Only proceed if it was a living player (Humanoid with Health > 0).
		if not humanoid or humanoid.Health <= 0 then return end

		-- Look for the IntValue matching the current step the player is on.
		local orderValue = OrderFolder:FindFirstChild(tostring(GameState.CurrentIndex))
		if not orderValue then return end

		-- If the pad name matches the required value for this step...
		if tonumber(pad.Name) == orderValue.Value then
			-- Progress the game state.
			GameState.PadsTouched += 1
			GameState.CurrentIndex += 1

			-- Provide visual/logical feedback.
			pad.Transparency = SETTINGS.ActivatedTransparency
			pad:SetAttribute("HasTouched", true)
			PlayPadEffect(pad) -- Spawn the particles.
		end
	end)
end

------------------------
-- START PAD
------------------------
-- Connection to trigger the game when the StartPad is stepped on.
StartPad.Touched:Connect(function(hit)
	-- Verify the hit object belongs to a character model.
	local character = hit:FindFirstAncestorOfClass("Model")
	-- Only start the game if a player (humanoid) triggered the touch.
	if character and character:FindFirstChildOfClass("Humanoid") then
		StartGame()
	end
end)

------------------------
-- TIMER GUI
------------------------
-- RunService.Heartbeat fires every frame on the server (roughly 60 times/sec).
RunService.Heartbeat:Connect(function()
	-- Attempt to locate the BillboardGui on the StartPad.
	local gui = StartPad:FindFirstChild("BillboardGui")
	if not gui then return end

	-- Attempt to locate the specific text label for the timer.
	local label = gui:FindFirstChild("TextLabel")
	if not label then return end

	-- Update the text: Show the countdown if in progress, otherwise show "BEGIN HERE".
	label.Text = GameState.InProgress and tostring(GameState.Timer) or "BEGIN HERE"
end)
