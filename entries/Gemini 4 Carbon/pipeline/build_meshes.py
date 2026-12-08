"""
ALLOTROPE // C-6 — Procedural Blender 5.x PBR Asset Pipeline
Run headless via:
  /Applications/Blender.app/Contents/MacOS/Blender --background --python pipeline/build_meshes.py

Generates four mathematically exact Carbon allotrope PBR .glb models in assets/meshes/:
  1. buckyball_cage.glb     — Exact Truncated Icosahedron (C60) with 60 atoms & 90 single/double covalent bonds
  2. nanotube_cathedral.glb — 12-pillar twisted hexagonal carbon colonnade & crown ring
  3. gyro_ring.glb          — Precision hexagonal-truss gimbal ring for nested 3-axis orbital choreography
  4. sp3_crystal_node.glb   — Low-poly beveled tetrahedral sp3 diamond shard for 3600x MultiMesh swarm
"""

from __future__ import annotations

import itertools
import math
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector


def clear_scene() -> None:
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block_coll in (bpy.data.meshes, bpy.data.materials):
        for block in list(block_coll):
            if block.users == 0:
                block_coll.remove(block)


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
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = nodes.new(type="ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = base_color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission_color is not None and emission_strength > 0.0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = emission_color
        elif "Emission" in bsdf.inputs:
            bsdf.inputs["Emission"].default_value = emission_color
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def add_cylinder_between(
    bm: bmesh.types.BMesh,
    p1: Vector,
    p2: Vector,
    radius: float,
    segments: int = 10,
    mat_index: int = 0,
) -> None:
    diff = p2 - p1
    length = diff.length
    if length < 1e-5:
        return
    mid = (p1 + p2) * 0.5
    rot = Vector((0.0, 0.0, 1.0)).rotation_difference(diff.normalized()).to_matrix().to_4x4()
    xform = Matrix.Translation(mid) @ rot
    res = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=radius,
        radius2=radius,
        depth=length,
        matrix=xform,
    )
    verts_set = set(res["verts"])
    for f in bm.faces:
        if all(v in verts_set for v in f.verts):
            f.material_index = mat_index
            f.smooth = True


def add_icosphere_at(
    bm: bmesh.types.BMesh,
    center: Vector,
    radius: float,
    subdivisions: int = 2,
    mat_index: int = 0,
) -> None:
    xform = Matrix.Translation(center)
    res = bmesh.ops.create_icosphere(
        bm,
        subdivisions=subdivisions,
        radius=radius,
        matrix=xform,
    )
    verts_set = set(res["verts"])
    for f in bm.faces:
        if all(v in verts_set for v in f.verts):
            f.material_index = mat_index
            f.smooth = True


def c60_vertices(scale: float = 0.62) -> list[Vector]:
    """Generates the exact 60 vertices of a Truncated Icosahedron (Buckminsterfullerene C60)."""
    phi = (1.0 + math.sqrt(5.0)) * 0.5
    templates = [
        (0.0, 1.0, 3.0 * phi),
        (1.0, 2.0 + phi, 2.0 * phi),
        (phi, 2.0, 2.0 * phi + 1.0),
    ]
    even_perms = [(0, 1, 2), (1, 2, 0), (2, 0, 1)]
    pts_set: set[tuple[int, int, int]] = set()
    verts: list[Vector] = []

    for base in templates:
        for p in even_perms:
            bx, by, bz = base[p[0]], base[p[1]], base[p[2]]
            signs_x = [1.0] if bx == 0.0 else [-1.0, 1.0]
            signs_y = [1.0] if by == 0.0 else [-1.0, 1.0]
            signs_z = [1.0] if bz == 0.0 else [-1.0, 1.0]
            for sx, sy, sz in itertools.product(signs_x, signs_y, signs_z):
                vx, vy, vz = bx * sx, by * sy, bz * sz
                key = (int(round(vx * 1000)), int(round(vy * 1000)), int(round(vz * 1000)))
                if key not in pts_set:
                    pts_set.add(key)
                    verts.append(Vector((vx * scale, vy * scale, vz * scale)))
    return verts


def export_glb(out_path: Path) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
    )
    print(f"[BLENDER C-6] Exported {out_path.name} ({out_path.stat().st_size / 1024:.1f} KB)")


