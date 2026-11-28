-- Local presentation only. Ground distance drives the stride so a blocked player
-- can hold forward without cycling the equipment. The eye and aiming ray stay still.
local RailPose = {}
RailPose.__index = RailPose

function RailPose.new()
    return setmetatable({ phase=0, weight=0, kick=0, settle=0 }, RailPose)
end

function RailPose:Fire()
    self.kick = 0.036
end

function RailPose:Step(position, grounded, dt)
    local last = self.previous
    self.previous = position
    if not last or dt <= 0 or dt > 0.2 then
        self.weight, self.settle, self.kick = 0, 0, 0
        self.grounded = grounded
        return Vector3(0,0,0)
    end
    local dx, dy = position.x-last.x, position.y-last.y
    local distance = math.sqrt(dx*dx + dy*dy)
    local moving = grounded and distance > 0.12*dt and distance < 16*dt
    local target = 0
    if moving then
        self.phase = (self.phase + distance*2.5) % (2*math.pi)
        target = math.min(1, distance/(dt*5))
    end
    self.weight = self.weight + (target-self.weight)*(1-math.exp(-12*dt))
    if grounded and self.grounded == false then self.settle = 0.009 end
    self.grounded = grounded
    local x = 0.006*math.sin(self.phase)*self.weight
    local z = 0.004*math.cos(2*self.phase)*self.weight - self.settle
    local offset = Vector3(x, -self.kick, z)
    self.settle = self.settle*math.exp(-13*dt)
    self.kick = self.kick*math.exp(-18*dt)
    return offset
end

return RailPose
