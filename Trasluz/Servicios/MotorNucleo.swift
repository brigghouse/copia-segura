import CoreGraphics
import Foundation
import Nucleo
import Photos

/// Implementación real del `Motor`: traduce los tipos de la interfaz a los del paquete `Nucleo`.
/// No contiene lógica de producto.
final class MotorNucleo: Motor, @unchecked Sendable {
    private let procesador: ProcesadorImagen
    private let almacen: AlmacenRegistro
    /// Lado mayor de la imagen de trabajo. La extensión usa menos: tiene poca memoria.
    private let ladoDeTrabajo: Int

    /// Lo último analizado, para no repetir la lectura al comprobar. Solo en memoria; se
    /// vacía con `limpiarTemporales()`.
    private let cerrojo = NSLock()
    private var analisis: [(imagen: CGImage, deteccion: Deteccion)] = []

    init(procesador: ProcesadorImagen = ProcesadorImagen(), almacen: AlmacenRegistro = AlmacenRegistro(),
         ladoDeTrabajo: Int = Cargador.ladoDeTrabajo) {
        self.procesador = procesador
        self.almacen = almacen
        self.ladoDeTrabajo = ladoDeTrabajo
    }

    // MARK: Muestras

    func muestras() -> [MuestraInfo] {
        Muestra.todas.map { muestra in
            let clase = muestra.tipo.flatMap { ClaseDocumento(rawValue: $0.rawValue) }
            return MuestraInfo(id: muestra.id, nombre: clase?.nombre ?? L("Foto de muestra con matrículas"),
                               clase: clase, esFoto: clase == nil)
        }
    }

    private func buscarMuestra(_ id: String) -> Muestra? { Muestra.todas.first { $0.id == id } }

    func cargarMuestra(_ info: MuestraInfo) async throws -> Entrada {
        guard let muestra = buscarMuestra(info.id) else { throw ErrorMotor.imagenIlegible }
        if info.esFoto {
            // Un JPEG de verdad, con ubicación, fecha y modelo inventados en sus metadatos.
            return try await cargar(datos: GeneradorMuestras.fotoConExif(), esPDF: false, muestra: info.id)
        }
        guard let imagen = GeneradorMuestras.generar(muestra).imagen.cgImage else { throw ErrorMotor.imagenIlegible }
        return Entrada(imagen: imagen, metadatos: .ninguno, muestra: info.id, claseSugerida: info.clase)
    }

    func miniatura(de info: MuestraInfo) async -> CGImage? {
        guard let muestra = buscarMuestra(info.id) else { return nil }
        return GeneradorMuestras.generar(muestra).imagen.reducida(ladoMaximo: 288).cgImage
    }

    // MARK: Entrada

    func cargar(datos: Data, esPDF: Bool) async throws -> Entrada {
        try await cargar(datos: datos, esPDF: esPDF, muestra: nil)
    }

    private func cargar(datos: Data, esPDF: Bool, muestra: String?) async throws -> Entrada {
        do {
            let cargada = try Cargador.cargar(datos: datos, ladoMaximo: ladoDeTrabajo)
            guard let imagen = cargada.imagen.cgImage else { throw ErrorMotor.imagenIlegible }
            let habia = cargada.metadatos
            return Entrada(imagen: imagen,
                           metadatos: MetadatosVistos(ubicacion: habia.teniaUbicacion, fecha: habia.teniaFecha,
                                                      dispositivo: habia.teniaDispositivo),
                           muestra: muestra, claseSugerida: nil)
        } catch ErrorNucleo.pdfProtegido {
            throw ErrorMotor.pdfProtegido
        } catch {
            throw ErrorMotor.imagenIlegible
        }
    }

    // MARK: Encuadre

    func esquinas(en imagen: CGImage) async -> Cuadro? {
        guard let base = convertir(imagen) else { return nil }
        let halladas = await procesador.esquinas(de: base)
        guard halladas.detectadas else { return nil }
        let q = halladas.cuadrilatero
        func p(_ punto: PuntoNorm) -> CGPoint { CGPoint(x: punto.x, y: punto.y) }
        return Cuadro(supIzq: p(q.supIzq), supDer: p(q.supDer), infDer: p(q.infDer), infIzq: p(q.infIzq))
    }

