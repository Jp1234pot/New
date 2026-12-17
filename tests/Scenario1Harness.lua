--!strict
-- Isolated Scenario 1 lifecycle harness (Tests A-E) with D2 verification and cleanup diagnostics.
-- Requires FakeMouse ModuleScript exporting createBridge(config).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FakeMouseModule = require(ReplicatedStorage:WaitForChild("FakeMouse"))
local localPlayer = Players.LocalPlayer
assert(localPlayer ~= nil, "Expected LocalPlayer")

local TEST_TIMEOUT_SEC = 0.25

export type Scenario1Report = {
	passed: boolean,
	failureError: string?,
	replacementOutcome: string?,
	cleanupErrors: { string },
}

local function makeTestCharacter(name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Anchored = true
	hrp.Parent = model
	model.PrimaryPart = hrp
	model.Parent = workspace
	return model
end

local function assertFailedBind(snap, expectedOutcome: string)
	assert(table.isfrozen(snap), "Snapshot must be frozen")
	assert(snap.lastOutcome == expectedOutcome, "Expected " .. expectedOutcome .. ", got " .. tostring(snap.lastOutcome))
	assert(snap.activeInputConnections == 0, "Expected 0 activeInputConnections")
	assert(snap.activeSoundConnections == 0, "Expected 0 activeSoundConnections")
	assert(snap.activeSoundLifecycleConnections == 0, "Expected 0 activeSoundLifecycleConnections")
	assert(snap.activeSchedulerConnections == 0, "Expected 0 activeSchedulerConnections")
	assert(snap.trackedSoundCount == 0, "Expected 0 trackedSoundCount")
	assert(snap.pendingSoundCount == 0, "Expected 0 pendingSoundCount")
	assert(snap.soundReportsDispatched == 0, "Expected 0 soundReportsDispatched")
	assert(snap.hasActiveCharacter == false, "Expected no active character")
	assert(snap.hasActiveUserInputEvent == false, "Expected no active UserInputEvent")
	assert(snap.hasActiveGetClientProperty == false, "Expected no active GetClientProperty")
end

local function assertSuccessfulBind(snap)
	assert(table.isfrozen(snap), "Snapshot must be frozen")
	assert(snap.lastOutcome == "BOUND", "Expected BOUND, got " .. tostring(snap.lastOutcome))
	assert(snap.hasActiveCharacter == true, "Expected active character")
	assert(snap.hasActiveUserInputEvent == true, "Expected active UserInputEvent")
	assert(snap.hasActiveGetClientProperty == true, "Expected active GetClientProperty")
	assert(snap.activeInputConnections == 6, "Expected 6 activeInputConnections")
	assert(snap.activeSoundLifecycleConnections == 2, "Expected 2 activeSoundLifecycleConnections")
	assert(snap.activeSoundConnections == snap.trackedSoundCount * 2, "Expected 2 per-sound connections per tracked sound")
	assert(snap.activeSchedulerConnections == 1, "Expected 1 activeSchedulerConnections")
end

local function runScenario1(): Scenario1Report
	local originalCharacter: Model? = localPlayer.Character
	local bridge = FakeMouseModule.createBridge({
		autoBind = false,
		remoteWaitTimeout = TEST_TIMEOUT_SEC,
	})
	local createdModels: { Model } = {}
	local cleanupErrors: { string } = {}
	local replacementOutcome: string? = nil

	local function recordCleanup(label: string, fn: () -> ())
		local ok, err = pcall(fn)
		if not ok then
			table.insert(cleanupErrors, label .. ": " .. tostring(err))
		end
	end

	local function trackModel(m: Model): Model
		table.insert(createdModels, m)
		return m
	end

	local function cleanupAll()
		recordCleanup("unbindNow", function()
			bridge.unbindNow()
		end)
		recordCleanup("shutdown", function()
			bridge.shutdown()
		end)
		recordCleanup("restoreCharacter", function()
			if originalCharacter and originalCharacter.Parent ~= nil then
				localPlayer.Character = originalCharacter
			elseif localPlayer.Character ~= nil and table.find(createdModels, localPlayer.Character) ~= nil then
				localPlayer.Character = nil
			end
		end)
		for i = #createdModels, 1, -1 do
			local model = createdModels[i]
			createdModels[i] = nil
			if model and model.Parent ~= nil then
				recordCleanup("destroyModel:" .. model.Name, function()
					model:Destroy()
				end)
			end
		end
	end

	local ok, err = pcall(function()
		-- Test A: Both remotes absent -> REMOTE_TIMEOUT
		do
			local charA = trackModel(makeTestCharacter("Scenario1_TestA"))
			localPlayer.Character = charA
			assert(bridge.bindNow(charA) == "REMOTE_TIMEOUT", "Test A failed")
			assertFailedBind(bridge.getSnapshot(), "REMOTE_TIMEOUT")
		end

		-- Test B: First remote only -> REMOTE_TIMEOUT
		do
			local charB = trackModel(makeTestCharacter("Scenario1_TestB"))
			local ev = Instance.new("RemoteEvent")
			ev.Name = "UserInputEvent"
			ev.Parent = charB
			localPlayer.Character = charB
			assert(bridge.bindNow(charB) == "REMOTE_TIMEOUT", "Test B failed")
			assertFailedBind(bridge.getSnapshot(), "REMOTE_TIMEOUT")
		end

		-- Test C: Wrong first remote class -> INVALID_REMOTE
		do
			local charC = trackModel(makeTestCharacter("Scenario1_TestC"))
			local wrongRemote = Instance.new("Folder")
			wrongRemote.Name = "UserInputEvent"
			wrongRemote.Parent = charC
			localPlayer.Character = charC
			assert(bridge.bindNow(charC) == "INVALID_REMOTE", "Test C failed")
			assertFailedBind(bridge.getSnapshot(), "INVALID_REMOTE")
		end

		-- Test D: Character replaced during wait -> D1 SUPERSEDED, D2 REMOTE_TIMEOUT
		do
			local charD1 = trackModel(makeTestCharacter("Scenario1_TestD1"))
			local charD2 = trackModel(makeTestCharacter("Scenario1_TestD2"))
			localPlayer.Character = charD1

			local completedOutcome: string? = nil
			task.spawn(function()
				completedOutcome = bridge.bindNow(charD1)
			end)

			task.wait(0.05)
			localPlayer.Character = charD2
			task.spawn(function()
				replacementOutcome = bridge.bindNow(charD2)
			end)

			task.wait(TEST_TIMEOUT_SEC + 0.1)
			assert(completedOutcome == "SUPERSEDED", "Test D expected D1 SUPERSEDED, got " .. tostring(completedOutcome))
			assert(replacementOutcome == "REMOTE_TIMEOUT", "Test D expected D2 REMOTE_TIMEOUT, got " .. tostring(replacementOutcome))
			local snapD = bridge.getSnapshot()
			assert(snapD.supersededCount >= 1, "Expected supersededCount >= 1")
			assert(snapD.pendingSoundCount == 0, "Expected 0 pendingSoundCount")
			assert(snapD.soundReportsDispatched == 0, "Expected 0 soundReportsDispatched")
		end

		-- Test E: Valid remotes after timeout -> BOUND
		do
			local charE = trackModel(makeTestCharacter("Scenario1_TestE"))
			local ev = Instance.new("RemoteEvent")
			ev.Name = "UserInputEvent"
			ev.Parent = charE
			local fn = Instance.new("RemoteFunction")
			fn.Name = "GetClientProperty"
			fn.Parent = charE

			localPlayer.Character = charE
			assert(bridge.bindNow(charE) == "BOUND", "Test E failed")
			assertSuccessfulBind(bridge.getSnapshot())
		end
	end)

	cleanupAll()

	local cleanupFailure = if #cleanupErrors > 0 then "Cleanup errors: " .. table.concat(cleanupErrors, " | ") else nil
	local failureError = if not ok then tostring(err) elseif cleanupFailure then cleanupFailure else nil

	return table.freeze({
		passed = ok and #cleanupErrors == 0,
		failureError = failureError,
		replacementOutcome = replacementOutcome,
		cleanupErrors = table.freeze(cleanupErrors),
	})
end

return table.freeze({
	runScenario1 = runScenario1,
})