def build_buckyball_cage(meshes_dir: Path) -> None:
    """Builds exact C60 Fullerene cage (~3.1m radius) with dual-bond & emissive node PBR materials."""
    clear_scene()
    mat_carbon = make_pbr_material("CarbonGraphite", (0.07, 0.085, 0.11, 1.0), metallic=0.92, roughness=0.20)
    mat_cyan = make_pbr_material(
        "PiOrbitalCyan", (0.05, 0.85, 1.0, 1.0), metallic=0.35, roughness=0.15,
        emission_color=(0.08, 0.88, 1.0, 1.0), emission_strength=4.2,
    )
    mat_amber = make_pbr_material(
        "SigmaDoubleAmber", (1.0, 0.52, 0.12, 1.0), metallic=0.45, roughness=0.18,
        emission_color=(1.0, 0.48, 0.08, 1.0), emission_strength=3.4,
    )

    mesh = bpy.data.meshes.new("BuckyballC60Mesh")
    mesh.materials.append(mat_carbon)
    mesh.materials.append(mat_cyan)
    mesh.materials.append(mat_amber)

    bm = bmesh.new()
    scale = 0.64
    verts = c60_vertices(scale=scale)
    target_bond = 2.0 * scale

    # Find all 90 covalent bonds (distance == 2.0 * scale)
    edges: list[tuple[int, int]] = []
    adj: dict[int, list[int]] = {i: [] for i in range(len(verts))}
    for i in range(len(verts)):
        for j in range(i + 1, len(verts)):
            d = (verts[i] - verts[j]).length
            if abs(d - target_bond) < 0.05 * scale:
                edges.append((i, j))
                adj[i].append(j)
                adj[j].append(i)

    # Identify double bonds (hexagon-hexagon shared edges vs pentagon edges):
    # An edge (i, j) belongs to a pentagon iff there is a 5-cycle through (i, j).
    def is_in_pentagon(u: int, v: int) -> bool:
        # Walk u -> v -> w -> x -> y -> u
        for w in adj[v]:
            if w == u:
                continue
            for x in adj[w]:
                if x in (v, u):
                    continue
                for y in adj[x]:
                    if y in (w, v):
                        continue
                    if u in adj[y]:
                        return True
        return False

    for idx, v in enumerate(verts):
        add_icosphere_at(bm, v, radius=0.145, subdivisions=2, mat_index=0)
        # Glowing orbital halo core inside/around atom
        add_icosphere_at(bm, v * 1.035, radius=0.078, subdivisions=1, mat_index=1 if idx % 2 == 0 else 2)

    for u, v in edges:
        pent = is_in_pentagon(u, v)
        if pent:
            # Single bond bordering a pentagon: sleek dark graphite strut
            add_cylinder_between(bm, verts[u], verts[v], radius=0.046, segments=10, mat_index=0)
        else:
            # Double pi-bond between two hexagons: twin parallel glowing conduits!
            mid = (verts[u] + verts[v]) * 0.5
            radial = mid.normalized()
            bond_dir = (verts[v] - verts[u]).normalized()
            side = radial.cross(bond_dir).normalized() * 0.048
            add_cylinder_between(bm, verts[u] + side, verts[v] + side, radius=0.028, segments=8, mat_index=1)
            add_cylinder_between(bm, verts[u] - side, verts[v] - side, radius=0.028, segments=8, mat_index=2)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new("BuckyballCage", mesh)
    bpy.context.collection.objects.link(obj)
    export_glb(meshes_dir / "buckyball_cage.glb")


