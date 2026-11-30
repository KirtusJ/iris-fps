local Walk = { Properties = {} }

local speed = 5.0
local airAcceleration = 10.0
local airBraking = 18.0
local gravity = 13.0
local jumpSpeed = 5.6
local jumpWindow = 0.12
local hopGain, straightLimit, hopLimit = 0.4, 6.2, 7.4
local sideComponentLimit = 2.4
local mouseRate = 0.0025
local keyTurnRate = math.rad(95)

function Walk:Bind(name, pressed, released, held)
    local listener = { OnPressed = pressed, OnHeld = held, OnReleased = released }
    local connection = InputEventNotificationBus.Connect(listener, InputEventNotificationId(name))
    table.insert(self.inputs, { listener = listener, connection = connection })
end

function Walk:Reset()
    local previous = CharacterControllerRequestBus.Event.GetBasePosition(self.body)
    Debug.Log(string.format("Room reset from %.2f %.2f %.2f", previous.x, previous.y, previous.z))
    local point = self.spawn
    self.yaw = 0

    self.pitch = 0
    self.vertical = 0
    self.velocityX, self.velocityY = 0, 0
    self.steerYaw = nil
    self.jumpBuffer, self.landingWindow, self.inJump = 0, 0, false
    CharacterControllerRequestBus.Event.SetBasePosition(self.body, point)
end

function Walk:OnActivate()
    self.body = TransformBus.Event.GetParentId(self.entityId)
    self.spawn = TransformBus.Event.GetWorldTranslation(self.body)
    self.inputs = {}
    self.down = {}
    self.yaw, self.pitch, self.vertical = 0, 0, 0
    self.velocityX, self.velocityY = 0, 0
    self.steerYaw = nil
    self.jumpBuffer, self.landingWindow, self.inJump = 0, 0, false
    for _, name in ipairs({ "Forward", "Back", "Left", "Right" }) do
        self:Bind(name, function()
            if self.down[name] ~= 1 then
                self.down[name] = 1
                self.steerYaw = self.yaw
            end
        end, function() self.down[name] = 0 end)
    end
    for _, name in ipairs({ "LookLeft", "LookRight", "LookUp", "LookDown", "Brake" }) do
        self:Bind(name, function() self.down[name] = 1 end, function() self.down[name] = 0 end)
    end
    local mouseX = function(_, pixels) self.yaw = self.yaw - pixels * mouseRate end
    local mouseY = function(_, pixels) self.pitch = self.pitch - pixels * mouseRate end
    self:Bind("MouseX", mouseX, nil, mouseX)
    self:Bind("MouseY", mouseY, nil, mouseY)
    self:Bind("Jump", function() self.jumpBuffer = jumpWindow end)
    self:Bind("Reset", function() self:Reset() end)

    self.tick = TickBus.Connect(self)
    Debug.Log("Iris | Spillway traversal ready")
end

function Walk:OnTick(dt)
    local function axis(positive, negative)
        return (self.down[positive] or 0) - (self.down[negative] or 0)
    end
    local elapsed = dt
    dt = math.min(dt, 0.1)
    self.yaw = self.yaw + keyTurnRate * dt * axis("LookLeft", "LookRight")
    self.pitch = math.max(-1.45, math.min(1.45, self.pitch + keyTurnRate * dt * axis("LookUp", "LookDown")))
    local rotation = Quaternion.CreateRotationZ(self.yaw) * Quaternion.CreateRotationX(self.pitch)
    TransformBus.Event.SetLocalRotationQuaternion(self.entityId, rotation)

    local forward, right = axis("Forward", "Back"), axis("Right", "Left")
    local scale = speed / math.max(1, math.sqrt(forward * forward + right * right))
    local grounded = CharacterGameplayRequestBus.Event.IsOnGround(self.body)
    if grounded and self.vertical <= 0 then
        local cos, sin = math.cos(self.yaw), math.sin(self.yaw)
        local wishX, wishY = (right * cos - forward * sin) * scale, (forward * cos + right * sin) * scale
        if self.inJump then
            local actual = CharacterControllerRequestBus.Event.GetVelocity(self.body)
            self.landX, self.landY = actual.x, actual.y
            self.landingWindow, self.inJump = jumpWindow, false
        end
        self.velocityX, self.velocityY = wishX, wishY
        if self.landingWindow > 0 then
            local carry = math.sqrt(self.landX*self.landX + self.landY*self.landY)
            local alignment = self.landX*wishX + self.landY*wishY
            local aligned = alignment >= 0.85*carry*speed
            if carry >= 0.9*speed and alignment >= -0.15*carry*speed and self.down.Brake ~= 1 then
                local pace = math.min(hopLimit, carry)
                if aligned and self.jumpBuffer > 0 then
                    pace = math.max(pace, math.min(straightLimit, carry + hopGain))
                end
                self.velocityX, self.velocityY = self.landX*pace/carry, self.landY*pace/carry
            else
                self.landingWindow = 0
            end
        end
        if self.jumpBuffer <= 0 or forward ~= 0 or right == 0 or self.landingWindow <= 0 then
            self.steerYaw = nil
        end
        self.vertical = 0
        if self.jumpBuffer > 0 then
            self.vertical, self.inJump = jumpSpeed, true
            self.jumpBuffer, self.landingWindow = 0, 0
        end
    else
        self.vertical = self.vertical - gravity * dt
        -- Takeoff keys do not engage air steering. A fresh side strafe can
        -- rotate with the view while a forward correction holds its heading.
        local braking = self.down.Brake == 1
        if braking or (forward == 0 and right == 0) then
            self.steerYaw = nil
        end
        if self.steerYaw and forward == 0 and right ~= 0 then
            local sideX, sideY = right * math.cos(self.yaw), right * math.sin(self.yaw)
            local component = self.velocityX * sideX + self.velocityY * sideY
            local impulse = math.max(0, math.min(airAcceleration * dt, sideComponentLimit - component))
            self.velocityX = self.velocityX + impulse * sideX
            self.velocityY = self.velocityY + impulse * sideY
            local pace = math.sqrt(self.velocityX^2 + self.velocityY^2)
            if pace > hopLimit then
                self.velocityX, self.velocityY = self.velocityX * hopLimit / pace, self.velocityY * hopLimit / pace
            end
        elseif braking or self.steerYaw then
            local targetX, targetY = 0, 0
            if not braking then
                local cos, sin = math.cos(self.steerYaw), math.sin(self.steerYaw)
                local pace = math.max(speed, math.sqrt(self.velocityX^2 + self.velocityY^2))
                local steerScale = scale * pace / speed
                targetX = (right * cos - forward * sin) * steerScale
                targetY = (forward * cos + right * sin) * steerScale
            end
            local dx, dy = targetX - self.velocityX, targetY - self.velocityY
            local distance = math.sqrt(dx * dx + dy * dy)
            local step = (braking and airBraking or airAcceleration) * dt
            if distance <= step then
                self.velocityX, self.velocityY = targetX, targetY
            else
                self.velocityX = self.velocityX + dx * step / distance
                self.velocityY = self.velocityY + dy * step / distance
            end
        end
    end
    self.jumpBuffer = math.max(0, self.jumpBuffer - elapsed)
    self.landingWindow = math.max(0, self.landingWindow - elapsed)
    local velocity = Vector3(self.velocityX, self.velocityY, self.vertical)
    CharacterControllerRequestBus.Event.AddVelocityForTick(self.body, velocity)
end

function Walk:OnDeactivate()
    self.tick:Disconnect()
    for _, input in ipairs(self.inputs) do input.connection:Disconnect() end
end

return Walk
