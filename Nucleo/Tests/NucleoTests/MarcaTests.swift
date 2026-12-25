#if canImport(CoreGraphics) && canImport(ImageIO) && canImport(CoreText)
import CoreGraphics
import CoreText
import Foundation
import XCTest
@testable import Nucleo

final class MarcaTests: XCTestCase {
    func ajustes(_ intensidad: IntensidadMarca, largo: Bool = false) -> AjustesMarca {
        AjustesMarca(
            destinatario: largo ? String(repeating: "Inmobiliaria ", count: 6) : "Inmobiliaria Prueba",
            finalidad: largo ? String(repeating: "Alquiler de piso ", count: 5) : "Alquiler",
            fecha: Date(timeIntervalSince1970: 1_798_156_800), codigoCopia: "TL-7K4Q-2M9X", intensidad: intensidad)
    }

    func testFuentesRegistradas() {
        XCTAssertEqual(Fuentes.registrar(), 6)
        XCTAssertEqual(Fuentes.registrar(), 6)
        let fuente = Fuentes.fuente(Fuentes.nextSemiBold, tamano: 20, negrita: true)
        XCTAssertEqual(CTFontCopyPostScriptName(fuente) as String, Fuentes.nextSemiBold)
        let mono = Fuentes.fuente(Fuentes.monoBold, tamano: 20, negrita: true)
        XCTAssertEqual(CTFontCopyPostScriptName(mono) as String, Fuentes.monoBold)
    }

    /// PLAN 9: en todas las celdas de una rejilla 6 × 6 hay marca (> 1,5 % de los píxeles),
    /// también tras recortar a cualquier cuadrante.
    func testLaMarcaResisteUnRecorte() {
        let formatos: [(Int, Int)] = [(1586, 1000), (1000, 1000), (900, 1600)]
        for (w, h) in formatos {
            let base = Imagen(ancho: w, alto: h, r: 128, g: 128, b: 128)
            for intensidad in IntensidadMarca.allCases {
                for largo in [false, true] {
                    let marcada = MotorMarca.aplicar(base, ajustes: ajustes(intensidad, largo: largo))
                    let celdas = Pixeles.diferenciaPorCeldas(marcada, base, lado: 6, umbral: 0)
                    XCTAssertEqual(celdas.count, 36)
                    let minima = celdas.min() ?? 0
                    XCTAssertGreaterThan(minima, 0.015, "\(w)x\(h) \(intensidad) largo=\(largo)")
                    if intensidad == .sutil {
                        print("SONDA_VISION medida marca \(w)x\(h) largo=\(largo) celda-minima=\(minima) media=\(celdas.reduce(0, +) / 36)")
                    }
                    for cuadrante in 0..<4 {
                        let caja = CajaPixeles(
                            x0: (cuadrante % 2) * w / 2, y0: (cuadrante / 2) * h / 2,
                            x1: (cuadrante % 2 + 1) * w / 2, y1: (cuadrante / 2 + 1) * h / 2)
                        let recorte = Pixeles.diferenciaPorCeldas(marcada.recortada(caja), base.recortada(caja), lado: 6, umbral: 0)
                        XCTAssertGreaterThan(recorte.min() ?? 0, 0.015, "\(w)x\(h) \(intensidad) cuadrante \(cuadrante)")
                    }
                }
            }
        }
    }

    /// PLAN 9: sobre blanco puro y negro puro la marca sutil se distingue (diferencia media
    /// de luminancia ≥ 40/255 en los píxeles de marca). Se cuentan como píxeles de marca los
    /// que cambian más de 16/255; por debajo es el suavizado del borde.
    func testLaMarcaSeVeSobreClaroYOscuro() {
        for (nombre, valor) in [("blanco", UInt8(255)), ("negro", UInt8(0))] {
            let base = Imagen(ancho: 1586, alto: 1000, r: valor, g: valor, b: valor)
            let marcada = MotorMarca.aplicar(base, ajustes: ajustes(.sutil))
            var suma = 0, cuenta = 0, tocados = 0, maxima = 0
            for y in 0..<base.alto {
                for x in 0..<base.ancho {
                    let d = abs(Int(marcada.pixel(x: x, y: y).g) - Int(valor))
                    if d > 0 { tocados += 1 }
                    if d > 16 {
                        suma += d
                        cuenta += 1
                    }
                    maxima = max(maxima, d)
                }
            }
            let media = cuenta == 0 ? 0 : Double(suma) / Double(cuenta)
            print("SONDA_VISION medida marca-sobre-\(nombre) media=\(media) maxima=\(maxima) pixeles=\(cuenta) tocados=\(tocados)")
            XCTAssertGreaterThanOrEqual(media, 40, nombre)
            XCTAssertGreaterThan(Double(cuenta) / Double(base.ancho * base.alto), 0.01, nombre)
            // La opacidad es la del plan: ningún píxel cambia más que 0,22 × 255.
            XCTAssertLessThanOrEqual(maxima, Int((0.22 * 255).rounded(.up)) + 1, nombre)
        }
    }

    func testIntensidadesDeterminismoYZonasTapadas() {
        let base = Imagen(ancho: 2000, alto: 1300, r: 0, g: 0, b: 0)
        let todo = CajaPixeles(x0: 0, y0: 0, x1: 2000, y1: 1300)
        var maximas: [Int] = []
        for intensidad in IntensidadMarca.allCases {
            let marcada = MotorMarca.aplicar(base, ajustes: ajustes(intensidad))
            XCTAssertEqual(marcada, MotorMarca.aplicar(base, ajustes: ajustes(intensidad)), "misma entrada, misma salida")
            let medida = Pixeles.maximoYVarianza(en: marcada, caja: todo)
            maximas.append(medida.maximo)
            XCTAssertEqual(Double(medida.maximo), intensidad.opacidad * 255, accuracy: 4)
            // Blanco puro sobre negro: sin color.
            XCTAssertLessThanOrEqual(Pixeles.cromaMaxima(en: marcada, caja: todo), 1)
        }
        XCTAssertEqual(maximas, maximas.sorted())
        // La marca cruza también lo tapado: sobre una zona negra quedan píxeles de marca.
        let cara = Cara(
            imagen: Imagen(ancho: 800, alto: 500, r: 230, g: 230, b: 230),
            zonas: [Zona(rect: RectNorm(x: 0.2, y: 0.2, ancho: 0.5, alto: 0.5), categoria: .mrz, origen: .manual)],
            marca: ajustes(.normal))
        let compuesta = Compositor.componer(cara, ladoMaximo: 2000)
        let caja = RectNorm(x: 0.2, y: 0.2, ancho: 0.5, alto: 0.5).cajaPixeles(ancho: 800, alto: 500)
        let oscura = Pixeles.fraccionOscura(en: compuesta, caja: caja, umbral: 0)
        XCTAssertLessThan(oscura, 0.99)
        XCTAssertGreaterThan(oscura, 0.6)
        XCTAssertEqual(MotorMarca.aplicar(base, texto: "", opacidad: 0.5), base)
        // Escala de grises: la salida no tiene color.
        var conGrises = ajustes(.normal)
        conGrises.grises = true
        let gris = Compositor.componer(Cara(imagen: Sinteticas.cuadrantes(ancho: 400, alto: 300), marca: conGrises), ladoMaximo: 2000)
        XCTAssertLessThanOrEqual(Pixeles.cromaMaxima(en: gris, caja: CajaPixeles(x0: 0, y0: 0, x1: 400, y1: 300)), 2)
    }
}
#endif
