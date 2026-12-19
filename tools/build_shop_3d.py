"""Reproducible, original low-poly Shop Keeper assets for Blender 5.x.

Run inside Blender: exec(compile(open(path, encoding='utf8').read(), path, 'exec'),
                            {'__file__': path, '__name__': '__main__'})
Keeps the user's original scene and creates a separate ShopKeeper3D scene.
Blender (x,y,z) exports as Godot (x,z,-y); inhabitants face Blender -Y.
No external assets, generators, textures or dependencies are used.
"""
from pathlib import Path
from math import pi, sin, cos
import json
import random
import sys
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "models3d"
LOOKS = {
    "mira": ["527366", "c99e77", "57382b", "hood", "d8b87a"],
    "borin": ["647b88", "d7b08c", "694a38", "beard", "c9b181"],
    "teya": ["8b6983", "e0bb99", "c69464", "braid", "b9c68a"],
    "runa": ["747870", "b88663", "292d2c", "hood", "cb8d62"],
    "oswin": ["8a7057", "d7af83", "9f9b86", "beard", "a9b5b4"],
    "lina": ["697d58", "b78261", "392b28", "braid", "d9ac73"],
    "daren": ["985e4e", "bd8f6c", "322b29", "crest", "c5b495"],
    "ves": ["74668a", "e1bd9a", "b78b53", "short", "c6c5a2"],
    "ada": ["5b8180", "9d7052", "37332d", "wrap", "e6d6ad"],
    "elian": ["b29361", "e0ba94", "794b32", "short", "dbd2b2"],
    "nim": ["62718f", "bb8b68", "332f2d", "cap", "c6a56c"],
    "vera": ["a9784e", "d1a581", "59433e", "wrap", "82a9a0"],
}
scene = None
asset_root = None
asset_objects = []
exports = []


def rgba(color):
    h = color.lstrip("#")
    # Hex values describe sRGB; Blender shader sockets use linear colour.
    def linear(v):
        v = int(v, 16) / 255.0
        return v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4
    return tuple(linear(h[i:i+2]) for i in (0, 2, 4)) + (1.0,)


def material(name, color, metal=0, rough=.72, emission=0):
    mat = bpy.data.materials.new("SK3D_" + name)
    mat.diffuse_color = rgba(color)
    mat.use_nodes = True
    node = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    node.inputs["Base Color"].default_value = rgba(color)
    node.inputs["Metallic"].default_value = metal
    node.inputs["Roughness"].default_value = rough
    if emission:
        node.inputs["Emission Color"].default_value = rgba(color)
        node.inputs["Emission Strength"].default_value = emission
    return mat


def register(obj, name, mat=None, parent=None):
    obj.name = name
    obj.parent = parent if parent is not None else asset_root
    if mat is not None:
        obj.data.materials.append(mat)
    asset_objects.append(obj)
    return obj


def empty(name, loc=(0, 0, 0), parent=None):
    obj = bpy.data.objects.new(name, None)
    scene.collection.objects.link(obj)
    obj.location = loc
    return register(obj, name, parent=parent)


def box(name, loc, size, mat, bevel=.025, parent=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    obj = bpy.context.object
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        mod = obj.modifiers.new("Soft crafted edges", 'BEVEL')
        mod.width = bevel
        mod.segments = 2
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return register(obj, name, mat, parent)


def sphere(name, loc, size, mat, segments=12, rings=6, parent=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=1, location=loc)
    obj = bpy.context.object
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return register(obj, name, mat, parent)


def cyl(name, loc, radius, depth, mat, vertices=12, radius2=None, parent=None):
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius, radius2=radius if radius2 is None else radius2, depth=depth, location=loc)
    return register(bpy.context.object, name, mat, parent)


def beam(name, a, b, radius, mat, vertices=8, parent=None):
    a, b = Vector(a), Vector(b)
    obj = cyl(name, (a+b)/2, radius, (b-a).length, mat, vertices, parent=parent)
    obj.rotation_euler = (b-a).to_track_quat('Z', 'Y').to_euler()
    return obj


def mesh(name, verts, faces, mat, parent=None):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    return register(obj, name, mat, parent)


def rings_mesh(name, levels, mat, segments=10):
    # Elliptical cloth silhouette, each level is (z, radius_x, radius_y, y_offset).
    verts = [(cos(j*2*pi/segments)*rx, sin(j*2*pi/segments)*ry+yc, z)
             for z, rx, ry, yc in levels for j in range(segments)]
    faces = [tuple(reversed(range(segments)))]
    for k in range(len(levels)-1):
        for j in range(segments):
            a=k*segments+j
            b=k*segments+(j+1)%segments
            faces.append((a,b,b+segments,a+segments))
    faces.append(tuple((len(levels)-1)*segments+j for j in range(segments)))
    return mesh(name, verts, faces, mat)


def begin(name):
    global asset_root, asset_objects
    # Only the current asset is visible in the viewport/export, never user's scene.
    for obj in scene.objects:
        obj.hide_set(True)
    asset_objects = []
    asset_root = None
    asset_root = empty(name)
    return asset_root


def export(relative, objects=None):
    keep_uvs = objects is None or any(
        node.type == 'TEX_IMAGE'
        for obj in objects for slot in obj.material_slots if slot.material and slot.material.node_tree
        for node in slot.material.node_tree.nodes
    )
    if objects is None:
        objects = asset_objects
    for obj in scene.objects:
        obj.select_set(False)
    for obj in objects:
        obj.hide_set(False)
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    path = OUT / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    enum = bpy.ops.export_scene.gltf.get_rna_type().properties['export_format'].enum_items
    formats = [item.identifier for item in enum]
    if not formats:
        # Blender 5.1 exposes this as a dynamic callback, not static RNA items.
        import io_scene_gltf2
        formats = [item[0] for item in io_scene_gltf2.get_format_items(None,bpy.context)]
    fmt = next(identifier for identifier in formats if identifier == 'GLB')
    result = bpy.ops.export_scene.gltf(filepath=str(path), export_format=fmt,
        use_selection=True, use_active_scene=True, export_yup=True, export_apply=True,
        export_animations=False, export_extras=True,
        export_texcoords=keep_uvs,
        export_cameras=False, export_lights=False)
    if 'FINISHED' not in result:
        raise RuntimeError(f"Failed to export {relative}")
    tris = sum(sum(len(p.vertices)-2 for p in obj.data.polygons)
               for obj in objects if obj.type == 'MESH')
    exports.append({"path": relative.replace('\\','/'), "objects": len(objects),
                    "triangles": tris, "bytes": path.stat().st_size})
    print("SHOP3D EXPORTED", relative, "objects", len(objects), "triangles", tris)


def character_group(name):
    if name in {"Coat", "Coat button", "Sleeve"}:
        return "Uniform"
    if name in {"Head", "Ear", "Eye white", "Eye", "Brow", "Nose", "Mouth", "Hair cap",
                "Side lock", "Beard", "Braided hair", "Braid tie", "Hood back", "Hood edge",
                "Hood crown", "Head wrap", "Wrap seam", "Leather cap", "Crest", "Forelock",
                "Scout cap", "Cap brim"}:
        return "HeadPivot"
    return "Outfit"


