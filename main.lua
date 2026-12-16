--!strict
-- Open-source, there's nothing much to see here.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local Debris = game:GetService("Debris")

type TargetEntry = {
	model: Model,
	humanoid: Humanoid,
	torso: BasePart,
}

type LiftedEntry = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	alignPos: AlignPosition,
	attachment: Attachment,
}

type HoverRock = {
	part: Part,
	orientation: Vector3,
	goalCf: CFrame,
}

type EffectArgs = {
	EffectType: string?,
	Size: Vector3?,
	Size2: Vector3?,
	Transparency: number?,
	Transparency2: number?,
	CFrame: CFrame?,
	MoveToPos: Vector3?,
	RotationX: number?,
	RotationY: number?,
	RotationZ: number?,
	Material: Enum.Material?,
	Color: Color3?,
	Time: number?,
	SoundID: number?,
	SoundPitch: number?,
	SoundVolume: number?,
}

local SOUNDTRACK_URL = "https://github.com/gObl00x/Soundtracks/raw/refs/heads/main/Internal.mp3"
local SOUNDTRACK_FILE = "Internal.mp3"

local function isFiniteNumber(val: unknown): boolean
	if typeof(val) ~= "number" then
		return false
	end
	return val == val and val ~= math.huge and val ~= -math.huge
end

local function numOr(val: unknown, fallback: number): number
	if isFiniteNumber(val) then
		return val :: number
	end
	return fallback
end

local function createRaycastParams(ignore: { Instance }): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	return params
end

