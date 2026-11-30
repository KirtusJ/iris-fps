"""Check the authored O3DE prefab, including its actual collision and asset references."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct
import uuid
import zlib
from xml.etree import ElementTree

ROOT = Path(__file__).resolve().parents[1]


def read(path):
    return json.loads(path.read_text())


def components(entity):
    return entity["Components"].values()


def one(entity, suffix):
    match, = (c for c in components(entity) if c["$type"].endswith(suffix))
    return match


def source_reference(reference, source, sub_id=0):
    digest = hashlib.sha1(source.lower().encode()).digest()[:16]
    assert uuid.UUID(reference["assetId"]["guid"]) == uuid.UUID(bytes=digest, version=5)
    assert reference["assetId"].get("subId", 0) == sub_id
    assert (ROOT / (source[0].upper() + source[1:])).is_file(), source


def cooked_bounds(path):
    # O3DE's binary ObjectStream stores the model AABB as two named Vector3s.
    # Check the engine-space product: the source glTF itself is Y-up.
    model = path.read_bytes()
    vector3 = uuid.UUID("8379eb7d-01fa-4538-b64b-a6543b4be73d").bytes
    bounds = []
    for name in (b"min", b"max"):
        field = struct.pack(">I", zlib.crc32(name)) + vector3 + bytes([12])
        assert model.count(field) == 1, f"Expected one {name!r} Vector3 in {path}"
        bounds.append(struct.unpack_from(">fff", model, model.index(field) + len(field)))
    return bounds


def check_cooked_placeholder(path):
    bounds = cooked_bounds(path)
    (xmin, ymin, zmin), (xmax, ymax, zmax) = bounds
    assert 0 <= zmin < 0.06 and 1.70 < zmax <= 1.78, f"Expected upright foot-origin mesh: {bounds}"
    assert all(-0.32 <= lo < 0 < hi <= 0.32 for lo, hi in ((xmin, xmax), (ymin, ymax)))


def check_deck_joins(entries, joins):
    """Walkable boxes must meet at a shared edge in both the mesh and PhysX."""
    bounds = {}
    for name in {name for a, b, _ in joins for name in (a, b)}:
        deck, mesh = entries[name], entries[name + " mesh"]
        transform = one(deck, " TransformComponent")
        assert transform["Parent Entity"] == "ContainerEntity"
        position = transform["Transform Data"]["Translate"]
        size = one(deck, "EditorColliderComponent")["ShapeConfiguration"]["Box"]["Configuration"]
        child = one(mesh, " TransformComponent")
        assert child["Parent Entity"] == deck["Id"] and child["Transform Data"] == {"Translate": [0, 0, 0]}
        assert one(mesh, " EditorNonUniformScaleComponent")["NonUniformScale"] == size
        bounds[name] = [(c - s / 2, c + s / 2) for c, s in zip(position, size)]
    for before, after, axis in joins:
        a, b = bounds[before], bounds[after]
        lateral = 1 - axis
        width = min(a[lateral][1], b[lateral][1]) - max(a[lateral][0], b[lateral][0])
        assert math.isclose(a[axis][1], b[axis][0], abs_tol=1e-5), (before, after, "gap or overlap")
        assert width >= 0.7 and math.isclose(a[2][1], b[2][1], abs_tol=1e-5), (before, after, "crossing")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", choices=["pc", "linux"], help="also check the processed asset products")
    args = parser.parse_args()
    path = ROOT / "Levels/Spillway/Spillway.prefab"
    prefab = read(path)
    tree = prefab["Entities"]
    assert (ROOT / "autoexec.cfg").read_text().split() == ["LoadLevel", "weir"]
    district = read(ROOT / "Levels/Weir/Weir.prefab")
    district_names = {e["Name"] for e in district["Entities"].values()}
    assert {"Expedition instruments", "Scanner grip", "South proxy", "North proxy", "West quiet bay",
            "Recovery step 10", "Launch recharge pad", "Lower recharge pad", "Upper recharge pad",
            "Terminal crown"} <= district_names
    names = {entry["Name"]: entry for entry in tree.values()}
    assert len(names) == len(tree)
    parent = lambda e: one(e, " TransformComponent")["Parent Entity"]
    position = lambda e: one(e, " TransformComponent")["Transform Data"]["Translate"]
    expedition = {e["Name"]: e for e in district["Entities"].values()}
    check_deck_joins(expedition, [
        ("Recovery step 10", "Return landing", 1), ("Receiving walk", "Return landing", 0),
        ("North causeway", "Return landing", 0), ("Receiving walk", "North causeway", 1),
        ("West quiet bay", "West connecting step", 0), ("West connecting step", "North causeway", 0),
        ("North causeway", "Terminal dais", 1),
    ])
    check_deck_joins(names, [("Recovery tread 10", "Recovery landing", 1), ("Receiving ledge", "Recovery landing", 0)])
    for stand_in, platform in (("Overlook placeholder", "West quiet bay"), ("Crown placeholder", "Terminal dais")):
        body, mesh = expedition[stand_in], expedition[stand_in + " mesh"]
        shape = one(body, "EditorColliderComponent")["ShapeConfiguration"]["Capsule"]
        if stand_in == "Crown placeholder":
            assert one(body, "EditorRigidBodyComponent")["Configuration"]["Kinematic"]
            source_reference(one(body, "ScriptEditorComponent")["ScriptAsset"], "scripts/crownpatrol.lua", 1)
        else:
            assert one(body, "EditorStaticRigidBodyComponent")
        assert parent(mesh) == body["Id"] and position(mesh) == [0, 0, -shape["Height"] / 2]
        deck = expedition[platform]
        size = one(deck, "EditorColliderComponent")["ShapeConfiguration"]["Box"]["Configuration"]
        x, y, z = position(body)
        dx, dy, dz = position(deck)
        assert abs(x-dx) + shape["Radius"] < size[0]/2 and abs(y-dy) + shape["Radius"] < size[1]/2
        assert math.isclose(z - shape["Height"]/2, dz + size[2]/2)
        renderer = one(mesh, "EditorMeshComponent")["Controller"]["Configuration"]
        source_reference(renderer["ModelAsset"], "objects/courtpeer.gltf", 275130420)
        assert renderer["QualityDecayRate"] == 0.06
        slots = one(mesh, "EditorMaterialComponent")["Controller"]["Configuration"]["materials"]
        assert len(slots) == 2
        for slot in slots:
            material = slot["Value"]["MaterialAsset"]
            source_reference(material, material["assetHint"].replace(".azmaterial", ".material"))
    mount = expedition["Expedition instruments"]
    rig = expedition["Iris body"]
    assert parent(rig) == expedition["Player"]["Id"]
    source_reference(one(rig, "ScriptEditorComponent")["ScriptAsset"], "scripts/irisbody.lua", 1)
    for side in ("Left", "Right"):
        joint = rig
        for part in ("hip", "knee", "boot"):
            child = expedition[f"{side} {part}"]
            assert parent(child) == joint["Id"] and not any("Collider" in c["$type"] for c in components(child))
            assert one(child, "EditorMeshComponent")
            joint = child
    assert parent(mount) == expedition["Eye"]["Id"]
    gun = expedition["Field railgun"]
    assert parent(gun) == expedition["Railgun rack"]["Id"]
    pin = expedition["Field pin"]
    assert parent(pin) == expedition["Pin rack"]["Id"]
    for name in ("Pin grip","Pin housing","Pin white spine","Pin stem","Pin tip"):
        part = expedition[name]
        assert parent(part) == pin["Id"] and one(part,"EditorMeshComponent")
        assert not any("Collider" in c["$type"] for c in components(part))
    assert parent(expedition["Armored forearm"]) == mount["Id"]
    suit = expedition["Field suit"]
    assert parent(suit) == expedition["Armor rack"]["Id"]
    filters = read(ROOT / "Registry/iris_collision.setreg")["Amazon"]["Gems"]["PhysX5"]["PhysXSystemConfiguration"]["CollisionConfig"]
    movement, = (g for g in filters["Groups"]["GroupPresets"] if g["Name"] == "Player movement")
    controller = one(expedition["Player"], "EditorCharacterControllerComponent")["Configuration"]
    assert controller["CollisionGroupId"] == movement["Id"]
    armor_layer = filters["Layers"]["LayerNames"].index("Suit hitbox")
    assert movement["Group"]["Mask"] & 1 and not (movement["Group"]["Mask"] & (1 << armor_layer))
    armor_regions = ["Helmet", "Cuirass", "Waist"]
    for side in ("Left", "Right"):
        armor_regions.extend(side + " " + part for part in ("upper arm", "lower arm", "suit thigh", "suit shin", "suit boot"))
    for region in armor_regions:
        entity = expedition[region]
        joint = suit if "suit shin" not in region and "suit boot" not in region else expedition[
            region.replace("shin", "thigh") if "shin" in region else region.replace("boot", "shin")]
        assert parent(entity) == joint["Id"]
        collider = one(entity, "EditorColliderComponent")["ColliderConfiguration"]
        assert collider["InSceneQueries"] and not collider["Simulated"] and collider["ColliderTag"] == region
        assert collider["CollisionLayer"]["Index"] == armor_layer
        assert one(entity, "EditorRigidBodyComponent")["Configuration"]["Kinematic"]
    for part in ("Heavy line breech", "Heavy line inner runner", "Heavy line outer runner"):
        entity = expedition[part]
        assert parent(entity) == gun["Id"]
        assert one(entity, "EditorMeshComponent")
        assert not any("Collider" in c["$type"] for c in components(entity))
    for key, entry in tree.items():
        assert key == entry["Id"]
        assert parent(entry) in tree or parent(entry) == prefab["ContainerEntity"]["Id"]
    assert parent(names["Eye"]) == names["Player"]["Id"]
    assert one(names["Eye"], " EditorCameraComponent")["Controller"]["Configuration"]["MakeActiveViewOnActivation"]
    source_reference(one(names["Eye"], "ScriptEditorComponent")["ScriptAsset"], "scripts/walk.lua", 1)
    input_ref = one(names["Eye"], "GenericComponentWrapper")["m_template"]["Input Event Bindings"]
    source_reference(input_ref, "input/walk.inputbindings")
    bindings = ElementTree.parse(ROOT / "Input/walk.inputbindings")
    actions = {item.get("value") for item in bindings.findall(".//*[@field='Event Name']")}
    line = next(group for group in bindings.findall(".//Class[@name='InputEventGroup']")
                if group.find("Class[@field='Event Name']").get("value") == "HeavyLine")
    assert line.find(".//Class[@field='Input Name']").get("value") == "mouse_button_left"
    collect = next(g for g in bindings.findall(".//Class[@name='InputEventGroup']") if g.find("Class[@field='Event Name']").get("value") == "Collect")
    assert collect.find(".//Class[@field='Input Name']").get("value") == "keyboard_key_alphanumeric_F"
    switch = next(g for g in bindings.findall(".//Class[@name='InputEventGroup']")
                  if g.find("Class[@field='Event Name']").get("value") == "SwitchWeapon")
    assert switch.find(".//Class[@field='Input Name']").get("value") == "keyboard_key_alphanumeric_Q"
    assert {"Forward", "Back", "Left", "Right", "Jump", "Reset", "MouseX", "MouseY"} <= actions
    brake = next(group for group in bindings.findall(".//Class[@name='InputEventGroup']")
                 if group.find("Class[@field='Event Name']").get("value") == "Brake")
    assert brake.find(".//Class[@field='Input Name']").get("value") == "keyboard_key_modifier_shift_l"
    boxes = {}
    for name, entry in names.items():
        if not any(c["$type"] == "EditorColliderComponent" for c in components(entry)):
            continue
        shape = one(entry, "EditorColliderComponent")["ShapeConfiguration"]["Box"]["Configuration"]
        assert all(length > 0 for length in shape)
        mesh = names[name + " mesh"]
        assert parent(mesh) == entry["Id"] and position(mesh) == [0, 0, 0]
        assert one(mesh, " EditorNonUniformScaleComponent")["NonUniformScale"] == shape
        material = one(mesh, "EditorMaterialComponent")["Controller"]["Configuration"]["materials"]["{}"]["MaterialAsset"]
        source_reference(material, material["assetHint"].replace(".azmaterial", ".material"))
        boxes[name] = (*position(entry), *shape)

    def top(name):
        _, _, z, _, _, h = boxes[name]
        return round(z + h/2, 4)

    def treads(prefix, count):
        heights = [top(f"{prefix} {i:02}") for i in range(1, count+1)]
        assert all(math.isclose(h-prev, 0.24, abs_tol=1e-4) for h, prev in zip(heights, [0]+heights))
        return heights[-1]

    if path.stem == "Spillway":
        departure, landing = boxes["Departure deck"], boxes["Receiving ledge"]
        gap = (landing[1]-landing[4]/2) - (departure[1]+departure[4]/2)
        assert math.isclose(gap, 2.0) and top("Departure deck") == top("Receiving ledge")
        assert top("Lower channel") < top("Departure deck")
        assert treads("Recovery tread", 10) == top("Recovery landing") == top("Receiving ledge")
        assert math.isclose(position(names["Player"])[2] - top("Departure deck"), 0.05)
    else:
        assert path.stem == "Crosscourt" and "SwapEnd" in actions
        for name, (x, y, z, w, d, h) in boxes.items():
            if name.startswith("North "):
                assert boxes["South " + name[6:]] == (-x, -y, z, w, d, h)
        assert treads("North gallery tread", 6) == top("North outer gallery")
        assert math.isclose(position(names["Player"])[2] - top("Court floor"), 0.05)
    if args.cache:
        cache = ROOT / "Cache" / args.cache
        level = path.stem.lower()
        products = [f"levels/{level}/{level}.spawnable", "scripts/walk.luac", "input/walk.inputbindings",
                    "autoexec.cfg", "game.cfg",
                    "passes/lowendrenderpipeline.azasset"]
        products.extend(["levels/weir/weir.spawnable", "scripts/weir.luac"])
        products.extend(["scripts/irisbody.luac", "scripts/crownpatrol.luac", "scripts/fieldkit.luac"])
        for part in ("torsoblock", "thighblock", "shinblock", "bootblock", "fieldshell"):
            products.extend([f"objects/irisbody/{part}.gltf.azmodel",
                             f"objects/irisbody/{part}_lod0_uv0.gltf.azbuffer",
                             f"objects/irisbody/{part}_lod0_uv1.gltf.azbuffer"])
        products.extend(["objects/courtpeer.gltf.azmodel", "objects/courtpeer_lod0.gltf.azlod",
                         "objects/courtpeer_lod1.gltf.azlod"])
        products.extend(f"materials/{p.stem}.azmaterial" for p in (ROOT / "Materials").glob("*.material"))
        # PrimitiveAssets is part of the SDK. Resolve the mesh using the same
        # asset id as the launcher because product names can change across SDKs.
        import sqlite3
        model = one(names[next(iter(boxes)) + " mesh"], "EditorMeshComponent")["Controller"]["Configuration"]["ModelAsset"]["assetId"]
        with sqlite3.connect((ROOT / "Cache/assetdb.sqlite").as_uri() + "?mode=ro", uri=True) as db:
            matches = db.execute(
                "SELECT p.ProductName FROM Products p JOIN Jobs j ON j.JobID=p.JobPK "
                "JOIN Sources s ON s.SourceID=j.SourcePK WHERE hex(s.SourceGuid)=? AND p.SubID=?",
                (uuid.UUID(model["guid"]).hex.upper(), model["subId"])
            ).fetchall()
            if not matches:
                built = db.execute("SELECT ProductName, SubID FROM Products WHERE ProductName LIKE '%box_1x1%'").fetchall()
                raise ValueError(f"Prefab cube {model} missing from build. Related products: {built}")
        assert any((ROOT / "Cache" / name).is_file() and name.startswith(args.cache + "/") for name, in matches), matches
        for product in products:
            assert (cache / product).stat().st_size > 0, product
        check_cooked_placeholder(cache / "objects/courtpeer.gltf.azmodel")
        # In player space +Y is forward. Toes extend forward and the upper body sits aft of the eye.
        boot, toe = cooked_bounds(cache / "objects/irisbody/bootblock.gltf.azmodel")
        back, chest = cooked_bounds(cache / "objects/irisbody/torsoblock.gltf.azmodel")
        assert -0.10 < boot[1] < 0 < 0.18 < toe[1], (boot, toe)
        assert back[1] < -0.18 and chest[1] < 0.03, (back, chest)
    print(f"{path.stem}: {len(boxes)} matching meshes and colliders; checked controls, assets and routes")


if __name__ == "__main__":
    main()
