#if UNITY_EDITOR
using System;
using System.IO;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEngine;

namespace Eilla.Editor
{
    /// <summary>Unity Cloud/CI entry point for a directly installable Quest APK.</summary>
    public static class EillaBuild
    {
        private const string ScenePath = "Assets/Scenes/EillaMovementTest.unity";
        private const string OutputPath = "Builds/Quest/eilla-quest-test.apk";

        public static void BuildQuestApk()
        {
            // Ensure the generated scene and Quest player/XR settings exist even on a
            // completely clean cloud runner where no one has opened the Editor UI.
            if (!File.Exists(ScenePath))
                EillaProjectSetup.BuildMovementTestScene();
            else
                EillaProjectSetup.ConfigureQuestSettings();

            EditorUserBuildSettings.SwitchActiveBuildTarget(BuildTargetGroup.Android, BuildTarget.Android);
            PlayerSettings.productName = "eilla";
            PlayerSettings.applicationIdentifier = "com.superninja7667.eilla";
            PlayerSettings.SetScriptingBackend(BuildTargetGroup.Android, ScriptingImplementation.IL2CPP);
            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel29;
            EditorUserBuildSettings.exportAsGoogleAndroidProject = false;

            string outputDirectory = Path.GetDirectoryName(OutputPath);
            if (!Directory.Exists(outputDirectory))
                Directory.CreateDirectory(outputDirectory);

            BuildPlayerOptions options = new BuildPlayerOptions
            {
                scenes = new[] { ScenePath },
                locationPathName = OutputPath,
                target = BuildTarget.Android,
                options = BuildOptions.None
            };

            BuildReport report = BuildPipeline.BuildPlayer(options);
            if (report.summary.result != BuildResult.Succeeded || !File.Exists(OutputPath))
                throw new Exception("eilla Quest APK build failed: " + report.summary.result + ". Check the Unity build log for the first compiler or XR error.");

            Debug.Log("eilla Quest APK created: " + Path.GetFullPath(OutputPath) + " (" + report.summary.totalSize + " bytes)");
        }
    }
}
#endif
