#if canImport(CoreGraphics) && canImport(ImageIO) && canImport(CoreText)
import CoreGraphics
import Foundation
import XCTest
@testable import Nucleo

final class MuestrasTests: XCTestCase {
    let documentos = TipoDocumento.allCases.filter { $0 != .otro }

    func testLasNueveMuestrasSonRapidasYDeterministas() {
        _ = GeneradorMuestras.generar(.foto) // carga las fuentes
        for muestra in Muestra.todas {
            let inicio = Date()
            let a = GeneradorMuestras.generar(muestra)
            let segundos = Date().timeIntervalSince(inicio)
            let b = GeneradorMuestras.generar(muestra)
            XCTAssertEqual(a.imagen.huella, b.imagen.huella, muestra.id)
            XCTAssertEqual(a.campos, b.campos, muestra.id)
            XCTAssertLessThan(segundos, 1, "\(muestra.id) tarda \(segundos) s")
            XCTAssertEqual(a.imagen.ancho, 1600)
            XCTAssertTrue(a.campos.allSatisfy { $0.rect.dentroDeLaImagen && !$0.rect.vacio }, muestra.id)
            XCTAssertEqual(a.esquinas, .completo)
            // No es un lienzo liso: hay dibujo.
            let medida = Pixeles.maximoYVarianza(en: a.imagen, caja: CajaPixeles(x0: 0, y0: 0, x1: a.imagen.ancho, y1: a.imagen.alto))
            XCTAssertGreaterThan(medida.varianza, 50, muestra.id)
        }
        XCTAssertNotEqual(GeneradorMuestras.generar(.documento(.dniAnverso)).imagen.huella, GeneradorMuestras.generar(.documento(.tieAnverso)).imagen.huella)
    }

    /// La verdad de referencia cubre todas las categorías de la plantilla y cae dentro del
    /// rectángulo que la plantilla da a cada campo (con su margen).
    func testVerdadDeReferenciaCoherenteConLaPlantilla() throws {
        for tipo in documentos {
            let muestra = GeneradorMuestras.generar(.documento(tipo))
            let plantilla = try XCTUnwrap(Catalogo.plantilla(tipo))
            XCTAssertEqual(Double(muestra.imagen.proporcion), plantilla.proporcion, accuracy: 0.002, "\(tipo)")
            XCTAssertEqual(Set(muestra.campos.map { $0.categoria }), Set(plantilla.campos.map { $0.categoria }), "\(tipo)")
            for campo in muestra.campos {
                let dentro = plantilla.campos.contains {
                    $0.categoria == campo.categoria && $0.rect.ampliado(margen: $0.margen).contiene(campo.rect)
                }
                XCTAssertTrue(dentro, "\(tipo) \(campo.categoria) «\(campo.texto)» \(campo.rect)")
            }
            // Los textos no se pisan entre sí.
            let textos = muestra.campos.filter { !$0.texto.isEmpty }
            for (i, a) in textos.enumerated() {
                for b in textos.dropFirst(i + 1) {
                    XCTAssertNil(a.rect.interseccion(b.rect), "\(tipo): «\(a.texto)» pisa «\(b.texto)»")
                }
            }
            let lineasMRZ = muestra.textos(.mrz)
            if !lineasMRZ.isEmpty {
                XCTAssertTrue(lineasMRZ.count == 3 ? Analizadores.mrzTD1Valida(lineasMRZ) : Analizadores.mrzTD3Valida(lineasMRZ), "\(tipo)")
            }
        }
    }

    /// PLAN T6: con el detector alimentado con la verdad de referencia, las zonas cubren el
    /// 100 % de cada campo, y cada finalidad tapa lo que debe sobre la muestra.
    func testLasZonasCubrenCadaCampoDeLaMuestra() throws {
        let particulares = try XCTUnwrap(Catalogo.finalidad(id: "particulares"))
        for tipo in documentos {
            let muestra = GeneradorMuestras.generar(.documento(tipo))
            let zonas = Zonificador.zonasDocumento(tipo: tipo, finalidad: particulares, deteccion: muestra.deteccion)
            for campo in muestra.campos {
                XCTAssertTrue(
                    zonas.contains { $0.categoria == campo.categoria && $0.rect.contiene(campo.rect) },
                    "\(tipo): ninguna zona cubre \(campo.categoria) «\(campo.texto)»")
            }
            // Tras tapar, de las categorías tapadas no queda ni un píxel de tinta.
            let tapada = MotorTachado.aplicar(muestra.imagen, zonas: zonas)
            for campo in muestra.campos where campo.categoria != .nombre {
                let caja = campo.rect.cajaPixeles(ancho: tapada.ancho, alto: tapada.alto)
                XCTAssertEqual(Pixeles.maximoYVarianza(en: tapada, caja: caja).maximo, 0, "\(tipo) \(campo.categoria)")
            }
            // El nombre sigue a la vista con esta finalidad.
            if let nombre = muestra.rect(.nombre) {
                XCTAssertGreaterThan(Pixeles.maximoYVarianza(en: tapada, caja: nombre.cajaPixeles(ancho: tapada.ancho, alto: tapada.alto)).varianza, 100)
            }
        }
    }

