// Brillo radial aditivo para los pisos de las diosas.
// Antes eran un plano Lit con emisión: un disco de color plano con borde duro.
// Ahora el color baja suave desde el centro hacia el borde, así se lee como luz que sale del agujero.
// _Intensidad se anima desde el Timeline (material._Intensidad) para encenderlo y apagarlo.
Shader "Trifuerza/PisoBrillo"
{
    Properties
    {
        [HDR] _Color ("Color", Color) = (1, 0.5, 0.3, 1)
        _Intensidad ("Intensidad", Range(0, 10)) = 1
        _Caida ("Caída hacia el borde (mayor = más concentrado)", Range(0.5, 6)) = 2
    }

    SubShader
    {
        Tags { "Queue" = "Transparent" "RenderType" = "Transparent" "RenderPipeline" = "UniversalPipeline" }
        Blend One One      // aditivo: suma luz, nunca oscurece
        ZWrite Off
        Cull Off

        Pass
        {
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fog
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float4 _Color;
                float _Intensidad, _Caida;
            CBUFFER_END

            struct Attributes { float4 positionOS : POSITION; float2 uv : TEXCOORD0; };
            struct Varyings { float4 positionCS : SV_POSITION; float2 uv : TEXCOORD0; float fogFactor : TEXCOORD1; };

            Varyings vert (Attributes v)
            {
                Varyings o;
                o.positionCS = TransformObjectToHClip(v.positionOS.xyz);
                o.uv = v.uv;
                o.fogFactor = ComputeFogFactor(o.positionCS.z);
                return o;
            }

            half4 frag (Varyings i) : SV_Target
            {
                // Distancia al centro de la UV: 0 en el centro, 1 en el borde del plano.
                float d = length(i.uv - 0.5) * 2.0;
                float brillo = pow(saturate(1.0 - d), _Caida);
                float3 color = _Color.rgb * _Intensidad * brillo;
                // En un shader aditivo la niebla tiene que llevar el color hacia negro (no sumar nada lejos).
                color = MixFogColor(color, half3(0, 0, 0), i.fogFactor);
                return half4(color, 1.0);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
