import Foundation
import XCTest
@testable import Nucleo

/// Generador determinista (SplitMix64) para que las pruebas no dependan del azar.
struct Semilla: RandomNumberGenerator {
    var estado: UInt64
    init(_ semilla: UInt64) { estado = semilla }
    mutating func next() -> UInt64 {
        estado &+= 0x9E37_79B9_7F4A_7C15
        var z = estado
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

enum Sinteticas {
    /// Ruido de colores: cada píxel distinto de sus vecinos.
    static func ruido(ancho: Int, alto: Int, semilla: UInt64 = 7) -> Imagen {
        var g = Semilla(semilla)
        var bytes = [UInt8](repeating: 255, count: ancho * alto * 4)
        var i = 0
        while i < bytes.count {
            let v = g.next()
            bytes[i] = UInt8(truncatingIfNeeded: v)
            bytes[i + 1] = UInt8(truncatingIfNeeded: v >> 8)
            bytes[i + 2] = UInt8(truncatingIfNeeded: v >> 16)
            i += 4
        }
        return Imagen(ancho: ancho, alto: alto, pixeles: bytes)!
    }

    /// Degradado suave con un cuadro de color en cada cuadrante, para reconocer giros.
    static func cuadrantes(ancho: Int, alto: Int) -> Imagen {
        var imagen = Imagen(ancho: ancho, alto: alto, r: 200, g: 200, b: 200)
        let colores: [(UInt8, UInt8, UInt8)] = [(220, 30, 30), (30, 200, 30), (30, 30, 220), (230, 220, 20)]
        for (i, c) in colores.enumerated() {
            let x0 = (i % 2) * ancho / 2, y0 = (i / 2) * alto / 2
            imagen.rellenar(
                CajaPixeles(x0: x0 + ancho / 8, y0: y0 + alto / 8, x1: x0 + ancho * 3 / 8, y1: y0 + alto * 3 / 8),
                r: c.0, g: c.1, b: c.2)
        }
        return imagen
    }

    /// Texto falso: barras finas claras y oscuras dentro de un rectángulo, sobre fondo claro.
    static func conBarras(ancho: Int, alto: Int, rect: RectNorm) -> Imagen {
        var imagen = Imagen(ancho: ancho, alto: alto, r: 240, g: 236, b: 228)
        let caja = rect.cajaPixeles(ancho: ancho, alto: alto)
        var x = caja.x0
        var oscuro = true
        while x < caja.x1 {
            let fin = min(x + 3, caja.x1)
            if oscuro { imagen.rellenar(CajaPixeles(x0: x, y0: caja.y0, x1: fin, y1: caja.y1), r: 20, g: 40, b: 90) }
            oscuro.toggle()
            x = fin
        }
        return imagen
    }
}

func carpetaTemporal() -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("nucleo-pruebas-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
