import CoreGraphics
import Foundation
import Observation

/// Estado de un flujo (copia de documento o «antes de enviar»). Vive solo mientras dura el flujo:
/// al cerrarlo se sueltan las imágenes y se borran los temporales.
@MainActor
@Observable
final class ModeloFlujo: Identifiable {
    enum Modo: Sendable { case documento, foto }
    enum Paso: Hashable, Sendable { case muestras, encuadre, paraQuien, editor, envio }

    let id = UUID()
    let modo: Modo
    let motor: any Motor

    var ruta: [Paso] = []

    // Origen
    var cargando = false
    var errorOrigen: String?
    private(set) var original: Entrada?

    // Encuadre
    var cuadro: Cuadro = .porDefecto
    private(set) var esquinasHalladas = true
    private(set) var imagenEncuadre: CGImage?

    // Para quién
    var clase: ClaseDocumento = .dniAnverso
    private(set) var propositos: [Proposito] = []
    var proposito: Proposito?
    var destinatario = ""

    // Editor
    private(set) var trabajo: Entrada?
    private(set) var zonas: [ZonaLienzo] = []
    var seleccion: UUID?
    private(set) var analizando = false
    private var pilaDeshacer: [[ZonaLienzo]] = []
    private var pilaRehacer: [[ZonaLienzo]] = []
    var fuerza: FuerzaMarca
    var grises = false
    var conMarca: Bool
    let codigo: String
    let fecha = Date()

    // Envío
    private(set) var carasPrevias: [PaginaCopia] = []
    private var paginaActual: PaginaCopia?
    private(set) var tapadoPrevio: Set<ClaseCampo> = []
    private(set) var imagenFinal: CGImage?
    private(set) var imagenSinMarca: CGImage?
    private(set) var informe: InformeSalida?
    private(set) var archivos: [URL] = []
    private(set) var comprobando = false
    /// La persona dice que ha mirado la copia final. Ninguna detección es segura: sin esto no se
    /// puede sacar de la app una copia con zonas tapadas.
    var revisada = false
    var errorEnvio: String?
    var formato: FormatoCopia = .jpeg

    init(modo: Modo, motor: any Motor) {
        self.modo = modo
        self.motor = motor
        self.fuerza = Prefs.fuerza
        self.conMarca = modo == .documento
        self.codigo = motor.nuevoCodigo()
        let lista = motor.propositos(region: Prefs.region)
        self.propositos = lista
        self.proposito = modo == .documento ? lista.first : nil
    }

    // MARK: Pasos

    var totalPasos: Int { modo == .documento ? 5 : 3 }

    func numero(de paso: Paso?) -> Int {
        switch (modo, paso) {
        case (_, nil), (_, .muestras?): return 1
        case (.documento, .encuadre?): return 2
        case (.documento, .paraQuien?): return 3
        case (.documento, .editor?): return 4
        case (.documento, .envio?): return 5
        case (.foto, .editor?): return 2
        case (.foto, _): return 3
        }
    }

    // MARK: Origen

    func usar(muestra: MuestraInfo) async {
        await cargar { try await self.motor.cargarMuestra(muestra) }
    }

    func usar(datos: Data, esPDF: Bool = false) async {
        await cargar { try await self.motor.cargar(datos: datos, esPDF: esPDF) }
    }

    func falloDeLectura() {
        errorOrigen = L("No he podido abrir esa imagen. Prueba con otra o con otro formato.")
    }

    private func cargar(_ accion: @escaping () async throws -> Entrada) async {
        guard !cargando else { return }
        cargando = true
        errorOrigen = nil
        defer { cargando = false }
        do {
            let entrada = try await accion()
            original = entrada
            if let sugerida = entrada.claseSugerida { clase = sugerida }
            if modo == .documento {
                imagenEncuadre = entrada.imagen
                if entrada.muestra != nil {
                    // Las muestras ya vienen enderezadas.
                    cuadro = .completo
                    esquinasHalladas = true
                } else if let hallado = await motor.esquinas(en: entrada.imagen) {
                    cuadro = hallado
                    esquinasHalladas = true
                } else {
                    cuadro = .porDefecto
                    esquinasHalladas = false
                }
                ruta = [.encuadre]
            } else {
                trabajo = entrada
                ruta = [.editor]
                await analizar()
            }
        } catch ErrorMotor.pdfProtegido {
            errorOrigen = L("Ese PDF está protegido con contraseña. Quítale la protección o usa una imagen.")
        } catch {
            falloDeLectura()
        }
    }

    // MARK: Encuadre

