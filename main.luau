--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	return
end

local function waitForCharacter(player: Player): Model
	local char = player.Character or player.CharacterAdded:Wait()
	char:WaitForChild("Humanoid")
	char:WaitForChild("HumanoidRootPart")
	char:WaitForChild("Torso")
	char:WaitForChild("Head")
	char:WaitForChild("Right Arm")
	char:WaitForChild("Left Arm")
	char:WaitForChild("Right Leg")
	char:WaitForChild("Left Leg")
	return char
end

local Character = waitForCharacter(LocalPlayer)
local Humanoid = Character:FindFirstChildOfClass("Humanoid") :: Humanoid
local RootPart = Character:FindFirstChild("HumanoidRootPart") :: BasePart
local Torso = Character:FindFirstChild("Torso") :: BasePart
local Head = Character:FindFirstChild("Head") :: BasePart
local RightArm = Character:FindFirstChild("Right Arm") :: BasePart
local LeftArm = Character:FindFirstChild("Left Arm") :: BasePart
local RightLeg = Character:FindFirstChild("Right Leg") :: BasePart
local LeftLeg = Character:FindFirstChild("Left Leg") :: BasePart
local Mouse = LocalPlayer:GetMouse()
local PlayerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui") :: PlayerGui

local RootJoint = RootPart:FindFirstChild("RootJoint") :: Motor6D
local Neck = Torso:FindFirstChild("Neck") :: Motor6D
local RightShoulder = Torso:FindFirstChild("Right Shoulder") :: Motor6D
local LeftShoulder = Torso:FindFirstChild("Left Shoulder") :: Motor6D
local RightHip = Torso:FindFirstChild("Right Hip") :: Motor6D
local LeftHip = Torso:FindFirstChild("Left Hip") :: Motor6D

type CleanupFn = () -> ()
local CleanupTasks: { CleanupFn } = {}
local ActiveConnections: { RBXScriptConnection } = {}
local ActiveThreads: { thread } = {}
local ActiveEffectsCount = 0
local MAX_CONCURRENT_EFFECTS = 48

local function trackConn(conn: RBXScriptConnection): RBXScriptConnection
	table.insert(ActiveConnections, conn)
	return conn
end

local function trackThread(co: thread): thread
	table.insert(ActiveThreads, co)
	return co
end

local function cleanupAll(): ()
	for i = #ActiveConnections, 1, -1 do
		local c = ActiveConnections[i]
		if c.Connected then
			c:Disconnect()
		end
	end
	table.clear(ActiveConnections)

	for i = #ActiveThreads, 1, -1 do
		local t = ActiveThreads[i]
		if coroutine.status(t) ~= "dead" then
			pcall(coroutine.close, t)
		end
	end
	table.clear(ActiveThreads)

	for i = #CleanupTasks, 1, -1 do
		pcall(CleanupTasks[i])
	end
	table.clear(CleanupTasks)
end

-- Executor-only asset & soundtrack helpers (isolated & guarded)
local SOUNDTRACK_FILE = "Internal.mp3"
local SOUNDTRACK_URL = "https://github.com/gObl00x/Soundtracks/raw/refs/heads/main/Internal.mp3"
local PLAYSONG = true

local function resolveCustomAsset(filePath: string): string?
	local env = getfenv()
	local assetFn = env.getcustomasset or env.getsynasset
	if type(assetFn) == "function" then
		local ok, res = pcall(assetFn, filePath)
		if ok and type(res) == "string" and #res > 0 then
			return res
		end
	end
	return nil
end

local function ensureExecutorSoundtrack(): string?
	local env = getfenv()
	local isFileFn = env.isfile
	local writeFileFn = env.writefile
	local httpFn = env.request or env.http_request

	if type(isFileFn) == "function" and type(writeFileFn) == "function" then
		local existsOk, exists = pcall(isFileFn, SOUNDTRACK_FILE)
		if not (existsOk and exists) then
			local downloadedBody: string? = nil
			if type(httpFn) == "function" then
				local reqOk, resp = pcall(httpFn, { Url = SOUNDTRACK_URL, Method = "GET" })
				if reqOk and type(resp) == "table" and type(resp.Body) == "string" then
					downloadedBody = resp.Body
				end
			elseif type(game.HttpGet) == "function" then
				local getOk, body = pcall(game.HttpGet, game, SOUNDTRACK_URL)
				if getOk and type(body) == "string" then
					downloadedBody = body
				end
			end
			if downloadedBody and #downloadedBody > 0 then
				pcall(writeFileFn, SOUNDTRACK_FILE, downloadedBody)
			end
		end
	end

	return resolveCustomAsset(SOUNDTRACK_FILE)
end

local sick = Instance.new("Sound")
sick.Name = "InternalWarBGM"
sick.Looped = true
sick.PlaybackSpeed = 1
sick.Volume = 1.5
sick.Parent = Character

local customSoundId = ensureExecutorSoundtrack()
if customSoundId then
	sick.SoundId = customSoundId
	sick.Playing = PLAYSONG
end

local IT = Instance.new
local CF = CFrame.new
local VT = Vector3.new
local RAD = math.rad
local C3 = Color3.new
local UD2 = UDim2.new
local BRICKC = BrickColor.new
local ANGLES = CFrame.Angles
local COS = math.cos
local ACOS = math.acos
local SIN = math.sin
local MRANDOM = math.random

local Animation_Speed = 3
local Frame_Speed = 1 / 60
local Speed = 16
local ROOTC0 = CF(0, 0, 0) * ANGLES(RAD(-90), RAD(0), RAD(180))
local NECKC0 = CF(0, 1, 0) * ANGLES(RAD(-90), RAD(0), RAD(180))
local RIGHTSHOULDERC0 = CF(-0.5, 0, 0) * ANGLES(RAD(0), RAD(90), RAD(0))
local LEFTSHOULDERC0 = CF(0.5, 0, 0) * ANGLES(RAD(0), RAD(-90), RAD(0))
local DAMAGEMULTIPLIER = 1
local ANIM = "Idle"
local ATTACK = false
local EQUIPPED = false
local HOLD = false
local Rooted = false
local Disable_Jump = false
local SINE = 0
local KEYHOLD = false
local CHANGE = 2 / Animation_Speed
local VALUE1 = false
local VALUE2 = false
local REPLAY = false
local UNANCHOR = true
local ROAR = 528589078
local E = 1.32

local WEAPONGUI = IT("ScreenGui")
WEAPONGUI.Name = "Weapon GUI"
WEAPONGUI.Parent = PlayerGui
table.insert(CleanupTasks, function()
	WEAPONGUI:Destroy()
end)

local previousArchivable = Character.Archivable
Character.Archivable = true
local SHADOW = Character:Clone()
Character.Archivable = previousArchivable

SHADOW.Parent = nil
SHADOW.Name = LocalPlayer.Name .. "'s War"
table.insert(CleanupTasks, function()
	SHADOW:Destroy()
end)

