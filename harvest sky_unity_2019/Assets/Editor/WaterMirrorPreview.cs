using UnityEditor;
using UnityEngine;
using UnityEngine.Rendering;

// Shows the WaterMirror reflection in the Scene view. In game, the WaterMirrorProbe prefab does this instead.
// Only runs in the editor and is never part of the bundle.
[InitializeOnLoad]
public static class WaterMirrorPreview
{
    const string ShaderName = "Vivify/WaterMirror";
    const int Resolution = 512;

    static MeshRenderer water;
    static ReflectionProbe probe;
    static Camera camera;
    static RenderTexture cube;
    static Vector3 lastPosition;
    static double nextSearch;
    static double nextRender;

    static WaterMirrorPreview()
    {
        EditorApplication.update += Update;
        AssemblyReloadEvents.beforeAssemblyReload += Clear;
        EditorApplication.playModeStateChanged += _ => Clear();
    }

    static void Update()
    {
        double time = EditorApplication.timeSinceStartup;

        if (time > nextSearch)
        {
            nextSearch = time + 0.5;
            water = FindWater();
        }

        SceneView view = SceneView.lastActiveSceneView;
        if (water == null || view == null || view.camera == null || EditorApplication.isPlayingOrWillChangePlaymode || BuildPipeline.isBuildingPlayer)
        {
            Clear();
            return;
        }

        Vector3 position = view.camera.transform.position;
        float waterHeight = water.transform.position.y;
        if (position.y <= waterHeight) return;
        position.y = 2 * waterHeight - position.y;

        bool moved = (position - lastPosition).sqrMagnitude > 1e-6f;
        if (time < nextRender && !(moved && time > nextRender - 0.17)) return;
        nextRender = time + 0.2;
        lastPosition = position;

        if (probe == null || camera == null || cube == null) Create();
        probe.transform.position = position;
        camera.transform.position = position;
        camera.RenderToCubemap(cube);

        if (moved) view.Repaint();
    }

    static MeshRenderer FindWater()
    {
        foreach (MeshRenderer renderer in Object.FindObjectsOfType<MeshRenderer>())
        {
            Material material = renderer.sharedMaterial;
            if (renderer.enabled && material != null && material.shader != null && material.shader.name == ShaderName) return renderer;
        }
        return null;
    }

    static void Create()
    {
        Clear();

        cube = new RenderTexture(Resolution, Resolution, 24, RenderTextureFormat.ARGB32)
        {
            dimension = TextureDimension.Cube,
            useMipMap = true,
            autoGenerateMips = true,
            hideFlags = HideFlags.HideAndDontSave
        };
        cube.Create();

        GameObject probeObject = EditorUtility.CreateGameObjectWithHideFlags("Water Mirror Preview Probe", HideFlags.HideAndDontSave, typeof(ReflectionProbe));
        probe = probeObject.GetComponent<ReflectionProbe>();
        probe.mode = ReflectionProbeMode.Custom;
        probe.customBakedTexture = cube;
        probe.size = Vector3.one * 2000;
        probe.importance = 1000;

        GameObject cameraObject = EditorUtility.CreateGameObjectWithHideFlags("Water Mirror Preview Camera", HideFlags.HideAndDontSave, typeof(Camera));
        camera = cameraObject.GetComponent<Camera>();
        camera.enabled = false;
        camera.cameraType = CameraType.Reflection;
        camera.clearFlags = CameraClearFlags.SolidColor;
        camera.backgroundColor = Color.clear;
        camera.nearClipPlane = 0.1f;
        camera.farClipPlane = 1500;
        camera.allowHDR = false;
        camera.useOcclusionCulling = false;
    }

    static void Clear()
    {
        if (probe != null) Object.DestroyImmediate(probe.gameObject);
        if (camera != null) Object.DestroyImmediate(camera.gameObject);
        if (cube != null) Object.DestroyImmediate(cube);
        probe = null;
        camera = null;
        cube = null;
        lastPosition = Vector3.zero;
    }
}
