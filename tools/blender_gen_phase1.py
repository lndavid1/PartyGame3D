"""
Phase 1 Blender Asset Generator for Party Royale 3D
Generates:
  1. assets/models/lobby_pedestal.glb
  2. assets/models/pawn_base.glb

Standards:
  - Toy / Stylized Low-Poly aesthetic with clean bevels and vibrant materials
  - All Transforms Applied
  - Consistent outward face normals
  - Godot 4 axis convention: +Y up, -Z forward (Blender +Z up, +Y forward -> glTF export_yup=True)
  - Pawn origin strictly at bottom of feet (0, 0, 0), height ~1.22m, material slot 'BodyColor'
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix


PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODELS_DIR = os.path.join(PROJECT_ROOT, "assets", "models")
os.makedirs(MODELS_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_material(name: str, rgba: tuple, roughness: float = 0.45, metallic: float = 0.0):
    mat = bpy.data.materials.new(name=name)
    if hasattr(mat, "use_nodes"):
        mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
    return mat


def create_mesh_object(name: str, bm: bmesh.types.BMesh, mat=None, smooth: bool = True):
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


def add_beveled_cylinder(name: str, radius_bottom: float, radius_top: float, depth: float,
                         segments: int, location: tuple, mat, bevel_width: float = 0.03):
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=radius_bottom,
        radius2=radius_top,
        depth=depth,
    )
    if bevel_width > 0.0:
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=bevel_width,
            segments=2,
            affect='EDGES',
            clamp_overlap=True,
        )
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(location))
    return create_mesh_object(name, bm, mat, smooth=True)


def add_uv_sphere(name: str, radius: float, location: tuple, scale: tuple, mat,
                  u_segments: int = 20, v_segments: int = 14):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(
        bm,
        u_segments=u_segments,
        v_segments=v_segments,
        radius=radius,
    )
    scale_mat = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    bmesh.ops.transform(bm, matrix=scale_mat, verts=bm.verts)
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(location))
    return create_mesh_object(name, bm, mat, smooth=True)


def add_icosphere(name: str, radius: float, subdivisions: int, location: tuple,
                  scale: tuple, mat, rot_z: float = 0.0, smooth: bool = False):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=radius)
    rot_mat = Matrix.Rotation(rot_z, 4, 'Z')
    scale_mat = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    bmesh.ops.transform(bm, matrix=rot_mat @ scale_mat, verts=bm.verts)
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(location))
    return create_mesh_object(name, bm, mat, smooth=smooth)


def finalize_and_export(filepath: str):
    bpy.ops.object.select_all(action='SELECT')
    if bpy.context.selected_objects:
        bpy.context.view_layer.objects.active = bpy.context.selected_objects[0]
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format='GLB',
        export_yup=True,
        export_apply=True,
        export_materials='EXPORT',
    )
    print(f"[BlenderGen] Exported: {filepath}")


def build_lobby_pedestal():
    clear_scene()

    # Palette (Toy / Stylized bright party colors)
    mat_grass = make_material("GrassTop", (0.24, 0.72, 0.28, 1.0), roughness=0.65)
    mat_grass_dark = make_material("GrassBush", (0.16, 0.56, 0.22, 1.0), roughness=0.6)
    mat_grass_light = make_material("GrassLight", (0.38, 0.82, 0.30, 1.0), roughness=0.6)
    mat_dirt = make_material("IslandEarth", (0.48, 0.31, 0.19, 1.0), roughness=0.8)
    mat_wood = make_material("WoodTrim", (0.58, 0.36, 0.18, 1.0), roughness=0.55)
    mat_stone = make_material("StonePedestal", (0.82, 0.80, 0.76, 1.0), roughness=0.5)
    mat_stone_dark = make_material("StoneRock", (0.56, 0.58, 0.62, 1.0), roughness=0.7)
    mat_gold = make_material("GoldAccent", (0.95, 0.74, 0.18, 1.0), roughness=0.3, metallic=0.35)
    mat_pad = make_material("PedestalPad", (0.96, 0.94, 0.88, 1.0), roughness=0.4)
    mat_banner = make_material("BannerRed", (0.90, 0.24, 0.26, 1.0), roughness=0.45)

    # 1. Main Island Base (top at Z=0.0)
    add_beveled_cylinder(
        "IslandGrassTop",
        radius_bottom=5.3,
        radius_top=5.5,
        depth=0.45,
        segments=24,
        location=(0.0, 0.0, -0.225),
        mat=mat_grass,
        bevel_width=0.08,
    )
    add_beveled_cylinder(
        "IslandEarthMid",
        radius_bottom=4.2,
        radius_top=5.25,
        depth=0.95,
        segments=18,
        location=(0.0, 0.0, -0.90),
        mat=mat_dirt,
        bevel_width=0.10,
    )
    add_beveled_cylinder(
        "IslandEarthTip",
        radius_bottom=1.8,
        radius_top=4.1,
        depth=1.1,
        segments=14,
        location=(0.0, 0.0, -1.85),
        mat=mat_dirt,
        bevel_width=0.12,
    )

    # Stylized wooden rim segments around the island edge (ring)
    add_beveled_cylinder(
        "IslandWoodRim",
        radius_bottom=5.58,
        radius_top=5.58,
        depth=0.22,
        segments=24,
        location=(0.0, 0.0, -0.14),
        mat=mat_wood,
        bevel_width=0.05,
    )

    # 2. Four Player Pedestals arranged in a gentle arc facing camera (-Y in Blender = +Z in Godot)
    # Top surface of each pedestal will be at Z = 0.35m (Y = 0.35m in Godot)
    pedestal_positions = [
        (-3.0, 0.4, 0.0),
        (-1.0, 0.9, 0.0),
        (1.0, 0.9, 0.0),
        (3.0, 0.4, 0.0),
    ]
    for i, (px, py, pz) in enumerate(pedestal_positions):
        # Main stone column
        add_beveled_cylinder(
            f"PedestalBase_{i}",
            radius_bottom=0.82,
            radius_top=0.72,
            depth=0.30,
            segments=16,
            location=(px, py, pz + 0.15),
            mat=mat_stone,
            bevel_width=0.04,
        )
        # Golden trim ring
        add_beveled_cylinder(
            f"PedestalRing_{i}",
            radius_bottom=0.76,
            radius_top=0.76,
            depth=0.08,
            segments=16,
            location=(px, py, pz + 0.28),
            mat=mat_gold,
            bevel_width=0.02,
        )
        # Top standing pad (top at Z = 0.35)
        add_beveled_cylinder(
            f"PedestalTop_{i}",
            radius_bottom=0.66,
            radius_top=0.64,
            depth=0.06,
            segments=16,
            location=(px, py, pz + 0.32),
            mat=mat_pad,
            bevel_width=0.02,
        )

    # 3. Decorative stylized rocks around edges
    rocks = [
        ((-4.2, 1.4, 0.18), (0.55, 0.45, 0.35), 0.4),
        ((-3.8, 1.8, 0.12), (0.35, 0.30, 0.25), 1.1),
        ((4.3, 1.2, 0.20), (0.60, 0.48, 0.38), 0.8),
        ((3.9, 1.7, 0.11), (0.32, 0.32, 0.22), 2.0),
        ((-2.2, 3.2, 0.22), (0.65, 0.50, 0.40), 0.3),
        ((2.3, 3.1, 0.20), (0.58, 0.46, 0.36), 1.7),
        ((-4.3, -1.6, 0.14), (0.42, 0.36, 0.28), 0.6),
        ((4.2, -1.5, 0.14), (0.44, 0.34, 0.26), 1.3),
    ]
    for idx, (loc, sc, rz) in enumerate(rocks):
        add_icosphere(f"Rock_{idx}", 0.8, 1, loc, sc, mat_stone_dark, rot_z=rz, smooth=False)

    # 4. Decorative stylized bushes / grass tufts
    bushes = [
        ((-4.5, 0.2, 0.28), (0.55, 0.55, 0.45), mat_grass_dark),
        ((-4.1, 0.6, 0.22), (0.40, 0.40, 0.35), mat_grass_light),
        ((4.5, 0.1, 0.28), (0.55, 0.55, 0.45), mat_grass_dark),
        ((4.1, 0.5, 0.22), (0.40, 0.40, 0.35), mat_grass_light),
        ((-1.2, 3.5, 0.35), (0.75, 0.65, 0.55), mat_grass_dark),
        ((-0.5, 3.8, 0.28), (0.55, 0.50, 0.42), mat_grass_light),
        ((1.1, 3.5, 0.35), (0.72, 0.62, 0.52), mat_grass_dark),
        ((0.4, 3.7, 0.26), (0.50, 0.48, 0.40), mat_grass_light),
    ]
    for idx, (loc, sc, mat) in enumerate(bushes):
        add_icosphere(f"Bush_{idx}", 0.85, 2, loc, sc, mat, rot_z=idx * 0.7, smooth=False)

    # 5. Cute Wooden Party Arch behind the pedestals
    for side, sx in (("Left", -2.5), ("Right", 2.5)):
        add_beveled_cylinder(
            f"ArchPost_{side}",
            radius_bottom=0.16,
            radius_top=0.13,
            depth=2.4,
            segments=10,
            location=(sx, 2.7, 1.2),
            mat=mat_wood,
            bevel_width=0.02,
        )
        add_uv_sphere(
            f"ArchCap_{side}",
            radius=0.18,
            location=(sx, 2.7, 2.48),
            scale=(1.0, 1.0, 1.0),
            mat=mat_gold,
        )

    # Crossbeam connecting the two posts
    bm_beam = bmesh.new()
    bmesh.ops.create_cube(bm_beam, size=1.0)
    bmesh.ops.transform(bm_beam, matrix=Matrix.Diagonal((5.4, 0.18, 0.22, 1.0)), verts=bm_beam.verts)
    bmesh.ops.bevel(bm_beam, geom=list(bm_beam.edges), offset=0.03, segments=2, affect='EDGES', clamp_overlap=True)
    bmesh.ops.translate(bm_beam, verts=bm_beam.verts, vec=Vector((0.0, 2.7, 2.25)))
    create_mesh_object("ArchCrossbeam", bm_beam, mat_wood, smooth=True)

    # Festive bunting pennants hanging from the crossbeam
    for i in range(7):
        bx = -1.95 + i * 0.65
        bm_flag = bmesh.new()
        bmesh.ops.create_cone(
            bm_flag,
            cap_ends=True,
            cap_tris=False,
            segments=3,
            radius1=0.01,
            radius2=0.22,
            depth=0.38,
        )
        bmesh.ops.translate(bm_flag, verts=bm_flag.verts, vec=Vector((bx, 2.68, 1.96)))
        flag_mat = mat_banner if i % 2 == 0 else mat_gold
        create_mesh_object(f"BannerFlag_{i}", bm_flag, flag_mat, smooth=False)

    out_path = os.path.join(MODELS_DIR, "lobby_pedestal.glb")
    finalize_and_export(out_path)


def build_pawn_base():
    clear_scene()

    # Materials (BodyColor is the dynamic slot overridden by Godot)
    mat_body = make_material("BodyColor", (0.92, 0.24, 0.24, 1.0), roughness=0.38)
    mat_skin = make_material("SkinMat", (1.0, 0.84, 0.70, 1.0), roughness=0.45)
    mat_shoe = make_material("ShoeMat", (0.18, 0.20, 0.28, 1.0), roughness=0.42)
    mat_gold = make_material("AccentGold", (0.98, 0.78, 0.20, 1.0), roughness=0.28, metallic=0.3)
    mat_eye_dark = make_material("EyeDark", (0.06, 0.06, 0.09, 1.0), roughness=0.12)
    mat_eye_white = make_material("EyeWhite", (1.0, 1.0, 1.0, 1.0), roughness=0.15)

    # Convention: Origin strictly at (0, 0, 0) bottom of feet.
    # Forward is +Y in Blender -> becomes -Z in Godot with export_yup=True.

    # 1. Feet / Shoes (bottom touches Z = 0.0)
    for side, sx in (("Left", -0.14), ("Right", 0.14)):
        add_uv_sphere(
            f"Shoe_{side}",
            radius=0.11,
            location=(sx, 0.04, 0.085),
            scale=(0.95, 1.35, 0.78),
            mat=mat_shoe,
        )

    # 2. Cute Rounded Pawn Torso (Z = 0.14 .. 0.68)
    add_beveled_cylinder(
        "Torso",
        radius_bottom=0.28,
        radius_top=0.19,
        depth=0.52,
        segments=20,
        location=(0.0, 0.0, 0.40),
        mat=mat_body,
        bevel_width=0.06,
    )

    # 3. Belt / Collar Gold Ring
    add_beveled_cylinder(
        "WaistBelt",
        radius_bottom=0.265,
        radius_top=0.255,
        depth=0.07,
        segments=20,
        location=(0.0, 0.0, 0.30),
        mat=mat_gold,
        bevel_width=0.02,
    )

    # 4. Stubby Cute Arms / Hands
    for side, sx in (("Left", -0.31), ("Right", 0.31)):
        add_uv_sphere(
            f"Hand_{side}",
            radius=0.10,
            location=(sx, 0.03, 0.46),
            scale=(0.85, 0.95, 1.15),
            mat=mat_body,
        )

    # 5. Chibi Head (centered at Z = 0.88, radius 0.25)
    add_uv_sphere(
        "Head",
        radius=0.25,
        location=(0.0, 0.0, 0.88),
        scale=(1.04, 1.0, 0.98),
        mat=mat_skin,
        u_segments=24,
        v_segments=16,
    )

    # 6. Cute Party Cap / Helmet (uses BodyColor) + Pom-Pom (total height ~1.22m)
    add_uv_sphere(
        "CapDome",
        radius=0.26,
        location=(0.0, -0.02, 0.99),
        scale=(1.02, 1.02, 0.68),
        mat=mat_body,
        u_segments=22,
        v_segments=14,
    )
    # Cap visor brim facing +Y (forward)
    add_beveled_cylinder(
        "CapBrim",
        radius_bottom=0.19,
        radius_top=0.18,
        depth=0.04,
        segments=16,
        location=(0.0, 0.16, 1.00),
        mat=mat_body,
        bevel_width=0.015,
    )
    # Pom-pom on top (reaches Z ~ 1.22)
    add_uv_sphere(
        "CapPom",
        radius=0.065,
        location=(0.0, -0.02, 1.16),
        scale=(1.0, 1.0, 1.0),
        mat=mat_gold,
    )

    # 7. Eyes facing +Y (forward -> -Z in Godot)
    for side, sx in (("Left", -0.095), ("Right", 0.095)):
        add_uv_sphere(
            f"Eye_{side}",
            radius=0.042,
            location=(sx, 0.225, 0.90),
            scale=(0.85, 0.65, 1.15),
            mat=mat_eye_dark,
            u_segments=14,
            v_segments=10,
        )
        add_uv_sphere(
            f"EyeHighlight_{side}",
            radius=0.015,
            location=(sx + 0.014, 0.252, 0.918),
            scale=(1.0, 0.7, 1.0),
            mat=mat_eye_white,
            u_segments=10,
            v_segments=8,
        )

    out_path = os.path.join(MODELS_DIR, "pawn_base.glb")
    finalize_and_export(out_path)


if __name__ == "__main__":
    build_lobby_pedestal()
    build_pawn_base()
    print("[BlenderGen] Phase 1 asset generation complete!")
