-- The rack and the equipped item use the same mesh entities.
local Kit = {}
Kit.__index = Kit

local function child(parent, name)
    if not parent then return nil end
    local children = TransformBus.Event.GetChildren(parent)
    for i = 1, #children do
        if GameEntityContextRequestBus.Broadcast.GetEntityName(children[i]) == name then return children[i] end
    end
end

local function rackItem(rack, name, joint, label)
    local mesh = child(rack, name)
    if mesh and joint then
        return {mesh=mesh, joint=joint, rack=rack, name=label, display=TransformBus.Event.GetLocalTM(mesh)}
    end
end

local function showMeshes(meshes, visible)
    for i = 1, #meshes do RenderMeshComponentRequestBus.Event.SetVisibility(meshes[i], visible) end
end

function Kit.new(body, mount)
    local level = TransformBus.Event.GetParentId(body)
    local rail = child(level, "Railgun rack")
    local armor = child(level, "Armor rack")
    local rig = child(body, "Iris body")
    local gun = rackItem(rail, "Field railgun", mount, "RAILGUN")
    local pin = rackItem(child(level,"Pin rack"), "Field pin", mount, "PIN GUN")
    local suit = rackItem(armor, "Field suit", rig, "FIELD SUIT")
    if not (gun and suit) then return nil end
    local regions, legs = {}, {}
    for _, name in ipairs({"Helmet", "Cuirass", "Waist", "Left upper arm", "Right upper arm",
                           "Left lower arm", "Right lower arm"}) do
        local region = child(suit.mesh, name)
        if not region then return nil end
        regions[#regions+1] = region
    end
    for _, side in ipairs({"Left", "Right"}) do
        local hip = child(suit.mesh, side .. " suit thigh")
        local knee = child(hip, side .. " suit shin")
        local foot = child(knee, side .. " suit boot")
        local bodyHip = child(rig, side .. " hip")
        local bodyKnee = child(bodyHip, side .. " knee")
        if not (hip and knee and foot and bodyHip and bodyKnee) then return nil end
        for _, id in ipairs({hip, knee, foot}) do regions[#regions+1] = id end
        legs[#legs+1] = {shell=hip, joint=bodyHip}
        legs[#legs+1] = {shell=knee, joint=bodyKnee}
    end
    local hand = {}
    for _, name in ipairs({"Grip knuckles", "Gauntlet cuff", "Armored forearm", "Forearm plate"}) do
        local id = child(mount, name)
        if not id then return nil end
        hand[#hand+1] = id
    end
    suit.regions, suit.legs, suit.waistMeshes = regions, legs, {}
    suit.cameraHidden = {}
    -- The close camera uses the weapon's grip and forearm when armed.
    for _, name in ipairs({"Helmet", "Cuirass", "Left upper arm", "Right upper arm", "Left lower arm", "Right lower arm"}) do
        local meshes = TransformBus.Event.GetChildren(child(suit.mesh, name))
        for i = 1, #meshes do suit.cameraHidden[#suit.cameraHidden+1] = meshes[i] end
    end
    -- Query-only kinematic bodies normally preserve their world pose on a
    -- parent move. These hitboxes must follow the suit from rack to wearer.
    local updateFromParent = 0 -- AZ::OnParentChangedBehavior::Update
    for _, region in ipairs(regions) do
        TransformBus.Event.SetOnParentChangedBehavior(region, updateFromParent)
    end
    local waist = TransformBus.Event.GetChildren(child(suit.mesh, "Waist"))
    for i = 1, #waist do
        local id = waist[i]
        suit.waistMeshes[#suit.waistMeshes+1] = {id=id, rest=TransformBus.Event.GetLocalTranslation(id)}
    end
    showMeshes(hand, false)
    local items={gun,suit}
    gun.parts=TransformBus.Event.GetChildren(gun.mesh)
    if pin then
        pin.parts=TransformBus.Event.GetChildren(pin.mesh)
        items[#items+1]=pin
    end
    return setmetatable({items=items, railgun=gun, pin=pin, armor=suit, hand=hand}, Kit)
end

function Kit:Reachable(feet, facing)
    for _, item in ipairs(self.items) do
        if not item.equipped then
            local d = TransformBus.Event.GetWorldTranslation(item.rack) - feet
            local distance = math.sqrt(d.x*d.x + d.y*d.y)
            if distance <= 1.85 and math.abs(d.z) <= 0.65
                and (distance < 0.1 or d.x*facing.x + d.y*facing.y >= 0.20*distance) then
                return item
            end
        end
    end
end

function Kit:Select(item)
    if not item or not item.parts or not item.equipped then return end
    if self.active then showMeshes(self.active.parts,false) end
    showMeshes(item.parts,true)
    self.active=item
    showMeshes(self.hand,true)
    return item
end

function Kit:Switch()
    if not self.pin or not self.pin.equipped or not self.railgun.equipped then return end
    return self:Select(self.active==self.pin and self.railgun or self.pin)
end

function Kit:Collect(item)
    if not item or item.equipped then return end
    TransformBus.Event.SetParentRelative(item.mesh, item.joint)
    TransformBus.Event.SetLocalTranslation(item.mesh, Vector3(0,0,0))
    TransformBus.Event.SetLocalRotationQuaternion(item.mesh, Quaternion.CreateRotationZ(0))
    item.equipped = true
    if item.parts then self:Select(item) end
    if item == self.armor then
        showMeshes(self.armor.cameraHidden, false)
        RenderMeshComponentRequestBus.Event.SetVisibility(item.joint, false)
        -- Recess the visible belt when the owner looks down through the jacket.
        for _, plate in ipairs(self.armor.waistMeshes) do
            TransformBus.Event.SetLocalTranslation(plate.id, plate.rest + Vector3(0,-0.07,0))
        end
        self:UpdatePose()
    end
end

function Kit:UpdatePose()
    if not self.armor.equipped then return end
    for _, leg in ipairs(self.armor.legs) do
        TransformBus.Event.SetLocalRotationQuaternion(leg.shell, TransformBus.Event.GetLocalRotationQuaternion(leg.joint))
    end
end

function Kit:IsWornRegion(id)
    if self.armor.equipped then
        for _, region in ipairs(self.armor.regions) do
            if id == region then return true end
        end
    end
    return false
end

function Kit:Reset()
    if self.armor.equipped then
        for _, plate in ipairs(self.armor.waistMeshes) do TransformBus.Event.SetLocalTranslation(plate.id, plate.rest) end
    end
    for _, item in ipairs(self.items) do
        if item.equipped then
            TransformBus.Event.SetParentRelative(item.mesh, item.rack)
            TransformBus.Event.SetLocalTM(item.mesh, item.display)
            if item.parts then showMeshes(item.parts,true) end
            item.equipped = false
        end
    end
    for _, leg in ipairs(self.armor.legs) do
        TransformBus.Event.SetLocalRotationQuaternion(leg.shell, Quaternion.CreateRotationZ(0))
    end
    showMeshes(self.armor.cameraHidden, true)
    RenderMeshComponentRequestBus.Event.SetVisibility(self.armor.joint, true)
    self.active=nil
    showMeshes(self.hand, false)
end

return Kit
