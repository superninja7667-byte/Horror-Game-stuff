#if UNITY_EDITOR
using System;
using System.IO;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEditor.XR.Management;
using UnityEditor.XR.Management.Metadata;
using UnityEngine;
using UnityEngine.SceneManagement;
using UnityEngine.XR.Management;
using UnityEngine.InputSystem;
using UnityEngine.InputSystem.XR;
using Unity.XR.CoreUtils;
using GorillaLocomotion;

namespace Eilla.Editor
{
    /// <summary>
    /// Creates the reference rig described in the setup guide.
    /// No player model, visible arms, controller meshes, or hand meshes are created.
    /// </summary>
    [InitializeOnLoad]
    public static class EillaProjectSetup
    {
        private const string ScenePath = "Assets/Scenes/EillaMovementTest.unity";
        private const string MaterialPath = "Assets/Materials/PlatformGreen.mat";
        private const int PlayerLayer = 8;

        static EillaProjectSetup()
        {
            EditorApplication.delayCall += CreateSceneOnFirstOpen;
        }

        private static void CreateSceneOnFirstOpen()
        {
            if (EditorApplication.isCompiling || EditorApplication.isPlaying)
                return;

            if (!File.Exists(ScenePath))
                BuildMovementTestScene();
        }

        [MenuItem("Tools/Eilla/Build Avatar-Free Movement Test Scene")]
        public static void BuildMovementTestScene()
        {
            EnsureFolders();
            EnsurePlayerLayer();
            ConfigureAndroidPlayerSettings();
            ConfigureAndroidOpenXR();

            Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
            scene.name = "EillaMovementTest";

            CreateEnvironment();
            CreateRig();

            EditorSceneManager.SaveScene(scene, ScenePath);
            AddSceneToBuildSettings(ScenePath);
            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();
            Debug.Log("Eilla: Created the avatar-free Gorilla locomotion test scene. Enable Android OpenXR and the Oculus Touch profile in Project Settings before building for Quest.");
        }

        [MenuItem("Tools/Eilla/Configure Quest Android + OpenXR Settings")]
        public static void ConfigureQuestSettings()
        {
            ConfigureAndroidPlayerSettings();
            ConfigureAndroidOpenXR();
        }

        public static void ConfigureAndroidPlayerSettings()
        {
            PlayerSettings.productName = "eilla";
            PlayerSettings.applicationIdentifier = "com.superninja7667.eilla";
            PlayerSettings.SetScriptingBackend(BuildTargetGroup.Android, ScriptingImplementation.IL2CPP);
            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel29;
            PlayerSettings.defaultInterfaceOrientation = UIOrientation.LandscapeLeft;
            PlayerSettings.SetApiCompatibilityLevel(BuildTargetGroup.Android, ApiCompatibilityLevel.NET_Standard_2_1);

            // OpenXR requires the Input System backend. Unity 2022.3 defaults may
            // still be set to the legacy Input Manager or Both.
            UnityEngine.Object[] playerSettingsAssets = AssetDatabase.LoadAllAssetsAtPath("ProjectSettings/ProjectSettings.asset");
            if (playerSettingsAssets != null && playerSettingsAssets.Length > 0)
            {
                SerializedObject serializedPlayerSettings = new SerializedObject(playerSettingsAssets[0]);
                SerializedProperty activeInputHandler = serializedPlayerSettings.FindProperty("activeInputHandler");
                if (activeInputHandler != null)
                {
                    activeInputHandler.intValue = 1; // Input System Package (New).
                    serializedPlayerSettings.ApplyModifiedProperties();
                }
            }
        }

