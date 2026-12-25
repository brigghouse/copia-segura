import Foundation

/// Tapa zonas sustituyendo los píxeles. No hay capas: después de `aplicar`, lo que había
/// debajo de una zona opaca no está en ningún sitio de la imagen devuelta.
public enum MotorTachado {
    /// Color del relleno opaco (negro, `tachado` en DISENO 4).
    public static let relleno: (r: UInt8, g: UInt8, b: UInt8) = (0, 0, 0)

    /// Devuelve una copia de la imagen con las zonas activas tapadas.
    /// Todos los píxeles que toca el rectángulo (redondeo hacia fuera) pasan a negro.
    public static func aplicar(_ imagen: Imagen, zonas: [Zona]) -> Imagen {
        var salida = imagen
        for zona in zonas where zona.activa {
            let caja = zona.rect.cajaPixeles(ancho: imagen.ancho, alto: imagen.alto)
            salida.rellenar(caja, r: relleno.r, g: relleno.g, b: relleno.b)
        }
        return salida
    }

    /// Cajas de píxeles que quedarán en negro, para quien quiera comprobarlas.
    public static func cajasOpacas(zonas: [Zona], ancho: Int, alto: Int) -> [CajaPixeles] {
        zonas.filter { $0.activa }
            .map { $0.rect.cajaPixeles(ancho: ancho, alto: alto) }
            .filter { !$0.vacia }
    }
}
