--!strict
-- Stage 4 observational baseline for Jp1234pot/New.
-- Run this file separately through the executor. It does not edit main.lua.
-- Baseline mode performs source acquisition, compilation, and read-only inspection only.

local CONVERSION_URL = "https://raw.githubusercontent.com/Jp1234pot/New/main/modules/FakeMouseMainConversion.lua"
local ASSET_FALLBACK_ID = 2967724627

-- Independent safety gates. Leave both false for this diagnostic.
local EXECUTE_CONVERSION_CHUNK = false
local ALLOW_HIERARCHY_MUTATION = false

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local function safeFullName(inst)
	if typeof(inst) ~= "Instance" then
		return "nil"
	end
	local ok, name = pcall(function()
		return inst:GetFullName()
	end)
	return ok and name or "<GetFullName error>"
end

-- Search only within this player's PlayerGui. Recursive lookup supports
-- PlayerGui > Weapon GUI > FakeMouseMainConversion without changing ancestry.
local function findConversionScript(playerObj)
	if typeof(playerObj) ~= "Instance" or not playerObj:IsA("Player") then
		return nil, "LocalPlayer is unavailable or invalid"
	end

	local playerGui = playerObj:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil, "PlayerGui was not found"
	end

	local candidates = {}
	for _, descendant in ipairs(playerGui:GetDescendants()) do
		if descendant.Name == "FakeMouseMainConversion" and descendant:IsA("Script") then
			table.insert(candidates, descendant)
		end
	end

	if #candidates == 0 then
		return nil, "No FakeMouseMainConversion Script found under PlayerGui"
	end
	if #candidates > 1 then
		return nil, "Multiple FakeMouseMainConversion Scripts found under PlayerGui: " .. tostring(#candidates)
	end

	return candidates[1], nil
end

local existingConversionScript, discoveryError = findConversionScript(LocalPlayer)
if not existingConversionScript then
	warn("[STAGE 4] Target discovery stopped: " .. tostring(discoveryError))
	return
end

print("[STAGE 4] Target found:", safeFullName(existingConversionScript))

local function getSessionState(customSession)
	local targetTable
	if type(customSession) == "table" then
		targetTable = customSession
	else
		local root = (type(getgenv) == "function" and getgenv()) or _G
		if type(root.__FakeMouseConversionSession) ~= "table" then
			root.__FakeMouseConversionSession = {}
		end
		targetTable = root.__FakeMouseConversionSession
	end

	if type(targetTable.executed) ~= "boolean" then
		targetTable.executed = false
	end
	if type(targetTable.runCount) ~= "number" then
		targetTable.runCount = 0
	end

	return targetTable
end

local function computeTextFingerprint(sourceText)
	if type(sourceText) ~= "string" then
		return nil
	end

	-- DJB2-32 is for run-to-run comparison only, not cryptographic provenance.
	local hash = 5381
	for i = 1, #sourceText do
		hash = (hash * 33 + string.byte(sourceText, i)) % 4294967296
	end

	return string.format("djb2-32:%08x", hash)
end

local function isValidPlayer(playerObj)
	return typeof(playerObj) == "Instance" and playerObj:IsA("Player")
end

local function getScriptDisabledState(targetScript)
	if typeof(targetScript) ~= "Instance" or not targetScript:IsA("Script") then
		return "INVALID"
	end

	local ok, disabledValue = pcall(function()
		return targetScript.Disabled
	end)
	if not ok or type(disabledValue) ~= "boolean" then
		return "INVALID"
	end

	return disabledValue and "DISABLED" or "ENABLED"
end

local function getFakeMouseEnabledState(fakeMouseChild)
	if typeof(fakeMouseChild) ~= "Instance" or not fakeMouseChild:IsA("LocalScript") then
		return "INVALID"
	end

	local ok, enabledValue = pcall(function()
		return fakeMouseChild.Enabled
	end)
	if not ok or type(enabledValue) ~= "boolean" then
		return "INVALID"
	end

	return enabledValue and "ENABLED" or "DISABLED"
end

-- Read-only inspection. This function does not parent, clone, destroy,
-- enable/disable instances, or initialize session globals.
local function inspectHierarchyAndSnapshot(targetScript, playerObj)
	local validPlayer = isValidPlayer(playerObj)
	local playerGui = validPlayer and playerObj:FindFirstChildOfClass("PlayerGui") or nil
	local hasPlayerGui = typeof(playerGui) == "Instance"
	local character = validPlayer and playerObj.Character or nil
	local hasCharacter = typeof(character) == "Instance"

	local isScript = typeof(targetScript) == "Instance" and targetScript:IsA("Script")
	local disabledState = getScriptDisabledState(targetScript)
	local parentInst = isScript and targetScript.Parent or nil
	local grandParentInst = typeof(parentInst) == "Instance" and parentInst.Parent or nil
	local fakeMouseChild = isScript and targetScript:FindFirstChild("FakeMouse") or nil
	local hasFakeMouseLocalScript =
		typeof(fakeMouseChild) == "Instance" and fakeMouseChild:IsA("LocalScript")
	local fakeMouseEnabledState = getFakeMouseEnabledState(fakeMouseChild)

	local structureValid = (
		isScript
		and validPlayer
		and hasPlayerGui
		and hasCharacter
		and parentInst == playerGui
		and grandParentInst == playerObj
		and hasFakeMouseLocalScript
	)

	-- This is carrier readiness, not proof that the FakeMouse bridge is active.
	local executionReady = structureValid and disabledState == "DISABLED"

	return {
		playerValid = validPlayer,
		playerFullName = validPlayer and safeFullName(playerObj) or "INVALID_OR_NIL",
		playerGuiPresent = hasPlayerGui,
		playerGuiFullName = hasPlayerGui and safeFullName(playerGui) or "MISSING",
		characterPresent = hasCharacter,
		characterChildCount = hasCharacter and #character:GetChildren() or 0,
		isScript = isScript,
		disabledState = disabledState,
		scriptFullName = isScript and safeFullName(targetScript) or "INVALID_OR_NIL",
		parentFullName = safeFullName(parentInst),
		grandParentFullName = safeFullName(grandParentInst),
		hasFakeMouseLocalScript = hasFakeMouseLocalScript,
		fakeMouseChildClass = typeof(fakeMouseChild) == "Instance" and fakeMouseChild.ClassName or "NONE",
		fakeMouseEnabledState = fakeMouseEnabledState,
		structureValid = structureValid,
		executionReady = executionReady,
	}
end

-- Retained from the Stage 4 loader for a later, separately authorized
-- preparation pass. The independent mutation gate below remains false.
local function prepareInitialConversionHierarchy(targetScript, playerObj, fakeMouseTemplate)
	if not isValidPlayer(playerObj) then
		return false, "FAILED", "playerObj must be a valid Player instance"
	end
	if typeof(targetScript) ~= "Instance" or not targetScript:IsA("Script") then
		return false, "FAILED", "targetScript must be a valid Script instance"
	end
	if getScriptDisabledState(targetScript) ~= "DISABLED" then
		return false, "FAILED", "Carrier Script must have Disabled == true before reparenting"
	end

	local playerGui = playerObj:FindFirstChildOfClass("PlayerGui")
	if typeof(playerGui) ~= "Instance" then
		return false, "FAILED", "PlayerGui not found under Player"
	end

	local existingFakeMouse = targetScript:FindFirstChild("FakeMouse")
	local needsClone = false
	if existingFakeMouse then
		if not existingFakeMouse:IsA("LocalScript") then
			return false, "FAILED", "Existing FakeMouse child is not a LocalScript"
		end
	else
		if typeof(fakeMouseTemplate) == "Instance" and fakeMouseTemplate:IsA("LocalScript") then
			needsClone = true
		else
			return false, "FAILED", "Missing FakeMouse child and no valid LocalScript template provided"
		end
	end

	local snapshotBefore = inspectHierarchyAndSnapshot(targetScript, playerObj)
	local mutated = false

	if targetScript.Parent ~= playerGui then
		targetScript.Parent = playerGui
		mutated = true
	end

	if needsClone then
		local cloned = fakeMouseTemplate:Clone()
		cloned.Name = "FakeMouse"
		cloned.Parent = targetScript
		mutated = true
	end

	local snapshotAfter = inspectHierarchyAndSnapshot(targetScript, playerObj)
	if not snapshotAfter.structureValid then
		return false, "FAILED", "Structural validation failed after preparation"
	end

	if not mutated and snapshotBefore.structureValid then
		return true, "ALREADY_VALID", "Hierarchy already matched Player -> PlayerGui -> Script -> FakeMouse"
	end

	return true, "PREPARED", "Hierarchy prepared with DISABLED carrier Script"
end

local function acquireSource()
	local httpOk, httpResult = pcall(function()
		return game:HttpGet(CONVERSION_URL)
	end)

	if httpOk and type(httpResult) == "string" and #httpResult > 0 then
		return {
			status = "PASS",
			kind = "RAW_SOURCE",
			sourceText = httpResult,
			sourceLength = #httpResult,
			sourceFingerprint = computeTextFingerprint(httpResult),
			detail = "Acquired " .. tostring(#httpResult) .. " chars from raw GitHub",
		}
	end

	local assetOk, assetResult = pcall(function()
		local objects = game:GetObjects("rbxassetid://" .. tostring(ASSET_FALLBACK_ID))
		assert(objects and objects[1], "Asset returned no root instance")
		local instance = objects[1]:FindFirstChild("FakeMouseMainConversion")
		assert(instance, "FakeMouseMainConversion missing from asset")
		return instance
	end)

	if assetOk and typeof(assetResult) == "Instance" then
		return {
			status = "ACQUIRED_INSTANCE",
			kind = "ASSET_INSTANCE",
			sourceText = nil,
			sourceLength = 0,
			sourceFingerprint = nil,
			instance = assetResult,
			detail = "Raw fetch failed (" .. tostring(httpResult) .. "); acquired Instance "
				.. safeFullName(assetResult),
		}
	end

	return {
		status = "FAIL",
		kind = "NONE",
		sourceText = nil,
		sourceLength = 0,
		sourceFingerprint = nil,
		instance = nil,
		detail = "Raw fetch failed (" .. tostring(httpResult) .. "); asset fallback failed ("
			.. tostring(assetResult) .. ")",
	}
end

local function compileSource(sourceText)
	if type(sourceText) ~= "string" or #sourceText == 0 then
		return { status = "FAIL", chunk = nil, detail = "Empty or non-string source text" }
	end
	if type(loadstring) ~= "function" then
		return { status = "FAIL", chunk = nil, detail = "loadstring unavailable" }
	end

	local callOk, functionOrError, syntaxError = pcall(loadstring, sourceText)
	if not callOk then
		return {
			status = "FAIL",
			chunk = nil,
			detail = "loadstring call error: " .. tostring(functionOrError),
		}
	end
	if type(functionOrError) ~= "function" then
		return {
			status = "FAIL",
			chunk = nil,
			detail = "Compile error: " .. tostring(syntaxError or functionOrError),
		}
	end

	return { status = "PASS", chunk = functionOrError, detail = "Compiled to function" }
end

local function bindEnvironment(chunk, targetScript)
	if type(setfenv) ~= "function" then
		return false, nil, "setfenv unavailable"
	end

	local outerEnv = (type(getfenv) == "function") and getfenv(1) or _G
	local boundEnv = { script = targetScript }

	setmetatable(boundEnv, {
		__index = function(_, key)
			if key == "script" then
				return boundEnv.script
			end
			return outerEnv[key]
		end,
		__newindex = function(tbl, key, value)
			rawset(tbl, key, value)
		end,
	})

	local ok, err = pcall(setfenv, chunk, boundEnv)
	if not ok then
		return false, nil, "setfenv failed: " .. tostring(err)
	end

	return true, boundEnv, "Bound script to " .. safeFullName(targetScript)
end

local function runConversionLoader(options)
	options = options or {}
	local players = game:GetService("Players")
	local playerObj = options.player or players.LocalPlayer
	local targetScript = options.targetScript

	local prepStatus = "NOT_REQUESTED"
	local prepOk = true
	local prepDetail = "Read-only baseline mode; no hierarchy mutation requested"

	if options.prepareHierarchy == true then
		if not ALLOW_HIERARCHY_MUTATION then
			prepOk = false
			prepStatus = "BLOCKED_MUTATION_GATE"
			prepDetail = "Hierarchy mutation is disabled (ALLOW_HIERARCHY_MUTATION == false)"
		else
			prepOk, prepStatus, prepDetail = prepareInitialConversionHierarchy(
				targetScript,
				playerObj,
				options.fakeMouseTemplate
			)
		end
	end

	local snapshot = inspectHierarchyAndSnapshot(targetScript, playerObj)
	local report = {
		acquisition = { status = "NOT_RUN", length = 0, fingerprint = nil, detail = nil },
		compilation = { status = "NOT_RUN", detail = nil },
		execution = {
			status = "GATED_OFF",
			detail = "Execution disabled (EXECUTE_CONVERSION_CHUNK == false)",
		},
		hierarchyPreparation = { ok = prepOk, status = prepStatus, detail = prepDetail },
		hierarchySnapshot = snapshot,
		bridgeVerification = { status = "DEFERRED", detail = "Stage 5 not enabled" },
	}

	local acquisition = acquireSource()
	report.acquisition.status = acquisition.status
	report.acquisition.length = acquisition.sourceLength or 0
	report.acquisition.fingerprint = acquisition.sourceFingerprint
	report.acquisition.detail = acquisition.detail

	if acquisition.status == "FAIL" then
		return report
	end
	if acquisition.kind ~= "RAW_SOURCE" then
		report.compilation.status = "SKIPPED"
		report.compilation.detail = "Asset fallback returned an Instance; no raw string compiled"
		return report
	end

	local compilation = compileSource(acquisition.sourceText)
	report.compilation.status = compilation.status
	report.compilation.detail = compilation.detail

	if compilation.status ~= "PASS" then
		return report
	end

	if not EXECUTE_CONVERSION_CHUNK or options.execute ~= true then
		report.execution.status = "GATED_OFF"
		report.execution.detail = "Compilation succeeded; execution gate is OFF"
		return report
	end
	if not prepOk then
		report.execution.status = "BLOCKED_PREPARATION"
		report.execution.detail = "Hierarchy preparation failed (" .. tostring(prepStatus) .. "): "
			.. tostring(prepDetail)
		return report
	end
	if not snapshot.executionReady then
		report.execution.status = "BLOCKED_HIERARCHY"
		report.execution.detail = "Required hierarchy or DISABLED carrier prerequisite not met"
		return report
	end

	-- Session state is initialized only after preparation and readiness checks pass.
	local session = getSessionState(options.session)
	if session.executed then
		report.execution.status = "REJECTED_DUPLICATE"
		report.execution.detail = "Session one-shot guard blocked repeated execution"
		return report
	end

	local boundOk, _, bindDetail = bindEnvironment(compilation.chunk, targetScript)
	report.binding = { ok = boundOk, detail = bindDetail }
	if not boundOk then
		report.execution.status = "BLOCKED"
		report.execution.detail = "Cannot execute without valid script environment binding: "
			.. tostring(bindDetail)
		return report
	end

	session.executed = true
	session.runCount += 1

	local executionOk, executionError = pcall(compilation.chunk)
	if executionOk then
		report.execution.status = "PASS"
		report.execution.detail = "Chunk executed without uncaught Lua error"
	else
		report.execution.status = "FAIL"
		report.execution.detail = "Chunk runtime error: " .. tostring(executionError)
	end

	return report
end

-- First baseline invocation: both gates are false and neither operation is requested.
local stage4Baseline = runConversionLoader({
	targetScript = existingConversionScript,
	player = LocalPlayer,
	prepareHierarchy = false,
	execute = false,
})

local snapshot = stage4Baseline.hierarchySnapshot

print("=== STAGE 4 BASELINE ===")
print("Acquisition:", stage4Baseline.acquisition.status)
print("Source length:", stage4Baseline.acquisition.length)
print("Fingerprint:", stage4Baseline.acquisition.fingerprint)
print("Compilation:", stage4Baseline.compilation.status)
print("Execution:", stage4Baseline.execution.status)
print("Preparation:", stage4Baseline.hierarchyPreparation.status)

print("Carrier disabled:", snapshot.disabledState)
print("Parent:", snapshot.parentFullName)
print("Grandparent:", snapshot.grandParentFullName)
print("FakeMouse exists:", snapshot.hasFakeMouseLocalScript)
print("FakeMouse state:", snapshot.fakeMouseEnabledState)
print("Character children:", snapshot.characterChildCount)
print("Structure valid:", snapshot.structureValid)
print("Execution ready:", snapshot.executionReady)

print("Bridge verification:", stage4Baseline.bridgeVerification.status)
print("=== STAGE 4 BASELINE COMPLETE ===")