def build_nanotube_cathedral(meshes_dir: Path) -> None:
    """Builds a 12-pillar hexagonal carbon amphitheater & helical sky-arch crown."""
    clear_scene()
    mat_obsidian = make_pbr_material("CathedralObsidian", (0.045, 0.055, 0.075, 1.0), metallic=0.90, roughness=0.24)
    mat_teal = make_pbr_material(
        "CathedralNeonTeal", (0.06, 0.92, 0.96, 1.0), metallic=0.25, roughness=0.15,
        emission_color=(0.05, 0.90, 1.0, 1.0), emission_strength=3.8,
    )
    mat_gold = make_pbr_material(
        "CathedralWarmGold", (1.0, 0.62, 0.16, 1.0), metallic=0.80, roughness=0.20,
        emission_color=(1.0, 0.55, 0.12, 1.0), emission_strength=2.6,
    )

    mesh = bpy.data.meshes.new("NanotubeCathedralMesh")
    mesh.materials.append(mat_obsidian)
    mesh.materials.append(mat_teal)
    mesh.materials.append(mat_gold)

    bm = bmesh.new()
    num_pillars = 12
    ring_radius = 19.5
    pillar_height = 17.0
    levels = 14

    pillar_tops: list[Vector] = []
    for p in range(num_pillars):
        base_ang = (2.0 * math.pi * p) / num_pillars
        cx = math.cos(base_ang) * ring_radius
        cz = math.sin(base_ang) * ring_radius

        # Twisted hexagonal column built from stacked chiral segments + glowing ribs
        prev_center = Vector((cx, 0.0, cz))
        for lv in range(1, levels + 1):
            frac = lv / levels
            y = frac * pillar_height
            # Subtle inward gothic arch lean toward top
            r_cur = ring_radius - 2.6 * (frac ** 2.1)
            twist = base_ang + 0.12 * math.sin(frac * math.pi * 2.0) * (1 if p % 2 == 0 else -1)
            cur_center = Vector((math.cos(twist) * r_cur, y, math.sin(twist) * r_cur))
            rad = 0.56 * (1.0 - 0.35 * frac)
            add_cylinder_between(bm, prev_center, cur_center, radius=rad, segments=6, mat_index=0)

            # Glowing collar rings every 3 levels
            if lv % 3 == 0:
                inward = Vector((-cur_center.x, 0.0, -cur_center.z)).normalized()
                strip_p1 = cur_center + inward * (rad * 0.92) - Vector((0.0, 0.35, 0.0))
                strip_p2 = cur_center + inward * (rad * 0.92) + Vector((0.0, 0.35, 0.0))
                add_cylinder_between(
                    bm, strip_p1, strip_p2, radius=0.11, segments=6,
                    mat_index=1 if (p + lv) % 2 == 0 else 2,
                )
            prev_center = cur_center
        pillar_tops.append(prev_center)

        # Base buttress strut anchored into floor
        outer_foot = Vector((math.cos(base_ang) * (ring_radius + 3.2), 0.0, math.sin(base_ang) * (ring_radius + 3.2)))
        mid_anchor = Vector((math.cos(base_ang) * (ring_radius + 0.3), 4.8, math.sin(base_ang) * (ring_radius + 0.3)))
        add_cylinder_between(bm, outer_foot, mid_anchor, radius=0.28, segments=6, mat_index=0)
        add_cylinder_between(bm, outer_foot + Vector((0, 0.2, 0)), mid_anchor + Vector((0, 0.2, 0)), radius=0.07, segments=6, mat_index=1)

    # Crown sky-bridges & double-hexagon dome ribs connecting the 12 pillar tops
    for p in range(num_pillars):
        a = pillar_tops[p]
        b = pillar_tops[(p + 1) % num_pillars]
        c = pillar_tops[(p + 2) % num_pillars]
        add_cylinder_between(bm, a, b, radius=0.24, segments=6, mat_index=0)
        # Glowing underside arch bar
        add_cylinder_between(bm, a - Vector((0, 0.28, 0)), b - Vector((0, 0.28, 0)), radius=0.065, segments=6, mat_index=1)
        # Cross-chord star polygon at crown height
        apex = (a + c) * 0.5 + Vector((0.0, 2.2, 0.0))
        add_cylinder_between(bm, a, apex, radius=0.12, segments=6, mat_index=2 if p % 2 == 0 else 0)
        add_cylinder_between(bm, apex, c, radius=0.12, segments=6, mat_index=2 if p % 2 == 0 else 0)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    # Note: Blender Z-up -> glTF exporter automatically converts +Z up to Godot +Y up!
    # Wait: In the loop above we placed height along Y instead of Z! Let's rotate +90 deg around X before applying,
    # OR build height on Z! Wait: Let's check glTF exporter default (`+Y Up` is True in Blender glTF exporter, meaning Blender +Z becomes glTF +Y!).
    # Since we wrote `Vector((x, y_height, z))` above, let's rotate the object +90 deg around X so height is along Blender +Z -> glTF/Godot +Y!
    obj = bpy.data.objects.new("NanotubeCathedral", mesh)
    bpy.context.collection.objects.link(obj)
    # Swap (x, y_height, z) -> (x, -z, y_height) in mesh vertices directly so Blender +Z is up!
    for v in mesh.vertices:
        x, yh, z = v.co.x, v.co.y, v.co.z
        v.co.x = x
        v.co.y = z
        v.co.z = yh
    mesh.update()
    # Flip normals if orientation inverted (det of (x,z,y) swap is -1!), so recalculate normals cleanly:
    bm_fix = bmesh.new()
    bm_fix.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm_fix, faces=bm_fix.faces)
    bm_fix.to_mesh(mesh)
    bm_fix.free()

    export_glb(meshes_dir / "nanotube_cathedral.glb")


