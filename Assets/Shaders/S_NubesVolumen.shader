// Mar de nubes volumétrico por raymarching.
Shader "Trifuerza/NubesVolumen"
{
    Properties
    {
        [Header(Losa)]
        _Base ("Altura de la base", Float) = -0.3
        _Espesor ("Espesor", Float) = 2.1

        [Header(Forma)]
        _Frecuencia ("Frecuencia del ruido (1 / tamaño)", Float) = 0.22
        _Velocidad ("Deriva (unidades por segundo, XYZ)", Vector) = (0.35, 0.03, 0.15, 0)
        _Cobertura ("Cobertura", Range(0, 1)) = 0.6
        _Densidad ("Densidad", Range(0, 8)) = 2.5
        _BaseDensa ("Niebla densa en la base", Range(0, 2)) = 0.8

        [Header(Color)]
        _ColorBajo ("Color abajo (sombra)", Color) = (0.13, 0.11, 0.13, 1)
        _ColorAlto ("Color arriba (luz)", Color) = (0.78, 0.70, 0.66, 1)

        [Header(Agujeros)]
        _Hueco1 ("Hueco 1 (XZ)", Vector) = (0, 2.5, 0, 0)
        _Hueco2 ("Hueco 2 (XZ)", Vector) = (-2.165, -1.25, 0, 0)
        _Hueco3 ("Hueco 3 (XZ)", Vector) = (2.42, -1.55, 0, 0)
        _RadioHueco ("Radio", Float) = 1.5
        _BordeHueco ("Ancho del borde suave", Float) = 2.5

        [Header(Onda expansiva)]
        _OndaCentro ("Centro (XZ)", Vector) = (0, 0, 0, 0)
        _OndaRadio ("Radio (negativo = apagada)", Float) = -20
        _OndaAncho ("Ancho del frente", Float) = 3
        _OndaEmpuje ("Nube que empuja el frente", Float) = 2.5
        _OndaRaleo ("Cuánto ralea detrás (0 a 1)", Range(0, 1)) = 0.45
        _OndaAlcance ("Radio donde termina de apagarse", Float) = 70
        [HDR] _OndaColor ("Brillo del frente", Color) = (4, 3, 2, 1)

        [Header(Calidad)]
        _Pasos ("Pasos del rayo", Range(8, 96)) = 48
        _DistanciaMax ("Distancia máxima del rayo", Float) = 140
    }

    SubShader
    {
        Tags { "Queue" = "Transparent-100" "RenderType" = "Transparent" "RenderPipeline" = "UniversalPipeline" }
        Blend One OneMinusSrcAlpha   // color premultiplicado
        ZWrite Off
        Cull Front                   // caras de atrás: funciona con la cámara afuera o adentro de la caja
        ZTest Always                 // el corte contra lo opaco lo hace el shader con la depth texture

        Pass
        {
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float _Base, _Espesor, _Frecuencia;
                float4 _Velocidad;
                float _Cobertura, _Densidad, _BaseDensa;
                float4 _ColorBajo, _ColorAlto;
                float4 _Hueco1, _Hueco2, _Hueco3;
                float _RadioHueco, _BordeHueco;
                float _Pasos, _DistanciaMax;
                float4 _OndaCentro, _OndaColor;
                float _OndaRadio, _OndaAncho, _OndaEmpuje, _OndaRaleo, _OndaAlcance;
            CBUFFER_END

            float _CieloGris;   // global, lo escribe CieloGris.cs (el mismo que usa S_Cielo)

            struct Attributes { float4 positionOS : POSITION; };
            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionWS : TEXCOORD0;
                float4 screenPos : TEXCOORD1;
            };

            Varyings vert (Attributes v)
            {
                Varyings o;
                o.positionWS = TransformObjectToWorld(v.positionOS.xyz);
                o.positionCS = TransformWorldToHClip(o.positionWS);
                o.screenPos = ComputeScreenPos(o.positionCS);
                return o;
            }

            // Ruido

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
                return lerp(lerp(lerp(hash31(i + float3(0,0,0)), hash31(i + float3(1,0,0)), u.x),
                                 lerp(hash31(i + float3(0,1,0)), hash31(i + float3(1,1,0)), u.x), u.y),
                            lerp(lerp(hash31(i + float3(0,0,1)), hash31(i + float3(1,0,1)), u.x),
                                 lerp(hash31(i + float3(0,1,1)), hash31(i + float3(1,1,1)), u.x), u.y), u.z);
            }

            float fbm3 (float3 p)
            {
                float suma = 0.0, amplitud = 0.5;
                for (int o = 0; o < 4; o++) { suma += valueNoise3(p) * amplitud; p *= 2.03; amplitud *= 0.5; }
                return suma;
            }

            // Rayo

            struct Rayo { float3 origen; float3 dir; };   // punto del rayo = origen + dir · t

            Rayo RayoDesdeCamara (float3 puntoEnPantallaWS)
            {
                Rayo r;
                r.origen = GetCameraPositionWS();
                r.dir = normalize(puntoEnPantallaWS - r.origen);
                return r;
            }

            // Despeja t de: origen.y + dir.y · t = altura
            float DistanciaHastaAltura (Rayo r, float altura)
            {
                float dy = abs(r.dir.y) < 1e-5 ? 1e-5 : r.dir.y;
                return (altura - r.origen.y) / dy;
            }

            void TramoDentroDeLaLosa (Rayo r, out float tEntra, out float tSale)
            {
                float tAbajo = DistanciaHastaAltura(r, _Base);
                float tArriba = DistanciaHastaAltura(r, _Base + _Espesor);
                tEntra = max(min(tAbajo, tArriba), 0.0);
                tSale = max(tAbajo, tArriba);
            }

            // La depth texture mide sobre el eje de la cámara; dividir por el coseno la pasa a distancia sobre el rayo.
            float DistanciaHastaLoOpaco (Rayo r, float4 screenPos)
            {
                float2 uvPantalla = screenPos.xy / screenPos.w;
                float profundidad = LinearEyeDepth(SampleSceneDepth(uvPantalla), _ZBufferParams);
                float3 ejeCamara = -UNITY_MATRIX_V[2].xyz;
                return profundidad / max(dot(r.dir, ejeCamara), 1e-4);
            }

            // Densidad

            float AlturaRelativa (float y)
            {
                return saturate((y - _Base) / _Espesor);
            }

            float RuidoNube (float3 p)
            {
                return fbm3((p + _Time.y * _Velocidad.xyz) * _Frecuencia);
            }

            // El umbral sube con la altura: abajo cuenta casi todo el ruido, arriba solo los picos.
            float FormaDomo (float ruido, float altura)
            {
                float umbral = lerp(1.0 - _Cobertura, 0.75, altura * altura);
                return saturate((ruido - umbral) * 4.0);
            }

            // (0.5 + ruido) nunca baja de 0.5: el piso de niebla no deja huecos.
            float NieblaDeBase (float ruido, float altura)
            {
                return _BaseDensa * saturate(1.0 - altura * 3.0) * (0.5 + ruido);
            }

            float BordesSuavesDeLaLosa (float altura)
            {
                return smoothstep(0.0, 0.08, altura) * smoothstep(1.0, 0.85, altura);
            }

            float MascaraAgujeros (float3 p, float ruido)
            {
                float2 xz = p.xz;
                float dist = min(min(distance(xz, _Hueco1.xy), distance(xz, _Hueco2.xy)), distance(xz, _Hueco3.xy));
                dist += (ruido - 0.5) * 1.2;
                return smoothstep(_RadioHueco, _RadioHueco + _BordeHueco, dist);
            }

            // Onda expansiva

            float DistanciaAlCentroDeLaOnda (float3 p)
            {
                return distance(p.xz, _OndaCentro.xy);
            }

            // Campana de Gauss: 1 justo en el radio, cae a 0 a un ancho de distancia.
            float FrenteDeOnda (float3 p)
            {
                float x = (DistanciaAlCentroDeLaOnda(p) - _OndaRadio) / _OndaAncho;
                return exp(-x * x);
            }

            float DetrasDeLaOnda (float3 p)
            {
                return smoothstep(_OndaRadio - _OndaAncho, _OndaRadio - 3.0 * _OndaAncho, DistanciaAlCentroDeLaOnda(p));
            }

            float OndaSeApaga ()
            {
                return 1.0 - saturate(_OndaRadio / _OndaAlcance);
            }

            float Densidad (float3 p, out float altura)
            {
                altura = AlturaRelativa(p.y);
                float ruido = RuidoNube(p);
                float d = FormaDomo(ruido, altura) + NieblaDeBase(ruido, altura);
                d *= BordesSuavesDeLaLosa(altura);
                d *= MascaraAgujeros(p, ruido);
                d *= 1.0 - DetrasDeLaOnda(p) * _OndaRaleo;
                d += FrenteDeOnda(p) * _OndaEmpuje * ruido * BordesSuavesDeLaLosa(altura);
                return d * _Densidad;
            }

            // Luz

            float3 ColorNube (float altura)
            {
                return lerp(_ColorBajo.rgb, _ColorAlto.rgb, saturate(altura * 1.3));
            }

            // Beer-Lambert
            float OpacidadDelTramo (float densidad, float largo)
            {
                return 1.0 - exp(-densidad * largo);
            }

            // Corre el primer paso distinto en cada píxel para que no se vean bandas.
            float JitterPorPixel (float2 pixel)
            {
                return frac(52.9829189 * frac(dot(pixel, float2(0.06711056, 0.00583715))));
            }

            float3 AplicarNieblaDeEscena (float3 color, float opacidad, float distancia)
            {
                float cercania = saturate(distancia * unity_FogParams.z + unity_FogParams.w);
                return lerp(unity_FogColor.rgb * opacidad, color, cercania);
            }

            // Misma fórmula que S_Cielo, para que cielo y nubes se agrisen igual.
            float3 Agrisar (float3 color)
            {
                float luminancia = dot(color, float3(0.2126, 0.7152, 0.0722));
                float3 gris = luminancia * float3(0.85, 0.87, 0.92);
                return lerp(color, gris, _CieloGris);
            }

            // Píxel

            half4 frag (Varyings i) : SV_Target
            {
                Rayo r = RayoDesdeCamara(i.positionWS);
                float tEntra, tSale;
                TramoDentroDeLaLosa(r, tEntra, tSale);
                tSale = min(min(tSale, DistanciaHastaLoOpaco(r, i.screenPos)), _DistanciaMax);
                if (tSale <= tEntra) return half4(0, 0, 0, 0);

                int pasos = (int)_Pasos;
                float paso = (tSale - tEntra) / pasos;
                float t = tEntra + paso * JitterPorPixel(i.positionCS.xy);

                float transmitancia = 1.0;
                float3 color = 0;
                for (int k = 0; k < pasos; k++)
                {
                    float altura;
                    float3 p = r.origen + r.dir * t;
                    float d = Densidad(p, altura);
                    if (d > 0.001)
                    {
                        float a = OpacidadDelTramo(d, paso);
                        float3 brilloOnda = _OndaColor.rgb * FrenteDeOnda(p) * OndaSeApaga();
                        color += transmitancia * a * (ColorNube(altura) + brilloOnda);
                        transmitancia *= 1.0 - a;
                        if (transmitancia < 0.02) break;
                    }
                    t += paso;
                }

                float opacidad = 1.0 - transmitancia;
                return half4(Agrisar(AplicarNieblaDeEscena(color, opacidad, tEntra)), opacidad);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
