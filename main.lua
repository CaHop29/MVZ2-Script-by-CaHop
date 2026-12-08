local UIS = game:GetService("UserInputService")
local Plr = game:GetService("Players").LocalPlayer
local RS = game:GetService("RunService")
local Ws = game:GetService("Workspace")
local Gui = Plr:WaitForChild("PlayerGui")

if Gui:FindFirstChild("ZombieFarmHub") then
	Gui.ZombieFarmHub:Destroy()
end
pcall(function() RS:UnbindFromRenderStep("ZombieCamLock") end)

local isMobile = UIS.TouchEnabled and not UIS.KeyboardEnabled

local SGui = Instance.new("ScreenGui")
SGui.Name = "ZombieFarmHub"
SGui.ResetOnSpawn = false
SGui.Parent = Gui

local fWidth = isMobile and 235 or 265
local fHeight = isMobile and 310 or 425
local tBarH = 36

local MF = Instance.new("Frame", SGui)
MF.Size = UDim2.new(0, fWidth, 0, fHeight)
MF.Position = UDim2.new(0.5, -fWidth/2, 0.5, -fHeight/2)
MF.BackgroundColor3 = Color3.fromRGB(20, 22, 26)
MF.BackgroundTransparency = 0.12
MF.Active = true
MF.Draggable = true
Instance.new("UICorner", MF).CornerRadius = UDim.new(0, 14)

local Stroke = Instance.new("UIStroke", MF)
Stroke.Color = Color3.fromRGB(0, 255, 140)
Stroke.Thickness = 1.3
Stroke.Transparency = 0.4

local TBar = Instance.new("Frame", MF)
TBar.Size = UDim2.new(1, 0, 0, tBarH)
TBar.BackgroundTransparency = 1

local Title = Instance.new("TextLabel", TBar)
Title.Size = UDim2.new(0.68, 0, 1, 0)
Title.Position = UDim2.new(0, 12, 0, 0)
Title.Text = "Zombie Hub | CaHop"
Title.TextColor3 = Color3.fromRGB(255, 255, 255)
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Font = Enum.Font.SourceSansBold
Title.TextSize = 14
Title.BackgroundTransparency = 1

local CloseBtn = Instance.new("TextButton", TBar)
CloseBtn.Size = UDim2.new(0, 22, 0, 22)
CloseBtn.Position = UDim2.new(1, -28, 0, 7)
CloseBtn.Text = "X"
CloseBtn.BackgroundColor3 = Color3.fromRGB(255, 75, 75)
CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CloseBtn.Font = Enum.Font.SourceSansBold
CloseBtn.TextSize = 12
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(1, 0)

local MinBtn = Instance.new("TextButton", TBar)
MinBtn.Size = UDim2.new(0, 22, 0, 22)
MinBtn.Position = UDim2.new(1, -54, 0, 7)
MinBtn.Text = "-"
MinBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
MinBtn.BackgroundTransparency = 0.7
MinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MinBtn.Font = Enum.Font.SourceSansBold
MinBtn.TextSize = 14
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(1, 0)

local StatusLabel = Instance.new("TextLabel", MF)
StatusLabel.Size = UDim2.new(1, -20, 0, 22)
StatusLabel.Position = UDim2.new(0, 10, 0, tBarH)
StatusLabel.BackgroundColor3 = Color3.fromRGB(12, 14, 18)
StatusLabel.BackgroundTransparency = 0.3
StatusLabel.Text = "Trạng thái: Sẵn sàng"
StatusLabel.TextColor3 = Color3.fromRGB(0, 230, 255)
StatusLabel.Font = Enum.Font.SourceSansBold
StatusLabel.TextSize = 12
Instance.new("UICorner", StatusLabel).CornerRadius = UDim.new(0, 6)