    func enderezar(_ imagen: CGImage, cuadro: Cuadro) async -> CGImage {
        guard cuadro != .completo, let base = convertir(imagen) else { return imagen }
        func p(_ punto: CGPoint) -> PuntoNorm { PuntoNorm(x: Double(punto.x), y: Double(punto.y)) }
        let q = Cuadrilatero(supIzq: p(cuadro.supIzq), supDer: p(cuadro.supDer),
                             infDer: p(cuadro.infDer), infIzq: p(cuadro.infIzq))
        return await procesador.enderezar(base, esquinas: q).cgImage ?? imagen
    }

    func girar(_ imagen: CGImage) async -> CGImage {
        guard let base = convertir(imagen) else { return imagen }
        return await procesador.girar90(base).cgImage ?? imagen
    }

    // MARK: Zonas

    func propositos(region: String) -> [Proposito] {
        Catalogo.finalidades(region: Region(codigoRegion: region)).map { finalidad in
            let textos = TextosProposito.de(finalidad.id)
            return Proposito(id: finalidad.id, nombre: textos.nombre ?? finalidad.claveNombre,
                             tapa: Set(finalidad.categoriasTapadas.compactMap { ClaseCampo(rawValue: $0.rawValue) }),
                             copiaCompleta: finalidad.copiaCompleta, aviso: textos.aviso,
                             fuente: finalidad.urlFuente.flatMap(URL.init(string:)), regiones: Set(finalidad.regiones))
        }
    }

    func formaEsperada(_ imagen: CGImage, clase: ClaseDocumento) -> Bool {
        guard imagen.height > 0, let tipo = TipoDocumento(rawValue: clase.rawValue) else { return true }
        return Zonificador.formaEsperada(proporcion: Double(imagen.width) / Double(imagen.height), tipo: tipo)
    }

    func zonasDocumento(en carga: Entrada, clase: ClaseDocumento) async -> [ZonaLienzo] {
        let deteccion = await analizar(carga)
        let tipo = TipoDocumento(rawValue: clase.rawValue) ?? .otro
        return Zonificador.zonasDocumento(tipo: tipo, finalidad: nil, deteccion: deteccion).map(zonaLienzo)
    }

    func zonasFoto(en carga: Entrada) async -> [ZonaLienzo] {
        Zonificador.zonasFoto(deteccion: await analizar(carga)).map(zonaLienzo)
    }

    func caras(en carga: Entrada) async -> [ZonaLienzo] {
        guard let base = convertir(carga.imagen),
              let deteccion = try? await DetectorVision().detectar(en: base, opciones: .caras) else { return [] }
        return Zonificador.zonasFoto(deteccion: deteccion).map(zonaLienzo)
    }

    /// Lee la imagen con Vision (una vez por imagen). En las muestras se usa su contenido
    /// conocido: Vision no reconoce una cara dibujada.
    private func analizar(_ carga: Entrada) async -> Deteccion {
        if let id = carga.muestra, let muestra = buscarMuestra(id) {
            return GeneradorMuestras.generar(muestra).deteccion
        }
        if let hecho = recordado(carga.imagen) { return hecho }
        guard let base = convertir(carga.imagen) else { return .fallida }
        let deteccion = await procesador.analizar(base)
        recordar(carga.imagen, deteccion)
        return deteccion
    }

    private func recordado(_ imagen: CGImage) -> Deteccion? {
        cerrojo.withLock { analisis.first { $0.imagen === imagen }?.deteccion }
    }

    private func recordar(_ imagen: CGImage, _ deteccion: Deteccion) {
        cerrojo.withLock {
            analisis.append((imagen, deteccion))
            if analisis.count > 2 { analisis.removeFirst() }
        }
    }

    // MARK: Marca

    func nuevoCodigo() -> String { CodigoCopia.nuevo() }

    func textoMarca(_ datos: DatosMarca) -> String { TextoMarca.linea(ajustes(datos)) }

    // MARK: Salida

    func componer(_ pagina: PaginaCopia, ladoMayor: Int) async -> CGImage {
        guard let base = convertir(pagina.imagen) else { return pagina.imagen }
        let compuesta = await procesador.componer(cara(pagina, base: base), ladoMaximo: ladoMayor)
        // Es solo la vista previa: el archivo lo hace `exportar`, que falla antes que dejar algo sin tapar.
        return compuesta.cgImage ?? pagina.imagen
    }

