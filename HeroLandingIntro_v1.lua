-- HeroLandingIntro_v1.lua
-- LocalScript -> StarterPlayerScripts (fully local, no server script, no remotes).
-- Plays once per spawn: character drops from the sky into a hero landing pose,
-- camera tracks the fall and shakes on impact, with trail/shockwave VFX and music.
-- When it finishes it calls ON_FINISH() -- put YOUR OWN local reveal code there
-- (open a GUI, require a ModuleScript you already have, etc). This never downloads
-- or executes code from anywhere outside this game -- only local Lua you write yourself.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- ===== CONFIG =====
local DROP_HEIGHT   = 260          -- studs above the landing spot the dive starts from
local BACK_OFFSET   = 26           -- studs behind the landing spot the dive starts from
local FALL_TIME      = 2.3         -- seconds, sky -> ground
local TILT_RELEASE   = 0.82        -- fraction of FALL_TIME where the body snaps upright
local SHAKE_TIME     = 0.45
local SHAKE_MAG      = 1.1
local MUSIC_ID       = "rbxassetid://0"   -- <-- put your own uploaded track id here
local MUSIC_VOLUME   = 0.55

-- Called once the whole sequence is done. Put YOUR reveal logic here --
-- e.g. require a ModuleScript already in the game, or tween your GUI in.
local function ON_FINISH()
	-- local MainUI = require(script.Parent:WaitForChild("MainUIModule"))
	-- MainUI.Show()
end

-- ===== HELPERS =====
local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = parent
	return o
end

local function tw(obj, t, props, style, dir)
	local tween = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tween:Play()
	return tween
end

local function easeOutQuad(a) return 1 - (1 - a) * (1 - a) end
local function easeInQuad(a) return a * a end

local function getMotor(character, partName, motorName)
	local part = character:FindFirstChild(partName)
	local motor = part and part:FindFirstChild(motorName)
	return (motor and motor:IsA("Motor6D")) and motor or nil
end

-- ===== SCREEN FLASH + VIGNETTE =====
local gui = player:FindFirstChild("PlayerGui") and player.PlayerGui:FindFirstChild("HeroIntroFX")
if gui then gui:Destroy() end
gui = new("ScreenGui", { Name = "HeroIntroFX", IgnoreGuiInset = true, DisplayOrder = 40, ResetOnSpawn = false }, player.PlayerGui)
local flash = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, ZIndex = 10 }, gui)

local colorFx = Lighting:FindFirstChild("HeroIntroColor") or Instance.new("ColorCorrectionEffect")
colorFx.Name, colorFx.Parent = "HeroIntroColor", Lighting
colorFx.Saturation, colorFx.Contrast, colorFx.Brightness = 0, 0, 0

local blurFx = Lighting:FindFirstChild("HeroIntroBlur") or Instance.new("BlurEffect")
blurFx.Name, blurFx.Size, blurFx.Parent = "HeroIntroBlur", 0, Lighting

-- ===== SHOCKWAVE / SPARK VFX =====
local function impactVFX(position, normal)
	local cf = CFrame.new(position, position + normal)
	for i = 1, 2 do
		local ring = new("Part", {
			Anchored = true, CanCollide = false, CanQuery = false, Material = Enum.Material.Neon,
			Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1, 1), Color = Color3.fromRGB(140, 190, 255),
			Transparency = 0.2, CFrame = cf * CFrame.Angles(0, 0, math.rad(90)),
		}, workspace)
		local goalSize = Vector3.new(0.2, 26 + i * 10, 26 + i * 10)
		tw(ring, 0.5 + i * 0.1, { Size = goalSize, Transparency = 1 }, Enum.EasingStyle.Quint)
		game:GetService("Debris"):AddItem(ring, 1)
	end

	local sparks = new("Part", { Anchored = true, CanCollide = false, Transparency = 1, Size = Vector3.one, CFrame = cf }, workspace)
	local emitter = new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds", Rate = 0, Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(14, 26), SpreadAngle = Vector2.new(60, 60), Color = ColorSequence.new(Color3.fromRGB(150, 200, 255)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) }),
	}, sparks)
	emitter:Emit(40)
	game:GetService("Debris"):AddItem(sparks, 2)

	local light = new("PointLight", { Brightness = 0, Range = 40, Color = Color3.fromRGB(170, 210, 255), Parent = sparks })
	tw(light, 0.08, { Brightness = 9 })
	task.delay(0.08, function() tw(light, 0.35, { Brightness = 0 }) end)
end

