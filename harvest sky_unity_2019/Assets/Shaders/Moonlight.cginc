// Moonlight and distance haze for the mountain, shared by Rock.shader and WindShader.shader
#ifndef MOONLIGHT_INCLUDED
#define MOONLIGHT_INCLUDED

float _MoonLight;
float4 _MoonColor;
float4 _MoonDirection;
float _Haze;
float4 _HazeColor;
float _HazeStart;
float _HazeEnd;
float _MoonDim; // Global, set by the map script. 0 = full moonlight, so it always shows in the editor

float3 Moonlight(float3 worldPos, float3 n)
{
    float3 toMoon = normalize(_MoonDirection.xyz);
    float3 toCamera = normalize(_WorldSpaceCameraPos - worldPos);
    float facing = saturate((dot(n, toMoon) + 0.15) / 1.15);
    float edge = 1 - saturate(dot(n, toCamera));
    return _MoonColor.rgb * _MoonLight * (1 - saturate(_MoonDim)) * facing * (0.5 + edge * edge);
}

float3 ApplyHaze(float3 color, float3 worldPos)
{
    float amount = smoothstep(_HazeStart, _HazeEnd, distance(_WorldSpaceCameraPos, worldPos));
    return lerp(color, _HazeColor.rgb, amount * _Haze);
}

#endif
