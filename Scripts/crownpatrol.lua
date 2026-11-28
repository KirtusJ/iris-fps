local Patrol = { Properties = {} }
local travel, speed = 5.8, 2.2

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
    self.distance = (self.distance + speed * dt) % (2 * travel)
    local offset = math.min(self.distance, 2 * travel - self.distance)
    local target = Transform.CreateTranslation(self.start - Vector3(offset, 0, 0))
    RigidBodyRequestBus.Event.SetKinematicTarget(self.entityId, target)
end

function Patrol:OnDeactivate()
    self.tick:Disconnect()
    self.reset:Disconnect()
end

return Patrol

