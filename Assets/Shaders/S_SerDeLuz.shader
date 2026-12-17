// Figura hecha de luz: emisiva, aditiva, con el contorno más brillante que el centro.
Shader "Trifuerza/SerDeLuz"
{
    Properties
    {
        [HDR] _Color ("Color", Color) = (3, 1, 0.5, 1)
        _Intensidad ("Intensidad", Range(0, 10)) = 2.5
        _FresnelPotencia ("Fresnel: potencia (mayor = borde más fino)", Range(0.5, 8)) = 2.5
        _Nucleo ("Brillo del centro", Range(0, 1)) = 0.25
        _ColorNucleo ("Tinte del centro (hacia blanco)", Range(0, 1)) = 0.5
        _FadePies ("Disolución de los pies (alto, 0 a 1)", Range(0.01, 1)) = 0.35
        _RuidoEscala ("Ruido: escala", Float) = 6
        _RuidoVelocidad ("Ruido: velocidad de subida", Float) = 0.8
        _RuidoFuerza ("Ruido: fuerza", Range(0, 1)) = 0.5
    }

    SubShader
    {
        Tags { "Queue" = "Transparent" "RenderType" = "Transparent" "RenderPipeline" = "UniversalPipeline" }
        Blend One One   // aditivo: suma luz
        ZWrite Off
        Cull Off        // las dos caras: el fresnel usa abs(dot) y funciona igual

        Pass
        {
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float4 _Color;
                float _Intensidad, _FresnelPotencia, _Nucleo, _ColorNucleo, _FadePies;
                float _RuidoEscala, _RuidoVelocidad, _RuidoFuerza;
            CBUFFER_END

            struct Attributes { float4 positionOS : POSITION; float3 normalOS : NORMAL; float2 uv : TEXCOORD0; };
            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionWS : TEXCOORD0;
                float3 normalWS : TEXCOORD1;
                float3 positionOS : TEXCOORD2;
                float alturaRelativa : TEXCOORD3;
            };

            Varyings vert (Attributes v)
            {
                Varyings o;
                o.positionWS = TransformObjectToWorld(v.positionOS.xyz);
                o.positionCS = TransformWorldToHClip(o.positionWS);
                o.normalWS = TransformObjectToWorldNormal(v.normalOS);
                o.positionOS = v.positionOS.xyz;
                o.alturaRelativa = v.uv.y;   // el mesh guarda en uv.y la altura: 0 en los pies, 1 en la cabeza
                return o;
            }

            float hash31 (float3 p)
            {
                p = frac(p * 0.3183099 + 0.1);
                p *= 17.0;
                return frac(p.x * p.y * p.z * (p.x + p.y + p.z));
            }

            float valueNoise3 (float3 p)
            {
                float3 i = floor(p);
                float3 f = frac(p);
                float3 u = f * f * (3.0 - 2.0 * f);
                return lerp(lerp(lerp(hash31(i), hash31(i + float3(1,0,0)), u.x),
                                 lerp(hash31(i + float3(0,1,0)), hash31(i + float3(1,1,0)), u.x), u.y),
                            lerp(lerp(hash31(i + float3(0,0,1)), hash31(i + float3(1,0,1)), u.x),
                                 lerp(hash31(i + float3(0,1,1)), hash31(i + float3(1,1,1)), u.x), u.y), u.z);
            }

            // 0 donde la superficie mira a la cámara, 1 en el contorno.
            float Fresnel (float3 normalWS, float3 positionWS)
            {
                float3 vista = GetWorldSpaceNormalizeViewDir(positionWS);
                return pow(1.0 - saturate(abs(dot(normalize(normalWS), vista))), _FresnelPotencia);
            }

            // Ruido en object space que sube: la luz "fluye" por la figura aunque gire.
            float Titileo (float3 positionOS)
            {
                float3 p = positionOS * _RuidoEscala - float3(0, _Time.y * _RuidoVelocidad, 0);
                return lerp(1.0, valueNoise3(p) * 2.0, _RuidoFuerza);
            }

            float DisolucionPies (float alturaRelativa)
            {
                return smoothstep(0.0, _FadePies, alturaRelativa);
            }

            half4 frag (Varyings i) : SV_Target
            {
                float borde = Fresnel(i.normalWS, i.positionWS);
                float brillo = borde + _Nucleo;
                float3 color = lerp(_Color.rgb, float3(1, 1, 1) * max(_Color.r, max(_Color.g, _Color.b)), _ColorNucleo * (1.0 - borde));
                brillo *= Titileo(i.positionOS) * DisolucionPies(i.alturaRelativa);
                return half4(color * brillo * _Intensidad, 1.0);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
