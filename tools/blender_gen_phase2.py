"""
Phase 2 Blender Asset Generator for Party Royale 3D (Stylized Toy PBR)
Generates all 21 .glb assets into assets/models/ within AGENTS.md triangle budgets.
Blender 4.1+ / 5.x compatible (no mesh.use_auto_smooth; uses clean bevels + smooth shading + outward normals).
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler


PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODELS_DIR = os.path.join(PROJECT_ROOT, "assets", "models")
os.makedirs(MODELS_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, rgba: tuple, roughness: float = 0.4, metallic: float = 0.0,
             emission: tuple = None, emission_strength: float = 0.0):
    mat = bpy.data.materials.new(name=name)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if emission is not None and emission_strength > 0.0:
            if "Emission Color" in bsdf.inputs:
                bsdf.inputs["Emission Color"].default_value = emission
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def create_obj(name: str, bm: bmesh.types.BMesh, mat=None, smooth: bool = True):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    if smooth:
        for poly in mesh.polygons:
            poly.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    if mat is not None:
        obj.data.materials.append(mat)
    return obj


def add_cyl(name: str, r1: float, r2: float, depth: float, segs: int, loc: tuple, mat,
            bevel: float = 0.02, rot: tuple = (0.0, 0.0, 0.0), smooth: bool = True, bevel_segs: int = 1):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=bevel_segs, affect='EDGES', clamp_overlap=True)
    rot_m = Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=rot_m, verts=bm.verts)
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(loc))
    return create_obj(name, bm, mat, smooth=smooth)


def add_box(name: str, size: tuple, loc: tuple, mat, bevel: float = 0.02,
            rot: tuple = (0.0, 0.0, 0.0), smooth: bool = True, bevel_segs: int = 1):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    scale_m = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.transform(bm, matrix=scale_m, verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=bevel_segs, affect='EDGES', clamp_overlap=True)
    rot_m = Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=rot_m, verts=bm.verts)
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(loc))
    return create_obj(name, bm, mat, smooth=smooth)


def add_sphere(name: str, r: float, loc: tuple, scale: tuple, mat, u: int = 16, v: int = 10,
               rot: tuple = (0.0, 0.0, 0.0), smooth: bool = True):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=r)
    scale_m = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    rot_m = Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=rot_m @ scale_m, verts=bm.verts)
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(loc))
    return create_obj(name, bm, mat, smooth=smooth)


def add_ico(name: str, r: float, subdiv: int, loc: tuple, scale: tuple, mat,
            rot: tuple = (0.0, 0.0, 0.0), smooth: bool = False):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=r)
    scale_m = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    rot_m = Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=rot_m @ scale_m, verts=bm.verts)
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(loc))
    return create_obj(name, bm, mat, smooth=smooth)


def join_all_to_single_mesh(target_name: str):
    objs = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    if len(objs) <= 1:
        if objs:
            objs[0].name = target_name
        return
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = target_name


def count_scene_tris() -> int:
    total = 0
    for obj in bpy.context.scene.objects:
        if obj.type == 'MESH':
            obj.data.calc_loop_triangles()
            total += len(obj.data.loop_triangles)
    return total


def export_glb(filename: str, merge_single: bool = False):
    if merge_single:
        join_all_to_single_mesh(os.path.splitext(filename)[0])
    bpy.ops.object.select_all(action='SELECT')
    if bpy.context.selected_objects:
        bpy.context.view_layer.objects.active = bpy.context.selected_objects[0]
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    tris = count_scene_tris()
    out_path = os.path.join(MODELS_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format='GLB',
        export_yup=True,
        export_apply=True,
        export_materials='EXPORT',
    )
    print(f"[ASSET] {filename:<22} | {tris:5d} tris")
    return tris


# ==============================================================================
# A. PAWN & 4 HAT PERKS
# ==============================================================================

def gen_pawn_base():
    clear_scene()
    # PBR Toy materials
    m_body = make_mat("BodyColor", (0.90, 0.24, 0.28, 1.0), roughness=0.35)
    m_accent = make_mat("AccentColor", (0.98, 0.78, 0.22, 1.0), roughness=0.38)
    m_skin = make_mat("SkinMat", (1.0, 0.85, 0.72, 1.0), roughness=0.45)
    m_blush = make_mat("BlushMat", (0.96, 0.52, 0.56, 1.0), roughness=0.5)
    m_shoe = make_mat("ShoeMat", (0.16, 0.19, 0.27, 1.0), roughness=0.42)
    m_eye = make_mat("EyeDark", (0.04, 0.04, 0.06, 1.0), roughness=0.08)
    m_white = make_mat("EyeWhite", (1.0, 1.0, 1.0, 1.0), roughness=0.1)

    # Rounded base shoes (touching Z = 0.0)
    for side, sx in (("L", -0.15), ("R", 0.15)):
        add_sphere(f"Shoe_{side}", 0.115, (sx, 0.04, 0.085), (0.95, 1.35, 0.74), m_shoe, u=14, v=10)

    # Smooth toy torso (Z = 0.15 .. 0.70)
    add_cyl("Torso", 0.29, 0.20, 0.54, 18, (0.0, 0.0, 0.42), m_body, bevel=0.06)

    # Cute scarf/collar around neck (AccentColor)
    add_cyl("ScarfRing", 0.22, 0.23, 0.09, 18, (0.0, 0.0, 0.68), m_accent, bevel=0.03)
    add_box("ScarfTail", (0.11, 0.06, 0.22), (0.12, 0.20, 0.56), m_accent, bevel=0.02, rot=(0.25, 0.0, -0.25))

    # Cute stubby arms/mittens
    for side, sx in (("L", -0.32), ("R", 0.32)):
        add_sphere(f"Hand_{side}", 0.10, (sx, 0.04, 0.47), (0.85, 0.95, 1.15), m_body, u=12, v=8)

    # Chibi Head (centered at Z = 0.96, radius 0.27 -> top at Z = 1.23m, hat mount at Z = 1.18m)
    add_sphere("Head", 0.27, (0.0, 0.0, 0.96), (1.04, 1.0, 0.98), m_skin, u=20, v=14)

    # Glossy eyes + catchlights + rosy cheeks facing +Y (= -Z in Godot)
    for side, sx in (("L", -0.10), ("R", 0.10)):
        add_sphere(f"Eye_{side}", 0.044, (sx, 0.242, 0.97), (0.88, 0.65, 1.12), m_eye, u=12, v=8)
        add_sphere(f"Catchlight_{side}", 0.015, (sx + 0.014, 0.268, 0.99), (1.0, 0.7, 1.0), m_white, u=8, v=6)
        add_sphere(f"Cheek_{side}", 0.042, (sx * 1.55, 0.225, 0.90), (1.1, 0.45, 0.75), m_blush, u=10, v=6)

    export_glb("pawn_base.glb")


def gen_hat_pirate():
    clear_scene()
    m_navy = make_mat("PirateNavy", (0.09, 0.12, 0.22, 1.0), roughness=0.55)
    m_gold = make_mat("GoldTrim", (0.96, 0.76, 0.18, 1.0), roughness=0.25, metallic=0.85)
    m_bone = make_mat("SkullBone", (0.96, 0.95, 0.90, 1.0), roughness=0.38)

    # Crown dome sitting on origin (0,0,0)
    add_sphere("PirateDome", 0.22, (0.0, 0.0, 0.08), (1.0, 1.0, 0.78), m_navy, u=14, v=8)
    # 3-corner tricorn brim flaps (front, back-left, back-right)
    add_box("BrimFront", (0.56, 0.10, 0.22), (0.0, 0.21, 0.11), m_navy, bevel=0.025, rot=(-0.22, 0.0, 0.0))
    add_box("BrimLeft", (0.52, 0.10, 0.20), (-0.19, -0.11, 0.10), m_navy, bevel=0.025, rot=(-0.22, 0.0, 2.1))
    add_box("BrimRight", (0.52, 0.10, 0.20), (0.19, -0.11, 0.10), m_navy, bevel=0.025, rot=(-0.22, 0.0, -2.1))
    # Gold rim trim bar across front
    add_box("GoldTrimFront", (0.58, 0.04, 0.045), (0.0, 0.24, 0.21), m_gold, bevel=0.01, rot=(-0.22, 0.0, 0.0))
    # Stylized skull + crossbones in front (+Y)
    add_sphere("SkullHead", 0.065, (0.0, 0.275, 0.13), (1.0, 0.7, 0.95), m_bone, u=10, v=8)
    add_box("Bone1", (0.16, 0.025, 0.025), (0.0, 0.265, 0.10), m_bone, bevel=0.005, rot=(0.0, 0.45, 0.0))
    add_box("Bone2", (0.16, 0.025, 0.025), (0.0, 0.265, 0.10), m_bone, bevel=0.005, rot=(0.0, -0.45, 0.0))
    export_glb("hat_pirate.glb")


def gen_hat_wizard():
    clear_scene()
    m_purple = make_mat("WizardPurple", (0.30, 0.12, 0.56, 1.0), roughness=0.52)
    m_gold = make_mat("WizardGold", (0.98, 0.80, 0.16, 1.0), roughness=0.25, metallic=0.85,
                      emission=(1.0, 0.82, 0.22, 1.0), emission_strength=0.45)

    # Wide wizard brim
    add_cyl("WizardBrim", 0.38, 0.36, 0.045, 12, (0.0, 0.0, 0.02), m_purple, bevel=0.015)
    # Gold band
    add_cyl("WizardBand", 0.22, 0.20, 0.06, 12, (0.0, 0.0, 0.07), m_gold, bevel=0.0)
    # Gently curved 3-segment pointed cone
    add_cyl("ConeLow", 0.21, 0.13, 0.22, 10, (0.0, -0.02, 0.19), m_purple, bevel=0.0, rot=(0.12, 0.0, 0.0))
    add_cyl("ConeMid", 0.13, 0.06, 0.20, 10, (0.0, -0.07, 0.37), m_purple, bevel=0.0, rot=(0.35, 0.0, 0.0))
    add_cyl("ConeTip", 0.06, 0.01, 0.16, 8, (0.0, -0.15, 0.51), m_purple, bevel=0.0, rot=(0.62, 0.0, 0.0))
    # Star emblem on front
    add_ico("StarEmblem", 0.055, 1, (0.0, 0.215, 0.09), (1.0, 0.45, 1.0), m_gold, smooth=False)
    export_glb("hat_wizard.glb")


def gen_hat_engineer():
    clear_scene()
    m_yellow = make_mat("SafetyYellow", (0.98, 0.76, 0.08, 1.0), roughness=0.32)
    m_metal = make_mat("GoggleMetal", (0.35, 0.38, 0.44, 1.0), roughness=0.30, metallic=0.80)
    m_lens = make_mat("GoggleLens", (0.14, 0.82, 0.96, 1.0), roughness=0.12, metallic=0.15,
                      emission=(0.14, 0.82, 0.96, 1.0), emission_strength=0.35)

    # Hard hat dome + front visor + top safety ridge
    add_sphere("HelmetDome", 0.255, (0.0, 0.0, 0.02), (1.02, 1.06, 0.86), m_yellow, u=12, v=8)
    add_cyl("HelmetBrim", 0.28, 0.27, 0.035, 12, (0.0, 0.04, 0.01), m_yellow, bevel=0.0)
    add_box("TopRidge", (0.075, 0.36, 0.07), (0.0, 0.0, 0.22), m_yellow, bevel=0.015)
    # Goggle strap + 2 glossy cyan lenses on front (+Y)
    add_cyl("Strap", 0.262, 0.262, 0.045, 12, (0.0, 0.0, 0.10), m_metal, bevel=0.0)
    for side, sx in (("L", -0.095), ("R", 0.095)):
        add_cyl(f"Rim_{side}", 0.068, 0.068, 0.055, 10, (sx, 0.25, 0.11), m_metal, bevel=0.0, rot=(math.pi / 2, 0.0, 0.0))
        add_cyl(f"Lens_{side}", 0.052, 0.052, 0.062, 10, (sx, 0.255, 0.11), m_lens, bevel=0.0, rot=(math.pi / 2, 0.0, 0.0))
    export_glb("hat_engineer.glb")


def gen_hat_jester():
    clear_scene()
    m_red = make_mat("JesterRed", (0.90, 0.16, 0.24, 1.0), roughness=0.40)
    m_yellow = make_mat("JesterYellow", (0.98, 0.82, 0.12, 1.0), roughness=0.38)
    m_gold = make_mat("JesterBell", (0.98, 0.78, 0.16, 1.0), roughness=0.22, metallic=0.88)

    # Base headband
    add_cyl("JesterBand", 0.25, 0.24, 0.08, 12, (0.0, 0.0, 0.04), m_gold, bevel=0.0)
    # 3 curved prongs (Left red, Right yellow, Back red)
    prongs = [
        ("L", -1.0, 0.0, m_red, 0.0),
        ("R", 1.0, 0.0, m_yellow, 0.0),
        ("B", 0.0, -1.0, m_red, 0.0),
    ]
    for tag, dx, dy, mat, _ in prongs:
        p1 = (dx * 0.14, dy * 0.14, 0.18)
        r1 = (-dy * 0.55, dx * 0.55, 0.0)
        add_cyl(f"Prong1_{tag}", 0.10, 0.065, 0.24, 8, p1, mat, bevel=0.0, rot=r1)
        p2 = (dx * 0.30, dy * 0.30, 0.27)
        r2 = (-dy * 1.35, dx * 1.35, 0.0)
        add_cyl(f"Prong2_{tag}", 0.065, 0.025, 0.22, 8, p2, mat, bevel=0.0, rot=r2)
        bell_pos = (dx * 0.42, dy * 0.42, 0.25)
        add_ico(f"Bell_{tag}", 0.052, 1, bell_pos, (1.0, 1.0, 1.0), m_gold, smooth=True)
    export_glb("hat_jester.glb")


# ==============================================================================
# B. CORE BOARD PROPS (DICE, TROPHY CHEST, COIN)
# ==============================================================================

def gen_dice_d6():
    clear_scene()
    m_ivory = make_mat("DiceIvory", (0.98, 0.96, 0.90, 1.0), roughness=0.25)
    m_pip = make_mat("PipDark", (0.10, 0.13, 0.20, 1.0), roughness=0.30)
    m_pip_red = make_mat("PipRed", (0.92, 0.14, 0.18, 1.0), roughness=0.28,
                         emission=(0.92, 0.14, 0.18, 1.0), emission_strength=0.25)

    # Centered at (0,0,0) for clean 3-axis tumbling spin, size 0.64m
    s = 0.64
    h = s * 0.5
    add_box("DiceBody", (s, s, s), (0.0, 0.0, 0.0), m_ivory, bevel=0.075)

    # Opposite faces sum to 7: +Z=1, -Z=6, +Y=2, -Y=5, +X=3, -X=4
    d = 0.15
    pip_layouts = {
        1: [(0, 0)],
        2: [(-d, -d), (d, d)],
        3: [(-d, -d), (0, 0), (d, d)],
        4: [(-d, -d), (d, -d), (-d, d), (d, d)],
        5: [(-d, -d), (d, -d), (0, 0), (-d, d), (d, d)],
        6: [(-d, -d), (d, -d), (-d, 0), (d, 0), (-d, d), (d, d)],
    }

    def place_face(face_num, axis, sign):
        for idx, (u, v) in enumerate(pip_layouts[face_num]):
            r = 0.078 if face_num == 1 else 0.048
            mat = m_pip_red if face_num == 1 else m_pip
            off = h - 0.008
            if axis == 'Z':
                pos = (u, v, sign * off)
                sc = (1.0, 1.0, 0.35)
            elif axis == 'Y':
                pos = (u, sign * off, v)
                sc = (1.0, 0.35, 1.0)
            else:
                pos = (sign * off, u, v)
                sc = (0.35, 1.0, 1.0)
            add_ico(f"Pip_{face_num}_{idx}", r, 1, pos, sc, mat, smooth=True)

    place_face(1, 'Z', 1)
    place_face(6, 'Z', -1)
    place_face(2, 'Y', 1)
    place_face(5, 'Y', -1)
    place_face(3, 'X', 1)
    place_face(4, 'X', -1)
    export_glb("dice_d6.glb")


def gen_trophy_chest():
    clear_scene()
    m_wood = make_mat("ChestWood", (0.34, 0.18, 0.09, 1.0), roughness=0.72)
    m_gold = make_mat("ChestGold", (0.98, 0.78, 0.16, 1.0), roughness=0.24, metallic=0.88)
    m_glow = make_mat("TrophyGlow", (1.0, 0.86, 0.25, 1.0), roughness=0.18, metallic=0.85,
                      emission=(1.0, 0.82, 0.20, 1.0), emission_strength=0.9)

    # Lower chest box (Z = 0.0 .. 0.62)
    add_box("ChestBase", (1.24, 0.86, 0.60), (0.0, 0.0, 0.30), m_wood, bevel=0.04)
    # Metallic gold straps on base
    for sx in (-0.42, 0.42):
        add_box(f"BaseStrap_{sx}", (0.11, 0.90, 0.62), (sx, 0.0, 0.31), m_gold, bevel=0.015)
    add_box("BaseRim", (1.28, 0.90, 0.08), (0.0, 0.0, 0.58), m_gold, bevel=0.015)
    # Front big gold lock plate (+Y)
    add_box("FrontLock", (0.24, 0.10, 0.26), (0.0, 0.45, 0.56), m_gold, bevel=0.02)

    # Peeking golden trophy/crown inside slightly visible
    add_cyl("TrophyCup", 0.16, 0.24, 0.30, 12, (0.0, 0.0, 0.66), m_glow, bevel=0.02)

    # Separate mesh object named "ChestLid" for Phase 3 animation!
    bm_lid = bmesh.new()
    # Domed half-cylinder lid built around Z = 0.62 .. 0.98
    bmesh.ops.create_cone(bm_lid, cap_ends=True, cap_tris=False, segments=14, radius1=0.43, radius2=0.43, depth=1.24)
    bmesh.ops.transform(bm_lid, matrix=Euler((0.0, math.pi / 2, 0.0), 'XYZ').to_matrix().to_4x4(), verts=bm_lid.verts)
    bmesh.ops.transform(bm_lid, matrix=Matrix.Diagonal((1.0, 1.0, 0.82, 1.0)), verts=bm_lid.verts)
    bmesh.ops.translate(bm_lid, verts=bm_lid.verts, vec=Vector((0.0, 0.0, 0.64)))
    create_obj("ChestLid", bm_lid, m_wood, smooth=True)

    # Gold bands on lid
    for sx in (-0.42, 0.42):
        add_cyl(f"LidStrap_{sx}", 0.45, 0.45, 0.11, 14, (sx, 0.0, 0.64), m_gold, bevel=0.01,
                rot=(0.0, math.pi / 2, 0.0))

    export_glb("trophy_chest.glb")


def gen_coin():
    clear_scene()
    m_gold = make_mat("CoinGold", (0.99, 0.80, 0.16, 1.0), roughness=0.24, metallic=0.86,
                      emission=(0.95, 0.72, 0.10, 1.0), emission_strength=0.18)
    m_rim = make_mat("CoinRim", (0.92, 0.68, 0.10, 1.0), roughness=0.28, metallic=0.88)

    # Standing upright coin, origin at bottom (0, 0, 0), diameter 0.56m
    add_cyl("CoinBody", 0.28, 0.28, 0.08, 16, (0.0, 0.0, 0.28), m_gold, bevel=0.012, rot=(math.pi / 2, 0.0, 0.0))
    add_cyl("CoinRimRing", 0.295, 0.295, 0.05, 16, (0.0, 0.0, 0.28), m_rim, bevel=0.0, rot=(math.pi / 2, 0.0, 0.0))
    # Embossed star/diamond center on both sides
    add_box("CoinStarA", (0.14, 0.11, 0.14), (0.0, 0.0, 0.28), m_rim, bevel=0.0, rot=(0.0, 0.0, 0.0))
    add_box("CoinStarB", (0.14, 0.11, 0.14), (0.0, 0.0, 0.28), m_rim, bevel=0.0, rot=(0.0, math.pi / 4, 0.0))
    export_glb("coin.glb", merge_single=True)


# ==============================================================================
# C. 6 BOARD TILES (DIAMETER ~2.2m, HEIGHT ~0.35m, ORIGIN AT BOTTOM CENTER)
# ==============================================================================

def _build_tile_base(rim_mat, core_mat, glow_mat, segs: int = 12):
    # Outer stone/wood/gold rim (radius 1.12m, height 0.32m)
    add_cyl("TileRim", 1.14, 1.08, 0.32, segs, (0.0, 0.0, 0.16), rim_mat, bevel=0.035)
    # Inner colored pad (top at Z = 0.35m)
    add_cyl("TileCore", 0.92, 0.90, 0.07, segs, (0.0, 0.0, 0.315), core_mat, bevel=0.0)
    # Subtle glowing ring around inner core
    add_cyl("TileGlowRing", 0.97, 0.95, 0.04, segs, (0.0, 0.0, 0.325), glow_mat, bevel=0.0)


def gen_tile_blue():
    clear_scene()
    m_rim = make_mat("StoneLight", (0.86, 0.85, 0.80, 1.0), roughness=0.82)
    m_core = make_mat("TileBlueCore", (0.14, 0.56, 0.96, 1.0), roughness=0.35)
    m_glow = make_mat("TileBlueGlow", (0.35, 0.82, 1.0, 1.0), roughness=0.25,
                      emission=(0.25, 0.78, 1.0, 1.0), emission_strength=0.6)
    _build_tile_base(m_rim, m_core, m_glow, segs=16)
    # Plus coin motif in center
    add_box("PlusA", (0.44, 0.12, 0.03), (0.0, 0.0, 0.355), m_glow, bevel=0.008)
    add_box("PlusB", (0.12, 0.44, 0.03), (0.0, 0.0, 0.355), m_glow, bevel=0.008)
    export_glb("tile_blue.glb")


def gen_tile_red():
    clear_scene()
    m_rim = make_mat("StoneDark", (0.32, 0.30, 0.34, 1.0), roughness=0.85)
    m_core = make_mat("TileRedCore", (0.88, 0.22, 0.18, 1.0), roughness=0.38)
    m_glow = make_mat("TileRedGlow", (1.0, 0.36, 0.18, 1.0), roughness=0.25,
                      emission=(1.0, 0.26, 0.14, 1.0), emission_strength=0.9)
    _build_tile_base(m_rim, m_core, m_glow, segs=16)
    # Raised X warning emblem
    add_box("CrossA", (0.56, 0.12, 0.035), (0.0, 0.0, 0.355), m_glow, bevel=0.008, rot=(0.0, 0.0, math.pi / 4))
    add_box("CrossB", (0.56, 0.12, 0.035), (0.0, 0.0, 0.355), m_glow, bevel=0.008, rot=(0.0, 0.0, -math.pi / 4))
    export_glb("tile_red.glb")


def gen_tile_item():
    clear_scene()
    m_rim = make_mat("BronzeRim", (0.76, 0.56, 0.24, 1.0), roughness=0.35, metallic=0.72)
    m_core = make_mat("TileItemCore", (0.54, 0.22, 0.88, 1.0), roughness=0.35)
    m_glow = make_mat("TileItemGlow", (0.82, 0.48, 1.0, 1.0), roughness=0.22,
                      emission=(0.76, 0.38, 1.0, 1.0), emission_strength=0.85)
    _build_tile_base(m_rim, m_core, m_glow, segs=12)
    # Raised diamond / gift motif at center
    add_box("Diamond", (0.42, 0.42, 0.04), (0.0, 0.0, 0.355), m_glow, bevel=0.01, rot=(0.0, 0.0, math.pi / 4))
    export_glb("tile_item.glb")


def gen_tile_chest():
    clear_scene()
    m_rim = make_mat("RoyalGold", (0.98, 0.78, 0.16, 1.0), roughness=0.24, metallic=0.88)
    m_core = make_mat("TileChestCore", (0.10, 0.78, 0.72, 1.0), roughness=0.30)
    m_glow = make_mat("TileChestGlow", (1.0, 0.90, 0.35, 1.0), roughness=0.20,
                      emission=(1.0, 0.86, 0.25, 1.0), emission_strength=1.15)
    _build_tile_base(m_rim, m_core, m_glow, segs=16)
    # Glowing inner rune ring + 4 cardinal gems
    for i in range(4):
        ang = i * math.pi / 2
        add_box(f"RuneGem_{i}", (0.14, 0.14, 0.045), (math.cos(ang) * 0.65, math.sin(ang) * 0.65, 0.36),
                m_glow, bevel=0.01, rot=(0.0, 0.0, math.pi / 4))
    export_glb("tile_chest.glb")


def gen_tile_chaos():
    clear_scene()
    m_rim = make_mat("HazardYellow", (0.96, 0.78, 0.10, 1.0), roughness=0.45)
    m_dark = make_mat("HazardBlack", (0.12, 0.11, 0.15, 1.0), roughness=0.65)
    m_glow = make_mat("ChaosGlow", (1.0, 0.56, 0.12, 1.0), roughness=0.25,
                      emission=(1.0, 0.48, 0.10, 1.0), emission_strength=0.95)
    _build_tile_base(m_rim, m_dark, m_glow, segs=12)
    # Stylized '?' embossed on top
    add_box("QTop", (0.36, 0.10, 0.04), (0.0, 0.26, 0.355), m_glow, bevel=0.008)
    add_box("QRight", (0.10, 0.24, 0.04), (0.13, 0.14, 0.355), m_glow, bevel=0.008)
    add_box("QMid", (0.20, 0.10, 0.04), (0.04, 0.02, 0.355), m_glow, bevel=0.008)
    add_box("QStem", (0.10, 0.16, 0.04), (0.0, -0.06, 0.355), m_glow, bevel=0.008)
    add_sphere("QDot", 0.065, (0.0, -0.26, 0.36), (1.0, 1.0, 0.45), m_glow, u=10, v=6)
    export_glb("tile_chaos.glb")


def gen_tile_shop():
    clear_scene()
    m_rim = make_mat("ShopWood", (0.56, 0.34, 0.16, 1.0), roughness=0.74)
    m_core = make_mat("ShopEmerald", (0.14, 0.72, 0.42, 1.0), roughness=0.36)
    m_gold = make_mat("ShopCoin", (0.98, 0.80, 0.18, 1.0), roughness=0.25, metallic=0.85,
                      emission=(0.98, 0.78, 0.16, 1.0), emission_strength=0.4)
    _build_tile_base(m_rim, m_core, m_gold, segs=16)
    # Embossed gold coin icon in center
    add_cyl("ShopIcon", 0.32, 0.32, 0.04, 14, (0.0, 0.0, 0.355), m_gold, bevel=0.01)
    export_glb("tile_shop.glb")


# ==============================================================================
# D. SUNNY ARCHIPELAGO ENVIRONMENT (ISLAND, BRIDGE, SHOP, PALM, ROCK, GRASS, TOTEM)
# ==============================================================================

def gen_island_terrain():
    clear_scene()
    m_grass = make_mat("IslandGrass", (0.24, 0.72, 0.28, 1.0), roughness=0.72)
    m_grass_hi = make_mat("IslandGrassHill", (0.30, 0.78, 0.30, 1.0), roughness=0.70)
    m_sand = make_mat("IslandSand", (0.94, 0.82, 0.52, 1.0), roughness=0.82)
    m_cliff = make_mat("IslandCliff", (0.52, 0.36, 0.22, 1.0), roughness=0.86)

    # 1. Main Island (Blender center (-2, 0), X ~ -15..+11.5, Y ~ -12..+12)
    # Flat grass top at Z = 0.0m!
    bm_top = bmesh.new()
    bmesh.ops.create_cone(bm_top, cap_ends=True, cap_tris=False, segments=28, radius1=12.6, radius2=12.8, depth=0.6)
    bmesh.ops.transform(bm_top, matrix=Matrix.Diagonal((1.08, 0.94, 1.0, 1.0)), verts=bm_top.verts)
    bmesh.ops.bevel(bm_top, geom=list(bm_top.edges), offset=0.14, segments=2, affect='EDGES', clamp_overlap=True)
    bmesh.ops.translate(bm_top, verts=bm_top.verts, vec=Vector((-2.0, 0.0, -0.30)))
    create_obj("MainIslandGrass", bm_top, m_grass, smooth=True)

    # Sandy beach rim just below grass
    bm_sand = bmesh.new()
    bmesh.ops.create_cone(bm_sand, cap_ends=True, cap_tris=False, segments=28, radius1=13.5, radius2=13.2, depth=0.55)
    bmesh.ops.transform(bm_sand, matrix=Matrix.Diagonal((1.09, 0.96, 1.0, 1.0)), verts=bm_sand.verts)
    bmesh.ops.bevel(bm_sand, geom=list(bm_sand.edges), offset=0.12, segments=2, affect='EDGES', clamp_overlap=True)
    bmesh.ops.translate(bm_sand, verts=bm_sand.verts, vec=Vector((-2.0, 0.0, -0.78)))
    create_obj("MainIslandSand", bm_sand, m_sand, smooth=True)

    # Warm brown stylized cliff body underneath
    bm_cliff = bmesh.new()
    bmesh.ops.create_cone(bm_cliff, cap_ends=True, cap_tris=False, segments=22, radius1=9.2, radius2=13.1, depth=3.2)
    bmesh.ops.transform(bm_cliff, matrix=Matrix.Diagonal((1.06, 0.94, 1.0, 1.0)), verts=bm_cliff.verts)
    bmesh.ops.translate(bm_cliff, verts=bm_cliff.verts, vec=Vector((-2.0, 0.0, -2.55)))
    create_obj("MainIslandCliff", bm_cliff, m_cliff, smooth=False)

    # Central gentle hill for Totem Statue (center (-2, 0), height +1.35m, radius ~3.8m)
    add_cyl("CentralHillLow", 4.1, 3.2, 0.75, 16, (-2.0, 0.0, 0.35), m_grass_hi, bevel=0.18)
    add_cyl("CentralHillTop", 2.9, 2.2, 0.65, 14, (-2.0, 0.0, 1.00), m_grass_hi, bevel=0.14)

    # 2. Shortcut Island on East side (center (+19.5, 0), radius ~5.4m X by ~6.8m Y)
    # Channel between Main (+11.8) and Shortcut (+14.3) is cleanly spanned by wood_bridge.glb!
    bm_s_top = bmesh.new()
    bmesh.ops.create_cone(bm_s_top, cap_ends=True, cap_tris=False, segments=20, radius1=5.4, radius2=5.5, depth=0.6)
    bmesh.ops.transform(bm_s_top, matrix=Matrix.Diagonal((0.96, 1.24, 1.0, 1.0)), verts=bm_s_top.verts)
    bmesh.ops.bevel(bm_s_top, geom=list(bm_s_top.edges), offset=0.12, segments=2, affect='EDGES', clamp_overlap=True)
    bmesh.ops.translate(bm_s_top, verts=bm_s_top.verts, vec=Vector((19.5, 0.0, -0.30)))
    create_obj("ShortcutIslandGrass", bm_s_top, m_grass, smooth=True)

    bm_s_sand = bmesh.new()
    bmesh.ops.create_cone(bm_s_sand, cap_ends=True, cap_tris=False, segments=20, radius1=6.1, radius2=5.9, depth=0.55)
    bmesh.ops.transform(bm_s_sand, matrix=Matrix.Diagonal((0.98, 1.25, 1.0, 1.0)), verts=bm_s_sand.verts)
    bmesh.ops.bevel(bm_s_sand, geom=list(bm_s_sand.edges), offset=0.10, segments=2, affect='EDGES', clamp_overlap=True)
    bmesh.ops.translate(bm_s_sand, verts=bm_s_sand.verts, vec=Vector((19.5, 0.0, -0.78)))
    create_obj("ShortcutIslandSand", bm_s_sand, m_sand, smooth=True)

    bm_s_cliff = bmesh.new()
    bmesh.ops.create_cone(bm_s_cliff, cap_ends=True, cap_tris=False, segments=16, radius1=3.8, radius2=5.8, depth=3.0)
    bmesh.ops.transform(bm_s_cliff, matrix=Matrix.Diagonal((0.96, 1.22, 1.0, 1.0)), verts=bm_s_cliff.verts)
    bmesh.ops.translate(bm_s_cliff, verts=bm_s_cliff.verts, vec=Vector((19.5, 0.0, -2.45)))
    create_obj("ShortcutIslandCliff", bm_s_cliff, m_cliff, smooth=False)

    export_glb("island_terrain.glb")


def gen_wood_bridge():
    clear_scene()
    m_plank = make_mat("BridgeWood", (0.60, 0.38, 0.18, 1.0), roughness=0.76)
    m_post = make_mat("BridgePost", (0.42, 0.25, 0.12, 1.0), roughness=0.78)
    m_rope = make_mat("BridgeRope", (0.86, 0.76, 0.52, 1.0), roughness=0.85)

    # Gently arched bridge spanning 5.8m along X, 2.4m wide along Y
    num_planks = 9
    for i in range(num_planks):
        t = (i / (num_planks - 1)) * 2.0 - 1.0  # -1..1
        px = t * 2.65
        pz = (1.0 - t * t) * 0.28 + 0.08
        tilt = -t * 0.12
        add_box(f"Plank_{i}", (0.52, 2.35, 0.12), (px, 0.0, pz), m_plank, bevel=0.015, rot=(0.0, tilt, 0.0))

    # 2 side beams underneath
    for sy in (-0.95, 0.95):
        add_box(f"Beam_{sy}", (5.6, 0.16, 0.16), (0.0, sy, 0.10), m_post, bevel=0.0)

    # 4 corner posts + 2 mid posts + rope handrails
    for sx in (-2.5, 0.0, 2.5):
        arch = 0.28 if sx == 0.0 else 0.08
        for sy in (-1.12, 1.12):
            add_cyl(f"Post_{sx}_{sy}", 0.11, 0.09, 1.05, 6, (sx, sy, arch + 0.48), m_post, bevel=0.0)

    for sy in (-1.12, 1.12):
        add_cyl(f"RopeL_{sy}", 0.045, 0.045, 2.6, 6, (-1.25, sy, 0.95), m_rope, bevel=0.0, rot=(0.0, 1.48, 0.0))
        add_cyl(f"RopeR_{sy}", 0.045, 0.045, 2.6, 6, (1.25, sy, 0.95), m_rope, bevel=0.0, rot=(0.0, -1.48, 0.0))

    export_glb("wood_bridge.glb")


def gen_shop_tent():
    clear_scene()
    m_wood = make_mat("StallWood", (0.56, 0.34, 0.16, 1.0), roughness=0.75)
    m_red = make_mat("AwningRed", (0.90, 0.20, 0.22, 1.0), roughness=0.55)
    m_white = make_mat("AwningWhite", (0.98, 0.96, 0.92, 1.0), roughness=0.55)
    m_potion = make_mat("PotionCyan", (0.14, 0.86, 0.95, 1.0), roughness=0.18,
                        emission=(0.14, 0.86, 0.95, 1.0), emission_strength=0.6)
    m_gift = make_mat("GiftPurple", (0.68, 0.26, 0.92, 1.0), roughness=0.35)
    m_gold = make_mat("ShopGold", (0.98, 0.80, 0.18, 1.0), roughness=0.25, metallic=0.85)

    # Counter base
    add_box("CounterBody", (2.4, 1.15, 0.92), (0.0, 0.0, 0.46), m_wood, bevel=0.04)
    add_box("CounterTop", (2.6, 1.32, 0.12), (0.0, 0.0, 0.96), m_wood, bevel=0.03)
    # 4 awning poles
    for sx in (-1.12, 1.12):
        for sy in (-0.48, 0.48):
            add_cyl(f"Pole_{sx}_{sy}", 0.07, 0.06, 2.25, 8, (sx, sy, 1.12), m_wood, bevel=0.01)
    # Red & white striped slanted awning roof
    for i in range(6):
        sx = -1.10 + i * 0.44
        mat = m_red if i % 2 == 0 else m_white
        add_box(f"Stripe_{i}", (0.43, 1.75, 0.12), (sx, 0.04, 2.30), mat, bevel=0.02, rot=(0.24, 0.0, 0.0))
    # Display items on counter
    add_sphere("Potion1", 0.16, (-0.65, 0.12, 1.18), (1.0, 1.0, 1.15), m_potion, u=10, v=8)
    add_box("GiftBox", (0.34, 0.34, 0.34), (0.55, 0.10, 1.19), m_gift, bevel=0.025)
    add_box("GiftRibbon", (0.37, 0.08, 0.37), (0.55, 0.10, 1.19), m_gold, bevel=0.01)
    export_glb("shop_tent.glb")


def gen_palm_tree():
    clear_scene()
    m_trunk = make_mat("PalmTrunk", (0.54, 0.36, 0.20, 1.0), roughness=0.80)
    m_leaf = make_mat("PalmLeaf", (0.18, 0.68, 0.24, 1.0), roughness=0.58)
    m_coco = make_mat("Coconut", (0.34, 0.20, 0.10, 1.0), roughness=0.72)

    # Gently curved 5-segment trunk
    segs = [
        (0.32, 0.27, 0.90, (0.00, 0.00, 0.45), (0.0, 0.06, 0.0)),
        (0.27, 0.22, 0.90, (0.08, 0.00, 1.30), (0.0, 0.14, 0.0)),
        (0.22, 0.18, 0.85, (0.24, 0.00, 2.12), (0.0, 0.22, 0.0)),
        (0.18, 0.14, 0.80, (0.46, 0.00, 2.88), (0.0, 0.28, 0.0)),
        (0.14, 0.11, 0.72, (0.70, 0.00, 3.56), (0.0, 0.22, 0.0)),
    ]
    for i, (r1, r2, h, loc, rot) in enumerate(segs):
        add_cyl(f"Trunk_{i}", r1, r2, h, 7, loc, m_trunk, bevel=0.0, rot=rot)

    crown = Vector((0.82, 0.0, 3.92))
    # 6 splayed palm fronds
    for i in range(6):
        ang = i * (TAU / 6.0)
        dx, dy = math.cos(ang), math.sin(ang)
        p1 = crown + Vector((dx * 0.72, dy * 0.72, 0.12))
        add_box(f"FrondA_{i}", (1.35, 0.44, 0.08), tuple(p1), m_leaf, bevel=0.0, rot=(0.0, -0.22, ang))
        p2 = crown + Vector((dx * 1.65, dy * 1.65, -0.18))
        add_box(f"FrondB_{i}", (1.05, 0.30, 0.06), tuple(p2), m_leaf, bevel=0.0, rot=(0.0, 0.48, ang))

    # 2 coconuts under crown
    add_ico("Coco1", 0.15, 1, (crown.x - 0.12, crown.y + 0.14, crown.z - 0.18), (1.0, 1.0, 1.1), m_coco, smooth=True)
    add_ico("Coco2", 0.14, 1, (crown.x + 0.14, crown.y - 0.10, crown.z - 0.20), (1.0, 1.0, 1.1), m_coco, smooth=True)

    # Merge to single multi-material mesh for MultiMeshInstance3D batching!
    export_glb("palm_tree.glb", merge_single=True)


def gen_tropical_rock():
    clear_scene()
    m_rock = make_mat("TropicalRock", (0.54, 0.56, 0.60, 1.0), roughness=0.86)
    m_moss = make_mat("RockMoss", (0.24, 0.68, 0.28, 1.0), roughness=0.75)

    add_ico("RockMain", 0.85, 1, (0.0, 0.0, 0.42), (1.15, 0.92, 0.74), m_rock, rot=(0.1, 0.2, 0.4), smooth=False)
    add_ico("RockSide", 0.52, 1, (0.72, 0.35, 0.26), (0.95, 0.85, 0.68), m_rock, rot=(0.3, 0.1, 1.2), smooth=False)
    add_ico("MossCap", 0.58, 1, (-0.05, 0.0, 0.82), (1.05, 0.85, 0.32), m_moss, rot=(0.0, 0.0, 0.3), smooth=False)
    export_glb("tropical_rock.glb", merge_single=True)


def gen_grass_tuft():
    clear_scene()
    m_grass = make_mat("GrassTuft", (0.28, 0.78, 0.26, 1.0), roughness=0.68)
    m_flower = make_mat("FlowerYellow", (1.0, 0.86, 0.20, 1.0), roughness=0.40,
                        emission=(1.0, 0.86, 0.20, 1.0), emission_strength=0.15)

    for i in range(5):
        ang = i * (TAU / 5.0)
        dx, dy = math.cos(ang) * 0.14, math.sin(ang) * 0.14
        add_cyl(f"Blade_{i}", 0.06, 0.01, 0.46, 4, (dx, dy, 0.20), m_grass, bevel=0.0,
                rot=(-math.sin(ang) * 0.35, math.cos(ang) * 0.35, ang), smooth=False)
    add_ico("FlowerBud", 0.08, 1, (0.04, 0.04, 0.36), (1.0, 1.0, 0.7), m_flower, smooth=False)
    export_glb("grass_tuft.glb", merge_single=True)


def gen_totem_statue():
    clear_scene()
    m_stone = make_mat("TotemStone", (0.58, 0.54, 0.48, 1.0), roughness=0.84)
    m_stone_dark = make_mat("TotemDark", (0.36, 0.32, 0.28, 1.0), roughness=0.86)
    m_gold = make_mat("TotemGold", (0.96, 0.76, 0.18, 1.0), roughness=0.26, metallic=0.85)
    m_eye = make_mat("TotemGlow", (0.14, 0.94, 0.88, 1.0), roughness=0.18,
                     emission=(0.14, 0.94, 0.88, 1.0), emission_strength=1.4)

    # Pedestal & main carved pillar
    add_cyl("TotemBase", 1.25, 1.05, 0.45, 10, (0.0, 0.0, 0.225), m_stone_dark, bevel=0.05, smooth=False)
    add_cyl("TotemPillar", 0.82, 0.72, 2.95, 10, (0.0, 0.0, 1.88), m_stone, bevel=0.05, smooth=False)
    # Carved Tiki brow, nose, mouth, and glowing eyes facing -Y (front) & +Y
    add_box("TikiBrow", (1.28, 0.34, 0.26), (0.0, 0.68, 2.75), m_stone_dark, bevel=0.03)
    add_box("TikiNose", (0.28, 0.32, 0.65), (0.0, 0.74, 2.22), m_stone, bevel=0.03)
    add_box("TikiMouth", (0.95, 0.24, 0.30), (0.0, 0.68, 1.52), m_stone_dark, bevel=0.025)
    for sx in (-0.34, 0.34):
        add_sphere(f"TikiEye_{sx}", 0.14, (sx, 0.72, 2.46), (1.1, 0.6, 0.9), m_eye, u=10, v=8)
    # Golden crown & 3 feather plumes on top
    add_cyl("TotemCrown", 0.78, 0.84, 0.24, 10, (0.0, 0.0, 3.45), m_gold, bevel=0.03)
    for i, sx in enumerate((-0.42, 0.0, 0.42)):
        h = 0.85 if i == 1 else 0.65
        add_box(f"Feather_{i}", (0.22, 0.10, h), (sx, 0.0, 3.55 + h * 0.45), m_gold, bevel=0.02,
                rot=(0.0, sx * 0.45, 0.0))

    export_glb("totem_statue.glb")


TAU = math.pi * 2.0


if __name__ == "__main__":
    print("=====================================================")
    print("  PHASE 2 BLENDER ASSET GENERATOR (21 GLB ASSETS)")
    print("=====================================================")
    gen_pawn_base()
    gen_hat_pirate()
    gen_hat_wizard()
    gen_hat_engineer()
    gen_hat_jester()
    gen_dice_d6()
    gen_trophy_chest()
    gen_coin()
    gen_tile_blue()
    gen_tile_red()
    gen_tile_item()
    gen_tile_chest()
    gen_tile_chaos()
    gen_tile_shop()
    gen_island_terrain()
    gen_wood_bridge()
    gen_shop_tent()
    gen_palm_tree()
    gen_tropical_rock()
    gen_grass_tuft()
    gen_totem_statue()
    print("=====================================================")
    print("  ALL 21 PHASE 2 ASSETS EXPORTED SUCCESSFULLY!")
    print("=====================================================")
