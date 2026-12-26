import ImageIO
import Nucleo
import UIKit
import XCTest
@testable import Trasluz

/// Modelo de vista del flujo, con las muestras de la app (sin cámara, sin lectura de texto).
@MainActor
final class ModeloFlujoTests: XCTestCase {
    private func modeloEnEditor() async throws -> ModeloFlujo {
        let motor = MotorNucleo()
        let modelo = ModeloFlujo(modo: .documento, motor: motor)
        let muestra = try XCTUnwrap(motor.muestras().first { $0.id == "documento.dniAnverso" })
        let abierta = await modelo.usar(muestra: muestra)
        XCTAssertTrue(abierta)
        await modelo.preparar()
        XCTAssertNotNil(modelo.trabajo, "las muestras ya vienen enderezadas")
        XCTAssertEqual(modelo.clase, .dniAnverso)
        XCTAssertFalse(modelo.puedeRevisar, "sin destinatario no se continúa")
        modelo.destinatario = "  Inmobiliaria Prueba "
        let alquiler = try XCTUnwrap(modelo.propositos.first { $0.id == "alquiler" })
        modelo.cambiar(proposito: alquiler)
        XCTAssertTrue(modelo.puedeRevisar)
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
        let motor = MotorNucleo()
        let carga = try XCTUnwrap(modelo.trabajo)
        let pagina = PaginaCopia(carga: carga, zonas: modelo.zonas, marca: modelo.datosMarca, grises: false)
        let urls = try await motor.exportar(paginas: [pagina], formato: .jpeg, ladoMayor: 1600)
        let primera = try XCTUnwrap(urls.first)
        XCTAssertTrue(FileManager.default.fileExists(atPath: primera.path))
        modelo.cerrar()
        XCTAssertFalse(FileManager.default.fileExists(atPath: Temporales.raiz.path))
        XCTAssertNil(modelo.trabajo)
    }

