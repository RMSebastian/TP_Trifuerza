using UnityEngine;

// Cuánto se agrisa el skybox (S_Cielo lee _CieloGris). El Timeline anima "gris".
[ExecuteAlways]
public class CieloGris : MonoBehaviour
{
    [Range(0, 1)] public float gris = 0f;

    void Aplicar() => Shader.SetGlobalFloat("_CieloGris", gris);
    void OnEnable() => Aplicar();
    void Update() => Aplicar();
    void OnDidApplyAnimationProperties() => Aplicar();
    void OnDisable() => Shader.SetGlobalFloat("_CieloGris", 0f);
}
