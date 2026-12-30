Shader "Vivify/WaterMirror"
{
    // Reflects a realtime reflection probe that follows the player's head, mirrored below the water.
    // Idea from the water Swifter made for nasafrasa's "Get Your Wish" map
    Properties
    {
        _Color ("Base Color", Color) = (0.02, 0.03, 0.04, 1)
        _Reflectivity ("Reflectivity", Range(0, 1)) = 1
        _FresnelBase ("Fresnel Base", Range(0, 1)) = 0.3
        _FresnelPower ("Fresnel Power", Range(0.5, 8)) = 4

        [Header(Ripples)]
        _WaveScale ("Wave Scale", Float) = 0.4
        _WaveSpeed ("Wave Speed", Float) = 0.3
        _WaveStrength ("Wave Strength", Range(0, 1)) = 0.15
        _WaveFade ("Distance Fade", Range(0, 10)) = 3

        [Header(Mirror)]
        _MirrorDistance ("Focus Distance", Range(2, 200)) = 40
        _MirrorMaxBrightness ("Max Brightness", Range(0.1, 10)) = 1
        _MirrorGlow ("Glow", Range(0, 1)) = 1
        _MirrorGlowStart ("Glow Min Brightness", Range(0, 0.95)) = 0.6

        [Header(Quest Water)]
        _QuestHorizon ("Horizon Color", Color) = (0.05, 0.12, 0.14, 1)
        _QuestSky ("Sky Color", Color) = (0.01, 0.02, 0.04, 1)
        _QuestGlintColor ("Glint Color", Color) = (0.4, 0.7, 0.8, 1)
        _QuestGlintDir ("Glint Direction", Vector) = (0, 0.15, 1, 0)
        _QuestGlintPower ("Glint Sharpness", Range(8, 1000)) = 200
        _QuestGlow ("Glint Glow", Range(0, 1)) = 0.5
    }
    SubShader
    {
        Tags { "RenderType"="Opaque" "Queue"="AlphaTest+49" }

        Pass
        {
            ZWrite On
            Cull Back

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma target 3.5
            #pragma exclude_renderers gles gles3 vulkan
            #pragma multi_compile_instancing

            #include "UnityCG.cginc"
            #include "../VivifyTemplate/Utilities/Shader Functions/Noise.cginc"

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                float3 worldPos : TEXCOORD0;
                float3 normal : TEXCOORD1;
                UNITY_VERTEX_OUTPUT_STEREO
            };

            float4 _Color;
            float _Reflectivity;
            float _FresnelBase;
            float _FresnelPower;
            float _WaveScale;
            float _WaveSpeed;
            float _WaveStrength;
            float _WaveFade;
            float _MirrorDistance;
            float _MirrorMaxBrightness;
            float _MirrorGlow;
            float _MirrorGlowStart;

            v2f vert (appdata v)
            {
                v2f o;
                UNITY_SETUP_INSTANCE_ID(v);
                UNITY_INITIALIZE_OUTPUT(v2f, o);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);

                o.pos = UnityObjectToClipPos(v.vertex);
                o.worldPos = mul(unity_ObjectToWorld, v.vertex).xyz;
                o.normal = UnityObjectToWorldNormal(v.normal);
                return o;
            }

            float WaveHeight(float2 p)
            {
                float time = _Time.y * _WaveSpeed;
                float h = simplex(float3(p * _WaveScale, time));
                h += 0.5 * simplex(float3(p * _WaveScale * 2.3 + 17.1, time * 1.4));
                return h;
            }

            float3 RippleNormal(float3 worldPos, float3 n, float strength)
            {
                float2 p = worldPos.xz;
                float eps = 0.05;
                float h = WaveHeight(p);
                float dx = (WaveHeight(p + float2(eps, 0)) - h) / eps;
                float dz = (WaveHeight(p + float2(0, eps)) - h) / eps;

                float3 t = normalize(cross(n, float3(0, 0, 1)));
                float3 b = cross(t, n);
                return normalize(n - (t * dx + b * dz) * strength);
            }

            // Where the probe is: the head (between both eyes), mirrored below the water
            float3 MirroredHead(float waterHeight)
            {
                #if defined(USING_STEREO_MATRICES)
                    float3 head = (unity_StereoWorldSpaceCameraPos[0] + unity_StereoWorldSpaceCameraPos[1]) * 0.5;
                #else
                    float3 head = _WorldSpaceCameraPos;
                #endif
                head.y = 2 * waterHeight - head.y;
                return head;
            }

            fixed4 frag (v2f i) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);

                float3 surfaceNormal = normalize(i.normal);
                float footprint = length(fwidth(i.worldPos)) * _WaveScale;
                float waveFade = saturate(1 - footprint * _WaveFade);
                float3 n = RippleNormal(i.worldPos, surfaceNormal, _WaveStrength * waveFade * waveFade);
                float3 viewDir = normalize(i.worldPos - _WorldSpaceCameraPos);
                float3 r = reflect(viewDir, n);
                r.y = abs(r.y);

                // The probe has one position for both eyes, so aim at a point at the focus distance
                float3 dir = i.worldPos + r * _MirrorDistance - MirroredHead(i.worldPos.y);
                float4 probe = UNITY_SAMPLE_TEXCUBE_LOD(unity_SpecCube0, dir, 0);
                float3 env = min(probe.rgb, _MirrorMaxBrightness);

                // Dark pixels with bloom turn white in game, so only bright reflections glow
                float glow = smoothstep(_MirrorGlowStart, 1, max(max(probe.r, probe.g), probe.b)) * saturate(probe.a) * _MirrorGlow;

                float NdotV = saturate(dot(surfaceNormal, -viewDir));
                float fresnel = _FresnelBase + (1 - _FresnelBase) * pow(1 - NdotV, _FresnelPower);
                float amount = _Reflectivity * fresnel;

                return fixed4(lerp(_Color.rgb, env, amount), glow * amount);
            }
            ENDCG
        }
    }

    SubShader
    {
        Tags { "RenderType"="Transparent" "Queue"="AlphaTest+50" }

        Pass
        {
            ZWrite On
            Cull Back

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_instancing

            #include "UnityCG.cginc"
            #include "../VivifyTemplate/Utilities/Shader Functions/Noise.cginc"

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                float3 worldPos : TEXCOORD0;
                float3 normal : TEXCOORD1;
                UNITY_VERTEX_OUTPUT_STEREO
            };

            float4 _Color;
            float _Reflectivity;
            float _FresnelBase;
            float _FresnelPower;
            float _WaveScale;
            float _WaveSpeed;
            float _WaveStrength;
            float _WaveFade;
            float4 _QuestHorizon;
            float4 _QuestSky;
            float4 _QuestGlintColor;
            float4 _QuestGlintDir;
            float _QuestGlintPower;
            float _QuestGlow;

            v2f vert (appdata v)
            {
                v2f o;
                UNITY_SETUP_INSTANCE_ID(v);
                UNITY_INITIALIZE_OUTPUT(v2f, o);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);

                o.pos = UnityObjectToClipPos(v.vertex);
                o.worldPos = mul(unity_ObjectToWorld, v.vertex).xyz;
                o.normal = UnityObjectToWorldNormal(v.normal);
                return o;
            }

            float WaveHeight(float2 p)
            {
                float time = _Time.y * _WaveSpeed;
                float h = simplex(float3(p * _WaveScale, time));
                h += 0.5 * simplex(float3(p * _WaveScale * 2.3 + 17.1, time * 1.4));
                return h;
            }

            float3 RippleNormal(float3 worldPos, float3 n, float strength)
            {
                float2 p = worldPos.xz;
                float eps = 0.05;
                float h = WaveHeight(p);
                float dx = (WaveHeight(p + float2(eps, 0)) - h) / eps;
                float dz = (WaveHeight(p + float2(0, eps)) - h) / eps;

                float3 t = normalize(cross(n, float3(0, 0, 1)));
                float3 b = cross(t, n);
                return normalize(n - (t * dx + b * dz) * strength);
            }

            fixed4 frag (v2f i) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);

                float3 surfaceNormal = normalize(i.normal);
                float footprint = length(fwidth(i.worldPos)) * _WaveScale;
                float waveFade = saturate(1 - footprint * _WaveFade);
                float3 n = RippleNormal(i.worldPos, surfaceNormal, _WaveStrength * waveFade * waveFade);
                float3 viewDir = normalize(i.worldPos - _WorldSpaceCameraPos);
                float3 r = reflect(viewDir, n);

                float3 env = lerp(_QuestHorizon.rgb, _QuestSky.rgb, sqrt(saturate(r.y)));
                float glint = pow(saturate(dot(r, normalize(_QuestGlintDir.xyz))), _QuestGlintPower);

                float NdotV = saturate(dot(surfaceNormal, -viewDir));
                float fresnel = _FresnelBase + (1 - _FresnelBase) * pow(1 - NdotV, _FresnelPower);
                float amount = _Reflectivity * fresnel;

                float3 col = lerp(_Color.rgb, env, amount) + _QuestGlintColor.rgb * glint * amount;
                return fixed4(col, saturate(glint * amount) * _QuestGlow);
            }
            ENDCG
        }
    }
}