    func girar() async {
        guard let imagen = imagenEncuadre, let entrada = original else { return }
        let girada = await motor.girar(imagen)
        imagenEncuadre = girada
        original = Entrada(imagen: girada, metadatos: entrada.metadatos, muestra: nil, claseSugerida: entrada.claseSugerida)
        let halladas = await motor.esquinas(en: girada)
        cuadro = halladas ?? .porDefecto
        esquinasHalladas = halladas != nil
    }

    func confirmarEncuadre() async {
        guard let imagen = imagenEncuadre, let entrada = original, !cargando else { return }
        cargando = true
        defer { cargando = false }
        let recta = await motor.enderezar(imagen, cuadro: cuadro)
        trabajo = Entrada(imagen: recta, metadatos: entrada.metadatos, // Con otro encuadre, lo que se sabe de la muestra ya no coincide: se lee de verdad.
                          muestra: cuadro == .completo ? entrada.muestra : nil, claseSugerida: entrada.claseSugerida)
        zonas = []
        ruta.append(.paraQuien)
    }

    // MARK: Para quién

    var destinatarioLimpio: String { destinatario.trimmingCharacters(in: .whitespacesAndNewlines) }
    var puedeContinuarParaQuien: Bool { !destinatarioLimpio.isEmpty && proposito != nil }

    func confirmarParaQuien() async {
        guard puedeContinuarParaQuien else { return }
        ruta.append(.editor)
        await analizar()
    }

    // MARK: Editor

    private func analizar() async {
        guard let trabajo, !analizando else { return }
        analizando = true
        defer { analizando = false }
        let manuales = zonas.filter { $0.origen == .manual }
        var nuevas: [ZonaLienzo]
        if modo == .documento {
            nuevas = await motor.zonasDocumento(en: trabajo, clase: clase)
            aplicarProposito(a: &nuevas)
        } else {
            nuevas = await motor.zonasFoto(en: trabajo)
        }
        zonas = nuevas + manuales
        pilaDeshacer = []
        pilaRehacer = []
        seleccion = nil
    }

    private func aplicarProposito(a lista: inout [ZonaLienzo]) {
        guard let proposito else { return }
        for indice in lista.indices where lista[indice].origen != .manual {
            lista[indice].activa = !proposito.copiaCompleta && proposito.tapa.contains(lista[indice].campo)
        }
    }

    var datosMarca: DatosMarca {
        DatosMarca(destinatario: destinatarioLimpio, finalidad: proposito?.nombre ?? "", fecha: fecha, codigo: codigo,
                   fuerza: fuerza, grises: grises, enIngles: Prefs.marcaEnIngles)
    }

    /// La imagen enderezada no tiene la forma del documento elegido.
    var encajeDudoso: Bool {
        guard modo == .documento, let trabajo else { return false }
        return !motor.formaEsperada(trabajo.imagen, clase: clase)
    }

    var textoMarca: String { motor.textoMarca(datosMarca) }
    var zonasActivas: Int { zonas.filter(\.activa).count }
    var puedeDeshacer: Bool { !pilaDeshacer.isEmpty }
    var puedeRehacer: Bool { !pilaRehacer.isEmpty }

    /// Guarda el estado actual para poder deshacer. Se llama antes de cada cambio.
    func anotarCambio() {
        pilaDeshacer.append(zonas)
        if pilaDeshacer.count > 50 { pilaDeshacer.removeFirst() }
        pilaRehacer = []
    }

    func deshacer() {
        guard let anterior = pilaDeshacer.popLast() else { return }
        pilaRehacer.append(zonas)
        zonas = anterior
        if let seleccion, !zonas.contains(where: { $0.id == seleccion }) { self.seleccion = nil }
    }

    func rehacer() {
        guard let siguiente = pilaRehacer.popLast() else { return }
        pilaDeshacer.append(zonas)
        zonas = siguiente
    }

    func alternar(_ id: UUID) {
        guard let indice = zonas.firstIndex(where: { $0.id == id }) else { return }
        anotarCambio()
        zonas[indice].activa.toggle()
    }

    func fijar(_ id: UUID, activa: Bool) {
        guard let indice = zonas.firstIndex(where: { $0.id == id }), zonas[indice].activa != activa else { return }
        anotarCambio()
        zonas[indice].activa = activa
    }

    func fijarTodas(origen: OrigenZonaLienzo, activa: Bool) {
        guard zonas.contains(where: { $0.origen == origen && $0.activa != activa }) else { return }
        anotarCambio()
        for indice in zonas.indices where zonas[indice].origen == origen { zonas[indice].activa = activa }
    }

    /// Mueve o redimensiona sin anotar (el gesto anota una vez al empezar).
    func ajustar(_ id: UUID, rect: Rect01) {
        guard let indice = zonas.firstIndex(where: { $0.id == id }) else { return }
        zonas[indice].rect = rect.acotado()
        zonas[indice].posicion = .aMano
    }

