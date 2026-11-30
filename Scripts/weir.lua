local Weir = { Properties = {} }

-- Scanner targets are deliberately short-range. Both are on exposed posts.
local relays = { Vector3(-2.8, -2.4, 4.0), Vector3(2.8, 17, 4.25) }
local relayBodies = { "South proxy", "North proxy" }
local objectives = { "SOUTH / ONE BAND", "NORTH / TWO BANDS", "REACH THE CROWN", "OPEN / R RESTART" }
local pads = { Vector3(0, -10, 2.4), Vector3(6, -1.2, 0), Vector3(1.3, 10, 2.4) }
local white, cyan, violet = Color(1, 1, 1, 1), Color(0.3, 0.88, 1, 1), Color(0.8, 0.4, 1, 1)
local lineRange, lineRecovery = 45, 0.5
-- Provisional encounter values for the neutral field suit and crown emitter.
local maxHealth, suitProtection, pulseDamage = 100, 40, 25
local emitterRange, chargeTime, shotInterval = 11, .85, 2.2

function Weir:Notice(text)
    self.notice, self.noticeTime = text, 2.2
    Debug.Log("Weir | " .. text)
end

function Weir:Restart()
    self.stage, self.charge, self.quiet, self.onPad = 1, 1, false, false
    if self.kit then self.kit:Reset() end
    self.lineCooldown = 0
    self.health, self.protection, self.contacts = maxHealth, 0, 0
    self.life = (self.life or 0)+1
    self.shots = 0
    self.emitterHits, self.emitterWait, self.lockPoint = 0, 0, nil
    self:Notice("Scan both relays.")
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
        if item then
            self.kit:Collect(item)
            if item == self.kit.armor then self.protection = suitProtection end
            self:Notice(item == self.kit.railgun and "LMB FIRE\nUnlimited ammo" or "Field suit fitted")
        end
    end }
    self.resetListener = { OnPressed = function() self:Restart() end }
    self.pulse = InputEventNotificationBus.Connect(self.pulseListener, InputEventNotificationId("Pulse"))
    self.line = InputEventNotificationBus.Connect(self.lineListener, InputEventNotificationId("HeavyLine"))
    self.collect = InputEventNotificationBus.Connect(self.collectListener, InputEventNotificationId("Collect"))
    self.reset = InputEventNotificationBus.Connect(self.resetListener, InputEventNotificationId("Reset"))
    self:Restart()
    self.tick = TickBus.Connect(self)
end

function Weir:Trace(eye, direction, distance, ignored, outgoing)
    local physics = GetPhysicsSystem()
    local scene = physics and physics:GetScene(physics:GetSceneHandle(DefaultPhysicsSceneName))
    if not scene then return end
    local ray = RayCastRequest()
    ray.Start, ray.Direction, ray.Distance = eye, direction, distance
    -- The query includes the kinematic patrol and the fitted armor regions.
    ray.ReportMultipleHits = true
    local result = scene:QueryScene(ray)
    local hits = result.HitArray
    local nearest, finish = distance, eye + direction * distance
    local surface
    local region, regionDistance, worldDistance = nil, math.huge, math.huge
    for i = 1, #hits do
        local hit = hits[i]
        if hit.EntityId ~= ignored then
            local worn = self.kit and self.kit:IsWornRegion(hit.EntityId)
            if not outgoing then
                if worn and hit.Distance<regionDistance then
                    region,regionDistance=hit.EntityId,hit.Distance
                elseif not worn and hit.EntityId~=self.body then
                    worldDistance=math.min(worldDistance,hit.Distance)
                end
            end
            if hit.Distance<=nearest and not (outgoing and worn) then
                nearest, finish, surface = hit.Distance, hit.Position, hit.EntityId
            end
        end
    end
    -- The movement capsule can be wider than the suit. Preserve the actual
    -- first impact position and identify a plate only on the unobstructed ray.
    if not outgoing and surface==self.body and regionDistance<worldDistance then surface=region end
    return finish, surface
end

function Weir:TraceFromEye(eye, direction, distance)
    return self:Trace(eye,direction,distance,self.body,true)
end

