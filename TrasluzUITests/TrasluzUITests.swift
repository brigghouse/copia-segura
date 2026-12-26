import XCTest

/// Pruebas de interfaz del flujo principal. No tocan la cámara ni la fototeca: usan las muestras
/// de la app y una imagen ficticia que viaja en los recursos de este paquete de pruebas.
final class TrasluzUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    @MainActor
    private func lanzar(_ extra: [String] = [], conImagen: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-pruebasInterfaz", "-reiniciar", "-AppleLanguages", "(es)", "-AppleLocale", "es_ES"] + extra
        if conImagen, let url = Bundle(for: TrasluzUITests.self).url(forResource: "muestra-dni", withExtension: "jpg") {
            app.launchEnvironment["TRASLUZ_IMAGEN_PRUEBA"] = url.path
            if let datos = try? Data(contentsOf: url) {
                app.launchEnvironment["TRASLUZ_IMAGEN_PRUEBA_B64"] = datos.base64EncodedString()
            }
        }
        app.launch()
        return app
    }

    @MainActor
    private func elemento(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor
    private func pulsar(_ app: XCUIApplication, _ id: String, espera: TimeInterval = 30, file: StaticString = #filePath, line: UInt = #line) {
        let boton = elemento(app, id)
        XCTAssertTrue(boton.waitForExistence(timeout: espera), "no aparece \(id)", file: file, line: line)
        var intentos = 0
        while !boton.isHittable, intentos < 5 {
            app.swipeUp()
            intentos += 1
        }
        boton.tap()
    }

    /// Guarda la pantalla en el resultado aunque la prueba pase; el CI las publica aparte.
    @MainActor
    private func captura(_ nombre: String) {
        let adjunto = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        adjunto.name = nombre
        adjunto.lifetime = .keepAlways
        add(adjunto)
    }

    /// Marca «la he mirado» en la pantalla de envío.
    @MainActor
    private func darPorRevisada(_ app: XCUIApplication) {
        let compartir = app.buttons["envio.compartir"]
        XCTAssertTrue(compartir.waitForExistence(timeout: 60))
        XCTAssertFalse(compartir.isEnabled, "sin mirar la copia no se puede compartir")
        let marca = app.switches["envio.revisada"].firstMatch
        XCTAssertTrue(marca.waitForExistence(timeout: 10))
        var intentos = 0
        while !marca.isHittable, intentos < 5 { app.swipeUp(); intentos += 1 }
        // El interruptor está en el extremo derecho de la fila. Con el simulador recién arrancado, la
        // lista puede moverse mientras llega el informe y el toque se pierde: se repite si no ha entrado.
        for _ in 0..<4 where marca.value as? String != "1" {
            marca.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            sleep(2)
        }
        esperarActivo(compartir, 10)
    }

    @MainActor
    private func esperarActivo(_ elemento: XCUIElement, _ segundos: TimeInterval) {
        let activo = NSPredicate(format: "exists == true AND enabled == true")
        let espera = XCTNSPredicateExpectation(predicate: activo, object: elemento)
        XCTAssertEqual(XCTWaiter().wait(for: [espera], timeout: segundos), .completed, "no se activa \(elemento)")
    }

    /// Escribe el destinatario y cierra el teclado.
    @MainActor
    private func escribirDestinatario(_ app: XCUIApplication, _ texto: String, capturando nombre: String? = nil) {
        let campo = app.textFields["marca.destinatario"]
        XCTAssertTrue(campo.waitForExistence(timeout: 60))
        var intentos = 0
        while !campo.isHittable, intentos < 5 { app.swipeUp(); intentos += 1 }
        campo.tap()
        campo.typeText(texto)
        if let nombre { captura(nombre) }
        campo.typeText("\n")
    }

    /// La app arranca en Inicio: dos maneras de empezar, el ejemplo y los ajustes.
    @MainActor
    func testInicioVisible() {
        let app = lanzar()
        XCTAssertTrue(app.buttons["inicio.documento"].waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["inicio.foto"].exists)
        XCTAssertTrue(elemento(app, "inicio.ejemplo").waitForExistence(timeout: 30))
        sleep(3)
        captura("01-inicio")
        pulsar(app, "inicio.ajustes")
        XCTAssertTrue(elemento(app, "ajustes.region").waitForExistence(timeout: 30))
        captura("02-ajustes")
        pulsar(app, "ajustes.ayuda")
        sleep(1)
        captura("03-ayuda")
        app.navigationBars["Ayuda y fuentes"].buttons.firstMatch.tap()
        pulsar(app, "ajustes.licencias")
        sleep(1)
        captura("04-licencias")
    }

    /// Documento completo con la muestra de la app: editor, revisión y registro.
    @MainActor
    func testFlujoDocumentoConMuestra() {
        let app = lanzar()
        pulsar(app, "inicio.documento", espera: 60)
        XCTAssertTrue(elemento(app, "muestra.documento.dniAnverso").waitForExistence(timeout: 30))
        sleep(2)
        captura("10-origen")
        pulsar(app, "muestra.documento.dniAnverso")

        let comprobar = app.buttons["editor.comprobar"]
        XCTAssertTrue(app.textFields["marca.destinatario"].waitForExistence(timeout: 60))
        sleep(1)
        XCTAssertFalse(comprobar.isEnabled, "sin destinatario no se puede continuar")
        captura("11-editor-vacio")
        escribirDestinatario(app, "Inmobiliaria Prueba", capturando: "12-editor-teclado")
        esperarActivo(comprobar, 120)
        captura("13-editor")
        let firma = elemento(app, "zona.firma")
        XCTAssertTrue(firma.waitForExistence(timeout: 10))
        XCTAssertTrue(firma.label.contains("tapado"), "la finalidad «alquiler» tapa la firma: \(firma.label)")
        XCTAssertTrue(elemento(app, "zona.nombre").label.contains("a la vista"))
        app.swipeUp()
        captura("14-editor-datos")
        app.swipeUp()
        app.swipeUp()
        let texto = elemento(app, "marca.texto")
        XCTAssertTrue(texto.waitForExistence(timeout: 10))
        XCTAssertTrue(texto.label.contains("Inmobiliaria Prueba"))
        captura("15-editor-marca")
        comprobar.tap()

        XCTAssertTrue(app.buttons["envio.compartir"].waitForExistence(timeout: 180))
        XCTAssertTrue(elemento(app, "envio.revisada").waitForExistence(timeout: 180), "la comprobación debería pasar")
        sleep(1)
        captura("20-revisar")
        darPorRevisada(app)
        captura("21-revisar-mirada")
        app.swipeUp()
        XCTAssertTrue(elemento(app, "informe.revisar").exists, "la firma sale de la plantilla: hay que decirlo")
        XCTAssertTrue(elemento(app, "informe.marca").exists)
        captura("22-revisar-informe")
        app.swipeUp()
        captura("23-revisar-final")
        app.buttons["envio.compartir"].tap()

        // De vuelta en Inicio, la copia aparece apuntada.
        let apuntada = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Inmobiliaria Prueba")).firstMatch
        XCTAssertTrue(apuntada.waitForExistence(timeout: 30))
        sleep(1)
        captura("30-inicio-con-copias")
        apuntada.tap()
        XCTAssertTrue(elemento(app, "detalle.marcar").waitForExistence(timeout: 10))
        sleep(1)
        captura("31-detalle")
    }

    /// En inglés, en oscuro y con letra grande: para mirarlas, no solo pasarlas.
    @MainActor
    func testPantallasEnInglesConLetraGrande() {
        let app = lanzarEnIngles(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"])
        recorrerEnIngles(app, "50-grande")
    }

    /// En inglés, en oscuro y con la letra de fábrica.
    @MainActor
    func testPantallasEnInglesEnOscuro() {
        let app = lanzarEnIngles([])
        recorrerEnIngles(app, "40-oscuro")
    }

    @MainActor
    private func lanzarEnIngles(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-pruebasInterfaz", "-reiniciar", "-oscuro", "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB"] + extra
        app.launch()
        return app
    }

    @MainActor
    private func recorrerEnIngles(_ app: XCUIApplication, _ prefijo: String) {
        XCTAssertTrue(app.buttons["inicio.documento"].waitForExistence(timeout: 60))
        sleep(3)
        captura(prefijo + "-a-inicio")
        pulsar(app, "inicio.documento")
        sleep(2)
        captura(prefijo + "-b-origen")
        pulsar(app, "muestra.documento.pasaporteGB")
        escribirDestinatario(app, "Test Lettings", capturando: prefijo + "-c-teclado")
        let comprobar = app.buttons["editor.comprobar"]
        esperarActivo(comprobar, 120)
        captura(prefijo + "-d-editor")
        app.swipeUp()
        captura(prefijo + "-e-datos")
        comprobar.tap()
        XCTAssertTrue(elemento(app, "envio.revisada").waitForExistence(timeout: 180))
        sleep(1)
        captura(prefijo + "-f-revisar")
        darPorRevisada(app)
        app.swipeUp()
        captura(prefijo + "-g-informe")
        app.buttons["envio.compartir"].tap()
        let apuntada = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Test Lettings")).firstMatch
        XCTAssertTrue(apuntada.waitForExistence(timeout: 30))
        sleep(1)
        captura(prefijo + "-h-copias")
        var intentos = 0
        while !apuntada.isHittable, intentos < 5 { app.swipeUp(); intentos += 1 }
        apuntada.tap()
        sleep(1)
        captura(prefijo + "-i-detalle")
    }

    // MARK: Capturas para la ficha de la App Store

    /// Solo corren en el flujo manual `capturas`, que define CAPTURAS_TIENDA; en el `ci` normal se
    /// saltan para no gastar Mac. Usan las muestras de la app: ningún dato es de nadie.
    private func soloParaLaTienda() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["CAPTURAS_TIENDA"] == "1", "Solo en el flujo capturas")
    }

    @MainActor
    func testTiendaEspanol() throws {
        try soloParaLaTienda()
        capturasDeTienda("tienda-es", idioma: "es", region: "es_ES", muestra: "dniAnverso", destinatario: "Inmobiliaria Prueba")
    }

    @MainActor
    func testTiendaIngles() throws {
        try soloParaLaTienda()
        capturasDeTienda("tienda-en", idioma: "en-GB", region: "en_GB", muestra: "pasaporteGB", destinatario: "Sample Lettings")
    }

    @MainActor
    private func capturasDeTienda(_ prefijo: String, idioma: String, region: String, muestra: String, destinatario texto: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-pruebasInterfaz", "-reiniciar", "-AppleLanguages", "(\(idioma))", "-AppleLocale", region]
        app.launch()
        XCTAssertTrue(app.buttons["inicio.documento"].waitForExistence(timeout: 60))
        sleep(4)
        captura(prefijo + "-5-inicio")
        pulsar(app, "inicio.documento", espera: 60)
        pulsar(app, "muestra.documento.\(muestra)")
        escribirDestinatario(app, texto)
        let comprobar = app.buttons["editor.comprobar"]
        esperarActivo(comprobar, 120)
        sleep(1)
        captura(prefijo + "-1-editor")
        comprobar.tap()
        XCTAssertTrue(elemento(app, "envio.revisada").waitForExistence(timeout: 180))
        darPorRevisada(app)
        sleep(1)
        captura(prefijo + "-2-revisar")
        app.buttons["envio.compartir"].tap()
        XCTAssertTrue(app.buttons["inicio.foto"].waitForExistence(timeout: 30))
        sleep(1)
        captura(prefijo + "-4-copias")
        pulsar(app, "inicio.foto")
        pulsar(app, "muestra.foto")
        esperarActivo(comprobar, 120)
        sleep(1)
        captura(prefijo + "-3-foto")
    }

    /// Con una foto de verdad (la tarjeta de muestra torcida sobre una mesa, con ubicación): se
    /// endereza sola, se puede recortar a mano y la comprobación dice que la ubicación ya no está.
    @MainActor
    func testFlujoConImagenDeRecursos() {
        let app = lanzar(conImagen: true)
        pulsar(app, "inicio.documento", espera: 60)
        pulsar(app, "origen.prueba")
        let campo = app.textFields["marca.destinatario"]
        XCTAssertTrue(campo.waitForExistence(timeout: 180), "los bordes se encuentran solos")
        let recortar = app.buttons["editor.recortar"]
        esperarActivo(recortar, 180)
        captura("60-foto-enderezada")
        recortar.tap()
        XCTAssertTrue(app.buttons["encuadre.continuar"].waitForExistence(timeout: 30))
        sleep(1)
        captura("61-recorte")
        app.buttons["encuadre.continuar"].tap()

        escribirDestinatario(app, "Casero de prueba")
        let comprobar = app.buttons["editor.comprobar"]
        esperarActivo(comprobar, 180)
        pulsar(app, "editor.anadir")
        XCTAssertTrue(elemento(app, "zona.otro").waitForExistence(timeout: 10), "la zona manual aparece en el lienzo")
        XCTAssertTrue(app.buttons["editor.deshacer"].isEnabled)
        captura("62-zona-manual")
        comprobar.tap()

        XCTAssertTrue(elemento(app, "envio.revisada").waitForExistence(timeout: 240), "la comprobación debería pasar")
        let metadatos = elemento(app, "informe.metadatos")
        var intentos = 0
        while !metadatos.exists, intentos < 5 { app.swipeUp(); intentos += 1 }
        captura("63-revisar-foto")
        XCTAssertTrue(metadatos.label.contains("había, ya no"), "la imagen traía ubicación y la salida no: \(metadatos.label)")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        pulsar(app, "flujo.cancelar")
        let descartar = app.buttons["flujo.descartar"].firstMatch
        XCTAssertTrue(descartar.waitForExistence(timeout: 15))
        descartar.tap()
        XCTAssertTrue(app.buttons["inicio.documento"].waitForExistence(timeout: 30))
    }

    /// Foto de muestra: matrícula tapada y ubicación quitada.
    @MainActor
    func testFlujoFotoConMuestra() {
        let app = lanzar()
        pulsar(app, "inicio.foto", espera: 60)
        sleep(1)
        captura("70-origen-foto")
        pulsar(app, "muestra.foto")

        let comprobar = app.buttons["editor.comprobar"]
        XCTAssertTrue(comprobar.waitForExistence(timeout: 60))
        esperarActivo(comprobar, 180)
        let matricula = elemento(app, "zona.matricula")
        XCTAssertTrue(matricula.waitForExistence(timeout: 10))
        XCTAssertTrue(matricula.label.contains("tapado"), "la matrícula sale tapada: \(matricula.label)")
        captura("71-foto-editor")
        comprobar.tap()

        darPorRevisada(app)
        captura("72-foto-revisar")
        let metadatos = elemento(app, "informe.metadatos")
        var intentos = 0
        while !metadatos.exists, intentos < 5 { app.swipeUp(); intentos += 1 }
        XCTAssertTrue(metadatos.label.contains("había, ya no"), metadatos.label)
        app.buttons["envio.compartir"].tap()
        XCTAssertTrue(app.buttons["inicio.documento"].waitForExistence(timeout: 30))
        XCTAssertTrue(elemento(app, "inicio.ejemplo").exists, "sin destinatario no se apunta nada")
    }

    /// Sin cámara no se ofrece escanear; con ella, se abre y se cierra.
    @MainActor
    func testEscanearSoloSiHayCamara() throws {
        let app = lanzar()
        pulsar(app, "inicio.documento", espera: 60)
        XCTAssertTrue(elemento(app, "origen.fototeca").waitForExistence(timeout: 30))
        let escanear = elemento(app, "origen.escanear")
        try XCTSkipUnless(escanear.exists, "Este simulador no tiene cámara")
        escanear.tap()
        pulsar(app, "camara.cerrar")
        XCTAssertTrue(elemento(app, "origen.fototeca").waitForExistence(timeout: 30))
    }

    /// La cámara propia con una escena fija: ve el borde, dispara y llega al editor ya recta.
    @MainActor
    func testCamaraPropiaConUnaEscena() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-pruebasInterfaz", "-reiniciar", "-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        app.launchEnvironment["TRASLUZ_ESCENA_CAMARA"] = try XCTUnwrap(
            Bundle(for: TrasluzUITests.self).url(forResource: "documento-inclinado", withExtension: "jpg")).path
        app.launch()
        pulsar(app, "inicio.documento", espera: 60)
        pulsar(app, "origen.escanear")
        let vista = elemento(app, "camara.vista")
        XCTAssertTrue(vista.waitForExistence(timeout: 30))
        XCTAssertEqual(vista.value as? String, "Documento a la vista")
        sleep(1)
        captura("80-camara")
        pulsar(app, "camara.disparo")
        esperarActivo(app.buttons["editor.recortar"], 180)
        captura("81-camara-editor")
    }
}