local RootPart2 = SHADOW:WaitForChild("HumanoidRootPart") :: BasePart
local Torso2 = SHADOW:WaitForChild("Torso") :: BasePart
local Head2 = SHADOW:WaitForChild("Head") :: BasePart
local RightArm2 = SHADOW:WaitForChild("Right Arm") :: BasePart
local LeftArm2 = SHADOW:WaitForChild("Left Arm") :: BasePart
local RightLeg2 = SHADOW:WaitForChild("Right Leg") :: BasePart
local LeftLeg2 = SHADOW:WaitForChild("Left Leg") :: BasePart
local RootJoint2 = RootPart2:WaitForChild("RootJoint") :: Motor6D
local Neck2 = Torso2:WaitForChild("Neck") :: Motor6D
local RightShoulder2 = Torso2:WaitForChild("Right Shoulder") :: Motor6D
local LeftShoulder2 = Torso2:WaitForChild("Left Shoulder") :: Motor6D
local RightHip2 = Torso2:WaitForChild("Right Hip") :: Motor6D
local LeftHip2 = Torso2:WaitForChild("Left Hip") :: Motor6D
SHADOW.PrimaryPart = RootPart2

local Effects = IT("Folder")
Effects.Name = "Effects"
Effects.Parent = Character
table.insert(CleanupTasks, function()
	Effects:Destroy()
end)

local ANIMATE = Character:FindFirstChild("Animate")

local ArtificialHB = Instance.new("BindableEvent")
ArtificialHB.Name = "ArtificialHB"
ArtificialHB.Parent = script

local frame = Frame_Speed
local tf = 0
local allowframeloss = false
local tossremainder = false

trackConn(RunService.Heartbeat:Connect(function(s: number)
	tf += s
	if tf >= frame then
		if allowframeloss then
			ArtificialHB:Fire()
		else
			local steps = math.min(math.floor(tf / frame), 4)
			for _ = 1, steps do
				ArtificialHB:Fire()
			end
		end
		if tossremainder then
			tf = 0
		else
			tf -= frame * math.floor(tf / frame)
		end
	end
end))

local function makeRayParams(ignoreList: { Instance }): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignoreList
	params.IgnoreWater = true
	return params
end

local function Raycast(POSITION: Vector3, DIRECTION: Vector3, RANGE: number, IGNOREDESCENDANTS: { Instance }?): (BasePart?, Vector3, Vector3)
	local unitDir = DIRECTION.Magnitude > 1e-5 and DIRECTION.Unit or VT(0, -1, 0)
	local params = makeRayParams(IGNOREDESCENDANTS or { Character, SHADOW, Effects })
	local result = workspace:Raycast(POSITION, unitDir * RANGE, params)
	if result then
		return result.Instance, result.Position, result.Normal
	end
	return nil, POSITION + unitDir * RANGE, VT(0, 1, 0)
end

local function Swait(NUMBER: number?): ()
	local count = NUMBER or 1
	if count <= 0 then
		ArtificialHB.Event:Wait()
		return
	end
	for _ = 1, count do
		ArtificialHB.Event:Wait()
	end
end

local function CreateMesh(
	MESH: string,
	PARENT: Instance,
	MESHTYPE: Enum.MeshType?,
	MESHID: string,
	TEXTUREID: string,
	SCALE: Vector3,
	OFFSET: Vector3?
): DataModelMesh
	local NEWMESH = IT(MESH) :: DataModelMesh
	if NEWMESH:IsA("SpecialMesh") then
		if MESHTYPE then
			NEWMESH.MeshType = MESHTYPE
		end
		if MESHID ~= "nil" and MESHID ~= "" then
			NEWMESH.MeshId = "http://www.roblox.com/asset/?id=" .. MESHID
		end
		if TEXTUREID ~= "nil" and TEXTUREID ~= "" then
			NEWMESH.TextureId = "http://www.roblox.com/asset/?id=" .. TEXTUREID
		end
		NEWMESH.Offset = OFFSET or VT(0, 0, 0)
		NEWMESH.Scale = SCALE
	elseif NEWMESH:IsA("BlockMesh") then
		NEWMESH.Scale = SCALE
	end
	NEWMESH.Parent = PARENT
	return NEWMESH
end

local function CreatePart(
	_FORMFACTOR: number,
	PARENT: Instance,
	MATERIAL: Enum.Material,
	REFLECTANCE: number,
	TRANSPARENCY: number,
	BRICKCOLOR: string,
	NAME: string,
	SIZE: Vector3,
	ANCHOR: boolean?
): Part
	local NEWPART = IT("Part")
	NEWPART.Reflectance = REFLECTANCE
	NEWPART.Transparency = TRANSPARENCY
	NEWPART.CanCollide = false
	NEWPART.CanTouch = false
	NEWPART.CanQuery = false
	NEWPART.Locked = true
	NEWPART.Anchored = (ANCHOR ~= false)
	NEWPART.BrickColor = BRICKC(tostring(BRICKCOLOR))
	NEWPART.Name = NAME
	NEWPART.Size = SIZE
	NEWPART.Position = Torso.Position
	NEWPART.Material = MATERIAL
	NEWPART:BreakJoints()
	NEWPART.Parent = PARENT
	return NEWPART
end

local function QuaternionFromCFrame(cf: CFrame): (number, number, number, number)
	local _, _, _, m00, m01, m02, m10, m11, m12, m20, m21, m22 = cf:GetComponents()
	local trace = m00 + m11 + m22
	if trace > 0 then
		local s = math.sqrt(1 + trace)
		local recip = 0.5 / s
		return (m21 - m12) * recip, (m02 - m20) * recip, (m10 - m01) * recip, s * 0.5
	end
	local i = 0
	if m00 < m11 then
		i = 1
	end
	if m22 > (i == 0 and m00 or m11) then
		i = 2
	end
	if i == 0 then
		local s = math.sqrt(m00 - m11 - m22 + 1)
		local recip = 0.5 / s
		return 0.5 * s, (m10 + m01) * recip, (m20 + m02) * recip, (m21 - m12) * recip
	elseif i == 1 then
		local s = math.sqrt(m11 - m22 - m00 + 1)
		local recip = 0.5 / s
		return (m01 + m10) * recip, 0.5 * s, (m21 + m12) * recip, (m02 - m20) * recip
	else
		local s = math.sqrt(m22 - m00 - m11 + 1)
		local recip = 0.5 / s
		return (m02 + m20) * recip, (m12 + m21) * recip, 0.5 * s, (m10 - m01) * recip
	end
end

local function QuaternionToCFrame(px: number, py: number, pz: number, x: number, y: number, z: number, w: number): CFrame
	local xs, ys, zs = x + x, y + y, z + z
	local wx, wy, wz = w * xs, w * ys, w * zs
	local xx = x * xs
	local xy = x * ys
	local xz = x * zs
	local yy = y * ys
	local yz = y * zs
	local zz = z * zs
	return CF(px, py, pz, 1 - (yy + zz), xy - wz, xz + wy, xy + wz, 1 - (xx + zz), yz - wx, xz - wy, yz + wx, 1 - (xx + yy))
end

