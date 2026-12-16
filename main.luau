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

-- This script peserves original rig layout, moves, i only made it "Modernized".
local CONFIG = {
	Size = 2,
	BaseWalkSpeed = 16,
	BaseMaxHealth = 200,
	ShiftLockOffset = Vector3.new(1.65, 0, 0),
	ShiftLockResponsiveness = 25,
	ShiftLockMaxTorque = 100000,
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

type RigState = {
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
	shadow: Model,
	shadowRoot: BasePart,
	shadowTorso: BasePart,
	shadowHead: BasePart,
	shadowRightArm: BasePart,
	shadowLeftArm: BasePart,
	shadowRightLeg: BasePart,
	shadowLeftLeg: BasePart,
	effectsFolder: Folder,
	ghostParts: { BasePart },
}

type WackySpec = {
	EffectType: string,
	CFrame: CFrame,
	Size: Vector3,
	MoveTo: Vector3?,
	Color: Color3,
	Rotation: number?,
	Time: number,
	StartTrans: number,
	EndTrans: number,
	SizeAdd: Vector3,
}

local rig: RigState? = nil
local connections: { RBXScriptConnection } = {}
local rigConnections: { RBXScriptConnection } = {}
local rigCleanups: { () -> () } = {}

local sine = 0
local auraE = 1.32
local attack = false
local replay = false
local activeFollowUp: "Throw" | "Uppercut" | nil = nil
local throwFollowUpPressed = false
local uppercutFollowUpPressed = false
local rooted = false
local introActive = false
local animPose = "Idle"
local creditsShown = false
local warnedNonR6: Model? = nil

local shiftLockActive = false
local savedAutoRotate: boolean? = nil
local savedCameraOffset: Vector3? = nil
local shiftAtt: Attachment? = nil
local shiftAlign: AlignOrientation? = nil

local function trackGlobalConn(conn: RBXScriptConnection): RBXScriptConnection
	table.insert(connections, conn)
	return conn
end

local function trackRigConn(conn: RBXScriptConnection): RBXScriptConnection
	table.insert(rigConnections, conn)
	return conn
end

local function addRigCleanup(fn: () -> ()): ()
	table.insert(rigCleanups, fn)
end

local function notify(title: string, text: string, icon: string?, duration: number): ()
	task.spawn(function()
		for _ = 1, 20 do
			local ok = pcall(function()
				StarterGui:SetCore("SendNotification", {
					Title = title,
					Text = text,
					Icon = icon,
					Duration = duration,
				})
			end)
			if ok then
				return
			end
			RunService.Heartbeat:Wait()
		end
	end)
end

local function disableShiftLock(): ()
	shiftLockActive = false
	if not UserInputService.TouchEnabled then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	if shiftAlign then
		shiftAlign:Destroy()
		shiftAlign = nil
	end
	if shiftAtt then
		shiftAtt:Destroy()
		shiftAtt = nil
	end
	if rig and rig.humanoid.Parent ~= nil then
		if savedAutoRotate ~= nil then
			rig.humanoid.AutoRotate = savedAutoRotate
		end
		if savedCameraOffset ~= nil then
			rig.humanoid.CameraOffset = savedCameraOffset
		end
	end
	savedAutoRotate = nil
	savedCameraOffset = nil
end

local function enableShiftLock(): ()
	if not rig or rig.humanoid.Health <= 0 then
		return
	end
	shiftLockActive = true
	savedAutoRotate = rig.humanoid.AutoRotate
	savedCameraOffset = rig.humanoid.CameraOffset
	rig.humanoid.CameraOffset = (savedCameraOffset or Vector3.zero) + CONFIG.ShiftLockOffset
	rig.humanoid.AutoRotate = false

	local att = Instance.new("Attachment")
	att.Name = "ShiftLockAttachment"
	att.Parent = rig.rootPart

	local align = Instance.new("AlignOrientation")
	align.Name = "ShiftLockOrientation"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = att
	align.Responsiveness = CONFIG.ShiftLockResponsiveness
	align.MaxTorque = CONFIG.ShiftLockMaxTorque
	align.RigidityEnabled = false
	align.Parent = rig.rootPart

	shiftAtt = att
	shiftAlign = align

	if not UserInputService.TouchEnabled then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	end
end

local function toggleShiftLock(): ()
	if shiftLockActive then
		disableShiftLock()
	else
		enableShiftLock()
	end
end

local function cleanupRig(): ()
	disableShiftLock()
	for _, c in ipairs(rigConnections) do
		if c.Connected then
			c:Disconnect()
		end
	end
	table.clear(rigConnections)

	for i = #rigCleanups, 1, -1 do
		pcall(rigCleanups[i])
	end
	table.clear(rigCleanups)

	if rig and rig.humanoid.Parent ~= nil then
		rig.humanoid.PlatformStand = false
		rig.humanoid.WalkSpeed = CONFIG.BaseWalkSpeed
	end
	if rig and rig.rootPart.Parent ~= nil then
		rig.rootPart.Anchored = false
	end

	rig = nil
	attack = false
	replay = false
	activeFollowUp = nil
	throwFollowUpPressed = false
	uppercutFollowUpPressed = false
	rooted = false
	introActive = false
	animPose = "Idle"
	auraE = 1.32
end

local function raycastIgnore(origin: Vector3, dir: Vector3, maxDist: number, extraIgnore: { Instance }?): (BasePart?, Vector3)
	local unit = dir.Magnitude > 1e-5 and dir.Unit or VT(0, -1, 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list: { Instance } = {}
	if rig then
		table.insert(list, rig.character)
		table.insert(list, rig.shadow)
		table.insert(list, rig.effectsFolder)
	end
	if extraIgnore then
		for _, inst in ipairs(extraIgnore) do
			table.insert(list, inst)
		end
	end
	params.FilterDescendantsInstances = list
	params.IgnoreWater = true

	local hit = workspace:Raycast(origin, unit * maxDist, params)
	if hit then
		return hit.Instance, hit.Position
	end
	return nil, origin + unit * maxDist
end

-- shiftlocking 
local function getAimPoint(currentRig: RigState): Vector3
	local cam = workspace.CurrentCamera
	if cam then
		local vp = cam.ViewportSize
		local ray = cam:ViewportPointToRay(vp.X * 0.5, vp.Y * 0.5, 0)
		local _, hitPos = raycastIgnore(ray.Origin, ray.Direction, 500, nil)
		return hitPos
	end
	return currentRig.rootPart.Position + currentRig.rootPart.CFrame.LookVector * 60
end

local function getNearbyHumanoids(origin: Vector3, radius: number): { { model: Model, humanoid: Humanoid, torso: BasePart?, root: BasePart? } }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignoreList: { Instance } = {}
	if rig then
		table.insert(ignoreList, rig.character)
		table.insert(ignoreList, rig.shadow)
		table.insert(ignoreList, rig.effectsFolder)
	end
	params.FilterDescendantsInstances = ignoreList

	local parts = workspace:GetPartBoundsInRadius(origin, radius, params)
	local seen: { [Model]: boolean } = {}
	local results: { { model: Model, humanoid: Humanoid, torso: BasePart?, root: BasePart? } } = {}

	for _, part in ipairs(parts) do
		local model = part:FindFirstAncestorOfClass("Model")
		if model and not seen[model] then
			if rig and (model == rig.character or model == rig.shadow) then
				continue
			end
			local hum = model:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				seen[model] = true
				local tPart = model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso")
				local rPart = model:FindFirstChild("HumanoidRootPart")
				table.insert(results, {
					model = model,
					humanoid = hum,
					torso = if tPart and tPart:IsA("BasePart") then tPart else nil,
					root = if rPart and rPart:IsA("BasePart") then rPart else nil,
				})
			end
		end
	end
	return results
end

local function applyDamage(hum: Humanoid, dmg: number): ()
	if hum.Health ~= hum.Health or dmg ~= dmg then
		return
	end
	local amount = math.max(dmg, 0)
	if hum.Health - amount > 0 then
		hum.Health -= amount
	else
		local parentModel = hum.Parent
		if parentModel then
			parentModel:BreakJoints()
		end
	end
end

local function playAudio(soundId: number, parent: Instance, volume: number, pitch: number): ()
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. tostring(soundId)
	s.Volume = volume
	s.PlaybackSpeed = pitch
	s.Parent = parent
	addRigCleanup(function()
		if s.Parent ~= nil then
			s:Destroy()
		end
	end)
	s.Ended:Once(function()
		if s.Parent ~= nil then
			s:Destroy()
		end
	end)
	s:Play()
	Debris:AddItem(s, 6)
end

local function wackEffect(spec: WackySpec): ()
	if not rig or rig.effectsFolder.Parent == nil then
		return
	end
	local part = Instance.new("Part")
	part.Name = "WACKYEFFECT"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Material = Enum.Material.Neon
	part.Color = spec.Color
	part.Transparency = spec.StartTrans
	part.CFrame = spec.CFrame

	local mesh: SpecialMesh? = nil
	if spec.EffectType == "Sphere" or spec.EffectType == "Cylinder" then
		part.Shape = if spec.EffectType == "Sphere" then Enum.PartType.Ball else Enum.PartType.Cylinder
		part.Size = spec.Size
	else
		part.Size = VT(1, 1, 1)
		local m = Instance.new("SpecialMesh")
		if spec.EffectType == "Ring" then
			m.MeshType = Enum.MeshType.FileMesh
			m.MeshId = "rbxassetid://3270017"
		elseif spec.EffectType == "Slash" then
			m.MeshType = Enum.MeshType.FileMesh
			m.MeshId = "rbxassetid://662586858"
		elseif spec.EffectType == "Round Slash" then
			m.MeshType = Enum.MeshType.FileMesh
			m.MeshId = "rbxassetid://662585058"
		elseif spec.EffectType == "Swirl" then
			m.MeshType = Enum.MeshType.FileMesh
			m.MeshId = "rbxassetid://1051557"
		elseif spec.EffectType == "Skull" then
			m.MeshType = Enum.MeshType.FileMesh
			m.MeshId = "rbxassetid://4770583"
		elseif spec.EffectType == "Crystal" then
			m.MeshType = Enum.MeshType.FileMesh
			m.MeshId = "rbxassetid://9756362"
		else
			m.MeshType = Enum.MeshType.Brick
		end
		m.Scale = spec.Size
		m.Parent = part
		mesh = m
	end

	part.Parent = rig.effectsFolder
	local alive = true
	addRigCleanup(function()
		alive = false
		if part.Parent ~= nil then
			part:Destroy()
		end
	end)

	task.spawn(function()
		local elapsed = 0
		local duration = math.max(spec.Time, 0.05)
		local moveVec = spec.MoveTo or Vector3.zero
		local rotStep = spec.Rotation or 0
		local curCf = spec.CFrame

		while elapsed < duration and alive and part.Parent ~= nil do
			local dt = RunService.Heartbeat:Wait()
			if not alive then
				break
			end
			elapsed += dt
			local alpha = math.clamp(elapsed / duration, 0, 1)
			curCf = CF(curCf.Position + moveVec * (dt * 60))
				* ANGLES(RAD(rotStep * dt * 60), RAD(rotStep * dt * 60), RAD(rotStep * dt * 60))
			part.CFrame = curCf
			part.Transparency = spec.StartTrans + (spec.EndTrans - spec.StartTrans) * alpha
			if mesh then
				mesh.Scale = mesh.Scale + spec.SizeAdd * (dt * 60)
			else
				part.Size = part.Size + spec.SizeAdd * (dt * 60)
			end
		end

		if part.Parent ~= nil then
			part:Destroy()
		end
	end)
end

local function attachFaceGradient(currentRig: RigState): () -> ()
	local parts: { Part } = {}
	local headMesh = currentRig.head:FindFirstChildOfClass("SpecialMesh")
	for i = 1, 16 do
		local p = Instance.new("Part")
		p.Name = "FaceGradient"
		p.Material = Enum.Material.Fabric
		p.Color = C3(0, 0, 0)
		p.Transparency = (i - 1) / 16.2
		p.Size = VT(1.01, 0.65, 1.01)
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.Parent = currentRig.head

		if headMesh then
			headMesh:Clone().Parent = p
		end

		local w = Instance.new("Weld")
		w.Part0 = currentRig.head
		w.Part1 = p
		w.C0 = CF(0, 0.45 - (i - 1) / 25, 0)
		w.C1 = CF()
		w.Parent = p
		table.insert(parts, p)
	end

	local cleared = false
	local function removeAll(): ()
		if cleared then
			return
		end
		cleared = true
		for _, p in ipairs(parts) do
			if p.Parent ~= nil then
				p:Destroy()
			end
		end
		table.clear(parts)
	end
	addRigCleanup(removeAll)
	return removeAll
end

local function roarSequence(presetTargets: { { model: Model, humanoid: Humanoid, torso: BasePart?, root: BasePart? } }?): ()
	local currentRig = rig
	if not currentRig then
		return
	end
	attack = true
	rooted = true
	animPose = "Roar"
	playAudio(CONFIG.RoarSoundId, currentRig.effectsFolder, 4, 1)

	local targets = presetTargets or getNearbyHumanoids(currentRig.rootPart.Position, 30)
	for _, entry in ipairs(targets) do
		if entry.model.Parent ~= nil and entry.humanoid.Health > 0 then
			applyDamage(entry.humanoid, MRANDOM(25, 50))
			local pushPart = entry.root or entry.torso
			if pushPart then
				local bv = Instance.new("BodyVelocity")
				bv.Name = "RoarKnockback"
				bv.MaxForce = VT(1, 1, 1) * math.huge
				local dir = pushPart.Position - currentRig.rootPart.Position
				bv.Velocity = (dir.Magnitude > 1e-4 and dir.Unit or VT(0, 1, 0)) * 150
				bv.Parent = pushPart
				Debris:AddItem(bv, 0.25)
			end
		end
	end

	for _ = 1, 20 do
		if not rig then
			break
		end
		local hitFloor, hitPos = raycastIgnore(currentRig.shadowRoot.Position, VT(0, -1, 0), 32, nil)
		if hitFloor then
			wackEffect({
				EffectType = "Block",
				CFrame = CF(hitPos) * ANGLES(RAD(MRANDOM(-360, 360)), RAD(MRANDOM(-360, 360)), RAD(MRANDOM(-360, 360))),
				Size = VT(1, 1, 1) * (MRANDOM(7, 15) / 10),
				MoveTo = VT(MRANDOM(-60, 60) / 60, MRANDOM(15, 60) / 60, MRANDOM(-60, 60) / 60),
				Color = hitFloor.Color,
				Rotation = 10,
				Time = 0.45,
				StartTrans = 0,
				EndTrans = 1,
				SizeAdd = VT(-0.02, -0.02, -0.02),
			})
		end
		wackEffect({
			EffectType = "Round Slash",
			CFrame = CF(hitPos) * ANGLES(0, RAD(MRANDOM(0, 360)), 0),
			Size = VT(0.15, 0.15, 0.15),
			MoveTo = Vector3.zero,
			Color = C3(1, 1, 1),
			Rotation = 0,
			Time = 0.25,
			StartTrans = 0,
			EndTrans = 1,
			SizeAdd = VT(0.05, 0.02, 0.05),
		})
		RunService.Heartbeat:Wait()
	end

	if presetTargets and rig then
		playAudio(CONFIG.RoarAfterSoundId, rig.head, 10, 1)
		local elapsed = 0
		while elapsed < 1.1 and rig do
			elapsed += RunService.Heartbeat:Wait()
		end
	end

	rooted = false
	animPose = "Idle"
	attack = false
end

local function punchSequence(): ()
	local currentRig = rig
	if not currentRig or attack then
		return
	end
	attack = true
	rooted = false
	animPose = "Punch"
	currentRig.humanoid.WalkSpeed = 12
	playAudio(588693579, currentRig.shadowRightArm, 6, MRANDOM(8, 12) / 10)

	for _ = 1, 8 do
		if not rig then
			break
		end
		wackEffect({
			EffectType = "Slash",
			CFrame = currentRig.shadowRightArm.CFrame * ANGLES(RAD(MRANDOM(-40, 40)), RAD(MRANDOM(-40, 40)), RAD(MRANDOM(-40, 40))),
			Size = VT(0.08, 0.08, 0.08),
			MoveTo = Vector3.zero,
			Color = C3(1, 1, 1),
			Rotation = 12,
			Time = 0.25,
			StartTrans = 0.1,
			EndTrans = 1,
			SizeAdd = VT(0.015, 0.015, 0.015),
		})
		currentRig.shadowRoot.CFrame = currentRig.shadowRoot.CFrame:Lerp(currentRig.rootPart.CFrame * CF(0, 3, -5), 0.4)
		RunService.Heartbeat:Wait()
	end

	local hitEntries: { { model: Model, humanoid: Humanoid, torso: BasePart?, root: BasePart? } } = {}
	if rig then
		local center = (rig.shadowRightArm.CFrame * CF(0, -2, 0)).Position
		for _, entry in ipairs(getNearbyHumanoids(center, 15)) do
			local torso = entry.torso
			if torso then
				table.insert(hitEntries, entry)
				task.spawn(function()
					playAudio(260430117, torso, 3, MRANDOM(8, 12) / 10)
					local wasAnchored = torso.Anchored
					local lockCf = torso.CFrame
					torso.Anchored = true
					for _ = 1, 25 do
						if entry.humanoid.Health <= 0 or torso.Parent == nil then
							break
						end
						applyDamage(entry.humanoid, 1)
						torso.CFrame = lockCf * CF(MRANDOM(-2, 2) / 10, MRANDOM(-2, 2) / 10, MRANDOM(-2, 2) / 10)
						RunService.Heartbeat:Wait()
					end
					if torso.Parent ~= nil then
						torso.Anchored = wasAnchored
					end
				end)
			end
		end
	end

	if rig then
		rig.humanoid.WalkSpeed = CONFIG.BaseWalkSpeed
	end

	if #hitEntries > 0 and rig then
		attack = false
		roarSequence(hitEntries)
		return
	end

	animPose = "Idle"
	attack = false
end

local function throwSequence(): ()
	local currentRig = rig
	if not currentRig or attack or replay then
		return
	end
	attack = true
	replay = true
	activeFollowUp = "Throw"
	throwFollowUpPressed = false
	animPose = "Throw"

	local armWeld = Instance.new("ManualWeld")
	armWeld.Name = "ThrowArmWeld"
	armWeld.Part0 = currentRig.shadowRightArm
	armWeld.Part1 = currentRig.shadowTorso
	armWeld.C0 = CF(0, 0, 0)
	armWeld.C1 = CF(0, 0, 0)
	armWeld.Parent = currentRig.shadowRightArm

	local liftOrigin = currentRig.shadowRoot.Position + VT(0, 50, 0)
	currentRig.humanoid.PlatformStand = true
	currentRig.rootPart.Anchored = true
	local aimTarget = getAimPoint(currentRig)

	for _ = 1, 12 do
		if not rig then
			break
		end
		aimTarget = getAimPoint(rig)
		local lookAtPos = VT(aimTarget.X, liftOrigin.Y, aimTarget.Z)
		currentRig.shadowRoot.CFrame = CFrame.lookAt(liftOrigin, lookAtPos)
		currentRig.rootPart.CFrame = currentRig.shadowRoot.CFrame * CF(0, -1, -2)
		RunService.Heartbeat:Wait()
	end

	local clearFace = attachFaceGradient(currentRig)

	if rig then
		rig.rootPart.CFrame = CFrame.lookAt((rig.shadowRightArm.CFrame * CF(0, -3, 0)).Position, aimTarget)
		playAudio(588693579, rig.shadowRightArm, 6, MRANDOM(8, 12) / 10)

		local floorPart: BasePart? = nil
		local floorPos = rig.rootPart.Position
		for _ = 1, 70 do
			if not rig then
				break
			end
			local hitP, hitPos = raycastIgnore(rig.rootPart.Position, rig.rootPart.CFrame.LookVector, 6, nil)
			if hitP then
				floorPart = hitP
				floorPos = hitPos
				rig.rootPart.CFrame = CF(hitPos + VT(0, 3.5, 0))
				break
			end
			rig.rootPart.CFrame = rig.rootPart.CFrame * CF(0, 0, -6)
			RunService.Heartbeat:Wait()
		end

		if floorPart and rig then
			playAudio(765590102, rig.torso, 2, MRANDOM(8, 12) / 10)
			local rockCount = MRANDOM(8, 13)
			local rocks: { Part } = {}
			local hoverGoals: { CFrame } = {}

			for i = 1, rockCount do
				local rock = Instance.new("Part")
				rock.Name = "Debree"
				rock.Anchored = true
				rock.CanCollide = false
				rock.Material = floorPart.Material
				rock.Color = floorPart.Color
				rock.Size = VT(1, 1, 1) * MRANDOM(2, 7)
				local startCf = CF(floorPos - VT(0, 4, 0)) * ANGLES(0, RAD((360 / rockCount) * i), 0) * CF(0, 0, MRANDOM(16, 24))
				rock.CFrame = startCf
				rock.Parent = rig.effectsFolder
				table.insert(rocks, rock)
				table.insert(hoverGoals, CF(startCf.Position + VT(0, MRANDOM(8, 14), 0)))
			end

			for _ = 1, 50 do
				if throwFollowUpPressed or not rig then
					break
				end
				for idx, r in ipairs(rocks) do
					if r.Parent ~= nil then
						r.CFrame = r.CFrame:Lerp(hoverGoals[idx], 0.25)
					end
				end
				RunService.Heartbeat:Wait()
			end

			if throwFollowUpPressed and rig then
				local launchDest = getAimPoint(rig)
				for _, r in ipairs(rocks) do
					if r.Parent ~= nil then
						local delta = launchDest - r.Position
						local dirUnit = delta.Magnitude > 1e-4 and delta.Unit or VT(0, -1, 0)
						r.CFrame = CFrame.lookAt(r.Position, r.Position + dirUnit)
						for _ = 1, 55 do
							if r.Parent == nil then
								break
							end
							local hitR, posR = raycastIgnore(r.Position, r.CFrame.LookVector, 4, { r })
							if hitR then
								r.Position = posR
								break
							end
							r.CFrame = r.CFrame * CF(0, 0, -4)
							RunService.Heartbeat:Wait()
						end
						if r.Parent ~= nil and rig then
							for _, targetEntry in ipairs(getNearbyHumanoids(r.Position, 22)) do
								applyDamage(targetEntry.humanoid, MRANDOM(10, 15))
								local tPart = targetEntry.torso or targetEntry.root
								if tPart then
									local bv = Instance.new("BodyVelocity")
									bv.Name = "DebreeFling"
									bv.MaxForce = VT(1, 1, 1) * math.huge
									bv.Velocity = dirUnit * 70
									bv.Parent = tPart
									Debris:AddItem(bv, 0.25)
								end
							end
							playAudio(CONFIG.ThrowImpactSoundId, rig.effectsFolder, 3, 1)
							wackEffect({
								EffectType = "Sphere",
								CFrame = r.CFrame,
								Size = r.Size,
								MoveTo = Vector3.zero,
								Color = C3(1, 1, 1),
								Rotation = 0,
								Time = 0.25,
								StartTrans = 0.2,
								EndTrans = 1,
								SizeAdd = VT(1.5, 1.5, 1.5),
							})
							r:Destroy()
						end
					end
				end
			else
				for _, r in ipairs(rocks) do
					if r.Parent ~= nil then
						r.Anchored = false
						r.CanCollide = true
						Debris:AddItem(r, 3)
					end
				end
			end
		end
	end

	clearFace()
	if armWeld.Parent ~= nil then
		armWeld:Destroy()
	end
	if rig then
		rig.humanoid.PlatformStand = false
		rig.rootPart.Anchored = false
	end
	throwFollowUpPressed = false
	replay = false
	activeFollowUp = nil
	animPose = "Idle"
	attack = false
end

local function uppercutSequence(): ()
	local currentRig = rig
	if not currentRig or attack or replay then
		return
	end
	attack = true
	replay = true
	activeFollowUp = "Uppercut"
	uppercutFollowUpPressed = false
	animPose = "Uppercut"
	currentRig.humanoid.WalkSpeed = 12
	playAudio(588693579, currentRig.shadowRightArm, 6, MRANDOM(8, 12) / 10)

	local center = (currentRig.shadowRightArm.CFrame * CF(0, -2, 0)).Position
	local lifted: { { model: Model, humanoid: Humanoid, root: BasePart, bp: BodyPosition } } = {}

	for _, entry in ipairs(getNearbyHumanoids(center, 15)) do
		local root = entry.root or entry.torso
		if root then
			local bp = Instance.new("BodyPosition")
			bp.Name = "UppercutLift"
			bp.MaxForce = VT(1, 1, 1) * 1e6
			bp.Position = root.Position + VT(0, 25, 0)
			bp.Parent = root
			root.AssemblyAngularVelocity = VT(MRANDOM(-20, 20), MRANDOM(-20, 20), MRANDOM(-20, 20))
			applyDamage(entry.humanoid, MRANDOM(12, 22))
			table.insert(lifted, {
				model = entry.model,
				humanoid = entry.humanoid,
				root = root,
				bp = bp,
			})
		end
	end

	local clearFace = attachFaceGradient(currentRig)
	local whackCount = 0

	for _ = 1, 55 do
		if not rig then
			break
		end
		if uppercutFollowUpPressed then
			uppercutFollowUpPressed = false
			whackCount += 1
			for _, item in ipairs(lifted) do
				if item.model.Parent ~= nil and item.humanoid.Health > 0 and item.root.Parent ~= nil then
					item.humanoid.PlatformStand = true
					local hitFloor, slamPos = raycastIgnore(item.root.Position + VT(0, 5, 0), VT(0, -1, 0), 60, { item.model })
					item.root.CFrame = CF(slamPos)
					applyDamage(item.humanoid, MRANDOM(12, 18))
					if hitFloor then
						wackEffect({
							EffectType = "Block",
							CFrame = CF(slamPos) * ANGLES(RAD(MRANDOM(-360, 360)), RAD(MRANDOM(-360, 360)), RAD(MRANDOM(-360, 360))),
							Size = VT(1, 1, 1) * 1.2,
							MoveTo = VT(MRANDOM(-30, 30) / 30, MRANDOM(10, 30) / 30, MRANDOM(-30, 30) / 30),
							Color = hitFloor.Color,
							Rotation = 12,
							Time = 0.35,
							StartTrans = 0,
							EndTrans = 1,
							SizeAdd = VT(-0.02, -0.02, -0.02),
						})
					end
					task.delay(0.45, function()
						if item.humanoid.Parent ~= nil and item.humanoid.Health > 0 then
							item.humanoid.PlatformStand = false
						end
					end)
				end
			end
			playAudio(CONFIG.UppercutSlamSoundId, currentRig.rightArm, 10, 1)
		end
		RunService.Heartbeat:Wait()
	end

	for _, item in ipairs(lifted) do
		if item.bp.Parent ~= nil then
			item.bp:Destroy()
		end
	end

	if whackCount > 4 and rig then
		playAudio(CONFIG.UppercutFinishSoundId, rig.head, 10, 1)
		local elapsed = 0
		while elapsed < 1.2 and rig do
			elapsed += RunService.Heartbeat:Wait()
		end
	end

	clearFace()
	if rig then
		rig.humanoid.WalkSpeed = CONFIG.BaseWalkSpeed
	end
	uppercutFollowUpPressed = false
	replay = false
	activeFollowUp = nil
	animPose = "Idle"
	attack = false
end

local function tauntSequence(): ()
	local currentRig = rig
	if not currentRig or attack then
		return
	end
	attack = true
	rooted = true
	animPose = "Taunt"
	playAudio(CONFIG.TauntSoundId, currentRig.head, 10, 1)
	local elapsed = 0
	while elapsed < 1.2 and rig do
		elapsed += RunService.Heartbeat:Wait()
	end
	rooted = false
	animPose = "Idle"
	attack = false
end

local function playIntro(currentRig: RigState): ()
	attack = true
	rooted = true
	introActive = true
	animPose = "Intro"
	auraE = 1.32
	playAudio(CONFIG.RoarSoundId, currentRig.effectsFolder, 4, 1)

	local _, groundPos = raycastIgnore(currentRig.rootPart.Position, VT(0, -1, 0), 24, nil)
	for i = 1, 18 do
		if not rig or not introActive then
			break
		end
		local ringCf = CF(groundPos) * ANGLES(0, RAD(MRANDOM(0, 360)), 0) * CF(0, 0, MRANDOM(1, 20))
		wackEffect({
			EffectType = "Sphere",
			CFrame = ringCf,
			Size = VT(1, 2, 1),
			MoveTo = VT(0, MRANDOM(5, 10) / 10, 0),
			Color = C3(1, 1, 1),
			Rotation = 0,
			Time = 0.65,
			StartTrans = 0,
			EndTrans = 1,
			SizeAdd = VT(0.1, 1, 0.1),
		})
		if i % 3 == 0 then
			RunService.Heartbeat:Wait()
		end
	end

	introActive = false
	rooted = false
	attack = false
	animPose = "Idle"
end

local function resolveSoundtrack(): string?
	local env = (getfenv :: () -> { [string]: any })()
	local isFileFn = env.isfile
	local writeFileFn = env.writefile
	local httpFn = env.request or env.http_request
	local assetFn = env.getcustomasset or env.getsynasset

	if type(isFileFn) == "function" and type(writeFileFn) == "function" then
		local okExists, exists = pcall(isFileFn, CONFIG.SoundtrackFile)
		if not (okExists and exists) then
			local body: string? = nil
			if type(httpFn) == "function" then
				local okReq, resp = pcall(httpFn, { Url = CONFIG.SoundtrackUrl, Method = "GET" })
				if okReq and type(resp) == "table" and type(resp.Body) == "string" then
					body = resp.Body
				end
			elseif type(game.HttpGet) == "function" then
				local okGet, raw = pcall(game.HttpGet, game, CONFIG.SoundtrackUrl)
				if okGet and type(raw) == "string" then
					body = raw
				end
			end
			if body and #body > 0 then
				pcall(writeFileFn, CONFIG.SoundtrackFile, body)
			end
		end
	end

	if type(assetFn) == "function" then
		local okAsset, assetUri = pcall(assetFn, CONFIG.SoundtrackFile)
		if okAsset and type(assetUri) == "string" and #assetUri > 0 then
			return assetUri
		end
	end
	return nil
end

local function buildShadowRig(char: Model, hum: Humanoid, hrp: BasePart, torso: BasePart, head: BasePart, rArm: BasePart, lArm: BasePart, rLeg: BasePart, lLeg: BasePart, rJoint: Motor6D, neck: Motor6D, rSh: Motor6D, lSh: Motor6D, rHip: Motor6D, lHip: Motor6D): RigState?
	local prevArch = char.Archivable
	char.Archivable = true
	local shadow = char:Clone()
	char.Archivable = prevArch
	if not shadow then
		return nil
	end

	shadow.Name = LocalPlayer.Name .. "'s War"
	shadow.Parent = nil
	addRigCleanup(function()
		if shadow.Parent ~= nil then
			shadow:Destroy()
		end
	end)

	local sHrp = shadow:FindFirstChild("HumanoidRootPart")
	local sTorso = shadow:FindFirstChild("Torso")
	local sHead = shadow:FindFirstChild("Head")
	local sRArm = shadow:FindFirstChild("Right Arm")
	local sLArm = shadow:FindFirstChild("Left Arm")
	local sRLeg = shadow:FindFirstChild("Right Leg")
	local sLLeg = shadow:FindFirstChild("Left Leg")

	if not (sHrp and sHrp:IsA("BasePart")
		and sTorso and sTorso:IsA("BasePart")
		and sHead and sHead:IsA("BasePart")
		and sRArm and sRArm:IsA("BasePart")
		and sLArm and sLArm:IsA("BasePart")
		and sRLeg and sRLeg:IsA("BasePart")
		and sLLeg and sLLeg:IsA("BasePart")) then
		shadow:Destroy()
		return nil
	end

	local sRootJoint = sHrp:FindFirstChild("RootJoint")
	local sNeck = sTorso:FindFirstChild("Neck")
	local sRSh = sTorso:FindFirstChild("Right Shoulder")
	local sLSh = sTorso:FindFirstChild("Left Shoulder")
	local sRHip = sTorso:FindFirstChild("Right Hip")
	local sLHip = sTorso:FindFirstChild("Left Hip")

	if not (sRootJoint and sRootJoint:IsA("Motor6D")
		and sNeck and sNeck:IsA("Motor6D")
		and sRSh and sRSh:IsA("Motor6D")
		and sLSh and sLSh:IsA("Motor6D")
		and sRHip and sRHip:IsA("Motor6D")
		and sLHip and sLHip:IsA("Motor6D")) then
		shadow:Destroy()
		return nil
	end

	local sz = CONFIG.Size
	sHrp.Size = hrp.Size * sz
	sTorso.Size = torso.Size * sz
	sRArm.Size = rArm.Size * sz
	sLArm.Size = lArm.Size * sz
	sRLeg.Size = rLeg.Size * sz
	sLLeg.Size = lLeg.Size * sz
	sHead.Size = VT(1, 1, 1) * sz

	sRootJoint.C0 = ROOTC0
	sRootJoint.C1 = ROOTC0
	sNeck.C0 = NECKC0 * CF(0, 0, sz - 1)
	sNeck.C1 = CF(0, -0.5 * sz, 0) * ANGLES(RAD(-90), RAD(0), RAD(180))
	sRSh.C1 = CF(0, 0.5 * sz, -0.35 * sz)
	sLSh.C1 = CF(0, 0.5 * sz, -0.35 * sz)
	sRHip.C0 = CF(sz, -sz, 0) * ANGLES(RAD(0), RAD(90), RAD(0))
	sLHip.C0 = CF(-sz, -sz, 0) * ANGLES(RAD(0), RAD(-90), RAD(0))
	sRHip.C1 = CF(0.5 * sz, sz, 0) * ANGLES(RAD(0), RAD(90), RAD(0))
	sLHip.C1 = CF(-0.5 * sz, sz, 0) * ANGLES(RAD(0), RAD(-90), RAD(0))

	sRootJoint.Part0 = hrp
	sRootJoint.Part1 = sTorso
	sRootJoint.Parent = hrp
	sNeck.Part0 = sTorso
	sNeck.Part1 = sHead
	sNeck.Parent = sTorso
	sRSh.Part0 = sTorso
	sRSh.Part1 = sRArm
	sRSh.Parent = sTorso
	sLSh.Part0 = sTorso
	sLSh.Part1 = sLArm
	sLSh.Parent = sTorso
	sRHip.Part0 = sTorso
	sRHip.Part1 = sRLeg
	sRHip.Parent = sTorso
	sLHip.Part0 = sTorso
	sLHip.Part1 = sLLeg
	sLHip.Parent = sTorso

	sHrp.Anchored = true
	shadow.PrimaryPart = sHrp

	local ghostParts: { BasePart } = { sTorso, sHead, sRArm, sLArm, sRLeg, sLLeg }
	for _, d in ipairs(shadow:GetDescendants()) do
		if d:IsA("BaseScript")
			or d:IsA("Accessory")
			or d:IsA("Tool")
			or d:IsA("ForceField")
			or d:IsA("Decal")
			or d:IsA("Texture")
			or d:IsA("SurfaceAppearance")
			or d:IsA("CharacterMesh") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Color = C3(1, 1, 1)
			d.Material = Enum.Material.Neon
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = false
		end
	end
	sHrp.Transparency = 1
	for _, gp in ipairs(ghostParts) do
		gp.Transparency = 0.55
	end

	local effectsFolder = Instance.new("Folder")
	effectsFolder.Name = "Effects"
	effectsFolder.Parent = char
	addRigCleanup(function()
		if effectsFolder.Parent ~= nil then
			effectsFolder:Destroy()
		end
	end)

	shadow.Parent = char
	shadow:PivotTo(hrp.CFrame * CF(0, 6, 5))

	return {
		character = char,
		humanoid = hum,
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
		shadow = shadow,
		shadowRoot = sHrp,
		shadowTorso = sTorso,
		shadowHead = sHead,
		shadowRightArm = sRArm,
		shadowLeftArm = sLArm,
		shadowRightLeg = sRLeg,
		shadowLeftLeg = sLLeg,
		effectsFolder = effectsFolder,
		ghostParts = ghostParts,
	}
end

local function initCharacter(char: Model): ()
	cleanupRig()

	local hum = char:WaitForChild("Humanoid", 10)
	local hrp = char:WaitForChild("HumanoidRootPart", 10)
	local torso = char:FindFirstChild("Torso")
	local head = char:FindFirstChild("Head")
	local rArm = char:FindFirstChild("Right Arm")
	local lArm = char:FindFirstChild("Left Arm")
	local rLeg = char:FindFirstChild("Right Leg")
	local lLeg = char:FindFirstChild("Left Leg")

	if not (hum and hum:IsA("Humanoid")
		and hrp and hrp:IsA("BasePart")
		and torso and torso:IsA("BasePart")
		and head and head:IsA("BasePart")
		and rArm and rArm:IsA("BasePart")
		and lArm and lArm:IsA("BasePart")
		and rLeg and rLeg:IsA("BasePart")
		and lLeg and lLeg:IsA("BasePart")) then
		if warnedNonR6 ~= char then
			warnedNonR6 = char
			notify("Unresolved", "only executed in R6, not yet supports R15", nil, 15)
		end
		return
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
		if warnedNonR6 ~= char then
			warnedNonR6 = char
			notify("Unresolved", "only executed in R6, not yet supports R15", nil, 15)
		end
		return
	end

	if not creditsShown then
		creditsShown = true
		notify("gOb scripts", "This Convert Is by gOb..", "rbxthumb://type=Asset&id=126389658690593&w=150&h=150", 15)
		task.delay(0.35, function()
			notify("Jp1234pot on GitHub", "and re-modernized by ME!", nil, 10)
		end)
	end

	local built = buildShadowRig(char, hum, hrp, torso, head, rArm, lArm, rLeg, lLeg, rJoint, neck, rSh, lSh, rHip, lHip)
	if not built then
		return
	end
	rig = built

	local bgm = Instance.new("Sound")
	bgm.Name = "InternalWarBGM"
	bgm.Looped = true
	bgm.PlaybackSpeed = 1
	bgm.Volume = 1.5
	bgm.Parent = char
	addRigCleanup(function()
		if bgm.Parent ~= nil then
			bgm:Destroy()
		end
	end)

	local soundUri = resolveSoundtrack()
	if soundUri and #soundUri > 0 then
		bgm.SoundId = soundUri
		if CONFIG.PlaySong then
			pcall(function()
				bgm:Play()
			end)
		end
	end

	trackRigConn(hum.Died:Connect(cleanupRig))
	task.spawn(playIntro, built)
end

local function stepPose(currentRig: RigState, dt: number): ()
	local alpha = math.clamp(dt * 12, 0, 1)
	local baseRSh = CF(1, 0.5, 0) * ANGLES(RAD(0), RAD(90), RAD(0))
	local baseLSh = CF(-1, 0.5, 0) * ANGLES(RAD(0), RAD(-90), RAD(0))
	local baseRHip = CF(1, -1, 0) * ANGLES(RAD(0), RAD(90), RAD(0))
	local baseLHip = CF(-1, -1, 0) * ANGLES(RAD(0), RAD(-90), RAD(0))

	local goalRoot = ROOTC0
	local goalNeck = NECKC0
	local goalRSh = baseRSh
	local goalLSh = baseLSh
	local goalRHip = baseRHip
	local goalLHip = baseLHip

	if animPose == "Intro" or animPose == "Roar" then
		goalRSh = CF(1, 0.5, 0) * ANGLES(RAD(45), RAD(25), RAD(45))
		goalLSh = CF(-1, 0.5, 0) * ANGLES(RAD(45), RAD(-25), RAD(-45))
		goalNeck = NECKC0 * ANGLES(RAD(20), RAD(0), RAD(0))
	elseif animPose == "Punch" then
		goalRSh = CF(1, 0.5, -0.45) * ANGLES(RAD(90), RAD(0), RAD(10))
		goalLSh = CF(-1, 0.5, 0.25) * ANGLES(RAD(-35), RAD(-40), RAD(-15))
	elseif animPose == "Throw" then
		goalRSh = CF(1, 0.6, -0.35) * ANGLES(RAD(110), RAD(15), RAD(0))
		goalLSh = CF(-1, 0.6, -0.35) * ANGLES(RAD(110), RAD(-15), RAD(0))
	elseif animPose == "Uppercut" then
		goalRSh = CF(1, 0.7, -0.25) * ANGLES(RAD(155), RAD(0), RAD(0))
	elseif animPose == "Taunt" then
		goalRSh = CF(1, 0.5, -0.2) * ANGLES(RAD(75), RAD(0), RAD(-20))
		goalNeck = NECKC0 * ANGLES(RAD(0), RAD(20), RAD(10))
	else
		local vel = currentRig.rootPart.AssemblyLinearVelocity
		local horiz = VT(vel.X, 0, vel.Z).Magnitude
		if horiz > 1.5 then
			local sw = SIN(sine) * 0.65
			goalRHip = baseRHip * ANGLES(sw, RAD(0), RAD(0))
			goalLHip = baseLHip * ANGLES(-sw, RAD(0), RAD(0))
			goalRSh = baseRSh * ANGLES(-sw * 0.7, RAD(0), RAD(0))
			goalLSh = baseLSh * ANGLES(sw * 0.7, RAD(0), RAD(0))
		else
			goalNeck = NECKC0 * ANGLES(SIN(sine * 0.5) * 0.04, RAD(0), RAD(0))
		end
	end

	currentRig.rootJoint.C0 = currentRig.rootJoint.C0:Lerp(goalRoot, alpha)
	currentRig.neck.C0 = currentRig.neck.C0:Lerp(goalNeck, alpha)
	currentRig.rightShoulder.C0 = currentRig.rightShoulder.C0:Lerp(goalRSh, alpha)
	currentRig.leftShoulder.C0 = currentRig.leftShoulder.C0:Lerp(goalLSh, alpha)
	currentRig.rightHip.C0 = currentRig.rightHip.C0:Lerp(goalRHip, alpha)
	currentRig.leftHip.C0 = currentRig.leftHip.C0:Lerp(goalLHip, alpha)
end

if LocalPlayer.Character then
	task.spawn(initCharacter, LocalPlayer.Character)
end

trackGlobalConn(LocalPlayer.CharacterAdded:Connect(function(char: Model)
	task.spawn(initCharacter, char)
end))

trackGlobalConn(LocalPlayer.CharacterRemoving:Connect(function(removing: Model)
	if rig and rig.character == removing then
		cleanupRig()
	end
end))

trackGlobalConn(UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed or input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	local code = input.KeyCode
	if code == Enum.KeyCode.LeftShift or code == Enum.KeyCode.RightShift then
		toggleShiftLock()
	elseif code == Enum.KeyCode.Z then
		if not attack then
			task.spawn(punchSequence)
		end
	elseif code == Enum.KeyCode.E then
		if replay and attack and activeFollowUp == "Throw" then
			throwFollowUpPressed = true
		elseif not attack then
			task.spawn(throwSequence)
		end
	elseif code == Enum.KeyCode.R then
		if replay and attack and activeFollowUp == "Uppercut" then
			uppercutFollowUpPressed = true
		elseif not attack then
			task.spawn(uppercutSequence)
		end
	elseif code == Enum.KeyCode.T then
		if not attack then
			task.spawn(roarSequence, nil)
		end
	elseif code == Enum.KeyCode.Y then
		if not attack then
			task.spawn(tauntSequence)
		end
	end
end))

trackGlobalConn(RunService.PreRender:Connect(function(dt: number)
	if dt ~= dt or dt <= 0 then
		return
	end
	sine += dt * 12
	local currentRig = rig
	if not currentRig or currentRig.character.Parent == nil or currentRig.rootPart.Parent == nil or currentRig.humanoid.Health <= 0 then
		return
	end

	if rooted then
		currentRig.humanoid.WalkSpeed = 0
		currentRig.humanoid.Jump = false
	elseif not attack then
		currentRig.humanoid.WalkSpeed = CONFIG.BaseWalkSpeed
	end

	if shiftLockActive and shiftAlign and workspace.CurrentCamera then
		local look = workspace.CurrentCamera.CFrame.LookVector
		local horiz = VT(look.X, 0, look.Z)
		if horiz.Magnitude > 1e-3 then
			shiftAlign.CFrame = CFrame.lookAt(Vector3.zero, horiz.Unit)
		end
	end

	if currentRig.shadowRoot.Parent ~= nil then
		if not attack then
			local hoverY = 6 + 0.25 * COS(sine / 12)
			currentRig.shadowRoot.CFrame = currentRig.shadowRoot.CFrame:Lerp(currentRig.rootPart.CFrame * CF(0, hoverY, 5), 0.12)
		end
		auraE = math.max(0.55, auraE - 0.0032)
		local ghostAlpha = math.clamp(0.55 + 0.12 * SIN(sine / 12), 0.35, 0.75)
		for _, gp in ipairs(currentRig.ghostParts) do
			if gp.Parent ~= nil then
				gp.Transparency = ghostAlpha
			end
		end
	end

	stepPose(currentRig, dt)
end))