        private static void ConfigureAndroidOpenXR()
        {
            try
            {
                // Create XR Plug-in Management settings for Android when the project is fresh.
                XRGeneralSettingsPerBuildTarget buildTargetSettings = XRGeneralSettingsPerBuildTarget.GetOrCreate();
                if (buildTargetSettings == null)
                {
                    Debug.LogWarning("Eilla: Could not create XR Plug-in Management settings. Enable OpenXR manually in Project Settings.");
                    return;
                }

                if (!buildTargetSettings.HasSettingsForBuildTarget(BuildTargetGroup.Android))
                    buildTargetSettings.CreateDefaultSettingsForBuildTarget(BuildTargetGroup.Android);
                if (!buildTargetSettings.HasManagerSettingsForBuildTarget(BuildTargetGroup.Android))
                    buildTargetSettings.CreateDefaultManagerSettingsForBuildTarget(BuildTargetGroup.Android);

                XRManagerSettings androidManager = buildTargetSettings.ManagerSettingsForBuildTarget(BuildTargetGroup.Android);
                if (androidManager == null)
                {
                    Debug.LogWarning("Eilla: Android XR manager settings could not be created. Enable OpenXR manually in Project Settings.");
                    return;
                }

                bool assigned = XRPackageMetadataStore.AssignLoader(
                    androidManager,
                    "UnityEngine.XR.OpenXR.OpenXRLoader",
                    BuildTargetGroup.Android);

                if (assigned)
                    Debug.Log("Eilla: OpenXR loader assigned to the Android build target.");
                else
                    Debug.LogWarning("Eilla: Could not assign OpenXR automatically. Enable it manually in Project Settings → XR Plug-in Management → Android.");

                // Enable Oculus Touch Controller Profile when that feature exists in the installed OpenXR package.
                Type settingsType = Type.GetType("UnityEngine.XR.OpenXR.OpenXRSettings, Unity.XR.OpenXR");
                Type featureType = Type.GetType("UnityEngine.XR.OpenXR.Features.OpenXRFeature, Unity.XR.OpenXR");
                if (settingsType == null || featureType == null)
                    return;

                var getSettings = settingsType.GetMethod("GetSettingsForBuildTargetGroup",
                    System.Reflection.BindingFlags.Public | System.Reflection.BindingFlags.Static);
                object openXrSettings = getSettings?.Invoke(null, new object[] { BuildTargetGroup.Android });
                if (openXrSettings == null)
                    return;

                var getFeatures = settingsType.GetMethods(System.Reflection.BindingFlags.Public | System.Reflection.BindingFlags.Instance);
                foreach (var method in getFeatures)
                {
                    if (method.Name != "GetFeatures" || !method.IsGenericMethodDefinition || method.GetParameters().Length != 0)
                        continue;

                    var typedMethod = method.MakeGenericMethod(featureType);
                    var result = typedMethod.Invoke(openXrSettings, null) as System.Collections.IEnumerable;
                    if (result == null)
                        continue;

                    foreach (object feature in result)
                    {
                        UnityEngine.Object featureObject = feature as UnityEngine.Object;
                        if (featureObject == null || !featureObject.GetType().Name.Contains("OculusTouchControllerProfile"))
                            continue;

                        SerializedObject serializedFeature = new SerializedObject(featureObject);
                        SerializedProperty enabled = serializedFeature.FindProperty("m_enabled");
                        if (enabled != null)
                        {
                            enabled.boolValue = true;
                            serializedFeature.ApplyModifiedProperties();
                            Debug.Log("Eilla: Enabled the Oculus Touch Controller Profile for Android.");
                        }
                    }
                }
            }
            catch (Exception exception)
            {
                Debug.LogWarning("Eilla: OpenXR auto-configuration was incomplete. Finish the Android OpenXR settings manually in Project Settings. Details: " + exception.Message);
            }
        }

        private static void EnsureFolders()
        {
            foreach (string folder in new[]
            {
                "Assets/Scenes", "Assets/Materials", "Assets/Scripts",
                "Assets/Scripts/Eilla", "Assets/Scripts/NewGorillaLocomotionScripts"
            })
            {
                if (!AssetDatabase.IsValidFolder(folder))
                {
                    string parent = Path.GetDirectoryName(folder).Replace('\\', '/');
                    string name = Path.GetFileName(folder);
                    AssetDatabase.CreateFolder(parent, name);
                }
            }
        }

        private static void EnsurePlayerLayer()
        {
            UnityEngine.Object tagManagerAsset = AssetDatabase.LoadAllAssetsAtPath("ProjectSettings/TagManager.asset")[0];
            SerializedObject tagManager = new SerializedObject(tagManagerAsset);
            SerializedProperty layers = tagManager.FindProperty("layers");

            int existing = -1;
            for (int i = 8; i < layers.arraySize; i++)
            {
                if (layers.GetArrayElementAtIndex(i).stringValue == "Player")
                {
                    existing = i;
                    break;
                }
            }

            if (existing < 0)
            {
                SerializedProperty slot = layers.GetArrayElementAtIndex(PlayerLayer);
                if (!string.IsNullOrEmpty(slot.stringValue) && slot.stringValue != "Player")
                    Debug.LogWarning("Eilla: Layer 8 is already in use; the test rig expects the Player layer at index 8.");
                else
                    slot.stringValue = "Player";
            }

            tagManager.ApplyModifiedPropertiesWithoutUndo();
        }