def item_group(name):
    if name in {"Grip wrap", "Grip pommel", "Leather grip"}: return "Hilt"
    if name in {"Diamond blade", "Blade fuller"}: return "Blade"
    if name in {"Crossguard", "Guard finial"}: return "Guard"
    if name in {"Axe head", "Head collar", "Head spike"}: return "AxeHead"
    if name in {"Ash shaft", "Shaft leather", "Shaft brace"}: return "Handle"
    if name in {"Carved shaft", "Knotted head", "Grip band", "Iron band"}: return "Staff"
    if name in {"Shield core", "Core plank seam", "Core back grip"}: return "ShieldCore"
    if name in {"Shield boss", "Boss rivet"}: return "ShieldBoss"
    if name == "Iron rim": return "Rim"
    # Keep the crystal and both shield braces independently selectable.
    return None


def export_packed(root, relative, group_for):
    # Join linked copies so all parts stay independently editable in the source scene.
    groups = {}
    objects = [root]
    for part in root.children:
        name = group_for(part.name.split('.')[0]) if part.type == 'MESH' else None
        if name:
            groups.setdefault(name, []).append(part)
        else:
            objects.append(part)
    temporary = []
    try:
        for name, parts in groups.items():
            mesh = bpy.data.meshes.new(name)
            combined = bpy.data.objects.new(name, mesh)
            scene.collection.objects.link(combined)
            combined.parent = root
            if name == "HeadPivot":
                combined.location.z = 1.44
            temporary.append(combined)
            copies = [part.copy() for part in parts]
            for copy in copies:
                scene.collection.objects.link(copy)
            bpy.context.view_layer.update()
            with bpy.context.temp_override(active_object=combined, selected_editable_objects=[combined, *copies]):
                if 'FINISHED' not in bpy.ops.object.join():
                    raise RuntimeError(f"Failed to join {name} for {root.name}")
        export(relative, objects + temporary)
    finally:
        for obj in temporary:
            mesh = obj.data
            bpy.data.objects.remove(obj, do_unlink=True)
            bpy.data.meshes.remove(mesh)


def character(id, look, mats):
    root = begin(id)
    cloth, skin, hair, style, trim = look
    c=material(id+" cloth",cloth)
    sk=material(id+" skin",skin)
    hr=material(id+" hair",hair)
    tr=material(id+" trim",trim, .15)
    dark=mats['leather']; eye=mats['ink']; white=mats['ivory']
    # Tailored coat with hip flare; open split skirt reads well from all sides.
    rings_mesh("Coat",[(.48,.29,.16,0),(.72,.25,.16,0),(.98,.21,.14,0),
        (1.15,.25,.17,0),(1.35,.30,.15,0),(1.41,.22,.12,0)],c)
    rings_mesh("Collar",[(1.36,.15,.13,0),(1.45,.12,.10,0)],tr)
    for x in [-.13,.13]:
        beam("Trouser leg",(x,0,.61),(x,0,.24),.095,mats['trousers'])
        box("Boot",(x,-.045,.105),(.19,.32,.21),dark,.035)
        box("Boot cuff",(x,0,.23),(.18,.19,.075),tr,.012)
    # Relaxed arm pose puts each hand next to a named attachment.
    for side in [-1,1]:
        beam("Sleeve",(side*.27,0,1.32),(side*.37,-.01,1.12),.10,c)
        beam("Forearm",(side*.37,-.01,1.12),(side*.43,-.04,.94),.077,c)
        beam("Wrist binding",(side*.42,-.036,.98),(side*.43,-.04,.94),.081,tr)
        sphere("Hand",(side*.43,-.04,.92),(.067,.07,.095),sk,10,5)
        sphere("Thumb",(side*.39,-.10,.94),(.027,.035,.045),sk,8,4)
        for finger in range(3):
            sphere("Finger",(side*(.425+finger*.014),-.09,.89),(.013,.025,.04),sk,6,4)
    empty("WeaponGrip",(.43,-.04,.94))['grip_id']='WeaponGrip'
    empty("OffhandGrip",(-.43,-.04,.94))['grip_id']='OffhandGrip'
    cyl("Neck",(0,0,1.44),.085,.14,sk)
    sphere("Head",(0,-.005,1.62),(.16,.145,.20),sk,12,8)
    for side in [-1,1]:
        sphere("Ear",(side*.155,0,1.62),(.035,.035,.064),sk,8,5)
        sphere("Eye white",(side*.064,-.132,1.65),(.036,.017,.024),white,8,5)
        sphere("Eye",(side*.064,-.148,1.65),(.013,.008,.015),eye,8,4)
        brow=box("Brow",(side*.064,-.142,1.69),(.062,.014,.013),hr,.003)
        brow.rotation_euler.y=side*.09
    sphere("Nose",(0,-.155,1.60),(.03,.04,.043),sk,8,5)
    box("Mouth",(0,-.139,1.548),(.048,.012,.008),dark,.002)
    sphere("Hair cap",(0,.01,1.745),(.164,.146,.094),hr,12,5)
    for side in [-1,1]:
        box("Side lock",(side*.139,.00,1.68),(.035,.14,.12),hr,.015)
    box("Belt",(0,-.002,.96),(.445,.335,.072),dark,.015)
    box("Buckle",(0,-.18,.96),(.09,.025,.075),mats['brass'],.01)
    box("Buckle inset",(0,-.196,.96),(.05,.01,.037),dark,.003)
    for z in [1.05,1.14,1.23,1.31]:
        sphere("Coat button",(.025,-.165,z),(.014,.014,.014),tr,8,4)
    if style in ['hood','cap']:
        # Open hood: back and two cheeks leave face uncovered.
        sphere("Hood back",(0,.085,1.655),(.198,.14,.205),c,12,7)
        for side in [-1,1]:
            beam("Hood edge",(side*.15,-.078,1.48),(side*.177,-.06,1.75),.035,tr)
        beam("Hood crown",(-.15,-.06,1.77),(.15,-.06,1.77),.036,c)
        beam("Satchel strap",(-.16,-.18,1.33),(.21,-.19,.81),.024,dark)
        box("Satchel",(.25,.01,.77),(.20,.17,.22),dark,.025)
        box("Satchel flap",(.25,-.086,.81),(.21,.027,.12),tr,.01)
        if style=='cap':
            cyl("Scout cap",(0,0,1.81),.19,.10,c,10,radius2=.16)
            box("Cap brim",(0,-.135,1.775),(.34,.18,.025),tr,.01)
    elif style=='beard':
        rings_mesh("Beard",[(1.39,.025,.035,-.095),(1.48,.11,.08,-.09),
                              (1.57,.14,.07,-.09)],hr,8)
        for side in [-1,1]:
            sphere("Shoulder padding",(side*.275,.0,1.35),(.14,.18,.075),tr,10,5)
        box("Utility pouch",(.28,.03,.87),(.17,.14,.17),dark,.015)
    elif style=='braid':
        for j in range(7):
            sphere("Braided hair",(.14,.10,1.63-j*.055),(.045,.044,.047),hr,8,5)
        sphere("Braid tie",(.14,.10,1.24),(.047,.046,.017),tr,8,4)
        beam("Herbalist bandolier",(-.18,-.18,1.34),(.20,-.18,1.00),.028,tr)
        for i in range(3):
            cyl("Herb vial",(-.12+i*.10,-.20,1.12-i*.04),.028,.105,mats['glass'],8)
            cyl("Vial cork",(-.12+i*.10,-.20,1.18-i*.04),.030,.025,dark,8)
        for i in range(3):
            sphere("Herb leaves",(-.25+i*.045,-.02,.87),(.025,.025,.09),mats['leaf'],6,4)
    elif style=='wrap':
        cyl("Head wrap",(0,.005,1.78),.17,.08,tr,12,radius2=.13)
        band=box("Wrap seam",(.025,-.12,1.79),(.28,.09,.04),c,.015)
        band.rotation_euler.y=.15
        box("Scarf",(0,-.11,1.38),(.25,.09,.11),tr,.025)
        for x in [-.23,.23]: box("Belt pouch",(x,-.01,.87),(.14,.13,.16),dark,.02)
    elif style=='crest':
        cyl("Leather cap",(0,0,1.78),.17,.10,dark,10,radius2=.11)
        box("Crest",(0,0,1.86),(.045,.23,.09),tr,.015)
        for x in [-.28,.28]: sphere("Pauldron",(x,0,1.35),(.14,.18,.08),mats['steel'],10,5)
    else:
        # Individual forelock and little stitched hem keep short-haired people distinct.
        lock=box("Forelock",(-.075,-.115,1.765),(.13,.055,.07),hr,.014)
        lock.rotation_euler.y=-.3
        for x in [-.20,.20]: box("Hem trim",(x,-.16,.60),(.025,.03,.15),tr,.005)
    root['character_id']=id
    root['height_metres']=1.85
    export_packed(root, f"characters/{id}.glb", character_group)


