import ImageIO
import XCTest
@testable import Trasluz

/// Modelo de vista del flujo, con las muestras de la app (sin cámara, sin lectura de texto).
@MainActor
final class ModeloFlujoTests: XCTestCase {
    private func modeloEnEditor() async throws -> ModeloFlujo {
        Tipografia.registrar()
        let motor = MotorProvisional()
        let modelo = ModeloFlujo(modo: .documento, motor: motor)
        let muestra = try XCTUnwrap(motor.muestras().first { $0.id == "dni-anverso" })
        await modelo.usar(muestra: muestra)
        XCTAssertEqual(modelo.ruta, [.encuadre])
        await modelo.confirmarEncuadre()
        XCTAssertFalse(modelo.puedeContinuarParaQuien, "sin destinatario no se continúa")
        modelo.destinatario = "  Inmobiliaria Prueba "
        let alquiler = try XCTUnwrap(modelo.propositos.first { $0.id == "alquiler" })
        modelo.cambiar(proposito: alquiler)
        await modelo.confirmarParaQuien()
        XCTAssertEqual(modelo.ruta.last, .editor)
        return modelo
    }

    private func activa(_ modelo: ModeloFlujo, _ campo: ClaseCampo) -> Bool? {
        modelo.zonas.first { $0.campo == campo && $0.origen != .manual }?.activa
    }

    func testLaFinalidadDecideQueSeTapa() async throws {
        let modelo = try await modeloEnEditor()
        XCTAssertEqual(activa(modelo, .firma), true)
        XCTAssertEqual(activa(modelo, .can), true)
        XCTAssertEqual(activa(modelo, .numeroSoporte), true)
        XCTAssertEqual(activa(modelo, .numeroDocumento), false, "el número queda a la vista por defecto")
        XCTAssertEqual(activa(modelo, .nombre), false)
        XCTAssertTrue(modelo.textoMarca.contains("Inmobiliaria Prueba"))
        XCTAssertTrue(modelo.textoMarca.contains(modelo.codigo))
    }

    func testDeshacerYRehacer() async throws {
        let modelo = try await modeloEnEditor()
        let firma = try XCTUnwrap(modelo.zonas.first { $0.campo == .firma })
        XCTAssertFalse(modelo.puedeDeshacer)
        modelo.alternar(firma.id)
        XCTAssertEqual(activa(modelo, .firma), false)
        XCTAssertTrue(modelo.puedeDeshacer)
        modelo.deshacer()
        XCTAssertEqual(activa(modelo, .firma), true)
        XCTAssertTrue(modelo.puedeRehacer)
        modelo.rehacer()
        XCTAssertEqual(activa(modelo, .firma), false)
    }

    func testCambiarDeFinalidadConservaLasZonasManuales() async throws {
        let modelo = try await modeloEnEditor()
        modelo.anadirZona()
        let manual = try XCTUnwrap(modelo.zonas.first { $0.origen == .manual })
        let banco = try XCTUnwrap(modelo.propositos.first { $0.id == "banco" })
        modelo.cambiar(proposito: banco)
        XCTAssertEqual(activa(modelo, .firma), false, "copia completa: no se tapa nada de la plantilla")
        XCTAssertEqual(modelo.zonas.first { $0.id == manual.id }?.activa, true, "la zona manual sigue tapada")
        modelo.eliminar(manual.id)
        XCTAssertNil(modelo.zonas.first { $0.id == manual.id })
        let firma = try XCTUnwrap(modelo.zonas.first { $0.campo == .firma })
        modelo.eliminar(firma.id)
        XCTAssertNotNil(modelo.zonas.first { $0.id == firma.id }, "solo se eliminan las zonas manuales")
    }

    func testLasZonasNoSeSalenDeLaImagen() async throws {
        let modelo = try await modeloEnEditor()
        let firma = try XCTUnwrap(modelo.zonas.first { $0.campo == .firma })
        modelo.ajustar(firma.id, rect: Rect01(x: 0.9, y: -0.5, ancho: 0.4, alto: 0.2))
        let movida = try XCTUnwrap(modelo.zonas.first { $0.id == firma.id }).rect
        XCTAssertGreaterThanOrEqual(movida.x, 0)
        XCTAssertGreaterThanOrEqual(movida.y, 0)
        XCTAssertLessThanOrEqual(movida.x + movida.ancho, 1.000001)
        XCTAssertLessThanOrEqual(movida.y + movida.alto, 1.000001)
    }

