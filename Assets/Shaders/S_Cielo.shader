// Skybox del cielo sobre las nubes.
// Se dibuja sobre una esfera infinita alrededor de la cámara: cada píxel recibe la dirección
// en la que mira (dir) y el color sale solo de esa dirección.
// Capas, de atrás hacia adelante: degradé vertical, nubes altas, estrellas, halo de luz y bancos del horizonte.
Shader "Trifuerza/Cielo"
{
    Properties
    {
        [Header(Degrade)]
        [HDR] _ColorCenit ("Color cenit (arriba)", Color) = (0.01, 0.015, 0.07, 1)
        [HDR] _ColorHorizonte ("Color horizonte", Color) = (0.95, 0.62, 0.42, 1)
        [HDR] _ColorBajo ("Color bajo el horizonte", Color) = (0.45, 0.40, 0.42, 1)
        _Curva ("Curva del degradé", Range(0.1, 4)) = 0.3

        [Header(Nubes altas)]
        [HDR] _ColorNubes ("Color", Color) = (1.0, 0.75, 0.6, 1)
        _NubesCantidad ("Cantidad", Range(0, 1)) = 0.2
        _NubesOpacidad ("Opacidad", Range(0, 1)) = 0.5
        _NubesEscala ("Escala", Float) = 2.5
        _NubesVelocidad ("Velocidad", Float) = 0.01

        [Header(Estrellas)]
        _EstrellasDensidad ("Densidad", Range(0, 1)) = 0.6
        _EstrellasCeldas ("Cantidad de celdas (menos = estrellas más grandes)", Range(40, 400)) = 120
        [HDR] _ColorEstrellas ("Color", Color) = (1.5, 1.4, 1.2, 1)

        [Header(Bancos del horizonte)]
        _BancosColorBajo ("Color abajo", Color) = (0.30, 0.27, 0.30, 1)
        _BancosColorAlto ("Color arriba", Color) = (0.72, 0.66, 0.67, 1)
        [HDR] _BancosColorBorde ("Color del borde (contraluz)", Color) = (1.4, 0.8, 0.5, 1)
        _BancosAltura ("Altura máxima (en dir.y)", Range(0, 0.4)) = 0.12
        _BancosEscala ("Cantidad de bultos alrededor", Float) = 5
        [IntRange] _BancosOctavas ("Octavas de la silueta (más = más detalle)", Range(1, 5)) = 3
        _BancosVelocidad ("Velocidad", Float) = 0.004

        [Header(Halo de luz)]
        _HaloDireccion ("Dirección", Vector) = (0, 1, 0, 0)
        [HDR] _ColorHalo ("Color", Color) = (1.2, 0.9, 0.5, 1)
        _HaloTamano ("Tamaño (mayor = más chico)", Range(1, 256)) = 12
    }

    SubShader
    {
        // Background: se dibuja antes que todo. Sin ZWrite: no tapa nada de la escena.
        Tags { "Queue" = "Background" "RenderType" = "Background" "PreviewType" = "Skybox" "RenderPipeline" = "UniversalPipeline" }
        Cull Off
        ZWrite Off

        Pass
        {
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float4 _ColorCenit, _ColorHorizonte, _ColorBajo;
                float _Curva;
                float4 _ColorNubes;
                float _NubesCantidad, _NubesOpacidad, _NubesEscala, _NubesVelocidad;
                float _EstrellasDensidad, _EstrellasCeldas;
                float4 _ColorEstrellas;
                float4 _HaloDireccion, _ColorHalo;
                float _HaloTamano;
                float4 _BancosColorBajo, _BancosColorAlto, _BancosColorBorde;
                float _BancosAltura, _BancosEscala, _BancosVelocidad, _BancosOctavas;
            CBUFFER_END

            float _CieloGris;   // global, lo escribe CieloGris.cs

            struct Attributes { float4 positionOS : POSITION; };
            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 dir : TEXCOORD0;   // dirección de la vista, en world space
            };

            // En el mesh del skybox, la posición de cada vértice ya es una dirección desde el centro.
            Varyings vert (Attributes v)
            {
                Varyings o;
                o.positionCS = TransformObjectToHClip(v.positionOS.xyz);
                o.dir = v.positionOS.xyz;
                return o;
            }

            // ---------- Ruido ----------
            // hash: convierte una coordenada en un número pseudoaleatorio entre 0 y 1 (siempre el mismo para la misma entrada).
            float hash21 (float2 p)
            {
                p = frac(p * float2(123.34, 456.21));
                p += dot(p, p + 45.32);
                return frac(p.x * p.y);
            }

            float hash31 (float3 p)
            {
                p = frac(p * 0.1031);
                p += dot(p, p.zyx + 31.32);
                return frac((p.x + p.y) * p.z);
            }

            // Value noise: hash en las 4 esquinas de la celda, interpolado con una curva suave.
            float valueNoise (float2 p)
            {
                float2 i = floor(p);
                float2 f = frac(p);
                float2 u = f * f * (3.0 - 2.0 * f);
                float a = hash21(i);
                float b = hash21(i + float2(1, 0));
                float c = hash21(i + float2(0, 1));
                float d = hash21(i + float2(1, 1));
                return lerp(lerp(a, b, u.x), lerp(c, d, u.x), u.y);
            }

            // fBm: 5 octavas de ruido. Cada octava tiene el doble de frecuencia y la mitad de amplitud
            // (lo mismo que SSG_FBM, pero en código).
            float fbm (float2 p)
            {
                float suma = 0.0;
                float amplitud = 0.5;
                for (int o = 0; o < 5; o++)
                {
                    suma += valueNoise(p) * amplitud;
                    p *= 2.0;
                    amplitud *= 0.5;
                }
                return suma;
            }

            // Bancos del horizonte

            // Coordenada alrededor del horizonte. Usar dir.xz normalizado (un círculo) y no un ángulo
            // hace que el ruido dé la vuelta completa sin una costura.
            float2 Anillo (float3 dir)
            {
                return normalize(dir.xz + 1e-5) * _BancosEscala + _Time.y * _BancosVelocidad;
            }

            // fBm con cantidad de octavas elegible. Se divide por la suma de amplitudes para que
            // el resultado quede entre 0 y 1 con cualquier cantidad de octavas.
            float PerfilDeLaSilueta (float2 p)
            {
                float suma = 0.0, amplitud = 0.5, total = 0.0;
                for (int o = 0; o < 5; o++)
                {
                    if (o >= (int)_BancosOctavas) break;
                    suma += valueNoise(p) * amplitud;
                    total += amplitud;
                    p *= 2.0;
                    amplitud *= 0.5;
                }
                return suma / total;
            }

            float TechoDeLosBancos (float2 anillo)
            {
                return _BancosAltura * saturate(PerfilDeLaSilueta(anillo) * 2.2 - 0.6);
            }

            float CuerpoDelBanco (float altura, float techo, float2 anillo)
            {
                float rizos = (fbm(anillo * 3.0 + altura * 12.0) - 0.5) * 0.04;
                return smoothstep(techo, techo - 0.03, altura + rizos);
            }

            // Franja fina bajo el techo: ahí el resplandor de atrás atraviesa la nube.
            float BordeContraluz (float altura, float techo)
            {
                return smoothstep(0.05, 0.0, techo - altura);
            }

            float3 ColorDelBanco (float altura, float techo)
            {
                float3 c = lerp(_BancosColorBajo.rgb, _BancosColorAlto.rgb, saturate(altura / max(techo, 1e-3)));
                return c + _BancosColorBorde.rgb * BordeContraluz(altura, techo) * 0.5;
            }

            float3 Agrisar (float3 color)
            {
                float luminancia = dot(color, float3(0.2126, 0.7152, 0.0722));
                float3 gris = luminancia * float3(0.85, 0.87, 0.92);
                return lerp(color, gris, _CieloGris);
            }

            half4 frag (Varyings i) : SV_Target
            {
                float3 dir = normalize(i.dir);
                float altura = dir.y;   // 1 = cenit, 0 = horizonte, -1 = nadir

                // 1. Degradé: horizonte → cenit hacia arriba; horizonte → bajo hacia abajo.
                float3 color = lerp(_ColorHorizonte.rgb, _ColorCenit.rgb, pow(saturate(altura), _Curva));
                color = lerp(color, _ColorBajo.rgb, saturate(-altura * 4.0));

                // 2. Nubes altas: proyección plana (dir.xz / dir.y) como si estuvieran en un techo.
                //    El + 0.15 evita la división por 0 en el horizonte. Se desvanecen hacia el horizonte.
                if (altura > 0.0)
                {
                    float2 uv = dir.xz / (altura + 0.15) * _NubesEscala;
                    uv += _Time.y * _NubesVelocidad * float2(1.0, 0.4);
                    float n = fbm(uv);
                    float nubes = smoothstep(1.0 - _NubesCantidad, 1.0, n + 0.25);
                    nubes *= saturate(altura * 3.0);
                    color = lerp(color, _ColorNubes.rgb, nubes * _NubesOpacidad);
                }

                // 3. Estrellas: la dirección se divide en celdas 3D; algunas celdas tienen un punto.
                //    Solo arriba (altura > 0.15) y más visibles hacia el cenit, donde el cielo es oscuro.
                float3 celdas = dir * _EstrellasCeldas;
                float3 id = floor(celdas);
                float3 f = frac(celdas) - 0.5;
                float h = hash31(id);
                float hayEstrella = step(1.0 - _EstrellasDensidad * 0.08, h);
                float punto = smoothstep(0.25, 0.0, length(f));
                float titileo = 0.6 + 0.4 * sin(_Time.y * (2.0 + h * 6.0) + h * 40.0);
                float estrellas = hayEstrella * punto * titileo * saturate((altura - 0.15) * 2.0);
                color += _ColorEstrellas.rgb * estrellas;

                // 4. Halo: brillo alrededor de una dirección. pow(dot) concentra el brillo cerca de esa dirección.
                float cosAngulo = saturate(dot(dir, normalize(_HaloDireccion.xyz)));
                color += _ColorHalo.rgb * pow(cosAngulo, _HaloTamano);

                // 5. Bancos del horizonte: delante de todo lo anterior.
                float2 anillo = Anillo(dir);
                float techo = TechoDeLosBancos(anillo);
                color = lerp(color, ColorDelBanco(altura, techo), CuerpoDelBanco(altura, techo, anillo));

                return half4(Agrisar(color), 1.0);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
