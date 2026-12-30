Shader "Vivify/Mist"
{
    Properties
    {
        _MistOpacity ("Opacity", Range(0, 1)) = 1
        _ColorLow ("Color Near Water", Color) = (0.22, 0.33, 0.36, 1)
        _ColorHigh ("Color At Top", Color) = (0.38, 0.52, 0.56, 1)
        _Density ("Density", Range(0, 0.5)) = 0.1
        _MaxOpacity ("Max Opacity", Range(0, 1)) = 0.7

        [Header(Shape)]
        _WaterHeight ("Water Height (World Y)", Float) = 0
        _MistHeight ("Mist Height", Float) = 3.5
        _SideFade ("Side Fade", Range(0.01, 0.5)) = 0.25
        _NearFade ("Camera Fade Distance", Float) = 4

        [Header(Peaks)]
        _PeakHeight ("Peak Height (x Mist Height, 1 = off)", Range(1, 8)) = 3
        _PeakAmount ("Peak Amount", Range(0, 1)) = 0.45
        _PeakScale ("Peak Scale (higher = narrower)", Float) = 0.1
        _PeakSpeed ("Peak Change Speed", Float) = 0.05
        _TopFade ("Cube Top Fade", Range(0.01, 0.5)) = 0.2

        [Header(Noise)]
        _NoiseScale ("Noise Scale", Float) = 0.22
        _Patchiness ("Patchiness", Range(0, 1)) = 0.8
        _Wind ("Wind (World Units Per Second)", Vector) = (0.3, 0.04, 0.1, 0)

        [Header(Quality)]
        _Steps ("Steps (PC)", Range(4, 32)) = 12
        [Toggle] _HideOnQuest ("Hide On Quest", Float) = 0

        [Header(Camera inside the cube needs Front and Always)]
        [Enum(UnityEngine.Rendering.CullMode)] _Cull ("Cull", Float) = 2
        [Enum(UnityEngine.Rendering.CompareFunction)] _ZTest ("ZTest", Float) = 4
    }

    CGINCLUDE
    #include "UnityCG.cginc"

    struct appdata
    {
        float4 vertex : POSITION;
        UNITY_VERTEX_INPUT_INSTANCE_ID
    };

    struct v2f
    {
        float4 pos : SV_POSITION;
        float3 worldPos : TEXCOORD0;
        float4 screenPos : TEXCOORD1;
        UNITY_VERTEX_OUTPUT_STEREO
    };

    float4 _ColorLow, _ColorHigh, _Wind;
    float _Density, _MaxOpacity, _MistOpacity;
    float _WaterHeight, _MistHeight, _SideFade, _NearFade;
    float _NoiseScale, _Patchiness, _Steps;
    float _PeakHeight, _PeakAmount, _PeakScale, _PeakSpeed, _TopFade;

    v2f vert(appdata v)
    {
        v2f o;
        UNITY_SETUP_INSTANCE_ID(v);
        UNITY_INITIALIZE_OUTPUT(v2f, o);
        UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);
        o.pos = UnityObjectToClipPos(v.vertex);
        o.worldPos = mul(unity_ObjectToWorld, v.vertex).xyz;
        o.screenPos = ComputeScreenPos(o.pos);
        return o;
    }

    float hash31(float3 p)
    {
        p = frac(p * 0.1031);
        p += dot(p, p.zyx + 31.32);
        return frac((p.x + p.y) * p.z);
    }

    float valueNoise(float3 p)
    {
        float3 i = floor(p);
        float3 f = frac(p);
        f = f * f * (3.0 - 2.0 * f);
        float4 a = float4(hash31(i),                   hash31(i + float3(1, 0, 0)),
                          hash31(i + float3(0, 1, 0)), hash31(i + float3(1, 1, 0)));
        float4 b = float4(hash31(i + float3(0, 0, 1)), hash31(i + float3(1, 0, 1)),
                          hash31(i + float3(0, 1, 1)), hash31(i + float3(1, 1, 1)));
        float4 z = lerp(a, b, f.z);
        float2 y = lerp(z.xy, z.zw, f.y);
        return lerp(y.x, y.y, f.x);
    }

    float3 SafeDir(float3 d)
    {
        return float3(abs(d.x) < 1e-6 ? 1e-6 : d.x,
                      abs(d.y) < 1e-6 ? 1e-6 : d.y,
                      abs(d.z) < 1e-6 ? 1e-6 : d.z);
    }

    // Highest point the billows can reach, relative to _MistHeight.
    #define MIST_TOP 1.6

    float MistDensity(float3 wp, float3 op, out float height01)
    {
        // Two noise layers moving at different speeds, so the shapes keep changing.
        float3 wind = _Wind.xyz * _Time.y;
        float n = valueNoise((wp - wind) * _NoiseScale) * 0.65
                + valueNoise((wp - wind * 1.7) * _NoiseScale * 2.7 + 13.7) * 0.35;

        // The noise also raises and lowers the top of the mist: this makes billows.
        float h = max(wp.y - _WaterHeight, 0.0);
        height01 = saturate(h / (max(_MistHeight, 0.01) * MIST_TOP));
        float top = max(_MistHeight, 0.01) * lerp(0.2, MIST_TOP, n);

        // Large, slow noise across the water picks where the mist rises into peaks.
        float2 peakPos = (wp.xz - wind.xz) * _PeakScale;
        float m = valueNoise(float3(peakPos, _Time.y * _PeakSpeed + 5.3));
        float peakStart = lerp(0.85, 0.1, _PeakAmount);
        float peak = smoothstep(peakStart, peakStart + 0.35, m);
        top *= lerp(1.0, _PeakHeight, peak);
        float layer = saturate(1.0 - h / top);

        float patches = lerp(1.0, smoothstep(0.3, 0.75, n), _Patchiness);
        patches = max(patches, peak * saturate(_PeakHeight - 1.0) * 0.6); // Keep peaks filled in

        float2 side = smoothstep(0.0, _SideFade, 0.5 - abs(op.xz));
        float lid = smoothstep(0.0, _TopFade, 0.5 - op.y);
        return layer * layer * (3.0 - 2.0 * layer) * patches * side.x * side.y * lid * _Density;
    }

    float4 March(v2f i, float sceneDepth, int steps)
    {
        if (_MistOpacity <= 0.0) return 0;

        float3 ro = _WorldSpaceCameraPos;
        float3 rd = SafeDir(normalize(i.worldPos - ro));

        // Where the ray enters and leaves the cube.
        float3 oro = mul(unity_WorldToObject, float4(ro, 1)).xyz;
        float3 ord = SafeDir(mul((float3x3)unity_WorldToObject, rd));
        float3 ta = (-0.5 - oro) / ord;
        float3 tb = (0.5 - oro) / ord;
        float3 tNear = min(ta, tb);
        float3 tFar = max(ta, tb);
        float t0 = max(max(tNear.x, tNear.y), max(tNear.z, 0.0));
        float t1 = min(tFar.x, min(tFar.y, tFar.z));

        // Only march between the water surface and the top of the mist.
        float ya = (_WaterHeight - ro.y) / rd.y;
        float yb = (_WaterHeight + _MistHeight * MIST_TOP * _PeakHeight - ro.y) / rd.y;
        t0 = max(t0, min(ya, yb));
        t1 = min(t1, max(ya, yb));

        // Stop at solid scenery.
        float3 forward = -UNITY_MATRIX_V[2].xyz;
        t1 = min(t1, sceneDepth / max(dot(rd, forward), 1e-4));

        float len = t1 - t0;
        if (len <= 0.0) return 0;

        float dt = len / steps;
        float2 pixel = floor(i.pos.xy);
        float jitter = frac(52.9829189 * frac(dot(pixel, float2(0.06711056, 0.00583715))));

        float3 color = 0;
        float trans = 1;

        [loop]
        for (int s = 0; s < steps; s++)
        {
            float t = t0 + (s + jitter) * dt;
            float3 wp = ro + rd * t;
            float3 op = oro + ord * t;
            float height01;
            float d = MistDensity(wp, op, height01) * saturate(t / max(_NearFade, 0.001));
            float a = 1.0 - exp(-d * dt);
            color += trans * a * lerp(_ColorLow.rgb, _ColorHigh.rgb, height01);
            trans *= 1.0 - a;
        }

        // Premultiplied; scaled so it approaches _MaxOpacity smoothly.
        return float4(color, 1.0 - trans) * _MaxOpacity * _MistOpacity;
    }
    ENDCG

    // PC
    SubShader
    {
        Tags { "Queue"="Transparent+10" "RenderType"="Transparent" "IgnoreProjector"="True" "DisableBatching"="True" }
        Pass
        {
            Blend One OneMinusSrcAlpha
            ColorMask RGB   // Leave Beat Saber's bloom alpha alone
            ZWrite Off
            ZTest [_ZTest]
            Cull [_Cull]

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma target 3.5
            #pragma exclude_renderers gles gles3 vulkan
            #pragma multi_compile_instancing

            UNITY_DECLARE_SCREENSPACE_TEXTURE(_CameraDepthTexture);

            float4 frag(v2f i) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);
                float2 uv = i.screenPos.xy / i.screenPos.w;
                float depth = LinearEyeDepth(UNITY_SAMPLE_SCREENSPACE_TEXTURE(_CameraDepthTexture, uv).r);
                if (_WorldSpaceCameraPos.y < _WaterHeight) depth = 1e6; // The mirrored water probe has no depth texture of its own
                return March(i, depth, (int)_Steps);
            }
            ENDCG
        }
    }

    // Quest: few steps, no depth texture
    SubShader
    {
        Tags { "Queue"="Transparent+10" "RenderType"="Transparent" "IgnoreProjector"="True" "DisableBatching"="True" }
        Pass
        {
            Blend One OneMinusSrcAlpha
            ColorMask RGB
            ZWrite Off
            ZTest [_ZTest]
            Cull [_Cull]

            CGPROGRAM
            #pragma vertex vertQuest
            #pragma fragment frag
            #pragma target 3.5
            #pragma multi_compile_instancing

            float _HideOnQuest;

            v2f vertQuest(appdata v)
            {
                v2f o = vert(v);
                if (_HideOnQuest > 0.5) o.pos = 0; // No pixels get drawn, so hidden mist costs almost nothing
                return o;
            }

            float4 frag(v2f i) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);
                return March(i, 1e6, 3);
            }
            ENDCG
        }
    }
}