function Weir:IsPlayerContact(surface)
    return surface and (surface == self.body or (self.kit and self.kit:IsWornRegion(surface)))
end

function Weir:ReceivePulse(surface)
    local spent = math.min(self.protection,pulseDamage)
    local lost = math.min(self.health,pulseDamage-spent)
    self.protection,self.health = self.protection-spent,self.health-lost
    self.contacts = self.contacts+1
    Debug.Log(string.format("WEIR_CONTACT life=%d region=%s absorbed=%d health_lost=%d hp=%d protection=%d contacts=%d",
        self.life,GameEntityContextRequestBus.Broadcast.GetEntityName(surface),spent,lost,self.health,self.protection,self.contacts))
    if self.health==0 then
        InputEventNotificationBus.Event.OnPressed(InputEventNotificationId("Reset"),1)
        InputEventNotificationBus.Event.OnReleased(InputEventNotificationId("Reset"),0)
        self:Notice("Down. Back at launch.")
        return true
    end
    self:Notice(lost==0 and "Suit absorbed pulse" or "Pulse hit")
    return false
end

function Weir:UpdateEmitter(dt,feet)
    if self.emitterHits>=2 or self.stage==4 then return end
    if not self.emitter then
        local level = TransformBus.Event.GetParentId(self.body)
        for _,id in ipairs(TransformBus.Event.GetChildren(level)) do
            if GameEntityContextRequestBus.Broadcast.GetEntityName(id)=="Crown placeholder" then self.emitter=id; break end
        end
        if not self.emitter then return end
    end
    self.emitterWait = math.max(0,self.emitterWait-dt)
    if self.emitterWait>0 then return end
    local origin = TransformBus.Event.GetWorldTranslation(self.emitter)
    local target = self.lockPoint or (feet+Vector3(0,0,1))
    local delta = target-origin
    local range = delta:GetLength()
    if range<.001 or range>emitterRange and not self.lockPoint then return end
    local finish, surface = self:Trace(origin,delta/range,emitterRange,self.emitter,false)
    if not finish then return end
    if self.lockPoint then
        self.lockPoint,self.emitterWait = nil,shotInterval
        DebugDrawRequestBus.Broadcast.DrawLineLocationToLocation(origin,finish,Color(1,.65,.16,1),.18)
        if self:IsPlayerContact(surface) then return self:ReceivePulse(surface) end
        Debug.Log(string.format("WEIR_PULSE life=%d miss=%s",self.life,
            surface and GameEntityContextRequestBus.Broadcast.GetEntityName(surface) or "clear"))
    elseif self:IsPlayerContact(surface) then
        self.lockPoint,self.emitterWait = target,chargeTime
    else
        self.emitterWait=.10
    end
end

function Weir:FireHeavyLine()
    if self.lineCooldown > 0 or not self.kit or not self.kit.railgun.equipped then return end
    local view = TransformBus.Event.GetWorldTM(self.eye)
    local finish, surface = self:TraceFromEye(view:GetTranslation(), view:GetBasisY():GetNormalized(), lineRange)
    if not finish then return end
    -- The two visible guides end at this camera-local point in the Weir prefab.
    local model = TransformBus.Event.GetWorldTM(self.entityId)
    local near = model:GetTranslation() + model:GetBasisX()*0.220 + model:GetBasisY()*0.917 - model:GetBasisZ()*0.125
    self.lineCooldown = lineRecovery
    self.grip:Fire()
    self:ShowHeavyLine(near, finish)
    self.shots=self.shots+1
    Debug.Log(string.format("WEIR_RAIL life=%d shot=%d first_contact=%s",self.life,self.shots,
        surface and GameEntityContextRequestBus.Broadcast.GetEntityName(surface) or "clear"))
    if surface then self:ShowImpact(finish) end
    if surface and surface==self.emitter and self.emitterHits<2 then
        self.emitterHits=self.emitterHits+1
        Debug.Log("WEIR_EMITTER_HIT " .. self.emitterHits)
        if self.emitterHits==2 then
            self.lockPoint=nil
            self:Notice("Emitter offline")
        else self:Notice("Emitter hit") end
    end
end

