using UnityEngine;

// Prueba: sube y gira las diosas. Se reemplaza por Timeline.
public class SubidaPrueba : MonoBehaviour
{
    public float velocidadSubida = 2f;   // unidades por segundo
    public float velocidadGiro = 90f;    // grados por segundo

    void Update()
    {
        transform.position += Vector3.up * velocidadSubida * Time.deltaTime;
        transform.Rotate(0f, velocidadGiro * Time.deltaTime, 0f, Space.World);
    }
}