        private static void CreateEnvironment()
        {
            RenderSettings.ambientMode = UnityEngine.Rendering.AmbientMode.Flat;
            RenderSettings.ambientLight = new Color(0.70f, 0.76f, 0.80f);
            RenderSettings.ambientIntensity = 1.0f;

            GameObject sunObject = new GameObject("Directional Light");
            Light sun = sunObject.AddComponent<Light>();
            sun.type = LightType.Directional;
            sun.intensity = 1.1f;
            sunObject.transform.rotation = Quaternion.Euler(50f, -30f, 0f);

            Material green = GetOrCreatePlatformMaterial();
            CreateSolid("Ground", new Vector3(0f, -0.35f, 0f), new Vector3(30f, 0.7f, 30f), green, true);
            CreateSolid("Low Wall", new Vector3(0f, 0.9f, 5f), new Vector3(5f, 1.8f, 0.45f), green, true);
            CreateSolid("Practice Block Left", new Vector3(-3f, 0.55f, 2f), new Vector3(1.5f, 1.1f, 1.5f), green, true);
            CreateSolid("Practice Block Right", new Vector3(3f, 0.8f, -2f), new Vector3(1.5f, 1.6f, 1.5f), green, true);
        }

        private static Material GetOrCreatePlatformMaterial()
        {
            Material material = AssetDatabase.LoadAssetAtPath<Material>(MaterialPath);
            if (material != null)
                return material;

            Shader shader = Shader.Find("Standard");
            if (shader == null)
                shader = Shader.Find("Universal Render Pipeline/Lit");
            material = new Material(shader) { name = "Platform Green", color = new Color(0.20f, 0.62f, 0.22f) };
            AssetDatabase.CreateAsset(material, MaterialPath);
            return material;
        }

        private static GameObject CreateSolid(string objectName, Vector3 position, Vector3 size, Material material, bool addSurface)
        {
            GameObject solid = GameObject.CreatePrimitive(PrimitiveType.Cube);
            solid.name = objectName;
            solid.transform.position = position;
            solid.transform.localScale = size;
            solid.layer = 0; // Default: walkable/locomotion-enabled world geometry.
            solid.GetComponent<MeshRenderer>().sharedMaterial = material;
            if (addSurface)
            {
                Surface surface = solid.AddComponent<Surface>();
                surface.slipPercentage = 0f;
            }
            return solid;
        }

