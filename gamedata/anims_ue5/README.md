# 150 Animations for the UE5 Mannequin

We made these 150 clips with Cascadeur + AI. Each FBX holds only the skeleton and the motion. There is no mesh, no material, no texture and no prop.

- **Skeleton:** UE5 Mannequin (`SK_Mannequin`), `root` plus 88 bones
- **Frame rate:** 30 fps
- **Unreal version we target:** 5.9

## What Is in the Zip

| Folder or file | What it holds |
|---|---|
| `RootMotion/` | All 150 clips. Clips that travel carry that travel on the `root` bone. |
| `InPlace/` | 103 copies of the clips whose `root` moves more than 15 cm sideways or forward, with that movement removed. Height changes stay. `053_archery_shot` has one too, although its `root` moves only 3 cm. |
| `MANIFEST_150.csv` | Every clip with its name, prompt, length, travel distance and files |
| `LICENSE.txt` | MIT License |
| `SHA256SUMS.txt` | Checksums |

## Import Into Unreal Engine 5.9

1. Unzip the download.
2. You need `SK_Mannequin` in your project. The Third Person template includes it.
3. In the Content Browser, make a new folder.
4. Drag the FBX files you want into that folder.
5. In the import window, pick **SK_Mannequin** as the skeleton, then import. The clips are built for that skeleton, so there is no retargeting.

## Turn On Root Motion

Use a file from `RootMotion/` when you want the animation itself to move your character.

1. Open the clip.
2. In Asset Details, under Root Motion, tick **Enable Root Motion**.
3. Play it as an Animation Montage. In an Animation Blueprint, montages drive root motion by default. To drive it from a state machine or blend space too, set the Animation Blueprint's Root Motion Mode to Root Motion from Everything.

## Steady Loops for Your Movement System

These 17 clips travel at a steady pace and end in the pose they start in, so their `InPlace/` copies loop:

- `001_walk_forward_InPlace` (Forward Walk)
- `002_walk_backward_InPlace` (Backward Walk)
- `003_side_step_InPlace` (Side Steps)
- `004_walk_circle_InPlace` (Circle Walk)
- `005_slalom_walk_InPlace` (Slalom Walk)
- `006_tiptoe_InPlace` (Tiptoe)
- `007_march_InPlace` (March)
- `008_limp_InPlace` (Limp)
- `009_sneak_InPlace` (Sneak)
- `010_strut_InPlace` (Confident Strut)
- `011_jog_InPlace` (Jog)
- `012_sprint_InPlace` (Sprint)
- `013_skip_InPlace` (Skip)
- `014_gallop_InPlace` (Gallop)
- `015_carioca_InPlace` (Carioca Steps)
- `016_zigzag_run_InPlace` (Zigzag Run)
- `020_crouch_walk_InPlace` (Crouch Walk)

`017_run_in_place` already stays on the spot, so you will find it in `RootMotion/`.

## Good to Know

- The other files in `InPlace/` are one-off actions, not loops. Holding the root still on a kick, a roll or a lie-down makes planted feet slide. Use the `RootMotion/` file for those.
- On the stair clips, `018_climb_stairs` and `019_descend_stairs`, `root` stays at floor height and the body rises or drops. Their in-place copies still go up or down, so they do not loop as they are.
- `044_soccer_kick` and `052_discus_throw` start about 84 cm from the origin.
- Clips that use objects, such as weapons, balls, crates, ropes and stairs, include the body motion only. Add your own props.
