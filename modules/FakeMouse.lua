--!strict
-- Client compatibility bridge (FakeMouse.lua) aligned with Server Integration Contract v1.2.
-- Preserves main.lua, ArtificialHB, swait, WACKYEFFECT, and conversion lines 177-406 untouched.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

export type BindOutcome = "BOUND" | "SUPERSEDED" | "REMOTE_TIMEOUT" | "INVALID_REMOTE" | "INVALID_STATE"

export type BridgeConfig = {
	autoBind: boolean?,
	remoteWaitTimeout: number?,
	isCurrentCharacter: ((Model) -> boolean)?,
}

export type TrackedSoundEntry = {
	sound: Sound,
	lastLoudness: number,
	lastSentLoudness: number?,
	lastReportClock: number,
	queued: boolean,
	ancestryConn: RBXScriptConnection?,
	destroyingConn: RBXScriptConnection?,
}

export type BridgeSnapshot = {
	destroyed: boolean,
	characterGeneration: number,
	bindAttempts: number,
	boundCount: number,
	timeoutCount: number,
	invalidRemoteCount: number,
	supersededCount: number,
	invalidStateCount: number,
	inputEventsSent: number,
	soundReportsDispatched: number,
	soundReportsAcknowledged: number,
	activeInputConnections: number,
	activeSoundConnections: number,
	activeSoundLifecycleConnections: number,
	activeSchedulerConnections: number,
	trackedSoundCount: number,
	pendingSoundCount: number,
	inFlightSoundReports: number,
	hasActiveCharacter: boolean,
	hasActiveUserInputEvent: boolean,
	hasActiveGetClientProperty: boolean,
	lastOutcome: BindOutcome?,
}

export type BridgeController = {
	start: () -> (),
	bindNow: (character: Model) -> BindOutcome,
	unbindNow: () -> (),
	shutdown: () -> (),
	getSnapshot: () -> BridgeSnapshot,
}

local FORWARD_GPE_INPUTS = false
local DEFAULT_REMOTE_WAIT_TIMEOUT = 30

-- Sound-report scheduler bounds (aligned with Contract v1.2 limits)
local MAX_SOUND_REPORTS_PER_SEC = 50
local MIN_PER_SOUND_REPORT_INTERVAL = 0.035
local MAX_PENDING_SOUND_REPORTS = 64
local MAX_IN_FLIGHT_SOUND_REPORTS = 1
local SCHEDULER_STEP_INTERVAL = 0.04

