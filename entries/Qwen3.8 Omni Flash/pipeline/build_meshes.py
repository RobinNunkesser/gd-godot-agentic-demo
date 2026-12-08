#!/usr/bin/env python3
"""SIGNAL // DER LETZTE KANAL — procedural broadcast hardware meshes (Blender bpy).

Run inside Blender, not with a plain interpreter:

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python pipeline/build_meshes.py

Three pieces of hardware are built that would be painful to express as GDScript
primitives, each with real PBR materials, and exported as binary glTF:

  mast.glb      tapered lattice transmission mast with dipole array and dish
  drum.glb      channel-selector drum (Kanalwahl) with contact segments and fins
  bezel.glb     cathode-ray tube housing: rectangular tube, yoke and focus collar

Everything is deterministic: fixed dimensions, no random seeds, no viewport state.
"""

import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(os.path.dirname(HERE), "assets", "meshes")

MAT_PREFIX = "SC_"


# --------------------------------------------------------------------------- scene
def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.curves):
        for item in list(block):
            if item.users == 0:
                block.remove(item)


def material(name: str, base, metallic: float, rough: float,
             emission=None, emission_strength: float = 0.0) -> bpy.types.Material:
    mat = bpy.data.materials.get(MAT_PREFIX + name)
    if mat:
        bpy.data.materials.remove(mat)
    mat = bpy.data.materials.new(MAT_PREFIX + name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*base, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = rough
    if emission is not None:
        for key in ("Emission Color", "Emission"):
            if key in bsdf.inputs:
                bsdf.inputs[key].default_value = (*emission, 1.0)
                break
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def new_mesh_object(name: str, verts, edges, faces, mat) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [tuple(e) for e in edges],
                     [tuple(f) for f in faces])
    mesh.validate()
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def add_bevel(obj: bpy.types.Object, width: float, segments: int = 2) -> None:
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(40)
    mod.miter_outer = "MITER_ARC"


def shade_auto(obj: bpy.types.Object, angle_deg: float = 35.0) -> None:
    for poly in obj.data.polygons:
        poly.use_smooth = True
    if hasattr(obj.data, "use_auto_smooth"):
        obj.data.use_auto_smooth = True
        obj.data.auto_smooth_angle = math.radians(angle_deg)
    else:
        # Blender 4.1+ replaced mesh-level auto smooth with an operator.
        try:
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle_deg))
        except Exception:
            bpy.ops.object.shade_auto_smooth(angle=math.radians(angle_deg))


def join_into(base: bpy.types.Object, others) -> bpy.types.Object:
    if not others:
        return base
    bpy.ops.object.select_all(action="DESELECT")
    for o in others:
        o.select_set(True)
    base.select_set(True)
    bpy.context.view_layer.objects.active = base
    bpy.ops.object.join()
    return base


def export_glb(obj: bpy.types.Object, filename: str) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    print(f"[meshes] wrote {filename}  ({os.path.getsize(path) / 1024:.0f} kB)")


