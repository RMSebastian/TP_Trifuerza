// Rayos de luz radiales sobre un quad que siempre mira a la cámara (billboard).
Shader "Trifuerza/RayosLuz"
{
    Properties
    {
        [HDR] _Color ("Color", Color) = (2.5, 2.1, 1.6, 1)
        _Intensidad ("Intensidad", Range(0, 10)) = 0
        _Alcance ("Alcance de los rayos (0 a 1)", Range(0, 1)) = 1
        _CantidadRayos ("Cantidad de rayos", Float) = 3
        _Nitidez ("Nitidez de los rayos", Range(1, 8)) = 3
        _Giro ("Giro (radianes por segundo)", Float) = 0.15
        _Nucleo ("Tamaño del núcleo", Range(0, 0.5)) = 0.12
    }

    SubShader
    {
        Tags { "Queue" = "Transparent" "RenderType" = "Transparent" "RenderPipeline" = "UniversalPipeline" "DisableBatching" = "True" }
        Blend One One
        ZWrite Off
        Cull Off

        Pass
        {
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float4 _Color;
                float _Intensidad, _Alcance, _CantidadRayos, _Nitidez, _Giro, _Nucleo;
            CBUFFER_END

            struct Attributes { float4 positionOS : POSITION; };
            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 uv : TEXCOORD0;   // -1 a 1, centro en 0
            };

            // El centro del objeto se pasa a view space y el quad se arma ahí, paralelo a la pantalla.
            Varyings vert (Attributes v)
            {
                Varyings o;
                float3 centroVS = TransformWorldToView(TransformObjectToWorld(float3(0, 0, 0)));
                float escala = length(float3(UNITY_MATRIX_M[0].x, UNITY_MATRIX_M[1].x, UNITY_MATRIX_M[2].x));
                float3 posicionVS = centroVS + float3(v.positionOS.xy * escala, 0);
                o.positionCS = TransformWViewToHClip(posicionVS);
                o.uv = v.positionOS.xy * 2.0;
                return o;
            }

            float hash21 (float2 p)
            {
                p = frac(p * float2(123.34, 456.21));
                p += dot(p, p + 45.32);
                return frac(p.x * p.y);
            }

            float valueNoise (float2 p)
            {
                float2 i = floor(p);
                float2 f = frac(p);
                float2 u = f * f * (3.0 - 2.0 * f);
                return lerp(lerp(hash21(i), hash21(i + float2(1, 0)), u.x),
                            lerp(hash21(i + float2(0, 1)), hash21(i + float2(1, 1)), u.x), u.y);
            }

            float2 Rotar (float2 p, float angulo)
            {
                float s = sin(angulo), c = cos(angulo);
                return float2(c * p.x - s * p.y, s * p.x + c * p.y);
            }

            // Ruido sobre la dirección (un círculo): varía solo con el ángulo, así cada valor es un rayo.
            float Rayos (float2 p)
            {
                float2 direccion = normalize(p + 1e-5) * _CantidadRayos;
                float n = valueNoise(direccion) * 0.6 + valueNoise(direccion * 2.1 + 7.0) * 0.4;
                return pow(n, _Nitidez) * 3.0;
            }

            float LargoDeLosRayos (float r)
            {
                return pow(saturate(1.0 - r / max(_Alcance, 1e-3)), 1.5);
            }

            float Nucleo (float r)
            {
                return exp(-r * r / max(_Nucleo * _Nucleo, 1e-4));
            }

            half4 frag (Varyings i) : SV_Target
            {
                float2 p = Rotar(i.uv, _Time.y * _Giro);
                float r = length(p);
                float brillo = Rayos(p) * LargoDeLosRayos(r) + Nucleo(r);
                return half4(_Color.rgb * brillo * _Intensidad, 1.0);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
