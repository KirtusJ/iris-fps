local Weir = { Properties = {} }

-- Scanner targets are deliberately short-range. Both are on exposed posts.
local relays = { Vector3(-2.8, -2.4, 4.0), Vector3(2.8, 17, 4.25) }
local objectives = { "SOUTH RELAY / ONE BAND", "NORTH RELAY / TWO BANDS", "REACH THE CROWN", "WEIR OPEN   R RESTART" }
local pads = { Vector3(0, -10, 2.4), Vector3(6, -1.2, 0), Vector3(1.3, 10, 2.4) }
local white, cyan, violet = Color(1, 1, 1, 1), Color(0.3, 0.88, 1, 1), Color(0.8, 0.4, 1, 1)
local lineRange, lineRecovery = 45, 0.5

function Weir:Notice(text)
    self.notice, self.noticeTime = text, 2.2
    Debug.Log("Weir | " .. text)
end

function Weir:Restart()
    self.stage, self.charge, self.quiet, self.onPad = 1, 1, false, false
    if self.kit then self.kit:Reset() end
    self.lineCooldown = 0
    self:Notice("Follow the causeway. Scan both marked relays, then reach the crown.")
end

function Weir:OnActivate()
    self.grip = require("Scripts.railpose").new()
    self.restPosition = TransformBus.Event.GetLocalTranslation(self.entityId)
    self.eye = TransformBus.Event.GetParentId(self.entityId)
    self.body = TransformBus.Event.GetParentId(self.eye)
    self.pulseListener = { OnPressed = function() self:Pulse() end }
    self.lineListener = { OnPressed = function() self:FireHeavyLine() end }
    self.collectListener = { OnPressed = function()
        if not self.kit then return end
        local feet = CharacterControllerRequestBus.Event.GetBasePosition(self.body)
        local item = self.kit:Reachable(feet, TransformBus.Event.GetWorldTM(self.eye):GetBasisY())
        if item then self.kit:Collect(item); self:Notice(item.name .. " equipped.") end
    end }
    self.resetListener = { OnPressed = function() self:Restart() end }
    self.pulse = InputEventNotificationBus.Connect(self.pulseListener, InputEventNotificationId("Pulse"))
    self.line = InputEventNotificationBus.Connect(self.lineListener, InputEventNotificationId("HeavyLine"))
    self.collect = InputEventNotificationBus.Connect(self.collectListener, InputEventNotificationId("Collect"))
    self.reset = InputEventNotificationBus.Connect(self.resetListener, InputEventNotificationId("Reset"))
    self:Restart()
    self.tick = TickBus.Connect(self)
end

function Weir:FireHeavyLine()
    if self.lineCooldown > 0 or not self.kit or not self.kit.railgun.equipped then return end
    local physics = GetPhysicsSystem()
    local scene = physics and physics:GetScene(physics:GetSceneHandle(DefaultPhysicsSceneName))
    if not scene then return end
    local view = TransformBus.Event.GetWorldTM(self.eye)
    local eye = view:GetTranslation()
    local aim = view:GetBasisY():GetNormalized()
    local ray = RayCastRequest()
    ray.Start, ray.Direction, ray.Distance = eye, aim, lineRange
    -- Include the kinematic patrol. The eye begins inside Iris's own capsule.
    ray.ReportMultipleHits = true
    local result = scene:QueryScene(ray)
    local hits = result.HitArray
    local nearest, finish = lineRange, eye + aim * lineRange
    for i = 1, #hits do
        local hit = hits[i]
        if hit.EntityId ~= self.body and not self.kit:IsWornRegion(hit.EntityId) and hit.Distance < nearest then
            nearest, finish = hit.Distance, hit.Position
        end
    end
    -- The two visible guides end at this camera-local point in the Weir prefab.
    local model = TransformBus.Event.GetWorldTM(self.entityId)
    local near = model:GetTranslation() + model:GetBasisX()*0.220 + model:GetBasisY()*0.917 - model:GetBasisZ()*0.125
    self.lineCooldown = lineRecovery
    self.grip:Fire()
    self:ShowHeavyLine(near, finish)
end

