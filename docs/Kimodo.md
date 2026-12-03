# Kimodo: animations from a sentence (0.1.45-remake)

Kimodo (github.com/nv-tlabs/kimodo, NVIDIA, Apache-2.0 code; Kimodo-SOMA-RP weights under the NVIDIA Open Model
license) generates motion-capture-quality body motion from English text. It runs on the owner's PC (NVIDIA RTX);
the cloud session has no GPU.

## Flow
1. `kimodo-setup.bat` once: uv + Python 3.11 + PyTorch CUDA + Kimodo in `%LOCALAPPDATA%\GV-kimodo`, Hugging Face login
   (Meta Llama 3 8B Instruct license must be accepted: the text encoder is LLM2Vec on it). The C++ MotionCorrection
   part is skipped (`SKIP_MOTION_CORRECTION_IN_SETUP=1`), so generation always runs with `--no-postprocess`.
   Cards under 16 GB VRAM: `kimodo-gen.bat` sets `TEXT_ENCODER_DEVICE=cpu` (needs plenty of system RAM).
2. `kimodo-gen.bat <ClipName> "<prompt>" [seconds] [converter options]` -> `kimodo-out/<ClipName>.npz` (SOMA 77
   joints, 30 Hz) -> `tools/kimodo_to_clip.py` -> `src/shared/Config/AnimClipsLocal.lua` (gitignored).
3. Studio only: AnimClips merges AnimClipsLocal over its own clips with `preview = true`; Anim builds previews at runtime
   (never the uploaded id of the same name). Dev tab > Animation Check > Kimodo Previews = a button per clip.
   A published place ignores AnimClipsLocal.
4. Keepers: the owner sends `kimodo-out/<Name>.npz` + `<Name>.args.json` (Drive "Ref" folder or chat). In the session:
   `python3 tools/kimodo_to_clip.py <npz> --name <Name> <args> --out src/shared/Config/AnimClips.lua` (marked block
   before `return C`, replaces an older block of that name), preview with export_pose/render_pose, then build_anims +
   upload_models.py --type Animation as usual. A clip that replaces a hand-made one: delete the hand-made `C.<Name>`.

## Converter notes
- Each R15 part follows one SOMA bone (`PARTS` in the script); W = G * Q^-1 keeps the bone direction AND its twist.
  Self-check: `python3 tools/test_kimodo_to_clip.py` (fake motion, T- and A-pose rests, 0 deg error).
- Clips are `ease = "Linear"` (AnimBuild reads `clip.ease`, default Cubic) with keys thinned to `--tol` 3 deg.
- `--speed` (game swings are faster than real life, ~1.3-1.8), `--amp` (bigger angles read better on blocks, ~1.15-1.3),
  `--strike auto` = the fastest hand/foot's farthest reach (SwingTrails + hitstop + damage timing read `strike`),
  `--upper` = torso/head/arms only (plays over walking legs), `--root keep` keeps hip travel (default in place).
- Facing comes from the hips at frame 0 (as Kimodo's own heading); a stance that starts sideways may need `--face`.

## Prompts to try (current combo / skill clips)
Describe one action from start to finish, neutral stance at both ends; 1-2 s.

| Clip | Prompt |
|---|---|
| Brawler_Jab | A boxer in a guard stance throws one fast left jab and returns to guard. |
| Brawler_Cross | A boxer in a guard stance throws a powerful right cross, rotating the hips, and returns to guard. |
| Brawler_Hook | A boxer throws a wide left hook to the head and returns to a guard stance. |
| Brawler_Backfist | A fighter spins around and strikes with a right spinning backfist, then returns to guard. |
| Brawler_Uppercut | A boxer dips low and throws a rising right uppercut, then recovers. |
| Cook_FrontKick | A martial artist chambers the right knee and snaps a front kick forward, then sets the foot down. |
| Cook_SideKick | A martial artist turns sideways and thrusts a strong side kick with the left leg, then recovers. |
| Cook_BackKick | A martial artist spins and drives a back kick behind them with the right leg, then turns back. |
| Cook_AxeKick | A martial artist swings the right leg high overhead and chops it straight down, then recovers. |
| Sword_Slash | A swordsman holding a sword in the right hand slashes diagonally from upper right to lower left. |
| Sword_Backhand | A swordsman swings a backhand horizontal slash with a sword in the right hand from left to right. |
| Sword_Thrust | A swordsman lunges forward and thrusts a sword straight ahead with the right hand, then steps back. |
| Hammer_Sweep | A person swings a heavy two-handed hammer horizontally from right to left. |
| Hammer_Smash | A person lifts a heavy two-handed hammer overhead and smashes it down onto the ground. |
| Sling_Shoot | A person raises a musket to the shoulder, aims, fires with recoil, and lowers it. |
| Baton_Stance | A fighter holds a bamboo staff with both hands in a ready stance, shifting weight gently. (`--loop --priority Idle`) |
| Baton_Smash1 | A fighter holding a bamboo staff with both hands chops it diagonally down from over the right shoulder. |
| Baton_Swing2 | A fighter swings a bamboo staff flat from right to left with both hands. |
| Baton_Rise3 | A fighter sweeps a bamboo staff from low to high in a rising swing with both hands. |
| Baton_Slam4 | A fighter raises a bamboo staff high overhead with both hands and slams it down hard onto the ground. |
| Baton_Twirl | A fighter spins a bamboo staff quickly in front of the body, striking several times. |
| Baton_Vault | A fighter plants a bamboo staff on the ground and vaults forward over it, landing on both feet. (`--root keep`) |
| Med_Toss | A person tosses a small pouch forward underhand with the right hand. |
| Loco_Run | A person runs forward at a steady jog. (use `--loop --root inplace`, trim to one stride with --start/--end) |
