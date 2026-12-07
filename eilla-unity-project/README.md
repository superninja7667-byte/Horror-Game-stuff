# eilla — Unity Gorilla-style locomotion test

This is a Unity project built from the uploaded Another Axiom `GorillaLocomotion.unitypackage` reference. It replaces the previous Godot movement prototype with the Unity/XR setup described in the supplied guide.

## Project baseline

- Unity Editor: **2022.3.62f1 LTS**
- XR provider: **Unity OpenXR**
- XR rig: **XR Origin** from XR Core Utilities
- Controller pose tracking: **Tracked Pose Driver (Input System)**
- Input System: 1.11.2
- XR Interaction Toolkit: 3.0.7
- OpenXR Plugin: 1.14.3

## What is already wired

The project includes the original `GorillaLocomotion.Player` and `GorillaLocomotion.Surface` scripts from the uploaded package, with their original Unity script GUIDs preserved. On first open, the editor setup script creates `Assets/Scenes/EillaMovementTest.unity` if it does not exist.

The generated scene contains:

- `Gorilla Rig` with an `XROrigin` component.
- `GorillaPlayer` with a Rigidbody, CapsuleCollider, and the original `Player.cs` component.
- `Main Camera` with a 0.15 m SphereCollider and HMD `TrackedPoseDriver`.
- Left and right controller transforms with `TrackedPoseDriver` actions bound to the left/right XR controller device position and rotation.
- Invisible left/right hand follower spheres. No avatar, body mesh, arm meshes, or controller meshes are created.
- A green collidable test platform, a wall, and two practice blocks.
- Player layer 8, a runtime Player-vs-Player collision ignore, and locomotion casts limited to the Default layer.

The original prefab is **not** used as the active rig because it contains legacy rig components and visible primitive meshes. The scene builder constructs a clean XR Origin hierarchy and assigns the original locomotion script fields directly.

## Open the project

1. Install **Unity 2022.3.62f1** in Unity Hub. Include **Android Build Support**, **Android SDK & NDK Tools**, and **OpenJDK**.
2. Add this folder (`eilla-unity-project`) as a project in Unity Hub and open it. Allow Package Manager to finish resolving packages. The setup script generates the test scene automatically the first time. If it does not, choose **Tools → Eilla → Build Avatar-Free Movement Test Scene**.
3. Open `Assets/Scenes/EillaMovementTest.unity`.

## Finish the Quest OpenXR settings

The project includes the OpenXR and XR Plug-in Management packages. The setup script selects the Input System backend, attempts to assign the OpenXR loader for Android, and enables the Oculus Touch Controller Profile automatically. Check the settings after first import:

1. Open **Edit → Project Settings → XR Plug-in Management** and select the **Android** tab. Confirm **OpenXR** is enabled. If it is not, enable it and run **Tools → Eilla → Configure Quest Android + OpenXR Settings**.
2. Open **Project Settings → XR Plug-in Management → OpenXR**. Confirm **Oculus Touch Controller Profile** appears under Enabled Interaction Profiles. Enable the Meta Quest feature group if it is available in the installed package.
3. Under **Project Settings → Player → Android**, confirm the package name `com.superninja7667.eilla`, ARM64, and IL2CPP. The setup menu applies those player settings.
4. Switch the build platform to Android, then use **File → Build Settings → Build** to export an APK.

## Exact locomotion tuning copied from the provided Gorilla Rig prefab

| Field | Value |
|---|---:|
| Velocity History Size | 8 |
| Max Arm Length | 1.5 |
| Unstick Distance | 1.0 |
| Velocity Limit | 0.4 |
| Max Jump Speed | 6.5 |
| Jump Multiplier | 1.1 |
| Minimum Raycast Distance | 0.05 |
| Default Slide Factor | 0.03 |
| Default Precision | 0.995 |
| Head SphereCollider Radius | 0.15 |

The `Player` layer is deliberately excluded from `locomotionEnabledLayers`; the script only casts against `Default`, which is the world geometry layer. `PlayerCollisionSetup` disables Player-vs-Player contacts at runtime as an additional safeguard.

## Important testing note

This environment does not have the Unity Editor or a connected Quest headset, so this source project has not been compiled by Unity or physically tested on Quest. The files are prepared for Unity 2022.3.62f1 and need an editor import/build and headset test before the movement can be called confirmed working.


Cloud build check: Unity Android ARM64 APK workflow is configured in `.github/workflows/build-eilla-unity-quest-apk.yml`.
