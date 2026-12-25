import Foundation

/// Tapa zonas sustituyendo los píxeles. No hay capas: después de `aplicar`, lo que había
/// debajo de una zona opaca no está en ningún sitio de la imagen devuelta.
public enum MotorTachado {
    /// Color del relleno opaco (negro, `tachado` en DISENO 4).
    public static let relleno: (r: UInt8, g: UInt8, b: UInt8) = (0, 0, 0)

    /// Número máximo de bloques del mosaico en el lado menor de la zona (PLAN T3: cada
    /// bloque mide al menos 1/12 de ese lado).
    public static let bloquesMosaico = 8

    /// Devuelve una copia de la imagen con las zonas activas tapadas.
    /// - Opaco: todos los píxeles que toca el rectángulo (redondeo hacia fuera) pasan a negro.
    /// - Mosaico: la zona se divide en bloques gruesos y cada bloque toma su color medio,
    ///   cuantizado a 32 niveles por canal.
    public static func aplicar(_ imagen: Imagen, zonas: [Zona]) -> Imagen {
        var salida = imagen
        // Primero los mosaicos y después los opacos: si se solapan, manda el opaco.
        for zona in zonas where zona.activa && zona.estilo == .mosaico {
            mosaico(&salida, caja: zona.rect.cajaPixeles(ancho: imagen.ancho, alto: imagen.alto))
        }
        for zona in zonas where zona.activa && zona.estilo == .opaco {
            let caja = zona.rect.cajaPixeles(ancho: imagen.ancho, alto: imagen.alto)
            salida.rellenar(caja, r: relleno.r, g: relleno.g, b: relleno.b)
        }
        return salida
    }

    /// Cajas de píxeles que quedarán en negro, para quien quiera comprobarlas.
    public static func cajasOpacas(zonas: [Zona], ancho: Int, alto: Int) -> [CajaPixeles] {
        zonas.filter { $0.activa && $0.estilo == .opaco }
            .map { $0.rect.cajaPixeles(ancho: ancho, alto: alto) }
            .filter { !$0.vacia }
    }

    static func mosaico(_ imagen: inout Imagen, caja: CajaPixeles) {
        guard !caja.vacia else { return }
        let menor = min(caja.ancho, caja.alto)
        // Lado del bloque: al menos 1/8 del lado menor (más grueso que el 1/12 del plan) y
        // nunca menos de 2 píxeles.
        let lado = max(Int((Double(menor) / Double(bloquesMosaico)).rounded(.up)), 2)
        let w = imagen.ancho
        imagen.pixeles.withUnsafeMutableBufferPointer { p in
            var by = caja.y0
            while by < caja.y1 {
                let y1 = min(by + lado, caja.y1)
                var bx = caja.x0
                while bx < caja.x1 {
                    let x1 = min(bx + lado, caja.x1)
                    var sr = 0, sg = 0, sb = 0
                    for y in by..<y1 {
                        var i = (y * w + bx) * 4
                        for _ in bx..<x1 {
                            sr += Int(p[i])
                            sg += Int(p[i + 1])
                            sb += Int(p[i + 2])
                            i += 4
                        }
                    }
                    let n = max((y1 - by) * (x1 - bx), 1)
                    let r = cuantizar(sr / n), g = cuantizar(sg / n), b = cuantizar(sb / n)
                    for y in by..<y1 {
                        var i = (y * w + bx) * 4
                        for _ in bx..<x1 {
                            p[i] = r
                            p[i + 1] = g
                            p[i + 2] = b
                            p[i + 3] = 255
                            i += 4
                        }
                    }
                    bx = x1
                }
                by = y1
            }
        }
    }

    /// Reduce a 32 niveles (pasos de 8) para no conservar el valor medio exacto.
    static func cuantizar(_ v: Int) -> UInt8 {
        let q = (min(max(v, 0), 255) / 8) * 8 + 4
        return UInt8(min(q, 255))
    }
}