# --------------------------------------------------------------------------- mast
def build_mast() -> bpy.types.Object:
    """Tapered four-leg lattice mast, dipole array and parabolic dish."""
    steel = material("steel", (0.42, 0.44, 0.47), 1.0, 0.38)
    dark = material("bakelite", (0.035, 0.032, 0.036), 0.15, 0.62)
    # radiating elements are bare metal, not lamps: only the beacon glows on the mast
    phosphor = material("element_metal", (0.52, 0.50, 0.44), 1.0, 0.34)
    copper = material("copper", (0.72, 0.32, 0.2), 1.0, 0.28)

    height = 9.0
    levels = 12
    base_half = 1.15
    top_half = 0.26
    verts, edges, faces = [], [], []

    def ring(z_index: int):
        t = z_index / (levels - 1)
        half = base_half + (top_half - base_half) * t
        z = height * t
        start = len(verts)
        for corner in ((-half, -half), (half, -half), (half, half), (-half, half)):
            verts.append((corner[0], corner[1], z))
        for i in range(4):
            a, b = start + i, start + (i + 1) % 4
            edges.append((a, b))
        return start, half, z

    rings = [ring(i) for i in range(levels)]

    # vertical legs + diagonal bracing on all four faces
    for i in range(levels - 1):
        s0, _, _ = rings[i]
        s1, _, _ = rings[i + 1]
        for c in range(4):
            edges.append((s0 + c, s1 + c))
            # alternating diagonal direction gives a proper zig-zag lattice
            if i % 2 == 0:
                edges.append((s0 + c, s1 + (c + 1) % 4))
            else:
                edges.append((s0 + (c + 1) % 4, s1 + c))

    lattice = new_mesh_object("Mast_Lattice", verts, edges, faces, steel)

    # the lattice is pure edges, so thicken it into real tubes for the glb export
    wire = lattice.modifiers.new("Wire", "WIREFRAME")
    wire.thickness = 0.115
    wire.use_even_offset = True
    parts = [lattice]

    # service platforms every third level
    for i in (2, 5, 8):
        s0, half, z = rings[i]
        pv, pe, pf = [], [], []
        w = half + 0.42
        d = 0.10
        for zz in (z - d, z + d):
            for corner in ((-w, -w), (w, -w), (w, w), (-w, w)):
                pv.append((corner[0], corner[1], zz))
        for c in range(4):
            pf.append((c, (c + 1) % 4, 4 + (c + 1) % 4, 4 + c))
        pf.append((0, 1, 2, 3))
        pf.append((7, 6, 5, 4))
        plat = new_mesh_object(f"Platform_{i}", pv, pe, pf, dark)
        parts.append(plat)

    # dipole array at the top: a boom with alternating radiating elements
    tip_z = height
    boom_v, boom_e, boom_f = [], [], []
    boom_len = 3.4
    for x in (-boom_len, boom_len):
        for y in (-0.06, 0.06):
            for z in (tip_z + 0.55, tip_z + 0.67):
                boom_v.append((x, y, z))
    for k in range(4):
        boom_f.append((k * 2, k * 2 + 1, k * 2 + 3, k * 2 + 2))
    boom_f.append((0, 2, 3, 1))
    boom_f.append((4, 6, 7, 5))
    boom = new_mesh_object("Dipole_Boom", boom_v, boom_e, boom_f, copper)
    parts.append(boom)

    for i in range(7):
        x = -boom_len + 0.12 + i * (2 * boom_len - 0.24) / 6.0
        h = 0.95 - 0.28 * abs(i - 3) / 3.0
        bpy.ops.mesh.primitive_cylinder_add(radius=0.045, depth=h * 2.0,
                                            location=(x, 0.0, tip_z + 0.61))
        rod = bpy.context.active_object
        rod.data.materials.append(phosphor)
        parts.append(rod)

    # parabolic reflector dish mounted low on the mast
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, segments=32, ring_count=16,
                                         location=(0.0, 0.0, 0.0))
    dish_src = bpy.context.active_object
    bm = bmesh.new()
    bm.from_mesh(dish_src.data)
    for v in list(bm.verts):
        if v.co.z < -0.28:
            bm.verts.remove(v)
    for v in bm.verts:
        v.co.z = 0.42 * (v.co.x ** 2 + v.co.y ** 2) - 0.30
    out = bpy.data.meshes.new("Dish")
    bm.to_mesh(out)
    bm.free()
    dish = bpy.data.objects.new("Dish", out)
    bpy.context.collection.objects.link(dish)
    dish.data.materials.append(material("dish_aluminium", (0.66, 0.68, 0.70), 1.0, 0.22))
    dish.rotation_euler = (math.radians(90), 0.0, 0.0)
    dish.location = (0.0, -1.5, 3.1)  # opens towards -Y, away from the mast
    dish.scale = (1.35, 1.35, 1.35)
    parts.append(dish)
    shade_auto(dish, 40.0)

    # feed horn on the dish axis
    bpy.ops.mesh.primitive_cone_add(radius1=0.16, radius2=0.05, depth=0.5,
                                    vertices=16, location=(0.0, -1.15, 3.1),
                                    rotation=(math.radians(90), 0.0, 0.0))
    horn = bpy.context.active_object
    horn.name = "Feed_Horn"
    horn.data.materials.append(copper)
    parts.append(horn)

    joined = join_into(parts[0], parts[1:])
    joined.name = "TransmissionMast"
    return joined