-- ===== MAIN SEQUENCE =====
local function playIntro()
	local character = player.Character or player.CharacterAdded:Wait()
	local hrp = character:WaitForChild("HumanoidRootPart")
	local humanoid = character:WaitForChild("Humanoid")

	-- freeze normal control while we drive the character ourselves
	humanoid.AutoRotate = false
	humanoid.WalkSpeed, humanoid.JumpPower = 0, 0
	humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	hrp.Anchored = true

	local landCFrame = hrp.CFrame
	local landPos, lookVector = landCFrame.Position, landCFrame.LookVector
	local startPos = landPos + Vector3.new(0, DROP_HEIGHT, 0) - lookVector * BACK_OFFSET

	-- music
	local music = new("Sound", { SoundId = MUSIC_ID, Volume = 0, Looped = false, Parent = hrp })
	music:Play()
	tw(music, 0.6, { Volume = MUSIC_VOLUME })

	-- arm raised into a "flying" pose, best-effort (skipped quietly on non-R15 rigs)
	local shoulder = getMotor(character, "RightUpperArm", "RightShoulder")
	local shoulderDefault = shoulder and shoulder.C0
	if shoulder then
		tw(shoulder, 0.35, { C0 = shoulderDefault * CFrame.Angles(math.rad(-140), 0, math.rad(-15)) }, Enum.EasingStyle.Back)
	end

	camera.CameraType = Enum.CameraType.Scriptable
	tw(colorFx, 0.4, { Contrast = 0.15, Saturation = 0.1 })

	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - t0) / FALL_TIME, 0, 1)
		local fallT = easeInQuad(t) -- accelerating dive
		local pos = startPos:Lerp(landPos, fallT)

		local tiltT = 1 - math.clamp(t / TILT_RELEASE, 0, 1) -- 1 = diving, 0 = upright
		local pitch = math.rad(-72) * easeOutQuad(tiltT)
		hrp.CFrame = CFrame.new(pos) * (landCFrame - landCFrame.Position) * CFrame.Angles(pitch, 0, 0)

		blurFx.Size = 14 * (1 - t) + 2

		-- camera: orbit slightly behind/below the falling hero, pulling in as it nears the ground
		local camDist = 22 - 10 * t
		local camHeight = 10 - 4 * t
		local behind = hrp.CFrame.LookVector
		local camPos = pos - behind * camDist + Vector3.new(0, camHeight, 0)
		camera.CFrame = CFrame.new(camPos, pos)

		if t >= 1 then conn:Disconnect() end
	end)
	task.wait(FALL_TIME)

	-- restore the arm
	if shoulder then tw(shoulder, 0.2, { C0 = shoulderDefault }) end
	hrp.CFrame = landCFrame

	-- impact
	impactVFX(landPos, Vector3.new(0, 1, 0))
	tw(flash, 0.04, { BackgroundTransparency = 0.25 })
	task.delay(0.04, function() tw(flash, 0.3, { BackgroundTransparency = 1 }) end)
	tw(colorFx, 0.5, { Contrast = 0, Saturation = 0 })

	-- camera shake, then a low hero-shot hold
	local shakeStart = os.clock()
	local holdCF = CFrame.new(landPos - lookVector * 14 + Vector3.new(0, 4, 0), landPos + Vector3.new(0, 3, 0))
	local shakeConn
	shakeConn = RunService.RenderStepped:Connect(function()
		local a = math.clamp((os.clock() - shakeStart) / SHAKE_TIME, 0, 1)
		local falloff = (1 - a) ^ 2
		local off = Vector3.new(
			(math.random() - 0.5) * SHAKE_MAG * falloff,
			(math.random() - 0.5) * SHAKE_MAG * falloff,
			0
		)
		camera.CFrame = holdCF * CFrame.new(off)
		if a >= 1 then shakeConn:Disconnect() end
	end)
	task.wait(SHAKE_TIME + 0.5) -- hold the low hero angle a moment

	-- release camera back to the player
	tw(camera, 0.5, { CFrame = CFrame.new(landPos + Vector3.new(0, 5, 10), landPos) })
	task.wait(0.5)
	camera.CameraType = Enum.CameraType.Custom
	hrp.Anchored = false
	humanoid.WalkSpeed, humanoid.JumpPower = 16, 50
	humanoid.AutoRotate = true
	humanoid:ChangeState(Enum.HumanoidStateType.Landed)
	tw(blurFx, 0.3, { Size = 0 })
	tw(music, 1, { Volume = 0 })
	task.delay(1, function() music:Destroy() end)

	ON_FINISH()
end

-- ===== RUN ONCE PER SPAWN =====
if player.Character then playIntro() end
player.CharacterAdded:Connect(function() task.wait(0.1) playIntro() end)

-- optional: small on-screen button to replay the intro for testing/preview
local dock = new("TextButton", {
	Size = UDim2.fromOffset(150, 40), Position = UDim2.new(0.5, -75, 1, -70),
	BackgroundColor3 = Color3.fromRGB(24, 28, 44), BackgroundTransparency = 0.2,
	Text = "🔄 Replay intro", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamMedium, TextSize = 15,
	AutoButtonColor = false,
}, gui)
new("UICorner", { CornerRadius = UDim.new(1, 0) }, dock)
dock.Activated:Connect(playIntro)