local function QuaternionSlerp(
	a: { number },
	b: { number },
	t: number
): (number, number, number, number)
	local cosTheta = a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4]
	local startInterp = 0
	local finishInterp = 0
	if cosTheta >= 1.0E-4 then
		if 1 - cosTheta > 1.0E-4 then
			local theta = ACOS(math.clamp(cosTheta, -1, 1))
			local invSinTheta = 1 / SIN(theta)
			startInterp = SIN((1 - t) * theta) * invSinTheta
			finishInterp = SIN(t * theta) * invSinTheta
		else
			startInterp = 1 - t
			finishInterp = t
		end
	elseif 1 + cosTheta > 1.0E-4 then
		local theta = ACOS(math.clamp(-cosTheta, -1, 1))
		local invSinTheta = 1 / SIN(theta)
		startInterp = SIN((t - 1) * theta) * invSinTheta
		finishInterp = SIN(t * theta) * invSinTheta
	else
		startInterp = t - 1
		finishInterp = t
	end
	return a[1] * startInterp + b[1] * finishInterp,
		a[2] * startInterp + b[2] * finishInterp,
		a[3] * startInterp + b[3] * finishInterp,
		a[4] * startInterp + b[4] * finishInterp
end

local function Clerp(a: CFrame, b: CFrame, t: number): CFrame
	local alpha = math.clamp(t, 0, 1)
	local qa = { QuaternionFromCFrame(a) }
	local qb = { QuaternionFromCFrame(b) }
	local ax, ay, az = a.X, a.Y, a.Z
	local bx, by, bz = b.X, b.Y, b.Z
	local _t = 1 - alpha
	return QuaternionToCFrame(_t * ax + alpha * bx, _t * ay + alpha * by, _t * az + alpha * bz, QuaternionSlerp(qa, qb, alpha))
end

local function CreateFrame(
	PARENT: Instance,
	TRANSPARENCY: number,
	BORDERSIZEPIXEL: number,
	POSITION: UDim2,
	SIZE: UDim2,
	COLOR: Color3,
	BORDERCOLOR: Color3,
	NAME: string
): Frame
	local frameObj = IT("Frame")
	frameObj.BackgroundTransparency = TRANSPARENCY
	frameObj.BorderSizePixel = BORDERSIZEPIXEL
	frameObj.Position = POSITION
	frameObj.Size = SIZE
	frameObj.BackgroundColor3 = COLOR
	frameObj.BorderColor3 = BORDERCOLOR
	frameObj.Name = NAME
	frameObj.Parent = PARENT
	return frameObj
end

