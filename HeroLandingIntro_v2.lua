-- HeroLandingIntro_v2.lua
-- LocalScript -> StarterPlayerScripts (fully local, no server script, no remotes).
-- Sky dive -> face-on camera -> big landing explosion -> zoom out reveal -> loading screen -> hands off to ON_FINISH().
-- Fill in your own uploaded sound ids below. This never downloads or runs code from
-- anywhere outside this game -- only local Lua you write yourself in ON_FINISH().

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- ===== CONFIG =====
local DROP_HEIGHT    = 260
local BACK_OFFSET    = 26
local FALL_TIME      = 2.3
local TILT_RELEASE   = 0.82
local FACE_CAM_DIST  = 9      -- how far in front of his face the camera sits during the dive
local FACE_CAM_UP    = 1.5
local CAM_SMOOTH     = 0.18   -- 0..1, higher = camera catches up faster (not rigidly glued)

local SHAKE_TIME, SHAKE_MAG = 0.6, 2.4
local LOADING_TIME  = 2.4     -- seconds the loading bar takes (swap for real asset-preload logic if you want)

-- <-- put your own uploaded audio ids here, these placeholders are silent
local MUSIC_ID     = "rbxassetid://0"
local WIND_ID      = "rbxassetid://0"
local BOOM_ID      = "rbxassetid://0"
local WHOOSH_ID    = "rbxassetid://0"
local MUSIC_VOLUME = 0.55

-- Called once the loading screen fades out. Put YOUR reveal logic here --
local function ON_FINISH()
	if _G.RevealEmoteWheel then _G.RevealEmoteWheel() end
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

-- ===== GUI: screen flash + loading screen =====
local playerGui = player:WaitForChild("PlayerGui")
local old = playerGui:FindFirstChild("HeroIntroFX")
if old then old:Destroy() end
local gui = new("ScreenGui", { Name = "HeroIntroFX", IgnoreGuiInset = true, DisplayOrder = 40, ResetOnSpawn = false }, playerGui)

local flash = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, ZIndex = 10 }, gui)

local loadScreen = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(8, 9, 14), BackgroundTransparency = 1, Visible = false, ZIndex = 20 }, gui)
local loadTitle = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.44), Size = UDim2.fromScale(0.8, 0.1), BackgroundTransparency = 1, Text = "Loading world", Font = Enum.Font.GothamBold, TextColor3 = Color3.new(1, 1, 1), TextScaled = true }, loadScreen)
new("UITextSizeConstraint", { MaxTextSize = 32 }, loadTitle)
local barBg = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromScale(0.5, 0.025), BackgroundColor3 = Color3.fromRGB(40, 44, 64) }, loadScreen)
new("UICorner", { CornerRadius = UDim.new(1, 0) }, barBg)
local barFill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(120, 170, 255) }, barBg)
new("UICorner", { CornerRadius = UDim.new(1, 0) }, barFill)

local colorFx = Lighting:FindFirstChild("HeroIntroColor") or Instance.new("ColorCorrectionEffect")
colorFx.Name, colorFx.Parent = "HeroIntroColor", Lighting
colorFx.Saturation, colorFx.Contrast, colorFx.Brightness = 0, 0, 0

local blurFx = Lighting:FindFirstChild("HeroIntroBlur") or Instance.new("BlurEffect")
blurFx.Name, blurFx.Size, blurFx.Parent = "HeroIntroBlur", 0, Lighting

