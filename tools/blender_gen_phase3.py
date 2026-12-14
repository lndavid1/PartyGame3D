"""
Phase 3 Blender Asset Generator for Party Royale 3D (Stylized Toy PBR)
Generates:
  1. assets/models/branch_arrow.glb (<= 350 tris)
  2. assets/models/trophy_cup.glb   (<= 800 tris)
  3. assets/models/podium_3d.glb    (<= 1200 tris)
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
            bevel: float = 0.0, rot: tuple = (0.0, 0.0, 0.0), smooth: bool = True):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect='EDGES', clamp_overlap=True)
    rot_m = Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=rot_m, verts=bm.verts)
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(loc))
    return create_obj(name, bm, mat, smooth=smooth)


def add_box(name: str, size: tuple, loc: tuple, mat, bevel: float = 0.0,
            rot: tuple = (0.0, 0.0, 0.0), smooth: bool = True):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    scale_m = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.transform(bm, matrix=scale_m, verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect='EDGES', clamp_overlap=True)
    rot_m = Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=rot_m, verts=bm.verts)
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(loc))
    return create_obj(name, bm, mat, smooth=smooth)


def count_scene_tris() -> int:
    total = 0
    for obj in bpy.context.scene.objects:
        if obj.type == 'MESH':
            obj.data.calc_loop_triangles()
            total += len(obj.data.loop_triangles)
    return total


def export_glb(filename: str):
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


def gen_branch_arrow():
    clear_scene()
    m_arrow = make_mat(
        "ArrowGlow",
        (1.0, 0.68, 0.10, 1.0),
        roughness=0.28,
        metallic=0.15,
        emission=(1.0, 0.60, 0.08, 1.0),
        emission_strength=0.85,
    )
    # Arrow pointing along +Y in Blender -> -Z (Forward) in Godot!
    # Shaft
    add_box("ArrowShaft", (0.28, 0.62, 0.16), (0.0, -0.22, 0.12), m_arrow, bevel=0.03)
    # Pointed triangular head (3-sided cone lying flat pointing +Y)
    add_cyl("ArrowHead", 0.44, 0.02, 0.56, 4, (0.0, 0.34, 0.12), m_arrow, bevel=0.02, rot=(-math.pi / 2, 0.0, 0.0))
    export_glb("branch_arrow.glb")


def gen_trophy_cup():
    clear_scene()
    m_wood = make_mat("TrophyWood", (0.28, 0.15, 0.08, 1.0), roughness=0.72)
    m_gold = make_mat(
        "TrophyGold",
        (0.99, 0.80, 0.18, 1.0),
        roughness=0.22,
        metallic=0.88,
        emission=(1.0, 0.78, 0.12, 1.0),
        emission_strength=0.25,
    )
    m_star = make_mat(
        "TrophyStar",
        (1.0, 0.94, 0.50, 1.0),
        roughness=0.18,
        metallic=0.85,
        emission=(1.0, 0.88, 0.30, 1.0),
        emission_strength=0.75,
    )

    # Dark wood plinth base (Z = 0.0 .. 0.22)
    add_cyl("BaseWood", 0.34, 0.28, 0.20, 10, (0.0, 0.0, 0.10), m_wood, bevel=0.015)
    add_cyl("BaseGoldRing", 0.27, 0.24, 0.06, 10, (0.0, 0.0, 0.22), m_gold, bevel=0.0)
    # Stem
    add_cyl("CupStem", 0.12, 0.08, 0.24, 8, (0.0, 0.0, 0.35), m_gold, bevel=0.0)
    # Cup chalice bowl
    add_cyl("CupBowl", 0.15, 0.36, 0.46, 10, (0.0, 0.0, 0.68), m_gold, bevel=0.02)
    add_cyl("CupRim", 0.38, 0.38, 0.06, 10, (0.0, 0.0, 0.92), m_gold, bevel=0.0)

    # 2 stylized handles on Left & Right
    for sx in (-1.0, 1.0):
        add_box(f"HandleTop_{sx}", (0.20, 0.055, 0.055), (sx * 0.40, 0.0, 0.82), m_gold, bevel=0.0)
        add_box(f"HandleSide_{sx}", (0.055, 0.055, 0.28), (sx * 0.48, 0.0, 0.68), m_gold, bevel=0.0)
        add_box(f"HandleBot_{sx}", (0.24, 0.055, 0.055), (sx * 0.36, 0.0, 0.54), m_gold, bevel=0.0)

    # Embossed star emblem on front (+Y and -Y so visible from any angle)
    for sy in (-0.31, 0.31):
        add_box(f"StarA_{sy}", (0.15, 0.05, 0.15), (0.0, sy, 0.72), m_star, bevel=0.0)
        add_box(f"StarB_{sy}", (0.15, 0.05, 0.15), (0.0, sy, 0.72), m_star, bevel=0.0, rot=(0.0, math.pi / 4, 0.0))

    export_glb("trophy_cup.glb")


def add_digit_blocks(name_prefix: str, digit: int, center_x: float, front_y: float, center_z: float, mat):
    """Crisp low-poly embossed digits 1, 2, 3, 4 on the front (-Y in Blender = +Z in Godot)."""
    t = 0.055  # stroke thickness
    d = 0.05   # depth
    if digit == 1:
        add_box(f"{name_prefix}_v", (t, d, 0.34), (center_x, front_y, center_z), mat)
        add_box(f"{name_prefix}_b", (0.18, d, t), (center_x, front_y, center_z - 0.15), mat)
    elif digit == 2:
        add_box(f"{name_prefix}_t", (0.20, d, t), (center_x, front_y, center_z + 0.14), mat)
        add_box(f"{name_prefix}_m", (0.20, d, t), (center_x, front_y, center_z), mat)
        add_box(f"{name_prefix}_b", (0.20, d, t), (center_x, front_y, center_z - 0.14), mat)
        add_box(f"{name_prefix}_tr", (t, d, 0.14), (center_x + 0.075, front_y, center_z + 0.07), mat)
        add_box(f"{name_prefix}_bl", (t, d, 0.14), (center_x - 0.075, front_y, center_z - 0.07), mat)
    elif digit == 3:
        add_box(f"{name_prefix}_t", (0.20, d, t), (center_x, front_y, center_z + 0.14), mat)
        add_box(f"{name_prefix}_m", (0.18, d, t), (center_x + 0.01, front_y, center_z), mat)
        add_box(f"{name_prefix}_b", (0.20, d, t), (center_x, front_y, center_z - 0.14), mat)
        add_box(f"{name_prefix}_r", (t, d, 0.32), (center_x + 0.075, front_y, center_z), mat)
    elif digit == 4:
        add_box(f"{name_prefix}_r", (t, d, 0.32), (center_x + 0.06, front_y, center_z), mat)
        add_box(f"{name_prefix}_l", (t, d, 0.18), (center_x - 0.07, front_y, center_z + 0.07), mat)
        add_box(f"{name_prefix}_m", (0.20, d, t), (center_x, front_y, center_z - 0.01), mat)


def gen_podium_3d():
    clear_scene()
    m_stage = make_mat("PodiumStage", (0.16, 0.24, 0.42, 1.0), roughness=0.55)
    m_stone = make_mat("PodiumWhite", (0.94, 0.93, 0.90, 1.0), roughness=0.45)
    m_gold = make_mat("PodiumGold", (0.98, 0.78, 0.16, 1.0), roughness=0.24, metallic=0.88,
                      emission=(0.98, 0.78, 0.16, 1.0), emission_strength=0.22)
    m_silver = make_mat("PodiumSilver", (0.82, 0.86, 0.92, 1.0), roughness=0.26, metallic=0.85)
    m_bronze = make_mat("PodiumBronze", (0.80, 0.48, 0.24, 1.0), roughness=0.30, metallic=0.80)
    m_fourth = make_mat("PodiumSlate", (0.46, 0.52, 0.62, 1.0), roughness=0.55, metallic=0.35)

    # Circular stage platform (top at Z = 0.0)
    add_cyl("StageBase", 4.8, 4.9, 0.40, 20, (0.5, 0.0, -0.20), m_stage, bevel=0.05)
    add_cyl("StageGoldTrim", 4.96, 4.96, 0.12, 20, (0.5, 0.0, -0.06), m_gold, bevel=0.0)

    # 1st place (center): X=0.0, Y=0.0, top Z=1.35
    add_box("Rank1Body", (1.55, 1.45, 1.30), (0.0, 0.0, 0.65), m_stone, bevel=0.04)
    add_box("Rank1Cap", (1.66, 1.56, 0.09), (0.0, 0.0, 1.305), m_gold, bevel=0.02)
    add_digit_blocks("Num1", 1, 0.0, -0.75, 0.80, m_gold)

    # 2nd place (left): X=-1.65, Y=0.0, top Z=0.95
    add_box("Rank2Body", (1.45, 1.38, 0.90), (-1.65, 0.0, 0.45), m_stone, bevel=0.04)
    add_box("Rank2Cap", (1.55, 1.48, 0.09), (-1.65, 0.0, 0.905), m_silver, bevel=0.02)
    add_digit_blocks("Num2", 2, -1.65, -0.71, 0.52, m_silver)

    # 3rd place (right): X=1.65, Y=0.0, top Z=0.65
    add_box("Rank3Body", (1.45, 1.38, 0.60), (1.65, 0.0, 0.30), m_stone, bevel=0.04)
    add_box("Rank3Cap", (1.55, 1.48, 0.09), (1.65, 0.0, 0.605), m_bronze, bevel=0.02)
    add_digit_blocks("Num3", 3, 1.65, -0.71, 0.34, m_bronze)

    # 4th place pad (far right slightly forward): X=3.15, Y=-0.35, top Z=0.30
    add_box("Rank4Body", (1.20, 1.20, 0.26), (3.15, -0.35, 0.13), m_stone, bevel=0.03)
    add_box("Rank4Cap", (1.28, 1.28, 0.07), (3.15, -0.35, 0.265), m_fourth, bevel=0.015)
    add_digit_blocks("Num4", 4, 3.15, -0.97, 0.15, m_fourth)

    export_glb("podium_3d.glb")


if __name__ == "__main__":
    print("=====================================================")
    print("  PHASE 3 BLENDER ASSET GENERATOR (3 GLB ASSETS)")
    print("=====================================================")
    gen_branch_arrow()
    gen_trophy_cup()
    gen_podium_3d()
    print("=====================================================")
    print("  ALL 3 PHASE 3 ASSETS EXPORTED SUCCESSFULLY!")
    print("=====================================================")