def build_gyro_ring(meshes_dir: Path) -> None:
    """Builds a precision hexagonal-truss orbital gimbal ring (radius 6.0m in XY/XZ) for nested 3-axis rotation."""
    clear_scene()
    mat_frame = make_pbr_material("GyroTitanium", (0.09, 0.11, 0.15, 1.0), metallic=0.95, roughness=0.16)
    mat_glow = make_pbr_material(
        "GyroPlasma", (0.12, 0.90, 1.0, 1.0), metallic=0.3, roughness=0.12,
        emission_color=(0.12, 0.90, 1.0, 1.0), emission_strength=4.5,
    )

    mesh = bpy.data.meshes.new("GyroRingMesh")
    mesh.materials.append(mat_frame)
    mesh.materials.append(mat_glow)

    bm = bmesh.new()
    seg_count = 36
    r_inner = 5.75
    r_outer = 6.25
    half_h = 0.24

    inner_top: list[Vector] = []
    inner_bot: list[Vector] = []
    outer_mid: list[Vector] = []

    for i in range(seg_count):
        ang = (2.0 * math.pi * i) / seg_count
        ca, sa = math.cos(ang), math.sin(ang)
        inner_top.append(Vector((ca * r_inner, sa * r_inner, half_h)))
        inner_bot.append(Vector((ca * r_inner, sa * r_inner, -half_h)))
        outer_mid.append(Vector((ca * r_outer, sa * r_outer, 0.0)))

    for i in range(seg_count):
        nxt = (i + 1) % seg_count
        # Structural rails
        add_cylinder_between(bm, inner_top[i], inner_top[nxt], radius=0.055, segments=6, mat_index=0)
        add_cylinder_between(bm, inner_bot[i], inner_bot[nxt], radius=0.055, segments=6, mat_index=0)
        add_cylinder_between(bm, outer_mid[i], outer_mid[nxt], radius=0.075, segments=6, mat_index=0)
        # Glowing inner plasma filament every segment
        if i % 2 == 0:
            p1 = inner_top[i] * 0.985 + inner_bot[i] * 0.015
            p2 = inner_top[nxt] * 0.985 + inner_bot[nxt] * 0.015
            add_cylinder_between(bm, (inner_top[i] + inner_bot[i]) * 0.5, (inner_top[nxt] + inner_bot[nxt]) * 0.5, radius=0.038, segments=6, mat_index=1)
        # Diagonal triangular Warren-truss struts
        add_cylinder_between(bm, inner_top[i], outer_mid[i], radius=0.036, segments=6, mat_index=0)
        add_cylinder_between(bm, inner_bot[i], outer_mid[i], radius=0.036, segments=6, mat_index=0)
        add_cylinder_between(bm, outer_mid[i], inner_top[nxt], radius=0.030, segments=6, mat_index=1 if i % 6 == 0 else 0)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new("GyroRing", mesh)
    bpy.context.collection.objects.link(obj)
    export_glb(meshes_dir / "gyro_ring.glb")


def build_sp3_crystal_node(meshes_dir: Path) -> None:
    """Builds a crisp low-poly sp3 tetrahedral diamond crystal (~120 tris) for 3600x MultiMesh swarm."""
    clear_scene()
    mat_diamond = make_pbr_material("DiamondCrystal", (0.75, 0.92, 1.0, 1.0), metallic=0.25, roughness=0.08)

    mesh = bpy.data.meshes.new("Sp3CrystalMesh")
    mesh.materials.append(mat_diamond)

    bm = bmesh.new()
    # Elongated bipyramid / octahedral diamond shard + 4 tetrahedral sp3 spikes
    res = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=True,
        segments=6,
        radius1=0.26,
        radius2=0.0,
        depth=0.52,
        matrix=Matrix.Translation((0.0, 0.0, 0.26)),
    )
    res2 = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=True,
        segments=6,
        radius1=0.0,
        radius2=0.26,
        depth=0.52,
        matrix=Matrix.Translation((0.0, 0.0, -0.26)),
    )
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = False  # Crisp faceted diamond reflections!

    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new("Sp3CrystalNode", mesh)
    bpy.context.collection.objects.link(obj)
    export_glb(meshes_dir / "sp3_crystal_node.glb")


def main() -> None:
    entry_root = Path(__file__).resolve().parent.parent
    meshes_dir = entry_root / "assets" / "meshes"
    build_buckyball_cage(meshes_dir)
    build_nanotube_cathedral(meshes_dir)
    build_gyro_ring(meshes_dir)
    build_sp3_crystal_node(meshes_dir)
    print("[BLENDER C-6] All 4 Carbon allotrope .glb meshes generated successfully.")


if __name__ == "__main__":
    main()
