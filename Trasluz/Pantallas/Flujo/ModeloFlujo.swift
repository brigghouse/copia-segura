import CoreGraphics
import Foundation
import Observation

/// Estado de un flujo (copia de documento o «antes de enviar»). Vive solo mientras dura el flujo:
/// al cerrarlo se sueltan las imágenes y se borran los temporales.
@MainActor
@Observable
final class ModeloFlujo: Identifiable {
    enum Modo: Sendable { case documento, foto }
    enum Paso: Hashable, Sendable { case envio }

    let id = UUID()
    let modo: Modo
    let motor: any Motor

    var ruta: [Paso] = []

    // Origen
    var cargando = false
    var errorOrigen: String?
    private(set) var original: Entrada?
    /// Cuántas imágenes se han abierto en este flujo: cambia una vez por imagen.
    private(set) var aperturas = 0

    // Encuadre
    var cuadro: Cuadro = .porDefecto
    private(set) var preparando = false
    /// Ya se han buscado los bordes de la imagen actual.
    private(set) var bordesBuscados = false

    // Para quién
    private(set) var clase: ClaseDocumento = .dniAnverso
    /// La eligió la persona o la dice la muestra: lo leído ya no la cambia.
    private var claseFijada = false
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
    // Registro
    var apuntar = true
    var mesesAviso = 0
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

    // MARK: Origen

    @discardableResult
    func usar(muestra: MuestraInfo) async -> Bool {
        await cargar { try await self.motor.cargarMuestra(muestra) }
    }

    @discardableResult
    func usar(datos: Data, esPDF: Bool = false) async -> Bool {
        await cargar { try await self.motor.cargar(datos: datos, esPDF: esPDF) }
    }

    func falloDeLectura() {
        errorOrigen = L("No he podido abrir esa imagen. Prueba con otra o con otro formato.")
    }

    /// Abre la imagen. El resto (bordes, lectura) lo hace `preparar()`, ya con la pantalla puesta.
    private func cargar(_ accion: @escaping () async throws -> Entrada) async -> Bool {
        guard !cargando else { return false }
        cargando = true
        errorOrigen = nil
        defer { cargando = false }
        do {
            let entrada = try await accion()
            trabajo = nil
            zonas = []
            claseFijada = false
            bordesBuscados = false
            if let sugerida = entrada.claseSugerida {
                clase = sugerida
                claseFijada = true
            }
            original = entrada
            aperturas += 1
            return true
        } catch ErrorMotor.pdfProtegido {
            errorOrigen = L("Ese PDF está protegido con contraseña. Quítale la protección o usa una imagen.")
        } catch {
            falloDeLectura()
        }
        return false
    }

    // MARK: Encuadre

    /// Busca los bordes y endereza. Si no los encuentra, `trabajo` se queda vacío y la pantalla
    /// pide ajustar las esquinas.
    func preparar() async {
        guard let entrada = original, trabajo == nil, !preparando else { return }
        preparando = true
        defer {
            preparando = false
            bordesBuscados = true
        }
        if modo == .foto || entrada.muestra != nil {
            cuadro = .completo
            trabajo = entrada
        } else if let hallado = await motor.esquinas(en: entrada.imagen) {
            cuadro = hallado
            let recta = await motor.enderezar(entrada.imagen, cuadro: hallado)
            // Por si se cerró el flujo mientras tanto.
            guard original != nil else { return }
            trabajo = Entrada(imagen: recta, metadatos: entrada.metadatos, muestra: nil, claseSugerida: nil)
        } else {
            cuadro = .porDefecto
            return
        }
        await analizar()
    }

    /// Encuadre puesto a mano. Con otro encuadre, lo que se sabe de la muestra ya no coincide:
    /// se lee de verdad.
    func encuadrar(_ imagen: CGImage, cuadro nuevo: Cuadro) async {
        guard let entrada = original else { return }
        let igual = imagen === entrada.imagen
        if igual, nuevo == cuadro, trabajo != nil { return }
        cuadro = nuevo
        let muestra = igual && nuevo == .completo ? entrada.muestra : nil
        original = Entrada(imagen: imagen, metadatos: entrada.metadatos, muestra: igual ? entrada.muestra : nil, claseSugerida: entrada.claseSugerida)
        let recta = await motor.enderezar(imagen, cuadro: nuevo)
        guard original != nil else { return }
        zonas = []
        trabajo = Entrada(imagen: recta, metadatos: entrada.metadatos, muestra: muestra, claseSugerida: entrada.claseSugerida)
        await analizar()
    }

    // MARK: Para quién

    var destinatarioLimpio: String { destinatario.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// En un documento hace falta decir para quién es; en una foto, solo si lleva marca.
    var puedeRevisar: Bool {
        trabajo != nil && !analizando && !comprobando && !(conMarca && destinatarioLimpio.isEmpty)
    }

    func cambiar(clase nueva: ClaseDocumento) async {
        guard nueva != clase else { return }
        clase = nueva
        claseFijada = true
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
            if !claseFijada, let probable = await motor.claseProbable(en: trabajo) { clase = probable }
            nuevas = await motor.zonasDocumento(en: trabajo, clase: clase)
            aplicarProposito(a: &nuevas)
        } else {
            nuevas = await motor.zonasFoto(en: trabajo)
        }
        guard self.trabajo != nil else { return }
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
        guard nuevo != proposito else { return }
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

    /// Sin destinatario (una foto sin marca) no hay nada que apuntar.
    var seApunta: Bool { apuntar && !destinatarioLimpio.isEmpty }

    func apunte() -> Apunte {
        let aviso = mesesAviso > 0 ? Calendar.current.date(byAdding: .month, value: mesesAviso, to: Date()) : nil
        return Apunte(fecha: fecha, esDocumento: modo == .documento, documento: modo == .documento ? clase : nil,
               destinatario: destinatarioLimpio, finalidad: proposito.map(\.nombre) ?? "", codigo: codigo,
               tapado: camposTapados, grises: grises, formato: formato, borradoPedido: nil, avisoBorrado: aviso,
               notas: "")
    }

    /// Suelta imágenes y borra los temporales. Se llama al cerrar el flujo, se termine o no.
    func cerrar() {
        original = nil
        trabajo = nil
        imagenFinal = nil
        imagenSinMarca = nil
        carasPrevias = []
        paginaActual = nil
        zonas = []
        archivos = []
        motor.limpiarTemporales()
    }
}
