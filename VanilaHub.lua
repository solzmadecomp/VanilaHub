local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local cloneref = cloneref or function(v) return v end
local player = Players.LocalPlayer
local Char = player.Character or player.CharacterAdded:Wait()
local Hum = cloneref(Char:WaitForChild("Humanoid"))
local Hrp = cloneref(Char:WaitForChild("HumanoidRootPart"))

-- Load Rayfield
local Rayfield = loadstring(game:HttpGet('https://sirius.menu/rayfield'))()

local Window = Rayfield:CreateWindow({
    Name = "Vanila Hub",
    LoadingTitle = "Vanila Hub",
    LoadingSubtitle = "by xio",
    ConfigurationSaving = {
        Enabled = true,
        FolderName = "VanilaHub",
        FileName = "Config"
    },
    KeySystem = false,
})

-- Tabs
local MainTab    = Window:CreateTab("Main",    "house")
local PlayerTab  = Window:CreateTab("Player",  "user")
local MiscTab    = Window:CreateTab("Misc",    "settings")

-- ─── State Variables ─────────────────────────────────────────────────────────
local function IsPark()
    return workspace:WaitForChild("Game"):FindFirstChild("Courts") ~= nil
end
local isPark = IsPark()

local autoShootEnabled      = false
local autoGuardEnabled      = false
local autoGuardToggleEnabled= false
local holdingG              = false
local speedBoostEnabled     = false
local postAimbotEnabled     = false
local teleportEnabled       = false
local followEnabled         = false
local magnetEnabled         = false
local stealReachEnabled     = false
local animationSpoofEnabled = false

local desiredSpeed          = 30
local predictionTime        = 0.3
local guardDistance         = 10
local shootPower            = 0.8
local postActivationDistance= 10
local offsetDistance        = 3
local followOffset          = -10
local MagsDist              = 30
local stealReachMultiplier  = 1.5

local visibleConn           = nil
local autoGuardConnection   = nil
local speedBoostConnection  = nil
local postAimbotConnection  = nil
local followConnection      = nil
local magnetConnection      = nil
local lastPositions         = {}

local postHoldActive        = false
local lastPostUpdate        = 0
local POST_UPDATE_INTERVAL  = 0.033

local originalRightArmSize, originalLeftArmSize

local visualGui       = player.PlayerGui:WaitForChild("Visual")
local shootingElement = visualGui:WaitForChild("Shooting")
local Shoot           = ReplicatedStorage.Packages.Knit.Services.ControlService.RE.Shoot

-- ─── Helper Functions ─────────────────────────────────────────────────────────
local function getPlayerFromModel(model)
    for _, plr in pairs(Players:GetPlayers()) do
        if plr.Character == model then return plr end
    end
    return nil
end

local function isOnDifferentTeam(otherModel)
    local otherPlayer = getPlayerFromModel(otherModel)
    if not otherPlayer then return false end
    if not player.Team or not otherPlayer.Team then
        return otherPlayer ~= player
    end
    return player.Team ~= otherPlayer.Team
end

local function findPlayerWithBall()
    if isPark then
        local closestPlayer, closestDistance = nil, math.huge
        for _, model in pairs(workspace:GetChildren()) do
            if model:IsA("Model") and model:FindFirstChild("HumanoidRootPart") and model ~= player.Character then
                local tool = model:FindFirstChild("Basketball")
                if tool and tool:IsA("Tool") then
                    local dist = (model.HumanoidRootPart.Position - player.Character.HumanoidRootPart.Position).Magnitude
                    if dist < closestDistance then
                        closestDistance = dist
                        closestPlayer   = model
                    end
                end
            end
        end
        if closestPlayer then return closestPlayer, closestPlayer:FindFirstChild("HumanoidRootPart") end
        return nil, nil
    end

    local looseBall = workspace:FindFirstChild("Basketball")
    if looseBall and looseBall:IsA("BasePart") then
        local closestPlayer, closestDistance = nil, math.huge
        for _, model in pairs(workspace:GetChildren()) do
            if model:IsA("Model") and model:FindFirstChild("HumanoidRootPart") and model ~= player.Character then
                if isOnDifferentTeam(model) then
                    local dist = (looseBall.Position - model.HumanoidRootPart.Position).Magnitude
                    if dist < closestDistance and dist < 15 then
                        closestDistance = dist
                        closestPlayer   = model
                    end
                end
            end
        end
        if closestPlayer then return closestPlayer, closestPlayer:FindFirstChild("HumanoidRootPart") end
    end

    for _, model in pairs(workspace:GetChildren()) do
        if model:IsA("Model") and model:FindFirstChild("HumanoidRootPart") and model ~= player.Character then
            if isOnDifferentTeam(model) and model:FindFirstChild("Basketball") then
                return model, model:FindFirstChild("HumanoidRootPart")
            end
        end
    end
    return nil, nil