local function makePart(
	parent: Instance,
	material: Enum.Material,
	reflectance: number,
	transparency: number,
	color: Color3,
	name: string,
	size: Vector3,
	cframe: CFrame,
	anchored: boolean,
	canCollide: boolean
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Material = material
	part.Reflectance = numOr(reflectance, 0)
	part.Transparency = math.clamp(numOr(transparency, 0), 0, 1)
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

local function applyImpulse(part: BasePart, velocity: Vector3, lifetime: number)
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

local function loadInternalSoundtrack(parent: Instance): Sound?
	local isFileFn = (getfenv() :: { [string]: unknown }).isfile
	local writeFileFn = (getfenv() :: { [string]: unknown }).writefile
	local getCustomAssetFn = (getfenv() :: { [string]: unknown }).getcustomasset

	if typeof(isFileFn) ~= "function" or typeof(writeFileFn) ~= "function" or typeof(getCustomAssetFn) ~= "function" then
		return nil
	end

	local ok, assetId = pcall(function()
		local exists = (isFileFn :: (string) -> boolean)(SOUNDTRACK_FILE)
		if not exists then
			local raw = game:HttpGet(SOUNDTRACK_URL)
			if typeof(raw) == "string" and #raw > 0 then
				(writeFileFn :: (string, string) -> ())(SOUNDTRACK_FILE, raw)
			end
		end
		if (isFileFn :: (string) -> boolean)(SOUNDTRACK_FILE) then
			return (getCustomAssetFn :: (string) -> string)(SOUNDTRACK_FILE)
		end
		return nil
	end)

	if not ok or typeof(assetId) ~= "string" or assetId == "" then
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

local function runInternalWar()
	local Player = Players.LocalPlayer
	local Character = Player.Character or Player.CharacterAdded:Wait()

	local Humanoid = Character:FindFirstChildOfClass("Humanoid")
	local RootPart = Character:FindFirstChild("HumanoidRootPart")
	local Torso = Character:FindFirstChild("Torso")
	local Head = Character:FindFirstChild("Head")
	local RightArm = Character:FindFirstChild("Right Arm")
	local LeftArm = Character:FindFirstChild("Left Arm")
	local RightLeg = Character:FindFirstChild("Right Leg")
	local LeftLeg = Character:FindFirstChild("Left Leg")

	if
		not Humanoid
		or not RootPart or not RootPart:IsA("BasePart")
		or not Torso or not Torso:IsA("BasePart")
		or not Head or not Head:IsA("BasePart")
		or not RightArm or not RightArm:IsA("BasePart")
		or not LeftArm or not LeftArm:IsA("BasePart")
		or not RightLeg or not RightLeg:IsA("BasePart")
		or not LeftLeg or not LeftLeg:IsA("BasePart")
	then
		return nil
	end

	local RootJoint = RootPart:FindFirstChild("RootJoint")
	local Neck = Torso:FindFirstChild("Neck")
	local RightShoulder = Torso:FindFirstChild("Right Shoulder")
	local LeftShoulder = Torso:FindFirstChild("Left Shoulder")
	local RightHip = Torso:FindFirstChild("Right Hip")
	local LeftHip = Torso:FindFirstChild("Left Hip")

	if
		not RootJoint or not RootJoint:IsA("Motor6D")
		or not Neck or not Neck:IsA("Motor6D")
		or not RightShoulder or not RightShoulder:IsA("Motor6D")
		or not LeftShoulder or not LeftShoulder:IsA("Motor6D")
		or not RightHip or not RightHip:IsA("Motor6D")
		or not LeftHip or not LeftHip:IsA("Motor6D")
	then
		return nil
	end

	local destroyed = false
	local connections: { RBXScriptConnection } = {}
	local threads: { thread } = {}
	local owned: { Instance } = {}

	local function trackConn(conn: RBXScriptConnection): RBXScriptConnection
		table.insert(connections, conn)
		return conn
	end

	local function trackThread(fn: () -> ()): thread
		local th = task.spawn(fn)
		table.insert(threads, th)
		return th
	end

	local function own<T>(inst: T): T
		table.insert(owned, inst :: any)
		return inst
	end

	pcall(function()
		StarterGui:SetCore("SendNotification", {
			Title = "gOb scripts",
			Text = "This Convert Is by gOb..",
			Icon = "rbxthumb://type=Asset&id=126389658690593&w=150&h=150",
			Duration = 10,
		})
	end)

	local CF = CFrame.new
	local VT = Vector3.new
	local RAD = math.rad
	local C3 = Color3.new
	local UD2 = UDim2.fromScale
	local ANGLES = CFrame.Angles
	local COS = math.cos
	local SIN = math.sin
	local MRANDOM = math.random

	local Animation_Speed = 3
	local Speed = 16
	local ROOTC0 = CF(0, 0, 0) * ANGLES(RAD(-90), RAD(0), RAD(180))
	local NECKC0 = CF(0, 1, 0) * ANGLES(RAD(-90), RAD(0), RAD(180))
	local RIGHTSHOULDERC0 = CF(-0.5, 0, 0) * ANGLES(RAD(0), RAD(90), RAD(0))
	local LEFTSHOULDERC0 = CF(0.5, 0, 0) * ANGLES(RAD(0), RAD(-90), RAD(0))

	local ANIM = "Idle"
	local ATTACK = false
	local EQUIPPED = false
	local Rooted = false
	local SINE = 0
	local CHANGE = 2 / Animation_Speed
	local ROAR = 528589078
	local E = 1.32
	local REPLAY = false
	local UNANCHOR = true
	local Disable_Jump = false

	local PlayerGui = Player:FindFirstChildOfClass("PlayerGui")
	local WEAPONGUI: ScreenGui? = nil
	if PlayerGui then
		local gui = own(Instance.new("ScreenGui"))
		gui.Name = "Weapon GUI"
		gui.ResetOnSpawn = false
		gui.Parent = PlayerGui
		WEAPONGUI = gui

		local ATTACKS = { "Z-Tremor Punch", "E-Meteor Impact", "R-Uppercut", "T-Roar", "Y-Stance" }
		for i, labelStr in ipairs(ATTACKS) do
			local SKILLFRAME = Instance.new("Frame")
			SKILLFRAME.BackgroundTransparency = 1
			SKILLFRAME.BorderSizePixel = 2
			SKILLFRAME.Position = UD2(0.05, 0.9 - 0.04 * i)
			SKILLFRAME.Size = UD2(0.26, 0.07)
			SKILLFRAME.BackgroundColor3 = C3(0, 0, 0)
			SKILLFRAME.BorderColor3 = C3(0, 0, 0)
			SKILLFRAME.Name = "Skill Frame"
			SKILLFRAME.Parent = gui

			local SKILLTEXT = Instance.new("TextLabel")
			SKILLTEXT.BackgroundTransparency = 1
			SKILLTEXT.Size = UD2(1, 1)
			SKILLTEXT.Position = UD2(0, 0)
			SKILLTEXT.TextColor3 = C3(1, 1, 1)
			SKILLTEXT.TextStrokeTransparency = 0
			SKILLTEXT.TextTransparency = 0
			SKILLTEXT.Font = Enum.Font.Fantasy
			SKILLTEXT.TextSize = 18
			SKILLTEXT.BorderSizePixel = 2
			SKILLTEXT.TextScaled = false
			SKILLTEXT.Text = "[" .. labelStr .. "]"
			SKILLTEXT.Name = "Skill text"
			SKILLTEXT.TextXAlignment = Enum.TextXAlignment.Left
			SKILLTEXT.Parent = SKILLFRAME
		end
	end

	local prevArch = Character.Archivable
	Character.Archivable = true
	local SHADOW = Character:Clone()
	Character.Archivable = prevArch
	if not SHADOW then
		return nil
	end
	own(SHADOW)

	for _, desc in ipairs(SHADOW:GetDescendants()) do
		if desc:IsA("Script") or desc:IsA("LocalScript") or desc:IsA("Humanoid") or desc:IsA("Animator") then
			desc:Destroy()
		end
	end

	local RootPart2 = SHADOW:FindFirstChild("HumanoidRootPart")
	local Torso2 = SHADOW:FindFirstChild("Torso")
	local Head2 = SHADOW:FindFirstChild("Head")
	local RightArm2 = SHADOW:FindFirstChild("Right Arm")
	local LeftArm2 = SHADOW:FindFirstChild("Left Arm")
	local RightLeg2 = SHADOW:FindFirstChild("Right Leg")
	local LeftLeg2 = SHADOW:FindFirstChild("Left Leg")

	if
		not RootPart2 or not RootPart2:IsA("BasePart")
		or not Torso2 or not Torso2:IsA("BasePart")
		or not Head2 or not Head2:IsA("BasePart")
		or not RightArm2 or not RightArm2:IsA("BasePart")
		or not LeftArm2 or not LeftArm2:IsA("BasePart")
		or not RightLeg2 or not RightLeg2:IsA("BasePart")
		or not LeftLeg2 or not LeftLeg2:IsA("BasePart")
	then
		SHADOW:Destroy()
		return nil
	end

	local RootJoint2 = RootPart2:FindFirstChild("RootJoint")
	local Neck2 = Torso2:FindFirstChild("Neck")
	local RightShoulder2 = Torso2:FindFirstChild("Right Shoulder")
	local LeftShoulder2 = Torso2:FindFirstChild("Left Shoulder")
	local RightHip2 = Torso2:FindFirstChild("Right Hip")
	local LeftHip2 = Torso2:FindFirstChild("Left Hip")

	if
		not RootJoint2 or not RootJoint2:IsA("Motor6D")
		or not Neck2 or not Neck2:IsA("Motor6D")
		or not RightShoulder2 or not RightShoulder2:IsA("Motor6D")
		or not LeftShoulder2 or not LeftShoulder2:IsA("Motor6D")
		or not RightHip2 or not RightHip2:IsA("Motor6D")
		or not LeftHip2 or not LeftHip2:IsA("Motor6D")
	then
		SHADOW:Destroy()
		return nil
	end

	SHADOW.PrimaryPart = RootPart2
	SHADOW.Name = Player.Name .. "'s War"

	local Effects = own(Instance.new("Folder"))
	Effects.Name = "Effects"
	Effects.Parent = Character

	local sick = loadInternalSoundtrack(Character)
	if sick then
		own(sick)
	end

	local SIZE = 2
	RootPart2.Size = RootPart.Size * SIZE
	Torso2.Size = Torso.Size * SIZE
	RightArm2.Size = RightArm.Size * SIZE
	RightLeg2.Size = RightLeg.Size * SIZE
	LeftArm2.Size = LeftArm.Size * SIZE
	LeftLeg2.Size = LeftLeg.Size * SIZE
	Head2.Size = VT(1, 1, 1) * SIZE

	RootJoint2.C0 = ROOTC0 * CF(0, 0, 0)
	RootJoint2.C1 = ROOTC0 * CF(0, 0, 0)
	Neck2.C0 = NECKC0 * CF(0, 0, 1 * SIZE - 1)
	Neck2.C1 = CF(0, -0.5 * SIZE, 0) * ANGLES(RAD(-90), RAD(0), RAD(180))
	RightShoulder2.C1 = CF(0, 0.5 * SIZE, -0.35 * SIZE)
	LeftShoulder2.C1 = CF(0, 0.5 * SIZE, -0.35 * SIZE)
	RightHip2.C0 = CF(1 * SIZE, -1 * SIZE, 0) * ANGLES(RAD(0), RAD(90), RAD(0))
	LeftHip2.C0 = CF(-1 * SIZE, -1 * SIZE, 0) * ANGLES(RAD(0), RAD(-90), RAD(0))
	RightHip2.C1 = CF(0.5 * SIZE, 1 * SIZE, 0) * ANGLES(RAD(0), RAD(90), RAD(0))
	LeftHip2.C1 = CF(-0.5 * SIZE, 1 * SIZE, 0) * ANGLES(RAD(0), RAD(-90), RAD(0))

	RootJoint2.Parent = RootPart
	Neck2.Parent = Torso
	RightShoulder2.Parent = Torso
	LeftShoulder2.Parent = Torso
	RightHip2.Parent = Torso
	LeftHip2.Parent = Torso
	SHADOW.Parent = nil

	local function Swait(number: number?)
		if destroyed then
			return
		end
		local count = math.max(1, math.floor(numOr(number, 1)))
		for _ = 1, count do
			if destroyed then
				return
			end
			task.wait()
		end
	end

	local function Raycast(position: Vector3, direction: Vector3, range: number, ignore: { Instance }): RaycastResult?
		if not isFiniteNumber(range) or range <= 0 then
			return nil
		end
		local mag = direction.Magnitude
		if mag < 1e-5 then
			return nil
		end
		return workspace:Raycast(position, (direction / mag) * range, createRaycastParams(ignore))
	end

	local function Clerp(a: CFrame, b: CFrame, t: number): CFrame
		return a:Lerp(b, math.clamp(numOr(t, 0.5), 0, 1))
	end

	local function CreateSound(id: number, parent: Instance, volume: number, pitch: number, loop: boolean): Sound
		local s = Instance.new("Sound")
		s.SoundId = "rbxassetid://" .. tostring(id)
		s.Volume = math.clamp(numOr(volume, 2), 0, 10)
		s.Pitch = math.clamp(numOr(pitch, 1), 0.1, 4)
		s.Looped = loop
		s.Parent = parent
		pcall(function()
			s:Play()
		end)
		if not loop then
			trackThread(function()
				task.wait(s.TimeLength > 0 and (s.TimeLength + 0.1) or 2)
				if s.Parent then
					s:Destroy()
				end
			end)
		end
		return s
	end

	local function WACKYEFFECT(Table: EffectArgs)
		if destroyed or not Effects.Parent then
			return
		end
		local effectType = Table.EffectType or "Sphere"
		local startSize = Table.Size or VT(1, 1, 1)
		local endSize = Table.Size2 or VT(0, 0, 0)
		local startTrans = math.clamp(numOr(Table.Transparency, 0), 0, 1)
		local endTrans = math.clamp(numOr(Table.Transparency2, 1), 0, 1)
		local cframe = Table.CFrame or Torso.CFrame
		local moveToPos = Table.MoveToPos
		local rx = RAD(numOr(Table.RotationX, 0))
		local ry = RAD(numOr(Table.RotationY, 0))
		local rz = RAD(numOr(Table.RotationZ, 0))
		local mat = Table.Material or Enum.Material.Neon
		local col = Table.Color or C3(1, 1, 1)
		local steps = math.max(1, math.floor(numOr(Table.Time, 30)))

		local part = makePart(Effects, mat, 0, startTrans, col, "Effect", VT(1, 1, 1), cframe, true, false)
		local blockMesh: BlockMesh? = nil
		local specialMesh: SpecialMesh? = nil

		if effectType == "Block" or effectType == "Box" then
			local bm = Instance.new("BlockMesh")
			bm.Scale = startSize
			bm.Parent = part
			blockMesh = bm
		else
			local sm = Instance.new("SpecialMesh")
			sm.MeshType = if effectType == "Sphere" then Enum.MeshType.Sphere else Enum.MeshType.FileMesh
			if effectType == "Wave" then
				sm.MeshId = "rbxassetid://20329976"
				sm.Offset = VT(0, 0, -startSize.X / 8)
			elseif effectType == "Ring" then
				sm.MeshId = "rbxassetid://559831844"
				startSize = VT(startSize.X, startSize.X, 0.1)
				endSize = VT(endSize.X, endSize.X, 0.1)
			elseif effectType == "Slash" or effectType == "Round Slash" then
				sm.MeshId = "rbxassetid://662586858"
			elseif effectType == "Crystal" then
				sm.MeshId = "rbxassetid://9756362"
			end
			sm.Scale = startSize
			sm.Parent = part
			specialMesh = sm
		end

		if Table.SoundID then
			CreateSound(
				Table.SoundID,
				part,
				numOr(Table.SoundVolume, 2),
				numOr(Table.SoundPitch, 1),
				false
			)
		end

		trackThread(function()
			local growth = startSize - endSize
			local transDelta = startTrans - endTrans
			for step = 1, steps do
				if destroyed or not part.Parent then
					break
				end
				Swait(1)
				local alpha = step / steps
				local curScale = startSize - growth * alpha
				if blockMesh then
					blockMesh.Scale = curScale
				elseif specialMesh then
					specialMesh.Scale = curScale
					if effectType == "Wave" then
						specialMesh.Offset = VT(0, 0, -curScale.X / 8)
					end
				end
				part.Transparency = math.clamp(startTrans - transDelta * alpha, 0, 1)
				if moveToPos then
					part.CFrame = CF(cframe.Position:Lerp(moveToPos, alpha)) * ANGLES(rx * step, ry * step, rz * step)
				else
					part.CFrame = part.CFrame * ANGLES(rx, ry, rz)
				end
			end
			if part.Parent then
				part:Destroy()
			end
		end)
	end

	local function FacialShadow(): () -> ()
		local SHADOWS: { Part } = {}
		local meshTemplate = Head:FindFirstChildOfClass("SpecialMesh")
		for i = 1, 16 do
			local face = makePart(
				Effects,
				Enum.Material.Fabric,
				0,
				math.clamp((i - 1) / 16.2, 0, 1),
				C3(0, 0, 0),
				"FaceGradient",
				VT(1.01, 0.65, 1.01),
				Head.CFrame,
				false,
				false
			)
			if meshTemplate then
				meshTemplate:Clone().Parent = face
			end
			local weld = Instance.new("Weld")
			weld.Part0 = Head
			weld.Part1 = face
			weld.C0 = CF(0, 0.45 - (i - 1) / 25, 0)
			weld.Parent = face
			table.insert(SHADOWS, face)
		end
		return function()
			for _, f in ipairs(SHADOWS) do
				if f.Parent then
					f:Destroy()
				end
			end
			table.clear(SHADOWS)
		end
	end

	local function CreateFlyingDebree(
		floorPart: BasePart?,
		originCf: CFrame,
		amount: number,
		blockSize: Vector3,
		lifeSec: number,
		strength: number
	)
		if not floorPart or destroyed or not Effects.Parent then
			return
		end
		local count = math.clamp(math.floor(numOr(amount, 1)), 1, 20)
		for _ = 1, count do
			local deb = makePart(
				Effects,
				floorPart.Material,
				floorPart.Reflectance,
				floorPart.Transparency,
				floorPart.Color,
				"Debree",
				blockSize,
				originCf * ANGLES(RAD(MRANDOM(-180, 180)), RAD(MRANDOM(-180, 180)), RAD(MRANDOM(-180, 180))),
				false,
				false
			)
			deb.AssemblyLinearVelocity = VT(
				MRANDOM(-strength, strength),
				MRANDOM(-strength, strength),
				MRANDOM(-strength, strength)
			)
			trackThread(function()
				Swait(15)
				if destroyed or not deb.Parent then
					return
				end
				deb.Parent = workspace
				deb.CanCollide = true
				Debris:AddItem(deb, math.max(0.5, numOr(lifeSec, 4)))
			end)
		end
	end

	local function findTargetsInRadius(center: Vector3, radius: number): { TargetEntry }
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { Character, SHADOW, Effects }
		local parts = workspace:GetPartBoundsInRadius(center, radius, params)
		local seen: { [Model]: boolean } = {}
		local list: { TargetEntry } = {}
		for _, p in ipairs(parts) do
			local m = p:FindFirstAncestorOfClass("Model")
			if m and not seen[m] then
				seen[m] = true
				local hum = m:FindFirstChildOfClass("Humanoid")
				local t = m:FindFirstChild("Torso") or m:FindFirstChild("UpperTorso")
				if hum and hum.Health > 0 and t and t:IsA("BasePart") then
					table.insert(list, { model = m, humanoid = hum, torso = t })
				end
			end
		end
		return list
	end

	local function getAimPoint(maxDist: number): Vector3
		local cam = workspace.CurrentCamera
		local loc = UserInputService:GetMouseLocation()
		if cam then
			local unitRay = cam:ViewportPointToRay(loc.X, loc.Y)
			local hit = Raycast(unitRay.Origin, unitRay.Direction, maxDist, { Character, SHADOW, Effects })
			if hit then
				return hit.Position
			end
			return unitRay.Origin + unitRay.Direction * math.min(maxDist, 120)
		end
		return RootPart.Position + RootPart.CFrame.LookVector * 30
	end

	local function applyRootedState()
		Disable_Jump = Rooted
		Humanoid.WalkSpeed = if Rooted then 0 else Speed
	end

	local function syncShadowVisuals()
		if not SHADOW.Parent then
			return
		end
		local alpha = math.clamp(E + 0.15 * SIN(SINE / 12), 0.1, 0.95)
		for _, c in ipairs(SHADOW:GetChildren()) do
			if c:IsA("BasePart") then
				c.Color = C3(1, 1, 1)
				if c ~= RootPart2 then
					c.Transparency = alpha
				end
				c.CanCollide = false
				c.Material = Enum.Material.Neon
			end
		end
	end

	local function Intro()
		EQUIPPED = true
		ATTACK = true
		Rooted = true
		applyRootedState()

		SHADOW.Parent = Character
		SHADOW:PivotTo(RootPart.CFrame * CF(0, -16, 5))
		RootPart2.Anchored = true

		local ground = Raycast(RootPart.Position + VT(0, 1, 0), VT(0, -1, 0), 8, { Character, SHADOW, Effects })
		local basePos = if ground then ground.Position else (RootPart.Position - VT(0, 3, 0))

		for i = 1, 60 do
			if destroyed then
				return
			end
			Swait(1)
			E = math.clamp(1.32 - (i / 60) * 0.77, 0.25, 1.32)
			syncShadowVisuals()

			local area = CF(basePos) * ANGLES(0, RAD(MRANDOM(0, 360)), 0) * CF(0, 0, MRANDOM(2, 16))
			WACKYEFFECT({
				Time = MRANDOM(18, 36),
				EffectType = "Sphere",
				Size = VT(1, 1, 1),
				Size2 = VT(0.2, 30, 0.2),
				Transparency = 0.1,
				Transparency2 = 0.9,
				CFrame = area,
				MoveToPos = area.Position + VT(0, MRANDOM(35, 90), 0),
				Color = C3(1, 1, 1),
			})
			RootPart2.CFrame = Clerp(RootPart2.CFrame, RootPart.CFrame * CF(0, 6, 5), 0.08)
		end

		CreateSound(ROAR, Head2, 6, 1, false)
		Swait(12)
		ATTACK = false
		Rooted = false
		applyRootedState()
	end

	local function Roar(targetsOverride: { TargetEntry }?)
		if destroyed then
			return
		end
		ATTACK = true
		Rooted = true
		applyRootedState()

		CreateSound(ROAR, Effects, 4, 1, false)
		local hitList = targetsOverride or findTargetsInRadius(RootPart.Position, 28)
		for _, entry in ipairs(hitList) do
			if entry.humanoid.Health > 0 then
				entry.humanoid:TakeDamage(MRANDOM(25, 50))
				local dir = entry.torso.Position - RootPart.Position
				if dir.Magnitude < 1e-4 then
					dir = VT(0, 1, 0)
				end
				applyImpulse(entry.torso, dir.Unit * 120, 0.1)
			end
		end

		for _ = 1, 18 do
			if destroyed then
				return
			end
			Swait(1)
			RootPart2.CFrame = Clerp(RootPart2.CFrame, RootPart.CFrame * CF(0, 8, 0), 0.12)
			local hitFloor = Raycast(RootPart2.Position, VT(0, -1, 0), 25, { Character, SHADOW, Effects })
			if hitFloor and hitFloor.Instance:IsA("BasePart") then
				CreateFlyingDebree(hitFloor.Instance, CF(hitFloor.Position), 1, VT(1, 1, 1) * (MRANDOM(7, 15) / 10), 4, 50)
				WACKYEFFECT({
					Time = 14,
					EffectType = "Wave",
					Size = VT(20, 1, 20),
					Size2 = VT(28, 6, 28),
					Transparency = 0.7,
					Transparency2 = 1,
					CFrame = CF(hitFloor.Position) * ANGLES(0, RAD(MRANDOM(0, 360)), 0),
					RotationY = 5,
					Color = C3(1, 1, 1),
				})
			end
		end

		if targetsOverride and #targetsOverride > 0 then
			CreateSound(1535995263, Head, 6, 1, false)
			Swait(20)
		end

		ATTACK = false
		Rooted = false
		applyRootedState()
	end

	local function Punch()
		if ATTACK or destroyed then
			return
		end
		ATTACK = true
		Rooted = false
		Speed = 12
		applyRootedState()

		CreateSound(588693579, RightArm2, 4, MRANDOM(8, 12) / 10, false)
		for _ = 1, 6 do
			if destroyed then
				return
			end
			Swait(1)
			RootPart2.CFrame = Clerp(RootPart2.CFrame, RootPart.CFrame * CF(0, 3, -5), 0.35)
			WACKYEFFECT({
				Time = 10,
				EffectType = "Box",
				Size = RightArm2.Size,
				Size2 = RightArm2.Size * 1.15,
				Transparency = 0.2,
				Transparency2 = 1,
				CFrame = RightArm2.CFrame,
				Color = C3(1, 1, 1),
			})
		end

		local strikePos = (RightArm2.CFrame * CF(0, -2, 0)).Position
		local HITS = findTargetsInRadius(strikePos, 15)
		for _, target in ipairs(HITS) do
			CreateSound(260430117, target.torso, 3, MRANDOM(8, 12) / 10, false)
			target.humanoid:TakeDamage(MRANDOM(12, 20))
			applyImpulse(target.torso, RootPart.CFrame.LookVector * 85, 0.1)
		end

		if #HITS > 0 then
			Swait(8)
			Roar(HITS)
		end

		Speed = 16
		ATTACK = false
		Rooted = false
		applyRootedState()
	end

	local function Throw()
		if ATTACK or REPLAY or destroyed then
			return
		end
		ATTACK = true
		REPLAY = true
		Rooted = false
		applyRootedState()

		local aimTarget = getAimPoint(250)
		local launchCf = CF(RootPart2.Position + VT(0, 12, 0), VT(aimTarget.X, RootPart2.Position.Y + 12, aimTarget.Z))
		RootPart2.CFrame = launchCf
		RootPart.CFrame = launchCf * CF(0, -1, -2)
		UNANCHOR = false

		CreateSound(588693579, RightArm2, 4, MRANDOM(8, 12) / 10, false)
		local FLOOR: BasePart? = nil
		local impactPos: Vector3? = nil
		local curCf = RootPart.CFrame

		for _ = 1, 70 do
			if destroyed then
				REPLAY = false
				return
			end
			Swait(1)
			local hit = Raycast(curCf.Position, curCf.LookVector, 6, { Character, SHADOW, Effects })
			if hit then
				if hit.Instance:IsA("BasePart") then
					FLOOR = hit.Instance
				end
				impactPos = hit.Position
				RootPart.CFrame = CF(hit.Position + VT(0, 3.5, 0), VT(aimTarget.X, hit.Position.Y + 3.5, aimTarget.Z))
				break
			end
			curCf = curCf * CF(0, 0, -6)
			RootPart.CFrame = curCf
		end

		UNANCHOR = true
		if FLOOR and impactPos then
			local undoFacial = FacialShadow()
			CreateSound(765590102, Torso, 2, MRANDOM(8, 12) / 10, false)

			local DEBREE: { HoverRock } = {}
			local rocksCount = MRANDOM(8, 13)
			for i = 1, rocksCount do
				local debPart = makePart(
					Effects,
					FLOOR.Material,
					0,
					0,
					FLOOR.Color,
					"Debree",
					VT(1, 1, 1) * MRANDOM(2, 6),
					CF(RootPart.Position - VT(0, 6, 0)) * ANGLES(0, RAD((360 / rocksCount) * i), 0) * CF(0, 0, MRANDOM(16, 24)),
					true,
					false
				)
				table.insert(DEBREE, {
					part = debPart,
					orientation = debPart.Orientation,
					goalCf = CF(debPart.Position + VT(0, MRANDOM(3, 7) + 6, 0)),
				})
			end

			local flingNow = false
			local keyConn = UserInputService.InputBegan:Connect(function(input: InputObject, gp: boolean)
				if not gp and input.KeyCode == Enum.KeyCode.E then
					flingNow = true
				end
			end)
			trackConn(keyConn)

			for _ = 1, 35 do
				if destroyed or flingNow then
					break
				end
				Swait(1)
				for _, r in ipairs(DEBREE) do
					if r.part.Parent then
						r.part.CFrame = Clerp(r.part.CFrame, r.goalCf, 0.25)
						r.part.Orientation = r.orientation
					end
				end
			end

			keyConn:Disconnect()
			local launchDest = getAimPoint(250)

			for _, r in ipairs(DEBREE) do
				if destroyed or not r.part.Parent then
					continue
				end
				local rock = r.part
				rock.CFrame = CF(rock.Position, launchDest)
				for _ = 1, 45 do
					if destroyed or not rock.Parent then
						break
					end
					Swait(1)
					local rHit = Raycast(rock.Position, rock.CFrame.LookVector, 4, { Character, SHADOW, Effects, rock })
					if rHit then
						break
					end
					rock.CFrame = rock.CFrame * CF(0, 0, -4)
				end
				if rock.Parent then
					local hitList = findTargetsInRadius(rock.Position, 22)
					for _, t in ipairs(hitList) do
						t.humanoid:TakeDamage(MRANDOM(10, 15))
						applyImpulse(t.torso, (t.torso.Position - rock.Position).Unit * 70, 0.1)
					end
					WACKYEFFECT({
						Time = 14,
						EffectType = "Sphere",
						Size = rock.Size,
						Size2 = VT(30, 30, 30),
						Transparency = 0.6,
						Transparency2 = 1,
						CFrame = CF(rock.Position),
						Color = C3(1, 1, 1),
						SoundID = 174580476,
						SoundPitch = 1,
						SoundVolume = 3,
					})
					rock:Destroy()
				end
			end

			undoFacial()
		end

		REPLAY = false
		ATTACK = false
		Rooted = false
		applyRootedState()
	end

	local function Uppercut()
		if ATTACK or REPLAY or destroyed then
			return
		end
		ATTACK = true
		REPLAY = true
		Rooted = false
		Speed = 12
		applyRootedState()

		CreateSound(588693579, RightArm2, 4, MRANDOM(8, 12) / 10, false)
		for _ = 1, 5 do
			if destroyed then
				return
			end
			Swait(1)
			RootPart2.CFrame = Clerp(RootPart2.CFrame, RootPart.CFrame * CF(0, 3, -5), 0.35)
			WACKYEFFECT({
				Time = 10,
				EffectType = "Box",
				Size = RightArm2.Size,
				Size2 = RightArm2.Size * 1.15,
				Transparency = 0.2,
				Transparency2 = 1,
				CFrame = RightArm2.CFrame,
				Color = C3(1, 1, 1),
			})
		end

		local strikePos = (RightArm2.CFrame * CF(0, -2, 0)).Position
		local targets = findTargetsInRadius(strikePos, 15)
		local lifted: { LiftedEntry } = {}

		for _, entry in ipairs(targets) do
			local att = Instance.new("Attachment")
			att.Parent = entry.torso

			local ap = Instance.new("AlignPosition")
			ap.Attachment0 = att
			ap.Mode = Enum.PositionAlignmentMode.OneAttachment
			ap.Position = entry.torso.Position + VT(0, 22, 0)
			ap.MaxForce = 1e6
			ap.Responsiveness = 25
			ap.Parent = entry.torso

			CreateSound(260430117, entry.torso, 3, MRANDOM(8, 12) / 10, false)
			entry.humanoid:TakeDamage(MRANDOM(12, 22))
			table.insert(lifted, {
				model = entry.model,
				humanoid = entry.humanoid,
				root = entry.torso,
				alignPos = ap,
				attachment = att,
			})
		end

		local undoFacial = FacialShadow()
		local slamTriggered = false
		local HITTING = 0

		local slamConn = UserInputService.InputBegan:Connect(function(input: InputObject, gp: boolean)
			if not gp and input.KeyCode == Enum.KeyCode.R and not slamTriggered then
				slamTriggered = true
				HITTING += 1
			end
		end)
		trackConn(slamConn)

		for _ = 1, 30 do
			if destroyed or slamTriggered then
				break
			end
			Swait(1)
		end

		slamConn:Disconnect()

		for _, item in ipairs(lifted) do
			if item.alignPos.Parent then
				item.alignPos:Destroy()
			end
			if item.attachment.Parent then
				item.attachment:Destroy()
			end
			if item.root.Parent and item.humanoid.Health > 0 then
				CreateSound(260430117, item.root, 3, MRANDOM(8, 12) / 10, false)
				local downHit = Raycast(item.root.Position + VT(0, 4, 0), VT(0, -1, 0), 60, { item.model, Character, SHADOW, Effects })
				if downHit then
					item.root.CFrame = CF(downHit.Position + VT(0, 3, 0))
					if downHit.Instance:IsA("BasePart") then
						CreateFlyingDebree(downHit.Instance, CF(downHit.Position), 5, VT(1, 1, 1) * (MRANDOM(7, 15) / 20), 4, 30)
					end
				end
				item.humanoid:TakeDamage(MRANDOM(12, 18))
				applyImpulse(item.root, VT(0, -70, 0), 0.1)
			end
		end

		if #lifted > 0 then
			CreateSound(217767125, RightArm, 6, 1, false)
		end
		if HITTING > 0 then
			CreateSound(1535994137, Head, 6, 1, false)
		end

		undoFacial()
		Speed = 16
		REPLAY = false
		ATTACK = false
		Rooted = false
		applyRootedState()
	end

	local function TakeOn()
		if ATTACK or destroyed then
			return
		end
		ATTACK = true
		Rooted = true
		applyRootedState()

		CreateSound(1535994669, Head, 6, 1, false)
		for _ = 1, 24 do
			if destroyed then
				return
			end
			Swait(1)
			RootPart2.CFrame = Clerp(RootPart2.CFrame, RootPart.CFrame * CF(0, 6, 5), 0.12)
		end

		ATTACK = false
		Rooted = false
		applyRootedState()
	end

	local function cleanup()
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

		for _, inst in ipairs(owned) do
			if inst.Parent then
				inst:Destroy()
			end
		end
		table.clear(owned)
	end

	trackConn(UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or destroyed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Z then
			trackThread(Punch)
		elseif input.KeyCode == Enum.KeyCode.E then
			trackThread(Throw)
		elseif input.KeyCode == Enum.KeyCode.R then
			trackThread(Uppercut)
		elseif input.KeyCode == Enum.KeyCode.T then
			trackThread(function()
				Roar(nil)
			end)
		elseif input.KeyCode == Enum.KeyCode.Y then
			trackThread(TakeOn)
		end
	end))

	trackConn(Player.CharacterAdded:Connect(cleanup))
	trackConn(Humanoid.Died:Connect(cleanup))

	local accum = 0
	local stepSec = 1 / 60
	trackConn(RunService.Heartbeat:Connect(function(dt: number)
		if destroyed or not Character.Parent or Humanoid.Health <= 0 then
			cleanup()
			return
		end

		accum += math.min(numOr(dt, stepSec), 0.25)
		if accum < stepSec then
			return
		end
		accum -= stepSec

		SINE += CHANGE
		if WEAPONGUI and script.Parent ~= WEAPONGUI then
			pcall(function()
				script.Parent = WEAPONGUI
			end)
		end

		if Humanoid.MaxHealth ~= 200 then
			Humanoid.MaxHealth = 200
		end
		if Humanoid.Health > 0 and Humanoid.Health ~= 200 then
			Humanoid.Health = 200
		end

		if UNANCHOR then
			RootPart.Anchored = false
		end
		RootPart2.Anchored = true
		applyRootedState()

		local velHoriz = (RootPart.AssemblyLinearVelocity * VT(1, 0, 1)).Magnitude
		local velVert = RootPart.AssemblyLinearVelocity.Y
		local hitFloor = Raycast(RootPart.Position, VT(0, -1, 0), 4, { Character, SHADOW, Effects })

		if velVert > 1 and not hitFloor then
			ANIM = "Jump"
		elseif velVert < -1 and not hitFloor then
			ANIM = "Fall"
		elseif velHoriz < 1 and hitFloor then
			ANIM = "Idle"
		elseif velHoriz >= 1 and hitFloor then
			ANIM = "Walk"
		end

		if not ATTACK and SHADOW.Parent == Character then
			local bob = 0.25 * COS(SINE / 12)
			RootPart2.CFrame = Clerp(RootPart2.CFrame, RootPart.CFrame * CF(0, 6 + bob, 5), 0.1)
			RootJoint2.C0 = Clerp(
				RootJoint2.C0,
				ROOTC0 * CF(0, 0, bob) * ANGLES(RAD(-5 + 2 * SIN(SINE / 12)), RAD(15), RAD(35)),
				0.25
			)
			Neck2.C0 = Clerp(
				Neck2.C0,
				NECKC0 * CF(0, 0, 1 * SIZE - 1) * ANGLES(RAD(25 - 2 * SIN(SINE / 12)), 0, RAD(-35)),
				0.25
			)
			RightShoulder2.C0 = Clerp(
				RightShoulder2.C0,
				CF(1.5 * SIZE, 0.5 * SIZE, 0) * ANGLES(RAD(-35 + 15 * SIN(SINE / 12)), 0, RAD(60)) * RIGHTSHOULDERC0,
				0.25
			)
			LeftShoulder2.C0 = Clerp(
				LeftShoulder2.C0,
				CF(-1.5 * SIZE, 0.5 * SIZE, 0) * ANGLES(RAD(-35 + 15 * SIN(SINE / 12)), 0, RAD(-60)) * LEFTSHOULDERC0,
				0.25
			)
			RootJoint.C0 = Clerp(RootJoint.C0, ROOTC0 * CF(0, 0, 0.05 * COS(SINE / 12)) * ANGLES(0, 0, RAD(-15)), 0.35)
		end

		syncShadowVisuals()
	end))

	if not EQUIPPED then
		trackThread(Intro)
	end

	return {
		Destroy = cleanup,
	}
end

local _internalWarController = runInternalWar()
