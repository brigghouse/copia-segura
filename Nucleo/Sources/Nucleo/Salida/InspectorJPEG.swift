import Foundation

/// Recorre los segmentos de un JPEG byte a byte, sin fiarse de ImageIO, para saber si dentro
/// hay algo más que la imagen: una miniatura en los metadatos o datos añadidos al final.
public enum InspectorJPEG {
    public struct Informe: Equatable, Sendable {
        /// `false` si no es un JPEG completo.
        public var valido = false
        /// Miniaturas (otro JPEG) dentro de los segmentos de metadatos.
        public var miniaturas = 0
        /// Bytes después del final de la imagen.
        public var bytesSobrantes = 0

        public var soloLaImagen: Bool { valido && miniaturas == 0 && bytesSobrantes == 0 }
    }

    public static func inspeccionar(_ datos: Data) -> Informe {
        let b = [UInt8](datos)
        var informe = Informe()
        guard b.count > 4, b[0] == 0xFF, b[1] == 0xD8 else { return informe }
        var i = 2
        while i + 1 < b.count {
            guard b[i] == 0xFF else { return informe }
            let marca = b[i + 1]
            if marca == 0xFF {
                i += 1
                continue
            }
            if marca == 0xD9 {
                informe.valido = true
                informe.bytesSobrantes = b.count - (i + 2)
                return informe
            }
            guard i + 3 < b.count else { return informe }
            let largo = Int(b[i + 2]) << 8 | Int(b[i + 3])
            let fin = i + 2 + largo
            guard largo >= 2, fin <= b.count else { return informe }
            if (0xE0...0xEF).contains(marca) || marca == 0xFE {
                var j = i + 4
                while j + 2 < fin {
                    if b[j] == 0xFF, b[j + 1] == 0xD8, b[j + 2] == 0xFF { informe.miniaturas += 1 }
                    j += 1
                }
            }
            i = fin
            if marca == 0xDA {
                // Datos comprimidos: siguen hasta una marca que no sea relleno ni reinicio.
                while i + 1 < b.count, !(b[i] == 0xFF && b[i + 1] != 0 && !(0xD0...0xD7).contains(b[i + 1])) { i += 1 }
            }
        }
        return informe
    }
}
