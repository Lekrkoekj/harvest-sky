Shader "Vivify/Rock"
{
    Properties
    {
        _Color ("Color Day", Color) = (1, 1, 1, 1)
        _ColorNight ("Color Night", Color) = (1, 1, 1, 1)
        _DayNightCycle ("Day/Night Cycle", Range(0, 1)) = 1
        _Tex ("Texture", 2D) = "white" {}
        [Normal] _NormalMap ("Normal Map", 2D) = "bump" {}
        _NormalStrength ("Normal Strength", Range(0, 2)) = 1
        _MaskMap ("Mask Map (G = AO)", 2D) = "white" {}
        _AOStrength ("AO Strength", Range(0, 1)) = 1
        _Glow ("Glow", Range(0, 1)) = 0
        _Ambient ("Ambient Lighting", Range(0, 1)) = 0.02

        [Header(Water Line)]
        _WaterHeight ("Water Height", Float) = 0
        _WetHeight ("Wet Band Height", Float) = 0.4
        _WetDarken ("Wet Darkening", Range(0, 1)) = 0.5

        [Header(Laser Light)]
        _LaserLight ("Laser Light Strength", Range(0, 20)) = 0
        _LaserLightRange ("Laser Light Range", Range(1, 100)) = 65
        _LaserLightBoost ("Distant Wall Boost", Range(1, 30)) = 12
        _LaserLightCeiling ("Laser Ceiling Light", Range(0, 1)) = 0.2
        _LaserLightWrap ("Laser Light Softness", Range(0, 1)) = 0.2
        _LaserSpeedL ("Left Laser Speed", Float) = 8
        _LaserSpeedR ("Right Laser Speed", Float) = 8
        [HDR] _LaserL1Color ("Laser L1 Color", Color) = (0, 0.498, 1, 1)
        [HDR] _LaserL2Color ("Laser L2 Color", Color) = (0.13, 1, 0, 1)
        [HDR] _LaserL3Color ("Laser L3 Color", Color) = (1, 0, 0, 1)
        [HDR] _LaserR1Color ("Laser R1 Color", Color) = (0.398, 0, 1, 1)
        [HDR] _LaserR2Color ("Laser R2 Color", Color) = (0.027, 0.226, 0.148, 1)
        [HDR] _LaserR3Color ("Laser R3 Color", Color) = (1, 1, 1, 1)

        [Header(Glistening Strip Light)]
        _StripLight ("Strip Light (Relative To Lasers)", Range(0, 10)) = 2
        _StripLightRange ("Strip Light Range", Range(1, 200)) = 130
        _StripLightBoost ("Strip Distant Rock Boost", Range(1, 100)) = 40
        _StripLightCeiling ("Strip Ceiling Light", Range(0, 1)) = 1
        [HDR] _Strip1Color ("Strip 1 Color", Color) = (1, 1, 1, 1)
        [HDR] _Strip2Color ("Strip 2 Color", Color) = (1, 1, 1, 1)
        _Strip1Mask ("Strip 1 Mask (X = Center, Y = Size)", Vector) = (-0.15, 0.2, 0, 0)
        _Strip2Mask ("Strip 2 Mask (X = Center, Y = Size)", Vector) = (-0.15, 0.2, 0, 0)

        [Header(Moonlight And Haze)]
        _MoonLight ("Moonlight Strength", Range(0, 30)) = 0
        _MoonColor ("Moonlight Color", Color) = (0.6, 0.78, 1, 1)
        _MoonDirection ("Direction Towards Moon", Vector) = (0.75, 0.5, 0.25, 0)
        _Haze ("Haze Strength", Range(0, 1)) = 0
        _HazeColor ("Haze Color", Color) = (0.07, 0.13, 0.17, 1)
        _HazeStart ("Haze Start Distance", Float) = 385
        _HazeEnd ("Haze End Distance", Float) = 465
    }
    SubShader
    {
        Tags { "RenderType"="Opaque" "Queue"="Geometry" }

        Pass
        {
            Name "FORWARD"
            Tags { "LightMode" = "ForwardBase" }
            Cull Back

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fwdbase
            #pragma multi_compile_fog
            #pragma multi_compile_instancing

            #include "UnityCG.cginc"
            #include "AutoLight.cginc"
            #include "Lighting.cginc"
            #include "Moonlight.cginc"

            struct appdata
            {
                float4 vertex : POSITION;
                float2 uv : TEXCOORD0;
                float3 normal : NORMAL;
                float4 tangent : TANGENT;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                float2 uv : TEXCOORD0;
                float3 worldPos : TEXCOORD1;
                float3 tSpace0 : TEXCOORD2;
                float3 tSpace1 : TEXCOORD3;
                float3 tSpace2 : TEXCOORD4;
                SHADOW_COORDS(5)
                UNITY_FOG_COORDS(6)
                UNITY_VERTEX_OUTPUT_STEREO
                #if !defined(SHADER_API_MOBILE)
                float waterClip : SV_ClipDistance0;
                #endif
            };

            float4 _Color;
            float4 _ColorNight;
            float _DayNightCycle;
            sampler2D _Tex;
            float4 _Tex_ST;
            sampler2D _NormalMap;
            float _NormalStrength;
            sampler2D _MaskMap;
            float _AOStrength;
            float _Glow;
            float _Ambient;
            float _WaterHeight;
            float _WetHeight;
            float _WetDarken;

            #if !defined(SHADER_API_MOBILE)
            float _LaserLight;
            float _LaserLightRange;
            float _LaserLightBoost;
            float _LaserLightCeiling;
            float _LaserLightWrap;
            float _LaserSpeedL;
            float _LaserSpeedR;
            float4 _LaserL1Color;
            float4 _LaserL2Color;
            float4 _LaserL3Color;
            float4 _LaserR1Color;
            float4 _LaserR2Color;
            float4 _LaserR3Color;
            float _StripLight;
            float _StripLightRange;
            float _StripLightBoost;
            float _StripLightCeiling;
            float4 _Strip1Color;
            float4 _Strip2Color;
            float4 _Strip1Mask;
            float4 _Strip2Mask;

            // World position of the bottom of each laser, and the vector from there to the top.
            // Must match the laser prefabs: L1, L2, L3, R1, R2, R3
            static const float3 LASER_BOTTOM[6] =
            {
                float3(-10.613, 1.976, 13.737), float3(-15.104, 0.945, 29.830), float3(-16.224, 0.906, 47.670),
                float3(16.072, 1.653, 20.850), float3(21.766, 0.798, 38.514), float3(22.051, -0.514, 55.691)
            };
            static const float3 LASER_BEAM[6] =
            {
                float3(-7.224, 44.938, 0), float3(3.512, 41.996, 0), float3(9.346, 49.886, 0),
                float3(6.774, 35.640, 0), float3(-3.164, 38.478, 4.210), float3(-7.208, 42.970, 3.584)
            };
            static const float LASER_OFFSET[6] = { 300, 200, 0, 300, 200, 0 };

            // World positions along each glistening strip, evenly spaced from UV y = 0 to 1.
            // Must match the strips in the Environment prefab
            static const float3 STRIP1[12] =
            {
                float3(-21.89, -0.83, 15.06), float3(-18.16, -0.22, 16.14), float3(-13.72, 1.39, 18.16), float3(-7.79, 3.37, 19.77),
                float3(-4.09, 6.21, 22.91), float3(-2.28, 8.85, 25.82), float3(-0.11, 10.44, 27.92), float3(3.87, 10.16, 28.82),
                float3(8.68, 7.79, 31.18), float3(12.59, 3.13, 33.78), float3(16.04, -0.91, 32.14), float3(19.96, -1.42, 32.03)
            };
            static const float3 STRIP2[12] =
            {
                float3(28.84, -9.54, 4.03), float3(24.1, -7.56, 6.84), float3(18.87, -3.7, 11.06), float3(11.63, 1.43, 15.37),
                float3(8.03, 7.11, 20.66), float3(6.94, 11.89, 24.92), float3(4.86, 14.99, 28.33), float3(-0.53, 15.4, 31.02),
                float3(-7.43, 11.62, 35.85), float3(-13.75, 3.1, 40.64), float3(-20.1, -3.15, 40.05), float3(-25.68, -2.91, 41.47)
            };
            // Part of each strip that is above the water (UV y)
            static const float4 STRIP_VISIBLE = float4(0.12, 0.87, 0.25, 0.85);

            // Light received from a line that goes from a to b (both relative to the surface)
            float3 LineLight(float3 a, float3 b, inout float distanceSq)
            {
                float3 ab = b - a;
                float3 closest = a + ab * saturate(-dot(a, ab) / max(dot(ab, ab), 1e-4));
                distanceSq = min(distanceSq, dot(closest, closest));

                float la = length(a);
                float lb = length(b);
                return (a / la + b / lb) * length(ab) / max(la * lb + dot(a, b), 1e-3);
            }

            float LineDiffuse(float3 e, float distanceSq, float3 n, float range, float boost)
            {
                float fade = saturate(1 - distanceSq / (range * range));
                float strength = length(e);
                float diffuse = max(dot(n, e) + strength * _LaserLightWrap, 0) / (1 + _LaserLightWrap);

                // Evens out the light on rocks close to the beam and walls far from it
                return diffuse * boost / (1 + strength * boost) * fade * fade;
            }

            float3 StripPoint(bool second, float v)
            {
                float x = saturate(v) * 11;
                int i = min((int)x, 10);
                float3 a = second ? STRIP2[i] : STRIP1[i];
                float3 b = second ? STRIP2[i + 1] : STRIP1[i + 1];
                return lerp(a, b, x - i);
            }

            float3 StripLighting(float3 worldPos, float3 n)
            {
                float3 light = 0;

                [loop]
                for (int s = 0; s < 2; s++)
                {
                    bool second = s == 1;
                    float4 color = second ? _Strip2Color : _Strip1Color;
                    float2 mask = second ? _Strip2Mask.xy : _Strip1Mask.xy;
                    float2 visible = second ? STRIP_VISIBLE.zw : STRIP_VISIBLE.xy;

                    // Lit part of the strip. The soft edge of the mask makes it a bit shorter than the mask itself
                    float from = max(mask.x - mask.y * 0.75, visible.x);
                    float to = min(mask.x + mask.y * 0.75, visible.y);
                    float3 rgb = color.rgb * color.a;

                    [branch]
                    if (to > from && max(max(rgb.r, rgb.g), rgb.b) > 0.001)
                    {
                        float3 a = StripPoint(second, from) - worldPos;
                        float3 b = StripPoint(second, (from + to) * 0.5) - worldPos;
                        float3 c = StripPoint(second, to) - worldPos;

                        float distanceSq = 1e6;
                        float3 e = LineLight(a, b, distanceSq);
                        e += LineLight(b, c, distanceSq);

                        // Keeps the whole strip from being much brighter than a short moving part of it
                        e *= 15 / (15 + length(b - a) + length(c - b));
                        light += rgb * LineDiffuse(e, distanceSq, n, _StripLightRange, _StripLightBoost);
                    }
                }
                return light * _StripLight;
            }

            float3 LaserLighting(float3 worldPos, float3 n)
            {
                float4 colors[6] = { _LaserL1Color, _LaserL2Color, _LaserL3Color, _LaserR1Color, _LaserR2Color, _LaserR3Color };
                float3 light = 0;

                [loop]
                for (int l = 0; l < 6; l++)
                {
                    float3 color = colors[l].rgb * colors[l].a;
                    [branch]
                    if (max(max(color.r, color.g), color.b) > 0.001)
                    {
                        // Same rotation as Laser.shader
                        float s, c;
                        sincos(radians(LASER_OFFSET[l] + _Time.y * (l < 3 ? _LaserSpeedL : _LaserSpeedR) * 20), s, c);
                        float3 beam = LASER_BEAM[l];
                        beam = float3(beam.x * c + beam.z * s, beam.y, beam.z * c - beam.x * s);

                        float3 toBottom = LASER_BOTTOM[l] - worldPos;

                        float distanceSq = 1e6;
                        float3 e = LineLight(toBottom, toBottom + beam, distanceSq);
                        light += color * LineDiffuse(e, distanceSq, n, _LaserLightRange, _LaserLightBoost);
                    }
                }

                float ceiling = smoothstep(10, 35, worldPos.y);
                light *= lerp(1, _LaserLightCeiling, ceiling);
                light += StripLighting(worldPos, n) * lerp(1, _StripLightCeiling, ceiling);
                return light * _LaserLight;
            }
            #endif

            // Hides everything below the water for the mirrored water probe, which looks up from under it
            float WaterClip(float3 worldPos)
            {
                const float waterLevel = -0.4;
                return _WorldSpaceCameraPos.y < waterLevel ? worldPos.y - waterLevel : 1;
            }

            v2f vert (appdata v)
            {
                v2f o;
                UNITY_SETUP_INSTANCE_ID(v);
                UNITY_INITIALIZE_OUTPUT(v2f, o);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);

                o.pos = UnityObjectToClipPos(v.vertex);
                o.uv = TRANSFORM_TEX(v.uv, _Tex);
                o.worldPos = mul(unity_ObjectToWorld, v.vertex).xyz;
                #if !defined(SHADER_API_MOBILE)
                o.waterClip = WaterClip(o.worldPos);
                #endif

                float3 n = UnityObjectToWorldNormal(v.normal);
                float3 t = UnityObjectToWorldDir(v.tangent.xyz);
                float3 b = cross(n, t) * v.tangent.w * unity_WorldTransformParams.w;
                o.tSpace0 = float3(t.x, b.x, n.x);
                o.tSpace1 = float3(t.y, b.y, n.y);
                o.tSpace2 = float3(t.z, b.z, n.z);

                TRANSFER_SHADOW(o);
                UNITY_TRANSFER_FOG(o, o.pos);
                return o;
            }

            fixed4 frag (v2f i) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);

                float3 tn = UnpackNormal(tex2D(_NormalMap, i.uv));
                tn.xy *= _NormalStrength;
                float3 n = normalize(float3(dot(i.tSpace0, tn), dot(i.tSpace1, tn), dot(i.tSpace2, tn)));

                float ao = lerp(1, tex2D(_MaskMap, i.uv).g, _AOStrength);
                float wet = 1 - saturate((i.worldPos.y - _WaterHeight) / max(_WetHeight, 1e-4));

                fixed4 baseColor = lerp(_ColorNight, _Color, _DayNightCycle);
                float3 albedo = baseColor.rgb * tex2D(_Tex, i.uv).rgb * (1 - wet * _WetDarken);

                UNITY_LIGHT_ATTENUATION(atten, i, i.worldPos);
                float3 sun = _LightColor0.rgb * saturate(dot(n, _WorldSpaceLightPos0.xyz)) * atten;
                float3 ambient = (ShadeSH9(float4(n, 1)) + _Ambient) * ao;

                float3 light = ambient + sun;
                #if !defined(SHADER_API_MOBILE)
                if (_LaserLight > 0) light += LaserLighting(i.worldPos, n) * ao;
                #endif

                light += Moonlight(i.worldPos, n) * ao;

                fixed4 col = fixed4(ApplyHaze(albedo * light, i.worldPos), _Glow);
                UNITY_APPLY_FOG(i.fogCoord, col);
                return col;
            }
            ENDCG
        }

        Pass
        {
            Name "ShadowCaster"
            Tags { "LightMode" = "ShadowCaster" }
            ZWrite On ZTest LEqual
            Cull Off

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_shadowcaster
            #pragma multi_compile_instancing
            #include "UnityCG.cginc"

            struct v2f
            {
                V2F_SHADOW_CASTER;
                UNITY_VERTEX_OUTPUT_STEREO
            };

            v2f vert (appdata_base v)
            {
                v2f o;
                UNITY_SETUP_INSTANCE_ID(v);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);
                TRANSFER_SHADOW_CASTER_NORMALOFFSET(o);
                return o;
            }

            float4 frag (v2f i) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);
                SHADOW_CASTER_FRAGMENT(i);
            }
            ENDCG
        }
    }
}
