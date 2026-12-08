#!/usr/bin/env python3
"""
Blender bpy Procedural 3D Asset Generator for "NEON SINGULARITY // EVENT HORIZON" (Gemini 4 Neon).

Run via:
  /Applications/Blender.app/Contents/MacOS/Blender --background --python pipeline/generate_meshes.py

Generates under assets/meshes/:
  - singularity_core.glb  (CoreCrystal + 3 independent GyroRings)
  - monolith_pillar.glb   (Brutalist beveled monolith + emissive conduit strip)
  - torus_gate.glb        (Segmented hyper-portal ring + radial ribs + inner conduit)
"""

import math
from pathlib import Path
import bpy
import bmesh
from mathutils import Matrix, Vector


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_pbr_material(name: str, base_color: tuple, metallic: float = 0.85,
                      roughness: float = 0.22, emission: tuple = (0.0, 0.0, 0.0),
                      emission_strength: float = 0.0) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (*base_color, 1.0)
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def create_object(name: str, bm: bmesh.types.BMesh, mat: bpy.types.Material | None = None,
                  smooth: bool = False) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    if mat is not None:
        obj.data.materials.append(mat)
    if smooth:
        for poly in mesh.polygons:
            poly.use_smooth = True
    return obj


def build_gyro_ring(name: str, radius: float, width: float, thickness: float,
                    notches: int, mat: bpy.types.Material) -> bpy.types.Object:
    bm = bmesh.new()
    segs = max(48, notches * 4)
    # Build a chamfered rectangular cross-section swept along a circle
    r_in = radius - width * 0.5
    r_out = radius + width * 0.5
    h = thickness * 0.5
    c = min(width, thickness) * 0.18

    # 8-point chamfered octagon profile in (r, z)
    profile = [
        (r_in + c, -h),
        (r_out - c, -h),
        (r_out, -h + c),
        (r_out, h - c),
        (r_out - c, h),
        (r_in + c, h),
        (r_in, h - c),
        (r_in, -h + c),
    ]
    n_p = len(profile)
    rings = []
    for s in range(segs):
        ang = (s / segs) * 2.0 * math.pi
        ca, sa = math.cos(ang), math.sin(ang)
        # Subtle machined radial modulation for high-tech astrolabe silhouette
        notch_boost = 0.08 * width if (s % 4 == 0) else 0.0
        ring_verts = []
        for r, z in profile:
            rr = r + (notch_boost if r > radius else 0.0)
            ring_verts.append(bm.verts.new((rr * ca, rr * sa, z)))
        rings.append(ring_verts)

    for s in range(segs):
        r0 = rings[s]
        r1 = rings[(s + 1) % segs]
        for p in range(n_p):
            p1 = (p + 1) % n_p
            bm.faces.new((r0[p], r0[p1], r1[p1], r1[p]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return create_object(name, bm, mat, smooth=False)


def export_singularity_core(out_path: Path) -> None:
    clear_scene()
    mat_obsidian = make_pbr_material("ObsidianMetal", (0.04, 0.05, 0.08), metallic=0.95, roughness=0.16)
    mat_titanium = make_pbr_material("TitaniumAlloy", (0.14, 0.18, 0.26), metallic=0.92, roughness=0.22)
    mat_core = make_pbr_material("CoreEmissive", (0.08, 0.78, 1.0), metallic=0.6, roughness=0.12,
                                 emission=(0.15, 0.85, 1.0), emission_strength=3.5)

    # 1. CoreCrystal: subdivided icosphere with poked/extruded crystal facets
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.35)
    orig_faces = list(bm.faces)
    for f in orig_faces:
        center = f.calc_center_median()
        normal = f.normal.copy()
        res = bmesh.ops.poke(bm, faces=[f])
        for v in res["verts"]:
            # Alternate crystal spire lengths for organic/alien geometry
            h = 0.34 if (int(abs(center.x * 13 + center.y * 7 + center.z * 11)) % 2 == 0) else 0.14
            v.co += normal * h
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    create_object("CoreCrystal", bm, mat_core, smooth=False)

    # 2. Three concentric gyroscopic rings
    build_gyro_ring("GyroRingInner", radius=2.35, width=0.24, thickness=0.16, notches=12, mat=mat_titanium)
    build_gyro_ring("GyroRingMid", radius=3.15, width=0.30, thickness=0.20, notches=16, mat=mat_obsidian)
    build_gyro_ring("GyroRingOuter", radius=4.05, width=0.38, thickness=0.24, notches=20, mat=mat_titanium)

    bpy.ops.export_scene.gltf(filepath=str(out_path), export_format="GLB", export_normals=True)
    print(f"[generate_meshes] Exported {out_path.name}")


def export_monolith_pillar(out_path: Path) -> None:
    clear_scene()
    mat_body = make_pbr_material("MonolithObsidian", (0.035, 0.04, 0.065), metallic=0.88, roughness=0.20)
    mat_strip = make_pbr_material("MonolithConduit", (0.05, 0.85, 1.0), metallic=0.2, roughness=0.15,
                                  emission=(0.1, 0.85, 1.0), emission_strength=4.0)

    # Main tapered stepped brutalist obelisk (height 14m, base at z=0)
    bm = bmesh.new()
    # Base plinth
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 0.6)) @ Matrix.Diagonal((2.2, 2.2, 1.2, 1.0)))
    # Lower shaft
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 5.2)) @ Matrix.Diagonal((1.65, 1.65, 8.2, 1.0)))
    # Upper tapered crown
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 11.4)) @ Matrix.Diagonal((1.22, 1.22, 4.4, 1.0)))
    # Finial spire
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 14.1)) @ Matrix.Diagonal((0.68, 0.68, 1.4, 1.0)))

    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.07, segments=2, affect="EDGES")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    create_object("MonolithBody", bm, mat_body, smooth=False)

    # Glowing vertical energy conduit strips on front & back faces
    bm_s = bmesh.new()
    for y_sign in (-1.0, 1.0):
        bmesh.ops.create_cube(
            bm_s,
            size=1.0,
            matrix=Matrix.Translation((0, y_sign * 0.84, 5.4)) @ Matrix.Diagonal((0.14, 0.05, 7.6, 1.0)),
        )
        bmesh.ops.create_cube(
            bm_s,
            size=1.0,
            matrix=Matrix.Translation((0, y_sign * 0.63, 11.4)) @ Matrix.Diagonal((0.10, 0.05, 3.8, 1.0)),
        )
    bmesh.ops.recalc_face_normals(bm_s, faces=bm_s.faces)
    create_object("MonolithStrip", bm_s, mat_strip, smooth=False)

    bpy.ops.export_scene.gltf(filepath=str(out_path), export_format="GLB", export_normals=True)
    print(f"[generate_meshes] Exported {out_path.name}")