function Weir:ShowHeavyLine(near, finish)
    DebugDrawRequestBus.Broadcast.DrawLineLocationToLocation(near, finish, Color(0.34,0.80,1,1), 0.22)
end

function Weir:ShowImpact(finish)
    DebugDrawRequestBus.Broadcast.DrawSphereAtLocation(finish, 0.09, Color(0.85,0.96,1,1), 0.22)
end

function Weir:Pulse()
    if self.stage > 2 then return end
    if self.charge == 0 then
        self:Notice("Empty scanner\nFind a blue pad")
        return
    end
    local view = TransformBus.Event.GetWorldTM(self.eye)
    local origin = view:GetTranslation()
    local delta = relays[self.stage] - origin
    local range = delta:GetLength()
    local facing = view:GetBasisY():GetNormalized()
    local aligned = range > 0.01 and range <= 9 and facing:Dot(delta / range) >= 0.989
    local direction = aligned and delta / range or facing
    local finish, surface = self:TraceFromEye(origin, direction, aligned and range or 4)
    if not finish then return end
    self.charge = 0
    local scanned = aligned and surface and GameEntityContextRequestBus.Broadcast.GetEntityName(surface) == relayBodies[self.stage]
    -- A very close hit must not start the visible pulse beyond the obstacle.
    local start = origin + direction * math.min(0.4, (finish-origin):GetLength())
    DebugDrawRequestBus.Broadcast.DrawLineLocationToLocation(start, finish, scanned and cyan or violet, scanned and 0.3 or 0.22)
    if scanned then
        self.stage = self.stage + 1
        self:Notice(self.stage == 2 and "Recharge on blue" or "Both relays awake")
    else
        self:Notice(aligned and surface and "Signal blocked\nRecharge on blue" or "Pulse missed\nRecharge on blue")
    end
end

function Weir:OnTick(dt)
    self.kit = self.kit or require("Scripts.fieldkit").new(self.body, self.entityId)
    if self.kit then self.kit:UpdatePose() end
    self.lineCooldown = math.max(0, self.lineCooldown - dt)
    local p = CharacterControllerRequestBus.Event.GetBasePosition(self.body)
    if self:UpdateEmitter(dt,p) then return end
    local grounded = CharacterGameplayRequestBus.Event.IsOnGround(self.body)
    TransformBus.Event.SetLocalTranslation(self.entityId, self.restPosition + self.grip:Step(p, grounded, dt))
    local onPad = false
    for _, pad in ipairs(pads) do
        if math.abs(p.x-pad.x) <= 0.95 and math.abs(p.y-pad.y) <= 0.95 and math.abs(p.z-pad.z) <= 0.45 then onPad = true end
    end
    if onPad and self.charge == 0 then self.charge = 1; self:Notice("Scanner charged.") end
    if not self.quiet and p.x < -4.2 and p.y > 10.5 and p.y < 15.8 and p.z > 2.2 then
        self.quiet = true
        self:Notice("West overlook\nCrown in sight")
    end
    if self.stage == 3 and math.abs(p.x) < 2.5 and p.y >= 22 and p.z > 2.15 then
        self.stage = 4
        self:Notice("Expedition clear")
    end
    self.noticeTime = math.max(0, self.noticeTime - dt)
    local awake = math.min(self.stage - 1, #relays)
    local lines = { awake .. "/" .. #relays .. " RELAYS AWAKE", objectives[self.stage] }
    lines[#lines+1] = "HP " .. self.health .. (self.kit and self.kit.armor.equipped and "   SUIT " .. self.protection or "")
    if self.lockPoint and self.stage~=4 then lines[#lines+1]="CROWN CHARGING" end
    if self.stage <= 2 then lines[#lines+1] = "E PULSE  " .. self.charge .. "/1" end
    local item = self.kit and self.kit:Reachable(p, TransformBus.Event.GetWorldTM(self.eye):GetBasisY())
    if item then
        lines[#lines+1] = "F TAKE " .. item.name
    elseif self.noticeTime > 0 then
        lines[#lines+1] = self.notice
    elseif p.z < 1.5 then
        lines[#lines+1] = "East steps up"
    elseif self.stage <= 2 and self.charge == 0 then
        lines[#lines+1] = "Find a blue pad"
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
