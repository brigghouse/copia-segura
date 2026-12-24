/// Punto de entrada del paquete. La lógica de cada módulo vive en su carpeta
/// (Modelo, Geometria, Deteccion, Plantillas, Tachado, Marca, Salida, Comprobacion,
/// Registro, Muestras) y se prueba sin interfaz.
public enum Nucleo {
    /// Versión del esquema de datos del paquete. Sube cuando cambia el formato guardado.
    public static let versionEsquema = 1
}
