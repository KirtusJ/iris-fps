local Body = { Properties = {} }

local function child(parent, name)
    local children = TransformBus.Event.GetChildren(parent)
    for i = 1, #children do
        if GameEntityContextRequestBus.Broadcast.GetEntityName(children[i]) == name then return children[i] end
    end
end

function Body:OnActivate()
    self.player = TransformBus.Event.GetParentId(self.entityId)
    self.stride, self.swing, self.tuck = 0, 0, 0
    self.tick = TickBus.Connect(self)
end

function Body:OnTick(dt)
    if not self.legs then
        self.eye = child(self.player, "Eye")
        if not self.eye then return end
        local left, right = child(self.entityId, "Left hip"), child(self.entityId, "Right hip")
        if not left or not right then return end
        local lk, rk = child(left, "Left knee"), child(right, "Right knee")
        if not lk or not rk then return end
        self.legs = {{hip=left, knee=lk, side=-1}, {hip=right, knee=rk, side=1}}
    end

    local facing = TransformBus.Event.GetWorldTM(self.eye):GetBasisY()
    local yaw = math.atan(-facing.x, facing.y)
    TransformBus.Event.SetWorldRotationQuaternion(self.entityId, Quaternion.CreateRotationZ(yaw))

    local p = CharacterControllerRequestBus.Event.GetBasePosition(self.player)
    local dp = p - (self.last or p)
    self.last = p
    local distance = math.sqrt(dp.x*dp.x + dp.y*dp.y)
    local ground = CharacterGameplayRequestBus.Event.IsOnGround(self.player)
    if distance > 1.5 then
        self.stride, self.swing, self.tuck = 0, 0, 0
        distance = 0
    end
    local blend = 1 - math.exp(-14 * dt)
    local drive = ground and math.min(1, distance / math.max(0.001, 4 * dt)) or 0
    self.swing = self.swing + (drive - self.swing) * blend
    self.tuck = self.tuck + ((ground and 0 or 1) - self.tuck) * blend
    if ground and distance > 0.0001 then
        self.stride = (self.stride + distance * 2 * math.pi / 2.5) % (2 * math.pi)
        self.forward = (dp.y * math.cos(yaw) - dp.x * math.sin(yaw)) / distance
        self.lateral = (dp.x * math.cos(yaw) + dp.y * math.sin(yaw)) / distance
    end

    for _, leg in ipairs(self.legs) do
        local phase = math.sin(self.stride) * leg.side
        local step = self.swing * phase
        local hip = step * (self.forward or 0) * 0.44 + self.tuck * (0.48 + leg.side * 0.10)
        local knee = -math.max(0, step) * 0.55 - self.tuck * 0.82
        local outward = -step * (self.lateral or 0) * 0.22
        TransformBus.Event.SetLocalRotationQuaternion(leg.hip, Quaternion.CreateRotationY(outward) * Quaternion.CreateRotationX(hip))
        TransformBus.Event.SetLocalRotationQuaternion(leg.knee, Quaternion.CreateRotationX(knee))
    end
end

function Body:OnDeactivate()
    self.tick:Disconnect()
end

return Body