local function CreateLabel(
	PARENT: Instance,
	TEXT: string,
	TEXTCOLOR: Color3,
	TEXTFONTSIZE: number,
	TEXTFONT: Enum.Font,
	TRANSPARENCY: number,
	BORDERSIZEPIXEL: number,
	STROKETRANSPARENCY: number,
	NAME: string
): TextLabel
	local label = IT("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UD2(1, 0, 1, 0)
	label.Position = UD2(0, 0, 0, 0)
	label.TextColor3 = TEXTCOLOR
	label.TextStrokeTransparency = STROKETRANSPARENCY
	label.TextTransparency = TRANSPARENCY
	label.TextSize = TEXTFONTSIZE
	label.Font = TEXTFONT
	label.BorderSizePixel = BORDERSIZEPIXEL
	label.TextScaled = false
	label.Text = TEXT
	label.Name = NAME
	label.Parent = PARENT
	return label
end

local function CreateWeldOrSnapOrMotor(
	TYPE: string,
	PARENT: Instance,
	PART0: BasePart,
	PART1: BasePart,
	C0: CFrame,
	C1: CFrame
): JointInstance
	local NEWWELD = IT(TYPE) :: JointInstance
	NEWWELD.Part0 = PART0
	NEWWELD.Part1 = PART1
	NEWWELD.C0 = C0
	NEWWELD.C1 = C1
	NEWWELD.Parent = PARENT
	return NEWWELD
end

local function CreateSound(ID: number, PARENT: Instance, VOLUME: number, PITCH: number, DOESLOOP: boolean): Sound
	local NEWSOUND = Instance.new("Sound")
	NEWSOUND.EmitterSize = VOLUME * 5
	NEWSOUND.Volume = VOLUME
	NEWSOUND.PlaybackSpeed = PITCH
	NEWSOUND.SoundId = "http://www.roblox.com/asset/?id=" .. tostring(ID)
	NEWSOUND.Looped = DOESLOOP
	NEWSOUND.Parent = PARENT
	NEWSOUND:Play()

	if not DOESLOOP then
		trackThread(task.spawn(function()
			local elapsed = 0
			while NEWSOUND.Parent ~= nil and NEWSOUND.Playing and elapsed < 20 do
				task.wait(0.25)
				elapsed += 0.25
			end
			if NEWSOUND.Parent ~= nil then
				NEWSOUND:Destroy()
			end
		end))
	end
	return NEWSOUND
end

type EffectSpec = {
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

local function WACKYEFFECT(Table: EffectSpec): ()
	if ActiveEffectsCount >= MAX_CONCURRENT_EFFECTS then
		return
	end
	ActiveEffectsCount += 1

	local TYPE = Table.EffectType or "Sphere"
	local SIZE = Table.Size or VT(1, 1, 1)
	local ENDSIZE = Table.Size2 or VT(0, 0, 0)
	local TRANSPARENCY = Table.Transparency or 0
	local ENDTRANSPARENCY = Table.Transparency2 or 1
	local CFRAME = Table.CFrame or Torso.CFrame
	local MOVEDIRECTION = Table.MoveToPos
	local ROTATION1 = Table.RotationX or 0
	local ROTATION2 = Table.RotationY or 0
	local ROTATION3 = Table.RotationZ or 0
	local MATERIAL = Table.Material or Enum.Material.Neon
	local COLOR = Table.Color or C3(1, 1, 1)
	local TIME = math.max(Table.Time or 30, 1)
	local SOUNDID = Table.SoundID
	local SOUNDPITCH = Table.SoundPitch
	local SOUNDVOLUME = Table.SoundVolume

	trackThread(task.spawn(function()
		local EFFECT = CreatePart(3, Effects, MATERIAL, 0, TRANSPARENCY, "Pearl", "Effect", VT(1, 1, 1), true)
		EFFECT.Color = COLOR
		local SOUND: Sound? = nil
		if SOUNDID and SOUNDPITCH and SOUNDVOLUME then
			SOUND = CreateSound(SOUNDID, EFFECT, SOUNDVOLUME, SOUNDPITCH, false)
		end

		local MSH: DataModelMesh? = nil
		if TYPE == "Sphere" then
			MSH = CreateMesh("SpecialMesh", EFFECT, Enum.MeshType.Sphere, "", "", SIZE, VT(0, 0, 0))
		elseif TYPE == "Block" or TYPE == "Box" then
			MSH = CreateMesh("BlockMesh", EFFECT, nil, "", "", SIZE, nil)
		elseif TYPE == "Wave" then
			MSH = CreateMesh("SpecialMesh", EFFECT, Enum.MeshType.FileMesh, "20329976", "", SIZE, VT(0, 0, -SIZE.X / 8))
		elseif TYPE == "Ring" then
			MSH = CreateMesh("SpecialMesh", EFFECT, Enum.MeshType.FileMesh, "559831844", "", VT(SIZE.X, SIZE.X, 0.1), VT(0, 0, 0))
		elseif TYPE == "Slash" then
			MSH = CreateMesh("SpecialMesh", EFFECT, Enum.MeshType.FileMesh, "662586858", "", VT(SIZE.X / 10, 0, SIZE.X / 10), VT(0, 0, 0))
		elseif TYPE == "Round Slash" then
			MSH = CreateMesh("SpecialMesh", EFFECT, Enum.MeshType.FileMesh, "662585058", "", VT(SIZE.X / 10, 0, SIZE.X / 10), VT(0, 0, 0))
		elseif TYPE == "Swirl" then
			MSH = CreateMesh("SpecialMesh", EFFECT, Enum.MeshType.FileMesh, "1051557", "", SIZE, VT(0, 0, 0))
		elseif TYPE == "Skull" then
			MSH = CreateMesh("SpecialMesh", EFFECT, Enum.MeshType.FileMesh, "4770583", "", SIZE, VT(0, 0, 0))
		elseif TYPE == "Crystal" then
			MSH = CreateMesh("SpecialMesh", EFFECT, Enum.MeshType.FileMesh, "9756362", "", SIZE, VT(0, 0, 0))
		end

		local MOVESPEED = 0
		if MOVEDIRECTION then
			MOVESPEED = (CFRAME.Position - MOVEDIRECTION).Magnitude / TIME
		end
		local GROWTH = SIZE - ENDSIZE
		local TRANS = TRANSPARENCY - ENDTRANSPARENCY

		if TYPE == "Block" then
			EFFECT.CFrame = CFRAME * ANGLES(RAD(MRANDOM(0, 360)), RAD(MRANDOM(0, 360)), RAD(MRANDOM(0, 360)))
		else
			EFFECT.CFrame = CFRAME
		end

		for _ = 1, TIME do
			if EFFECT.Parent == nil then
				break
			end
			Swait()
			if MSH and (MSH:IsA("SpecialMesh") or MSH:IsA("BlockMesh")) then
				MSH.Scale = MSH.Scale - GROWTH / TIME
				if TYPE == "Wave" and MSH:IsA("SpecialMesh") then
					MSH.Offset = VT(0, 0, -MSH.Scale.X / 8)
				end
			end
			EFFECT.Transparency = math.clamp(EFFECT.Transparency - TRANS / TIME, 0, 1)
			if TYPE == "Block" then
				EFFECT.CFrame = CFRAME * ANGLES(RAD(MRANDOM(0, 360)), RAD(MRANDOM(0, 360)), RAD(MRANDOM(0, 360)))
			else
				EFFECT.CFrame = EFFECT.CFrame * ANGLES(RAD(ROTATION1), RAD(ROTATION2), RAD(ROTATION3))
			end
			if MOVEDIRECTION then
				local ORI = EFFECT.Orientation
				EFFECT.CFrame = CF(EFFECT.Position, MOVEDIRECTION) * CF(0, 0, -MOVESPEED)
				EFFECT.Orientation = ORI
			end
		end

		if SOUND and SOUND.Parent ~= nil then
			local waitSteps = 0
			while SOUND.Playing and waitSteps < 40 do
				Swait(2)
				waitSteps += 1
			end
		end

		if EFFECT.Parent ~= nil then
			EFFECT:Destroy()
		end
		ActiveEffectsCount = math.max(ActiveEffectsCount - 1, 0)
	end))
end

local function GetRoot(MODEL: Model, ROOT: boolean): BasePart?
	if ROOT then
		local hrp = MODEL:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			return hrp
		end
	end
	local torso = MODEL:FindFirstChild("Torso") or MODEL:FindFirstChild("UpperTorso")
	if torso and torso:IsA("BasePart") then
		return torso
	end
	return nil
end

local function queryTargetModelsInRadius(origin: Vector3, radius: number): { Model }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { Character, SHADOW, Effects }

	local parts = workspace:GetPartBoundsInRadius(origin, radius, params)
	local seenModels: { [Model]: boolean } = {}
	local result: { Model } = {}

	for _, part in ipairs(parts) do
		local model = part:FindFirstAncestorOfClass("Model")
		if model and model ~= Character and model ~= SHADOW and not seenModels[model] then
			if model:FindFirstChildOfClass("Humanoid") then
				seenModels[model] = true
				table.insert(result, model)
			end
		end
	end
	return result
end

local function FacialShadow(): () -> ()
	local SHADOWS: { Part } = {}
	local headMesh = Head:FindFirstChildOfClass("SpecialMesh")
	for i = 1, 16 do
		local FACE = CreatePart(3, Effects, Enum.Material.Fabric, 0, 0 + (i - 1) / 16.2, "Dark stone grey", "FaceGradient", VT(1.01, 0.65, 1.01), false)
		FACE.Color = C3(0, 0, 0)
		if headMesh then
			headMesh:Clone().Parent = FACE
		end
		CreateWeldOrSnapOrMotor("Weld", Head, Head, FACE, CF(0, 0.45 - (i - 1) / 25, 0), CF(0, 0, 0))
		table.insert(SHADOWS, FACE)
	end
	return function(): ()
		for i = 1, #SHADOWS do
			local s = SHADOWS[i]
			if s.Parent ~= nil then
				s:Destroy()
			end
		end
	end
end

local function CreateFlyingDebree(FLOOR: BasePart?, POSITION: CFrame, AMOUNT: number, BLOCKSIZE: Vector3, SWAIT: number, STRENGTH: number): ()
	if not FLOOR then
		return
	end
	for _ = 1, AMOUNT do
		local DEBREE = CreatePart(3, Effects, FLOOR.Material, FLOOR.Reflectance, FLOOR.Transparency, "Peal", "Debree", BLOCKSIZE, false)
		DEBREE.Color = FLOOR.Color
		DEBREE.CFrame = POSITION * ANGLES(RAD(MRANDOM(-360, 360)), RAD(MRANDOM(-360, 360)), RAD(MRANDOM(-360, 360)))
		DEBREE.AssemblyLinearVelocity = VT(MRANDOM(-STRENGTH, STRENGTH), MRANDOM(-STRENGTH, STRENGTH), MRANDOM(-STRENGTH, STRENGTH))
		trackThread(task.spawn(function()
			Swait(10)
			if DEBREE.Parent ~= nil then
				DEBREE.Parent = workspace
				DEBREE.CanCollide = true
				Debris:AddItem(DEBREE, SWAIT)
			end
		end))
	end
end

local SIZE = 2
RootPart2.Size = RootPart.Size * SIZE
Torso2.Size = Torso.Size * SIZE
RightArm2.Size = RightArm.Size * SIZE
RightLeg2.Size = RightLeg.Size * SIZE
LeftArm2.Size = LeftArm.Size * SIZE
LeftLeg2.Size = LeftLeg.Size * SIZE
RootJoint2.C0 = ROOTC0 * CF(0, 0, 0) * ANGLES(RAD(0), RAD(0), RAD(0))
RootJoint2.C1 = ROOTC0 * CF(0, 0, 0) * ANGLES(RAD(0), RAD(0), RAD(0))
Neck2.C0 = NECKC0 * CF(0, 0, 0 + (1 * SIZE - 1)) * ANGLES(RAD(0), RAD(0), RAD(0))
Neck2.C1 = CF(0, -0.5 * SIZE, 0) * ANGLES(RAD(-90), RAD(0), RAD(180))
RightShoulder2.C1 = CF(0, 0.5 * SIZE, -0.35 * SIZE)
LeftShoulder2.C1 = CF(0, 0.5 * SIZE, -0.35 * SIZE)
RightHip2.C0 = CF(1 * SIZE, -1 * SIZE, 0) * ANGLES(RAD(0), RAD(90), RAD(0))
LeftHip2.C0 = CF(-1 * SIZE, -1 * SIZE, 0) * ANGLES(RAD(0), RAD(-90), RAD(0))
RightHip2.C1 = CF(0.5 * SIZE, 1 * SIZE, 0) * ANGLES(RAD(0), RAD(90), RAD(0))
LeftHip2.C1 = CF(-0.5 * SIZE, 1 * SIZE, 0) * ANGLES(RAD(0), RAD(-90), RAD(0))
Head2.Size = VT(1, 1, 1) * SIZE
RootJoint2.Parent = RootPart
Neck2.Parent = Torso
RightShoulder2.Parent = Torso
LeftShoulder2.Parent = Torso
RightHip2.Parent = Torso
LeftHip2.Parent = Torso

local SKILLTEXTCOLOR = C3(1, 1, 1)
local SKILLFONT = Enum.Font.Fantasy
local SKILLTEXTSIZE = 6
local ATTACKS = { "Z-Tremor Punch", "E-Meteor Impact", "R-Uppercut" }
for i = 1, #ATTACKS do
	local SKILLFRAME = CreateFrame(WEAPONGUI, 1, 2, UD2(0.05, 0, 0.9 - 0.04 * i, 0), UD2(0.26, 0, 0.07, 0), C3(0, 0, 0), C3(0, 0, 0), "Skill Frame")
	local SKILLTEXT = CreateLabel(SKILLFRAME, "[" .. ATTACKS[i] .. "]", SKILLTEXTCOLOR, SKILLTEXTSIZE, SKILLFONT, 0, 2, 0, "Skill text")
	SKILLTEXT.TextXAlignment = Enum.TextXAlignment.Left
end

local function ApplyDamage(HUM: Humanoid, Damage: number): ()
	if HUM.Health ~= HUM.Health or Damage ~= Damage then
		return
	end
	local dmg = Damage * DAMAGEMULTIPLIER
	if HUM.Health < 2000 then
		if HUM.Health - dmg > 0 then
			HUM.Health -= dmg
		else
			local parentModel = HUM.Parent
			if parentModel then
				parentModel:BreakJoints()
			end
		end
	else
		local parentModel = HUM.Parent
		if parentModel then
			parentModel:BreakJoints()
		end
	end
end

local function ApplyAoE(POSITION: Vector3, RANGE: number, MINDMG: number, MAXDMG: number, FLING: number, INSTAKILL: boolean): ()
	local targets = queryTargetModelsInRadius(POSITION, RANGE)
	for _, CHILD in ipairs(targets) do
		local HUM = CHILD:FindFirstChildOfClass("Humanoid")
		local TORSO = GetRoot(CHILD, false)
		if HUM and TORSO then
			if INSTAKILL then
				CHILD:BreakJoints()
			else
				ApplyDamage(HUM, MRANDOM(MINDMG, MAXDMG))
			end
			if FLING > 0 then
				local dir = (TORSO.Position - POSITION)
				local unit = dir.Magnitude > 1e-4 and dir.Unit or VT(0, 1, 0)
				for _, c in ipairs(CHILD:GetChildren()) do
					if c:IsA("BasePart") then
						c.AssemblyLinearVelocity = unit * FLING
					end
				end
			end
		end
	end
end

local function Intro(): ()
	EQUIPPED = true
	ATTACK = true
	Rooted = true
	Disable_Jump = true
	Humanoid.WalkSpeed = 0

	local doneStance = false
	trackThread(task.spawn(function()
		repeat
			Swait()
			RootPart2.Anchored = true
			for _, c in ipairs(SHADOW:GetChildren()) do
				if c:IsA("BasePart") then
					c.Color = C3(1, 1, 1)
					if c ~= RootPart2 then
						c.Transparency = math.clamp(E + 0.15 * SIN(SINE / 12), 0, 1)
					end
					for _, child in ipairs(c:GetChildren()) do
						if child:IsA("Decal") then
							child:Destroy()
						end
					end
					c.CanCollide = false
					c.Material = Enum.Material.Neon
				end
			end
			RootJoint.C0 = Clerp(RootJoint.C0, ROOTC0 * CF(0, 0, 0) * ANGLES(RAD(-5), RAD(0), RAD(-35)), 1 / Animation_Speed)
			Neck.C0 = Clerp(Neck.C0, NECKC0 * CF(0, 0, 0) * ANGLES(RAD(0), RAD(0), RAD(35)), 1 / Animation_Speed)
			RightShoulder.C0 = Clerp(RightShoulder.C0, CF(1.5, 0.5, 0) * ANGLES(RAD(-1), RAD(0), RAD(3)) * RIGHTSHOULDERC0, 1 / Animation_Speed)
			LeftShoulder.C0 = Clerp(LeftShoulder.C0, CF(-1.5, 0.5, 0) * ANGLES(RAD(-1), RAD(0), RAD(-3)) * LEFTSHOULDERC0, 1 / Animation_Speed)
			RightHip.C0 = Clerp(RightHip.C0, CF(1, -1, -0.01) * ANGLES(RAD(-12), RAD(80), RAD(0)) * ANGLES(RAD(-2), RAD(0), RAD(0)), 1 / Animation_Speed)
			LeftHip.C0 = Clerp(LeftHip.C0, CF(-1, -1, -0.01) * ANGLES(RAD(0), RAD(-60), RAD(0)) * ANGLES(RAD(-2), RAD(0), RAD(0)), 1 / Animation_Speed)
		until doneStance or ATTACK == false
	end))

	Swait(30)
	SHADOW.Parent = Character
	SHADOW:PivotTo(RootPart.CFrame * CF(0, -20, 5))
	local _, groundPos = Raycast((RootPart.CFrame * CF(0, 0, 5)).Position, VT(0, -1, 0), 8, { Character, SHADOW, Effects })

	for _ = 1, 180 do
		Swait()
		E = math.max(E - 0.0044, 0.15)
		local AREA = CF(groundPos) * ANGLES(RAD(0), RAD(MRANDOM(0, 360)), RAD(0)) * CF(0, 0, MRANDOM(2, 18))
		WACKYEFFECT({
			Time = MRANDOM(18, 50),
			EffectType = "Sphere",
			Size = VT(1, 1, 1),
			Size2 = VT(0, 45, 0),
			Transparency = 0,
			Transparency2 = 0,
			CFrame = AREA,
			MoveToPos = AREA.Position + VT(0, MRANDOM(35, 160), 0),
			Material = Enum.Material.Neon,
			Color = C3(1, 1, 1),
		})
		RootPart2.CFrame = Clerp(RootPart2.CFrame, RootPart.CFrame * CF(0, 6, 5), 0.02)
		RootJoint2.C0 = Clerp(RootJoint2.C0, ROOTC0 * CF(0, 0, 0) * ANGLES(RAD(-5), RAD(0), RAD(0)), 1 / Animation_Speed)
		Neck2.C0 = Clerp(Neck2.C0, NECKC0 * CF(0, 0, 0 + (1 * SIZE - 1)) * ANGLES(RAD(-25), RAD(0), RAD(0)), 1 / Animation_Speed)
		RightShoulder2.C0 = Clerp(RightShoulder2.C0, CF(1.5 * SIZE, 0.5 * SIZE, 0) * ANGLES(RAD(-15), RAD(0), RAD(45)) * RIGHTSHOULDERC0, 1 / Animation_Speed)
		LeftShoulder2.C0 = Clerp(LeftShoulder2.C0, CF(-1.5 * SIZE, 0.5 * SIZE, 0) * ANGLES(RAD(-15), RAD(0), RAD(-45)) * LEFTSHOULDERC0, 1 / Animation_Speed)
		RightHip2.C0 = Clerp(RightHip2.C0, CF(1 * SIZE, -0.7 * SIZE, -0.5 * SIZE) * ANGLES(RAD(-25), RAD(80), RAD(0)), 1 / Animation_Speed)
		LeftHip2.C0 = Clerp(LeftHip2.C0, CF(-1 * SIZE, -0.7 * SIZE, -0.5 * SIZE) * ANGLES(RAD(-25), RAD(-80), RAD(0)), 1 / Animation_Speed)
	end

	CreateSound(ROAR, Head2, 10, 1, false)
	for _ = 1, 60 do
		Swait()
		RootPart2.CFrame = Clerp(RootPart2.CFrame, RootPart.CFrame * CF(0, 6, 5), 0.1)
		RootJoint2.C0 = Clerp(RootJoint2.C0, ROOTC0 * CF(0, 0, 0) * ANGLES(RAD(35), RAD(0), RAD(0)), 1 / Animation_Speed)
		Neck2.C0 = Clerp(Neck2.C0, NECKC0 * CF(0, 0, 0 + (1 * SIZE - 1)) * ANGLES(RAD(-35), RAD(0), RAD(0)), 1 / Animation_Speed)
		RightShoulder2.C0 = Clerp(RightShoulder2.C0, CF(1.5 * SIZE, 0.5 * SIZE, 0) * ANGLES(RAD(-45), RAD(0), RAD(25)) * RIGHTSHOULDERC0, 1 / Animation_Speed)
		LeftShoulder2.C0 = Clerp(LeftShoulder2.C0, CF(-1.5 * SIZE, 0.5 * SIZE, 0) * ANGLES(RAD(-45), RAD(0), RAD(-25)) * LEFTSHOULDERC0, 1 / Animation_Speed)
	end

	doneStance = true
	ATTACK = false
	Rooted = false
end

local function Roar(TABLE: { Model }?): ()
	ATTACK = true
	Rooted = true
	local stoppedStance = false
	trackThread(task.spawn(function()
		repeat
			Swait()
			RootPart2.CFrame = Clerp(RootPart2.CFrame, RootPart.CFrame * CF(0, 8, 0), 0.1)
			RootJoint.C0 = Clerp(RootJoint.C0, ROOTC0 * CF(0, 0, 0), 0.15 / Animation_Speed)
			Neck.C0 = Clerp(Neck.C0, NECKC0 * CF(0, 0, 0) * ANGLES(RAD(35), RAD(0), RAD(0)), 0.15 / Animation_Speed)
		until stoppedStance
	end))

	CreateSound(ROAR, Effects, 4, 1, false)
	if TABLE then
		for idx = 1, #TABLE do
			local model = TABLE[idx]
			local hum = model:FindFirstChildOfClass("Humanoid")
			local root = GetRoot(model, true)
			if hum and root then
				ApplyDamage(hum, MRANDOM(25, 50))
				local dir = root.Position - RootPart.Position
				local unit = dir.Magnitude > 1e-4 and dir.Unit or VT(0, 1, 0)
				root.AssemblyLinearVelocity = unit * 150
			end
		end
	end

	for _ = 1, 45 do
		Swait()
		local hitFloor, hitPos = Raycast(RootPart2.Position, VT(0, -1, 0), 32, { Character, SHADOW, Effects })
		if hitFloor then
			CreateFlyingDebree(hitFloor, CF(hitPos), 1, VT(1, 1, 1) * MRANDOM(7, 15) / 10, 5, 60)
		end
		WACKYEFFECT({
			EffectType = "Wave",
			Size = VT(20, 1, 20),
			Size2 = VT(25 + MRANDOM(0, 8), 7, 25 + MRANDOM(0, 8)),
			Transparency = 0.9,
			Transparency2 = 1,
			CFrame = CF(hitPos) * ANGLES(RAD(0), RAD(MRANDOM(0, 360)), RAD(0)),
			RotationY = 5,
			Material = Enum.Material.Neon,
			Color = C3(1, 1, 1),
		})
	end

	stoppedStance = true
	ATTACK = false
	Rooted = false
end

local function Punch(): ()
	ATTACK = true
	Rooted = false
	Speed = 12
	CreateSound(588693579, RightArm2, 6, MRANDOM(8, 12) / 10, false)

	for _ = 1, 12 do
		Swait()
		WACKYEFFECT({
			EffectType = "Box",
			Size = RightArm2.Size,
			Size2 = RightArm2.Size,
			Transparency = RightArm2.Transparency,
			Transparency2 = 1,
			CFrame = RightArm2.CFrame,
			Material = Enum.Material.Neon,
			Color = C3(1, 1, 1),
		})
		RootPart2.CFrame = Clerp(RootPart2.CFrame, RootPart.CFrame * CF(0, 3, -5), 0.4)
		RootJoint2.C0 = Clerp(RootJoint2.C0, ROOTC0 * CF(0, 0, 0) * ANGLES(RAD(45), RAD(0), RAD(45)), 0.5 / Animation_Speed)
	end

	local hitPoint = (RightArm2.CFrame * CF(0, -2, 0)).Position
	local targets = queryTargetModelsInRadius(hitPoint, 15)
	for _, CHILD in ipairs(targets) do
		local HUM = CHILD:FindFirstChildOfClass("Humanoid")
		local TORSO = GetRoot(CHILD, false)
		if HUM and TORSO then
			trackThread(task.spawn(function()
				CreateSound(260430117, TORSO, 3, MRANDOM(8, 12) / 10, false)
				local wasAnchored = TORSO.Anchored
				TORSO.Anchored = true
				local baseCF = TORSO.CFrame
				for _ = 1, 25 do
					if TORSO.Parent == nil or HUM.Health <= 0 then
						break
					end
					Swait()
					ApplyDamage(HUM, 1)
					TORSO.CFrame = baseCF * CF(MRANDOM(-2, 2) / 10, MRANDOM(-2, 2) / 10, MRANDOM(-2, 2) / 10)
				end
				if TORSO.Parent ~= nil then
					TORSO.Anchored = wasAnchored
				end
			end))
		end
	end

	if #targets > 0 then
		Roar(targets)
	end

	Speed = 16
	ATTACK = false
	Rooted = false
end

local function Throw(): ()
	ATTACK = true
	Rooted = false
	REPLAY = true
	local DEBREE: { { Part } } = {}

	local CFRAME = RootPart2.CFrame * CF(0, 50, 0)
	Humanoid.PlatformStand = true
	UNANCHOR = false

	local aimPos = Mouse.Hit.Position
	for _ = 1, 20 do
		Swait()
		aimPos = Mouse.Hit.Position
		RootPart2.CFrame = Clerp(RootPart2.CFrame, CF(CFRAME.Position, VT(aimPos.X, RootPart2.Position.Y, aimPos.Z)), 0.2)
		RootPart.CFrame = RootPart2.CFrame * CF(0, -1, -2)
	end

	local WELD = CreateWeldOrSnapOrMotor("Weld", RightArm2, RightArm2, Torso, CF(0, -2, 0) * ANGLES(RAD(-90), RAD(0), RAD(0)), CF(0, 0, 0))
	Swait(10)
	if WELD.Parent ~= nil then
		WELD:Destroy()
	end

	RootPart.CFrame = CF((RightArm2.CFrame * CF(0, -3, 0)).Position, Mouse.Hit.Position)
	CreateSound(588693579, RightArm2, 6, MRANDOM(8, 12) / 10, false)

	local FLOOR: BasePart? = nil
	for _ = 1, 80 do
		Swait()
		local hitPart, hitPos = Raycast(RootPart.Position, RootPart.CFrame.LookVector, 6, { Character, SHADOW, Effects })
		if hitPart then
			FLOOR = hitPart
			local oriY = RootPart.Orientation.Y
			RootPart.CFrame = CF(hitPos + VT(0, 3.5, 0)) * ANGLES(0, RAD(oriY), 0)
			RootJoint.Parent = RootPart
			break
		else
			RootPart.CFrame = RootPart.CFrame * CF(0, 0, -6)
		end
	end

	UNANCHOR = true
	Humanoid.PlatformStand = false

	if FLOOR then
		local FLING = false
		local ROCKS = MRANDOM(8, 13)
		local rockTargets: { CFrame } = {}
		local rockOrients: { Vector3 } = {}
		for i = 1, ROCKS do
			local DEBREEPART = CreatePart(3, Effects, FLOOR.Material, 0, 0, FLOOR.BrickColor.Name, "Debree", VT(1, 1, 1) * MRANDOM(2, 7), true)
			DEBREEPART.CFrame = CF(RootPart.Position - VT(0, 7, 0)) * ANGLES(RAD(0), RAD(360 / ROCKS * i), RAD(0)) * CF(0, 0, MRANDOM(20, 28)) * ANGLES(RAD(MRANDOM(0, 360)), RAD(MRANDOM(0, 360)), RAD(MRANDOM(0, 360)))
			table.insert(DEBREE, { DEBREEPART })
			table.insert(rockOrients, DEBREEPART.Orientation)
			table.insert(rockTargets, CF(DEBREEPART.Position + VT(0, MRANDOM(3, 7) + 8, 0)))
		end

		trackThread(task.spawn(function()
			repeat
				Swait()
				for idx = 1, #DEBREE do
					local rock = DEBREE[idx][1]
					if rock.Parent ~= nil then
						rock.CFrame = Clerp(rock.CFrame, rockTargets[idx], 0.3)
						rock.Orientation = rockOrients[idx]
					end
				end
			until FLING or ATTACK == false

			for idx = 1, #DEBREE do
				local rock = DEBREE[idx][1]
				if rock.Parent == nil then
					continue
				end
				if not FLING then
					rock.Anchored = false
					Debris:AddItem(rock, 4)
				else
					trackThread(task.spawn(function()
						rock.CFrame = CF(rock.Position, Mouse.Hit.Position)
						for _ = 1, 120 do
							if rock.Parent == nil then
								break
							end
							Swait()
							local hitR = Raycast(rock.Position, rock.CFrame.LookVector, 3, { Character, SHADOW, Effects })
							if hitR then
								break
							end
							rock.CFrame = rock.CFrame * CF(0, 0, -3)
						end
						if rock.Parent ~= nil then
							ApplyAoE(rock.Position, 22, 10, 15, 70, false)
							WACKYEFFECT({
								Time = 15,
								EffectType = "Sphere",
								Size = rock.Size,
								Size2 = VT(35, 35, 35),
								Transparency = 0.8,
								Transparency2 = 1,
								CFrame = CF(rock.Position),
								Material = Enum.Material.Neon,
								Color = C3(1, 1, 1),
								SoundID = 174580476,
								SoundPitch = 1,
								SoundVolume = 3,
							})
							rock:Destroy()
						end
					end))
					Swait(4)
				end
			end
		end))

		local undoShadow = FacialShadow()
		CreateSound(765590102, Torso, 2, MRANDOM(8, 12) / 10, false)
		local keyConn: RBXScriptConnection? = nil
		keyConn = Mouse.KeyDown:Connect(function(NEWKEY: string)
			if NEWKEY == "e" then
				FLING = true
				if keyConn then
					keyConn:Disconnect()
				end
			end
		end)

		for _ = 1, 45 do
			if FLING then
				break
			end
			Swait()
		end
		if keyConn then
			keyConn:Disconnect()
		end
		undoShadow()
	end

	REPLAY = false
	ATTACK = false
	Rooted = false
end

local function Uppercut(): ()
	ATTACK = true
	Rooted = false
	REPLAY = true
	Speed = 12
	CreateSound(588693579, RightArm2, 6, MRANDOM(8, 12) / 10, false)

	for _ = 1, 10 do
		Swait()
		RootPart2.CFrame = Clerp(RootPart2.CFrame, RootPart.CFrame * CF(0, 3, -5), 0.4)
	end

	type LiftedEntry = { model: Model, liftForce: BodyPosition }
	local HITS: { LiftedEntry } = {}
	local center = (RightArm2.CFrame * CF(0, -2, 0)).Position
	for _, CHILD in ipairs(queryTargetModelsInRadius(center, 15)) do
		local HUM = CHILD:FindFirstChildOfClass("Humanoid")
		local TORSO = GetRoot(CHILD, false)
		if HUM and TORSO then
			CreateSound(260430117, TORSO, 3, MRANDOM(8, 12) / 10, false)
			local grav = Instance.new("BodyPosition")
			grav.D = 1500
			grav.P = 20000
			grav.MaxForce = VT(1e6, 1e6, 1e6)
			grav.Position = TORSO.Position + VT(0, 25, 0)
			grav.Parent = TORSO
			TORSO.RotVelocity = VT(MRANDOM(-25, 25), MRANDOM(-25, 25), MRANDOM(-25, 25))
			table.insert(HITS, { model = CHILD, liftForce = grav })
			ApplyDamage(HUM, MRANDOM(12, 22))
		end
	end

	local undoShadow = FacialShadow()
	local WHACK = false
	local HITTING = 0
	local keyConn: RBXScriptConnection? = nil

	if #HITS > 0 then
		keyConn = Mouse.KeyDown:Connect(function(NEWKEY: string)
			if NEWKEY == "r" and not WHACK then
				WHACK = true
				HITTING += 1
				for _, entry in ipairs(HITS) do
					if entry.model.Parent ~= nil then
						local root = GetRoot(entry.model, true)
						local hum = entry.model:FindFirstChildOfClass("Humanoid")
						if root and hum and hum.Health > 0 then
							hum.PlatformStand = true
							CreateSound(260430117, root, 3, MRANDOM(8, 12) / 10, false)
							local hitGround, hitPos = Raycast(root.Position + VT(0, 5, 0), VT(0, -1, 0), 60, { entry.model, Character, SHADOW, Effects })
							root.CFrame = CF(hitPos)
							ApplyDamage(hum, MRANDOM(12, 18))
							root.RotVelocity = VT(MRANDOM(-25, 25), MRANDOM(-25, 25), MRANDOM(-25, 25)) * 4
							if hitGround then
								CreateFlyingDebree(hitGround, CF(hitPos), 5, VT(1, 1, 1) * MRANDOM(7, 15) / 20, 5, 30)
							end
						end
					end
				end
				CreateSound(217767125, RightArm, 10, 1, false)
				Swait(6)
				WHACK = false
			end
		end)
	end

	for _ = 1, 45 do
		Swait()
		RootPart2.CFrame = Clerp(RootPart2.CFrame, RootPart.CFrame * CF(0, 3, -5), 0.5)
	end

	if keyConn then
		keyConn:Disconnect()
	end

	for _, entry in ipairs(HITS) do
		if entry.liftForce.Parent ~= nil then
			entry.liftForce:Destroy()
		end
	end

	if HITTING > 4 then
		CreateSound(1535994137, Head, 10, 1, false)
		Swait(30)
	end

	undoShadow()
	Speed = 16
	REPLAY = false
	ATTACK = false
	Rooted = false
end

local function TakeOn(): ()
	ATTACK = true
	Rooted = true
	CreateSound(1535994669, Head, 10, 1, false)
	for _ = 1, 30 do
		Swait()
		RootJoint2.C0 = Clerp(RootJoint2.C0, ROOTC0 * CF(0, 0, 0.25 * COS(SINE / 12)) * ANGLES(RAD(-5 + 2 * SIN(SINE / 12)), RAD(15), RAD(35)), 0.5 / Animation_Speed)
	end
	ATTACK = false
	Rooted = false
end

local function KeyDown(Key: string): ()
	KEYHOLD = true
	if Key == "z" and not ATTACK then
		Punch()
	elseif Key == "e" and not ATTACK and not REPLAY then
		Throw()
	elseif Key == "r" and not ATTACK and not REPLAY then
		Uppercut()
	elseif Key == "t" and not ATTACK then
		Roar()
	elseif Key == "y" and not ATTACK then
		TakeOn()
	end
end

trackConn(Mouse.Button1Down:Connect(function()
	if not ATTACK then
		HOLD = true
	end
end))

trackConn(Mouse.Button1Up:Connect(function()
	HOLD = false
end))

trackConn(Mouse.KeyDown:Connect(function(NEWKEY: string)
	KeyDown(NEWKEY)
end))

trackConn(Mouse.KeyUp:Connect(function()
	KEYHOLD = false
end))

trackConn(Humanoid.Changed:Connect(function(prop: string)
	if prop == "Jump" and Disable_Jump then
		Humanoid.Jump = false
	end
end))

trackConn(LocalPlayer.CharacterRemoving:Connect(function()
	cleanupAll()
end))

trackThread(task.spawn(function()
	while Character.Parent ~= nil and Humanoid.Parent ~= nil do
		Swait()
		SINE += CHANGE
	end
end))

while Character.Parent ~= nil and Humanoid.Parent ~= nil do
	Swait()
	if ANIMATE and ANIMATE.Parent ~= nil then
		ANIMATE.Parent = nil
	end
	for _, v in ipairs(Humanoid:GetPlayingAnimationTracks()) do
		v:Stop()
	end

	local TORSOVELOCITY = (RootPart.AssemblyLinearVelocity * VT(1, 0, 1)).Magnitude
	local TORSOVERTICALVELOCITY = RootPart.AssemblyLinearVelocity.Y
	local HITFLOOR = Raycast(RootPart.Position, VT(0, -1, 0), 4, { Character, SHADOW, Effects })

	if TORSOVERTICALVELOCITY > 1 and HITFLOOR == nil then
		ANIM = "Jump"
		if not ATTACK then
			RootJoint2.C0 = Clerp(RootJoint2.C0, ROOTC0 * CF(0, 0, 0) * ANGLES(RAD(-5), RAD(0), RAD(0)), 1 / Animation_Speed)
		end
	elseif TORSOVERTICALVELOCITY < -1 and HITFLOOR == nil then
		ANIM = "Fall"
		if not ATTACK then
			RootJoint2.C0 = Clerp(RootJoint2.C0, ROOTC0 * CF(0, 0, 0) * ANGLES(RAD(-5), RAD(0), RAD(0)), 1 / Animation_Speed)
		end
	elseif TORSOVELOCITY < 1 and HITFLOOR ~= nil then
		ANIM = "Idle"
		if not ATTACK then
			RootJoint2.C0 = Clerp(RootJoint2.C0, ROOTC0 * CF(0, 0, 0.25 * COS(SINE / 12)) * ANGLES(RAD(-5 + 2 * SIN(SINE / 12)), RAD(15), RAD(35)), 0.5 / Animation_Speed)
		end
	elseif TORSOVELOCITY > 1 and HITFLOOR ~= nil then
		ANIM = "Walk"
		if not ATTACK then
			RootJoint2.C0 = Clerp(RootJoint2.C0, ROOTC0 * CF(0, 0, 0.25 * COS(SINE / 12)) * ANGLES(RAD(35 + 2 * SIN(SINE / 12)), RAD(0), RAD(35)), 0.5 / Animation_Speed)
		end
	end

	if not ATTACK then
		RootPart2.CFrame = Clerp(RootPart2.CFrame, RootPart.CFrame * CF(0, 6, 5), 0.1)
	end

	if UNANCHOR then
		RootPart.Anchored = false
	else
		RootPart.Anchored = true
	end
	RootPart2.Anchored = true

	Humanoid.MaxHealth = 200
	Humanoid.Health = 200
	if not Rooted then
		Disable_Jump = false
		Humanoid.WalkSpeed = Speed
	else
		Disable_Jump = true
		Humanoid.WalkSpeed = 0
	end

	for _, c in ipairs(SHADOW:GetChildren()) do
		if c:IsA("BasePart") then
			c.Color = C3(1, 1, 1)
			if c ~= RootPart2 then
				c.Transparency = math.clamp(E + 0.15 * SIN(SINE / 12), 0, 1)
			end
			for _, child in ipairs(c:GetChildren()) do
				if child:IsA("Decal") then
					child:Destroy()
				end
			end
			c.CanCollide = false
			c.Material = Enum.Material.Neon
		end
	end

	sick.Looped = true
	sick.PlaybackSpeed = 1
	sick.Volume = 1.5
	sick.Parent = Character
	sick.Playing = PLAYSONG

	if not EQUIPPED then
		Intro()
	end
end

cleanupAll()