        private static void CreateRig()
        {
            GameObject rig = new GameObject("Gorilla Rig");
            rig.layer = PlayerLayer;
            XROrigin xrOrigin = rig.AddComponent<XROrigin>();
            xrOrigin.Origin = rig;
            xrOrigin.RequestedTrackingOriginMode = XROrigin.TrackingOriginMode.Floor;

            GameObject gorillaPlayer = new GameObject("GorillaPlayer");
            gorillaPlayer.layer = PlayerLayer;
            gorillaPlayer.transform.SetParent(rig.transform, false);
            xrOrigin.CameraFloorOffsetObject = gorillaPlayer;

            Rigidbody body = gorillaPlayer.AddComponent<Rigidbody>();
            body.mass = 1f;
            body.useGravity = true;
            body.interpolation = RigidbodyInterpolation.Interpolate;
            body.collisionDetectionMode = CollisionDetectionMode.ContinuousDynamic;
            body.constraints = RigidbodyConstraints.FreezeRotation;

            CapsuleCollider bodyCollider = gorillaPlayer.AddComponent<CapsuleCollider>();
            bodyCollider.center = new Vector3(0f, 0.9f, 0f);
            bodyCollider.radius = 0.25f;
            bodyCollider.height = 1.8f;
            bodyCollider.direction = 1;

            GameObject cameraObject = new GameObject("Main Camera");
            cameraObject.tag = "MainCamera";
            cameraObject.layer = PlayerLayer;
            cameraObject.transform.SetParent(gorillaPlayer.transform, false);
            Camera camera = cameraObject.AddComponent<Camera>();
            camera.nearClipPlane = 0.01f;
            camera.farClipPlane = 150f;
            camera.cullingMask = ~(1 << PlayerLayer);
            cameraObject.AddComponent<AudioListener>();
            SphereCollider headCollider = cameraObject.AddComponent<SphereCollider>();
            headCollider.radius = 0.15f;
            headCollider.isTrigger = false;
            AddPoseDriver(cameraObject, "<XRHMD>/centerEyePosition", "<XRHMD>/centerEyeRotation");
            xrOrigin.Camera = camera;

            GameObject leftController = CreateTrackedController(gorillaPlayer.transform, "LeftHand Controller", new Vector3(-0.25f, 1.0f, 0.2f), "<XRController>{LeftHand}/devicePosition", "<XRController>{LeftHand}/deviceRotation");
            GameObject rightController = CreateTrackedController(gorillaPlayer.transform, "RightHand Controller", new Vector3(0.25f, 1.0f, 0.2f), "<XRController>{RightHand}/devicePosition", "<XRController>{RightHand}/deviceRotation");

            Transform leftFollower = CreateInvisibleFollower(gorillaPlayer.transform, "LeftHand Follower", leftController.transform.localPosition);
            Transform rightFollower = CreateInvisibleFollower(gorillaPlayer.transform, "RightHand Follower", rightController.transform.localPosition);

            Player player = gorillaPlayer.AddComponent<Player>();
            player.headCollider = headCollider;
            player.bodyCollider = bodyCollider;
            player.leftHandFollower = leftFollower;
            player.rightHandFollower = rightFollower;
            player.leftHandTransform = leftController.transform;
            player.rightHandTransform = rightController.transform;
            player.velocityHistorySize = 8;
            player.maxArmLength = 1.5f;
            player.unStickDistance = 1.0f;
            player.velocityLimit = 0.4f;
            player.maxJumpSpeed = 6.5f;
            player.jumpMultiplier = 1.1f;
            player.minimumRaycastDistance = 0.05f;
            player.defaultSlideFactor = 0.03f;
            player.defaultPrecision = 0.995f;
            player.rightHandOffset = Vector3.zero;
            player.leftHandOffset = Vector3.zero;
            player.locomotionEnabledLayers = LayerMask.GetMask("Default"); // Excludes Player layer.

            gorillaPlayer.AddComponent<Eilla.PlayerCollisionSetup>();
            Physics.IgnoreLayerCollision(PlayerLayer, PlayerLayer, true);
        }

        private static GameObject CreateTrackedController(Transform parent, string objectName, Vector3 startPosition, string positionPath, string rotationPath)
        {
            GameObject controller = new GameObject(objectName);
            controller.layer = PlayerLayer;
            controller.transform.SetParent(parent, false);
            controller.transform.localPosition = startPosition;
            AddPoseDriver(controller, positionPath, rotationPath);
            return controller;
        }

        private static Transform CreateInvisibleFollower(Transform parent, string objectName, Vector3 startPosition)
        {
            GameObject follower = new GameObject(objectName);
            follower.layer = PlayerLayer;
            follower.transform.SetParent(parent, false);
            follower.transform.localPosition = startPosition;

            SphereCollider sphere = follower.AddComponent<SphereCollider>();
            sphere.radius = 0.05f;
            sphere.isTrigger = false;

            // The hidden follower sphere is a real collider attached to GorillaPlayer's
            // Rigidbody. Player.cs still performs the predictive surface collision casts.
            return follower.transform;
        }

        private static void AddPoseDriver(GameObject target, string positionBinding, string rotationBinding)
        {
            TrackedPoseDriver driver = target.AddComponent<TrackedPoseDriver>();
            InputAction position = new InputAction("Tracked Position", InputActionType.Value, positionBinding, expectedControlType: "Vector3");
            InputAction rotation = new InputAction("Tracked Rotation", InputActionType.Value, rotationBinding, expectedControlType: "Quaternion");
            driver.positionInput = new InputActionProperty(position);
            driver.rotationInput = new InputActionProperty(rotation);
            driver.trackingType = TrackedPoseDriver.TrackingType.RotationAndPosition;
        }

        private static void AddSceneToBuildSettings(string scenePath)
        {
            var scenes = new System.Collections.Generic.List<EditorBuildSettingsScene>(EditorBuildSettings.scenes);
            for (int i = 0; i < scenes.Count; i++)
            {
                if (scenes[i].path == scenePath)
                {
                    scenes[i] = new EditorBuildSettingsScene(scenePath, true);
                    EditorBuildSettings.scenes = scenes.ToArray();
                    return;
                }
            }
            scenes.Add(new EditorBuildSettingsScene(scenePath, true));
            EditorBuildSettings.scenes = scenes.ToArray();
        }
    }
}
#endif
