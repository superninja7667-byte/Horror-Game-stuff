#if UNITY_EDITOR
using System.IO;
using System.Collections.Generic;
using UnityEditor;
using UnityEngine;

namespace Eilla.Editor
{
    /// <summary>
    /// Unity Build Automation pre-export hook. Set this method in the UBA
    /// build target's Advanced Settings > Script Hooks > Pre-Export Method.
    /// It creates the test scene and its build entry on a clean cloud checkout.
    /// </summary>
    public static class EillaCloudBuildHooks
    {
        private const string ScenePath = "Assets/Scenes/EillaMovementTest.unity";

        public static void PreExport()
        {
            if (!File.Exists(ScenePath))
                EillaProjectSetup.BuildMovementTestScene();
            else
                EillaProjectSetup.ConfigureQuestSettings();

            var scenes = new List<EditorBuildSettingsScene>(EditorBuildSettings.scenes);
            bool found = false;
            for (int i = 0; i < scenes.Count; i++)
            {
                if (scenes[i].path == ScenePath)
                {
                    scenes[i] = new EditorBuildSettingsScene(ScenePath, true);
                    found = true;
                    break;
                }
            }
            if (!found)
                scenes.Add(new EditorBuildSettingsScene(ScenePath, true));
            EditorBuildSettings.scenes = scenes.ToArray();

            PlayerSettings.productName = "eilla";
            PlayerSettings.applicationIdentifier = "com.superninja7667.eilla";
            PlayerSettings.SetScriptingBackend(BuildTargetGroup.Android, ScriptingImplementation.IL2CPP);
            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel29;

            Debug.Log("Eilla UBA PreExport: scene and Quest Android/OpenXR settings prepared.");
        }
    }
}
#endif