# --------------------------------------------------------------------------- drum
def build_drum() -> bpy.types.Object:
    """Channel-selector drum: contact ring, wiper fins and numbered lugs."""
    brass = material("brass", (0.78, 0.58, 0.24), 1.0, 0.26)
    ceramic = material("ceramic", (0.82, 0.80, 0.74), 0.0, 0.44)
    bakelite = material("bakelite_drum", (0.03, 0.028, 0.032), 0.12, 0.58)
    glow = material("channel_glow", (0.02, 0.02, 0.02), 0.0, 0.35,
                    emission=(0.16, 0.62, 0.48), emission_strength=1.4)

    radius = 1.55
    depth = 1.15
    segments = 12

    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=segments * 4,
                                        location=(0.0, 0.0, 0.0))
    core = bpy.context.active_object
    core.name = "ChannelDrum"
    core.data.materials.append(bakelite)

    parts = [core]

    # segmented contact ring around the rim
    for i in range(segments):
        ang = 2.0 * math.pi * i / segments
        bpy.ops.mesh.primitive_cube_add(size=1.0,
                                        location=(math.cos(ang) * (radius + 0.09),
                                                  math.sin(ang) * (radius + 0.09), 0.0))
        lug = bpy.context.active_object
        lug.scale = (0.20, 0.075, depth * 0.78)
        lug.rotation_euler = (0.0, 0.0, ang)
        lug.data.materials.append(brass if i % 2 == 0 else ceramic)
        parts.append(lug)

        # a glowing channel marker on the front face of each contact
        bpy.ops.mesh.primitive_plane_add(size=0.22,
                                         location=(math.cos(ang) * (radius + 0.02),
                                                   math.sin(ang) * (radius + 0.02),
                                                   depth * 0.5 + 0.02))
        mark = bpy.context.active_object
        mark.rotation_euler = (0.0, 0.0, ang)
        mark.data.materials.append(glow)
        parts.append(mark)

    # radial cooling fins on the back face
    for i in range(segments):
        ang = 2.0 * math.pi * (i + 0.5) / segments
        bpy.ops.mesh.primitive_cube_add(size=1.0,
                                        location=(math.cos(ang) * radius * 0.55,
                                                  math.sin(ang) * radius * 0.55,
                                                  -depth * 0.5 - 0.11))
        fin = bpy.context.active_object
        fin.scale = (radius * 0.92, 0.05, 0.16)
        fin.rotation_euler = (0.0, 0.0, ang)
        fin.data.materials.append(ceramic)
        parts.append(fin)

    # central spindle and wiper arm
    bpy.ops.mesh.primitive_cylinder_add(radius=0.17, depth=depth * 2.1, vertices=24,
                                        location=(0.0, 0.0, 0.0))
    spindle = bpy.context.active_object
    spindle.data.materials.append(brass)
    parts.append(spindle)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(radius * 0.52, 0.0, depth * 0.5 + 0.14))
    wiper = bpy.context.active_object
    wiper.scale = (radius * 1.05, 0.085, 0.09)
    wiper.data.materials.append(brass)
    parts.append(wiper)

    # plinth + bracket: without these the drum reads as a wheel floating in the air
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.0, -radius - 0.30))
    base = bpy.context.active_object
    base.name = "Drum_Plinth"
    base.scale = (radius * 1.55, radius * 1.30, 0.34)
    base.data.materials.append(material("concrete", (0.28, 0.27, 0.25), 0.0, 0.88))
    parts.append(base)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.0, -radius * 0.52))
    arm = bpy.context.active_object
    arm.name = "Drum_Bracket"
    arm.scale = (0.22, radius * 0.95, radius * 0.95)
    arm.data.materials.append(ceramic)
    parts.append(arm)

    joined = join_into(parts[0], parts[1:])
    joined.name = "ChannelDrum"
    add_bevel(joined, 0.012, 1)
    # lift the whole assembly so the plinth sole sits exactly on the tarmac
    joined.location.z = radius + 0.47
    bpy.ops.object.select_all(action="DESELECT")
    joined.select_set(True)
    bpy.context.view_layer.objects.active = joined
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    return joined