local function isFiniteNumber(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

local function isAllowedInputState(state: Enum.UserInputState): boolean
	return state == Enum.UserInputState.Begin or state == Enum.UserInputState.End
end

local function isEligibleWorkspaceSound(inst: Instance): boolean
	if not inst:IsA("Sound") then
		return false
	end
	if inst.Parent == nil then
		return false
	end
	return inst:IsDescendantOf(workspace)
end

local function createBridge(config: BridgeConfig?): BridgeController
	local cfg: BridgeConfig = config or {}
	local autoBind = if cfg.autoBind == nil then true else cfg.autoBind
	local remoteWaitTimeout = cfg.remoteWaitTimeout or DEFAULT_REMOTE_WAIT_TIMEOUT
	local isCurrentCharacter = cfg.isCurrentCharacter or function(character: Model): boolean
		return localPlayer.Character == character
	end

	local localPlayer = Players.LocalPlayer
	assert(localPlayer ~= nil, "Expected LocalPlayer for FakeMouse bridge")
	local mouse = localPlayer:GetMouse()

	local destroyed = false
	local started = false
	local bindGeneration = 0

	local activeCharacter: Model? = nil
	local activeUserInputEvent: RemoteEvent? = nil
	local activeGetClientProperty: RemoteFunction? = nil

	local playerConnections: { RBXScriptConnection } = {}
	local characterConnections: { RBXScriptConnection } = {}

	local activeInputConnections = 0
	local activeSoundConnections = 0
	local activeSoundLifecycleConnections = 0
	local activeSchedulerConnections = 0

	local trackedSounds: { Sound } = {}
	local soundEntries: { [Sound]: TrackedSoundEntry } = {}

	local pendingSoundQueue: { Sound } = {}
	local sentTimestamps: { number } = {}
	local inFlightSoundReports = 0
	local schedulerThread: thread? = nil

	local bindAttempts = 0
	local boundCount = 0
	local timeoutCount = 0
	local invalidRemoteCount = 0
	local supersededCount = 0
	local invalidStateCount = 0
	local inputEventsSent = 0
	local soundReportsDispatched = 0
	local soundReportsAcknowledged = 0
	local lastOutcome: BindOutcome? = nil

	local function getSnapshot(): BridgeSnapshot
		return table.freeze({
			destroyed = destroyed,
			characterGeneration = bindGeneration,
			bindAttempts = bindAttempts,
			boundCount = boundCount,
			timeoutCount = timeoutCount,
			invalidRemoteCount = invalidRemoteCount,
			supersededCount = supersededCount,
			invalidStateCount = invalidStateCount,
			inputEventsSent = inputEventsSent,
			soundReportsDispatched = soundReportsDispatched,
			soundReportsAcknowledged = soundReportsAcknowledged,
			activeInputConnections = activeInputConnections,
			activeSoundConnections = activeSoundConnections,
			activeSoundLifecycleConnections = activeSoundLifecycleConnections,
			activeSchedulerConnections = activeSchedulerConnections,
			trackedSoundCount = #trackedSounds,
			pendingSoundCount = #pendingSoundQueue,
			inFlightSoundReports = inFlightSoundReports,
			hasActiveCharacter = activeCharacter ~= nil,
			hasActiveUserInputEvent = activeUserInputEvent ~= nil,
			hasActiveGetClientProperty = activeGetClientProperty ~= nil,
			lastOutcome = lastOutcome,
		})
	end

	local function isCharacterAndRemotesValid(
		character: Model,
		userInputEvent: RemoteEvent,
		getClientProperty: RemoteFunction,
		generation: number
	): boolean
		if destroyed or generation ~= bindGeneration then
			return false
		end
		if not isCurrentCharacter(character) then
			return false
		end
		if character.Parent == nil or not character:IsDescendantOf(workspace) then
			return false
		end
		if not userInputEvent:IsDescendantOf(game) or userInputEvent.Parent ~= character then
			return false
		end
		if not getClientProperty:IsDescendantOf(game) or getClientProperty.Parent ~= character then
			return false
		end
		return true
	end

	local function removeSoundFromQueue(soundInst: Sound)
		for i = #pendingSoundQueue, 1, -1 do
			if pendingSoundQueue[i] == soundInst then
				table.remove(pendingSoundQueue, i)
			end
		end
	end

	local function clearTrackedSounds()
		for i = #trackedSounds, 1, -1 do
			local soundInst = trackedSounds[i]
			local entry = soundEntries[soundInst]
			if entry then
				if entry.ancestryConn then
					entry.ancestryConn:Disconnect()
					activeSoundConnections = math.max(0, activeSoundConnections - 1)
				end
				if entry.destroyingConn then
					entry.destroyingConn:Disconnect()
					activeSoundConnections = math.max(0, activeSoundConnections - 1)
				end
				entry.queued = false
				soundEntries[soundInst] = nil
			end
			trackedSounds[i] = nil
		end
		table.clear(pendingSoundQueue)
		table.clear(sentTimestamps)
		activeSoundConnections = 0
	end

	local function untrackSound(soundInst: Sound)
		local entry = soundEntries[soundInst]
		if entry then
			if entry.ancestryConn then
				entry.ancestryConn:Disconnect()
				activeSoundConnections = math.max(0, activeSoundConnections - 1)
			end
			if entry.destroyingConn then
				entry.destroyingConn:Disconnect()
				activeSoundConnections = math.max(0, activeSoundConnections - 1)
			end
			entry.queued = false
			soundEntries[soundInst] = nil
		end

		removeSoundFromQueue(soundInst)

		for i = #trackedSounds, 1, -1 do
			if trackedSounds[i] == soundInst then
				table.remove(trackedSounds, i)
				break
			end
		end
	end

	local function disconnectCharacterBridge()
		for _, conn in ipairs(characterConnections) do
			conn:Disconnect()
		end
		table.clear(characterConnections)
		activeInputConnections = 0
		activeSoundLifecycleConnections = 0
		activeSchedulerConnections = 0

		clearTrackedSounds()
		activeCharacter = nil
		activeUserInputEvent = nil
		activeGetClientProperty = nil
	end

	local function enqueueSoundReport(soundInst: Sound, generation: number)
		if destroyed or generation ~= bindGeneration then
			return
		end
		local entry = soundEntries[soundInst]
		if not entry or entry.queued then
			return
		end
		if #pendingSoundQueue >= MAX_PENDING_SOUND_REPORTS then
			return
		end
		entry.queued = true
		table.insert(pendingSoundQueue, soundInst)
	end

	local function safeFireUserInput(payload: { [string]: any }, generation: number)
		if destroyed or generation ~= bindGeneration then
			return
		end
		local char = activeCharacter
		local ev = activeUserInputEvent
		local fn = activeGetClientProperty
		if not char or not ev or not fn then
			return
		end
		if not isCharacterAndRemotesValid(char, ev, fn, generation) then
			return
		end

		local ok = pcall(function()
			ev:FireServer(payload)
		end)
		if ok then
			inputEventsSent += 1
		end
	end

	local function pruneSentTimestamps(now: number)
		local writeIdx = 1
		for i = 1, #sentTimestamps do
			local t = sentTimestamps[i]
			if (now - t) <= 1.0 then
				sentTimestamps[writeIdx] = t
				writeIdx += 1
			end
		end
		for i = writeIdx, #sentTimestamps do
			sentTimestamps[i] = nil
		end
	end

	local function dispatchSoundReportAsync(
		soundInst: Sound,
		loudness: number,
		generation: number,
		funcInst: RemoteFunction,
		charInst: Model
	)
		inFlightSoundReports += 1
		soundReportsDispatched += 1

		task.spawn(function()
			local ack: any = false
			local ok = pcall(function()
				ack = funcInst:InvokeServer(soundInst, loudness)
			end)

			inFlightSoundReports = math.max(0, inFlightSoundReports - 1)

			if ok and ack == true then
				soundReportsAcknowledged += 1
				local entry = soundEntries[soundInst]
				if entry and not destroyed and generation == bindGeneration and activeCharacter == charInst then
					entry.lastSentLoudness = loudness
					entry.lastReportClock = os.clock()
				end
			end
		end)
	end

	local function pumpSoundReportQueue(generation: number)
		if destroyed or generation ~= bindGeneration then
			return
		end

		local char = activeCharacter
		local ev = activeUserInputEvent
		local fn = activeGetClientProperty
		if not char or not ev or not fn or not isCharacterAndRemotesValid(char, ev, fn, generation) then
			return
		end

		local now = os.clock()
		pruneSentTimestamps(now)

		while #pendingSoundQueue > 0 and inFlightSoundReports < MAX_IN_FLIGHT_SOUND_REPORTS do
			if #sentTimestamps >= MAX_SOUND_REPORTS_PER_SEC then
				break
			end

			local soundInst = table.remove(pendingSoundQueue, 1)
			if not soundInst then
				break
			end

			local entry = soundEntries[soundInst]
			if entry then
				entry.queued = false
			end

			if not entry or not isEligibleWorkspaceSound(soundInst) then
				untrackSound(soundInst)
			else
				local currentLoudness = soundInst.PlaybackLoudness
				entry.lastLoudness = currentLoudness
				if isFiniteNumber(currentLoudness)
					and entry.lastSentLoudness ~= currentLoudness
					and (now - entry.lastReportClock) >= MIN_PER_SOUND_REPORT_INTERVAL
				then
					table.insert(sentTimestamps, now)
					dispatchSoundReportAsync(soundInst, currentLoudness, generation, fn, char)
				end
			end
		end

		if #pendingSoundQueue < MAX_PENDING_SOUND_REPORTS then
			for i = 1, #trackedSounds do
				if #pendingSoundQueue >= MAX_PENDING_SOUND_REPORTS then
					break
				end
				local soundInst = trackedSounds[i]
				local entry = soundEntries[soundInst]
				if entry and not entry.queued and isFiniteNumber(entry.lastLoudness) then
					if entry.lastSentLoudness ~= entry.lastLoudness then
						entry.queued = true
						table.insert(pendingSoundQueue, soundInst)
					end
				end
			end
		end
	end

	local function startSoundSchedulerLoop()
		if schedulerThread ~= nil then
			return
		end

		schedulerThread = task.spawn(function()
			while not destroyed do
				local currentGen = bindGeneration
				if activeCharacter and activeGetClientProperty and activeUserInputEvent then
					pumpSoundReportQueue(currentGen)
				end
				task.wait(SCHEDULER_STEP_INTERVAL)
			end
			schedulerThread = nil
		end)
	end

	local function stopSoundSchedulerLoop()
		local threadRef = schedulerThread
		schedulerThread = nil
		if threadRef and coroutine.status(threadRef) ~= "dead" then
			pcall(function()
				task.cancel(threadRef)
			end)
		end
	end

	local function registerSound(inst: Instance, generation: number)
		if destroyed or generation ~= bindGeneration then
			return
		end
		if not isEligibleWorkspaceSound(inst) then
			return
		end
		local soundInst = inst :: Sound
		if soundEntries[soundInst] then
			return
		end

		local initialLoudness = soundInst.PlaybackLoudness
		local entry: TrackedSoundEntry = {
			sound = soundInst,
			lastLoudness = initialLoudness,
			lastSentLoudness = nil,
			lastReportClock = 0,
			queued = false,
			ancestryConn = nil,
			destroyingConn = nil,
		}

		entry.ancestryConn = soundInst.AncestryChanged:Connect(function(_, parent)
			if parent == nil or not isEligibleWorkspaceSound(soundInst) then
				untrackSound(soundInst)
			end
		end)
		activeSoundConnections += 1

		entry.destroyingConn = soundInst.Destroying:Connect(function()
			untrackSound(soundInst)
		end)
		activeSoundConnections += 1

		soundEntries[soundInst] = entry
		table.insert(trackedSounds, soundInst)
		enqueueSoundReport(soundInst, generation)
	end

	local function recordOutcome(outcome: BindOutcome): BindOutcome
		lastOutcome = outcome
		if outcome == "BOUND" then
			boundCount += 1
		elseif outcome == "REMOTE_TIMEOUT" then
			timeoutCount += 1
		elseif outcome == "INVALID_REMOTE" then
			invalidRemoteCount += 1
		elseif outcome == "SUPERSEDED" then
			supersededCount += 1
		elseif outcome == "INVALID_STATE" then
			invalidStateCount += 1
		end
		return outcome
	end

	local function resolveCharacterRemotes(
		character: Model,
		generation: number
	): (RemoteEvent?, RemoteFunction?, BindOutcome?)
		local rawEvent = character:WaitForChild("UserInputEvent", remoteWaitTimeout)
		if destroyed or generation ~= bindGeneration then
			return nil, nil, "SUPERSEDED"
		end
		if not isCurrentCharacter(character) or character.Parent == nil then
			return nil, nil, "INVALID_STATE"
		end
		if not rawEvent then
			return nil, nil, "REMOTE_TIMEOUT"
		end
		if not rawEvent:IsA("RemoteEvent") then
			return nil, nil, "INVALID_REMOTE"
		end

		local rawFunc = character:WaitForChild("GetClientProperty", remoteWaitTimeout)
		if destroyed or generation ~= bindGeneration then
			return nil, nil, "SUPERSEDED"
		end
		if not isCurrentCharacter(character) or character.Parent == nil then
			return nil, nil, "INVALID_STATE"
		end
		if not rawFunc then
			return nil, nil, "REMOTE_TIMEOUT"
		end
		if not rawFunc:IsA("RemoteFunction") then
			return nil, nil, "INVALID_REMOTE"
		end

		return rawEvent :: RemoteEvent, rawFunc :: RemoteFunction, nil
	end

	local function bindCharacter(character: Model): BindOutcome
		bindAttempts += 1
		bindGeneration += 1
		local generation = bindGeneration

		disconnectCharacterBridge()

		local userInputEvent, getClientProperty, waitFailure = resolveCharacterRemotes(character, generation)
		if not userInputEvent or not getClientProperty then
			disconnectCharacterBridge()
			return recordOutcome(waitFailure or "REMOTE_TIMEOUT")
		end

		if not isCharacterAndRemotesValid(character, userInputEvent, getClientProperty, generation) then
			disconnectCharacterBridge()
			return recordOutcome("INVALID_STATE")
		end

		activeCharacter = character
		activeUserInputEvent = userInputEvent
		activeGetClientProperty = getClientProperty

		getClientProperty.OnClientInvoke = function(_modeOrInst: any, _targetOrProp: any)
			return nil
		end

		-- Input listeners
		table.insert(characterConnections, UserInputService.InputChanged:Connect(function(io: InputObject)
			if io.UserInputType == Enum.UserInputType.MouseMovement then
				safeFireUserInput({ Mouse = true, Target = mouse.Target, Hit = mouse.Hit }, generation)
			end
		end))
		activeInputConnections += 1

		table.insert(characterConnections, mouse.Changed:Connect(function(propName: string)
			if propName == "Target" or propName == "Hit" then
				safeFireUserInput({ Mouse = true, Target = mouse.Target, Hit = mouse.Hit }, generation)
			end
		end))
		activeInputConnections += 1

		table.insert(characterConnections, UserInputService.InputBegan:Connect(function(io: InputObject, gpe: boolean)
			if gpe and not FORWARD_GPE_INPUTS then
				return
			end
			if not isAllowedInputState(io.UserInputState) then
				return
			end
			safeFireUserInput({
				InputObject = true,
				KeyCode = io.KeyCode,
				UserInputType = io.UserInputType,
				UserInputState = io.UserInputState,
			}, generation)
		end))
		activeInputConnections += 1

		table.insert(characterConnections, UserInputService.InputEnded:Connect(function(io: InputObject, gpe: boolean)
			if gpe and not FORWARD_GPE_INPUTS then
				return
			end
			if not isAllowedInputState(io.UserInputState) then
				return
			end
			safeFireUserInput({
				InputObject = true,
				KeyCode = io.KeyCode,
				UserInputType = io.UserInputType,
				UserInputState = io.UserInputState,
			}, generation)
		end))
		activeInputConnections += 1

		table.insert(characterConnections, mouse.KeyDown:Connect(function(k: string)
			safeFireUserInput({ KeyEvent = "Down", Key = k }, generation)
		end))
		activeInputConnections += 1

		table.insert(characterConnections, mouse.KeyUp:Connect(function(k: string)
			safeFireUserInput({ KeyEvent = "Up", Key = k }, generation)
		end))
		activeInputConnections += 1

		-- Sound tracking & scheduler
		startSoundSchedulerLoop()

		for _, desc in ipairs(workspace:GetDescendants()) do
			registerSound(desc, generation)
		end

		table.insert(characterConnections, workspace.DescendantAdded:Connect(function(desc: Instance)
			registerSound(desc, generation)
		end))
		activeSoundLifecycleConnections += 1

		table.insert(characterConnections, character.DescendantAdded:Connect(function(desc: Instance)
			registerSound(desc, generation)
		end))
		activeSoundLifecycleConnections += 1

		table.insert(characterConnections, RunService.RenderStepped:Connect(function()
			if destroyed or generation ~= bindGeneration then
				return
			end
			for i = #trackedSounds, 1, -1 do
				local soundInst = trackedSounds[i]
				local entry = soundEntries[soundInst]
				if not entry or not isEligibleWorkspaceSound(soundInst) then
					untrackSound(soundInst)
				else
					local currentLoudness = soundInst.PlaybackLoudness
					if currentLoudness ~= entry.lastLoudness then
						entry.lastLoudness = currentLoudness
						enqueueSoundReport(soundInst, generation)
					end
				end
			end
		end))
		activeSchedulerConnections += 1

		return recordOutcome("BOUND")
	end

	local function unbindNow()
		bindGeneration += 1
		disconnectCharacterBridge()
	end

	local function shutdown()
		if destroyed then
			return
		end
		destroyed = true
		bindGeneration += 1
		stopSoundSchedulerLoop()
		disconnectCharacterBridge()
		for _, conn in ipairs(playerConnections) do
			conn:Disconnect()
		end
		table.clear(playerConnections)
	end

	local function start()
		if started or destroyed or not autoBind then
			return
		end
		started = true

		table.insert(playerConnections, localPlayer.CharacterAdded:Connect(function(newChar: Model)
			task.spawn(bindCharacter, newChar)
		end))

		table.insert(playerConnections, localPlayer.CharacterRemoving:Connect(function(oldChar: Model)
			if activeCharacter == oldChar then
				unbindNow()
			end
		end))

		if localPlayer.Character then
			task.spawn(bindCharacter, localPlayer.Character)
		end
	end

	return table.freeze({
		start = start,
		bindNow = bindCharacter,
		unbindNow = unbindNow,
		shutdown = shutdown,
		getSnapshot = getSnapshot,
	})
end

return table.freeze({
	createBridge = createBridge,
})