-- ===== EXPLOSION VFX (purely visual -- no Explosion instance, nothing damages/destroys) =====
local function bigExplosion(position)
	-- shockwave rings
	for i = 1, 3 do
		local ring = new("Part", {
			Anchored = true, CanCollide = false, CanQuery = false, Material = Enum.Material.Neon,
			Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1, 1), Color = Color3.fromRGB(255, 170, 90),
			Transparency = 0.1, CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		}, workspace)
		local size = 34 + i * 20
		tw(ring, 0.5 + i * 0.12, { Size = Vector3.new(0.2, size, size), Transparency = 1 }, Enum.EasingStyle.Quint)
		Debris:AddItem(ring, 1.2)
	end

	-- fire + smoke burst
	local fxPart = new("Part", { Anchored = true, CanCollide = false, Transparency = 1, Size = Vector3.one, CFrame = CFrame.new(position) }, workspace)
	local fire = new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/fire_main.dds", Rate = 0, Lifetime = NumberRange.new(0.3, 0.6),
		Speed = NumberRange.new(20, 40), SpreadAngle = Vector2.new(180, 180),
		Color = ColorSequence.new(Color3.fromRGB(255, 180, 80), Color3.fromRGB(255, 90, 40)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 0) }),
	}, fxPart)
	fire:Emit(50)

	local smoke = new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds", Rate = 24, Lifetime = NumberRange.new(1.6, 2.4),
		Speed = NumberRange.new(2, 6), SpreadAngle = Vector2.new(40, 40),
		Color = ColorSequence.new(Color3.fromRGB(90, 90, 100)),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 9) }),
	}, fxPart)
	task.delay(1.4, function() smoke.Enabled = false end)
	Debris:AddItem(fxPart, 4)

	-- flying debris chunks
	for i = 1, 8 do
		local chunk = new("Part", {
			Anchored = false, CanCollide = false, Material = Enum.Material.Slate, Color = Color3.fromRGB(70, 70, 76),
			Size = Vector3.new(math.random(1, 2), math.random(1, 2), math.random(1, 2)), CFrame = CFrame.new(position),
		}, workspace)
		local dir = Vector3.new(math.random(-10, 10), math.random(8, 16), math.random(-10, 10))
		chunk.AssemblyLinearVelocity = dir
		chunk.AssemblyAngularVelocity = Vector3.new(math.random(-6, 6), math.random(-6, 6), math.random(-6, 6))
		Debris:AddItem(chunk, 2.5)
	end

	local light = new("PointLight", { Brightness = 0, Range = 60, Color = Color3.fromRGB(255, 190, 120) }, fxPart)
	tw(light, 0.06, { Brightness = 14 })
	task.delay(0.06, function() tw(light, 0.45, { Brightness = 0 }) end)
end