local SF = Instance.new("ScrollingFrame", MF)
SF.Size = UDim2.new(1, 0, 1, -(tBarH + 26))
SF.Position = UDim2.new(0, 0, 0, tBarH + 26)
SF.BackgroundTransparency = 1
SF.BorderSizePixel = 0
SF.ScrollBarThickness = 3
SF.CanvasSize = UDim2.new(0, 0, 0, 315)

local isMin = false
MinBtn.Activated:Connect(function()
	isMin = not isMin
	SF.Visible = not isMin
	StatusLabel.Visible = not isMin
	MF.Size = isMin and UDim2.new(0, fWidth, 0, tBarH) or UDim2.new(0, fWidth, 0, fHeight)
	MinBtn.Text = isMin and "+" or "-"
end)

-- Cờ điều phối thứ tự ưu tiên:
-- Ưu tiên 1: busyHealing (Hồi máu < 50 HP) -> Tạm dừng mọi thứ còn lại
-- Ưu tiên 2: busyRestockingCrate (Nạp kho đạn) -> Tạm dừng Auto Ammo & Auto Farm
-- Ưu tiên 3: busyRefillingGuns (Nạp đạn súng) -> Tạm dừng Auto Farm
local busyHealing = false
local busyRestockingCrate = false
local busyRefillingGuns = false
local lockedAimPoint = nil

local threads = {}
local states = {
	instantPrompt = false,
	autoHeal = false,
	autoCrate = false,
	autoAmmo = false,
	autoFarm = false
}

local function stopThread(key)
	states[key] = false
	if threads[key] then
		if typeof(threads[key]) == "RBXScriptConnection" then
			threads[key]:Disconnect()
		else
			pcall(task.cancel, threads[key])
		end
		threads[key] = nil
	end
end

CloseBtn.Activated:Connect(function()
	for k, _ in pairs(states) do stopThread(k) end
	pcall(function() RS:UnbindFromRenderStep("ZombieCamLock") end)
	lockedAimPoint = nil
	busyHealing = false
	busyRestockingCrate = false
	busyRefillingGuns = false
	SGui:Destroy()
end)

local function getPromptPart(prompt)
	if not prompt then return nil end
	if prompt.Parent:IsA("BasePart") then return prompt.Parent end
	if prompt.Parent:IsA("Attachment") and prompt.Parent.Parent:IsA("BasePart") then
		return prompt.Parent.Parent
	end
	return nil
end

local function tpAndTrigger(prompt, returnCFrame)
	if not prompt or not prompt:IsA("ProximityPrompt") then return false end
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false

	local char = Plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local targetPart = getPromptPart(prompt)
	if not hrp or not targetPart then return false end

	local savedCF = returnCFrame or hrp.CFrame
	hrp.CFrame = targetPart.CFrame * CFrame.new(0, 2.5, 0)
	hrp.AssemblyLinearVelocity = Vector3.zero
	task.wait(0.14)

	if fireproximityprompt then
		fireproximityprompt(prompt)
	else
		prompt:InputHoldBegin()
		task.wait()
		prompt:InputHoldEnd()
	end
	task.wait(0.12)

	if not returnCFrame and hrp then
		hrp.CFrame = savedCF
		hrp.AssemblyLinearVelocity = Vector3.zero
	end
	return true
end

local function getAmmoBoxPercent()
	local ammoBox = Ws:FindFirstChild("AmmoBox")
	if not ammoBox then return 100 end

	local currentRefill = ammoBox:FindFirstChild("CurrentRefill")
	local refillText = currentRefill and currentRefill:FindFirstChild("RefillText")
	if refillText and refillText:IsA("TextLabel") then
		local txt = refillText.Text
		local cur, max = txt:match("(%d+%.?%d*)%s*/%s*(%d+%.?%d*)")
		if cur and max and tonumber(max) > 0 then
			return (tonumber(cur) / tonumber(max)) * 100
		end
		local pct = txt:match("(%d+%.?%d*)%s*%%")
		if pct then return tonumber(pct) end
		local rawNum = txt:match("(%d+%.?%d*)")
		if rawNum then return tonumber(rawNum) end
	end

	local att = ammoBox:FindFirstChild("PromptAttachment")
	local ammoPrompt = att and att:FindFirstChild("AmmoPrompt")
	if ammoPrompt and ammoPrompt.ActionText == "Out of Ammo" then
		return 0
	end
	return 100
