--!strict
-- This is Open-source, i am publishing this for free, you know? now quit such inspection.

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	return
end

type NotificationConfig = {
	Title: string,
	Text: string,
	Icon: string?,
	Duration: number?,
}

type NotificationPayload = {
	Title: string,
	Text: string,
	Icon: string?,
	Duration: number,
}

type DamageRange = {
	Min: number,
	Max: number,
}

local function sendCoreNotification(cfg: NotificationConfig): ()
	local payload: NotificationPayload = {
		Title = cfg.Title,
		Text = cfg.Text,
		Icon = cfg.Icon,
		Duration = cfg.Duration or 15,
	}

	task.spawn(function()
		for _ = 1, 20 do
			local ok = pcall(function()
				StarterGui:SetCore("SendNotification", payload)
			end)
			if ok then
				return
			end
			RunService.Heartbeat:Wait()
		end
	end)
end

local CONFIG = {
	ShiftLockCameraOffset = Vector3.new(1.65, 0, 0),
	ActionDebounce = 0.14,
	ShiftLockResponsiveness = 25,
	ShiftLockMaxTorque = 100000,
	DefaultWalkSpeed = 16,
	MaxWalkSpeed = 16,
	MaxConcurrentEffects = 48,
	AfterimageStepDistance = 4.5,
	AfterimageMinInterval = 0.08,
	AfterimageLifetime = 0.28,
	CombatAimLockRadius = 90,
	PunchRadius = 15,
	PunchTickDamage = { Min = 1, Max = 1 } :: DamageRange,
	ThrowRockRadius = 22,
	ThrowRockDamage = { Min = 10, Max = 15 } :: DamageRange,
	ThrowRockKnockbackSpeed = 70,
	UppercutRadius = 15,
	UppercutLiftDamage = { Min = 12, Max = 22 } :: DamageRange,
	UppercutSlamDamage = { Min = 12, Max = 18 } :: DamageRange,
	UppercutSlamVelocityY = -65,
	RoarRadius = 30,
	RoarDamage = { Min = 25, Max = 50 } :: DamageRange,
	RoarKnockbackSpeed = 150,
	SoundtrackFile = "Internal.mp3",
	SoundtrackUrl = "https://github.com/gObl00x/Soundtracks/raw/refs/heads/main/Internal.mp3",
	PlaySong = true,
	RoarSoundId = 528589078,
	ThrowImpactSoundId = 174580476,
	UppercutSlamSoundId = 217767125,
	UppercutFinishSoundId = 1535994137,
	RoarAfterSoundId = 1535995263,
	TauntSoundId = 1535994669,
}

type CleanupEntry = {
	fn: () -> (),
	active: boolean,
}

local cleanupEntries: { CleanupEntry } = {}
local connections: { RBXScriptConnection } = {}
local threads: { thread } = {}

local function pruneInactiveEntries(list: { CleanupEntry }): ()
	local writeIdx = 1
	for readIdx = 1, #list do
		local item = list[readIdx]
		if item.active then
			list[writeIdx] = item
			writeIdx += 1
		end
	end
	for i = #list, writeIdx, -1 do
		list[i] = nil
	end
end

local function registerCleanup(fn: () -> ()): CleanupEntry
	if #cleanupEntries > 128 then
		pruneInactiveEntries(cleanupEntries)
	end
	local entry: CleanupEntry = {
		fn = fn,
		active = true,
	}
	table.insert(cleanupEntries, entry)
	return entry
end

local function releaseCleanup(entry: CleanupEntry, runNow: boolean): ()
	if not entry.active then
		return
	end
	entry.active = false
	if runNow then
		pcall(entry.fn)
	end
end

local function flushCleanupEntries(list: { CleanupEntry }): ()
	for i = #list, 1, -1 do
		local entry = list[i]
		if entry.active then
			entry.active = false
			pcall(entry.fn)
		end
	end
	table.clear(list)
end

local function trackConn(conn: RBXScriptConnection): RBXScriptConnection
	table.insert(connections, conn)
	return conn
end

local function trackThread(co: thread): thread
	table.insert(threads, co)
	return co
end

type RigBundle = {
	character: Model,
	humanoid: Humanoid,
	rootPart: BasePart,
	torso: BasePart,
	head: BasePart,
	rightArm: BasePart,
	leftArm: BasePart,
	rightLeg: BasePart,
	leftLeg: BasePart,
	rootJoint: Motor6D,
	neck: Motor6D,
	rightShoulder: Motor6D,
	leftShoulder: Motor6D,
	rightHip: Motor6D,
	leftHip: Motor6D,
}

type ShadowBundle = {
	model: Model,
	rootPart: BasePart,
	torso: BasePart,
	head: BasePart,
	rightArm: BasePart,
	leftArm: BasePart,
	rightLeg: BasePart,
	leftLeg: BasePart,
	rootJoint: Motor6D,
	neck: Motor6D,
	rightShoulder: Motor6D,
	leftShoulder: Motor6D,
	rightHip: Motor6D,
	leftHip: Motor6D,
	effectsFolder: Folder,
	ghostParts: { BasePart },
}

type EffectSpec = {
	effectType: string,
	cframe: CFrame,
	size: Vector3,
	moveDir: Vector3,
	color: Color3,
	rotSpeed: number,
	maxTime: number,
	startTrans: number,
	endTrans: number,
	scaleStep: Vector3,
}

local activeRig: RigBundle? = nil
local activeShadow: ShadowBundle? = nil
local rigConnections: { RBXScriptConnection } = {}
local rigCleanupEntries: { CleanupEntry } = {}

local originalAutoRotate: boolean? = nil
local originalCameraOffset: Vector3? = nil
local orientationAttachment: Attachment? = nil
local orientationConstraint: AlignOrientation? = nil
local shiftLockEnabled = false

local attackActive = false
local replayActive = false
local activeFollowUpMove: "Throw" | "Uppercut" | nil = nil
local rootedActive = false
local introLockActive = false
local introLockedCFrame: CFrame? = nil
local introSavedJumpPower: number? = nil
local introSavedJumpHeight: number? = nil
local disableJump = false
local moveSpeed = math.clamp(CONFIG.DefaultWalkSpeed, 0, CONFIG.MaxWalkSpeed)
local sineCounter = 0
local spiritAlpha = 0.55
local activeEffectsCount = 0
local combatAimLocked = false
local throwFollowUpRequested = false
local uppercutFollowUpRequested = false
local currentPoseName = "Idle"
local lastAfterimagePos: Vector3? = nil
local lastAfterimageClock = 0
local creditsSent = false
local notifiedNonR6Model: Model? = nil

local CF = CFrame.new
local VT = Vector3.new
local RAD = math.rad
local C3 = Color3.new
local ANGLES = CFrame.Angles
local COS = math.cos
local SIN = math.sin
local MRANDOM = math.random
local ROOTC0 = CF(0, 0, 0) * ANGLES(RAD(-90), RAD(0), RAD(180))
local NECKC0 = CF(0, 1, 0) * ANGLES(RAD(-90), RAD(0), RAD(180))
local SHADOW_SCALE = 2

local baseRootC0 = ROOTC0
local baseNeckC0 = NECKC0
local baseRightShoulderC0 = CF(1, 0.5, 0) * ANGLES(RAD(0), RAD(90), RAD(0))
local baseLeftShoulderC0 = CF(-1, 0.5, 0) * ANGLES(RAD(0), RAD(-90), RAD(0))
local baseRightHipC0 = CF(1, -1, 0) * ANGLES(RAD(0), RAD(90), RAD(0))
local baseLeftHipC0 = CF(-1, -1, 0) * ANGLES(RAD(0), RAD(-90), RAD(0))

local lastActionTime: { [string]: number } = {}
local statusLabelRef: TextLabel? = nil

local function updateHudStatus(): ()
	local label = statusLabelRef
	if not label or label.Parent == nil then
		return
	end
	local aimMode = if shiftLockEnabled then "ShiftLock" elseif combatAimLocked then "LockOn" else "Center"
	local followUpText = if activeFollowUpMove == "Throw"
		then " | [E] Fling Debris"
		elseif activeFollowUpMove == "Uppercut" then " | [R] Slam"
		else ""
	label.Text = string.format(
		"INTERNAL WAR | Pose: %s | Aim: %s%s | [Z] Punch [E] Throw [R] Uppercut [T] Roar [Y] Taunt",
		currentPoseName,
		aimMode,
		followUpText
	)
end

local function canTriggerDebounced(actionName: string): boolean
	local now = os.clock()
	local previous = lastActionTime[actionName] or 0
	if now - previous < CONFIG.ActionDebounce then
		return false
	end
	lastActionTime[actionName] = now
	return true
