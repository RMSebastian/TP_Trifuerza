# La creación de la Trifuerza

Trabajo final de **Intro a Shaders y VFX para Videojuegos** (Image Campus, 2026).

Cinemática de 20.5 segundos en tiempo real que recrea la creación de la Trifuerza: tres diosas descienden sobre un mar de nubes, se produce un estallido de luz y nace la Trifuerza. Todos los efectos están hechos con shaders (Shader Graph y HLSL), sistemas de partículas y posprocesado, sin video ni imágenes pregrabadas.

## Requisitos

- Unity 6000.0.85f2
- Universal Render Pipeline (URP)
- Cinemachine, Timeline y Unity Recorder (se instalan solos desde `Packages/manifest.json`)

## Cómo abrirlo

1. Abrir la carpeta del proyecto desde Unity Hub con la versión indicada.
2. Abrir la escena `Assets/Scenes/Trifuerza.unity`.
3. Darle Play. La cinemática corre sola desde el Timeline `TL_Creacion`. En el ejecutable, Escape cierra el programa.

## Estructura

| Carpeta | Contenido |
|---|---|
| `Assets/Shaders` | Shader Graphs (`SG_`) y shaders HLSL (`S_`): cielo, nubes volumétricas, pilares, diosas, estelas, rayos, piso y Trifuerza |
| `Assets/Shaders Graphs` | Subgraphs (`SSG_`): ruido animado y fBm |
| `Assets/Materials` | Materiales (`M_`) |
| `Assets/Particles` | Sistemas de partículas (`PS_`): lluvia, polvo, estallido, núcleo |
| `Assets/Timeline` | Línea de tiempo de la cinemática (`TL_Creacion`) |
| `Assets/Meshes` | Modelo de las diosas exportado desde Blender |
| `Assets/Scripts` | Scripts auxiliares (gris del cielo, salir con Escape) |
| `Assets/Sounds` | Sonidos de Freesound y sus mezclas |
| `Fuentes` | Archivo de Blender editable de las diosas |

## Shaders principales

- `S_NubesVolumen`: mar de nubes por raymarching, con fBm 3D y absorción de Beer-Lambert.
- `S_Cielo`: cielo de fondo.
- `SG_PilarLuz`, `SG_SerDeLuz`, `SG_Estela`, `SG_RayosLuz`, `SG_PisoBrillo`, `SG_Triangulo`: efectos de luz de cada plano.

## Créditos

Música y sonidos de [Freesound](https://freesound.org); el detalle de cada sonido y su autor está en el documento del proyecto (Anexo A.6).

Autor: Mauro Sebastián Romero.
