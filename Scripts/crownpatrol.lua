local Patrol = { Properties = { Travel = 5.8, Speed = 2.2 } }

function Patrol:OnActivate()
    self.start = TransformBus.Event.GetWorldTranslation(self.entityId)
    self.distance = 0
    self.reset = InputEventNotificationBus.Connect(self, InputEventNotificationId("Reset"))
    self.tick = TickBus.Connect(self)
end

function Patrol:OnPressed()
    self.distance = 0
end

function Patrol:OnTick(dt)
    local span = self.Properties.Travel
    if span <= 0 then return end
    self.distance = (self.distance + self.Properties.Speed * dt) % (2 * span)
    local offset = math.min(self.distance, 2 * span - self.distance)
    local target = Transform.CreateTranslation(self.start - Vector3(offset, 0, 0))
    RigidBodyRequestBus.Event.SetKinematicTarget(self.entityId, target)
end

function Patrol:OnDeactivate()
    self.tick:Disconnect()
    self.reset:Disconnect()
end

return Patrol