def item_model(kind, reinforced, mats):
    name = kind+("_reinforced" if reinforced else "_standard")
    root = begin(name)
    steel=mats['steel']; wood=mats['wood']; dark=mats['leather']; brass=mats['brass']
    if kind=='sword':
        # Grip sits at origin, blade extends upward. Faceted bevels catch real light.
        beam("Leather grip",(0,0,-.13),(0,0,.11),.037,dark,10)
        for z in [-.11,-.07,-.03,.01,.05,.09]: cyl("Grip wrap",(0,0,z),.039,.009,wood,10)
        sphere("Grip pommel",(0,0,-.16),(.055,.042,.05),steel,10,5)
        box("Crossguard",(0,0,.14),(.32,.058,.046),brass if reinforced else steel,.015)
        mesh("Diamond blade",[(-.052,0,.17),(0,-.018,.17),(.052,0,.17),(0,.018,.17),
            (-.042,0,.81),(0,-.013,.81),(.042,0,.81),(0,.013,.81),(0,0,.97)],
            [(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7),(4,5,8),(5,6,8),(6,7,8),(7,4,8),(3,2,1,0)],steel)
        if reinforced:
            box("Blade fuller",(0,-.019,.48),(.011,.005,.52),mats['darkmetal'],.001)
            for x in [-.14,.14]: sphere("Guard finial",(x,0,.15),(.025,.035,.04),brass,8,4)
    elif kind=='axe':
        beam("Ash shaft",(0,0,-.40),(0,0,.53),.035,wood,10)
        beam("Shaft leather",(0,0,-.13),(0,0,.10),.038,dark,10)
        mesh("Axe head",[(-.03,-.035,.33),(.11,-.035,.34),(.28,-.022,.24),(.34,-.014,.40),(.29,-.019,.62),(.11,-.035,.54),(-.03,-.035,.53),
             (-.03,.035,.33),(.11,.035,.34),(.28,.022,.24),(.34,.014,.40),(.29,.019,.62),(.11,.035,.54),(-.03,.035,.53)],
             [tuple(range(6,-1,-1)),tuple(range(7,14))]+[(i,(i+1)%7,(i+1)%7+7,i+7) for i in range(7)],steel)
        box("Head collar",(0,0,.43),(.10,.10,.13),mats['darkmetal'],.014)
        if reinforced:
            box("Shaft brace",(0,-.039,.20),(.046,.012,.30),steel,.005)
            sphere("Head spike",(-.12,0,.45),(.16,.025,.04),steel,8,4)
    elif kind=='staff':
        beam("Carved shaft",(0,0,-.89),(0,0,.84),.032,wood,10)
        sphere("Knotted head",(0,0,.88),(.082,.065,.09),wood,10,5)
        sphere("Head herbal stone",(0,-.047,.90),(.043,.029,.045),mats['glass'],10,5)
        for z in [-.16,-.12,-.08,-.04,0,.04]: cyl("Grip band",(0,0,z),.035,.014,dark,10)
        if reinforced:
            for z in [-.79,.57,.65,.79]: cyl("Iron band",(0,0,z),.037,.05,steel,10)
    else:
        # Shield attachment is the middle of its back, front is -Y.
        outline=[(-.26,.32),(.26,.32),(.25,-.10),(.15,-.29),(0,-.40),(-.15,-.29),(-.25,-.10)]
        verts=[(x,y,z) for y in [-.045,.025] for x,z in outline]
        faces=[tuple(range(6,-1,-1)),tuple(range(7,14))]+[(i,(i+1)%7,(i+1)%7+7,i+7) for i in range(7)]
        mesh("Shield core",verts,faces,wood)
        for i in range(7):
            a=outline[i]; b=outline[(i+1)%7]
            beam("Iron rim",(a[0],-.055,a[1]),(b[0],-.055,b[1]),.024 if reinforced else .016,steel,8)
        for x in [-.13,0,.13]: box("Core plank seam",(x,-.048,-.015),(.005,.007,.51),dark,.001)
        sphere("Shield boss",(0,-.075,.03),(.095,.047,.095),steel,12,6)
        beam("Core back grip",(-.07,.08,0),(.07,.08,0),.026,dark,8)
        if reinforced:
            for z in [-.13,.21]: box("Rim face brace",(0,-.065,z),(.44,.025,.026),steel,.005)
        for x in [-.19,.19]:
            for z in [-.05,.25]: sphere("Boss rivet",(x,-.076,z),(.011,.008,.011),brass,6,4)
    export_packed(root, f"items/{name}.glb", item_group)


def patrol_gear(mats):
    root = begin("PatrolGear")
    iron, brass = mats["darkmetal"], mats["brass"]
    wool = material("Guard wool", "962d29")
    rings_mesh("Helm", [(1.72,.207,.19,0), (1.81,.20,.18,0), (1.89,.145,.14,0),
                        (1.94,.04,.05,0)], iron, 12)
    rings_mesh("Helm rim", [(1.71,.222,.21,0), (1.733,.226,.214,0),
                            (1.75,.208,.193,0)], brass, 12)
    rings_mesh("Helm band", [(1.747,.213,.199,0), (1.793,.207,.19,0)], wool, 12)
    for side in (-1, 1):
        guard = box("Cheek plate", (side*.177,-.053,1.623),(.042,.119,.217),iron,.018)
        guard.rotation_euler.x = -.24
        sphere("Hinge", (side*.202,-.046,1.666),(.014,.028,.028),brass,8,4)
        for angle in (.4, 1.15):
            sphere("Stud",(side*.203*sin(angle),-.188*cos(angle),1.77),(.016,)*3,brass,6,4)
    sphere("Cap stud",(0,0,1.94),(.048,.055,.028),brass,8,4)
    # A pleated cloak follows the shoulders and flares away from the back of the coat.
    folds = []
    for z, width, depth in [(1.41,.2,.125),(1.32,.349,.19),(.89,.365,.255),(.56,.41,.335)]:
        for j in range(-4,5):
            t = j/4
            folds.append((width*t,depth-.105*t*t+.029*(j%2),z+.083*t*t if z<1 else z))
    quads = [(a,a+9,a+10,a+1) for row in range(3) for a in range(row*9,row*9+8)]
    cloak = mesh("Cloak",folds,quads,wool)
    solid = cloak.modifiers.new("Cloth thickness",'SOLIDIFY')
    solid.thickness = .012
    bpy.context.view_layer.objects.active = cloak
    bpy.ops.object.modifier_apply(modifier=solid.name)
    hem = [(x,y+.012,z+.046) for x,y,z in folds[-9:]]
    for a,b in zip(hem,hem[1:]):
        beam("Cloak trim",a,b,.012,brass,6)
    for side in (-1,1):
        beam("Fastening",(side*.24,.065,1.382),(side*.179,-.166,1.312),.046,wool)
        sphere("Clasp",(side*.179,-.166,1.312),(.046,.025,.046),brass,8,4)
    export_packed(root, "patrol.glb", lambda _: "GuardKit")


