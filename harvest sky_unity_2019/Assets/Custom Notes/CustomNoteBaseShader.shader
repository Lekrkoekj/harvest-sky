Shader "Lekrkoekj/CustomObjects/CustomNote"
{
    Properties
    {
        [Toggle(DEBRIS)] _Debris ("Debris", Int) = 0
        _CutoutEdgeWidth ("Cutout Edge Width", Range(0, 0.1)) = 0.02

        _Color ("Note Color", Color) = (1, 1, 1)
        _Cutout ("Cutout", Range(0, 1)) = 1
        _CutPlane ("Cut Plane", Vector) = (0, 0, 1, 0)

        _Intensity ("Intensity", Range(0, 4)) = 1
        _Glow ("Glow", Range(0, 1)) = 0

        [Header(Spectrum)]
        _SpectrumScale ("Spectrum Scale", Range(0, 6)) = 2
        _SpectrumOffset ("Spectrum Offset", Range(0, 1)) = 0
        _Perturb ("Perturb Strength", Range(0, 0.3)) = 0.05
        _PerturbFreq ("Perturb Frequency", Float) = 10
        _ColorMix ("Note Color Tint", Range(0, 1)) = 0.8
        _SolidColor ("Solid Note Color", Range(0, 1)) = 0.5

        [Header(Lighting)]
        _LightDir ("Light Direction", Vector) = (0.5, 1, -0.5, 0)
        _RingSpecular ("Ring Specular", Range(0, 1)) = 0.1
        _RingCount ("Ring Count", Range(1, 60)) = 20
        _SoftSpecular ("Soft Specular", Range(0, 1)) = 0.1
        _DomeShadow ("Dome Shadow", Range(0, 1)) = 1

        [Header(Arrow Face)]
        _FrontAxis ("Arrow Face Direction (Local)", Vector) = (0, 0, -1, 0)
        _FrontSpecular ("Highlights On Arrow Face", Range(0, 1)) = 0
        _FrontMaskEdge ("Arrow Face Mask Edge", Range(0, 0.99)) = 0.7
    }

    CGINCLUDE
    #include "UnityCG.cginc"
    #include "Assets/VivifyTemplate/Utilities/Shader Functions/Noise.cginc"

    UNITY_INSTANCING_BUFFER_START(Props)
    UNITY_DEFINE_INSTANCED_PROP(float3, _Color)
    UNITY_DEFINE_INSTANCED_PROP(float, _Cutout)
    UNITY_DEFINE_INSTANCED_PROP(float4, _CutPlane)
    UNITY_INSTANCING_BUFFER_END(Props)

    float NoteVisibility(float3 localPos)
    {
        float cutout = UNITY_ACCESS_INSTANCED_PROP(Props, _Cutout);

        #if DEBRIS
            float4 cutPlane = UNITY_ACCESS_INSTANCED_PROP(Props, _CutPlane);
            float3 samplePoint = localPos + cutPlane.xyz * cutPlane.w;
            float planeDistance = dot(samplePoint, cutPlane.xyz) / length(cutPlane.xyz);
            return planeDistance - cutout * 0.25;
        #else
            return simplex(localPos * 2) - cutout;
        #endif
    }
    ENDCG

    SubShader
    {
        Tags { "RenderType"="Opaque" }
        Cull Off

        Pass
        {
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_instancing
            #pragma shader_feature DEBRIS

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                float3 localPos : TEXCOORD0;
                float3 worldPos : TEXCOORD1;
                float3 normal : TEXCOORD2;
                float3 localNormal : TEXCOORD3;
                UNITY_VERTEX_INPUT_INSTANCE_ID
                UNITY_VERTEX_OUTPUT_STEREO
            };

            float _CutoutEdgeWidth;
            float4 _FrontAxis;
            float _FrontSpecular;
            float _FrontMaskEdge;
            float _Intensity;
            float _Glow;
            float _SpectrumScale;
            float _SpectrumOffset;
            float _Perturb;
            float _PerturbFreq;
            float _ColorMix;
            float _SolidColor;
            float4 _LightDir;
            float _RingSpecular;
            float _RingCount;
            float _SoftSpecular;
            float _DomeShadow;

            float3 Spectrum(float t)
            {
                return 0.5 + 0.5 * cos(6.28318 * (t + float3(0, 0.33, 0.67)));
            }

            v2f vert (appdata v)
            {
                v2f o;
                UNITY_INITIALIZE_OUTPUT(v2f, o);
                UNITY_SETUP_INSTANCE_ID(v);
                UNITY_TRANSFER_INSTANCE_ID(v, o);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);

                o.pos = UnityObjectToClipPos(v.vertex);
                o.localPos = v.vertex.xyz;
                o.worldPos = mul(unity_ObjectToWorld, v.vertex).xyz;
                o.normal = UnityObjectToWorldNormal(v.normal);
                o.localNormal = v.normal;
                return o;
            }

            fixed4 frag (v2f i, fixed facing : VFACE) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(i);
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);

                float c = NoteVisibility(i.localPos);
                clip(c);
                if (c < _CutoutEdgeWidth) return 1;

                float3 noteColor = UNITY_ACCESS_INSTANCED_PROP(Props, _Color);

                float3 n = normalize(i.normal) * (facing > 0 ? 1 : -1);
                float3 rd = normalize(i.worldPos - _WorldSpaceCameraPos);
                float3 ref = reflect(rd, n);
                float3 lig = normalize(_LightDir.xyz);

                float3 perturb = sin(i.localPos * _PerturbFreq);
                float3 col = Spectrum(dot(n + perturb * _Perturb, -rd) * _SpectrumScale + _SpectrumOffset);
                col = lerp(col, noteColor * (0.6 + 0.8 * Luminance(col)), _ColorMix);

                float s = saturate(dot(ref, lig));
                float specular = pow(sin(s * _RingCount - 3) * 0.5 + 0.6, 32) * s * _RingSpecular;
                specular += pow(s + 0.3, 8) * _SoftSpecular;

                float3 ln = normalize(i.localNormal) * (facing > 0 ? 1 : -1);
                float front = smoothstep(_FrontMaskEdge, 1, dot(ln, normalize(_FrontAxis.xyz)));
                specular *= lerp(1, _FrontSpecular, front);

                float shadow = pow(saturate(n.y * 0.5 + 1.2), 3);
                shadow = lerp(1, shadow, _DomeShadow);

                float3 crystal = col * shadow * _Intensity;
                float3 solid = noteColor * _Intensity;
                return fixed4(lerp(crystal, solid, _SolidColor) + specular * _Intensity, _Glow);
            }
            ENDCG
        }

        Pass
        {
            Name "ShadowCaster"
            Tags { "LightMode" = "ShadowCaster" }

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_shadowcaster
            #pragma multi_compile_instancing
            #pragma shader_feature DEBRIS

            struct v2f
            {
                V2F_SHADOW_CASTER;
                float3 localPos : TEXCOORD1;
                UNITY_VERTEX_INPUT_INSTANCE_ID
                UNITY_VERTEX_OUTPUT_STEREO
            };

            v2f vert (appdata_base v)
            {
                v2f o;
                UNITY_INITIALIZE_OUTPUT(v2f, o);
                UNITY_SETUP_INSTANCE_ID(v);
                UNITY_TRANSFER_INSTANCE_ID(v, o);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);
                o.localPos = v.vertex.xyz;
                TRANSFER_SHADOW_CASTER_NORMALOFFSET(o);
                return o;
            }

            float4 frag (v2f i) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(i);
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);
                clip(NoteVisibility(i.localPos));
                SHADOW_CASTER_FRAGMENT(i);
            }
            ENDCG
        }
    }
}
