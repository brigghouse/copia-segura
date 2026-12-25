import Foundation
import XCTest
@testable import Nucleo

final class GeometriaTests: XCTestCase {
    let e = 1e-9

    func assertIgual(_ a: RectNorm, _ b: RectNorm, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.x, b.x, accuracy: e, file: file, line: line)
        XCTAssertEqual(a.y, b.y, accuracy: e, file: file, line: line)
        XCTAssertEqual(a.ancho, b.ancho, accuracy: e, file: file, line: line)
        XCTAssertEqual(a.alto, b.alto, accuracy: e, file: file, line: line)
    }

    func testVisionIdaYVuelta() {
        let r = RectNorm(x: 0.1, y: 0.2, ancho: 0.3, alto: 0.15)
        let v = r.vision
        // En Vision el origen está abajo: la y del borde inferior es 1 - 0,2 - 0,15.
        XCTAssertEqual(Double(v.origin.y), 0.65, accuracy: e)
        assertIgual(RectNorm(vision: v), r)
        let p = PuntoNorm(x: 0.25, y: 0.75)
        XCTAssertEqual(Double(p.vision.y), 0.25, accuracy: e)
        XCTAssertEqual(PuntoNorm(vision: p.vision).y, 0.75, accuracy: e)
    }

    func testPixelesIdaYVuelta() {
        let r = RectNorm(x: 0.125, y: 0.5, ancho: 0.25, alto: 0.25)
        let t = CGSize(width: 1600, height: 1009)
        assertIgual(RectNorm(pixeles: r.enPixeles(t), en: t), r)
    }

    func testVistaIdaYVuelta() {
        let marco = Geometria.marcoAjustado(imagen: CGSize(width: 1586, height: 1000), en: CGSize(width: 390, height: 600))
        XCTAssertEqual(Double(marco.width), 390, accuracy: 1e-6)
        XCTAssertEqual(Double(marco.midY), 300, accuracy: 1e-6)
        let r = RectNorm(x: 0.37, y: 0.2, ancho: 0.4, alto: 0.2)
        assertIgual(RectNorm(vista: r.enVista(marco: marco), marco: marco), r)
        let p = PuntoNorm(x: 0.3, y: 0.9)
        let q = PuntoNorm(vista: p.enVista(marco: marco), marco: marco)
        XCTAssertEqual(q.x, p.x, accuracy: e)
        XCTAssertEqual(q.y, p.y, accuracy: e)
    }

    func testUnionInterseccionYRecorte() {
        let a = RectNorm(x: 0.1, y: 0.1, ancho: 0.2, alto: 0.2)
        let b = RectNorm(x: 0.25, y: 0.05, ancho: 0.3, alto: 0.1)
        assertIgual(a.union(b), RectNorm(x: 0.1, y: 0.05, ancho: 0.45, alto: 0.25))
        assertIgual(a.union(.nulo), a)
        assertIgual(a.interseccion(b)!, RectNorm(x: 0.25, y: 0.1, ancho: 0.05, alto: 0.05))
        XCTAssertNil(a.interseccion(RectNorm(x: 0.5, y: 0.5, ancho: 0.1, alto: 0.1)))
        assertIgual(RectNorm(x: -0.1, y: 0.9, ancho: 0.3, alto: 0.3).recortado, RectNorm(x: 0, y: 0.9, ancho: 0.2, alto: 0.1))
        assertIgual(a.ampliado(margen: 0.02), RectNorm(x: 0.08, y: 0.08, ancho: 0.24, alto: 0.24))
        assertIgual(a.ampliado(fraccion: 0.25), RectNorm(x: 0.05, y: 0.05, ancho: 0.3, alto: 0.3))
        XCTAssertTrue(a.contiene(a.centro))
        XCTAssertFalse(RectNorm(x: 0.9, y: 0, ancho: 0.2, alto: 0.1).dentroDeLaImagen)
    }

    func testCajaDePixelesRedondeaHaciaFuera() {
        let caja = RectNorm(x: 0.101, y: 0.2, ancho: 0.1, alto: 0.1).cajaPixeles(ancho: 100, alto: 100)
        XCTAssertEqual(caja, CajaPixeles(x0: 10, y0: 20, x1: 21, y1: 30))
        let exacta = RectNorm(x: 0.1, y: 0.2, ancho: 0.1, alto: 0.1).cajaPixeles(ancho: 100, alto: 100)
        XCTAssertEqual(exacta, CajaPixeles(x0: 10, y0: 20, x1: 20, y1: 30))
        let fuera = RectNorm(x: 0.95, y: 0.95, ancho: 0.2, alto: 0.2).cajaPixeles(ancho: 100, alto: 100)
        XCTAssertEqual(fuera, CajaPixeles(x0: 95, y0: 95, x1: 100, y1: 100))
        XCTAssertTrue(RectNorm.nulo.cajaPixeles(ancho: 100, alto: 100).vacia)
    }

    func testOrientacionesExif() {
        let r = RectNorm(x: 0.1, y: 0.2, ancho: 0.3, alto: 0.15)
        for exif in 1...8 {
            assertIgual(r.orientado(exif: exif).sinOrientar(exif: exif), r)
            let p = PuntoNorm(x: 0.3, y: 0.8)
            let q = Orientacion.deshacer(Orientacion.aplicar(p, exif: exif), exif: exif)
            XCTAssertEqual(q.x, p.x, accuracy: e)
            XCTAssertEqual(q.y, p.y, accuracy: e)
        }
        assertIgual(r.orientado(exif: 1), r)
        // 3: giro de 180°.
        assertIgual(r.orientado(exif: 3), RectNorm(x: 0.6, y: 0.65, ancho: 0.3, alto: 0.15))
        // 6: la imagen guardada se ve girada 90° en sentido horario.
        assertIgual(r.orientado(exif: 6), RectNorm(x: 0.65, y: 0.1, ancho: 0.15, alto: 0.3))
        // 8: 90° en sentido antihorario.
        assertIgual(r.orientado(exif: 8), RectNorm(x: 0.2, y: 0.6, ancho: 0.15, alto: 0.3))
        XCTAssertTrue(Orientacion.giraUnCuarto(exif: 6))
        XCTAssertFalse(Orientacion.giraUnCuarto(exif: 3))
    }

    func testGiro90CoincideConLaOrientacion6() {
        let imagen = Sinteticas.cuadrantes(ancho: 80, alto: 40)
        let girada = imagen.girada90()
        XCTAssertEqual(girada.ancho, 40)
        XCTAssertEqual(girada.alto, 80)
        // El cuadro rojo (arriba a la izquierda) pasa arriba a la derecha.
        let rojo = RectNorm(x: 0.125, y: 0.125, ancho: 0.25, alto: 0.25).orientado(exif: 6)
        let c = rojo.centro
        let pixel = girada.pixel(x: Int(c.x * 40), y: Int(c.y * 80))
        XCTAssertEqual(pixel.r, 220)
        XCTAssertEqual(pixel.g, 30)
        XCTAssertEqual(imagen.girada90().girada90().huella, imagen.girada180().huella)
        XCTAssertEqual(imagen.girada180().girada180(), imagen)
    }

    func testHomografiaIdaYVuelta() throws {
        let q = Cuadrilatero(
            supIzq: PuntoNorm(x: 0.12, y: 0.2), supDer: PuntoNorm(x: 0.88, y: 0.1),
            infDer: PuntoNorm(x: 0.95, y: 0.8), infIzq: PuntoNorm(x: 0.05, y: 0.9))
        XCTAssertTrue(q.valido)
        let h = try XCTUnwrap(Homografia(unidadA: q))
        let inversa = try XCTUnwrap(h.inversa)
        let esquinas = [PuntoNorm(x: 0, y: 0), PuntoNorm(x: 1, y: 0), PuntoNorm(x: 1, y: 1), PuntoNorm(x: 0, y: 1)]
        for (unidad, destino) in zip(esquinas, q.puntos) {
            let p = h.aplicar(unidad)
            XCTAssertEqual(p.x, destino.x, accuracy: e)
            XCTAssertEqual(p.y, destino.y, accuracy: e)
        }
        for p in [PuntoNorm(x: 0.3, y: 0.7), PuntoNorm(x: 0.5, y: 0.5), PuntoNorm(x: 0.91, y: 0.07)] {
            let vuelta = inversa.aplicar(h.aplicar(p))
            XCTAssertEqual(vuelta.x, p.x, accuracy: e)
            XCTAssertEqual(vuelta.y, p.y, accuracy: e)
        }
        // Un cuadrilátero cruzado o sin área no vale.
        let cruzado = Cuadrilatero(
            supIzq: PuntoNorm(x: 0, y: 0), supDer: PuntoNorm(x: 1, y: 1),
            infDer: PuntoNorm(x: 1, y: 0), infIzq: PuntoNorm(x: 0, y: 1))
        XCTAssertFalse(cruzado.valido)
        XCTAssertTrue(Cuadrilatero.marco().valido)
    }

    func testProyectarYEnderezarRecuperanLaImagen() {
        let tarjeta = Sinteticas.cuadrantes(ancho: 320, alto: 200)
        let mesa = Imagen(ancho: 600, alto: 500, r: 90, g: 70, b: 50)
        let q = Cuadrilatero(
            supIzq: PuntoNorm(x: 0.15, y: 0.2), supDer: PuntoNorm(x: 0.85, y: 0.12),
            infDer: PuntoNorm(x: 0.9, y: 0.78), infIzq: PuntoNorm(x: 0.1, y: 0.85))
        let escena = tarjeta.proyectada(sobre: mesa, esquinas: q)
        XCTAssertNotEqual(escena, mesa)
        let recuperada = escena.enderezada(esquinas: q)
        XCTAssertGreaterThan(recuperada.ancho, recuperada.alto)
        // El centro de cada cuadro de color vuelve a su sitio.
        let esperados: [(Double, Double, UInt8, UInt8, UInt8)] = [
            (0.25, 0.25, 220, 30, 30), (0.75, 0.25, 30, 200, 30), (0.25, 0.75, 30, 30, 220), (0.75, 0.75, 230, 220, 20)
        ]
        for (x, y, r, g, b) in esperados {
            let p = recuperada.pixel(x: Int(x * Double(recuperada.ancho)), y: Int(y * Double(recuperada.alto)))
            XCTAssertEqual(Int(p.r), Int(r), accuracy: 6)
            XCTAssertEqual(Int(p.g), Int(g), accuracy: 6)
            XCTAssertEqual(Int(p.b), Int(b), accuracy: 6)
        }
        // Un cuadrilátero no válido no toca la imagen.
        let nulo = Cuadrilatero(supIzq: PuntoNorm(x: 0, y: 0), supDer: PuntoNorm(x: 0, y: 0), infDer: PuntoNorm(x: 0, y: 0), infIzq: PuntoNorm(x: 0, y: 0))
        XCTAssertEqual(escena.enderezada(esquinas: nulo), escena)
    }

    func testGrisesYRecorte() {
        let imagen = Sinteticas.cuadrantes(ancho: 40, alto: 40)
        let gris = imagen.enGrises()
        XCTAssertEqual(Pixeles.cromaMaxima(en: gris, caja: CajaPixeles(x0: 0, y0: 0, x1: 40, y1: 40)), 0)
        let recorte = imagen.recortada(CajaPixeles(x0: 5, y0: 5, x1: 15, y1: 15))
        XCTAssertEqual(recorte.ancho, 10)
        XCTAssertEqual(recorte.pixel(x: 5, y: 5).r, 220)
        let limite = Geometria.tamanoLimitado(ancho: 4000, alto: 3000, ladoMaximo: 2000)
        XCTAssertEqual(limite.ancho, 2000)
        XCTAssertEqual(limite.alto, 1500)
        XCTAssertEqual(Geometria.tamanoLimitado(ancho: 800, alto: 600, ladoMaximo: 2000).ancho, 800)
    }
}
