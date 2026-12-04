"""Blender bpy production script for Movie Studio 3D animation pipeline.

Runs headless inside Blender via ``blender --background --python <script>``.
Performs the complete small production workflow:

  1. Low-poly character mesh (body + head)
  2. Armature (skeleton) with bones
  3. Skin binding (mesh to armature with armature modifier + vertex groups)
  4. Walk-cycle animation (keyframed bone poses over 60 frames)
  5. Simple environment (ground plane + prop)
  6. Camera + three-point lighting
  7. Render to MP4 video via Eevee (low resolution, low samples for low-end hardware)

Writes a manifest JSON describing every produced asset path so the backend can
verify completion before reporting success.
"""

import bpy
import json
import math
import os
import sys
from mathutils import Vector, Euler

# ---------------------------------------------------------------------------
# Configuration (low-end hardware friendly)
# ---------------------------------------------------------------------------
WIDTH = int(os.environ.get("MS_RENDER_WIDTH", "640"))
HEIGHT = int(os.environ.get("MS_RENDER_HEIGHT", "360"))
FRAMES = int(os.environ.get("MS_RENDER_FRAMES", "60"))
FPS = int(os.environ.get("MS_RENDER_FPS", "24"))
OUTPUT_DIR = os.environ.get("MS_OUTPUT_DIR", os.path.expanduser("~"))
CHARACTER_NAME = os.environ.get("MS_CHARACTER_NAME", "CartoonCharacter")
OUTPUT_NAME = os.environ.get("MS_OUTPUT_NAME", "animation.mp4")

SCENE_DIR = OUTPUT_DIR
os.makedirs(SCENE_DIR, exist_ok=True)

BLEND_PATH = os.path.join(SCENE_DIR, "scene.blend")
MP4_PATH = os.path.join(SCENE_DIR, OUTPUT_NAME)
MANIFEST_PATH = os.path.join(SCENE_DIR, "manifest.json")


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in list(bpy.data.meshes):
        bpy.data.meshes.remove(block)
    for block in list(bpy.data.materials):
        bpy.data.materials.remove(block)
    for block in list(bpy.data.armatures):
        bpy.data.armatures.remove(block)
    for block in list(bpy.data.actions):
        bpy.data.actions.remove(block)
    for block in list(bpy.data.cameras):
        bpy.data.cameras.remove(block)
    for block in list(bpy.data.lights):
        bpy.data.lights.remove(block)


def setup_render():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.render.resolution_x = WIDTH
    scene.render.resolution_y = HEIGHT
    scene.render.fps = FPS
    scene.frame_start = 1
    scene.frame_end = FRAMES
    scene.render.image_settings.file_format = "FFMPEG"
    scene.render.ffmpeg.format = "MPEG4"
    scene.render.ffmpeg.codec = "H264"
    scene.render.filepath = MP4_PATH
    scene.cycles.device = "CPU"
    scene.cycles.samples = 32
    scene.cycles.use_denoising = False
    scene.cycles.progressive = "PATH"


def create_character_mesh():
    """Build a simple original low-poly character (capsule body + sphere head)."""
    # Body capsule via UV sphere flattened.
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=12, ring_count=6, radius=0.4, location=(0, 0, 0.9)
    )
    body = bpy.context.active_object
    body.name = f"{CHARACTER_NAME}_Body"
    body.scale = (1.0, 1.0, 1.6)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    # Head.
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=12, ring_count=6, radius=0.25, location=(0, 0, 1.75)
    )
    head = bpy.context.active_object
    head.name = f"{CHARACTER_NAME}_Head"

    # Join into one mesh object.
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    head.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    character = bpy.context.active_object
    character.name = CHARACTER_NAME

    mat = bpy.data.materials.new(name=f"{CHARACTER_NAME}_Material")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.9, 0.6, 0.4, 1.0)
    character.data.materials.append(mat)

    return character


def create_armature():
    """Create a simple armature: spine, head, two arms, two legs."""
    bpy.ops.object.armature_add(enter_editmode=True, location=(0, 0, 0.9))
    arm = bpy.context.active_object
    arm.name = f"{CHARACTER_NAME}_Armature"
    edit_bones = arm.data.edit_bones

    spine = edit_bones.new("spine")
    spine.head = Vector((0, 0, 0.9))
    spine.tail = Vector((0, 0, 1.4))
    spine.roll = 0.0

    head_bone = edit_bones.new("head")
    head_bone.head = Vector((0, 0, 1.4))
    head_bone.tail = Vector((0, 0, 1.7))
    head_bone.parent = spine

    l_upper_arm = edit_bones.new("upper_arm.L")
    l_upper_arm.head = Vector((0, 0, 1.3))
    l_upper_arm.tail = Vector((-0.5, 0, 1.3))
    l_upper_arm.parent = spine

    l_lower_arm = edit_bones.new("lower_arm.L")
    l_lower_arm.head = Vector((-0.5, 0, 1.3))
    l_lower_arm.tail = Vector((-0.9, 0, 1.1))
    l_lower_arm.parent = l_upper_arm

    r_upper_arm = edit_bones.new("upper_arm.R")
    r_upper_arm.head = Vector((0, 0, 1.3))
    r_upper_arm.tail = Vector((0.5, 0, 1.3))
    r_upper_arm.parent = spine

    r_lower_arm = edit_bones.new("lower_arm.R")
    r_lower_arm.head = Vector((0.5, 0, 1.3))
    r_lower_arm.tail = Vector((0.9, 0, 1.1))
    r_lower_arm.parent = r_upper_arm

    l_thigh = edit_bones.new("thigh.L")
    l_thigh.head = Vector((0.15, 0, 0.9))
    l_thigh.tail = Vector((0.15, 0, 0.3))
    l_thigh.parent = spine

    l_shin = edit_bones.new("shin.L")
    l_shin.head = Vector((0.15, 0, 0.3))
    l_shin.tail = Vector((0.15, 0, -0.2))
    l_shin.parent = l_thigh

    r_thigh = edit_bones.new("thigh.R")
    r_thigh.head = Vector((-0.15, 0, 0.9))
    r_thigh.tail = Vector((-0.15, 0, 0.3))
    r_thigh.parent = spine

    r_shin = edit_bones.new("shin.R")
    r_shin.head = Vector((-0.15, 0, 0.3))
    r_shin.tail = Vector((-0.15, 0, -0.2))
    r_shin.parent = r_thigh

    bpy.ops.object.editmode_toggle()
    return arm