    func testCerrarBorraLosTemporales() async throws {
        let modelo = try await modeloEnEditor()
        let motor = MotorProvisional()
        let imagen = try XCTUnwrap(modelo.trabajo?.imagen)
        let compuesta = await motor.componer(imagen, zonas: modelo.zonas, marca: modelo.datosMarca, grises: false)
        let urls = try await motor.exportar(paginas: [compuesta], formato: .jpeg, ladoMayor: 1600)
        let primera = try XCTUnwrap(urls.first)
        XCTAssertTrue(FileManager.default.fileExists(atPath: primera.path))
        modelo.cerrar()
        XCTAssertFalse(FileManager.default.fileExists(atPath: MotorProvisional.carpetaTemporal().path))
        XCTAssertNil(modelo.trabajo)
    }

    /// El archivo exportado no lleva metadatos y las zonas tapadas son negras de verdad.
    func testLaSalidaNoLlevaMetadatosYElTachadoEsReal() async throws {
        let modelo = try await modeloEnEditor()
        let motor = MotorProvisional()
        let imagen = try XCTUnwrap(modelo.trabajo?.imagen)
        let compuesta = await motor.componer(imagen, zonas: modelo.zonas, marca: nil, grises: false)
        let urls = try await motor.exportar(paginas: [compuesta], formato: .jpeg, ladoMayor: 2000)
        let url = try XCTUnwrap(urls.first)
        defer { motor.limpiarTemporales() }
        let origen = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        XCTAssertEqual(CGImageSourceGetCount(origen), 1)
        let propiedades = CGImageSourceCopyPropertiesAtIndex(origen, 0, nil) as? [CFString: Any] ?? [:]
        XCTAssertNil(propiedades[kCGImagePropertyGPSDictionary])
        XCTAssertNil(propiedades[kCGImagePropertyIPTCDictionary])
        XCTAssertNil((propiedades[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFModel])

        let salida = try XCTUnwrap(CGImageSourceCreateImageAtIndex(origen, 0, nil))
        let firma = try XCTUnwrap(modelo.zonas.first { $0.campo == .firma && $0.activa })
        let ancho = salida.width, alto = salida.height
        let contexto = try XCTUnwrap(MotorProvisional.lienzo(CGSize(width: ancho, height: alto)))
        contexto.draw(salida, in: CGRect(x: 0, y: 0, width: ancho, height: alto))
        let datos = try XCTUnwrap(contexto.data).assumingMemoryBound(to: UInt8.self)
        let x = Int((firma.rect.x + firma.rect.ancho / 2) * Double(ancho))
        let y = Int((firma.rect.y + firma.rect.alto / 2) * Double(alto))
        let posicion = y * contexto.bytesPerRow + x * 4
        XCTAssertLessThan(Int(datos[posicion]) + Int(datos[posicion + 1]) + Int(datos[posicion + 2]), 36, "el centro de la firma es negro")
    }
}

private struct AutenticadorFijo: Autenticador {
    let respuesta: Bool
    func autenticar(motivo: String) async -> Bool { respuesta }
}

@MainActor
final class BloqueoTests: XCTestCase {
    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: Prefs.Clave.bloqueo)
        super.tearDown()
    }

    func testElRegistroSeBloqueaYSeDesbloquea() async {
        UserDefaults.standard.set(true, forKey: Prefs.Clave.bloqueo)
        let denegado = EstadoApp(motor: MotorProvisional(), autenticador: AutenticadorFijo(respuesta: false))
        XCTAssertTrue(denegado.registroBloqueado)
        await denegado.desbloquear()
        XCTAssertTrue(denegado.registroBloqueado, "sin autenticación sigue bloqueado")

        let concedido = EstadoApp(motor: MotorProvisional(), autenticador: AutenticadorFijo(respuesta: true))
        await concedido.desbloquear()
        XCTAssertFalse(concedido.registroBloqueado)
        concedido.bloquear()
        XCTAssertTrue(concedido.registroBloqueado)

        UserDefaults.standard.set(false, forKey: Prefs.Clave.bloqueo)
        XCTAssertFalse(denegado.registroBloqueado, "sin bloqueo activado el registro está abierto")
    }
}