def export_torus_gate(out_path: Path) -> None:
    clear_scene()
    mat_frame = make_pbr_material("GateDarkSteel", (0.05, 0.06, 0.09), metallic=0.92, roughness=0.22)
    mat_glow = make_pbr_material("GateNeon", (1.0, 0.15, 0.72), metallic=0.2, roughness=0.12,
                                 emission=(1.0, 0.18, 0.75), emission_strength=4.5)

    # Outer structural chamfered ring (radius 6.0m)
    build_gyro_ring("GateFrame", radius=6.0, width=0.65, thickness=0.55, notches=12, mat=mat_frame)

    # Inner glowing neon conduit ring (radius 5.55m)
    build_gyro_ring("GateEnergyRing", radius=5.52, width=0.14, thickness=0.14, notches=12, mat=mat_glow)

    # 12 radial structural fins pointing slightly outward
    bm_ribs = bmesh.new()
    for i in range(12):
        ang = (i / 12.0) * 2.0 * math.pi
        rot = Matrix.Rotation(ang, 4, "Z")
        trans = Matrix.Translation((6.55 * math.cos(ang), 6.55 * math.sin(ang), 0.0))
        scale = Matrix.Diagonal((0.95, 0.24, 0.78, 1.0))
        bmesh.ops.create_cube(bm_ribs, size=1.0, matrix=trans @ rot @ scale)
    bmesh.ops.bevel(bm_ribs, geom=list(bm_ribs.edges), offset=0.04, segments=1, affect="EDGES")
    bmesh.ops.recalc_face_normals(bm_ribs, faces=bm_ribs.faces)
    create_object("GateRibs", bm_ribs, mat_frame, smooth=False)

    bpy.ops.export_scene.gltf(filepath=str(out_path), export_format="GLB", export_normals=True)
    print(f"[generate_meshes] Exported {out_path.name}")


def main() -> None:
    entry_dir = Path(__file__).resolve().parent.parent
    mesh_dir = entry_dir / "assets" / "meshes"
    mesh_dir.mkdir(parents=True, exist_ok=True)

    export_singularity_core(mesh_dir / "singularity_core.glb")
    export_monolith_pillar(mesh_dir / "monolith_pillar.glb")
    export_torus_gate(mesh_dir / "torus_gate.glb")


if __name__ == "__main__":
    main()