function Weir:ShowHeavyLine(near, finish)
    DebugDrawRequestBus.Broadcast.DrawLineLocationToLocation(near, finish, Color(0.34,0.80,1,1), 0.22)
    DebugDrawRequestBus.Broadcast.DrawSphereAtLocation(finish, 0.09, Color(0.85,0.96,1,1), 0.22)
end

function Weir:Pulse()
    if self.stage > 2 then return end
    if self.charge == 0 then
        self:Notice("Scanner empty. Stand on a blue pad to recharge.")
        return
    end
    self.charge = 0
    local view = TransformBus.Event.GetWorldTM(self.eye)
    local origin = view:GetTranslation()
    local delta = relays[self.stage] - origin
    local range = delta:GetLength()
    local facing = view:GetBasisY():GetNormalized()
    if range > 0.01 and range <= 9 and facing:Dot(delta / range) >= 0.989 then
        DebugDrawRequestBus.Broadcast.DrawLineLocationToLocation(origin + facing * 0.4, relays[self.stage], cyan, 0.3)
        self.stage = self.stage + 1
        self:Notice(self.stage == 2 and "First relay awake. Recharge on the way north." or "Both relays awake. Reach the crown.")
    else
        DebugDrawRequestBus.Broadcast.DrawLineLocationToLocation(origin + facing * 0.4, origin + facing * 4, violet, 0.22)
        self:Notice("Pulse missed. A blue pad refills the scanner.")
    end
end

function Weir:OnTick(dt)
    self.kit = self.kit or require("Scripts.fieldkit").new(self.body, self.entityId)
    if self.kit then self.kit:UpdatePose() end
    self.lineCooldown = math.max(0, self.lineCooldown - dt)
    local p = CharacterControllerRequestBus.Event.GetBasePosition(self.body)
    local grounded = CharacterGameplayRequestBus.Event.IsOnGround(self.body)
    TransformBus.Event.SetLocalTranslation(self.entityId, self.restPosition + self.grip:Step(p, grounded, dt))
    local onPad = false
    for _, pad in ipairs(pads) do
        if math.abs(p.x-pad.x) <= 0.95 and math.abs(p.y-pad.y) <= 0.95 and math.abs(p.z-pad.z) <= 0.45 then onPad = true end
    end
    if onPad and self.charge == 0 then self.charge = 1; self:Notice("Scanner charged.") end
    if not self.quiet and p.x < -4.2 and p.y > 10.5 and p.y < 15.8 and p.z > 2.2 then
        self.quiet = true
        self:Notice("West overlook. The crown is visible beyond the causeway.")
    end
    if self.stage == 3 and math.abs(p.x) < 2.5 and p.y >= 22 and p.z > 2.15 then
        self.stage = 4
        self:Notice("Expedition complete. The weir is open.")
    end
    self.noticeTime = math.max(0, self.noticeTime - dt)
    local awake = math.min(self.stage - 1, #relays)
    local hint = self.noticeTime > 0 and self.notice or
        (p.z < 1.5 and "East steps lead back up." or "Blue pads refill. West overlook optional.")
    -- The stock DebugDraw overlay uses a fixed font size and left margin.
    local lines = { "RELAYS AWAKE  " .. awake .. "/" .. #relays, objectives[self.stage], "E PULSE  " .. self.charge .. "/1" }
    if self.kit then
        local item = self.kit:Reachable(p, TransformBus.Event.GetWorldTM(self.eye):GetBasisY())
        if item then lines[#lines+1] = "F  TAKE " .. item.name end
        if self.kit.railgun.equipped then lines[#lines+1] = "LMB  RAILGUN / UNLIMITED" end
    end
    lines[#lines+1] = ""
    for word in hint:gmatch("%S+") do
        local line = lines[#lines]
        if #line + #word + 1 > 23 then
            lines[#lines+1] = word
        else
            lines[#lines] = line == "" and word or (line .. " " .. word)
        end
    end
    DebugDrawRequestBus.Broadcast.DrawTextOnScreen(table.concat(lines,"\n"), white, 0)
end

function Weir:OnDeactivate()
    self.tick:Disconnect()
    self.pulse:Disconnect()
    self.line:Disconnect()
    self.collect:Disconnect()
    self.reset:Disconnect()
end
return Weir