end

local function playerHasBall()
    local char = player.Character
    if not char then return false end
    local tool = char:FindFirstChild("Basketball")
    return tool and tool:IsA("Tool")
end

local function detectBallHand()
    local char = player.Character
    if not char then return "right" end
    local tool = char:FindFirstChild("Basketball")
    if tool and tool:IsA("Tool") then
        local handle = tool:FindFirstChild("Handle")
        if handle then
            local charRoot = char:FindFirstChild("HumanoidRootPart")
            if charRoot then
                local relativePos = charRoot.CFrame:ToObjectSpace(handle.CFrame)
                return relativePos.X > 0 and "right" or "left"
            end
        end
    end
    return "right"
end

local function getClosestOpponent()
    local char = player.Character
    if not char then return nil end
    local myRoot = char:FindFirstChild("HumanoidRootPart")
    if not myRoot then return nil end
    local closest, minDist = nil, postActivationDistance
    for _, plr in pairs(Players:GetPlayers()) do
        if plr ~= player and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") then
            if isOnDifferentTeam(plr.Character) then
                local dist = (plr.Character.HumanoidRootPart.Position - myRoot.Position).Magnitude
                if dist < minDist then
                    closest = plr.Character.HumanoidRootPart
                    minDist = dist
                end
            end
        end
    end
    return closest
end

local function updateHitboxSizes()
    local char = player.Character
    if not char then return end
    local rightArm = char:FindFirstChild("Right Arm") or char:FindFirstChild("RightHand") or char:FindFirstChild("RightLowerArm")
    local leftArm  = char:FindFirstChild("Left Arm")  or char:FindFirstChild("LeftHand")  or char:FindFirstChild("LeftLowerArm")

    if stealReachEnabled then
        if rightArm then
            if not originalRightArmSize then originalRightArmSize = rightArm.Size end
            rightArm.Size        = originalRightArmSize * stealReachMultiplier
            rightArm.Transparency= 1
            rightArm.CanCollide  = false
            rightArm.Massless    = true
        end
        if leftArm then
            if not originalLeftArmSize then originalLeftArmSize = leftArm.Size end
            leftArm.Size        = originalLeftArmSize * stealReachMultiplier
            leftArm.Transparency= 1
            leftArm.CanCollide  = false
            leftArm.Massless    = true
        end
    else
        if rightArm and originalRightArmSize then
            rightArm.Size        = originalRightArmSize
            rightArm.Transparency= 0
            rightArm.CanCollide  = false
            rightArm.Massless    = false
            originalRightArmSize = nil
        end
        if leftArm and originalLeftArmSize then
            leftArm.Size        = originalLeftArmSize
            leftArm.Transparency= 0
            leftArm.CanCollide  = false
            leftArm.Massless    = false
            originalLeftArmSize = nil
        end
    end
end

-- ─── Auto Shoot ───────────────────────────────────────────────────────────────
local ShootSection = MainTab:CreateSection("Auto Shooting")

MainTab:CreateToggle({
    Name    = "Auto Time",
    CurrentValue = false,
    Flag    = "AutoShoot",
    Callback = function(value)
        autoShootEnabled = value
        if value then
            if not visibleConn then
                visibleConn = shootingElement:GetPropertyChangedSignal("Visible"):Connect(function()
                    if autoShootEnabled and shootingElement.Visible then
                        task.wait(0.25)
                        Shoot:FireServer(shootPower)
                    end
                end)
            end
        else
            if visibleConn then visibleConn:Disconnect(); visibleConn = nil end
        end
    end
})

MainTab:CreateSlider({
    Name    = "Shot Timing",
    Range   = {50, 100},
    Increment = 1,
    Suffix  = "%",
    CurrentValue = 80,
    Flag    = "ShootTiming",
    Callback = function(value)
        shootPower = value / 100
    end
})

-- ─── Auto Guard ───────────────────────────────────────────────────────────────
local GuardSection = MainTab:CreateSection("Auto Guard")

