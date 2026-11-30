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
    suit.regions, suit.legs, suit.torsoMeshes = regions, legs, {}
    local cuirass = child(suit.mesh, "Cuirass")
    suit.helmetMeshes = TransformBus.Event.GetChildren(child(suit.mesh, "Helmet"))
    suit.collar = child(cuirass, "Cuirass collar")
    suit.gunArmMeshes = TransformBus.Event.GetChildren(child(suit.mesh, "Right lower arm"))
    if not suit.collar then return nil end
    for _, region in ipairs({cuirass, child(suit.mesh, "Waist")}) do
        local meshes = TransformBus.Event.GetChildren(region)
        for i = 1, #meshes do
            local id = meshes[i]
            suit.torsoMeshes[#suit.torsoMeshes+1] = {id=id, rest=TransformBus.Event.GetLocalTranslation(id)}
        end
    end
    showMeshes(hand, false)
    return setmetatable({items={gun,suit}, railgun=gun, armor=suit, hand=hand}, Kit)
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

function Kit:Collect(item)
    if not item or item.equipped then return end
    TransformBus.Event.SetParentRelative(item.mesh, item.joint)
    TransformBus.Event.SetLocalTranslation(item.mesh, Vector3(0,0,0))
    TransformBus.Event.SetLocalRotationQuaternion(item.mesh, Quaternion.CreateRotationZ(0))
    item.equipped = true
    if item == self.railgun then showMeshes(self.hand, true) end
    if item == self.armor then
        showMeshes(self.armor.helmetMeshes, false)
        RenderMeshComponentRequestBus.Event.SetVisibility(self.armor.collar, false)
        -- Give the eye room above the jacket when looking steeply downhill.
        -- Only the owner's visual plates move. Hitboxes stay on the rig.
        for _, plate in ipairs(self.armor.torsoMeshes) do
            TransformBus.Event.SetLocalTranslation(plate.id, plate.rest + Vector3(0,-0.07,0))
        end
        self:UpdatePose()
    end
    -- The railgun already draws the firing forearm at the grip.
    if self.armor.equipped and self.railgun.equipped then showMeshes(self.armor.gunArmMeshes, false) end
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
        for _, plate in ipairs(self.armor.torsoMeshes) do TransformBus.Event.SetLocalTranslation(plate.id, plate.rest) end
    end
    for _, item in ipairs(self.items) do
        if item.equipped then
            TransformBus.Event.SetParentRelative(item.mesh, item.rack)
            TransformBus.Event.SetLocalTM(item.mesh, item.display)
            item.equipped = false
        end
    end
    for _, leg in ipairs(self.armor.legs) do
        TransformBus.Event.SetLocalRotationQuaternion(leg.shell, Quaternion.CreateRotationZ(0))
    end
    showMeshes(self.armor.helmetMeshes, true)
    RenderMeshComponentRequestBus.Event.SetVisibility(self.armor.collar, true)
    showMeshes(self.armor.gunArmMeshes, true)
    showMeshes(self.hand, false)
end

return Kit
