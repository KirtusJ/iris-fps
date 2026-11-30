local Weir = { Properties = {} }

-- Scanner targets are deliberately short-range. Both are on exposed posts.
local relays = { Vector3(-2.8, -2.4, 4.0), Vector3(2.8, 17, 4.25) }
local relayBodies = { "South proxy", "North proxy" }
local objectives = { "SOUTH / ONE BAND", "NORTH / TWO BANDS", "REACH THE CROWN", "OPEN / R RESTART" }
local pads = { Vector3(0, -10, 2.4), Vector3(6, -1.2, 0), Vector3(1.3, 10, 2.4) }
local white, cyan, violet = Color(1, 1, 1, 1), Color(0.3, 0.88, 1, 1), Color(0.8, 0.4, 1, 1)
local lineRange, lineRecovery = 45, 0.5
local pinRange, pinSpeed, pinRecovery = 36, 24, .9
local pinColor=Color(.62,1,.84,1)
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
    self.pins={}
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
    self.lineListener = { OnPressed = function()
        if not self.kit or not self.kit.active then return end
        if self.kit.active==self.kit.pin then self:FirePin() else self:FireHeavyLine() end
    end }
    self.switchListener = { OnPressed = function()
        local selected=self.kit and self.kit:Switch()
        if selected then self:Notice(selected.name.." ready") end
    end }
    self.collectListener = { OnPressed = function()
        if not self.kit then return end
        local feet = CharacterControllerRequestBus.Event.GetBasePosition(self.body)
        local item = self.kit:Reachable(feet, TransformBus.Event.GetWorldTM(self.eye):GetBasisY())
        if item then
            self.kit:Collect(item)
            if item == self.kit.armor then self.protection = suitProtection end
            self:Notice(item==self.kit.armor and "Field suit fitted" or "LMB FIRE\nUnlimited ammo")
        end
    end }
    self.resetListener = { OnPressed = function() self:Restart() end }
    self.pulse = InputEventNotificationBus.Connect(self.pulseListener, InputEventNotificationId("Pulse"))
    self.line = InputEventNotificationBus.Connect(self.lineListener, InputEventNotificationId("HeavyLine"))
    self.switch = InputEventNotificationBus.Connect(self.switchListener, InputEventNotificationId("SwitchWeapon"))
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
    if self.lineCooldown > 0 or not self.kit or self.kit.active~=self.kit.railgun then return end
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
    self:HitEmitter(surface,1)
end

function Weir:HitEmitter(surface,amount)
    if surface and surface==self.emitter and self.emitterHits<2 then
        self.emitterHits=math.min(2,self.emitterHits+amount)
        Debug.Log("WEIR_EMITTER_HIT " .. self.emitterHits)
        if self.emitterHits==2 then
            self.lockPoint=nil
            self:Notice("Emitter offline")
        else self:Notice("Emitter hit") end
    end
end

function Weir:EndPin(pin,point,surface)
    if surface then
        DebugDrawRequestBus.Broadcast.DrawSphereAtLocation(point,.10,pinColor,.18)
        self:HitEmitter(surface,2)
    end
    Debug.Log(string.format("WEIR_PIN_END life=%d shot=%d travel=%.3f contact=%s",self.life,pin.shot,pin.travel,
        surface and GameEntityContextRequestBus.Broadcast.GetEntityName(surface) or "clear"))
end

function Weir:FirePin()
    if self.lineCooldown>0 or not self.kit or not self.kit.pin or self.kit.active~=self.kit.pin then return end
    local view=TransformBus.Event.GetWorldTM(self.eye)
    local eye,forward=view:GetTranslation(),view:GetBasisY():GetNormalized()
    local aim=self:TraceFromEye(eye,forward,pinRange)
    if not aim then return end
    local mount=TransformBus.Event.GetWorldTM(self.entityId)
    local muzzle=mount:GetTranslation()+mount:GetBasisX()*.223+mount:GetBasisY()*.740-mount:GetBasisZ()*.139
    local offset=muzzle-eye
    local guard,obstruction=self:TraceFromEye(eye,offset:GetNormalized(),offset:GetLength())
    if not guard then return end
    -- If the crosshair rests on a surface closer than the tip, launch on the
    -- sightline so the point can reach it without travelling backwards.
    local origin=muzzle
    if (aim-muzzle):Dot(forward)<=0 then origin=eye end
    local delta=aim-origin
    self.lineCooldown=pinRecovery
    self.grip:Fire()
    self.shots=self.shots+1
    local pin={shot=self.shots,position=origin,direction=delta:GetLength()>.001 and delta:GetNormalized() or forward,travel=0}
    Debug.Log(string.format("WEIR_PIN_FIRE life=%d shot=%d",self.life,pin.shot))
    if obstruction then self:EndPin(pin,guard,obstruction);return end
    self.pins[#self.pins+1]=pin
end

function Weir:AdvancePins(dt)
    for i=#self.pins,1,-1 do
        local pin=self.pins[i]
        local remaining=pinRange-pin.travel
        local step=math.min(remaining,pinSpeed*dt)
        if step>0 then
            local point,surface=self:TraceFromEye(pin.position,pin.direction,step)
            if point then
                pin.travel=pin.travel+(surface and (point-pin.position):GetLength() or step)
                if surface or step==remaining then
                    self:EndPin(pin,point,surface)
                    table.remove(self.pins,i)
                else
                    pin.position=point
                    DebugDrawRequestBus.Broadcast.DrawSphereAtLocation(point,.045,pinColor,0)
                end
            end
        end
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
    self:AdvancePins(dt)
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
    if self.kit and self.kit.active then
        local switch=self.kit.pin and self.kit.pin.equipped and self.kit.railgun.equipped
        lines[#lines+1]=self.kit.active.name..(switch and "  /  Q SWITCH" or "")
    end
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
    self.switch:Disconnect()
    self.collect:Disconnect()
    self.reset:Disconnect()
end
return Weir
