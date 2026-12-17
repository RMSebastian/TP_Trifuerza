// Mar de nubes volumétrico por raymarching.
// Por cada píxel se lanza un rayo desde la cámara. Se calcula el tramo del rayo que cae dentro de una "losa"
// horizontal (Y entre _Base y _Base + _Espesor), se lo recorre en pasos y en cada paso se lee una densidad
// de ruido 3D. La luz que llega a la cámara se atenúa con la ley de Beer-Lambert: transmitancia = exp(−densidad · distancia).
// No hay superficie ni triángulos: los bordes salen suaves porque la densidad cae de a poco, como en el skybox.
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

        [Header(Calidad)]
        _Pasos ("Pasos del rayo", Range(8, 96)) = 48
        _DistanciaMax ("Distancia máxima del rayo", Float) = 140
    }

    SubShader
    {
        // Antes que los pisos de brillo (2940) y los pilares (3000): ellos se dibujan encima de la niebla.
        Tags { "Queue" = "Transparent-100" "RenderType" = "Transparent" "RenderPipeline" = "UniversalPipeline" }
        // Color premultiplicado: el shader ya devuelve color × opacidad.
        Blend One OneMinusSrcAlpha
        ZWrite Off
        // Se dibujan las caras de atrás de una caja grande y el rayo se calcula a mano:
        // funciona igual con la cámara afuera o adentro de la caja. ZTest Always porque el corte
        // contra los objetos opacos lo hace el shader con la depth texture.
        Cull Front
        ZTest Always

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
            CBUFFER_END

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

            // ---------- Ruido 3D (value noise + fBm), versión 3D del de S_Cielo ----------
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

            // ---------- Densidad en un punto del mundo ----------
            float Densidad (float3 p, out float altura)
            {
                altura = saturate((p.y - _Base) / _Espesor);           // 0 en la base, 1 arriba
                float n = fbm3((p + _Time.y * _Velocidad.xyz) * _Frecuencia);

                // Umbral que sube con la altura: abajo pasa casi todo el ruido, arriba solo los picos (forma de domo).
                float umbral = lerp(1.0 - _Cobertura, 0.75, altura * altura);
                float d = saturate((n - umbral) * 4.0);
                // Niebla de base: densa abajo y se apaga en el primer tercio de la losa.
                d += _BaseDensa * saturate(1.0 - altura * 3.0) * n;
                // Arriba y abajo de la losa la densidad cae a cero de forma suave (sin cortes).
                d *= smoothstep(0.0, 0.08, altura) * smoothstep(1.0, 0.85, altura);

                // Agujeros: túneles de aire limpio con borde suave y algo de ruido.
                float2 xz = p.xz;
                float dist = min(min(distance(xz, _Hueco1.xy), distance(xz, _Hueco2.xy)), distance(xz, _Hueco3.xy));
                dist += (n - 0.5) * 1.2;
                d *= smoothstep(_RadioHueco, _RadioHueco + _BordeHueco, dist);

                return d * _Densidad;
            }

            half4 frag (Varyings i) : SV_Target
            {
                float3 origen = GetCameraPositionWS();
                float3 dir = normalize(i.positionWS - origen);

                // Tramo del rayo dentro de la losa (intersección con dos planos horizontales).
                float yMin = _Base, yMax = _Base + _Espesor;
                float dy = abs(dir.y) < 1e-5 ? 1e-5 : dir.y;
                float t0 = (yMin - origen.y) / dy;
                float t1 = (yMax - origen.y) / dy;
                float tEntra = max(min(t0, t1), 0.0);
                float tSale = max(t0, t1);

                // Corte contra lo opaco: la depth texture da la profundidad lineal sobre el eje de la cámara;
                // dividida por el coseno entre el rayo y ese eje da la distancia a lo largo del rayo.
                float2 uvPantalla = i.screenPos.xy / i.screenPos.w;
                float profundidad = LinearEyeDepth(SampleSceneDepth(uvPantalla), _ZBufferParams);
                float3 adelante = -UNITY_MATRIX_V[2].xyz;
                float tEscena = profundidad / max(dot(dir, adelante), 1e-4);
                tSale = min(min(tSale, tEscena), _DistanciaMax);
                if (tSale <= tEntra) return half4(0, 0, 0, 0);

                // Recorrido en pasos. El "jitter" corre el inicio una fracción distinta por píxel
                // para que no se vean bandas (el TAA o el bloom lo suavizan).
                int pasos = (int)_Pasos;
                float paso = (tSale - tEntra) / pasos;
                float jitter = frac(52.9829189 * frac(dot(i.positionCS.xy, float2(0.06711056, 0.00583715))));
                float t = tEntra + paso * jitter;

                float transmitancia = 1.0;
                float3 color = 0;
                for (int k = 0; k < pasos; k++)
                {
                    float3 p = origen + dir * t;
                    float altura;
                    float d = Densidad(p, altura);
                    if (d > 0.001)
                    {
                        // Beer-Lambert: fracción de luz que este tramo bloquea.
                        float a = 1.0 - exp(-d * paso);
                        // Luz: más clara arriba (le llega el cielo), oscura abajo y adentro.
                        float3 c = lerp(_ColorBajo.rgb, _ColorAlto.rgb, saturate(altura * 1.3));
                        color += transmitancia * a * c;
                        transmitancia *= 1.0 - a;
                        if (transmitancia < 0.02) break;
                    }
                    t += paso;
                }

                // Niebla de la escena (lineal) aplicada a la distancia de entrada: a lo lejos se funde con el horizonte.
                float niebla = saturate(tEntra * unity_FogParams.z + unity_FogParams.w);
                float opacidad = 1.0 - transmitancia;
                color = lerp(unity_FogColor.rgb * opacidad, color, niebla);

                return half4(color, opacidad);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