-- ===== MAIN SEQUENCE =====
local function playIntro()
	local character = player.Character or player.CharacterAdded:Wait()
	local hrp = character:WaitForChild("HumanoidRootPart")
	local humanoid = character:WaitForChild("Humanoid")

	loadScreen.Visible, loadScreen.BackgroundTransparency = false, 1
	barFill.Size = UDim2.fromScale(0, 1)

	humanoid.AutoRotate = false
	humanoid.WalkSpeed, humanoid.JumpPower = 0, 0
	humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	hrp.Anchored = true

	local landCFrame = hrp.CFrame
	local landPos = landCFrame.Position
	local startPos = landPos + Vector3.new(0, DROP_HEIGHT, 0) - landCFrame.LookVector * BACK_OFFSET

	local music = new("Sound", { SoundId = MUSIC_ID, Volume = 0, Looped = false, Parent = hrp })
	local wind = new("Sound", { SoundId = WIND_ID, Volume = 0, Looped = true, Parent = hrp })
	music:Play(); wind:Play()
	tw(music, 0.6, { Volume = MUSIC_VOLUME })
	tw(wind, 0.6, { Volume = 0.5 })

	-- smoke trail while falling
	local trailPart = new("Part", { Anchored = false, CanCollide = false, Transparency = 1, Size = Vector3.one, CFrame = hrp.CFrame }, workspace)
	local weld = new("WeldConstraint", { Part0 = trailPart, Part1 = hrp }, trailPart)
	local trailSmoke = new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds", Rate = 40, Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(1, 3), SpreadAngle = Vector2.new(20, 20),
		Color = ColorSequence.new(Color3.fromRGB(200, 210, 230)),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) }),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 4) }),
	}, trailPart)

	-- arm thrown forward, fist first (R15 only -- sign/axis may need a small tweak in Studio per rig)
	local shoulder = getMotor(character, "RightUpperArm", "RightShoulder")
	local shoulderDefault = shoulder and shoulder.C0
	if shoulder then
		tw(shoulder, 0.35, { C0 = shoulderDefault * CFrame.Angles(math.rad(140), 0, math.rad(15)) }, Enum.EasingStyle.Back)
	end

	camera.CameraType = Enum.CameraType.Scriptable
	tw(colorFx, 0.4, { Contrast = 0.15, Saturation = 0.1 })

	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - t0) / FALL_TIME, 0, 1)
		local fallT = easeInQuad(t)
		local pos = startPos:Lerp(landPos, fallT)

		local tiltT = 1 - math.clamp(t / TILT_RELEASE, 0, 1) -- 1 = diving face-down, 0 = upright
		local pitch = math.rad(-72) * easeOutQuad(tiltT)
		local bodyCF = CFrame.new(pos) * (landCFrame - landCFrame.Position) * CFrame.Angles(pitch, 0, 0)
		hrp.CFrame = bodyCF

		blurFx.Size = 14 * (1 - t) + 2
		wind.PlaybackSpeed = 0.9 + 0.4 * fallT

		-- camera sits in front of his face (along the tilted look vector) and looks back at him
		local faceDir = bodyCF.LookVector
		local camTarget = pos + faceDir * FACE_CAM_DIST + Vector3.new(0, FACE_CAM_UP, 0)
		local targetCF = CFrame.new(camTarget, pos + Vector3.new(0, 1, 0))
		camera.CFrame = camera.CFrame:Lerp(targetCF, CAM_SMOOTH)

		if t >= 1 then conn:Disconnect() end
	end)
	task.wait(FALL_TIME)

	trailSmoke.Enabled = false
	Debris:AddItem(trailPart, 1.5)
	if shoulder then tw(shoulder, 0.2, { C0 = shoulderDefault }) end
	hrp.CFrame = landCFrame
	wind:Stop()

	-- impact: punch the camera in close, then explode
	tw(camera, 0.08, { CFrame = CFrame.new(landPos + Vector3.new(0, 3, 6), landPos) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.wait(0.08)
	bigExplosion(landPos)
	new("Sound", { SoundId = BOOM_ID, Volume = 1, Parent = hrp }):Play()
	tw(flash, 0.04, { BackgroundTransparency = 0.1 })
	task.delay(0.04, function() tw(flash, 0.4, { BackgroundTransparency = 1 }) end)
	tw(colorFx, 0.6, { Contrast = 0, Saturation = 0 })

	local shakeStart = os.clock()
	local shakeAnchor = CFrame.new(landPos + Vector3.new(0, 3, 6), landPos)
	local shakeConn
	shakeConn = RunService.RenderStepped:Connect(function()
		local a = math.clamp((os.clock() - shakeStart) / SHAKE_TIME, 0, 1)
		local falloff = (1 - a) ^ 2
		local off = Vector3.new((math.random() - 0.5) * SHAKE_MAG * falloff, (math.random() - 0.5) * SHAKE_MAG * falloff, 0)
		camera.CFrame = shakeAnchor * CFrame.new(off)
		if a >= 1 then shakeConn:Disconnect() end
	end)
	task.wait(SHAKE_TIME)

	new("Sound", { SoundId = WHOOSH_ID, Volume = 0.8, Parent = hrp }):Play()
	tw(camera, 1.6, { CFrame = CFrame.new(landPos + Vector3.new(0, 9, 24), landPos + Vector3.new(0, 3, 0)) }, Enum.EasingStyle.Quint)
	task.wait(1.6)

	-- loading screen
	tw(loadScreen, 0.35, { BackgroundTransparency = 0.05 })
	task.wait(0.4)
	tw(barFill, LOADING_TIME, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Linear)
	task.wait(LOADING_TIME + 0.2)
	tw(loadScreen, 0.4, { BackgroundTransparency = 1 })
	task.wait(0.4)
	loadScreen.Visible = false

	-- smoothly back to the character
	tw(camera, 0.6, { CFrame = CFrame.new(landPos + Vector3.new(0, 5, 10), landPos) })
	task.wait(0.6)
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

if player.Character then playIntro() end
player.CharacterAdded:Connect(function() task.wait(0.1) playIntro() end)

local dock = new("TextButton", {
	Size = UDim2.fromOffset(150, 40), Position = UDim2.new(0.5, -75, 1, -70),
	BackgroundColor3 = Color3.fromRGB(24, 28, 44), BackgroundTransparency = 0.2,
	Text = "🔄 Replay intro", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamMedium, TextSize = 15,
	AutoButtonColor = false,
}, gui)
new("UICorner", { CornerRadius = UDim.new(1, 0) }, dock)
dock.Activated:Connect(playIntro)
