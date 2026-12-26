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
        // El interruptor está en el extremo derecho de la fila.
        marca.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        esperarActivo(compartir, 10)
    }

    @MainActor
    private func esperarActivo(_ elemento: XCUIElement, _ segundos: TimeInterval) {
        let activo = NSPredicate(format: "exists == true AND enabled == true")
        let espera = XCTNSPredicateExpectation(predicate: activo, object: elemento)
        XCTAssertEqual(XCTWaiter().wait(for: [espera], timeout: segundos), .completed, "no se activa \(elemento)")
    }

    /// La app arranca en Inicio, con sus dos acciones y tres pestañas.
    @MainActor
    func testInicioVisible() {
        let app = lanzar()
        XCTAssertTrue(app.buttons["inicio.documento"].waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["inicio.foto"].exists)
        XCTAssertEqual(app.tabBars.buttons.count, 3)
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 0).isSelected)
        captura("02-inicio")
    }

    /// La bienvenida sale la primera vez y deja paso a Inicio.
    @MainActor
    func testBienvenida() {
        let app = lanzar(["-conBienvenida"])
        XCTAssertTrue(app.buttons["bienvenida.empezar"].waitForExistence(timeout: 60))
        captura("01-bienvenida")
        pulsar(app, "bienvenida.empezar", espera: 60)
        XCTAssertTrue(app.buttons["inicio.documento"].waitForExistence(timeout: 30))
    }

    /// Flujo A completo con la muestra de la app: tipo, finalidad, editor, comprobación y registro.
    @MainActor
    func testFlujoDocumentoConMuestra() {
        let app = lanzar()
        pulsar(app, "inicio.documento", espera: 60)
        XCTAssertTrue(elemento(app, "origen.muestra").waitForExistence(timeout: 30))
        captura("03-origen")
        pulsar(app, "origen.muestra")
        XCTAssertTrue(elemento(app, "muestra.documento.dniAnverso").waitForExistence(timeout: 30))
        captura("04-muestras")
        pulsar(app, "muestra.documento.dniAnverso")
        XCTAssertTrue(elemento(app, "encuadre.continuar").waitForExistence(timeout: 30))
        captura("05-encuadre")
        pulsar(app, "encuadre.continuar")

        let destinatario = app.textFields["marca.destinatario"]
        XCTAssertTrue(destinatario.waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["paraQuien.continuar"].isEnabled, "sin destinatario no se puede continuar")
        destinatario.tap()
        destinatario.typeText("Inmobiliaria Prueba")
        captura("06-para-quien-teclado")
        destinatario.typeText("\n")
        pulsar(app, "finalidad.alquiler")
        captura("07-para-quien")
        pulsar(app, "paraQuien.continuar")

        let comprobar = app.buttons["editor.comprobar"]
        XCTAssertTrue(comprobar.waitForExistence(timeout: 30))
        esperarActivo(comprobar, 120)
        captura("08-editor")
        let firma = elemento(app, "campo.firma")
        XCTAssertTrue(firma.waitForExistence(timeout: 10))
        XCTAssertEqual(firma.value as? String, "tapado", "la finalidad «alquiler» tapa la firma")
        XCTAssertEqual(elemento(app, "campo.nombre").value as? String, "a la vista")
        XCTAssertTrue(elemento(app, "marca.texto").label.contains("Inmobiliaria Prueba"))
        app.swipeUp()
        captura("09-editor-campos")
        comprobar.tap()

        XCTAssertTrue(elemento(app, "informe.metadatos").waitForExistence(timeout: 180))
        XCTAssertTrue(elemento(app, "informe.marca").exists)
        XCTAssertFalse(app.buttons["envio.volver"].exists,
                       "la comprobación debería pasar: \(elemento(app, "informe.lectura").label) · \(elemento(app, "informe.metadatos").label)")
        XCTAssertTrue(elemento(app, "informe.revisar").exists, "la firma sale de la plantilla: hay que decirlo")
        captura("10-envio")
        darPorRevisada(app)
        captura("11-envio-revisado")
        app.swipeUp()
        captura("12-envio-final")
        pulsar(app, "envio.compartir", espera: 60)
        XCTAssertTrue(elemento(app, "registro.guardar").waitForExistence(timeout: 30))
        captura("13-apuntar")
        pulsar(app, "registro.guardar")

        // De vuelta en Inicio, la copia apuntada aparece entre las últimas.
        XCTAssertTrue(app.buttons["inicio.documento"].waitForExistence(timeout: 30))
        let apuntada = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Inmobiliaria Prueba")).firstMatch
        XCTAssertTrue(apuntada.waitForExistence(timeout: 30))
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(apuntada.waitForExistence(timeout: 30))
        captura("14-registro")
        apuntada.tap()
        sleep(1)
        captura("15-registro-detalle")
    }

    /// Las mismas pantallas en inglés, en oscuro y con letra grande: para mirarlas, no solo pasarlas.
    @MainActor
    func testPantallasEnInglesConLetraGrande() {
        let app = XCUIApplication()
        app.launchArguments = ["-pruebasInterfaz", "-reiniciar", "-oscuro", "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        app.launch()
        XCTAssertTrue(app.buttons["inicio.documento"].waitForExistence(timeout: 60))
        captura("20-en-inicio")
        pulsar(app, "inicio.documento")
        pulsar(app, "origen.muestra")
        pulsar(app, "muestra.documento.pasaporteGB")
        pulsar(app, "encuadre.continuar")
        let destinatario = app.textFields["marca.destinatario"]
        XCTAssertTrue(destinatario.waitForExistence(timeout: 30))
        var intentos = 0
        while !destinatario.isHittable, intentos < 5 { app.swipeUp(); intentos += 1 }
        destinatario.tap()
        destinatario.typeText("Test Lettings")
        captura("21-en-para-quien-teclado")
        destinatario.typeText("\n")
        captura("22-en-para-quien")
        pulsar(app, "paraQuien.continuar")
        let comprobar = app.buttons["editor.comprobar"]
        XCTAssertTrue(comprobar.waitForExistence(timeout: 30))
        esperarActivo(comprobar, 120)
        captura("23-en-editor")
        app.swipeUp()
        captura("24-en-editor-campos")
        comprobar.tap()
        XCTAssertTrue(elemento(app, "informe.metadatos").waitForExistence(timeout: 180))
        captura("25-en-envio")
        app.swipeUp()
        captura("26-en-envio-2")
        app.swipeUp()
        captura("27-en-envio-3")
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
        pulsar(app, "inicio.documento", espera: 60)
        pulsar(app, "origen.muestra")
        pulsar(app, "muestra.documento.\(muestra)")
        pulsar(app, "encuadre.continuar")
        let destinatario = app.textFields["marca.destinatario"]
        XCTAssertTrue(destinatario.waitForExistence(timeout: 30))
        destinatario.tap()
        destinatario.typeText(texto + "\n")
        pulsar(app, "finalidad.alquiler")
        sleep(1)
        captura(prefijo + "-3-para-quien")
        pulsar(app, "paraQuien.continuar")
        let comprobar = app.buttons["editor.comprobar"]
        XCTAssertTrue(comprobar.waitForExistence(timeout: 30))
        esperarActivo(comprobar, 120)
        sleep(1)
        captura(prefijo + "-1-editor")
        comprobar.tap()
        XCTAssertTrue(elemento(app, "informe.metadatos").waitForExistence(timeout: 180))
        darPorRevisada(app)
        sleep(1)
        captura(prefijo + "-2-comprobacion")
        pulsar(app, "envio.compartir", espera: 60)
        pulsar(app, "registro.guardar")
        XCTAssertTrue(app.buttons["inicio.documento"].waitForExistence(timeout: 30))
        sleep(1)
        captura(prefijo + "-5-inicio")
        app.tabBars.buttons.element(boundBy: 1).tap()
        sleep(1)
        captura(prefijo + "-4-registro")
    }

    /// Flujo A con la imagen de los recursos de prueba (una tarjeta ficticia fotografiada sobre
    /// una mesa, con ubicación en sus metadatos): encuadre, zona manual y comprobación.
    @MainActor
    func testFlujoConImagenDeRecursos() {
        let app = lanzar(conImagen: true)
        pulsar(app, "inicio.documento", espera: 60)
        pulsar(app, "origen.prueba")
        XCTAssertTrue(elemento(app, "encuadre.continuar").waitForExistence(timeout: 120))
        sleep(1)
        captura("30-encuadre-foto")
        pulsar(app, "encuadre.continuar", espera: 120)

        let destinatario = app.textFields["marca.destinatario"]
        XCTAssertTrue(destinatario.waitForExistence(timeout: 60))
        destinatario.tap()
        destinatario.typeText("Casero de prueba\n")
        pulsar(app, "paraQuien.continuar")

        let comprobar = app.buttons["editor.comprobar"]
        XCTAssertTrue(comprobar.waitForExistence(timeout: 30))
        esperarActivo(comprobar, 180)
        pulsar(app, "editor.anadir")
        XCTAssertTrue(elemento(app, "zona.otro").waitForExistence(timeout: 10), "la zona manual aparece en el lienzo")
        XCTAssertTrue(app.buttons["editor.deshacer"].isEnabled)
        captura("31-editor-zona-manual")
        comprobar.tap()

        let metadatos = elemento(app, "informe.metadatos")
        XCTAssertTrue(metadatos.waitForExistence(timeout: 240))
        captura("32-envio-foto-de-documento")
        XCTAssertTrue(metadatos.label.contains("había, ya no"), "la imagen traía ubicación y la salida no: \(metadatos.label)")
        pulsar(app, "flujo.cancelar")
        let descartar = app.buttons["Descartar"].firstMatch
        XCTAssertTrue(descartar.waitForExistence(timeout: 15))
        descartar.tap()
        XCTAssertTrue(app.buttons["inicio.documento"].waitForExistence(timeout: 30))
    }

    /// Flujo B con la foto de muestra: matrículas tapadas y ubicación quitada.
    @MainActor
    func testFlujoFotoConMuestra() {
        let app = lanzar()
        pulsar(app, "inicio.foto", espera: 60)
        pulsar(app, "origen.muestra")
        pulsar(app, "muestra.foto")

        let comprobar = app.buttons["editor.comprobar"]
        XCTAssertTrue(comprobar.waitForExistence(timeout: 60))
        esperarActivo(comprobar, 180)
        let todas = elemento(app, "todas.matricula")
        XCTAssertTrue(todas.waitForExistence(timeout: 10))
        XCTAssertEqual(todas.value as? String, "tapado", "las posibles matrículas salen tapadas")
        XCTAssertFalse(app.segmentedControls["estilo.matricula"].exists, "no se ofrece mosaico")
        captura("33-foto-editor")
        comprobar.tap()

        let metadatos = elemento(app, "informe.metadatos")
        XCTAssertTrue(metadatos.waitForExistence(timeout: 240))
        XCTAssertTrue(metadatos.label.contains("había, ya no"), metadatos.label)
        darPorRevisada(app)
        captura("34-foto-envio")
        pulsar(app, "envio.compartir", espera: 60)
        pulsar(app, "registro.noGuardar")
        XCTAssertTrue(app.buttons["inicio.documento"].waitForExistence(timeout: 30))
    }

    /// Registro vacío y Ajustes con la versión.
    @MainActor
    func testRegistroVacioYAjustes() {
        let app = lanzar()
        XCTAssertTrue(app.buttons["inicio.documento"].waitForExistence(timeout: 60))
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(elemento(app, "registro.vacio").waitForExistence(timeout: 30))
        captura("40-registro-vacio")
        app.tabBars.buttons.element(boundBy: 2).tap()
        XCTAssertTrue(elemento(app, "ajustes.borrarTodo").waitForExistence(timeout: 30))
        captura("41-ajustes")
    }
}