local function autoGuard()
    if not autoGuardEnabled then return end
    if Players.LocalPlayer:FindFirstChild("Basketball") then return end
    local character = player.Character
    if not character then return end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local rootPart = character:FindFirstChild("HumanoidRootPart")
    if not humanoid or not rootPart then return end

    local ballCarrier, ballCarrierRoot = findPlayerWithBall()
    if ballCarrier and ballCarrierRoot then
        local currentPos = ballCarrierRoot.Position
        local velocity   = Vector3.new(0, 0, 0)
        if lastPositions[ballCarrier] then
            velocity = (currentPos - lastPositions[ballCarrier]) / task.wait()
        end
        lastPositions[ballCarrier] = currentPos

        local predictedPos      = currentPos + (velocity * predictionTime * 60)
        local directionToOpponent = (predictedPos - rootPart.Position).Unit
        local defensivePosition = Vector3.new(
            (predictedPos - directionToOpponent * 5).X,
            rootPart.Position.Y,
            (predictedPos - directionToOpponent * 5).Z
        )
        local distance = (rootPart.Position - ballCarrierRoot.Position).Magnitude

        if distance <= guardDistance then
            humanoid:MoveTo(defensivePosition)
            local VIM = game:GetService("VirtualInputManager")
            if distance <= 10 then
                VIM:SendKeyEvent(true, Enum.KeyCode.F, false, game)
            else
                VIM:SendKeyEvent(false, Enum.KeyCode.F, false, game)
            end
        else
            game:GetService("VirtualInputManager"):SendKeyEvent(false, Enum.KeyCode.F, false, game)
        end
    else
        game:GetService("VirtualInputManager"):SendKeyEvent(false, Enum.KeyCode.F, false, game)
    end
end

MainTab:CreateToggle({
    Name    = "Auto Guard (Hold G)",
    CurrentValue = false,
    Flag    = "AutoGuard",
    Callback = function(value)
        autoGuardToggleEnabled = value
        if not value then
            autoGuardEnabled = false
            if autoGuardConnection then autoGuardConnection:Disconnect(); autoGuardConnection = nil end
            lastPositions = {}
            game:GetService("VirtualInputManager"):SendKeyEvent(false, Enum.KeyCode.F, false, game)
        end
    end
})

MainTab:CreateSlider({
    Name    = "Guard Distance",
    Range   = {5, 20},
    Increment = 1,
    CurrentValue = 10,
    Flag    = "GuardDistance",
    Callback = function(value) guardDistance = value end
})

MainTab:CreateSlider({
    Name    = "Prediction Time",
    Range   = {1, 8},
    Increment = 1,
    Suffix  = "x0.1s",
    CurrentValue = 3,
    Flag    = "PredictionTime",
    Callback = function(value) predictionTime = value / 10 end
})

-- ─── Auto Rebound & Steal ─────────────────────────────────────────────────────
local ReboundSection = MainTab:CreateSection("Auto Rebound & Steal")

RunService.RenderStepped:Connect(function()
    if not teleportEnabled then return end
    local char = player.Character
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local closestBall, closestDist = nil, math.huge
    local maxDistance = isPark and 100 or math.huge
    for _, child in ipairs(workspace:GetChildren()) do
        if child.Name == "Basketball" then
            local part = child:IsA("BasePart") and child or child:FindFirstChildWhichIsA("BasePart")
            if part then
                local dist = (part.Position - hrp.Position).Magnitude
                if dist < closestDist and dist <= maxDistance then
                    closestDist = dist
                    closestBall = part
                end
            end
        end
    end
    if closestBall then
        hrp.CFrame = CFrame.new(closestBall.Position + closestBall.CFrame.LookVector * offsetDistance)
    end
end)

MainTab:CreateToggle({
    Name    = "Auto Rebound & Steal",
    CurrentValue = false,
    Flag    = "ReboundAutoSteal",
    Callback = function(value) teleportEnabled = value end
})

MainTab:CreateSlider({
    Name    = "Rebound Offset Distance",
    Range   = {0, 6},
    Increment = 1,
    CurrentValue = 0,
    Flag    = "ReboundOffset",
    Callback = function(value) offsetDistance = value end
})

-- ─── Follow Ball Carrier ──────────────────────────────────────────────────────
local FollowSection = MainTab:CreateSection("Follow Ball Carrier")

MainTab:CreateToggle({
    Name    = "Follow Ball Carrier",
    CurrentValue = false,
    Flag    = "FollowBallCarrier",
    Callback = function(value)
        followEnabled = value
        if value then
            if followConnection then followConnection:Disconnect() end
            followConnection = RunService.Heartbeat:Connect(function()
                if not followEnabled then return end
                local char = player.Character
                if not char then return end
                local hrp = char:FindFirstChild("HumanoidRootPart")
                if not hrp then return end
                local ballCarrier, ballCarrierRoot = findPlayerWithBall()
                if ballCarrier and ballCarrierRoot then
                    local dist = (hrp.Position - ballCarrierRoot.Position).Magnitude
                    if dist <= (isPark and 100 or math.huge) then
                        hrp.CFrame = ballCarrierRoot.CFrame * CFrame.new(0, 0, followOffset)
                    end
                end
            end)
        else
            if followConnection then followConnection:Disconnect(); followConnection = nil end
        end
    end
})