def godot(v):
    return (v[0], -v[2], v[1])


def gbox(name, loc, size, mat, bevel=.025):
    return box(name,godot(loc),(size[0],size[2],size[1]),mat,bevel)


def hotspot(id, loc):
    obj=empty("Hotspot_"+id,godot(loc))
    obj['hotspot_id']=id
    return obj


def table(x,z,mats,width=2.1,depth=1.0,height=.87,name="Workbench"):
    for i in range(5):
        gbox(name+" top plank",(x,height,z+(i-2)*depth/5),(width,.12,depth/5-.012),mats['woodlight'],.018)
    for dx in [-width*.39,width*.39]:
        for dz in [-depth*.35,depth*.35]:
            gbox(name+" leg",(x+dx,height*.45,z+dz),(.14,height*.9,.14),mats['wood'],.018)
    gbox(name+" crossbar",(x,.23,z),(width*.85,.12,.12),mats['wood'],.015)


def crate(x,z,mats,y=.32):
    gbox("Crate body",(x,y,z),(.70,.62,.65),mats['wood'],.025)
    for offset in [-.24,.24]:
        gbox("Crate brace",(x+offset,y,z+.335),(.075,.62,.035),mats['woodlight'],.008)
    for offset in [-.22,0,.22]:
        gbox("Crate slat",(x,y+offset,z+.33),(.69,.014,.027),mats['darkwood'],.003)


def shelf(x,z,mats):
    for dx in [-.92,.92]: gbox("Shelf upright",(x+dx,1.15,z),(.12,2.3,.55),mats['darkwood'])
    for y in [.18,.85,1.50,2.18]:
        gbox("Shelf board",(x,y,z),(1.9,.09,.65),mats['woodlight'])
    for board_y in [.18,.85,1.50]:
        surface = board_y + .09/2
        for i in range(4):
            if i%2:
                obj=cyl("Pottery jar",godot((x-.65+i*.4,surface+.24/2,z)),.115,.24,mats['pottery'],10,radius2=.08)
                cyl("Jar lip",godot((x-.65+i*.4,surface+.24+.045/2,z)),.085,.045,mats['darkwood'],10)
            else:
                gbox("Wrapped stock",(x-.65+i*.4,surface+.20/2,z),(.27,.20,.30),mats['linen'],.025)


def lantern(x,y,z,mats):
    gbox("Lantern cap",(x,y+.20,z),(.26,.06,.24),mats['darkmetal'],.02)
    gbox("Lantern foot",(x,y-.19,z),(.25,.05,.23),mats['darkmetal'],.02)
    gbox("Warm glass",(x,y,z),(.17,.33,.15),mats['glow'],.015)
    for dx in [-.10,.10]:
        for dz in [-.085,.085]: gbox("Lantern iron",(x+dx,y,z+dz),(.025,.37,.025),mats['darkmetal'],.004)


def room_shell(mats,shop=False):
    for i in range(20):
        gbox("Floorboard",(-4.75+i*.5,-.075,0),(.485,.15,7),mats['woodlight'] if i%3 else mats['wood'],.008)
    # Rear and left walls only: both camera-facing sides remain open.
    gbox("Rear plaster",(0,1.55,-3.45),(10,.0+3.1,.18),mats['plaster'],.015)
    gbox("Left plaster",(-4.93,1.55,0),(.18,3.1,7),mats['plaster'],.015)
    for x in [-4.85,-2.5,0,2.5,4.85]:
        gbox("Timber wall post",(x,1.55,-3.31),(.16,3.1,.17),mats['darkwood'],.018)
    for y in [.15,1.0,2.95]:
        gbox("Rear wall beam",(0,y,-3.29),(10,.14,.18),mats['darkwood'],.016)
        gbox("Left wall beam",(-4.79,y,0),(.17,.14,7),mats['darkwood'],.016)
    for z in [-2.9,0,2.9]: gbox("Left wall post",(-4.79,1.5,z),(.17,3,.17),mats['darkwood'],.016)
    # Leaded window, luminous panes with real wood frame.
    wx=2.9 if shop else -2.7
    gbox("Window frame",(wx,1.9,-3.16),(1.42,1.48,.10),mats['darkwood'])
    for dx in [-.32,.32]:
        for y in [1.55,2.20]: gbox("Window pane",(wx+dx,y,-3.08),(.57,.59,.04),mats['window'],.01)
    gbox("Window sill",(wx,1.16,-3.02),(1.65,.13,.34),mats['woodlight'])
    for x in [-4.5,1.8]: lantern(x,2.2,-3.0,mats)


def door(x,z,mats):
    # Freestanding cutaway door at the open right wall, does not hide room.
    gbox("Door frame",(x,1.25,z),(.18,2.5,1.60),mats['darkwood'])
    for i in range(6): gbox("Door plank",(x-.11,1.15,z+(i-2.5)*.23),(.10,2.25,.218),mats['wood'])
    for y in [.48,1.9]: gbox("Door iron hinge",(x-.18,y,z),(.035,.08,1.30),mats['darkmetal'],.008)
    sphere("Door handle",godot((x-.20,1.10,z+.40)),(.06,.06,.06),mats['brass'],10,5)


