# eilla — movement-only Quest test

This build intentionally contains **no visible player avatar, torso, arms, hands, or player model**. It has only the sky, one green platform, the XR camera, and invisible controller tracking nodes.

## Locomotion port

The mechanics are ported from the uploaded `GorillaLocomotion.unitypackage`:

- `Player.cs`: head-limited hand positions, left/right hand sphere sweeps, planted-hand anchoring, averaged correction when both hands are planted, head collision sweep, slide handling, unstick distance, velocity history, and release momentum.
- `Gorilla Rig.prefab`: movement values copied from the serialized Player component:
  - velocity history: 8 frames
  - maximum arm length: 1.5 m
  - unstick distance: 1 m
  - velocity limit: 0.4
  - maximum jump speed: 6.5
  - jump multiplier: 1.1
  - hand sphere radius: 0.05 m
  - head sphere radius: 0.15 m
  - slide factor: 0.03
  - cast precision: 0.995

The original package is Unity C#. This file is a GDScript port of its movement logic for the native Godot/OpenXR Quest test. It is not the original Unity script running inside Godot, and it has not been physically verified on a headset yet.

## Test

1. Install the APK on a Meta Quest headset.
2. Launch eilla and allow the OpenXR session to start.
3. Reach down and press either controller hand against the green platform.
4. Push the planted hand backward/down/sideways; the XR rig should move opposite the hand correction.
5. Use both hands together to brace and push; release to test momentum.

The test is intentionally limited to the one flat platform so locomotion can be tuned before adding the player model or horror map.
