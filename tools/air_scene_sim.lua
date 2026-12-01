-- Engine-free run of the shipped Scripts/walk.lua with tools/air_scene_probe.test
-- appended, as tools/air_scene.py prepare would append it, on a flat kinematic
-- floor. It checks that the probe, the controller and tools/air_scene.py check
-- still agree. It is NOT a PhysX result; the live test remains the physics evidence.
-- Usage from the project root: lua5.4 tools/air_scene_sim.lua > sim.log
local listeners = {}
local position = {x=0, y=-10, z=0.05}
local floor = 0.05
local pending = {x=0, y=0, z=0}
local yawState = 0

local V = {}
V.__index = V
V.__add = function(a,b) return Vector3(a.x+b.x,a.y+b.y,a.z+b.z) end
V.__sub = function(a,b) return Vector3(a.x-b.x,a.y-b.y,a.z-b.z) end
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z}, V) end
local Q = {}
Q.__mul = function(a,b) return {yaw=a.yaw or 0, pitch=b.pitch or 0} end
Quaternion = {CreateRotationZ=function(y) return setmetatable({yaw=y},Q) end,
              CreateRotationX=function(p) return setmetatable({pitch=p},Q) end}
local view = {yaw=0, pitch=0}
TransformBus = {Event = {
  GetParentId=function() return 1 end,
  GetWorldTranslation=function() return Vector3(position.x,position.y,position.z) end,
  SetLocalRotationQuaternion=function(_, q) view = q end,
  GetWorldTM=function() return {GetBasisY=function() return Vector3(-math.sin(view.yaw), math.cos(view.yaw), 0) end} end,
}}
CharacterControllerRequestBus = {Event = {
  GetBasePosition=function() return Vector3(position.x,position.y,position.z) end,
  SetBasePosition=function(_, p) position = {x=p.x,y=p.y,z=p.z} end,
  AddVelocityForTick=function(_, v) pending = v end,
}}
CharacterGameplayRequestBus = {Event = {IsOnGround=function() return position.z <= floor + 1e-6 end}}
Debug = {Log=function(s) print("[Game] " .. s) end}
TickBus = {Connect=function() return {Disconnect=function() end} end}
InputEventNotificationId = function(n) return n end
InputEventNotificationBus = {
  Connect=function(l, name) listeners[name] = l; return {Disconnect=function() end} end,
  Event = {
    OnPressed=function(name, v) local l = listeners[name]; if l and l.OnPressed then l.OnPressed(l, v) end end,
    OnReleased=function(name, v) local l = listeners[name]; if l and l.OnReleased then l.OnReleased(l, v) end end,
  }}

local src = io.open("Scripts/walk.lua"):read("a"):gsub("%s*return Walk%s*$", "")
local probe = io.open("tools/air_scene_probe.test"):read("a")
local Walk = load(src .. "\n" .. probe .. "\nreturn Walk")()
print("[Game] Loading root spawnable (kinematic stand-in, not PhysX)")
local walk = setmetatable({entityId=2}, {__index=Walk})
walk:OnActivate()
local dt = 1/60
for _ = 1, 60*60 do
  walk:OnTick(dt)
  position.x = position.x + pending.x*dt
  position.y = position.y + pending.y*dt
  position.z = math.max(floor, position.z + pending.z*dt)
  if walk.sceneTest and walk.sceneTest.phase == "done" then break end
end
