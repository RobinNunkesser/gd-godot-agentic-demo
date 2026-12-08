"""
Agentic 3D Asset Pipeline (Blender Python / bpy):
Procedurally constructs two high-detail demoscene 3D assets with PBR materials
and exports them as binary glTF 2.0 (.glb):
  1. assets/models/agentic_cathedral.glb  (parametric neon-ribbed arch arena)
  2. assets/models/kinetic_sculpture.glb  (interlocking torus-ring & icosahedron core)

Run via:
  /Applications/Blender.app/Contents/MacOS/Blender --background --python pipeline/generate_monolith_bpy.py
"""

import math
import os
import bpy

DEMO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODELS_DIR = os.path.join(DEMO_ROOT, "assets", "models")
os.makedirs(MODELS_DIR, exist_ok=True)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_pbr_material(
    name: str,
    base_color: tuple[float, float, float, float],
    metallic: float = 0.85,
    roughness: float = 0.22,
    emission_color: tuple[float, float, float, float] | None = None,
    emission_strength: float = 0.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = base_color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission_color is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = emission_color
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def build_cathedral() -> None:
    clear_scene()
    mat_dark_metal = make_pbr_material("CathedralMetal", (0.06, 0.08, 0.12, 1.0), metallic=0.92, roughness=0.25)
    mat_cyan_glow = make_pbr_material(
        "CyanRib",
        (0.0, 0.9, 1.0, 1.0),
        metallic=0.2,
        roughness=0.1,
        emission_color=(0.0, 0.9, 1.0, 1.0),
        emission_strength=4.5,
    )
    mat_magenta_glow = make_pbr_material(
        "MagentaRib",
        (1.0, 0.15, 0.65, 1.0),
        metallic=0.2,
        roughness=0.1,
        emission_color=(1.0, 0.15, 0.65, 1.0),
        emission_strength=4.0,
    )

    # Base floor ring platform
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=14.0, depth=0.6, location=(0, 0, -0.3))
    floor = bpy.context.active_object
    floor.data.materials.append(mat_dark_metal)

    # 12 radial brutalist pillars + glowing inner ribs
    n_pillars = 12
    radius = 10.5
    for i in range(n_pillars):
        angle = (2.0 * math.pi * i) / n_pillars
        x = math.cos(angle) * radius
        y = math.sin(angle) * radius
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x, y, 4.5))
        pillar = bpy.context.active_object
        pillar.scale = (0.7, 1.3, 9.0)
        pillar.rotation_euler = (0.0, 0.0, angle)
        pillar.data.materials.append(mat_dark_metal)

        # Glowing vertical rib on inside face
        rx = math.cos(angle) * (radius - 0.55)
        ry = math.sin(angle) * (radius - 0.55)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(rx, ry, 4.5))
        rib = bpy.context.active_object
        rib.scale = (0.12, 0.25, 8.2)
        rib.rotation_euler = (0.0, 0.0, angle)
        rib.data.materials.append(mat_cyan_glow if i % 2 == 0 else mat_magenta_glow)

    # Overhead halo ring
    bpy.ops.mesh.primitive_torus_add(
        major_radius=10.5,
        minor_radius=0.32,
        major_segments=48,
        minor_segments=12,
        location=(0, 0, 9.0),
    )
    halo = bpy.context.active_object
    halo.data.materials.append(mat_dark_metal)

    bpy.ops.mesh.primitive_torus_add(
        major_radius=9.8,
        minor_radius=0.08,
        major_segments=48,
        minor_segments=8,
        location=(0, 0, 8.95),
    )
    halo_glow = bpy.context.active_object
    halo_glow.data.materials.append(mat_cyan_glow)

    out_path = os.path.join(MODELS_DIR, "agentic_cathedral.glb")
    bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB")
    print(f"Exported {out_path}")


def build_sculpture() -> None:
    clear_scene()
    mat_chrome = make_pbr_material("SculptureChrome", (0.75, 0.82, 0.92, 1.0), metallic=0.98, roughness=0.08)
    mat_gold = make_pbr_material("SculptureGold", (1.0, 0.72, 0.22, 1.0), metallic=0.95, roughness=0.14)
    mat_core_glow = make_pbr_material(
        "CoreGlow",
        (0.1, 0.95, 1.0, 1.0),
        metallic=0.1,
        roughness=0.1,
        emission_color=(0.1, 0.95, 1.0, 1.0),
        emission_strength=5.5,
    )

    # Inner faceted icosphere core
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1.1, location=(0, 0, 0))
    core = bpy.context.active_object
    core.data.materials.append(mat_core_glow)

    # 3 interlocking gimbal rings
    configs = [
        (1.9, 0.14, (0.35, 0.0, 0.0), mat_chrome),
        (2.45, 0.12, (0.0, 0.95, 0.4), mat_gold),
        (3.0, 0.10, (1.1, 0.25, -0.6), mat_chrome),
    ]
    for r_maj, r_min, rot, mat in configs:
        bpy.ops.mesh.primitive_torus_add(
            major_radius=r_maj,
            minor_radius=r_min,
            major_segments=48,
            minor_segments=14,
            location=(0, 0, 0),
        )
        ring = bpy.context.active_object
        ring.rotation_euler = rot
        ring.data.materials.append(mat)

    out_path = os.path.join(MODELS_DIR, "kinetic_sculpture.glb")
    bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB")
    print(f"Exported {out_path}")


if __name__ == "__main__":
    build_cathedral()
    build_sculpture()
