"""StoryForge Kaggle GPU renderer.

Upload render_request.json to /kaggle/working before running.
Primary model : CogVideoX-5B  (best quality, ~10 min/shot on T4)
Fallback model: Wan2.1 T2V 1.3B (faster, lower quality)

Output: /kaggle/working/rendered_clips/scene_NNN.mp4
"""
import gc, json, traceback
from pathlib import Path

REQUEST = Path("/kaggle/working/render_request.json")
OUT = Path("/kaggle/working/rendered_clips")
OUT.mkdir(parents=True, exist_ok=True)

if not REQUEST.exists():
    raise FileNotFoundError("Upload render_request.json to /kaggle/working first.")

job = json.loads(REQUEST.read_text(encoding="utf-8"))
print(f"Project: {job.get('title')} | Scenes: {len(job['scenes'])}")
print(f"Primary: CogVideoX-5B | Fallback: Wan2.1-T2V-1.3B")

# ---------------------------------------------------------------------------
# CogVideoX-5B renderer
# ---------------------------------------------------------------------------

def render_cogvideox(prompt: str, seconds: float, out: Path) -> None:
    import torch
    from diffusers import CogVideoXPipeline
    from diffusers.utils import export_to_video

    pipe = CogVideoXPipeline.from_pretrained(
        "THUDM/CogVideoX-5b",
        torch_dtype=torch.float16,
        variant="fp16",
    )
    pipe.enable_model_cpu_offload()
    if hasattr(pipe.vae, "enable_tiling"):
        pipe.vae.enable_tiling()

    # CogVideoX generates at 8 fps; 49 frames max on T4
    num_frames = max(16, min(49, int(seconds * 8)))
    result = pipe(
        prompt=prompt,
        num_videos_per_prompt=1,
        num_inference_steps=30,
        num_frames=num_frames,
        guidance_scale=6.0,
    )
    export_to_video(result.frames[0], str(out), fps=8)
    del pipe, result
    gc.collect()
    torch.cuda.empty_cache()

# ---------------------------------------------------------------------------
# Wan2.1 1.3B fallback
# ---------------------------------------------------------------------------

def render_wan(prompt: str, seconds: float, out: Path) -> None:
    import torch
    from diffusers import WanPipeline
    from diffusers.utils import export_to_video

    pipe = WanPipeline.from_pretrained(
        "Wan-AI/Wan2.1-T2V-1.3B-Diffusers",
        torch_dtype=torch.float16,
    )
    pipe.enable_model_cpu_offload()
    if hasattr(pipe.vae, "enable_tiling"):
        pipe.vae.enable_tiling()

    num_frames = max(16, min(81, int(seconds * 8)))
    result = pipe(
        prompt=prompt,
        num_frames=num_frames,
        height=480,
        width=832,
        num_inference_steps=25,
        guidance_scale=5.0,
    )
    export_to_video(result.frames[0], str(out), fps=8)
    del pipe, result
    gc.collect()
    torch.cuda.empty_cache()

# ---------------------------------------------------------------------------
# Main render loop
# ---------------------------------------------------------------------------

failed = []
for scene in job["scenes"]:
    n = int(scene["scene_number"])
    out = OUT / f"scene_{n:03d}.mp4"

    if out.exists():
        print(f"⏭  Scene {n}: already rendered, skipping.")
        continue

    prompt = scene["visual_prompt"]
    secs = float(scene.get("duration_seconds", 5))
    print(f"\n🎬 Scene {n}/{len(job['scenes'])} ({secs}s): {prompt[:80]}...")

    try:
        print("   → CogVideoX-5B...")
        render_cogvideox(prompt, secs, out)
        print(f"   ✅ CogVideoX done → {out.name}")
    except Exception as e:
        print(f"   ⚠️  CogVideoX failed: {repr(e)}")
        traceback.print_exc()
        try:
            import torch; gc.collect(); torch.cuda.empty_cache()
            print("   → Wan2.1 1.3B fallback...")
            render_wan(prompt, secs, out)
            print(f"   ✅ Wan2.1 done → {out.name}")
        except Exception as e2:
            print(f"   ❌ Wan2.1 also failed: {repr(e2)}")
            traceback.print_exc()
            failed.append(n)

print(f"\n{'='*50}")
print(f"Rendered: {len(list(OUT.glob('scene_*.mp4')))} clips in {OUT}")
if failed:
    print(f"Failed scenes: {failed}")
else:
    print("All scenes rendered successfully!")
print("Download all MP4s and import them into the StoryForge app.")