end

local btnIndex = 0
local function addToggle(label, stateKey, onToggle)
	local y = 6 + btnIndex * 42
	btnIndex = btnIndex + 1

	local row = Instance.new("Frame", SF)
	row.Size = UDim2.new(1, -20, 0, 36)
	row.Position = UDim2.new(0, 10, 0, y)
	row.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	row.BackgroundTransparency = 0.88
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)

	local lbl = Instance.new("TextLabel", row)
	lbl.Size = UDim2.new(0.75, -6, 1, 0)
	lbl.Position = UDim2.new(0, 10, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = label
	lbl.TextColor3 = Color3.fromRGB(240, 240, 240)
	lbl.Font = Enum.Font.SourceSansBold
	lbl.TextSize = 13
	lbl.TextXAlignment = Enum.TextXAlignment.Left

	local btn = Instance.new("TextButton", row)
	btn.Size = UDim2.new(0.25, -4, 1, -6)
	btn.Position = UDim2.new(0.75, 0, 0, 3)
	btn.BackgroundColor3 = Color3.fromRGB(45, 45, 50)
	btn.Text = "OFF"
	btn.TextColor3 = Color3.fromRGB(255, 85, 85)
	btn.Font = Enum.Font.SourceSansBold
	btn.TextSize = 12
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

	btn.Activated:Connect(function()
		states[stateKey] = not states[stateKey]
		if states[stateKey] then
			btn.Text = "ON"
			btn.TextColor3 = Color3.fromRGB(0, 255, 130)
			onToggle(true)
		else
			btn.Text = "OFF"
			btn.TextColor3 = Color3.fromRGB(255, 85, 85)
			stopThread(stateKey)
			onToggle(false)
		end
	end)
end

local function addButton(label, callback)
	local y = 6 + btnIndex * 42
	btnIndex = btnIndex + 1

	local btn = Instance.new("TextButton", SF)
	btn.Size = UDim2.new(1, -20, 0, 36)
	btn.Position = UDim2.new(0, 10, 0, y)
	btn.BackgroundColor3 = Color3.fromRGB(0, 150, 255)
	btn.BackgroundTransparency = 0.2
	btn.Text = label
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.Font = Enum.Font.SourceSansBold
	btn.TextSize = 13
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
	btn.Activated:Connect(callback)
end

-- 1. Instant Prompt (Hold = 0s)
local promptConn
addToggle("Instant Prompt (0s)", "instantPrompt", function(on)
	if on then
		for _, obj in ipairs(Ws:GetDescendants()) do
			if obj:IsA("ProximityPrompt") then
				obj.HoldDuration = 0
				obj.RequiresLineOfSight = false
			end
		end
		promptConn = Ws.DescendantAdded:Connect(function(obj)
			if states.instantPrompt and obj:IsA("ProximityPrompt") then
				obj.HoldDuration = 0
				obj.RequiresLineOfSight = false
			end
		end)
	else
		if promptConn then promptConn:Disconnect(); promptConn = nil end
	end
end)

-- 2. Hồi máu thủ công (1 lần bấm)
addButton("Heal Full HP (TP Medic)", function()
	local assets = Ws:FindFirstChild("Assets")
	local npcs = assets and assets:FindFirstChild("NPCs")
	local medic = npcs and npcs:FindFirstChild("NPCFemale_Medic")
	local prompt = medic and medic:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		task.spawn(function()
			tpAndTrigger(prompt, nil)
		end)
	end
end)

-- 3. Auto Heal (< 50 HP) -> Ưu tiên số 1, tạm dừng toàn bộ lệnh khác tới khi hồi xong
addToggle("Auto Heal (< 50 HP)", "autoHeal", function(on)
	if on then
		threads.autoHeal = task.spawn(function()
			while states.autoHeal do
				local char = Plr.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local hrp = char and char:FindFirstChild("HumanoidRootPart")

				if hum and hrp and hum.Health > 0 and hum.Health < 50 then
					local assets = Ws:FindFirstChild("Assets")
					local npcs = assets and assets:FindFirstChild("NPCs")
					local medic = npcs and npcs:FindFirstChild("NPCFemale_Medic")
					local prompt = medic and medic:FindFirstChildOfClass("ProximityPrompt")

					if prompt then
						busyHealing = true
						lockedAimPoint = nil
						local originCF = hrp.CFrame
						local startTime = os.clock()

						-- Lặp kích hoạt Medic cho tới khi đầy máu (tối đa 3.5s phòng trường hợp hồi chiêu)
						while states.autoHeal and hum and hum.Parent and hum.Health > 0 and hum.Health < hum.MaxHealth and (os.clock() - startTime) < 3.5 do
							StatusLabel.Text = string.format("Ưu tiên 1: Đang hồi máu (%d HP)...", math.floor(hum.Health))
							tpAndTrigger(prompt, originCF)
							task.wait(0.15)
						end

						if hrp and hrp.Parent then
							hrp.CFrame = originCF
							hrp.AssemblyLinearVelocity = Vector3.zero
						end
						busyHealing = false
						StatusLabel.Text = "Trạng thái: Đã hồi máu xong!"
					end
				else
					if busyHealing then
						busyHealing = false
					end
				end
				task.wait(0.2)
			end
		end)
	else
		busyHealing = false
	end
end)

-- 4. Auto Nạp Kho Đạn (< 50% bắt đầu nạp -> >= 100% tự dừng, nút vẫn ON)
addToggle("Auto Crate (<50% -> 100%)", "autoCrate", function(on)
	if on then
		threads.autoCrate = task.spawn(function()
			local sessionOriginCF = nil

			while states.autoCrate do
				-- Tạm dừng nếu đang hồi máu (Ưu tiên 1)
				if busyHealing then
					task.wait(0.2)
					continue
				end

				local pct = getAmmoBoxPercent()

				if not busyRestockingCrate and pct < 50 then
					busyRestockingCrate = true
					local hrp = Plr.Character and Plr.Character:FindFirstChild("HumanoidRootPart")
					sessionOriginCF = hrp and hrp.CFrame or nil
				end

				if busyRestockingCrate and pct >= 100 then
					busyRestockingCrate = false
					local hrp = Plr.Character and Plr.Character:FindFirstChild("HumanoidRootPart")
					if hrp and sessionOriginCF then
						hrp.CFrame = sessionOriginCF
						hrp.AssemblyLinearVelocity = Vector3.zero
					end
					sessionOriginCF = nil
					StatusLabel.Text = "Kho đạn: Đầy 100% (Đang chờ)"
				end

				if busyRestockingCrate then
					StatusLabel.Text = string.format("Ưu tiên 2: Nạp kho đạn (%d%%)", math.floor(pct))
					local char = Plr.Character
					local hrp = char and char:FindFirstChild("HumanoidRootPart")
					local assets = Ws:FindFirstChild("Assets")
					local restock = assets and assets:FindFirstChild("RestockAmmo")
					local cratePart = restock and restock:FindFirstChild("LoadCratesPrompt")
					local cratePrompt = cratePart and cratePart:FindFirstChildOfClass("ProximityPrompt")

					local ammoBox = Ws:FindFirstChild("AmmoBox")
					local att = ammoBox and ammoBox:FindFirstChild("PromptAttachment")
					local refillPrompt = att and att:FindFirstChild("RefillPrompt")

					if hrp and cratePrompt and cratePrompt.Enabled and refillPrompt then
						local dummyCF = hrp.CFrame
						tpAndTrigger(cratePrompt, dummyCF)
						task.wait(0.08)
						if not busyHealing then
							tpAndTrigger(refillPrompt, dummyCF)
						end
					end
					task.wait(0.25)
				else
					task.wait(0.5)
				end
			end
		end)
	else
		busyRestockingCrate = false
		StatusLabel.Text = "Trạng thái: Đã tắt nạp kho"
	end
end)

-- 5. Auto Nạp Đạn Súng (Tạm dừng nếu Auto Heal hoặc Auto Crate đang chạy)
addToggle("Auto Ammo (All Guns)", "autoAmmo", function(on)
	if on then
		threads.autoAmmo = task.spawn(function()
			while states.autoAmmo do
				if busyHealing or busyRestockingCrate then
					busyRefillingGuns = false
					task.wait(0.2)
					continue
				end

				local needsAmmo = false
				local containers = {Plr:FindFirstChild("Backpack"), Plr.Character}

				for _, container in ipairs(containers) do
					if container then
						for _, tool in ipairs(container:GetChildren()) do
							if tool:IsA("Tool") then
								local valFolder = tool:FindFirstChild("ValueFolder")
								local subFolder = valFolder and valFolder:FindFirstChild("1")
								local ammoVal = subFolder and subFolder:FindFirstChild("Ammo")
								local magVal = subFolder and subFolder:FindFirstChild("Mag")
								if ammoVal and ammoVal:IsA("NumberValue") then
									local total = ammoVal.Value + (magVal and magVal.Value or 0)
									if total <= 30 then
										needsAmmo = true
										break
									end
								end
							end
						end
					end
					if needsAmmo then break end
				end

				if needsAmmo then
					local char = Plr.Character
					local hrp = char and char:FindFirstChild("HumanoidRootPart")
					local ammoBox = Ws:FindFirstChild("AmmoBox")
					local att = ammoBox and ammoBox:FindFirstChild("PromptAttachment")
					local ammoPrompt = att and att:FindFirstChild("AmmoPrompt")

					if hrp and ammoPrompt and ammoPrompt.Enabled and ammoPrompt.ActionText ~= "Out of Ammo" then
						busyRefillingGuns = true
						StatusLabel.Text = "Ưu tiên 3: Đang nạp đạn súng..."
						local originCF = hrp.CFrame

						tpAndTrigger(ammoPrompt, originCF)
						task.wait(0.1)
						if not busyHealing and ammoPrompt.Enabled and ammoPrompt.ActionText ~= "Out of Ammo" then
							tpAndTrigger(ammoPrompt, originCF)
						end

						if hrp and not busyHealing then
							hrp.CFrame = originCF
							hrp.AssemblyLinearVelocity = Vector3.zero
						end
						busyRefillingGuns = false
						StatusLabel.Text = "Trạng thái: Đã nạp xong đạn"
					end
				end
				task.wait(0.4)
			end
		end)
	else
		busyRefillingGuns = false
	end
end)

local function getGunTotalAmmo(tool)
	local valFolder = tool:FindFirstChild("ValueFolder")
	local sub = valFolder and valFolder:FindFirstChild("1")
	if not sub then return -1 end
	local mag = sub:FindFirstChild("Mag")
	local ammo = sub:FindFirstChild("Ammo")
	return (mag and mag.Value or 0) + (ammo and ammo.Value or 0)
end

local function ensureGunEquipped()
	local char = Plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local bp = Plr:FindFirstChild("Backpack")
	if not char or not hum or hum.Health <= 0 then return end

	local currentGun = nil
	for _, item in ipairs(char:GetChildren()) do
		if item:IsA("Tool") and item:FindFirstChild("ValueFolder") then
			currentGun = item
			break
		end
	end

	if currentGun and getGunTotalAmmo(currentGun) > 0 then
		return
	end

	local fallbackGun = nil
	if bp then
		for _, item in ipairs(bp:GetChildren()) do
			if item:IsA("Tool") and item:FindFirstChild("ValueFolder") then
				if getGunTotalAmmo(item) > 0 then
					hum:EquipTool(item)
					return
				elseif not fallbackGun then
					fallbackGun = item
				end
			end
		end
	end

	if not currentGun and fallbackGun then
		hum:EquipTool(fallbackGun)
	end
end

local function isTaggedByMe(hum)
	if not hum then return false end
	if hum:FindFirstChild(Plr.Name) then return true end
	local creator = hum:FindFirstChild("creator")
	if creator and creator:IsA("ObjectValue") and creator.Value == Plr then
		return true
	end
	return false
end

-- 6. Auto Farm: Auto cầm súng + Khóa Camera + Gom Zombie + Bắn trúng là chết + Hết quái TP về trên cao kho đạn
addToggle("Auto Farm (Lock Aim + Equip)", "autoFarm", function(on)
	if on then
		local currentTarget = nil
		local targetLockedTime = 0
		local skipCooldowns = {}
		local noZombieSince = nil

		pcall(function() RS:UnbindFromRenderStep("ZombieCamLock") end)
		RS:BindToRenderStep("ZombieCamLock", Enum.RenderPriority.Last.Value, function()
			if not states.autoFarm then return end
			if busyHealing or busyRestockingCrate or busyRefillingGuns then return end

			local char = Plr.Character
			local myHrp = char and char:FindFirstChild("HumanoidRootPart")
			local cam = Ws.CurrentCamera
			if myHrp and cam and lockedAimPoint then
				local camPos = myHrp.Position + Vector3.new(0, 1.5, 0)
				cam.CFrame = CFrame.lookAt(camPos, lockedAimPoint, Vector3.new(0, 0, -1))
				cam.Focus = CFrame.new(lockedAimPoint)
			end
		end)

		threads.autoEquip = task.spawn(function()
			while states.autoFarm do
				if not busyHealing and not busyRestockingCrate and not busyRefillingGuns then
					ensureGunEquipped()
				end
				task.wait(0.25)
			end
		end)

		threads.autoFarm = RS.Heartbeat:Connect(function()
			if not states.autoFarm then return end
			if busyHealing or busyRestockingCrate or busyRefillingGuns then
				lockedAimPoint = nil
				return
			end

			if sethiddenproperty then
				pcall(sethiddenproperty, Plr, "SimulationRadius", 1000)
			end

			local char = Plr.Character
			local myHrp = char and char:FindFirstChild("HumanoidRootPart")
			local zFolder = Ws:FindFirstChild("Zombies")
			if not myHrp or not zFolder then
				lockedAimPoint = nil
				return
			end

			local now = os.clock()

			-- 1. Quét toàn bộ Zombie: Bắn trúng bất kỳ con nào -> Giết ngay lập tức
			for _, z in ipairs(zFolder:GetChildren()) do
				local zh = z:FindFirstChildOfClass("Humanoid")
				local zr = z:FindFirstChild("HumanoidRootPart")
				if zh and zh.Health > 0 and zr then
					if isTaggedByMe(zh) then
						local hasNet = true
						if isnetworkowner then hasNet = isnetworkowner(zr) end
						if hasNet then
							zh:ChangeState(Enum.HumanoidStateType.Dead)
						end
						if z == currentTarget then
							currentTarget = nil
						end
					end
				end
			end

			-- 2. Kiểm tra mục tiêu hiện tại: Chết hoặc quá 2 giây chưa chết -> Đổi con khác
			if currentTarget then
				local th = currentTarget:FindFirstChildOfClass("Humanoid")
				local tr = currentTarget:FindFirstChild("HumanoidRootPart")
				if not currentTarget.Parent or not th or th.Health <= 0 or not tr then
					currentTarget = nil
				elseif (now - targetLockedTime) >= 2.0 then
					skipCooldowns[currentTarget] = now + 5.0
					currentTarget = nil
				end
			end

			-- 3. Tìm mục tiêu mới gần nhất
			if not currentTarget then
				local minDist = math.huge
				local fallbackTarget = nil
				local fallbackDist = math.huge

				for _, z in ipairs(zFolder:GetChildren()) do
					local h = z:FindFirstChildOfClass("Humanoid")
					local r = z:FindFirstChild("HumanoidRootPart")
					if h and h.Health > 0 and r and not r.Anchored then
						local d = (r.Position - myHrp.Position).Magnitude
						if not skipCooldowns[z] or now >= skipCooldowns[z] then
							skipCooldowns[z] = nil
							if d < minDist then
								minDist = d
								currentTarget = z
							end
						elseif d < fallbackDist then
							fallbackDist = d
							fallbackTarget = z
						end
					end
				end

				if not currentTarget and fallbackTarget then
					currentTarget = fallbackTarget
					skipCooldowns[fallbackTarget] = nil
				end

				if currentTarget then
					targetLockedTime = now
				end
			end

			-- 4. Xử lý khi có mục tiêu hoặc khi hết sạch Zombie
			if currentTarget then
				noZombieSince = nil
				local tHrp = currentTarget:FindFirstChild("HumanoidRootPart")
				if tHrp then
					local hoverPos = tHrp.Position + Vector3.new(0, 16, 0)
					myHrp.CFrame = CFrame.new(hoverPos)
					myHrp.AssemblyLinearVelocity = Vector3.zero

					local gatherPos = hoverPos - Vector3.new(0, 11, 0)
					lockedAimPoint = gatherPos

					for _, z in ipairs(zFolder:GetChildren()) do
						local zh = z:FindFirstChildOfClass("Humanoid")
						local zr = z:FindFirstChild("HumanoidRootPart")
						if zh and zh.Health > 0 and zr and not zr.Anchored then
							local hasNet = true
							if isnetworkowner then hasNet = isnetworkowner(zr) end
							if hasNet then
								zr.CFrame = CFrame.new(gatherPos)
								zr.AssemblyLinearVelocity = Vector3.zero
								zr.AssemblyAngularVelocity = Vector3.zero
								for _, p in ipairs(z:GetDescendants()) do
									if p:IsA("BasePart") then p.CanCollide = false end
								end
							end
						end
					end

					local timeLeft = math.max(0, 2.0 - (now - targetLockedTime))
					StatusLabel.Text = string.format("Farm: %s (Đổi sau %.1fs)", currentTarget.Name, timeLeft)
				end
			else
				lockedAimPoint = nil
				noZombieSince = noZombieSince or now
				local waitElapsed = now - noZombieSince

				if waitElapsed >= 2.5 then
					local ammoBox = Ws:FindFirstChild("AmmoBox")
					if ammoBox and ammoBox:IsA("BasePart") then
						-- Treo cao trên kho đạn 13 studs (~3.7m): đủ gần để spawn quái nhưng đủ cao để tránh bị đánh
						myHrp.CFrame = CFrame.new(ammoBox.Position + Vector3.new(0, 13, 0))
						myHrp.AssemblyLinearVelocity = Vector3.zero
						StatusLabel.Text = "Chờ spawn: Đang treo trên kho đạn"
					else
						StatusLabel.Text = "Farm: Đang chờ Zombie spawn..."
					end
				else
					StatusLabel.Text = string.format("Hết quái: Về kho đạn sau %.1fs...", 2.5 - waitElapsed)
				end
			end
		end)
	else
		stopThread("autoEquip")
		pcall(function() RS:UnbindFromRenderStep("ZombieCamLock") end)
		lockedAimPoint = nil
		currentTarget = nil
		StatusLabel.Text = "Trạng thái: Đã tắt Farm"
	end
end)