end

local function registerRigCleanup(fn: () -> ()): CleanupEntry
	if #rigCleanupEntries > 128 then
		pruneInactiveEntries(rigCleanupEntries)
	end
	local entry = registerCleanup(fn)
	table.insert(rigCleanupEntries, entry)
	return entry
end

local function setMoveSpeed(desired: number): ()
	moveSpeed = math.clamp(desired, 0, CONFIG.MaxWalkSpeed)
end

local function rollDamage(range: DamageRange): number
	local low = math.max(0, math.min(range.Min, range.Max))
	local high = math.max(low, math.max(range.Min, range.Max))
	return MRANDOM(math.floor(low), math.floor(high))
end

local function notifyUnresolvedR15(charModel: Model): ()
	if notifiedNonR6Model == charModel then
		return
	end
	notifiedNonR6Model = charModel
	sendCoreNotification({
		Title = "Unresolved",
		Text = "only executed in R6, not yet supports R15",
		Icon = nil,
		Duration = 15,
	})
end

local function sendR6CreditsOnce(): ()
	if creditsSent then
		return
	end
	creditsSent = true
	sendCoreNotification({
		Title = "gOb scripts",
		Text = "This Convert Is by gOb..",
		Icon = "rbxthumb://type=Asset&id=126389658690593&w=150&h=150",
		Duration = 15,
	})
	task.delay(0.35, function()
		sendCoreNotification({
			Title = "Jp1234pot on GitHub",
			Text = "and re-modernized by ME!",
			Icon = nil,
			Duration = 10,
		})
	end)
end

local function releaseIntroLock(rig: RigBundle?): ()
	if rig and rig.humanoid.Parent ~= nil then
		if introSavedJumpPower ~= nil then
			rig.humanoid.JumpPower = introSavedJumpPower
		end
		if introSavedJumpHeight ~= nil then
			rig.humanoid.JumpHeight = introSavedJumpHeight
		end
		rig.humanoid.PlatformStand = false
	end
	if rig and rig.rootPart.Parent ~= nil then
		rig.rootPart.Anchored = false
	end
	introLockActive = false
	introLockedCFrame = nil
	introSavedJumpPower = nil
	introSavedJumpHeight = nil
end

local function clearRigState(): ()
	for _, c in ipairs(rigConnections) do
		if c.Connected then
			c:Disconnect()
		end
	end
	table.clear(rigConnections)

	flushCleanupEntries(rigCleanupEntries)

	if orientationConstraint then
		orientationConstraint:Destroy()
		orientationConstraint = nil
	end
	if orientationAttachment then
		orientationAttachment:Destroy()
		orientationAttachment = nil
	end

	setMoveSpeed(CONFIG.DefaultWalkSpeed)
	releaseIntroLock(activeRig)

	if activeRig then
		if originalAutoRotate ~= nil then
			activeRig.humanoid.AutoRotate = originalAutoRotate
		end
		if originalCameraOffset ~= nil then
			activeRig.humanoid.CameraOffset = originalCameraOffset
		end
		if activeRig.humanoid.Parent ~= nil then
			activeRig.humanoid.PlatformStand = false
			activeRig.humanoid.WalkSpeed = moveSpeed
		end
		if activeRig.rootPart.Parent ~= nil then
			activeRig.rootPart.Anchored = false
		end
	end

	originalAutoRotate = nil
	originalCameraOffset = nil
	activeRig = nil
	activeShadow = nil
	statusLabelRef = nil
	activeEffectsCount = 0
	attackActive = false
	replayActive = false
	activeFollowUpMove = nil
	rootedActive = false
	disableJump = false
	throwFollowUpRequested = false
	uppercutFollowUpRequested = false
	currentPoseName = "Idle"
	lastAfterimagePos = nil
	lastAfterimageClock = 0
end

local function disableShiftLock(): ()
	shiftLockEnabled = false
	if not UserInputService.TouchEnabled then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end

	if orientationConstraint then
		orientationConstraint:Destroy()
		orientationConstraint = nil
	end
	if orientationAttachment then
		orientationAttachment:Destroy()
		orientationAttachment = nil
	end

	if activeRig then
		if originalAutoRotate ~= nil then
			activeRig.humanoid.AutoRotate = originalAutoRotate
		end
		if originalCameraOffset ~= nil then
			activeRig.humanoid.CameraOffset = originalCameraOffset
		end
	end
	originalAutoRotate = nil
	originalCameraOffset = nil
	updateHudStatus()
end

local function enableShiftLock(): ()
	local rig = activeRig
	if not rig or rig.humanoid.Health <= 0 then
		return
	end

	shiftLockEnabled = true
	originalAutoRotate = rig.humanoid.AutoRotate
	originalCameraOffset = rig.humanoid.CameraOffset

	rig.humanoid.CameraOffset = (originalCameraOffset or Vector3.zero) + CONFIG.ShiftLockCameraOffset
	rig.humanoid.AutoRotate = false

	local att = Instance.new("Attachment")
	att.Name = "CombatHUDShiftLockAttachment"
	att.Parent = rig.rootPart

	local align = Instance.new("AlignOrientation")
	align.Name = "CombatHUDShiftLockOrientation"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = att
	align.Responsiveness = CONFIG.ShiftLockResponsiveness
	align.MaxTorque = CONFIG.ShiftLockMaxTorque
	align.RigidityEnabled = false
	align.Parent = rig.rootPart

	orientationAttachment = att
	orientationConstraint = align

	if not UserInputService.TouchEnabled then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	end
	updateHudStatus()
end

local function toggleShiftLock(): ()
	if shiftLockEnabled then
		disableShiftLock()
	else
		enableShiftLock()
	end
end

local function mountStatusGui(rig: RigBundle): ()
	local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end

	local existing = playerGui:FindFirstChild("InternalWarHUD")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "InternalWarHUD"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local banner = Instance.new("TextLabel")
	banner.Name = "StatusBanner"
	banner.Size = UDim2.new(0, 620, 0, 28)
	banner.Position = UDim2.new(0.5, -310, 0, 12)
	banner.BackgroundColor3 = Color3.fromRGB(11, 14, 19)
	banner.BackgroundTransparency = 0.25
	banner.TextColor3 = Color3.fromRGB(255, 255, 255)
	banner.Font = Enum.Font.Code
	banner.TextSize = 13
	banner.TextTruncate = Enum.TextTruncate.AtEnd
	banner.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = banner

	statusLabelRef = banner
	updateHudStatus()

	registerRigCleanup(function()
		if statusLabelRef == banner then
			statusLabelRef = nil
		end
		if gui.Parent ~= nil then
			gui:Destroy()
		end
	end)
end

local function resolveCustomAsset(filePath: string): string?
	local env = (getfenv :: () -> { [string]: any })()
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
	local env = (getfenv :: () -> { [string]: any })()
	local isFileFn = env.isfile
	local writeFileFn = env.writefile
	local httpFn = env.request or env.http_request

	if type(isFileFn) == "function" and type(writeFileFn) == "function" then
		local existsOk, exists = pcall(isFileFn, CONFIG.SoundtrackFile)
		if not (existsOk and exists) then
			local body: string? = nil
			if type(httpFn) == "function" then
				local reqOk, resp = pcall(httpFn, { Url = CONFIG.SoundtrackUrl, Method = "GET" })
				if reqOk and type(resp) == "table" and type(resp.Body) == "string" then
					body = resp.Body
				end
			elseif type(game.HttpGet) == "function" then
				local getOk, raw = pcall(game.HttpGet, game, CONFIG.SoundtrackUrl)
				if getOk and type(raw) == "string" then
					body = raw
				end
			end
			if body and #body > 0 then
				pcall(writeFileFn, CONFIG.SoundtrackFile, body)
			end
		end
	end

	return resolveCustomAsset(CONFIG.SoundtrackFile)
end