    func testLaFotoDePruebaDaDosMatriculasYUnaCara() {
        let foto = GeneradorMuestras.generar(.foto)
        XCTAssertNil(foto.tipo)
        XCTAssertEqual(foto.caras.count, 1)
        let zonas = Zonificador.zonasFoto(deteccion: foto.deteccion)
        XCTAssertEqual(zonas.filter { $0.origen == .matricula && $0.activa }.count, 2)
        XCTAssertEqual(zonas.filter { $0.origen == .cara && $0.activa }.count, 1)
        XCTAssertEqual(zonas.filter { $0.origen == .ocr && !$0.activa }.count, 1)
        for campo in foto.campos where campo.texto == DatosMuestra.matriculaES || campo.texto == DatosMuestra.matriculaGB {
            XCTAssertTrue(zonas.contains { $0.origen == .matricula && $0.rect.contiene(campo.rect) })
        }
        XCTAssertEqual(GeneradorMuestras.generar(.foto, variante: .enMesa), foto, "la foto no tiene variante sobre la mesa")
    }

    func testVarianteSobreLaMesaSeEnderezaConSusEsquinas() async throws {
        let plana = GeneradorMuestras.generar(.documento(.dniAnverso))
        let mesa = GeneradorMuestras.generar(.documento(.dniAnverso), variante: .enMesa)
        XCTAssertEqual(mesa.imagen.ancho, 2000)
        XCTAssertEqual(mesa.imagen.alto, 1500)
        XCTAssertTrue(mesa.esquinas.valido)
        XCTAssertNotEqual(mesa.esquinas, .completo)
        XCTAssertEqual(mesa.campos, plana.campos)
        // Está girada: las esquinas superiores no están a la misma altura.
        XCTAssertGreaterThan(abs(mesa.esquinas.supIzq.y - mesa.esquinas.supDer.y), 0.05)
        let procesador = ProcesadorImagen(detector: DetectorSimulado(esquinas: mesa.esquinas))
        let detectadas = await procesador.esquinas(de: mesa.imagen)
        XCTAssertTrue(detectadas.detectadas)
        let recta = await procesador.enderezar(mesa.imagen, esquinas: detectadas.cuadrilatero)
        XCTAssertEqual(Double(recta.proporcion), 1.586, accuracy: 0.08)
        // El contenido vuelve a su sitio: el fondo del recuadro de la foto y la tinta del número.
        let foto = try XCTUnwrap(plana.rect(.foto))
        let esquina = recta.pixel(x: Int((foto.x + 0.02) * Double(recta.ancho)), y: Int((foto.y + 0.03) * Double(recta.alto)))
        XCTAssertEqual(Int(esquina.r), 201, accuracy: 14)
        XCTAssertEqual(Int(esquina.b), 218, accuracy: 14)
        let numero = try XCTUnwrap(plana.campos.first { $0.categoria == .numeroDocumento }).rect
        let cajaRecta = numero.cajaPixeles(ancho: recta.ancho, alto: recta.alto)
        let cajaPlana = numero.cajaPixeles(ancho: plana.imagen.ancho, alto: plana.imagen.alto)
        let tintaRecta = Pixeles.fraccionOscura(en: recta, caja: cajaRecta, umbral: 110)
        let tintaPlana = Pixeles.fraccionOscura(en: plana.imagen, caja: cajaPlana, umbral: 110)
        XCTAssertGreaterThan(tintaPlana, 0.1)
        XCTAssertEqual(tintaRecta, tintaPlana, accuracy: 0.08)
        // Sin esquinas detectadas: marco al 5 % y aviso.
        let sinDetector = ProcesadorImagen(detector: DetectorSimulado())
        let marco = await sinDetector.esquinas(de: mesa.imagen)
        XCTAssertFalse(marco.detectadas)
        XCTAssertEqual(marco.cuadrilatero, .marco(margen: 0.05))
        let girada = await sinDetector.girar90(plana.imagen)
        XCTAssertEqual(girada.alto, plana.imagen.ancho)
    }
}
#endif