    func exportar(paginas: [PaginaCopia], formato: FormatoCopia, ladoMayor: Int) async throws -> [URL] {
        let caras = try paginas.map { pagina in
            guard let base = convertir(pagina.imagen) else { throw ErrorMotor.imagenIlegible }
            return cara(pagina, base: base)
        }
        do {
            return try await procesador.exportar(caras, formato: formato == .pdf ? .pdf : .jpeg,
                                                 tamano: TamanoSalida(rawValue: ladoMayor) ?? .normal).archivos
        } catch {
            throw ErrorMotor.sinEspacio
        }
    }

    func comprobar(archivos: [URL], paginas: [PaginaCopia], formato: FormatoCopia, ladoMayor: Int) async -> InformeSalida {
        var caras: [Cara] = []
        for pagina in paginas {
            guard let base = convertir(pagina.imagen) else { continue }
            var hoja = cara(pagina, base: base)
            hoja.referencias = Zonificador.referencias(zonas: hoja.zonas, deteccion: await analizar(pagina.carga))
            caras.append(hoja)
        }
        let exportacion = Exportacion(archivos: archivos, formato: formato == .pdf ? .pdf : .jpeg, codigoCopia: nil,
                                      ladoMaximo: (TamanoSalida(rawValue: ladoMayor) ?? .normal).rawValue)
        let r = await procesador.comprobar(exportacion, caras: caras)
        let dudosas = Set(paginas.filter { $0.clase != nil }.flatMap(\.zonas)
            .filter { $0.activa && $0.posicion == .aproximada }.map(\.campo))
        let visibles = Set(r.cadenasSensiblesEncontradas + r.categoriasSinTapar)
        return InformeSalida(
            metadatosLimpios: r.metadatosLimpios,
            habiaUbicacion: paginas.contains { $0.carga.metadatos.ubicacion },
            camposLegibles: ClaseCampo.allCases.filter { campo in visibles.contains { $0.rawValue == campo.rawValue } },
            zonasVerificadas: paginas.reduce(0) { $0 + $1.zonas.filter(\.activa).count },
            marcaPresente: r.marcaEsperada ? r.marcaCorrecta : nil,
            lecturaDisponible: r.lecturaComprobada,
            porRevisar: ClaseCampo.allCases.filter { dudosas.contains($0) },
            apta: r.apta && caras.count == paginas.count)
    }

    func sinMetadatos(_ archivos: [URL]) -> Bool {
        !archivos.isEmpty && archivos.allSatisfy { url in
            guard let datos = try? Data(contentsOf: url) else { return false }
            return LectorMetadatos.leer(datos: datos).limpio && InspectorJPEG.inspeccionar(datos).soloLaImagen
        }
    }