def bind_mesh_to_rig(character, armature):
    """Parent mesh to armature with automatic weights, then an armature modifier."""
    bpy.ops.object.select_all(action="DESELECT")
    character.select_set(True)
    armature.select_set(True)
    bpy.context.view_layer.objects.active = armature
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    # Ensure an Armature modifier exists.
    mod = character.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = armature


def create_environment():
    """Simple ground plane and one prop."""
    bpy.ops.mesh.primitive_plane_add(size=20, location=(0, 0, -0.2))
    ground = bpy.context.active_object
    ground.name = "Ground"
    mat = bpy.data.materials.new(name="GroundMaterial")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (
        0.2,
        0.5,
        0.2,
        1.0,
    )
    ground.data.materials.append(mat)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(3, 0, 0.5))
    prop = bpy.context.active_object
    prop.name = "PropBox"


def setup_camera_and_lighting():
    """Place a camera and add three-point lighting."""
    bpy.ops.object.camera_add(location=(5, -5, 2.5))
    cam = bpy.context.active_object
    cam.name = "ProductionCamera"
    cam.rotation_euler = Euler((math.radians(65), 0, math.radians(45)))
    bpy.context.scene.camera = cam

    # Key light.
    bpy.ops.object.light_add(type="SUN", location=(5, -5, 5))
    key = bpy.context.active_object
    key.name = "KeyLight"
    key.data.energy = 3.0

    # Fill light.
    bpy.ops.object.light_add(type="SUN", location=(-5, 5, 3))
    fill = bpy.context.active_object
    fill.name = "FillLight"
    fill.data.energy = 1.0

    # Back light.
    bpy.ops.object.light_add(type="SUN", location=(0, 5, 5))
    back = bpy.context.active_object
    back.name = "BackLight"
    back.data.energy = 1.5


def animate_walk(armature, character):
    """Keyframe a basic walk cycle over FRAMES frames."""
    scene = bpy.context.scene
    armature.animation_data_create()
    action = bpy.data.actions.new(name=f"{CHARACTER_NAME}_Walk")
    action.use_fake_user = True
    armature.animation_data.action = action

    bones = [
        "thigh.L", "shin.L", "thigh.R", "shin.R",
        "upper_arm.L", "lower_arm.L", "upper_arm.R", "lower_arm.R",
    ]

    # Neutral pose at frame 1.
    for bone_name in bones:
        pb = armature.pose.bones[bone_name]
        pb.rotation_euler = (0, 0, 0)
        pb.keyframe_insert(data_path="rotation_euler", frame=1)

    half = FRAMES // 2
    for frame in range(2, FRAMES + 1):
        t = (frame - 1) / FRAMES * 2 * math.pi
        swing = math.sin(t) * 0.6
        lift = abs(math.sin(t)) * 0.3

        def set_bone(bone_name, x, y, z):
            pb = armature.pose.bones[bone_name]
            pb.rotation_euler = (x, y, z)
            pb.keyframe_insert(data_path="rotation_euler", frame=frame)

        set_bone("thigh.L", swing, 0, 0)
        set_bone("shin.L", lift * 0.5, 0, 0)
        set_bone("thigh.R", -swing, 0, 0)
        set_bone("shin.R", -lift * 0.5, 0, 0)
        set_bone("upper_arm.L", -swing * 0.5, 0, 0)
        set_bone("lower_arm.L", 0, 0, 0)
        set_bone("upper_arm.R", swing * 0.5, 0, 0)
        set_bone("lower_arm.R", 0, 0, 0)


def main():
    clear_scene()
    setup_render()

    character = create_character_mesh()
    armature = create_armature()
    bind_mesh_to_rig(character, armature)
    create_environment()
    setup_camera_and_lighting()
    animate_walk(armature, character)

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    bpy.ops.render.render(animation=True)

    manifest = {
        "engine": "blender",
        "blender_version": bpy.app.version_string,
        "character_blend": BLEND_PATH,
        "character_mesh": CHARACTER_NAME,
        "armature": f"{CHARACTER_NAME}_Armature",
        "animation_frames": FRAMES,
        "fps": FPS,
        "render_width": WIDTH,
        "render_height": HEIGHT,
        "render_output": MP4_PATH,
        "manifest": MANIFEST_PATH,
    }
    with open(MANIFEST_PATH, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)

    print(json.dumps(manifest, indent=2))


if __name__ == "__main__":
    main()
