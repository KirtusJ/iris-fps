local Weir = { Properties = {} }

-- Scanner targets are deliberately short-range. Both are on exposed posts.
local relays = { Vector3(-2.8, -2.4, 4.0), Vector3(2.8, 17, 4.25) }
local pads = { Vector3(0, -10, 2.4), Vector3(6, -1.2, 0), Vector3(1.3, 10, 2.4) }
local white, cyan, violet = Color(1, 1, 1, 1), Color(0.3, 0.88, 1, 1), Color(0.8, 0.4, 1, 1)

function Weir:Notice(text)
    self.notice, self.noticeTime = text, 2.2
    Debug.Log("Weir | " .. text)
end

function Weir:Restart()
    self.stage, self.charge, self.quiet, self.onPad = 1, 1, false, false
    self:Notice("Follow the causeway. Scan both marked relays, then reach the crown.")
end

function Weir:OnActivate()
    self.eye = TransformBus.Event.GetParentId(self.entityId)
    self.body = TransformBus.Event.GetParentId(self.eye)
    self.pulseListener = { OnPressed = function() self:Pulse() end }
    self.resetListener = { OnPressed = function() self:Restart() end }
    self.pulse = InputEventNotificationBus.Connect(self.pulseListener, InputEventNotificationId("Pulse"))
    self.reset = InputEventNotificationBus.Connect(self.resetListener, InputEventNotificationId("Reset"))
    self:Restart()
    self.tick = TickBus.Connect(self)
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
    local p = CharacterControllerRequestBus.Event.GetBasePosition(self.body)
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
    local target = relays[self.stage]
    if target then DebugDrawRequestBus.Broadcast.DrawTextAtLocation(target + Vector3(0,0,0.7), "RELAY " .. self.stage, violet, 0) end
    local objective = self.stage <= 2 and ("RELAY " .. self.stage .. "/2") or "CROWN"
    local status = self.stage == 4 and "WEIR OPEN   R RESTART" or (objective .. "  E PULSE  " .. self.charge .. "/1")
    local hint = self.noticeTime > 0 and self.notice or
        (p.z < 1.5 and "East steps lead back up." or "Blue pads refill. West overlook optional.")
    -- The stock DebugDraw overlay uses a fixed font size and left margin.
    local lines = {status, ""}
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
    self.reset:Disconnect()
end
return Weir