MainTab:CreateSlider({
    Name    = "Follow Offset",
    Range   = {-10, 10},
    Increment = 1,
    CurrentValue = -10,
    Flag    = "FollowOffset",
    Callback = function(value) followOffset = value end
})

-- ─── Reach ────────────────────────────────────────────────────────────────────
local ReachSection = MainTab:CreateSection("Steal Reach")

RunService.RenderStepped:Connect(function()
    if stealReachEnabled then updateHitboxSizes() end
end)

MainTab:CreateToggle({
    Name    = "Steal Reach",
    CurrentValue = false,
    Flag    = "StealReach",
    Callback = function(value)
        stealReachEnabled = value
        updateHitboxSizes()
    end
})

MainTab:CreateSlider({
    Name    = "Reach Multiplier",
    Range   = {10, 200},
    Increment = 1,
    Suffix  = "x0.1",
    CurrentValue = 15,
    Flag    = "StealReachMult",
    Callback = function(value)
        stealReachMultiplier = value / 10
        if stealReachEnabled then updateHitboxSizes() end
    end
})

-- ─── Ball Magnet ──────────────────────────────────────────────────────────────
local MagnetSection = MainTab:CreateSection("Ball Magnet")

magnetConnection = RunService.Heartbeat:Connect(function()
    if not magnetEnabled then return end
    local char = player.Character
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    for _, v in ipairs(workspace:GetDescendants()) do
        if v:IsA("BasePart") and v.Name == "Basketball" then
            local dist = (hrp.Position - v.Position).Magnitude
            if dist <= MagsDist then
                local touch = v:FindFirstChildOfClass("TouchTransmitter")
                if not touch then
                    for _, d in ipairs(v:GetDescendants()) do
                        if d:IsA("TouchTransmitter") then touch = d; break end
                    end
                end
                if touch then
                    firetouchinterest(hrp, v, 0)
                    firetouchinterest(hrp, v, 1)
                end
            end
        end
    end
end)

MainTab:CreateToggle({
    Name    = "Ball Magnet",
    CurrentValue = false,
    Flag    = "BallMagnet",
    Callback = function(value) magnetEnabled = value end
})

MainTab:CreateSlider({
    Name    = "Magnet Distance",
    Range   = {10, 85},
    Increment = 1,
    CurrentValue = 30,
    Flag    = "MagnetDist",
    Callback = function(value) MagsDist = value end
})

-- ─── Post Aimbot ──────────────────────────────────────────────────────────────
local PostSection = MainTab:CreateSection("Post Aimbot")

local function executePostAimbot()
    local currentTime = tick()
    if currentTime - lastPostUpdate < POST_UPDATE_INTERVAL then return end
    lastPostUpdate = currentTime
    if not postHoldActive then return end
    local char = player.Character
    if not char then return end
    local myRoot = char:FindFirstChild("HumanoidRootPart")
    if not myRoot then return end
    local target = getClosestOpponent()
    if target then
        local dir = (target.Position - myRoot.Position).Unit
        local face = CFrame.new(myRoot.Position, myRoot.Position + dir)
        if playerHasBall() then
            local hand = detectBallHand()
            myRoot.CFrame = face * CFrame.Angles(0, math.rad(hand == "left" and 90 or -90), 0)
        else
            myRoot.CFrame = face
        end
    end
end

MainTab:CreateToggle({
    Name    = "Post Aimbot",
    CurrentValue = false,
    Flag    = "PostAimbot",
    Callback = function(value)
        postAimbotEnabled = value
        if not value then
            postHoldActive = false
            if postAimbotConnection then postAimbotConnection:Disconnect(); postAimbotConnection = nil end
        end
    end
})

MainTab:CreateKeybind({
    Name    = "Post Aimbot Key (Hold)",
    CurrentKeybind = "P",
    HoldToInteract = true,
    Flag    = "PostAimbotKey",
    Callback = function(active)
        if not postAimbotEnabled then return end
        postHoldActive = active
        if active and not postAimbotConnection then
            postAimbotConnection = RunService.Heartbeat:Connect(executePostAimbot)
        elseif not active and postAimbotConnection then