    func guardarEnFotos(_ archivos: [URL]) async -> Bool {
        let estado = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard estado == .authorized || estado == .limited else { return false }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                for url in archivos where url.pathExtension.lowercased() != "pdf" {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: url, options: nil)
                }
            }
            return true
        } catch {
            return false
        }
    }

    func limpiarTemporales() {
        cerrojo.withLock { analisis = [] }
        Temporales.borrarTodo()
    }

    // MARK: Registro

    func apuntes() async -> [Apunte] { await almacen.entradas().map(Self.apunte) }

    func guardar(_ apunte: Apunte) async throws {
        do { try await almacen.guardar(Self.entrada(apunte)) } catch { throw ErrorMotor.registroIlegible }
    }

    func eliminar(_ id: UUID) async throws {
        do { try await almacen.eliminar(id: id) } catch { throw ErrorMotor.registroIlegible }
    }

    func borrarTodo() async { try? await almacen.borrarTodo() }

    func csv() async throws -> URL {
        let texto = await almacen.csv()
        do {
            return try Exportador.escribir(Data(texto.utf8), nombre: "registro-trasluz.csv", en: Temporales.nuevaCarpeta())
        } catch {
            throw ErrorMotor.sinEspacio
        }
    }

    // MARK: Traducción de tipos

    private func convertir(_ imagen: CGImage) -> Imagen? {
        Imagen(cgImage: imagen, ladoMaximo: ladoDeTrabajo)
    }

    private func ajustes(_ d: DatosMarca) -> AjustesMarca {
        AjustesMarca(destinatario: d.destinatario, finalidad: d.finalidad, fecha: d.fecha, codigoCopia: d.codigo,
                     intensidad: IntensidadMarca(rawValue: d.fuerza.rawValue) ?? .normal, grises: d.grises,
                     idioma: d.enIngles ? .en : .es)
    }

    private func cara(_ pagina: PaginaCopia, base: Imagen) -> Cara {
        Cara(imagen: base, zonas: pagina.zonas.map(zona), marca: pagina.marca.map(ajustes), grises: pagina.grises,
             tipo: pagina.clase.flatMap { TipoDocumento(rawValue: $0.rawValue) })
    }

    private func zonaLienzo(_ z: Zona) -> ZonaLienzo {
        let origen: OrigenZonaLienzo
        switch z.origen {
        case .plantilla: origen = .plantilla
        case .ocr: origen = z.categoria == .texto ? .texto : .lectura
        case .cara: origen = .cara
        case .matricula: origen = .matricula
        case .codigo: origen = .codigo
        case .manual: origen = .manual
        }
        return ZonaLienzo(id: z.id, rect: Rect01(x: z.rect.x, y: z.rect.y, ancho: z.rect.ancho, alto: z.rect.alto),
                          campo: ClaseCampo(rawValue: z.categoria.rawValue) ?? .otro, origen: origen, activa: z.activa,
                          posicion: z.origen == .manual ? .aMano : (z.localizada ? .encontrada : .aproximada))
    }

    private func zona(_ z: ZonaLienzo) -> Zona {
        Zona(id: z.id, rect: RectNorm(x: z.rect.x, y: z.rect.y, ancho: z.rect.ancho, alto: z.rect.alto),
                    categoria: CategoriaCampo(rawValue: z.campo.rawValue) ?? .otro, origen: .manual, activa: z.activa)
    }

    private static func apunte(_ e: EntradaRegistro) -> Apunte {
        Apunte(id: e.id, fecha: e.fecha, esDocumento: e.modo == EntradaRegistro.modoDocumento,
               documento: e.tipoDocumento.flatMap { ClaseDocumento(rawValue: $0.rawValue) },
               destinatario: e.destinatario, finalidad: e.finalidad, codigo: e.codigoCopia,
               tapado: e.categoriasTapadas.compactMap { ClaseCampo(rawValue: $0.rawValue) }, grises: e.grises,
               formato: FormatoCopia(rawValue: e.formato) ?? .jpeg, borradoPedido: e.borradoPedido,
               avisoBorrado: e.avisoBorrado, notas: e.notas)
    }

    private static func entrada(_ a: Apunte) -> EntradaRegistro {
        EntradaRegistro(id: a.id, fecha: a.fecha,
                        modo: a.esDocumento ? EntradaRegistro.modoDocumento : EntradaRegistro.modoFoto,
                        tipoDocumento: a.documento.flatMap { TipoDocumento(rawValue: $0.rawValue) },
                        destinatario: a.destinatario, finalidad: a.finalidad, codigoCopia: a.codigo,
                        categoriasTapadas: a.tapado.compactMap { CategoriaCampo(rawValue: $0.rawValue) },
                        grises: a.grises, formato: a.formato.rawValue, borradoPedido: a.borradoPedido,
                        avisoBorrado: a.avisoBorrado, notas: a.notas)
    }
}

/// Textos localizados de cada finalidad del catálogo de `Nucleo`. Qué se tapa, en qué región
/// y con qué fuente lo decide el núcleo.
enum TextosProposito {
    static func de(_ id: String) -> (nombre: String?, aviso: String?) {
        switch id {
        case "alquiler": return (L("Alquiler de vivienda"), nil)
        case "hospedaje":
            return (L("Hotel u hospedaje"),
                    L("Los hospedajes no están autorizados a pedirte una copia del documento (AEPD, junio de 2025). Puedes dar los datos sin enviar la imagen."))
        case "suministros": return (L("Luz, agua o telefonía"), nil)
        case "trabajo": return (L("Trabajo"), L("Antes de firmar el contrato no suelen necesitar una copia."))
        case "banco":
            return (L("Banco o entidad financiera"),
                    L("Los bancos y otras entidades obligadas por la normativa de blanqueo pueden exigir la copia completa. Se añade solo la marca."))
        case "rightToRent":
            return (L("Right to rent (alquiler en Reino Unido)"),
                    L("El casero debe hacer y conservar una copia clara. Una copia tapada puede no valerle."))
        case "particulares":
            return (L("Compraventa entre particulares"),
                    L("No es obligatorio enviar tu documento a otro particular. Desconfía si insiste."))
        case "otro": return (L("Otra finalidad"), nil)
        default: return (nil, nil)
        }
    }
}