def room(name,mats):
    begin(name)
    if name in ['workshop','shop']:
        room_shell(mats, name=='shop')
    if name=='workshop':
        table(-2,1,mats)
        hotspot('bench',(-2,.9,1))
        shelf(-3,-2.7,mats); crate(-3.8,-1,mats); crate(-3.0,-1,mats)
        hotspot('inventory',(-3,.7,-1))
        # Masonry forge, inset dark firebox and orange coals.
        gbox("Forge plinth",(0,.43,-2.65),(1.65,.86,1.17),mats['stone'],.06)
        for x in [-.66,.66]: gbox("Forge pier",(x,1.2,-2.65),(.30,1.0,1.15),mats['stone'],.04)
        gbox("Forge lintel",(0,1.75,-2.65),(1.65,.30,1.15),mats['stone'],.045)
        gbox("Chimney",(0,2.4,-2.85),(1.25,1.15,.72),mats['stone'],.035)
        gbox("Firebox",(0,.95,-2.74),(1.10,.78,.70),mats['ink'],.02)
        for i in range(9): sphere("Coal",(random.uniform(-.45,.45),2.27,random.uniform(.91,1.05)),(.09,.10,.06),mats['fire'],8,4)
        cyl("Anvil stump",(0,1.0,.38),.36,.76,mats['wood'],10)
        box("Anvil foot",(0,1,.79),(.60,.44,.12),mats['darkmetal'])
        box("Anvil waist",(0,1,.91),(.34,.28,.20),mats['steel'])
        box("Anvil face",(0,1,1.04),(.72,.38,.12),mats['steel'],.025)
        horn=sphere("Anvil horn",(.40,1,1.04),(.32,.12,.065),mats['steel'],10,5)
        hotspot('upgrade',(0,1,-2))
        gbox("Tool rack back",(2,1.6,-3.10),(1.6,1.3,.12),mats['wood'])
        for i in range(5):
            x=1.40+i*.30
            beam("Tool handle",godot((x,1.14,-2.99)),godot((x,1.88,-2.99)),.027,mats['woodlight'])
            gbox("Tool iron head",(x,1.93,-2.99),(.20,.10,.08),mats['steel'],.015)
        hotspot('party',(2,1.5,-2.9))
        door(4,0,mats); hotspot('shop',(4,1.2,0))
        table(-3.8,1,mats,1.0,1.2,name="Armor bench")
        hotspot('armor_bench',(-3.8,.9,1))
        # Tongs and hammer lying on the working table.
        beam("Table hammer handle",(-2.6,-1.13,.96),(-2.1,-.95,.96),.028,mats['wood'])
        box("Table hammer head",(-2.05,-.93,.98),(.20,.10,.12),mats['steel'])
        for y in [.80,.86]: beam("Tongs",(-1.6,-y,.95),(-1.13,-y,.95),.015,mats['darkmetal'])
    elif name=='shop':
        table(.1,1.6,mats,5.3,.85,1.0,"Sales counter")
        gbox("Counter front",(.1,.55,2.01),(5.15,.82,.08),mats['wood'])
        for x in [-2,-1,0,1,2]: gbox("Counter panel trim",(x,.55,2.07),(.045,.75,.03),mats['woodlight'],.004)
        shelf(-1,-2.65,mats); hotspot('inventory',(-1,1.2,-2.4))
        gbox("Notice board",(-3,1.6,-3.15),(1.3,1.2,.12),mats['wood'])
        for i in range(5):
            x=-3.4+(i%3)*.35; y=1.35+(i//3)*.43
            paper=gbox("Pinned order",(x,y,-3.06),(.29,.37,.018),mats['linen'],.004)
            sphere("Paper pin",godot((x,y+.14,-3.025)),(.02,.012,.02),mats['brass'],6,4)
        hotspot('orders',(-3,1.6,-2.9))
        door(4,-1,mats); hotspot('city',(4,1.25,-1))
        crate(-4,1,mats); hotspot('workshop',(-4,.7,1))
        hotspot('customer',(1.5,1,.3))
        cyl("Coin dish",godot((-.8,1.12,1.6)),.18,.04,mats['brass'],16)
        for i in range(8): cyl("Coin",godot((-.9+(i%3)*.06,1.16+(i//3)*.015,1.57+(i%2)*.07)),.025,.012,mats['brass'],10)
        gbox("Ledger cover",(.9,1.09,1.65),(.5,.07,.36),mats['leather'])
        gbox("Ledger pages",(.9,1.13,1.65),(.46,.018,.33),mats['linen'],.005)
    elif name=='workbench':
        # Tabletop studio scene used by the manual craft interface.
        table(0,0,mats,6.6,3.5,.75,"Craft table")
        for x in [-2.6,2.6]:
            crate(x,1.1,mats)
            lantern(x,1.4,-1.2,mats)
        gbox("Working leather mat",(0,.83,0),(4.5,.035,1.75),mats['leather'],.035)
        beam("Mallet handle",(-2.5,-.5,.88),(-1.85,-.5,.88),.035,mats['woodlight'])
        box("Mallet head",(-2.52,-.5,.90),(.19,.36,.15),mats['steel'])
        gbox("Whetstone",(2.4,.88,.4),(.42,.10,.18),mats['stone'])
        for i in range(4): gbox("Iron billet",(-2.5+i*.20,.87,1.2),(.15,.08,.42),mats['steel'],.015)
    elif name=='map':
        table(0,0,mats,8.5,5.5,.30,"Map table")
        gbox("Diorama base",(0,.46,0),(8.2,.23,5.1),mats['earth'],.15)
        gbox("Grasslands",(-1.5,.60,.3),(4.5,.06,3.8),mats['grass'],.15)
        # Existing city, road, mine and pass only; no new world geography.
        for i in range(6):
            x=-3.1+(i%3)*.28; z=1.35+(i//3)*.35
            gbox("Town house",(x,.84,z),(.22,.38,.25),mats['plaster'])
            roof=cyl("Town roof",godot((x,1.10,z)),.20,.22,mats['roof'],4,radius2=0)
            roof.rotation_euler.z=pi/4
        for j,(x,z) in enumerate([(-1.1,-.2),(1.1,1),(3,-1.1)]):
            hotspot('zone'+str(j),(x,1,z))
        for i in range(12):
            x=-2.7+i*.50; z=.65*sin(i*.60)
            gbox("Road stone",(x,.66,z),(.36,.035,.20),mats['sand'],.04)
        for x,z,r,h in [(1.2,1.1,.65,1.0),(2.8,-1.1,.85,1.6),(3.5,-.8,.65,1.25)]:
            cyl("Rocky mountain",godot((x,.65+h/2,z)),r,h,mats['stone'],7,radius2=.04)
        gbox("Mine entrance",(1.05,.87,1.56),(.40,.42,.18),mats['darkwood'])
        gbox("Mine darkness",(1.05,.83,1.67),(.26,.28,.02),mats['ink'])
        for x,z in [(-2,-1.3),(-1.5,-1.1),(-.8,-1.5),(-2.6,-.6)]:
            cyl("Tree trunk",godot((x,.83,z)),.045,.40,mats['wood'],7)
            cyl("Tree crown",godot((x,1.08,z)),.24,.65,mats['leaf'],8,radius2=0)
        hotspot('party',(-3,1,1.5))
    export(name+".glb")


def courtyard_shop(mats):
    """One walkable courtyard and adjoining shop, with no scene portals.

    All coordinates below are Godot coordinates. Floor tops are exactly y=0;
    the one door is mounted into the separating wall and opens into the shop.
    """
    begin('lavka')
    gbox('Exterior soil',(0,-.28,0),(60,.20,60),mats['grass'],.005)
    # A continuous substrate prevents gaps between paving stones catching feet.
    gbox('Courtyard foundation',(-3.75,-.10,0),(8.5,.18,10),mats['stone'],.005)
    for row in range(13):
        for col in range(11):
            x=-7.65+col*.75
            z=-4.62+row*.75
            if x+.36 > .5 or z+.36 > 5: continue
            gbox('Courtyard paving', (x,-.045,z),(.736,.09,.736),
                 mats['stone'] if (row+col)%4 else mats['sand'],.006)
    for i in range(15):
        gbox('Shop floorboard',(.75+i*.5,-.075,0),(.489,.15,10),
             mats['woodlight'] if i%3 else mats['wood'],.005)
    # Exterior shop shell. The courtyard is not an enclosed workshop room.
    gbox('Shop back plaster',(4.25,1.6,-4.95),(7.5,3.2,.16),mats['plaster'],.015)
    # Street entrance opens directly onto the customer side of the counter.
    for left,right in [(.5,5.55),(7.45,8.0)]:
        gbox('Shop front plaster',((left+right)/2,1.6,4.95),(right-left,3.2,.16),mats['plaster'],.015)
        gbox('Shop front base beam',((left+right)/2,.12,4.82),(right-left,.15,.15),mats['darkwood'],.012)
    for x in [5.55,7.45]:
        gbox('Street door jamb',(x,1.36,4.95),(.16,2.72,.29),mats['darkwood'],.014)
    gbox('Street door header',(6.5,2.72,4.95),(2.06,.18,.29),mats['darkwood'],.014)
    gbox('Street door lintel',(6.5,3,4.95),(1.90,.4,.16),mats['plaster'],.012)
    paving = gbox('Street entrance paving',(6.5,-.19,6.46),(2.3,.20,3.12),mats['stone'],.012)
    paving.rotation_euler.x = .059  # Rise from the exterior soil to the shop floor.
    gbox('Shop right plaster',(7.95,1.6,0),(.16,3.2,10),mats['plaster'],.015)
    gbox('Shop ceiling',(4.25,3.30,0),(7.65,.18,10.05),mats['woodlight'],.012)
    # Service doorway connects the yard to the working side of the counter.
    gbox('Shared wall rear',(.5,1.6,-4.14),(.20,3.2,1.72),mats['plaster'],.012)
    gbox('Shared wall front',(.5,1.6,1.84),(.20,3.2,6.32),mats['plaster'],.012)
    gbox('Shared wall lintel',(.5,2.98,-2.30),(.20,.44,1.80),mats['plaster'],.012)
    for x in [.65,2.75,5.25,7.8]:
        for z in [-4.82,4.82]:
            gbox('Shop structural post',(x,1.60,z),(.15,3.2,.15),mats['darkwood'],.014)
    for z in [-4.82,4.82]:
        for y in ([3.08] if z > 0 else [.12,3.08]):
            gbox('Shop wall beam',(4.25,y,z),(7.4,.15,.15),mats['darkwood'],.012)
    for z in [-3.6,-1.0,1.3,3.6]:
        gbox('Shop ceiling joist',(4.25,3.12,z),(7.4,.16,.13),mats['darkwood'],.012)
    # Windows integrated into the rear wall, not floating props.
    for x in [3.15,6.35]:
        gbox('Shop window frame',(x,2.15,-4.82),(1.2,1.05,.10),mats['darkwood'],.012)
        for dx in [-.27,.27]:
            gbox('Shop daylight pane',(x+dx,2.15,-4.75),(.48,.88,.025),mats['window'],.006)
        gbox('Shop window sill',(x,1.60,-4.70),(1.36,.10,.26),mats['woodlight'],.014)
    # Door frame is grounded. No threshold crosses the walking floor.
    for z in [-3.28,-1.32]:
        gbox('Door frame grounded jamb',(.5,1.36,z),(.29,2.72,.16),mats['darkwood'],.014)
    gbox('Door frame header',(.5,2.72,-2.30),(.29,.18,2.12),mats['darkwood'],.014)
    # A 90 degree open leaf: span x=.64..2.34, z=1.40, y=.02..2.54.
    for i in range(7):
        gbox('Door open leaf plank',(.64+(i+.5)*(1.70/7),1.28,-1.40),
             (1.70/7-.008,2.52,.075),mats['wood'],.008)
    for y in [.34,2.14]:
        gbox('Door open leaf iron brace',(1.49,y,-1.35),(1.64,.075,.025),mats['darkmetal'],.006)
        cyl('Door hinge barrel',godot((.64,y,-1.40)),.045,.22,mats['darkmetal'],10)
    sphere('Door mounted handle',godot((2.12,1.15,-1.34)),(.045,.03,.045),mats['brass'],10,5)
    # Courtyard boundary walls and a real delivery gate in the front fence.
    gbox('Yard left stone wall',(-7.96,.72,0),(.20,1.44,10),mats['stone'],.025)
    gbox('Yard back stone wall',(-3.75,.90,-4.96),(8.5,1.8,.20),mats['stone'],.025)
    gbox('Yard left coping',(-7.96,1.46,0),(.27,.12,10),mats['sand'],.018)
    gbox('Yard back coping',(-3.75,1.82,-4.96),(8.5,.12,.27),mats['sand'],.018)
    for x in [-7.8,-6.8,-5.8,-4.8,-3.8,-2.8,-1.98,-.02,.36]:
        gbox('Front fence post',(x,.57,4.88),(.12,1.14,.12),mats['darkwood'],.015)
    for y in [.32,.87]:
        gbox('Front fence left rail',(-4.99,y,4.88),(6.02,.11,.08),mats['wood'],.012)
        gbox('Front fence right rail',(.23,y,4.88),(.50,.11,.08),mats['wood'],.012)
    for x in [-7.5,-7,-6.5,-6,-5.5,-5,-4.5,-4,-3.5,-3,-2.5]:
        gbox('Front fence picket',(x,.53,4.88),(.09,1.06,.07),mats['woodlight'],.012)
    for i in range(9):
        gbox('Delivery gate grounded plank',(-1.88+i*.22,.50,4.86),(.20,.96,.08),mats['wood'],.012)
    for y in [.22,.78]:
        gbox('Delivery gate brace',(-1,y,4.80),(1.90,.10,.08),mats['darkwood'],.008)
    # Raised/sloping lean-to canopy, with every support resting on the ground.
    for x in [-7.38,-1.12]:
        for z in [-4.30,.78]:
            h=3.36 if z<0 else 3.14
            gbox('Canopy grounded post',(x,h/2,z),(.18,h,.18),mats['darkwood'],.018)
            gbox('Canopy stone footing',(x,.08,z),(.32,.16,.32),mats['stone'],.024)
    for z,h in [(-4.30,3.30),(.78,3.08)]:
        gbox('Canopy front rear beam',(-4.25,h,z),(6.6,.18,.18),mats['wood'],.015)
    for x in [-7.38,-5.82,-4.25,-2.68,-1.12]:
        roof=gbox('Canopy open rafters',(x,3.27,-1.76),(.12,.15,5.55),mats['woodlight'],.012)
        roof.rotation_euler.x=.0433
    for i in range(18):
        roof=gbox('Canopy roof plank',(-7.54+(i+.5)*6.58/18,3.40,-1.76),
                  (6.58/18-.008,.095,5.72),mats['roof'] if i%3==0 else mats['wood'],.01)
        roof.rotation_euler.x=.0433
    for x in [-7.38,-1.12]:
        for z in [-4.30,.78]:
            beam('Canopy diagonal brace',godot((x,2.55,z)),godot((x+(.5 if x<-4 else -.5),3.12,z)),.055,mats['wood'],8)
    # Craft stations arranged along the canopy, leaving the central yard open.
    table(-4,-.8,mats,2.05,1.10,.90,'Courtyard craft bench')
    table(-6.5,-.8,mats,1.15,1.10,.90,'Courtyard armor bench')
    hotspot('bench',(-4,.90,-.8))
    hotspot('armor_bench',(-6.5,.90,-.8))
    # Forge occupies the rear wall. Its firebox faces the open yard (+Z).
    gbox('Courtyard forge plinth',(-5.8,.43,-3.50),(1.65,.86,1.15),mats['stone'],.055)
    for x in [-6.46,-5.14]:
        gbox('Courtyard forge pier',(x,1.20,-3.50),(.30,1.0,1.15),mats['stone'],.035)
    gbox('Courtyard forge lintel',(-5.8,1.75,-3.50),(1.65,.30,1.15),mats['stone'],.04)
    gbox('Courtyard forge chimney',(-5.8,2.55,-3.78),(1.15,1.4,.60),mats['stone'],.03)
    gbox('Courtyard forge firebox',(-5.8,.99,-3.55),(1.1,.70,.65),mats['ink'],.008)
    for i in range(9):
        sphere('Courtyard forge coal',godot((-6.18+(i%3)*.36,.92+(i//3)*.045,-3.12)),
               (.13,.07,.07),mats['fire'],8,4)
    hotspot('upgrade',(-5.8,1,-2.9))
    cyl('Courtyard anvil stump',godot((-2.6,.37,-2.4)),.34,.74,mats['wood'],10)
    gbox('Courtyard anvil foot',(-2.6,.79,-2.4),(.58,.12,.42),mats['darkmetal'])
    gbox('Courtyard anvil waist',(-2.6,.91,-2.4),(.32,.20,.27),mats['steel'])
    gbox('Courtyard anvil face',(-2.6,1.04,-2.4),(.72,.12,.37),mats['steel'])
    sphere('Courtyard anvil horn',godot((-2.16,1.04,-2.4)),(.29,.12,.065),mats['steel'],10,5)
    for x,z in [(-7.1,2.2),(-6.3,2.2),(-3.9,-3.8)]: crate(x,z,mats)
    for i in range(5):
        gbox('Yard iron billet',(-6.83+i*.15,.99,-.75),(.12,.10,.42),mats['steel'],.012)
    for i in range(4):
        beam('Yard stacked timber',godot((-6.0+i*.12,.16,2.25)),godot((-6.0+i*.12,.16,3.70)),.085,mats['woodlight'],8)
    # Shop furnishing is at the other end of the same collision world.
    table(4.6,.2,mats,4.4,.85,1.0,'Indoor sales counter')
    gbox('Indoor counter front',(4.6,.54,.65),(4.30,.84,.075),mats['wood'],.015)
    for x in [2.65,3.6,4.6,5.6,6.55]:
        gbox('Indoor counter panel trim',(x,.54,.70),(.045,.76,.025),mats['woodlight'],.004)
    hotspot('customer',(4.6,1.45,1.22))
    shelf(6.5,-4.4,mats)
    hotspot('inventory',(6.5,1.2,-4.1))
    gbox('Shop orders board',(2.1,1.6,-4.70),(1.20,1.15,.10),mats['wood'])
    for i in range(4):
        x=1.85+(i%2)*.48; y=1.35+(i//2)*.48
        gbox('Shop order parchment',(x,y,-4.63),(.35,.38,.015),mats['linen'],.003)
        sphere('Shop order pin',godot((x,y+.14,-4.61)),(.018,.012,.018),mats['brass'],6,4)
    hotspot('orders',(2.1,1.6,-4.5))
    gbox('Shop party tool rack',(4.4,1.6,-4.70),(1.65,1.25,.12),mats['wood'])
    for i in range(5):
        x=3.82+i*.29
        beam('Shop party tool shaft',godot((x,1.10,-4.60)),godot((x,1.95,-4.60)),.026,mats['woodlight'],8)
        gbox('Shop party tool head',(x,1.97,-4.60),(.18,.12,.08),mats['steel'],.015)
    hotspot('party',(4.4,1.5,-4.5))
    table(3,3.7,mats,2.0,1.1,.90,'Map desk')
    hotspot('map',(3,1.05,3.7))
    gbox('Chronicle leather cover',(2.3,.99,3.7),(.42,.075,.32),mats['leather'],.012)
    gbox('Chronicle pages',(2.3,1.032,3.7),(.38,.018,.29),mats['linen'],.003)
    hotspot('journal',(2.3,1.0,3.7))
    # Rest bench is a real seat on courtyard paving, clear of the gate approach.
    for x in [-3.74,-2.46]:
        for z in [3.48,3.88]:
            gbox('Rest seat grounded leg',(x,.19,z),(.10,.38,.10),mats['darkwood'],.012)
    for i in range(3):
        gbox('Rest seat plank',(-3.1,.41,3.48+i*.19),(1.65,.10,.17),mats['woodlight'],.012)
    for x in [-3.80,-2.40]:
        gbox('Rest seat back post',(x,.65,3.95),(.10,.90,.10),mats['darkwood'],.012)
    gbox('Rest seat backrest',(-3.1,.80,3.95),(1.65,.22,.07),mats['wood'],.012)
    hotspot('wait',(-3.1,.8,3.7))
    hotspot('city',(-1,1,4.5))
    for x,y,z in [(1.0,2.25,-4.60),(7.65,2.35,.8),(-7.1,2.45,-4.1)]:
        lantern(x,y,z,mats)
    asset_root['layout']='single continuous courtyard under canopy plus adjoining indoor shop'
    asset_root['floor_top_y']=0.0
    asset_root['door_bottom_y']=0.02
    asset_root['door_clear_opening_z']=[-3.2,-1.4]
    asset_root['door_open_degrees']=90
    export('lavka.glb')


def supplier_house(kind, mats):
    begin(kind)
    iron = kind == 'ironworks'
    width = 4.4 if iron else 5.2
    gbox('Foundation',(0,.17,0),(width,.34,3.8),mats['stone'])
    gbox('House walls',(0,1.58,0),(width,2.50,3.8),mats['plaster' if iron else 'wood'])
    # Gabled roof, with eaves overhanging both ends.
    span = width/2+.24
    verts = [godot((x,y,z)) for z in [-2.16,2.16]
             for x,y in [(-span,2.78),(0,4.14),(span,2.78)]]
    mesh('Pitched roof',verts,[(0,1,2),(5,4,3),(0,3,4,1),(1,4,5,2),(2,5,3,0)],mats['roof' if iron else 'darkwood'])
    for x in [-width/2+.08,-.95,1.02,width/2-.08]:
        gbox('Facade timber',(x,1.55,-1.92),(.12,2.50,.12),mats['darkwood'])
    gbox('Counter opening',(0,1.62,-1.93),(1.85,1.16,.11),mats['ink'])
    gbox('Service sill',(0,1.04,-2.14),(2.15,.14,.56),mats['woodlight'])
    gbox('Window canopy',(0,2.32,-2.18),(2.35,.15,.74),mats['roof' if iron else 'woodlight'])
    if iron:
        gbox('Masonry chimney',(1.35,3.1,.42),(.76,2.55,.8),mats['stone'])
        gbox('Chimney cap',(1.35,4.4,.42),(.89,.18,.94),mats['darkmetal'])
        for i in range(3):
            gbox('Iron ingot',(-.48+i*.34,1.19,-2.24),(.29,.13,.23),mats['steel'],.035)
    elif kind == 'bakery':
        gbox('Brick oven chimney',(-1.3,3.42,.45),(.85,2.1,.84),mats['pottery'])
        for i in range(4):
            sphere('Golden loaf',godot((-.66+i*.43,1.22,-2.16)),(.19,.13,.105),mats['woodlight'])
        for i in range(7):
            gbox('Striped canvas',(-.99+i*.33,2.43,-2.19),(.33,.07,.8),mats['linen' if i%2 else 'pottery'])
    else:
        for i in range(5):
            beam('Stacked timber',godot((-2.34,.19+.27*(i//3),-2.27+.25*(i%3))),
                 godot((-1.03,.19+.27*(i//3),-2.27+.25*(i%3))),.14,mats['woodlight'],10)
        for i in range(3):
            gbox('Sawn board',(.32,1.15+i*.08,-2.16),(.93,.075,.22),mats['woodlight'],.008)
    hotspot(kind,(0,1.62,-2.25))
    export(kind+'.glb')


def material_palette():
    """A shared original palette for full builds and incremental room exports."""
    return {
      'wood':material('Warm oak','765137'), 'woodlight':material('Honey oak','aa7950'),
      'darkwood':material('Dark endgrain','432f25'), 'plaster':material('Lime plaster','b6a48b'),
      'stone':material('Slate','777976'), 'steel':material('Forged steel','9caeae',.72,.35),
      'darkmetal':material('Black iron','303b3c',.65,.48), 'brass':material('Brass','c2a15d',.65,.32),
      'leather':material('Brown leather','49382b'), 'trousers':material('Trousers','494d49'),
      'linen':material('Parchment linen','e1cfa6'), 'ivory':material('Ivory','e5dbc6'),
      'ink':material('Ink charcoal','24272a'), 'pottery':material('Clay','ad6f4a'),
      'glass':material('Sage glass','65988a',.12,.25), 'leaf':material('Herbs','4c704b'),
      'glow':material('Lantern amber','ffd08a',0,.6,1.5),
      'fire':material('Forge embers','ff6d21',0,.7,2.0),
      'window':material('Daylight window','bed5d2',0,.7,.5),
      'earth':material('Map earth','94754d'), 'grass':material('Map meadow','7b8b5f'),
      'sand':material('Map road','bda775'), 'roof':material('Town terracotta','955640'),
    }


def build_actors():
    global scene
    sources = [s for s in bpy.data.scenes if any(obj.get("character_id") for obj in s.objects)]
    if len(sources) != 1:
        raise RuntimeError("Open art_source/shop_keeper_3d.blend with one character scene")
    scene = sources[0]
    bpy.context.window.scene = scene
    path = OUT / "manifest.json"
    manifest = json.loads(path.read_text(encoding="utf8"))
    roots = {obj["character_id"]: obj for obj in scene.objects if "character_id" in obj}
    for name in LOOKS:
        export_packed(roots[name], f"characters/{name}.glb", character_group)
    for kind in ("sword", "axe", "staff", "shield"):
        for variant in ("standard", "reinforced"):
            name = f"{kind}_{variant}"
            export_packed(scene.objects[name], f"items/{name}.glb", item_group)
    if "PatrolGear" in scene.objects:
        export_packed(scene.objects["PatrolGear"], "patrol.glb", lambda _: "GuardKit")
    else:
        patrol_gear(material_palette())
    updates = {item["path"]: item for item in exports}
    manifest["exports"] = [updates.pop(item["path"], item) for item in manifest["exports"]]
    manifest["exports"].extend(updates.values())
    path.write_text(json.dumps(manifest, indent=2), encoding="utf8")


def build_lavka():
    """Incrementally export only the continuous lavka, leaving old GLBs alone."""
    global scene
    random.seed(405)
    old_scene=bpy.context.scene
    scene=bpy.data.scenes.new('ShopKeeperCourtyard')
    bpy.context.window.scene=scene
    scene.unit_settings.system='METRIC'
    scene.unit_settings.scale_length=1.0
    scene['previous_scene']=old_scene.name
    courtyard_shop(material_palette())
    manifest_path=OUT/'manifest.json'
    manifest=json.loads(manifest_path.read_text(encoding='utf8')) if manifest_path.exists() else {'schema':1,'exports':[]}
    manifest['exports']=[entry for entry in manifest['exports'] if entry['path']!='lavka.glb']+[exports[-1]]
    manifest['active_environment']='lavka.glb'
    manifest['continuous_space']=True
    manifest_path.write_text(json.dumps(manifest,indent=2),encoding='utf8')
    source=ROOT/'art_source'
    source.mkdir(parents=True,exist_ok=True)
    (source/'.gdignore').touch()
    bpy.ops.wm.save_as_mainfile(filepath=str(source/'shop_keeper_3d.blend'))
    print('LAVKA COMPLETE: one continuous grounded courtyard/shop, previous scene preserved:',old_scene.name)


def build():
    global scene
    random.seed(405)
    old_scene=bpy.context.scene
    scene=bpy.data.scenes.new("ShopKeeper3D")
    bpy.context.window.scene=scene
    scene.unit_settings.system='METRIC'
    scene.unit_settings.scale_length=1.0
    scene['purpose']='Original game assets, Blender Z-up to glTF/Godot Y-up'
    scene['previous_scene']=old_scene.name
    mats=material_palette()
    for name in ['workshop','shop','workbench','map']: room(name,mats)
    courtyard_shop(mats)
    for kind in ["ironworks","timberyard","bakery"]: supplier_house(kind,mats)
    for id,look in LOOKS.items(): character(id,look,mats)
    for kind in ['sword','axe','staff','shield']:
        for reinforced in [False,True]: item_model(kind,reinforced,mats)
    patrol_gear(mats)
    manifest={"schema":1,"style":"original faceted craft diorama","units":"metres",
      "source_generator":"tools/build_shop_3d.py","coordinates":"Blender(x,y,z) -> Godot(x,z,-y)",
      "character_forward":"Godot +Z","character_height":1.85,
      "grips":{"WeaponGrip":[.43,.94,.04],"OffhandGrip":[-.43,.94,.04]},
      "item_up":"Godot +Y","item_origin":"hand grip / shield back centre",
      "active_environment":"lavka.glb","continuous_space":True,
      "exports":exports}
    OUT.mkdir(parents=True,exist_ok=True)
    (OUT/'manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf8')
    # Present the complete workshop in Blender; preserve every other generated asset hidden.
    for obj in scene.objects:
        root=obj
        while root.parent: root=root.parent
        obj.hide_set(root.name.split('.')[0]!='workshop')
        obj.hide_render = root.name.split('.')[0]!='workshop'
    scene['asset_output']=str(OUT)
    # Save the editable source while keeping the user's original scene in the file.
    source=ROOT/'art_source'
    source.mkdir(parents=True,exist_ok=True)
    (source/'.gdignore').touch()
    camera_data=bpy.data.cameras.new('Workshop preview')
    camera=bpy.data.objects.new('Workshop preview',camera_data)
    scene.collection.objects.link(camera)
    camera.location=godot((8,7,10))
    camera.rotation_euler=(Vector(godot((0,1,0)))-camera.location).to_track_quat('-Z','Y').to_euler()
    camera_data.type='ORTHO'
    camera_data.ortho_scale=13
    scene.camera=camera
    for name,pos,power,size in [('Warm key',(1,-4,8),1500,7),('Soft fill',(-5,-1,5),700,6)]:
        light_data=bpy.data.lights.new(name,'AREA')
        light_data.energy=power
        light_data.shape='DISK'
        light_data.size=size
        light=bpy.data.objects.new(name,light_data)
        scene.collection.objects.link(light)
        light.location=pos
        light.rotation_euler=(-light.location).to_track_quat('-Z','Y').to_euler()
    scene.render.resolution_x=1280
    scene.render.resolution_y=720
    scene.render.resolution_percentage=100
    bpy.ops.wm.save_as_mainfile(filepath=str(source/'shop_keeper_3d.blend'))
    print("SHOP3D COMPLETE",len(exports),"exports",sum(x['triangles'] for x in exports),"triangles total")
    print("Previous scene preserved:",old_scene.name)


if __name__ == '__main__':
    if "--actors-only" in sys.argv:
        build_actors()
    else:
        build()
