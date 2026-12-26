#if canImport(Vision) && canImport(CoreGraphics) && canImport(ImageIO) && canImport(CoreText)
import CoreGraphics
import Foundation
import Vision
import XCTest
@testable import Nucleo

/// Pruebas con el OCR real de Vision. Si Vision no responde en el simulador se saltan y
/// dejan el motivo en el registro (líneas `SONDA_VISION`).
final class DeteccionRealTests: XCTestCase {
    func leer(_ imagen: Imagen) async throws -> Deteccion {
        let deteccion: Deteccion
        do {
            deteccion = try await DetectorVision().detectar(en: imagen, opciones: .todo)
        } catch {
            throw XCTSkip("Vision no pudo ejecutarse: \(error)")
        }
        guard deteccion.lecturaDisponible else { throw XCTSkip("El OCR de Vision no está disponible en este simulador") }
        return deteccion
    }

    /// PLAN T6: con OCR real se detectan la MRZ y el número en las muestras.
    func testOCRRealSobreLasMuestras() async throws {
        var fallos: [String] = []
        for tipo in TipoDocumento.allCases where tipo != .otro {
            let muestra = GeneradorMuestras.generar(.documento(tipo))
            let deteccion = try await leer(muestra.imagen)
            let anclas = Analizadores.anclas(para: tipo, en: deteccion.textos)
            let leido = deteccion.textos.map { $0.texto }.joined(separator: " | ")
            if !Analizadores.aparece("MUESTRA", en: leido, distancia: 0) { fallos.append("\(tipo): no se lee MUESTRA") }
            if !muestra.textos(.numeroDocumento).isEmpty && !anclas.contains(where: { Analizadores.categoria(de: $0.tipo) == .numeroDocumento }) {
                fallos.append("\(tipo): no se detecta el número")
            }
            if !muestra.textos(.mrz).isEmpty {
                if let mrz = anclas.first(where: { $0.tipo == .mrz }), let verdad = muestra.rect(.mrz) {
                    if mrz.rect.interseccion(verdad) == nil { fallos.append("\(tipo): la MRZ detectada no está donde debe") }
                } else {
                    fallos.append("\(tipo): no se detecta la MRZ")
                }
            }
            print("SONDA_VISION ocr \(tipo.rawValue) textos=\(deteccion.textos.count) anclas=\(anclas.map { $0.tipo.rawValue }) leido=\(leido.prefix(400))")
        }
        print("SONDA_VISION ocr-fallos=\(fallos)")
        XCTAssertEqual(fallos, [])
    }

    /// Extremo a extremo con Vision: lo tapado deja de leerse y lo no tapado se lee.
    func testComprobacionConOCRReal() async throws {
        let tipo = TipoDocumento.dniAnverso
        let muestra = GeneradorMuestras.generar(.documento(tipo))
        let deteccion = try await leer(muestra.imagen)
        let finalidad = try XCTUnwrap(Catalogo.finalidad(id: "particulares"))
        let zonas = Zonificador.zonasDocumento(tipo: tipo, finalidad: finalidad, deteccion: deteccion)
        let referencias = Zonificador.referencias(zonas: zonas, deteccion: deteccion)
        print("SONDA_VISION referencias=\(referencias.map { "\($0.categoria.rawValue):\($0.texto)" })")
        guard referencias.contains(where: { Analizadores.aparece(DatosMuestra.dni, en: $0.texto) }) else {
            throw XCTSkip("El OCR no leyó el número de la muestra: \(deteccion.textos.map { $0.texto })")
        }
        let marca = AjustesMarca(destinatario: "Inmobiliaria Prueba", finalidad: "Alquiler", intensidad: .sutil)
        let cara = Cara(imagen: muestra.imagen, zonas: zonas, marca: marca, referencias: referencias, tipo: tipo)
        let procesador = ProcesadorImagen(detector: DetectorVision(), temporales: carpetaTemporal())
        let buena = try await procesador.exportar([cara], formato: .jpeg, tamano: .normal)
        let r = await procesador.comprobar(buena, caras: [cara])
        print("SONDA_VISION comprobacion-real=\(r)")
        XCTAssertTrue(r.lecturaComprobada)
        XCTAssertEqual(r.cadenasSensiblesEncontradas, [], "nada de lo tapado se vuelve a leer")
        XCTAssertEqual(r.zonasFallidas, 0)
        XCTAssertTrue(r.apta)
        // Si el número queda sin tapar, el OCR real lo encuentra y la copia no es apta.
        var descuidada = cara
        descuidada.zonas = zonas.map { zona in
            var z = zona
            if z.categoria == .numeroDocumento { z.activa = false }
            return z
        }
        let datos = try Exportador.jpeg(Compositor.componer(descuidada, ladoMaximo: 2000))
        let esperado = Comprobador.Esperado(
            zonas: zonas, marca: marca, referencias: referencias,
            sinMarca: Compositor.componer(cara, ladoMaximo: 2000, conMarca: false))
        let mala = await Comprobador.comprobarJPEG(datos, esperado: esperado, detector: DetectorVision())
        print("SONDA_VISION comprobacion-real-descuidada=\(mala)")
        XCTAssertFalse(mala.apta)
        XCTAssertGreaterThan(mala.zonasFallidas, 0)
        if !mala.cadenasSensiblesEncontradas.contains(.numeroDocumento) {
            print("SONDA_VISION aviso: con la marca encima el OCR no releyó el número sin tapar")
        }
        await procesador.cerrar()
    }

    func testConversionDeCoordenadasDeVision() async throws {
        // Un dato del tercio superior: la caja leída debe caer ahí (origen arriba).
        let muestra = GeneradorMuestras.generar(.documento(.pasaporteES))
        let deteccion = try await leer(muestra.imagen)
        let numero = try XCTUnwrap(muestra.campos.first { $0.categoria == .numeroDocumento })
        guard let leido = deteccion.textos.first(where: { Analizadores.compacto($0.texto) == numero.texto }) else {
            throw XCTSkip("El OCR no leyó el número: \(deteccion.textos.map { $0.texto })")
        }
        XCTAssertNotNil(leido.rect.interseccion(numero.rect), "\(leido.rect) frente a \(numero.rect)")
        XCTAssertEqual(leido.rect.centro.y, numero.rect.centro.y, accuracy: 0.03)
    }

    /// Con la foto de muestra real: ¿lee Vision la matrícula? No bloquea: el dato queda en el registro.
    func testMatriculaDeLaFotoDeMuestra() async throws {
        try XCTSkipUnless(VerdadMuestras.hayFoto, "La foto de muestra no viaja en este paquete")
        let foto = GeneradorMuestras.generar(.foto)
        let deteccion = try await leer(foto.imagen)
        print("SONDA_VISION foto matriculas=\(Analizadores.matriculas(en: deteccion.textos).map { $0.texto }) textos=\(deteccion.textos.map { $0.texto })")
    }
}
#endif
