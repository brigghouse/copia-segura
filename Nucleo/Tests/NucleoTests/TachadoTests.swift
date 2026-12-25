import Foundation
import XCTest
@testable import Nucleo

final class TachadoTests: XCTestCase {
    func zona(_ r: RectNorm, estilo: EstiloTapado = .opaco, activa: Bool = true) -> Zona {
        Zona(rect: r, categoria: .otro, origen: .manual, activa: activa, estilo: estilo)
    }

    func assertNegro(_ imagen: Imagen, _ caja: CajaPixeles, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(caja.vacia, file: file, line: line)
        let medida = Pixeles.maximoYVarianza(en: imagen, caja: caja)
        XCTAssertEqual(medida.maximo, 0, file: file, line: line)
        XCTAssertEqual(medida.varianza, 0, file: file, line: line)
    }

    /// PLAN 9: tras el tachado, todos los píxeles de la zona son exactamente el relleno.
    func testElOpacoSustituyeTodosLosPixeles() {
        let original = Sinteticas.ruido(ancho: 300, alto: 200)
        let rect = RectNorm(x: 0.213, y: 0.31, ancho: 0.377, alto: 0.243)
        let tapada = MotorTachado.aplicar(original, zonas: [zona(rect)])
        let caja = rect.cajaPixeles(ancho: 300, alto: 200)
        assertNegro(tapada, caja)
        // Fuera de la zona no cambia nada.
        var distintos = 0
        for y in 0..<200 {
            for x in 0..<300 where !(x >= caja.x0 && x < caja.x1 && y >= caja.y0 && y < caja.y1) {
                if original.pixel(x: x, y: y) != tapada.pixel(x: x, y: y) { distintos += 1 }
            }
        }
        XCTAssertEqual(distintos, 0)
        // La imagen original no se ha tocado (es un valor).
        XCTAssertGreaterThan(Pixeles.maximoYVarianza(en: original, caja: caja).varianza, 100)
    }

    /// Lo tapado no se puede reconstruir: dos originales distintos dan la misma salida.
    func testLoTapadoNoDependeDelOriginal() {
        let rect = RectNorm(x: 0.2, y: 0.2, ancho: 0.5, alto: 0.4)
        let caja = rect.cajaPixeles(ancho: 200, alto: 100)
        let a = Sinteticas.ruido(ancho: 200, alto: 100, semilla: 1)
        var b = a
        // b tiene otro «secreto» dentro de la zona y es igual fuera.
        let secreto = Sinteticas.ruido(ancho: 200, alto: 100, semilla: 99)
        for y in caja.y0..<caja.y1 {
            for x in caja.x0..<caja.x1 {
                let p = secreto.pixel(x: x, y: y)
                b.ponerPixel(x: x, y: y, r: p.r, g: p.g, b: p.b)
            }
        }
        XCTAssertNotEqual(a, b)
        let ta = MotorTachado.aplicar(a, zonas: [zona(rect)])
        let tb = MotorTachado.aplicar(b, zonas: [zona(rect)])
        XCTAssertEqual(ta, tb, "la salida no conserva ninguna información de lo tapado")
    }

