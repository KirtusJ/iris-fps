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

local function piece(rack, name, joint)
    local mesh = child(rack, name)
    if mesh and joint then
        return {mesh=mesh, joint=joint, display=TransformBus.Event.GetLocalTM(mesh)}
    end
end

local function showHand(hand, visible)
    for _, mesh in ipairs(hand) do RenderMeshComponentRequestBus.Event.SetVisibility(mesh, visible) end
end

function Kit.new(body, mount)
    local level = TransformBus.Event.GetParentId(body)
    local rail = child(level, "Railgun rack")
    local armor = child(level, "Armor rack")
    local rig = child(body, "Iris body")
    local gun = piece(rail, "Field railgun", mount)
    local left = piece(armor, "Left field greave", child(child(rig, "Left hip"), "Left knee"))
    local right = piece(armor, "Right field greave", child(child(rig, "Right hip"), "Right knee"))
    if not (gun and left and right) then return nil end
    local hand = {}
    for _, name in ipairs({"Grip knuckles", "Gauntlet cuff", "Armored forearm", "Forearm plate"}) do
        local id = child(mount, name)
        if not id then return nil end
        hand[#hand+1] = id
    end
    showHand(hand, false)
    local railgun = {name="RAILGUN", rack=rail, pieces={gun}}
    local greaves = {name="FIELD GREAVES", rack=armor, pieces={left,right}}
    return setmetatable({items={railgun,greaves}, railgun=railgun, greaves=greaves, hand=hand}, Kit)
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
    for _, part in ipairs(item.pieces) do
        TransformBus.Event.SetParentRelative(part.mesh, part.joint)
        TransformBus.Event.SetLocalTranslation(part.mesh, Vector3(0,0,0))
        TransformBus.Event.SetLocalRotationQuaternion(part.mesh, Quaternion.CreateRotationZ(0))
    end
    item.equipped = true
    if item == self.railgun then showHand(self.hand, true) end
end

function Kit:Reset()
    for _, item in ipairs(self.items) do
        if item.equipped then
            for _, part in ipairs(item.pieces) do
                TransformBus.Event.SetParentRelative(part.mesh, item.rack)
                TransformBus.Event.SetLocalTM(part.mesh, part.display)
            end
            item.equipped = false
        end
    end
    showHand(self.hand, false)
end

return Kit
