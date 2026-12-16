local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local Debris = game:GetService("Debris")

local SOUNDTRACK_URL = "https://github.com/gObl00x/Soundtracks/raw/refs/heads/main/Internal.mp3"
local SOUNDTRACK_FILE = "Internal.mp3"

local function isFinite(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function raycastWorld(origin, direction, range, ignoreList)
	if not isFinite(range) or range <= 0 then
		return nil
	end
	local mag = direction.Magnitude
	if mag < 1e-5 then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignoreList
	params.IgnoreWater = true
	return workspace:Raycast(origin, (direction / mag) * range, params)
end

local function makePart(parent, material, transparency, color, name, size, cframe, anchored, canCollide)
	local part = Instance.new("Part")
	part.Name = name
	part.Material = material
	part.Transparency = math.clamp(transparency, 0, 1)
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	part.Anchored = anchored
	part.CanCollide = canCollide
	part.Locked = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function applyImpulse(part, velocity, lifetime)
	local att = Instance.new("Attachment")
	att.Parent = part

	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VectorVelocity = velocity
	lv.MaxForce = 1e6
	lv.Parent = part

	Debris:AddItem(lv, lifetime)
	Debris:AddItem(att, lifetime)
end

local function resolveRig(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	local torso = character:FindFirstChild("Torso")
	local head = character:FindFirstChild("Head")
	local rightArm = character:FindFirstChild("Right Arm")
	local leftArm = character:FindFirstChild("Left Arm")

	if not (humanoid and rootPart and torso and head and rightArm and leftArm) then
		return nil
	end
	if not (rootPart:IsA("BasePart") and torso:IsA("BasePart") and head:IsA("BasePart") and rightArm:IsA("BasePart") and leftArm:IsA("BasePart")) then
		return nil
	end

	local rootJoint = rootPart:FindFirstChild("RootJoint")
	local neck = torso:FindFirstChild("Neck")
	local rightShoulder = torso:FindFirstChild("Right Shoulder")
	local leftShoulder = torso:FindFirstChild("Left Shoulder")

	if not (rootJoint and neck and rightShoulder and leftShoulder) then
		return nil
	end

	return {
		character = character,
		humanoid = humanoid,
		rootPart = rootPart,
		torso = torso,
		head = head,
		rightArm = rightArm,
		leftArm = leftArm,
		rootJoint = rootJoint,
		neck = neck,
		rightShoulder = rightShoulder,
		leftShoulder = leftShoulder,
	}
end

local function buildShadow(rig, scale)
	local prevArch = rig.character.Archivable
	rig.character.Archivable = true
	local clone = rig.character:Clone()
	rig.character.Archivable = prevArch
	if not clone then
		return nil
	end

	for _, desc in ipairs(clone:GetDescendants()) do
		if desc:IsA("Script") or desc:IsA("LocalScript") or desc:IsA("Humanoid") or desc:IsA("Animator") then
			desc:Destroy()
		end
	end

	local rootPart = clone:FindFirstChild("HumanoidRootPart")
	local torso = clone:FindFirstChild("Torso")
	local head = clone:FindFirstChild("Head")
	local rightArm = clone:FindFirstChild("Right Arm")
	local leftArm = clone:FindFirstChild("Left Arm")
	if not (rootPart and torso and head and rightArm and leftArm) then
		clone:Destroy()
		return nil
	end

	local rootJoint = rootPart:FindFirstChild("RootJoint")
	local neck = torso:FindFirstChild("Neck")
	local rightShoulder = torso:FindFirstChild("Right Shoulder")
	local leftShoulder = torso:FindFirstChild("Left Shoulder")
	if not (rootJoint and neck and rightShoulder and leftShoulder) then
		clone:Destroy()
		return nil
	end

	clone.Name = rig.character.Name .. "_WarShadow"
	clone.PrimaryPart = rootPart

	for _, part in ipairs({ rootPart, torso, head, rightArm, leftArm }) do
		part.Size = part.Size * scale
		part.CanCollide = false
		part.Anchored = part == rootPart
		part.Material = Enum.Material.Neon
		part.Color = Color3.new(1, 1, 1)
	end

	rootJoint.Parent = rig.rootPart
	neck.Parent = rig.torso
	rightShoulder.Parent = rig.torso
	leftShoulder.Parent = rig.torso
	clone.Parent = nil

	return {
		model = clone,
		rootPart = rootPart,
		torso = torso,
		head = head,
		rightArm = rightArm,
		leftArm = leftArm,
		rootJoint = rootJoint,
		neck = neck,
		rightShoulder = rightShoulder,
		leftShoulder = leftShoulder,
	}
end

local function loadSoundtrack(parent)
	local canFile = type(isfile) == "function" and type(writefile) == "function" and type(getcustomasset) == "function"
	if not canFile then
		return nil
	end

	local okAsset, assetId = pcall(function()
		if not isfile(SOUNDTRACK_FILE) then
			local data = game:HttpGet(SOUNDTRACK_URL)
			if type(data) == "string" and #data > 0 then
				writefile(SOUNDTRACK_FILE, data)
			end
		end
		if isfile(SOUNDTRACK_FILE) then
			return getcustomasset(SOUNDTRACK_FILE)
		end
		return nil
	end)

	if not okAsset or type(assetId) ~= "string" or assetId == "" then
		return nil
	end

	local sound = Instance.new("Sound")
	sound.Name = "InternalSoundtrack"
	sound.SoundId = assetId
	sound.Looped = true
	sound.Volume = 1.5
	sound.Pitch = 1
	sound.Parent = parent
	pcall(function()
		sound:Play()
	end)
	return sound
end

local function startController()
	local player = Players.LocalPlayer
	local char = player.Character or player.CharacterAdded:Wait()
	local rig = resolveRig(char)
	if not rig then
		return
	end
	local shadow = buildShadow(rig, 2)
	if not shadow then
		return
	end

	local destroyed = false
	local connections = {}
	local threads = {}
	local owned = {}

	local function onConn(conn)
		table.insert(connections, conn)
		return conn
	end

	local function runThread(fn)
		local th = task.spawn(fn)
		table.insert(threads, th)
		return th
	end

	local function own(inst)
		table.insert(owned, inst)
		return inst
	end

	local effectsFolder = own(Instance.new("Folder"))
	effectsFolder.Name = "InternalWarEffects"
	effectsFolder.Parent = rig.character

	local soundtrack = loadSoundtrack(rig.character)
	if soundtrack then
		own(soundtrack)
	end

	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui then
		local gui = own(Instance.new("ScreenGui"))
		gui.Name = "WeaponGUI"
		gui.ResetOnSpawn = false
		gui.Parent = playerGui

		local skills = { "Z - Tremor Punch", "E - Meteor Impact", "R - Uppercut", "T - Roar", "Y - Stance" }
		for i, text in ipairs(skills) do
			local lbl = Instance.new("TextLabel")
			lbl.BackgroundTransparency = 1
			lbl.Position = UDim2.fromScale(0.05, 0.9 - 0.04 * i)
			lbl.Size = UDim2.fromScale(0.26, 0.05)
			lbl.TextColor3 = Color3.new(1, 1, 1)
			lbl.Font = Enum.Font.Fantasy
			lbl.TextSize = 18
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.Text = "[" .. text .. "]"
			lbl.Parent = gui
		end
	end

	local function playSfx(id, parent, volume, pitch)
		local s = Instance.new("Sound")
		s.SoundId = id
		s.Volume = volume or 2
		s.Pitch = pitch or 1
		s.Parent = parent
		pcall(function()
			s:Play()
		end)
		runThread(function()
			task.wait(s.TimeLength > 0 and (s.TimeLength + 0.1) or 1.5)
			if s.Parent then
				s:Destroy()
			end
		end)
	end

	local function spawnEffect(cfg)
		if destroyed or not effectsFolder.Parent then
			return
		end
		local startSize = cfg.Size or Vector3.one
		local endSize = cfg.Size2 or Vector3.zero
		local startTrans = cfg.Transparency or 0
		local endTrans = cfg.Transparency2 or 1
		local cframe = cfg.CFrame or rig.torso.CFrame
		local steps = math.max(1, math.floor(cfg.Time or 25))
		local part = makePart(effectsFolder, cfg.Material or Enum.Material.Neon, startTrans, cfg.Color or Color3.new(1, 1, 1), "EffectPart", Vector3.one, cframe, true, false)

		local mesh
		if cfg.EffectType == "Box" then
			mesh = Instance.new("BlockMesh")
			mesh.Scale = startSize
			mesh.Parent = part
		else
			mesh = Instance.new("SpecialMesh")
			mesh.MeshType = if cfg.EffectType == "Wave" then Enum.MeshType.FileMesh else Enum.MeshType.Sphere
			if cfg.EffectType == "Wave" then
				mesh.MeshId = "rbxassetid://20329976"
			end
			mesh.Scale = startSize
			mesh.Parent = part
		end

		runThread(function()
			for step = 1, steps do
				if destroyed or not part.Parent then
					break
				end
				task.wait()
				local alpha = step / steps
				mesh.Scale = startSize:Lerp(endSize, alpha)
				part.Transparency = startTrans + (endTrans - startTrans) * alpha
				if cfg.MoveToPos then
					part.CFrame = CFrame.new(cframe.Position:Lerp(cfg.MoveToPos, alpha))
				end
			end
			if part.Parent then
				part:Destroy()
			end
		end)
	end

	local function nearbyTargets(center, radius)
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { rig.character, shadow.model, effectsFolder }
		local parts = workspace:GetPartBoundsInRadius(center, radius, params)
		local seen = {}
		local found = {}
		for _, part in ipairs(parts) do
			local model = part:FindFirstAncestorOfClass("Model")
			if model and not seen[model] then
				seen[model] = true
				local hum = model:FindFirstChildOfClass("Humanoid")
				local torso = model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso")
				if hum and hum.Health > 0 and torso and torso:IsA("BasePart") then
					table.insert(found, { model = model, humanoid = hum, torso = torso })
				end
			end
		end
		return found
	end

	local busy = false
	local walkSpeed = 16
	local sine = 0
	local rootC0 = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, math.rad(180))
	local neckC0 = CFrame.new(0, 1, 0) * CFrame.Angles(math.rad(-90), 0, math.rad(180))

	local function setRooted(flag)
		rig.humanoid.WalkSpeed = if flag then 0 else walkSpeed
	end

	local function runIntro()
		busy = true
		setRooted(true)
		shadow.model.Parent = rig.character
		shadow.rootPart.CFrame = rig.rootPart.CFrame * CFrame.new(0, -14, 5)
		for _ = 1, 35 do
			if destroyed then
				return
			end
			task.wait()
			shadow.rootPart.CFrame = shadow.rootPart.CFrame:Lerp(rig.rootPart.CFrame * CFrame.new(0, 6, 5), 0.1)
		end
		playSfx("rbxassetid://528589078", shadow.head, 4, 1)
		task.wait(0.35)
		setRooted(false)
		busy = false
	end

	local function doPunch()
		if busy or destroyed then
			return
		end
		busy = true
		walkSpeed = 12
		setRooted(false)
		playSfx("rbxassetid://588693579", shadow.rightArm, 3, math.random(8, 12) / 10)
		for _ = 1, 5 do
			if destroyed then
				return
			end
			task.wait()
			shadow.rootPart.CFrame = shadow.rootPart.CFrame:Lerp(rig.rootPart.CFrame * CFrame.new(0, 3, -5), 0.35)
			spawnEffect({ Time = 10, EffectType = "Box", Size = shadow.rightArm.Size, Size2 = shadow.rightArm.Size * 1.1, Transparency = 0.2, Transparency2 = 1, CFrame = shadow.rightArm.CFrame })
		end
		local pos = (shadow.rightArm.CFrame * CFrame.new(0, -2, 0)).Position
		for _, t in ipairs(nearbyTargets(pos, 15)) do
			playSfx("rbxassetid://260430117", t.torso, 2.5, 1)
			t.humanoid:TakeDamage(math.random(12, 20))
			applyImpulse(t.torso, rig.rootPart.CFrame.LookVector * 85, 0.1)
		end
		walkSpeed = 16
		setRooted(false)
		busy = false
	end

	local function doThrow()
		if busy or destroyed then
			return
		end
		busy = true
		local cam = workspace.CurrentCamera
		local loc = UserInputService:GetMouseLocation()
		local aimPos = rig.rootPart.Position + rig.rootPart.CFrame.LookVector * 40
		if cam then
			local ray = cam:ViewportPointToRay(loc.X, loc.Y)
			local hit = raycastWorld(ray.Origin, ray.Direction, 250, { rig.character, shadow.model, effectsFolder })
			aimPos = if hit then hit.Position else (ray.Origin + ray.Direction * 120)
		end
		local launch = CFrame.lookAt(rig.rootPart.Position + Vector3.new(0, 12, 0), aimPos)
		rig.rootPart.CFrame = launch * CFrame.new(0, -1, -2)
		playSfx("rbxassetid://588693579", shadow.rightArm, 3, 1)
		for _ = 1, 50 do
			if destroyed then
				return
			end
			task.wait()
			local hit = raycastWorld(rig.rootPart.Position, rig.rootPart.CFrame.LookVector, 6, { rig.character, shadow.model, effectsFolder })
			if hit then
				rig.rootPart.CFrame = CFrame.new(hit.Position + Vector3.new(0, 3.5, 0))
				for _, t in ipairs(nearbyTargets(hit.Position, 22)) do
					t.humanoid:TakeDamage(math.random(12, 18))
					applyImpulse(t.torso, (t.torso.Position - hit.Position).Unit * 70, 0.1)
				end
				spawnEffect({ Time = 14, Size = Vector3.one * 2, Size2 = Vector3.one * 28, Transparency = 0.3, Transparency2 = 1, CFrame = CFrame.new(hit.Position) })
				break
			end
			rig.rootPart.CFrame = rig.rootPart.CFrame * CFrame.new(0, 0, -6)
		end
		setRooted(false)
		busy = false
	end

	local function doUppercut()
		if busy or destroyed then
			return
		end
		busy = true
		playSfx("rbxassetid://588693579", shadow.rightArm, 3, 1)
		local pos = (shadow.rightArm.CFrame * CFrame.new(0, -2, 0)).Position
		local lifted = {}
		for _, t in ipairs(nearbyTargets(pos, 15)) do
			local att = Instance.new("Attachment")
			att.Parent = t.torso
			local ap = Instance.new("AlignPosition")
			ap.Attachment0 = att
			ap.Mode = Enum.PositionAlignmentMode.OneAttachment
			ap.Position = t.torso.Position + Vector3.new(0, 22, 0)
			ap.MaxForce = 1e6
			ap.Responsiveness = 25
			ap.Parent = t.torso
			t.humanoid:TakeDamage(math.random(12, 22))
			table.insert(lifted, { t = t, att = att, ap = ap })
		end
		task.wait(0.6)
		for _, item in ipairs(lifted) do
			if item.ap.Parent then item.ap:Destroy() end
			if item.att.Parent then item.att:Destroy() end
			if item.t.humanoid.Health > 0 then
				item.t.humanoid:TakeDamage(math.random(10, 16))
				applyImpulse(item.t.torso, Vector3.new(0, -65, 0), 0.1)
			end
		end
		busy = false
	end

	local function doRoar()
		if busy or destroyed then
			return
		end
		busy = true
		setRooted(true)
		playSfx("rbxassetid://528589078", effectsFolder, 3.5, 1)
		for _, t in ipairs(nearbyTargets(rig.rootPart.Position, 28)) do
			t.humanoid:TakeDamage(math.random(18, 30))
			applyImpulse(t.torso, (t.torso.Position - rig.rootPart.Position).Unit * 110, 0.1)
		end
		task.wait(0.45)
		setRooted(false)
		busy = false
	end

	local function doStance()
		if busy or destroyed then
			return
		end
		busy = true
		setRooted(true)
		playSfx("rbxassetid://1535994669", rig.head, 4, 1)
		task.wait(0.4)
		setRooted(false)
		busy = false
	end

	local function destroy()
		if destroyed then
			return
		end
		destroyed = true
		for _, conn in ipairs(connections) do
			conn:Disconnect()
		end
		table.clear(connections)
		for _, th in ipairs(threads) do
			pcall(task.cancel, th)
		end
		table.clear(threads)
		shadow.model:Destroy()
		for _, inst in ipairs(owned) do
			if inst.Parent then
				inst:Destroy()
			end
		end
		table.clear(owned)
	end

	onConn(UserInputService.InputBegan:Connect(function(input, processed)
		if processed or destroyed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Z then
			doPunch()
		elseif input.KeyCode == Enum.KeyCode.E then
			doThrow()
		elseif input.KeyCode == Enum.KeyCode.R then
			doUppercut()
		elseif input.KeyCode == Enum.KeyCode.T then
			doRoar()
		elseif input.KeyCode == Enum.KeyCode.Y then
			doStance()
		end
	end))

	onConn(player.CharacterAdded:Connect(destroy))

	local accum = 0
	onConn(RunService.Heartbeat:Connect(function(dt)
		if destroyed or not rig.character.Parent or rig.humanoid.Health <= 0 then
			destroy()
			return
		end
		accum += math.min(dt, 0.25)
		if accum < 1 / 60 then
			return
		end
		accum -= 1 / 60
		sine += 2 / 3

		if not busy and shadow.model.Parent == rig.character then
			shadow.rootPart.CFrame = shadow.rootPart.CFrame:Lerp(rig.rootPart.CFrame * CFrame.new(0, 6, 5), 0.1)
			shadow.rootJoint.C0 = shadow.rootJoint.C0:Lerp(rootC0 * CFrame.new(0, 0, 0.25 * math.cos(sine / 12)), 0.25)
			shadow.neck.C0 = shadow.neck.C0:Lerp(neckC0 * CFrame.new(0, 0, 1), 0.25)
			rig.rootJoint.C0 = rig.rootJoint.C0:Lerp(rootC0 * CFrame.new(0, 0, 0.05 * math.cos(sine / 12)), 0.35)
		end
	end))

	pcall(function()
		StarterGui:SetCore("SendNotification", {
			Title = "Internal War",
			Text = "Loaded with Internal.mp3",
			Duration = 5,
		})
	end)

	runThread(runIntro)
end

startController()