    func testZonaEnElBordeSolapadasVaciaEInactiva() {
        let original = Sinteticas.ruido(ancho: 120, alto: 80)
        let borde = RectNorm(x: 0.9, y: 0.85, ancho: 0.3, alto: 0.3)
        let a = RectNorm(x: 0.1, y: 0.1, ancho: 0.3, alto: 0.3)
        let b = RectNorm(x: 0.3, y: 0.3, ancho: 0.3, alto: 0.3)
        let inactiva = RectNorm(x: 0.7, y: 0.1, ancho: 0.2, alto: 0.2)
        let tapada = MotorTachado.aplicar(original, zonas: [
            zona(borde), zona(a), zona(b), zona(.nulo), zona(inactiva, activa: false),
            zona(RectNorm(x: 2, y: 2, ancho: 1, alto: 1))
        ])
        assertNegro(tapada, borde.cajaPixeles(ancho: 120, alto: 80))
        assertNegro(tapada, a.cajaPixeles(ancho: 120, alto: 80))
        assertNegro(tapada, b.cajaPixeles(ancho: 120, alto: 80))
        XCTAssertEqual(tapada.pixel(x: 119, y: 79).r, 0)
        let cajaInactiva = inactiva.cajaPixeles(ancho: 120, alto: 80)
        XCTAssertEqual(original.recortada(cajaInactiva), tapada.recortada(cajaInactiva))
        XCTAssertEqual(MotorTachado.aplicar(original, zonas: []), original)
        XCTAssertEqual(MotorTachado.cajasOpacas(zonas: [zona(a), zona(.nulo), zona(inactiva, activa: false)], ancho: 120, alto: 80).count, 1)
    }

    /// PLAN T3: el mosaico no conserva píxeles originales y sus bloques son gruesos.
    func testMosaicoNoConservaPixelesOriginales() {
        let original = Sinteticas.ruido(ancho: 240, alto: 240)
        let rect = RectNorm(x: 0.25, y: 0.25, ancho: 0.5, alto: 0.4)
        let caja = rect.cajaPixeles(ancho: 240, alto: 240)
        let tapada = MotorTachado.aplicar(original, zonas: [zona(rect, estilo: .mosaico)])
        var iguales = 0
        var colores = Set<Int>()
        for y in caja.y0..<caja.y1 {
            for x in caja.x0..<caja.x1 {
                let o = original.pixel(x: x, y: y), t = tapada.pixel(x: x, y: y)
                if o == t { iguales += 1 }
                colores.insert(Int(t.r) << 16 | Int(t.g) << 8 | Int(t.b))
            }
        }
        XCTAssertEqual(iguales, 0, "ningún píxel de la zona conserva su valor")
        // Como mucho 8 bloques en el lado menor: muy pocos colores distintos.
        XCTAssertLessThanOrEqual(colores.count, 8 * 12)
        // Cada bloque mide al menos 1/12 del lado menor.
        let lado = caja.alto / MotorTachado.bloquesMosaico
        XCTAssertGreaterThanOrEqual(lado, caja.alto / 12)
        let p0 = tapada.pixel(x: caja.x0, y: caja.y0)
        let p1 = tapada.pixel(x: caja.x0 + lado - 1, y: caja.y0 + lado - 1)
        XCTAssertTrue(p0 == p1)
        // Un opaco encima de un mosaico gana.
        let ambas = MotorTachado.aplicar(original, zonas: [zona(rect), zona(rect, estilo: .mosaico)])
        assertNegro(ambas, caja)
    }

    func testDetectorSimuladoSoloLeeLoVisible() async throws {
        let rect = RectNorm(x: 0.2, y: 0.4, ancho: 0.5, alto: 0.1)
        let otro = RectNorm(x: 0.2, y: 0.7, ancho: 0.5, alto: 0.1)
        let imagen = Sinteticas.conBarras(ancho: 400, alto: 250, rect: rect)
        let deteccion = Deteccion(
            textos: [TextoDetectado(texto: "12345678Z", rect: rect), TextoDetectado(texto: "VISIBLE", rect: otro)],
            caras: [rect])
        let detector = DetectorSimulado(deteccion: deteccion)
        let antes = try await detector.detectar(en: imagen, opciones: .todo)
        XCTAssertEqual(antes.textos.count, 2)
        let tapada = MotorTachado.aplicar(imagen, zonas: [zona(rect)])
        let despues = try await detector.detectar(en: tapada, opciones: .todo)
        XCTAssertEqual(despues.textos.map { $0.texto }, ["VISIBLE"])
        XCTAssertTrue(despues.caras.isEmpty)
        let soloTexto = try await detector.detectar(en: imagen, opciones: .texto)
        XCTAssertTrue(soloTexto.caras.isEmpty)
    }
}