    /// El archivo exportado no lleva metadatos y las zonas tapadas son negras de verdad.
    func testLaSalidaNoLlevaMetadatosYElTachadoEsReal() async throws {
        let modelo = try await modeloEnEditor()
        let motor = MotorNucleo()
        let carga = try XCTUnwrap(modelo.trabajo)
        let pagina = PaginaCopia(carga: carga, zonas: modelo.zonas, marca: nil, grises: false)
        let urls = try await motor.exportar(paginas: [pagina], formato: .jpeg, ladoMayor: 2000)
        let url = try XCTUnwrap(urls.first)
        defer { motor.limpiarTemporales() }
        let origen = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        XCTAssertEqual(CGImageSourceGetCount(origen), 1)
        let propiedades = CGImageSourceCopyPropertiesAtIndex(origen, 0, nil) as? [CFString: Any] ?? [:]
        XCTAssertNil(propiedades[kCGImagePropertyGPSDictionary])
        XCTAssertNil(propiedades[kCGImagePropertyIPTCDictionary])
        XCTAssertNil((propiedades[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFModel])

        let salida = try Cargador.cargar(url: url).imagen
        let firma = try XCTUnwrap(modelo.zonas.first { $0.campo == .firma && $0.activa })
        let centro = salida.pixel(x: Int((firma.rect.x + firma.rect.ancho / 2) * Double(salida.ancho)),
                                  y: Int((firma.rect.y + firma.rect.alto / 2) * Double(salida.alto)))
        XCTAssertLessThan(Int(centro.r) + Int(centro.g) + Int(centro.b), 36, "el centro de la firma es negro")
    }

    /// Dos caras, JPEG y PDF, con Vision: el informe del núcleo da la copia por buena.
    func testDosCarasEnJPEGyPDFPasanLaComprobacion() async throws {
        let modelo = try await modeloEnEditor()
        await modelo.comprobar()
        let primero = try XCTUnwrap(modelo.informe)
        XCTAssertTrue(primero.aprobado, "\(primero)")
        XCTAssertEqual(primero.marcaPresente, true)
        XCTAssertEqual(primero.zonasVerificadas, 4, "firma, CAN y los dos números de soporte")
        XCTAssertEqual(primero.porRevisar, [.firma], "la firma no se puede leer: sigue sin confirmar")
        XCTAssertFalse(modelo.puedeSalir, "sin mirar la copia no se comparte")
        modelo.anadirOtraCara()
        XCTAssertFalse(modelo.haySegundaCara)
        modelo.revisada = true
        XCTAssertTrue(modelo.puedeSalir)
        modelo.anadirOtraCara()
        XCTAssertTrue(modelo.haySegundaCara)
        let reverso = try XCTUnwrap(modelo.motor.muestras().first { $0.id == "documento.dniReverso" })
        await modelo.usar(muestra: reverso)
        await modelo.preparar()
        XCTAssertEqual(modelo.clase, .dniReverso)
        await modelo.comprobar()
        XCTAssertEqual(modelo.archivos.count, 2)
        let segundo = try XCTUnwrap(modelo.informe)
        XCTAssertTrue(segundo.aprobado, "\(segundo)")
        XCTAssertFalse(modelo.puedeSalir, "la segunda cara también hay que mirarla")
        XCTAssertEqual(segundo.zonasVerificadas, 7, "cuenta las zonas de las dos caras")
        await modelo.cambiar(formato: .pdf)
        XCTAssertEqual(modelo.archivos.map { $0.pathExtension }, ["pdf"])
        let pdf = try XCTUnwrap(modelo.informe)
        XCTAssertTrue(pdf.aprobado, "\(pdf)")
        modelo.cerrar()
        XCTAssertTrue(Temporales.vacio())
    }

    func testMoverUnaZonaLaDaPorColocada() async throws {
        let modelo = try await modeloEnEditor()
        let firma = try XCTUnwrap(modelo.zonas.first { $0.campo == .firma })
        XCTAssertEqual(firma.posicion, .aproximada)
        XCTAssertEqual(modelo.zonas.first { $0.campo == .can }?.posicion, .encontrada)
        modelo.ajustar(firma.id, rect: firma.rect)
        XCTAssertEqual(modelo.zonas.first { $0.id == firma.id }?.posicion, .aMano)
    }

    /// Una foto torcida: se endereza sola y el tipo sale de lo que se lee en ella.
    func testUnaFotoDelReversoSeEnderezaYSeReconoce() async throws {
        let motor = MotorNucleo()
        let mesa = GeneradorMuestras.generar(.documento(.dniReverso), variante: .enMesa)
        let modelo = ModeloFlujo(modo: .documento, motor: motor)
        await modelo.usar(datos: try Exportador.jpeg(mesa.imagen))
        await modelo.preparar()
        guard let recta = modelo.trabajo?.imagen else { throw XCTSkip("Vision no encontró el borde en este simulador") }
        XCTAssertEqual(Double(recta.width) / Double(recta.height), 1.586, accuracy: 0.12)
        if modelo.zonas.contains(where: { $0.campo == .mrz && $0.posicion == .encontrada }) { XCTAssertEqual(modelo.clase, .dniReverso) }
    }

    func testCambiarElTipoAManoRehaceLasZonas() async throws {
        let modelo = try await modeloEnEditor()
        await modelo.cambiar(clase: .pasaporteES)
        XCTAssertEqual(modelo.clase, .pasaporteES)
        XCTAssertTrue(modelo.zonas.contains { $0.campo == .mrz })
        XCTAssertTrue(modelo.encajeDudoso, "un DNI no tiene la forma de un pasaporte")
    }

    func testCopiaCompletaSinZonasNoPideRevision() async throws {
        let modelo = try await modeloEnEditor()
        XCTAssertTrue(modelo.requiereRevision)
        modelo.cambiar(proposito: try XCTUnwrap(modelo.propositos.first { $0.id == "banco" }))
        XCTAssertFalse(modelo.requiereRevision)
        modelo.anadirZona()
        XCTAssertTrue(modelo.requiereRevision)
    }

    func testLaCortinaTapaLaAppAlDejarDeEstarActiva() {
        let cortina = Cortina.compartida
        cortina.vigilar()
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        XCTAssertEqual(cortina.ventana?.isHidden, false)
        XCTAssertGreaterThan(cortina.ventana?.windowLevel.rawValue ?? 0, UIWindow.Level.alert.rawValue)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        XCTAssertNil(cortina.ventana)
    }

    /// Memoria al preparar una foto de 48 MP como lo hace la extensión (límite de iOS: unos 120 MB).
    /// El simulador no aplica el límite: esto mide, no garantiza lo que hará un iPhone.
    func testMemoriaConUnaFotoDe48MP() async throws {
        let datos = try autoreleasepool { () throws -> Data in
            let contexto = try XCTUnwrap(CGContext(data: nil, width: 8064, height: 6048, bitsPerComponent: 8, bytesPerRow: 0,
                                                   space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            for i in 0..<400 {
                contexto.setFillColor(red: Double(i % 7) / 7, green: Double(i % 11) / 11, blue: Double(i % 13) / 13, alpha: 1)
                contexto.fill(CGRect(x: (i * 397) % 8064, y: (i * 211) % 6048, width: 600, height: 400))
            }
            let salida = NSMutableData()
            let destino = try XCTUnwrap(CGImageDestinationCreateWithData(salida, "public.jpeg" as CFString, 1, nil))
            CGImageDestinationAddImage(destino, try XCTUnwrap(contexto.makeImage()), nil)
            XCTAssertTrue(CGImageDestinationFinalize(destino))
            return salida as Data
        }
        let base = Memoria.huella()
        let sonda = Memoria()
        sonda.empezar()
        let motor = MotorNucleo(ladoDeTrabajo: 2000)
        let entrada = try await motor.cargar(datos: datos, esPDF: false)
        let caras = await motor.caras(en: entrada)
        _ = try await motor.exportar(paginas: [PaginaCopia(carga: entrada, zonas: caras, marca: nil, grises: false)], formato: .jpeg, ladoMayor: 2000)
        let maximo = sonda.parar()
        motor.limpiarTemporales()
        print("SONDA_VISION memoria-48MP base=\(base / 1_048_576)MB maximo=\(maximo / 1_048_576)MB aumento=\((maximo - base) / 1_048_576)MB")
        XCTAssertEqual(max(entrada.imagen.width, entrada.imagen.height), 2000)
    }

    /// La interfaz tiene texto propio para cada finalidad del catálogo y nombre para cada campo.
    func testLaInterfazCubreElCatalogoDelNucleo() {
        for finalidad in Catalogo.finalidades { XCTAssertNotNil(TextosProposito.de(finalidad.id).nombre, finalidad.id) }
        for finalidad in Catalogo.finalidades {
            XCTAssertEqual(TextosProposito.de(finalidad.id).aviso == nil, finalidad.claveAviso == nil, finalidad.id)
        }
        XCTAssertEqual(Set(CategoriaCampo.allCases.map(\.rawValue)), Set(ClaseCampo.allCases.map(\.rawValue)))
        XCTAssertEqual(Set(TipoDocumento.allCases.map(\.rawValue)), Set(ClaseDocumento.allCases.map(\.rawValue)))
        XCTAssertEqual(MotorNucleo().muestras().count, 9)
        XCTAssertTrue(MotorNucleo().muestras().contains { $0.esFoto })
    }
}

/// Muestrea la memoria del proceso mientras dura una operación.
private final class Memoria: @unchecked Sendable {
    private let cerrojo = NSLock()
    private var maximo = 0
    private var activa = true

    static func huella() -> Int {
        var datos = task_vm_info_data_t()
        var cuenta = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let r = withUnsafeMutablePointer(to: &datos) { puntero in
            puntero.withMemoryRebound(to: integer_t.self, capacity: Int(cuenta)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &cuenta)
            }
        }
        return r == KERN_SUCCESS ? Int(datos.phys_footprint) : 0
    }

    func empezar() {
        Thread.detachNewThread { [self] in
            while cerrojo.withLock({ activa }) {
                let ahora = Self.huella()
                cerrojo.withLock { maximo = max(maximo, ahora) }
                usleep(2000)
            }
        }
    }

    func parar() -> Int {
        cerrojo.withLock {
            activa = false
            return maximo
        }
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
        let denegado = EstadoApp(motor: MotorNucleo(), autenticador: AutenticadorFijo(respuesta: false))
        XCTAssertTrue(denegado.registroBloqueado)
        await denegado.desbloquear()
        XCTAssertTrue(denegado.registroBloqueado, "sin autenticación sigue bloqueado")

        let concedido = EstadoApp(motor: MotorNucleo(), autenticador: AutenticadorFijo(respuesta: true))
        await concedido.desbloquear()
        XCTAssertFalse(concedido.registroBloqueado)
        concedido.bloquear()
        XCTAssertTrue(concedido.registroBloqueado)

        UserDefaults.standard.set(false, forKey: Prefs.Clave.bloqueo)
        XCTAssertFalse(denegado.registroBloqueado, "sin bloqueo activado el registro está abierto")
    }

    /// Abrir la app con `-registro.bloqueo NO` no puede quitar el bloqueo guardado.
    func testUnArgumentoDeArranqueNoQuitaElBloqueo() {
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: Prefs.Clave.bloqueo)
        let previos = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(
            previos.merging([Prefs.Clave.bloqueo: "NO"]) { _, nuevo in nuevo },
            forName: UserDefaults.argumentDomain
        )
        defer { defaults.setVolatileDomain(previos, forName: UserDefaults.argumentDomain) }
        XCTAssertFalse(defaults.bool(forKey: Prefs.Clave.bloqueo), "el argumento sí tapa la lectura normal")
        XCTAssertTrue(Prefs.bloqueo)
    }
}
