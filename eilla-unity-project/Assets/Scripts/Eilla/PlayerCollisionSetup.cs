using UnityEngine;

namespace Eilla
{
    /// <summary>
    /// Keeps every part of the invisible player rig on the Player layer and
    /// prevents Player-vs-Player collisions. Locomotion casts only query Default.
    /// </summary>
    [DefaultExecutionOrder(-500)]
    public sealed class PlayerCollisionSetup : MonoBehaviour
    {
        private void Awake()
        {
            int playerLayer = LayerMask.NameToLayer("Player");
            if (playerLayer < 0)
            {
                Debug.LogError("Eilla: Add a Unity layer named 'Player' before playing.", this);
                return;
            }

            Physics.IgnoreLayerCollision(playerLayer, playerLayer, true);

            Transform[] rigParts = GetComponentsInChildren<Transform>(true);
            foreach (Transform part in rigParts)
                part.gameObject.layer = playerLayer;

            GorillaLocomotion.Player locomotion = GetComponent<GorillaLocomotion.Player>();
            if (locomotion != null)
                locomotion.locomotionEnabledLayers = LayerMask.GetMask("Default");
        }
    }
}