# --------------------------------------------------------------------------- bezel
def build_bezel() -> bpy.types.Object:
    """CRT housing: rectangular tube bezel, deflection yoke and focus collar.

    Dimensions are chosen so the aperture matches the phosphor screen the
    director builds in GDScript: outer 4.40 x 3.40, aperture 3.70 x 2.80, with
    the neck receding towards -Z behind the screen face at +Z.
    """
    shell = material("graphite_shell", (0.055, 0.056, 0.06), 0.25, 0.52)
    trim = material("chrome_trim", (0.86, 0.88, 0.92), 1.0, 0.12)
    ferrite = material("ferrite", (0.11, 0.10, 0.12), 0.35, 0.72)
    coil = material("yoke_coil", (0.62, 0.28, 0.16), 1.0, 0.34)

    parts = []

    # rectangular tube bezel: outer 4.40 x 3.40, aperture 3.70 x 2.80, depth 0.42
    ow, oh, iw, ih, dz = 2.20, 1.70, 1.85, 1.40, 0.42
    verts, faces = [], []
    for z in (-dz * 0.5, dz * 0.5):
        for (w, h) in ((ow, oh), (iw, ih)):
            for corner in ((-w, -h), (w, -h), (w, h), (-w, h)):
                verts.append((corner[0], corner[1], z))
    # 0-3 outer front, 4-7 inner front, 8-11 outer back, 12-15 inner back
    for c in range(4):
        n = (c + 1) % 4
        faces.append((c, 4 + n, 4 + c, n))            # front ring
        faces.append((8 + c, 12 + c, 12 + n, 8 + n))  # back ring
        faces.append((c, 8 + c, 8 + n, n))            # outer wall
        faces.append((4 + c, 4 + n, 12 + n, 12 + c))  # inner wall
    bezel = new_mesh_object("CRT_Bezel", verts, [], faces, shell)
    add_bevel(bezel, 0.045, 3)
    parts.append(bezel)

    # chrome inner lip, slightly proud of the aperture
    verts2, faces2 = [], []
    lw, lh, tw, th = iw + 0.015, ih + 0.015, iw - 0.09, ih - 0.09
    for z in (dz * 0.5 - 0.02, dz * 0.5 + 0.075):
        for (w, h) in ((lw, lh), (tw, th)):
            for corner in ((-w, -h), (w, -h), (w, h), (-w, h)):
                verts2.append((corner[0], corner[1], z))
    for c in range(4):
        n = (c + 1) % 4
        faces2.append((c, 4 + n, 4 + c, n))
        faces2.append((8 + c, 12 + c, 12 + n, 8 + n))
        faces2.append((c, 8 + c, 8 + n, n))
        faces2.append((4 + c, 4 + n, 12 + n, 12 + c))
    lip = new_mesh_object("CRT_Lip", verts2, [], faces2, trim)
    parts.append(lip)

    # funnel / tube neck: wide square at the screen end tapering to the electron
    # gun. A 4-vertex cone rotated 45 deg gives the square cross-section; the y
    # scale flattens it to the 4:3 aperture ratio.
    #
    # end_fill_type MUST stay open: a capped cone puts a solid square face right in
    # front of the phosphor screen and hides the entire picture. The neck also has to
    # sit fully behind the bezel face (local z <= 0) so nothing it draws can overlap
    # the glass the director mounts at the aperture.
    screen_r = 1.75 * math.sqrt(2.0)   # corner radius for a 1.75 half-side
    gun_r = 0.55 * math.sqrt(2.0)
    bpy.ops.mesh.primitive_cone_add(radius1=gun_r, radius2=screen_r, depth=2.10,
                                    vertices=4, location=(0.0, 0.0, -1.05),
                                    rotation=(0.0, 0.0, math.radians(45)),
                                    end_fill_type="NOTHING")
    funnel = bpy.context.active_object
    funnel.name = "CRT_Funnel"
    funnel.scale = (1.0, 0.80, 1.0)
    funnel.data.materials.append(ferrite)
    parts.append(funnel)

    # deflection yoke: stacked toroids around the neck, flattened to 4:3
    for i, (z, maj, minr) in enumerate(((-0.50, 2.05, 0.20),
                                        (-0.95, 1.74, 0.18),
                                        (-1.38, 1.44, 0.16))):
        bpy.ops.mesh.primitive_torus_add(major_radius=maj, minor_radius=minr,
                                         major_segments=32, minor_segments=12,
                                         location=(0.0, 0.0, z))
        ring = bpy.context.active_object
        ring.name = f"Yoke_{i}"
        ring.scale = (1.0, 0.80, 1.0)
        ring.data.materials.append(coil if i % 2 == 0 else ferrite)
        shade_auto(ring, 45.0)
        parts.append(ring)

    # focus collar and anode cap at the gun end
    bpy.ops.mesh.primitive_cylinder_add(radius=0.86, depth=0.28, vertices=24,
                                        location=(0.0, 0.0, -1.78))
    collar = bpy.context.active_object
    collar.name = "Focus_Collar"
    collar.scale = (1.0, 0.80, 1.0)
    collar.data.materials.append(trim)
    shade_auto(collar, 40.0)
    parts.append(collar)

    bpy.ops.mesh.primitive_cylinder_add(radius=0.42, depth=0.30, vertices=20,
                                        location=(0.0, 0.0, -2.24))
    anode = bpy.context.active_object
    anode.name = "Anode_Cap"
    anode.scale = (1.0, 0.80, 1.0)
    anode.data.materials.append(material("anode_brass", (0.80, 0.60, 0.26), 1.0, 0.24))
    parts.append(anode)

    joined = join_into(parts[0], parts[1:])
    joined.name = "CRTHousing"
    # Bake the axis fix into the geometry instead of leaving it to a runtime
    # rotation: glTF's Y-up conversion then delivers a housing whose aperture
    # already faces +Z, so the director needs no rotation hack at all.
    bpy.ops.object.select_all(action="DESELECT")
    joined.select_set(True)
    bpy.context.view_layer.objects.active = joined
    joined.rotation_euler = (math.radians(90), 0.0, 0.0)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    return joined


# --------------------------------------------------------------------------- main
def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    reset_scene()

    mast = build_mast()
    export_glb(mast, "transmission_mast.glb")

    drum = build_drum()
    export_glb(drum, "channel_drum.glb")

    bezel = build_bezel()
    export_glb(bezel, "crt_housing.glb")

    # a clean empty scene for anyone who reopens the generator
    reset_scene()
    print(f"[meshes] done -> {OUT_DIR}")


if __name__ == "__main__":
    main()
