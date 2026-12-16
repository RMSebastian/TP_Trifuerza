// Capa de nubes transparente para shell texturing.
// Se apilan varias láminas iguales a distintas alturas. Cada píxel calcula a qué altura relativa está
// (t: 0 en la lámina de abajo, 1 en la de arriba) y deja ver nube solo donde el ruido supera un umbral
// que sube con t. Abajo hay mucha nube; arriba solo los picos del ruido. Vistas juntas, las láminas
// forman bultos con volumen en Y.
Shader "Trifuerza/NubesCapa"
{
    Properties
    {
        [Header(Color)]
        _ColorBajo ("Color abajo (sombra)", Color) = (0.30, 0.28, 0.28, 1)
        _ColorAlto ("Color arriba (luz)", Color) = (0.85, 0.80, 0.76, 1)
        _Opacidad ("Opacidad por lámina", Range(0, 1)) = 0.55

        [Header(Forma)]
        _Frecuencia ("Frecuencia del ruido (1 / tamaño)", Float) = 0.18
        _Velocidad ("Velocidad (unidades por segundo, XZ)", Vector) = (0.4, 0.2, 0, 0)
        _Densidad ("Cobertura en la base", Range(0, 1)) = 0.5
        _Suavidad ("Suavidad del borde", Range(0.01, 0.5)) = 0.12
        _Base ("Altura de la lámina más baja", Float) = 0.02
        _Altura ("Altura total de las capas", Float) = 1.6
        _Forma ("Forma en altura (mayor = más nube arriba)", Range(0.3, 4)) = 2

        [Header(Vista cenital)]
        _VistaInicio ("Empieza a desvanecer (|vista.y|)", Range(0, 1)) = 0.7
        _VistaFin ("Invisible desde (|vista.y|)", Range(0, 1)) = 0.9

        [Header(Agujeros)]
        _Hueco1 ("Hueco 1 (XZ)", Vector) = (0, 2.5, 0, 0)
        _Hueco2 ("Hueco 2 (XZ)", Vector) = (-2.165, -1.25, 0, 0)
        _Hueco3 ("Hueco 3 (XZ)", Vector) = (2.42, -1.55, 0, 0)
        _RadioHueco ("Radio", Float) = 1.5
        _BordeHueco ("Borde con ruido", Float) = 1.5
    }

    SubShader
    {
        // Transparent-50: se dibuja antes que los pilares (Transparent), así la luz aditiva queda encima.
        Tags { "Queue" = "Transparent-50" "RenderType" = "Transparent" "RenderPipeline" = "UniversalPipeline" }
        Blend SrcAlpha OneMinusSrcAlpha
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
                float4 _ColorBajo, _ColorAlto;
                float _Opacidad, _Frecuencia;
                float4 _Velocidad;
                float _Densidad, _Suavidad, _Base, _Altura, _Forma;
                float4 _Hueco1, _Hueco2, _Hueco3;
                float _RadioHueco, _BordeHueco;
                float _VistaInicio, _VistaFin;
            CBUFFER_END

            struct Attributes { float4 positionOS : POSITION; };
            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionWS : TEXCOORD0;
                float fogFactor : TEXCOORD1;
            };

            Varyings vert (Attributes v)
            {
                Varyings o;
                o.positionWS = TransformObjectToWorld(v.positionOS.xyz);
                o.positionCS = TransformWorldToHClip(o.positionWS);
                o.fogFactor = ComputeFogFactor(o.positionCS.z);   // misma niebla que el resto de la escena
                return o;
            }

            // Mismo value noise y fBm que S_Cielo.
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

            float fbm (float2 p)
            {
                float suma = 0.0, amplitud = 0.5;
                for (int o = 0; o < 5; o++) { suma += valueNoise(p) * amplitud; p *= 2.0; amplitud *= 0.5; }
                return suma;
            }

            half4 frag (Varyings i) : SV_Target
            {
                // Altura relativa de esta lámina dentro del conjunto.
                float t = saturate((i.positionWS.y - _Base) / _Altura);

                // Ruido en world space (XZ): todas las láminas leen el mismo patrón, alineado en vertical.
                float2 p = (i.positionWS.xz + _Time.y * _Velocidad.xy) * _Frecuencia;
                float n = fbm(p);

                // Umbral que sube con la altura: en la base pasa el 'Densidad' del ruido; arriba, casi nada.
                // pow(t, _Forma): con _Forma > 1 el umbral sube despacio al principio y rápido al final,
                // así hay nube en casi toda la altura y solo se afina cerca de la cima.
                // El fBm casi nunca pasa de 0.8, por eso el techo es 0.8 y no 1.
                float umbral = lerp(1.0 - _Densidad, 0.8, pow(t, _Forma));
                float alfa = smoothstep(umbral, umbral + _Suavidad, n);

                // Agujeros: igual que SG_Nubes, distancia al centro más cercano con borde irregular por ruido.
                float2 xz = i.positionWS.xz;
                float d = min(min(distance(xz, _Hueco1.xy), distance(xz, _Hueco2.xy)), distance(xz, _Hueco3.xy));
                d += (n - 0.5) * _BordeHueco;
                alfa *= smoothstep(_RadioHueco, _RadioHueco + 0.6, d);

                // Color: más oscuro abajo y adentro, más claro arriba (luz que viene del cielo).
                float luz = saturate(t + (n - umbral) * 2.0);
                float3 color = lerp(_ColorBajo.rgb, _ColorAlto.rgb, luz);
                color = MixFog(color, i.fogFactor);
                // A lo lejos las láminas se ven casi de canto y forman una franja dentada en el horizonte.
                // Con niebla lineal, fogFactor va de 1 (cerca) a 0 (al final de la niebla): las capas se desvanecen
                // a la par de la niebla y en el horizonte solo queda el plano de nubes base.
                alfa *= saturate(i.fogFactor);

                // Desde arriba las láminas se proyectan a escalas distintas (perspectiva) y el mismo ruido
                // se ve repetido como un zoom blur. |V.y| mide cuán vertical es la mirada: 0 rasante, 1 cenital.
                // Entre _VistaInicio y _VistaFin las capas se desvanecen y queda solo el plano de nubes base.
                float3 V = GetWorldSpaceNormalizeViewDir(i.positionWS);
                alfa *= 1.0 - smoothstep(_VistaInicio, _VistaFin, abs(V.y));

                return half4(color, alfa * _Opacidad);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