local function castRay(origin: Vector3, direction: Vector3, distance: number, ignore: { Instance }): (BasePart?, Vector3)
	local dir = direction.Magnitude > 1e-5 and direction.Unit or VT(0, -1, 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true

	local hit = workspace:Raycast(origin, dir * distance, params)
	if hit then
		return hit.Instance, hit.Position
	end
	return nil, origin + dir * distance
end

local function queryTargetsInRadius(rig: RigBundle, origin: Vector3, radius: number): { Model }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignoreList: { Instance } = { rig.character }
	if activeShadow then
		table.insert(ignoreList, activeShadow.model)
		table.insert(ignoreList, activeShadow.effectsFolder)
	end
	params.FilterDescendantsInstances = ignoreList

	local parts = workspace:GetPartBoundsInRadius(origin, radius, params)
	local seen: { [Model]: boolean } = {}
	local out: { Model } = {}
	for _, part in ipairs(parts) do
		local model = part:FindFirstAncestorOfClass("Model")
		if model and model ~= rig.character and not seen[model] then
			if activeShadow and model == activeShadow.model then
				continue
			end
			local hum = model:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				seen[model] = true
				table.insert(out, model)
			end
		end
	end
	return out
end

local function getTargetRoot(model: Model, preferRootPart: boolean): BasePart?
	if preferRootPart then
		local hrp = model:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			return hrp
		end
	end
	local torso = model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso")
	if torso and torso:IsA("BasePart") then
		return torso
	end
	return nil
end

local function getAimWorldPosition(rig: RigBundle, allowLockOn: boolean): Vector3
	local camera = workspace.CurrentCamera
	local ignoreList: { Instance } = { rig.character }
	if activeShadow then
		table.insert(ignoreList, activeShadow.model)
		table.insert(ignoreList, activeShadow.effectsFolder)
	end

	-- When ShiftLock is active, aim strictly along the center-camera look vector where the player looks.
	if shiftLockEnabled and camera then
		local vp = camera.ViewportSize
		local ray = camera:ViewportPointToRay(vp.X * 0.5, vp.Y * 0.5, 0)
		local _, hitPos = castRay(ray.Origin, ray.Direction, 500, ignoreList)
		return hitPos
	end

	if allowLockOn and combatAimLocked then
		local candidates = queryTargetsInRadius(rig, rig.rootPart.Position, CONFIG.CombatAimLockRadius)
		local bestPos: Vector3? = nil
		local bestDist = math.huge
		for _, model in ipairs(candidates) do
			local targetPart = getTargetRoot(model, false) or getTargetRoot(model, true)
			if targetPart then
				local dist = (targetPart.Position - rig.rootPart.Position).Magnitude
				if dist < bestDist then
					bestDist = dist
					bestPos = targetPart.Position
				end
			end
		end
		if bestPos then
			return bestPos
		end
	end

	if camera then
		local vp = camera.ViewportSize
		local ray = camera:ViewportPointToRay(vp.X * 0.5, vp.Y * 0.5, 0)
		local _, hitPos = castRay(ray.Origin, ray.Direction, 500, ignoreList)
		return hitPos
	end
	return rig.rootPart.Position + rig.rootPart.CFrame.LookVector * 60
end

local function applyDamage(hum: Humanoid, baseDamage: number): ()
	if hum.Health ~= hum.Health or baseDamage ~= baseDamage then
		return
	end
	local dmg = math.max(baseDamage, 0)
	if hum.Health - dmg > 0 then
		hum.Health -= dmg
	else
		local parentModel = hum.Parent
		if parentModel then
			parentModel:BreakJoints()
		end
	end
end

local function playSound(soundId: number, parent: Instance, volume: number, speed: number): ()
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://" .. tostring(soundId)
	sound.Volume = volume
	sound.PlaybackSpeed = speed
	sound.Parent = parent

	local cleaned = false
	local function cleanupSound(): ()
		if cleaned then
			return
		end
		cleaned = true
		if sound.Parent ~= nil then
			sound:Destroy()
		end
	end

	local entry = registerRigCleanup(cleanupSound)
	sound.Ended:Once(function()
		releaseCleanup(entry, true)
	end)

	sound:Play()
	Debris:AddItem(sound, 6)
end

local function attachFacialShadow(rig: RigBundle): () -> ()
	local gradientParts: { Part } = {}
	local headMesh = rig.head:FindFirstChildOfClass("SpecialMesh")

	for i = 1, 16 do
		local part = Instance.new("Part")
		part.Name = "FaceGradient"
		part.Material = Enum.Material.Fabric
		part.Color = C3(0, 0, 0)
		part.Transparency = (i - 1) / 16.2
		part.Size = VT(1.01, 0.65, 1.01)
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Massless = true
		part.Parent = rig.head

		if headMesh then
			local meshClone = headMesh:Clone()
			meshClone.Parent = part
		end

		local weld = Instance.new("Weld")
		weld.Part0 = rig.head
		weld.Part1 = part
		weld.C0 = CF(0, 0.45 - (i - 1) / 25, 0)
		weld.C1 = CF()
		weld.Parent = part

		table.insert(gradientParts, part)
	end

	local cleaned = false
	local cleanupFn: () -> () = function()
		if cleaned then
			return
		end
		cleaned = true
		for _, p in ipairs(gradientParts) do
			if p.Parent ~= nil then
				p:Destroy()
			end
		end
		table.clear(gradientParts)
	end

	local entry = registerRigCleanup(cleanupFn)
	return function()
		releaseCleanup(entry, true)
	end
end

local function weldParts(part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame): () -> ()
	local weld = Instance.new("Weld")
	weld.Name = "ShadowThrowArmWeld"
	weld.Part0 = part0
	weld.Part1 = part1
	weld.C0 = c0
	weld.C1 = c1
	weld.Parent = part0

	local cleaned = false
	local cleanupFn: () -> () = function()
		if cleaned then
			return
		end
		cleaned = true
		if weld.Parent ~= nil then
			weld:Destroy()
		end
	end

	local entry = registerRigCleanup(cleanupFn)
	return function()
		releaseCleanup(entry, true)
	end
end

local function spawnWackyEffect(parent: Instance, spec: EffectSpec): ()
	if activeEffectsCount >= CONFIG.MaxConcurrentEffects then
		return
	end
	activeEffectsCount += 1

	local part = Instance.new("Part")
	part.Name = "WACKYEFFECT"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Material = Enum.Material.Neon
	part.Color = spec.color
	part.Transparency = spec.startTrans
	part.CFrame = spec.cframe

	local mesh: SpecialMesh? = nil
	if spec.effectType == "Sphere" or spec.effectType == "Cylinder" then
		part.Shape = if spec.effectType == "Sphere" then Enum.PartType.Ball else Enum.PartType.Cylinder
		part.Size = spec.size
	else
		part.Size = VT(1, 1, 1)
		local m = Instance.new("SpecialMesh")
		if spec.effectType == "Ring" then
			m.MeshType = Enum.MeshType.FileMesh
			m.MeshId = "rbxassetid://3270017"
		elseif spec.effectType == "Slash" then
			m.MeshType = Enum.MeshType.FileMesh
			m.MeshId = "rbxassetid://662586858"
		elseif spec.effectType == "Round Slash" then
			m.MeshType = Enum.MeshType.FileMesh
			m.MeshId = "rbxassetid://662585058"
		elseif spec.effectType == "Swirl" then
			m.MeshType = Enum.MeshType.FileMesh
			m.MeshId = "rbxassetid://1051557"
		elseif spec.effectType == "Skull" then
			m.MeshType = Enum.MeshType.FileMesh
			m.MeshId = "rbxassetid://4770583"
		elseif spec.effectType == "Crystal" then
			m.MeshType = Enum.MeshType.FileMesh
			m.MeshId = "rbxassetid://9756362"
		else
			m.MeshType = Enum.MeshType.Brick
		end
		m.Scale = spec.size
		m.Parent = part
		mesh = m
	end

	part.Parent = parent

	local cleaned = false
	local entry: CleanupEntry? = nil
	local function cleanupPart(): ()
		if cleaned then
			return
		end
		cleaned = true
		if part.Parent ~= nil then
			part:Destroy()
		end
		activeEffectsCount = math.max(activeEffectsCount - 1, 0)
	end

	entry = registerRigCleanup(cleanupPart)

	trackThread(task.spawn(function()
		local elapsed = 0
		local maxTime = math.max(spec.maxTime, 0.05)
		local currentCf = spec.cframe
		while elapsed < maxTime and not cleaned and part.Parent ~= nil do
			local dt = RunService.Heartbeat:Wait()
			if cleaned then
				break
			end
			elapsed += dt
			local alpha = math.clamp(elapsed / maxTime, 0, 1)
			currentCf = CF(currentCf.Position + spec.moveDir * (dt * 60))
				* ANGLES(RAD(spec.rotSpeed * dt * 60), RAD(spec.rotSpeed * dt * 60), RAD(spec.rotSpeed * dt * 60))
			part.CFrame = currentCf
			part.Transparency = spec.startTrans + (spec.endTrans - spec.startTrans) * alpha
			if mesh then
				mesh.Scale = mesh.Scale + spec.scaleStep * (dt * 60)
			else
				part.Size = part.Size + spec.scaleStep * (dt * 60)
			end
		end
		if entry then
			releaseCleanup(entry, true)
		end
	end))
end

local function spawnShadowAfterimage(shadow: ShadowBundle): ()
	if activeEffectsCount >= CONFIG.MaxConcurrentEffects then
		return
	end
	if shadow.effectsFolder.Parent == nil then
		return
	end

	local ghosts: { Part } = {}
	for _, srcPart in ipairs(shadow.ghostParts) do
		if activeEffectsCount >= CONFIG.MaxConcurrentEffects then
			break
		end
		if srcPart.Parent ~= nil then
			activeEffectsCount += 1
			local ghost = Instance.new("Part")
			ghost.Name = "ShadowAfterimage"
			ghost.Anchored = true
			ghost.CanCollide = false
			ghost.CanTouch = false
			ghost.CanQuery = false
			ghost.Material = Enum.Material.Neon
			ghost.Color = C3(1, 1, 1)
			ghost.Size = srcPart.Size
			ghost.CFrame = srcPart.CFrame
			ghost.Transparency = 0.5
			ghost.Parent = shadow.effectsFolder
			table.insert(ghosts, ghost)
		end
	end

	if #ghosts == 0 then
		return
	end

	local cleaned = false
	local entry: CleanupEntry? = nil
	local function cleanupGhosts(): ()
		if cleaned then
			return
		end
		cleaned = true
		for _, g in ipairs(ghosts) do
			if g.Parent ~= nil then
				g:Destroy()
			end
			activeEffectsCount = math.max(activeEffectsCount - 1, 0)
		end
		table.clear(ghosts)
	end

	entry = registerRigCleanup(cleanupGhosts)

	trackThread(task.spawn(function()
		local elapsed = 0
		local life = math.max(CONFIG.AfterimageLifetime, 0.05)
		while elapsed < life and not cleaned do
			local dt = RunService.Heartbeat:Wait()
			if cleaned then
				break
			end
			elapsed += dt
			local alpha = math.clamp(elapsed / life, 0, 1)
			for _, g in ipairs(ghosts) do
				if g.Parent ~= nil then
					g.Transparency = 0.5 + alpha * 0.5
				end
			end
		end
		if entry then
			releaseCleanup(entry, true)
		end
	end))
end

local function trySpawnAttackAfterimage(shadow: ShadowBundle, lastPos: Vector3?, lastClock: number): (Vector3, number)
	local now = os.clock()
	local currentPos = shadow.rootPart.Position
	if not lastPos then
		return currentPos, now
	end
	if (currentPos - lastPos).Magnitude >= CONFIG.AfterimageStepDistance
		and (now - lastClock) >= CONFIG.AfterimageMinInterval then
		spawnShadowAfterimage(shadow)
		return currentPos, now
	end
	return lastPos, lastClock
end

local function sanitizeAndStyleShadow(clone: Model, hrp: BasePart, ghostParts: { BasePart }): ()
	for _, desc in ipairs(clone:GetDescendants()) do
		if desc:IsA("BaseScript")
			or desc:IsA("Accessory")
			or desc:IsA("Tool")
			or desc:IsA("ForceField")
			or desc:IsA("Decal")
			or desc:IsA("Texture")
			or desc:IsA("SurfaceAppearance")
			or desc:IsA("CharacterMesh") then
			desc:Destroy()
		elseif desc:IsA("BasePart") then
			desc.Color = C3(1, 1, 1)
			desc.Material = Enum.Material.Neon
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = false
			desc.CastShadow = false
		end
	end

	hrp.Color = C3(1, 1, 1)
	hrp.Material = Enum.Material.Neon
	hrp.Transparency = 1
	hrp.CanCollide = false

	for _, part in ipairs(ghostParts) do
		part.Color = C3(1, 1, 1)
		part.Material = Enum.Material.Neon
		part.Transparency = spiritAlpha
		part.CanCollide = false
	end
end

local function setupShadow(rig: RigBundle): ShadowBundle?
	local prevArchivable = rig.character.Archivable
	rig.character.Archivable = true
	local clone = rig.character:Clone()
	rig.character.Archivable = prevArchivable
	if not clone then
		return nil
	end

	clone.Name = LocalPlayer.Name .. "'s War"
	clone.Parent = nil
	registerRigCleanup(function()
		if clone.Parent ~= nil then
			clone:Destroy()
		end
	end)

	local hrp = clone:FindFirstChild("HumanoidRootPart")
	local torso = clone:FindFirstChild("Torso")
	local head = clone:FindFirstChild("Head")
	local rArm = clone:FindFirstChild("Right Arm")
	local lArm = clone:FindFirstChild("Left Arm")
	local rLeg = clone:FindFirstChild("Right Leg")
	local lLeg = clone:FindFirstChild("Left Leg")

	if not (hrp and hrp:IsA("BasePart")
		and torso and torso:IsA("BasePart")
		and head and head:IsA("BasePart")
		and rArm and rArm:IsA("BasePart")
		and lArm and lArm:IsA("BasePart")
		and rLeg and rLeg:IsA("BasePart")
		and lLeg and lLeg:IsA("BasePart")) then
		clone:Destroy()
		return nil
	end

	local rJoint = hrp:FindFirstChild("RootJoint")
	local neck = torso:FindFirstChild("Neck")
	local rSh = torso:FindFirstChild("Right Shoulder")
	local lSh = torso:FindFirstChild("Left Shoulder")
	local rHip = torso:FindFirstChild("Right Hip")
	local lHip = torso:FindFirstChild("Left Hip")

	if not (rJoint and rJoint:IsA("Motor6D")
		and neck and neck:IsA("Motor6D")
		and rSh and rSh:IsA("Motor6D")
		and lSh and lSh:IsA("Motor6D")
		and rHip and rHip:IsA("Motor6D")
		and lHip and lHip:IsA("Motor6D")) then
		clone:Destroy()
		return nil
	end

	hrp.Size = rig.rootPart.Size * SHADOW_SCALE
	torso.Size = rig.torso.Size * SHADOW_SCALE
	rArm.Size = rig.rightArm.Size * SHADOW_SCALE
	lArm.Size = rig.leftArm.Size * SHADOW_SCALE
	rLeg.Size = rig.rightLeg.Size * SHADOW_SCALE
	lLeg.Size = rig.leftLeg.Size * SHADOW_SCALE
	head.Size = VT(1, 1, 1) * SHADOW_SCALE

	rJoint.C0 = ROOTC0
	rJoint.C1 = ROOTC0
	neck.C0 = NECKC0 * CF(0, 0, SHADOW_SCALE - 1)
	neck.C1 = CF(0, -0.5 * SHADOW_SCALE, 0) * ANGLES(RAD(-90), RAD(0), RAD(180))
	rSh.C1 = CF(0, 0.5 * SHADOW_SCALE, -0.35 * SHADOW_SCALE)
	lSh.C1 = CF(0, 0.5 * SHADOW_SCALE, -0.35 * SHADOW_SCALE)
	rHip.C0 = CF(SHADOW_SCALE, -SHADOW_SCALE, 0) * ANGLES(RAD(0), RAD(90), RAD(0))
	lHip.C0 = CF(-SHADOW_SCALE, -SHADOW_SCALE, 0) * ANGLES(RAD(0), RAD(-90), RAD(0))
	rHip.C1 = CF(0.5 * SHADOW_SCALE, SHADOW_SCALE, 0) * ANGLES(RAD(0), RAD(90), RAD(0))
	lHip.C1 = CF(-0.5 * SHADOW_SCALE, SHADOW_SCALE, 0) * ANGLES(RAD(0), RAD(-90), RAD(0))

	-- Re-parent shadow joints onto the rig's RootPart and Torso as in the original script.
	rJoint.Part0 = rig.rootPart
	rJoint.Part1 = torso
	rJoint.Parent = rig.rootPart
	neck.Part0 = torso
	neck.Part1 = head
	neck.Parent = rig.torso
	rSh.Part0 = torso
	rSh.Part1 = rArm
	rSh.Parent = rig.torso
	lSh.Part0 = torso
	lSh.Part1 = lArm
	lSh.Parent = rig.torso
	rHip.Part0 = torso
	rHip.Part1 = rLeg
	rHip.Parent = rig.torso
	lHip.Part0 = torso
	lHip.Part1 = lLeg
	lHip.Parent = rig.torso
	hrp.Anchored = true
	clone.PrimaryPart = hrp

	local effectsFolder = Instance.new("Folder")
	effectsFolder.Name = "Effects"
	effectsFolder.Parent = rig.character
	registerRigCleanup(function()
		if effectsFolder.Parent ~= nil then
			effectsFolder:Destroy()
		end
	end)

	local ghostParts: { BasePart } = { torso, head, rArm, lArm, rLeg, lLeg }
	sanitizeAndStyleShadow(clone, hrp, ghostParts)

	return {
		model = clone,
		rootPart = hrp,
		torso = torso,
		head = head,
		rightArm = rArm,
		leftArm = lArm,
		rightLeg = rLeg,
		leftLeg = lLeg,
		rootJoint = rJoint,
		neck = neck,
		rightShoulder = rSh,
		leftShoulder = lSh,
		rightHip = rHip,
		leftHip = lHip,
		effectsFolder = effectsFolder,
		ghostParts = ghostParts,
	}
end

local function enforceIntroLock(rig: RigBundle): ()
	if not introLockActive then
		return
	end
	rig.humanoid.WalkSpeed = 0
	rig.humanoid.Jump = false
	rig.humanoid.JumpPower = 0
	rig.humanoid.JumpHeight = 0
	rig.humanoid.PlatformStand = true
	rig.rootPart.AssemblyLinearVelocity = Vector3.zero
	rig.rootPart.AssemblyAngularVelocity = Vector3.zero
	rig.rootPart.Anchored = true
	if introLockedCFrame then
		rig.rootPart.CFrame = introLockedCFrame
	end
end

local function playIntro(rig: RigBundle, shadow: ShadowBundle): ()
	attackActive = true
	rootedActive = true
	disableJump = true
	introLockActive = true
	introLockedCFrame = rig.rootPart.CFrame
	introSavedJumpPower = rig.humanoid.JumpPower
	introSavedJumpHeight = rig.humanoid.JumpHeight
	currentPoseName = "Intro"
	updateHudStatus()
	enforceIntroLock(rig)

	playSound(CONFIG.RoarSoundId, shadow.effectsFolder, 4, 1)

	local _, groundPos = castRay(
		rig.rootPart.Position,
		VT(0, -1, 0),
		24,
		{ rig.character, shadow.model, shadow.effectsFolder }
	)

	for i = 1, 18 do
		if not activeRig or not activeShadow then
			break
		end
		enforceIntroLock(activeRig)
		local ringCf = CF(groundPos) * ANGLES(0, RAD(MRANDOM(0, 360)), 0) * CF(0, 0, MRANDOM(1, 20))
		spawnWackyEffect(shadow.effectsFolder, {
			effectType = "Sphere",
			cframe = ringCf,
			size = VT(1, 2, 1),
			moveDir = VT(0, MRANDOM(5, 10) / 10, 0),
			color = C3(1, 1, 1),
			rotSpeed = 0,
			maxTime = 0.65,
			startTrans = 0,
			endTrans = 1,
			scaleStep = VT(0.1, 1, 0.1),
		})
		if i % 3 == 0 then
			RunService.Heartbeat:Wait()
		end
	end

	releaseIntroLock(activeRig)
	disableJump = false
	rootedActive = false
	attackActive = false
	currentPoseName = "Idle"
	updateHudStatus()
end

local function stepJoints(rig: RigBundle, dt: number): ()
	local alpha = math.clamp(dt * 12, 0, 1)
	local targetRoot = baseRootC0
	local targetNeck = baseNeckC0
	local targetRSh = baseRightShoulderC0
	local targetLSh = baseLeftShoulderC0
	local targetRHip = baseRightHipC0
	local targetLHip = baseLeftHipC0

	if currentPoseName == "Intro" then
		targetRSh = CF(1, 0.5, 0) * ANGLES(RAD(35), RAD(20), RAD(35))
		targetLSh = CF(-1, 0.5, 0) * ANGLES(RAD(35), RAD(-20), RAD(-35))
		targetNeck = NECKC0 * ANGLES(RAD(15), RAD(0), RAD(0))
	elseif currentPoseName == "Punch" then
		targetRSh = CF(1, 0.5, -0.45) * ANGLES(RAD(90), RAD(0), RAD(10))
		targetLSh = CF(-1, 0.5, 0.25) * ANGLES(RAD(-35), RAD(-40), RAD(-15))
		targetNeck = NECKC0 * ANGLES(RAD(-5), RAD(-15), RAD(0))
	elseif currentPoseName == "Uppercut" then
		targetRSh = CF(1, 0.7, -0.25) * ANGLES(RAD(155), RAD(0), RAD(0))
		targetNeck = NECKC0 * ANGLES(RAD(12), RAD(0), RAD(0))
	elseif currentPoseName == "Throw" then
		targetRSh = CF(1, 0.6, -0.35) * ANGLES(RAD(110), RAD(15), RAD(0))
		targetLSh = CF(-1, 0.6, -0.35) * ANGLES(RAD(110), RAD(-15), RAD(0))
	elseif currentPoseName == "Roar" then
		targetRSh = CF(1, 0.5, 0) * ANGLES(RAD(45), RAD(25), RAD(45))
		targetLSh = CF(-1, 0.5, 0) * ANGLES(RAD(45), RAD(-25), RAD(-45))
		targetNeck = NECKC0 * ANGLES(RAD(22), RAD(0), RAD(0))
	elseif currentPoseName == "Taunt" then
		targetRSh = CF(1, 0.5, -0.2) * ANGLES(RAD(75), RAD(0), RAD(-20))
		targetNeck = NECKC0 * ANGLES(RAD(0), RAD(20), RAD(10))
	else
		local vel = rig.rootPart.AssemblyLinearVelocity
		local horizSpeed = VT(vel.X, 0, vel.Z).Magnitude
		if vel.Y > 2 then
			targetRHip = baseRightHipC0 * ANGLES(RAD(-20), RAD(0), RAD(0))
			targetLHip = baseLeftHipC0 * ANGLES(RAD(-35), RAD(0), RAD(0))
		elseif vel.Y < -2 then
			targetRHip = baseRightHipC0 * ANGLES(RAD(20), RAD(0), RAD(0))
			targetLHip = baseLeftHipC0 * ANGLES(RAD(10), RAD(0), RAD(0))
		elseif horizSpeed > 1.5 then
			local swing = SIN(sineCounter) * 0.65
			targetRHip = baseRightHipC0 * ANGLES(swing, RAD(0), RAD(0))
			targetLHip = baseLeftHipC0 * ANGLES(-swing, RAD(0), RAD(0))
			targetRSh = baseRightShoulderC0 * ANGLES(-swing * 0.7, RAD(0), RAD(0))
			targetLSh = baseLeftShoulderC0 * ANGLES(swing * 0.7, RAD(0), RAD(0))
		else
			local breathe = SIN(sineCounter * 0.5) * 0.04
			targetNeck = NECKC0 * ANGLES(breathe, RAD(0), RAD(0))
		end
	end

	rig.rootJoint.C0 = rig.rootJoint.C0:Lerp(targetRoot, alpha)
	rig.neck.C0 = rig.neck.C0:Lerp(targetNeck, alpha)
	rig.rightShoulder.C0 = rig.rightShoulder.C0:Lerp(targetRSh, alpha)
	rig.leftShoulder.C0 = rig.leftShoulder.C0:Lerp(targetLSh, alpha)
	rig.rightHip.C0 = rig.rightHip.C0:Lerp(targetRHip, alpha)
	rig.leftHip.C0 = rig.leftHip.C0:Lerp(targetLHip, alpha)
end

local function runRoarWithTargets(presetTargets: { Model }?): ()
	local rig = activeRig
	local shadow = activeShadow
	if not rig or not shadow then
		return
	end
	attackActive = true
	rootedActive = true
	currentPoseName = "Roar"
	updateHudStatus()
	playSound(CONFIG.RoarSoundId, shadow.effectsFolder, 4, 1)

	local targets = presetTargets or queryTargetsInRadius(rig, rig.rootPart.Position, CONFIG.RoarRadius)
	for _, model in ipairs(targets) do
		if model.Parent ~= nil then
			local hum = model:FindFirstChildOfClass("Humanoid")
			local root = getTargetRoot(model, true)
			if hum and root then
				applyDamage(hum, rollDamage(CONFIG.RoarDamage))
				local dir = root.Position - rig.rootPart.Position
				local unit = dir.Magnitude > 1e-4 and dir.Unit or VT(0, 1, 0)
				root.AssemblyLinearVelocity = unit * CONFIG.RoarKnockbackSpeed
			end
		end
	end

	for _ = 1, 20 do
		if not activeRig or not activeShadow then
			break
		end
		local hitFloor, hitPos = castRay(
			shadow.rootPart.Position,
			VT(0, -1, 0),
			32,
			{ rig.character, shadow.model, shadow.effectsFolder }
		)
		if hitFloor then
			spawnWackyEffect(shadow.effectsFolder, {
				effectType = "Block",
				cframe = CF(hitPos) * ANGLES(RAD(MRANDOM(-360, 360)), RAD(MRANDOM(-360, 360)), RAD(MRANDOM(-360, 360))),
				size = VT(1, 1, 1) * (MRANDOM(7, 15) / 10),
				moveDir = VT(MRANDOM(-60, 60) / 60, MRANDOM(15, 60) / 60, MRANDOM(-60, 60) / 60),
				color = hitFloor.Color,
				rotSpeed = 10,
				maxTime = 0.45,
				startTrans = 0,
				endTrans = 1,
				scaleStep = VT(-0.02, -0.02, -0.02),
			})
		end
		spawnWackyEffect(shadow.effectsFolder, {
			effectType = "Round Slash",
			cframe = CF(hitPos) * ANGLES(0, RAD(MRANDOM(0, 360)), 0),
			size = VT(0.15, 0.15, 0.15),
			moveDir = VT(0, 0, 0),
			color = C3(1, 1, 1),
			rotSpeed = 0,
			maxTime = 0.25,
			startTrans = 0,
			endTrans = 1,
			scaleStep = VT(0.05, 0.02, 0.05),
		})
		RunService.Heartbeat:Wait()
	end

	if presetTargets and activeRig and activeShadow then
		playSound(CONFIG.RoarAfterSoundId, activeRig.head, 10, 1)
		local elapsed = 0
		while elapsed < 1.1 and activeRig do
			elapsed += RunService.Heartbeat:Wait()
		end
	end

	rootedActive = false
	currentPoseName = "Idle"
	attackActive = false
	updateHudStatus()
end

local function runPunch(): ()
	local rig = activeRig
	local shadow = activeShadow
	if not rig or not shadow or attackActive then
		return
	end
	attackActive = true
	rootedActive = false
	currentPoseName = "Punch"
	updateHudStatus()
	setMoveSpeed(12)
	playSound(588693579, shadow.rightArm, 6, MRANDOM(8, 12) / 10)

	local punchGhostPos: Vector3? = shadow.rootPart.Position
	local punchGhostClock = os.clock()

	for _ = 1, 8 do
		if not activeRig or not activeShadow then
			break
		end
		spawnWackyEffect(shadow.effectsFolder, {
			effectType = "Slash",
			cframe = shadow.rightArm.CFrame * ANGLES(RAD(MRANDOM(-40, 40)), RAD(MRANDOM(-40, 40)), RAD(MRANDOM(-40, 40))),
			size = VT(0.08, 0.08, 0.08),
			moveDir = VT(0, 0, 0),
			color = C3(1, 1, 1),
			rotSpeed = 12,
			maxTime = 0.25,
			startTrans = 0.1,
			endTrans = 1,
			scaleStep = VT(0.015, 0.015, 0.015),
		})
		shadow.rootPart.CFrame = shadow.rootPart.CFrame:Lerp(rig.rootPart.CFrame * CF(0, 3, -5), 0.4)
		punchGhostPos, punchGhostClock = trySpawnAttackAfterimage(shadow, punchGhostPos, punchGhostClock)
		RunService.Heartbeat:Wait()
	end

	local hitModels: { Model } = {}
	if activeRig and activeShadow then
		local center = (activeShadow.rightArm.CFrame * CF(0, -2, 0)).Position
		local targets = queryTargetsInRadius(activeRig, center, CONFIG.PunchRadius)
		for _, model in ipairs(targets) do
			local hum = model:FindFirstChildOfClass("Humanoid")
			local torso = getTargetRoot(model, false)
			if hum and torso then
				table.insert(hitModels, model)
				trackThread(task.spawn(function()
					playSound(260430117, torso, 3, MRANDOM(8, 12) / 10)
					local prevAnchored = torso.Anchored
					local lockedCf = torso.CFrame
					torso.Anchored = true
					for _ = 1, 25 do
						if hum.Health <= 0 or torso.Parent == nil then
							break
						end
						applyDamage(hum, rollDamage(CONFIG.PunchTickDamage))
						torso.CFrame = lockedCf * CF(MRANDOM(-2, 2) / 10, MRANDOM(-2, 2) / 10, MRANDOM(-2, 2) / 10)
						RunService.Heartbeat:Wait()
					end
					if torso.Parent ~= nil then
						torso.Anchored = prevAnchored
					end
				end))
			end
		end
	end

	setMoveSpeed(CONFIG.DefaultWalkSpeed)

	-- Chain straight into Roar(HITS) when targets were hit by Punch, matching Internal War.lua.txt.
	if #hitModels > 0 and activeRig and activeShadow then
		attackActive = false
		runRoarWithTargets(hitModels)
		return
	end

	currentPoseName = "Idle"
	attackActive = false
	updateHudStatus()
end

local function runThrow(): ()
	local rig = activeRig
	local shadow = activeShadow
	if not rig or not shadow or attackActive or replayActive then
		return
	end
	attackActive = true
	replayActive = true
	activeFollowUpMove = "Throw"
	currentPoseName = "Throw"
	updateHudStatus()
	throwFollowUpRequested = false

	local unweldArm = weldParts(shadow.rightArm, shadow.torso, CF(0, 0, 0), CF(0, 0, 0))
	local aimPos = getAimWorldPosition(rig, true)
	local elevatedOrigin = shadow.rootPart.Position + VT(0, 50, 0)
	rig.humanoid.PlatformStand = true
	rig.rootPart.Anchored = true

	local throwGhostPos: Vector3? = shadow.rootPart.Position
	local throwGhostClock = os.clock()

	for _ = 1, 12 do
		if not activeRig or not activeShadow then
			break
		end
		aimPos = getAimWorldPosition(activeRig, true)
		local lookTarget = VT(aimPos.X, elevatedOrigin.Y, aimPos.Z)
		shadow.rootPart.CFrame = CFrame.lookAt(elevatedOrigin, lookTarget)
		rig.rootPart.CFrame = shadow.rootPart.CFrame * CF(0, -1, -2)
		throwGhostPos, throwGhostClock = trySpawnAttackAfterimage(shadow, throwGhostPos, throwGhostClock)
		RunService.Heartbeat:Wait()
	end

	local removeFacialShadow: (() -> ())? = nil

	if activeRig and activeShadow then
		rig.rootPart.CFrame = CFrame.lookAt((activeShadow.rightArm.CFrame * CF(0, -3, 0)).Position, aimPos)
		playSound(588693579, activeShadow.rightArm, 6, MRANDOM(8, 12) / 10)

		local hitFloor: BasePart? = nil
		local impactPos = rig.rootPart.Position
		for _ = 1, 70 do
			if not activeRig or not activeShadow then
				break
			end
			local part, pos = castRay(
				rig.rootPart.Position,
				rig.rootPart.CFrame.LookVector,
				6,
				{ rig.character, shadow.model, shadow.effectsFolder }
			)
			if part then
				hitFloor = part
				impactPos = pos
				rig.rootPart.CFrame = CF(pos + VT(0, 3.5, 0))
				break
			end
			rig.rootPart.CFrame = rig.rootPart.CFrame * CF(0, 0, -6)
			throwGhostPos, throwGhostClock = trySpawnAttackAfterimage(shadow, throwGhostPos, throwGhostClock)
			RunService.Heartbeat:Wait()
		end

		if hitFloor and activeRig and activeShadow then
			removeFacialShadow = attachFacialShadow(activeRig)
			playSound(765590102, activeRig.torso, 2, MRANDOM(8, 12) / 10)

			local rockCount = MRANDOM(8, 13)
			local rocks: { Part } = {}
			local hoverTargets: { CFrame } = {}
			for i = 1, rockCount do
				local rock = Instance.new("Part")
				rock.Name = "MeteorDebree"
				rock.Anchored = true
				rock.CanCollide = false
				rock.Material = hitFloor.Material
				rock.Color = hitFloor.Color
				rock.Size = VT(1, 1, 1) * MRANDOM(2, 7)
				local spawnCf = CF(impactPos - VT(0, 4, 0))
					* ANGLES(0, RAD((360 / rockCount) * i), 0)
					* CF(0, 0, MRANDOM(16, 24))
				rock.CFrame = spawnCf
				rock.Parent = shadow.effectsFolder
				table.insert(rocks, rock)
				table.insert(hoverTargets, CF(spawnCf.Position + VT(0, MRANDOM(8, 14), 0)))
			end

			for _ = 1, 50 do
				if throwFollowUpRequested or not activeRig or not activeShadow then
					break
				end
				for idx, rock in ipairs(rocks) do
					if rock.Parent ~= nil then
						rock.CFrame = rock.CFrame:Lerp(hoverTargets[idx], 0.25)
					end
				end
				RunService.Heartbeat:Wait()
			end

			if throwFollowUpRequested and activeRig and activeShadow then
				-- Aim debris along ShiftLock look ray when ShiftLock is active, or normal aim otherwise.
				local flingTarget = getAimWorldPosition(activeRig, true)
				for _, rock in ipairs(rocks) do
					if rock.Parent ~= nil then
						local dir = flingTarget - rock.Position
						local unit = dir.Magnitude > 1e-4 and dir.Unit or VT(0, -1, 0)
						rock.CFrame = CFrame.lookAt(rock.Position, rock.Position + unit)
						for _ = 1, 55 do
							if rock.Parent == nil then
								break
							end
							local hitR, posR = castRay(
								rock.Position,
								rock.CFrame.LookVector,
								4,
								{ activeRig.character, activeShadow.model, activeShadow.effectsFolder, rock }
							)
							if hitR then
								rock.Position = posR
								break
							end
							rock.CFrame = rock.CFrame * CF(0, 0, -4)
							RunService.Heartbeat:Wait()
						end
						if rock.Parent ~= nil and activeRig and activeShadow then
							for _, targetModel in ipairs(queryTargetsInRadius(activeRig, rock.Position, CONFIG.ThrowRockRadius)) do
								local hum = targetModel:FindFirstChildOfClass("Humanoid")
								local torso = getTargetRoot(targetModel, false)
								if hum and torso then
									applyDamage(hum, rollDamage(CONFIG.ThrowRockDamage))
									torso.AssemblyLinearVelocity = unit * CONFIG.ThrowRockKnockbackSpeed
								end
							end
							playSound(CONFIG.ThrowImpactSoundId, activeShadow.effectsFolder, 3, 1)
							spawnWackyEffect(activeShadow.effectsFolder, {
								effectType = "Sphere",
								cframe = rock.CFrame,
								size = rock.Size,
								moveDir = VT(0, 0, 0),
								color = C3(1, 1, 1),
								rotSpeed = 0,
								maxTime = 0.25,
								startTrans = 0.2,
								endTrans = 1,
								scaleStep = VT(1.5, 1.5, 1.5),
							})
							rock:Destroy()
						end
					end
				end
			else
				for _, rock in ipairs(rocks) do
					if rock.Parent ~= nil then
						rock.Anchored = false
						rock.CanCollide = true
						Debris:AddItem(rock, 3)
					end
				end
			end
		end
	end

	unweldArm()
	if removeFacialShadow then
		removeFacialShadow()
	end
	if activeRig then
		activeRig.humanoid.PlatformStand = false
		activeRig.rootPart.Anchored = false
	end
	throwFollowUpRequested = false
	replayActive = false
	activeFollowUpMove = nil
	currentPoseName = "Idle"
	attackActive = false
	updateHudStatus()
end

local function runUppercut(): ()
	local rig = activeRig
	local shadow = activeShadow
	if not rig or not shadow or attackActive or replayActive then
		return
	end
	attackActive = true
	replayActive = true
	activeFollowUpMove = "Uppercut"
	currentPoseName = "Uppercut"
	updateHudStatus()
	uppercutFollowUpRequested = false
	setMoveSpeed(12)
	playSound(588693579, shadow.rightArm, 6, MRANDOM(8, 12) / 10)

	local center = (shadow.rightArm.CFrame * CF(0, -2, 0)).Position
	local lifted: { { model: Model, alignPos: AlignPosition, att: Attachment } } = {}

	for _, model in ipairs(queryTargetsInRadius(rig, center, CONFIG.UppercutRadius)) do
		local hum = model:FindFirstChildOfClass("Humanoid")
		local torso = getTargetRoot(model, false)
		if hum and torso then
			local att = Instance.new("Attachment")
			att.Parent = torso
			local ap = Instance.new("AlignPosition")
			ap.Mode = Enum.PositionAlignmentMode.OneAttachment
			ap.Attachment0 = att
			ap.Position = torso.Position + VT(0, 25, 0)
			ap.MaxForce = 250000
			ap.MaxVelocity = 140
			ap.Responsiveness = 20
			ap.Parent = torso
			torso.AssemblyAngularVelocity = VT(MRANDOM(-20, 20), MRANDOM(-20, 20), MRANDOM(-20, 20))
			applyDamage(hum, rollDamage(CONFIG.UppercutLiftDamage))
			table.insert(lifted, { model = model, alignPos = ap, att = att })
		end
	end

	local removeFacialShadow = attachFacialShadow(rig)
	local slamCount = 0

	for _ = 1, 55 do
		if not activeRig or not activeShadow then
			break
		end
		if uppercutFollowUpRequested then
			uppercutFollowUpRequested = false
			slamCount += 1
			for _, entry in ipairs(lifted) do
				if entry.model.Parent ~= nil then
					local root = getTargetRoot(entry.model, true)
					local hum = entry.model:FindFirstChildOfClass("Humanoid")
					if root and hum and hum.Health > 0 then
						hum.PlatformStand = true
						local hitFloor, slamPos = castRay(
							root.Position + VT(0, 5, 0),
							VT(0, -1, 0),
							60,
							{ entry.model, activeRig.character, activeShadow.model, activeShadow.effectsFolder }
						)
						root.CFrame = CF(slamPos)
						applyDamage(hum, rollDamage(CONFIG.UppercutSlamDamage))
						root.AssemblyLinearVelocity = VT(0, CONFIG.UppercutSlamVelocityY, 0)
						if hitFloor then
							spawnWackyEffect(activeShadow.effectsFolder, {
								effectType = "Block",
								cframe = CF(slamPos) * ANGLES(RAD(MRANDOM(-360, 360)), RAD(MRANDOM(-360, 360)), RAD(MRANDOM(-360, 360))),
								size = VT(1, 1, 1) * 1.2,
								moveDir = VT(MRANDOM(-30, 30) / 30, MRANDOM(10, 30) / 30, MRANDOM(-30, 30) / 30),
								color = hitFloor.Color,
								rotSpeed = 12,
								maxTime = 0.35,
								startTrans = 0,
								endTrans = 1,
								scaleStep = VT(-0.02, -0.02, -0.02),
							})
						end
						task.delay(0.45, function()
							if hum.Parent ~= nil and hum.Health > 0 then
								hum.PlatformStand = false
							end
						end)
					end
				end
			end
			playSound(CONFIG.UppercutSlamSoundId, activeRig.rightArm, 10, 1)
		end
		RunService.Heartbeat:Wait()
	end

	for _, entry in ipairs(lifted) do
		if entry.alignPos.Parent ~= nil then
			entry.alignPos:Destroy()
		end
		if entry.att.Parent ~= nil then
			entry.att:Destroy()
		end
	end

	if slamCount > 4 and activeRig then
		playSound(CONFIG.UppercutFinishSoundId, activeRig.head, 10, 1)
		local elapsed = 0
		while elapsed < 1.2 and activeRig do
			elapsed += RunService.Heartbeat:Wait()
		end
	end

	removeFacialShadow()
	setMoveSpeed(CONFIG.DefaultWalkSpeed)
	uppercutFollowUpRequested = false
	replayActive = false
	activeFollowUpMove = nil
	currentPoseName = "Idle"
	attackActive = false
	updateHudStatus()
end

local function runRoar(): ()
	if attackActive then
		return
	end
	runRoarWithTargets(nil)
end

local function runTaunt(): ()
	local rig = activeRig
	if not rig or attackActive then
		return
	end
	attackActive = true
	rootedActive = true
	currentPoseName = "Taunt"
	updateHudStatus()
	playSound(CONFIG.TauntSoundId, rig.head, 10, 1)
	local elapsed = 0
	while elapsed < 1.2 and activeRig do
		elapsed += RunService.Heartbeat:Wait()
	end
	rootedActive = false
	currentPoseName = "Idle"
	attackActive = false
	updateHudStatus()
end

local function triggerAction(actionName: string): ()
	if not canTriggerDebounced(actionName) then
		return
	end

	if actionName == "Primary" then
		if not attackActive then
			trackThread(task.spawn(runPunch))
		end
	elseif actionName == "Throw" then
		if replayActive and attackActive and activeFollowUpMove == "Throw" then
			throwFollowUpRequested = true
		elseif not attackActive then
			trackThread(task.spawn(runThrow))
		end
	elseif actionName == "Uppercut" then
		if replayActive and attackActive and activeFollowUpMove == "Uppercut" then
			uppercutFollowUpRequested = true
		elseif not attackActive then
			trackThread(task.spawn(runUppercut))
		end
	elseif actionName == "Roar" then
		if not attackActive then
			trackThread(task.spawn(runRoar))
		end
	elseif actionName == "Taunt" then
		if not attackActive then
			trackThread(task.spawn(runTaunt))
		end
	elseif actionName == "CombatAim" then
		combatAimLocked = not combatAimLocked
		updateHudStatus()
	end
end

local function bindCharacter(newChar: Model): ()
	clearRigState()

	local humInstance = newChar:WaitForChild("Humanoid", 10)
	local rootInstance = newChar:WaitForChild("HumanoidRootPart", 10)
	local torsoInstance = newChar:FindFirstChild("Torso")
	local headInstance = newChar:FindFirstChild("Head")
	local rArmInstance = newChar:FindFirstChild("Right Arm")
	local lArmInstance = newChar:FindFirstChild("Left Arm")
	local rLegInstance = newChar:FindFirstChild("Right Leg")
	local lLegInstance = newChar:FindFirstChild("Left Leg")

	if not (humInstance and humInstance:IsA("Humanoid")
		and rootInstance and rootInstance:IsA("BasePart")
		and torsoInstance and torsoInstance:IsA("BasePart")
		and headInstance and headInstance:IsA("BasePart")
		and rArmInstance and rArmInstance:IsA("BasePart")
		and lArmInstance and lArmInstance:IsA("BasePart")
		and rLegInstance and rLegInstance:IsA("BasePart")
		and lLegInstance and lLegInstance:IsA("BasePart")) then
		notifyUnresolvedR15(newChar)
		return
	end

	local rJoint = rootInstance:FindFirstChild("RootJoint")
	local neck = torsoInstance:FindFirstChild("Neck")
	local rSh = torsoInstance:FindFirstChild("Right Shoulder")
	local lSh = torsoInstance:FindFirstChild("Left Shoulder")
	local rHip = torsoInstance:FindFirstChild("Right Hip")
	local lHip = torsoInstance:FindFirstChild("Left Hip")

	if not (rJoint and rJoint:IsA("Motor6D")
		and neck and neck:IsA("Motor6D")
		and rSh and rSh:IsA("Motor6D")
		and lSh and lSh:IsA("Motor6D")
		and rHip and rHip:IsA("Motor6D")
		and lHip and lHip:IsA("Motor6D")) then
		notifyUnresolvedR15(newChar)
		return
	end

	sendR6CreditsOnce()

	baseRootC0 = rJoint.C0
	baseNeckC0 = neck.C0
	baseRightShoulderC0 = rSh.C0
	baseLeftShoulderC0 = lSh.C0
	baseRightHipC0 = rHip.C0
	baseLeftHipC0 = lHip.C0

	local rig: RigBundle = {
		character = newChar,
		humanoid = humInstance,
		rootPart = rootInstance,
		torso = torsoInstance,
		head = headInstance,
		rightArm = rArmInstance,
		leftArm = lArmInstance,
		rightLeg = rLegInstance,
		leftLeg = lLegInstance,
		rootJoint = rJoint,
		neck = neck,
		rightShoulder = rSh,
		leftShoulder = lSh,
		rightHip = rHip,
		leftHip = lHip,
	}
	activeRig = rig
	mountStatusGui(rig)

	local shadow = setupShadow(rig)
	activeShadow = shadow
	if shadow then
		shadow.model.Parent = rig.character
		shadow.model:PivotTo(rig.rootPart.CFrame * CF(0, 6, 5))
		lastAfterimagePos = shadow.rootPart.Position
		lastAfterimageClock = os.clock()
		trackThread(task.spawn(playIntro, rig, shadow))
	end

	local bgm = Instance.new("Sound")
	bgm.Name = "InternalWarBGM"
	bgm.Looped = true
	bgm.PlaybackSpeed = 1
	bgm.Volume = 1.5
	bgm.Parent = rig.character
	registerRigCleanup(function()
		if bgm.Parent ~= nil then
			bgm:Destroy()
		end
	end)

	local customAsset = ensureExecutorSoundtrack()
	if customAsset and #customAsset > 0 then
		bgm.SoundId = customAsset
		if CONFIG.PlaySong then
			pcall(function()
				bgm:Play()
			end)
		end
	end

	table.insert(rigConnections, rig.humanoid.Died:Connect(function()
		if shiftLockEnabled then
			disableShiftLock()
		end
		clearRigState()
	end))

	table.insert(rigConnections, rig.humanoid:GetPropertyChangedSignal("Jump"):Connect(function()
		if (disableJump or introLockActive) and rig.humanoid.Jump then
			rig.humanoid.Jump = false
		end
	end))

	table.insert(rigConnections, rig.humanoid.StateChanged:Connect(function(_oldState: Enum.HumanoidStateType, newState: Enum.HumanoidStateType)
		if (disableJump or introLockActive) and newState == Enum.HumanoidStateType.Jumping then
			rig.humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		end
	end))

	table.insert(rigConnections, rig.rootPart:GetPropertyChangedSignal("Anchored"):Connect(function()
		if introLockActive and not rig.rootPart.Anchored then
			enforceIntroLock(rig)
		end
	end))
end

if LocalPlayer.Character then
	trackThread(task.spawn(bindCharacter, LocalPlayer.Character))
end

trackConn(LocalPlayer.CharacterAdded:Connect(function(char: Model)
	trackThread(task.spawn(bindCharacter, char))
end))

trackConn(LocalPlayer.CharacterRemoving:Connect(function(removingChar: Model)
	if activeRig and activeRig.character == removingChar then
		if shiftLockEnabled then
			disableShiftLock()
		end
		clearRigState()
	end
end))

local keyActions: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.Z] = "Primary",
	[Enum.KeyCode.E] = "Throw",
	[Enum.KeyCode.R] = "Uppercut",
	[Enum.KeyCode.T] = "Roar",
	[Enum.KeyCode.Y] = "Taunt",
	[Enum.KeyCode.F] = "CombatAim",
}