    func anadirZona() {
        anotarCambio()
        let nueva = ZonaLienzo(rect: Rect01(x: 0.3, y: 0.4, ancho: 0.4, alto: 0.2), campo: .otro, origen: .manual, activa: true)
        zonas.append(nueva)
        seleccion = nueva.id
    }

    func eliminar(_ id: UUID) {
        guard zonas.contains(where: { $0.id == id && $0.origen == .manual }) else { return }
        anotarCambio()
        zonas.removeAll { $0.id == id }
        if seleccion == id { seleccion = nil }
    }

    func cambiar(proposito nuevo: Proposito) {
        proposito = nuevo
        guard !zonas.isEmpty else { return }
        anotarCambio()
        aplicarProposito(a: &zonas)
    }

    // MARK: Envío

    /// Solo se libra la copia en la que no se esperaba tapar nada.
    var requiereRevision: Bool {
        if zonasActivas > 0 || !tapadoPrevio.isEmpty { return true }
        return modo == .documento && proposito?.copiaCompleta != true
    }
    var puedeSalir: Bool { informe?.aprobado == true && !archivos.isEmpty && !comprobando && (revisada || !requiereRevision) }

    var haySegundaCara: Bool { !carasPrevias.isEmpty }
    var camposTapados: [ClaseCampo] {
        let actuales = Set(zonas.filter(\.activa).map(\.campo))
        return ClaseCampo.allCases.filter { actuales.contains($0) || tapadoPrevio.contains($0) }
    }

    func comprobar() async {
        guard let trabajo, !comprobando else { return }
        comprobando = true
        errorEnvio = nil
        if ruta.last != .envio { ruta.append(.envio) }
        defer { comprobando = false }
        let marca = conMarca ? datosMarca : nil
        let pagina = PaginaCopia(carga: trabajo, zonas: zonas, marca: marca, grises: grises,
                                 clase: modo == .documento ? clase : nil)
        paginaActual = pagina
        informe = nil
        imagenFinal = nil
        revisada = false
        archivos = []
        let lado = Prefs.ladoMayor
        if marca == nil {
            imagenSinMarca = nil
        } else {
            var limpia = pagina
            limpia.marca = nil
            imagenSinMarca = await motor.componer(limpia, ladoMayor: lado)
        }
        imagenFinal = await motor.componer(pagina, ladoMayor: lado)
        await exportar(pagina)
    }

    func cambiar(formato nuevo: FormatoCopia) async {
        guard nuevo != formato || archivos.isEmpty, let pagina = paginaActual, !comprobando else { return }
        formato = nuevo
        comprobando = true
        defer { comprobando = false }
        await exportar(pagina)
    }

    private func exportar(_ pagina: PaginaCopia) async {
        let paginas = carasPrevias + [pagina]
        let lado = Prefs.ladoMayor
        do {
            let urls = try await motor.exportar(paginas: paginas, formato: formato, ladoMayor: lado)
            archivos = urls
            informe = await motor.comprobar(archivos: urls, paginas: paginas, formato: formato, ladoMayor: lado)
        } catch {
            archivos = []
            informe = nil
            errorEnvio = L("No he podido preparar el archivo. Comprueba que queda espacio en el iPhone y vuelve a intentarlo.")
        }
    }

    /// Guarda esta cara y vuelve al origen para añadir la otra.
    func anadirOtraCara() {
        guard let pagina = paginaActual, puedeSalir else { return }
        carasPrevias.append(pagina)
        paginaActual = nil
        tapadoPrevio.formUnion(zonas.filter(\.activa).map(\.campo))
        original = nil
        trabajo = nil
        imagenEncuadre = nil
        imagenFinal = nil
        imagenSinMarca = nil
        informe = nil
        revisada = false
        archivos = []
        zonas = []
        pilaDeshacer = []
        pilaRehacer = []
        ruta = []
    }

    func apunte(notas: String, aviso: Date?) -> Apunte {
        Apunte(fecha: fecha, esDocumento: modo == .documento, documento: modo == .documento ? clase : nil,
               destinatario: destinatarioLimpio, finalidad: proposito.map(\.nombre) ?? "", codigo: codigo,
               tapado: camposTapados, grises: grises, formato: formato, borradoPedido: nil, avisoBorrado: aviso,
               notas: String(notas.prefix(280)))
    }

    /// Suelta imágenes y borra los temporales. Se llama al cerrar el flujo, se termine o no.
    func cerrar() {
        original = nil
        trabajo = nil
        imagenEncuadre = nil
        imagenFinal = nil
        imagenSinMarca = nil
        carasPrevias = []
        paginaActual = nil
        zonas = []
        archivos = []
        motor.limpiarTemporales()
    }
}
