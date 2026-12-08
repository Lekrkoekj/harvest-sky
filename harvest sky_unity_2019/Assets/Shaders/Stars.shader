Shader "Vivify/Stars"
{
    Properties
    {
        [Header(Stars)]
        [HDR] _StarColor ("Star Color", Color) = (1, 1, 1, 1)
        [HDR] _StarColor2 ("Star Color Variation", Color) = (0.7, 0.8, 1, 1)
        _Brightness ("Brightness", Range(0, 20)) = 3
        _Density ("Density (X, Y)", Vector) = (200, 100, 0, 0)
        _Amount ("Star Amount", Range(0, 1)) = 0.4
        _Size ("Star Size", Range(0.01, 0.5)) = 0.12
        _SizeVariation ("Size Variation", Range(0, 1)) = 0.7
        _BrightnessVariation ("Brightness Variation", Range(0, 1)) = 0.8

        [Header(Twinkle)]
        _Twinkle ("Twinkle Amount", Range(0, 1)) = 0.6
        _TwinkleSpeed ("Twinkle Speed", Range(0, 10)) = 2

        [Header(Glow)]
        _Glow ("Glow", Range(0, 1)) = 0.5
    }
    SubShader
    {
        Tags { "RenderType"="Transparent" "Queue"="Transparent" "IgnoreProjector"="True" }
        Blend One One
        ZWrite Off
        Cull Off

        Pass
        {
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_instancing

            #include "UnityCG.cginc"

            struct appdata
            {
                float4 vertex : POSITION;
                float2 uv : TEXCOORD0;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                float2 uv : TEXCOORD0;
                UNITY_VERTEX_OUTPUT_STEREO
            };

            float4 _StarColor;
            float4 _StarColor2;
            float _Brightness;
            float4 _Density;
            float _Amount;
            float _Size;
            float _SizeVariation;
            float _BrightnessVariation;
            float _Twinkle;
            float _TwinkleSpeed;
            float _Glow;

            float4 Hash42(float2 p)
            {
                float4 p4 = frac(p.xyxy * float4(0.1031, 0.1030, 0.0973, 0.1099));
                p4 += dot(p4, p4.wzxy + 33.33);
                return frac((p4.xxyz + p4.yzzw) * p4.zywx);
            }

            v2f vert (appdata v)
            {
                v2f o;
                UNITY_SETUP_INSTANCE_ID(v);
                UNITY_INITIALIZE_OUTPUT(v2f, o);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);

                o.pos = UnityObjectToClipPos(v.vertex);
                o.uv = v.uv;
                return o;
            }

            fixed4 frag (v2f i) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(i);

                float2 p = i.uv * _Density.xy;
                float2 cell = floor(p);
                float2 f = frac(p) - 0.5;

                float4 h1 = Hash42(cell);
                float4 h2 = Hash42(cell + 17.31);

                float size = _Size * lerp(1, h1.z, _SizeVariation);
                float2 center = (h1.xy * 2 - 1) * (0.5 - size);
                float d = length(f - center);

                float px = max(fwidth(p.x), fwidth(p.y));
                float r = max(size, px);
                float star = saturate(1 - d / r);
                star *= star * (size * size) / (r * r);

                star *= step(h1.w, _Amount);
                star *= lerp(1, h2.x, _BrightnessVariation);

                float twinkle = 0.5 + 0.5 * sin(_Time.y * _TwinkleSpeed * (0.5 + h2.y) + h2.z * 6.28318);
                star *= lerp(1, twinkle, _Twinkle);

                float3 starColor = lerp(_StarColor.rgb, _StarColor2.rgb, h2.w);
                float intensity = star * _Brightness;

                return fixed4(starColor * intensity, saturate(intensity) * _Glow);
            }
            ENDCG
        }
    }
}