trackConn(UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.UserInputType == Enum.UserInputType.Keyboard then
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			toggleShiftLock()
			return
		end
		local actionName = keyActions[input.KeyCode]
		if actionName then
			triggerAction(actionName)
		end
	end
end))

trackConn(RunService.PreRender:Connect(function(dt: number)
	if dt ~= dt or dt <= 0 then
		return
	end
	sineCounter += dt * 12
	local rig = activeRig
	if not rig or rig.character.Parent == nil or rig.rootPart.Parent == nil or rig.humanoid.Health <= 0 then
		return
	end

	stepJoints(rig, dt)

	if introLockActive then
		enforceIntroLock(rig)
	elseif rootedActive then
		disableJump = true
		rig.humanoid.WalkSpeed = 0
	else
		disableJump = false
		rig.humanoid.WalkSpeed = math.clamp(moveSpeed, 0, CONFIG.MaxWalkSpeed)
	end

	local camera = workspace.CurrentCamera
	if shiftLockEnabled and orientationConstraint and camera then
		local look = camera.CFrame.LookVector
		local horiz = VT(look.X, 0, look.Z)
		if horiz.Magnitude > 1e-3 then
			orientationConstraint.CFrame = CFrame.lookAt(Vector3.zero, horiz.Unit)
		end
		if not UserInputService.TouchEnabled and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
	end

	local shadow = activeShadow
	if shadow and shadow.rootPart.Parent ~= nil then
		if not attackActive then
			local bob = 0.25 * COS(sineCounter / 12)
			shadow.rootPart.CFrame = shadow.rootPart.CFrame:Lerp(rig.rootPart.CFrame * CF(0, 6 + bob, 5), 0.12)
		end
		local alpha = math.clamp(spiritAlpha + 0.12 * SIN(sineCounter / 12), 0.35, 0.75)
		for _, part in ipairs(shadow.ghostParts) do
			if part.Parent ~= nil then
				part.Transparency = alpha
			end
		end

		if not attackActive then
			local now = os.clock()
			local currentPos = shadow.rootPart.Position
			local prevPos = lastAfterimagePos
			if not prevPos then
				lastAfterimagePos = currentPos
				lastAfterimageClock = now
			elseif (currentPos - prevPos).Magnitude >= CONFIG.AfterimageStepDistance
				and (now - lastAfterimageClock) >= CONFIG.AfterimageMinInterval then
				lastAfterimagePos = currentPos
				lastAfterimageClock = now
				spawnShadowAfterimage(shadow)
			end
		end
	end
end))
