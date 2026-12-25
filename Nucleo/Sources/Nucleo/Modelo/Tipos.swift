import Foundation

// Tipos de datos del núcleo (PLAN 7.1). Todo es valor, `Sendable` y sin dependencias de
// interfaz. Las coordenadas van siempre normalizadas (0...1) respecto a la imagen ya
// enderezada, con el origen arriba a la izquierda.

/// Tipo de documento que el usuario dice estar copiando.
public enum TipoDocumento: String, Codable, CaseIterable, Sendable, Identifiable {
    case dniAnverso, dniReverso, tieAnverso, tieReverso, pasaporteES, pasaporteGB
    case permisoGBAnverso, permisoGBReverso, otro

    public var id: String { rawValue }

    /// Texto en español, que es también la clave de localización de la app.
    public var claveNombre: String {
        switch self {
        case .dniAnverso: return "DNI (anverso)"
        case .dniReverso: return "DNI (reverso)"
        case .tieAnverso: return "TIE (anverso)"
        case .tieReverso: return "TIE (reverso)"
        case .pasaporteES: return "Pasaporte español"
        case .pasaporteGB: return "Pasaporte británico"
        case .permisoGBAnverso: return "Permiso de conducir británico (anverso)"
        case .permisoGBReverso: return "Permiso de conducir británico (reverso)"
        case .otro: return "Otro documento"
        }
    }

    /// Nombre en inglés, para quien no use el catálogo de cadenas.
    public var nombreEN: String {
        switch self {
        case .dniAnverso: return "Spanish ID card (front)"
        case .dniReverso: return "Spanish ID card (back)"
        case .tieAnverso: return "Spanish residence card (front)"
        case .tieReverso: return "Spanish residence card (back)"
        case .pasaporteES: return "Spanish passport"
        case .pasaporteGB: return "British passport"
        case .permisoGBAnverso: return "UK driving licence (front)"
        case .permisoGBReverso: return "UK driving licence (back)"
        case .otro: return "Other document"
        }
    }

    /// Regiones en las que se ofrece este tipo.
    public var regiones: [Region] {
        switch self {
        case .dniAnverso, .dniReverso, .tieAnverso, .tieReverso, .pasaporteES: return [.es]
        case .pasaporteGB, .permisoGBAnverso, .permisoGBReverso: return [.gb]
        case .otro: return [.es, .gb]
        }
    }

    /// La otra cara del mismo documento, si la tiene.
    public var otraCara: TipoDocumento? {
        switch self {
        case .dniAnverso: return .dniReverso
        case .dniReverso: return .dniAnverso
        case .tieAnverso: return .tieReverso
        case .tieReverso: return .tieAnverso
        case .permisoGBAnverso: return .permisoGBReverso
        case .permisoGBReverso: return .permisoGBAnverso
        case .pasaporteES, .pasaporteGB, .otro: return nil
        }
    }
}

/// Región de uso: decide qué tipos y finalidades se ofrecen.
public enum Region: String, Codable, CaseIterable, Sendable {
    case es = "ES"
    case gb = "GB"

    /// GB si el código de región es «GB»; España en cualquier otro caso (PLAN 7.3).
    public init(codigoRegion: String?) {
        self = (codigoRegion?.uppercased() == "GB") ? .gb : .es
    }
}

/// Qué es lo que hay dentro de una zona.
public enum CategoriaCampo: String, Codable, CaseIterable, Sendable {
    case foto, firma, nombre, numeroDocumento, numeroSoporte, can, fechaNacimiento
    case fechaExpedicion, fechaValidez, sexo, nacionalidad, domicilio, lugarNacimiento
    case padres, mrz, codigoBarras, categoriasPermiso, otro
    // Solo en el modo «Antes de enviar».
    case cara, matricula, texto

    /// Texto en español, que es también la clave de localización de la app.
    public var claveNombre: String {
        switch self {
        case .foto: return "Foto"
        case .firma: return "Firma"
        case .nombre: return "Nombre y apellidos"
        case .numeroDocumento: return "Número de documento"
        case .numeroSoporte: return "Número de soporte"
        case .can: return "CAN"
        case .fechaNacimiento: return "Fecha de nacimiento"
        case .fechaExpedicion: return "Fecha de expedición"
        case .fechaValidez: return "Fecha de validez"
        case .sexo: return "Sexo"
        case .nacionalidad: return "Nacionalidad"
        case .domicilio: return "Domicilio"
        case .lugarNacimiento: return "Lugar de nacimiento"
        case .padres: return "Nombre de los padres"
        case .mrz: return "Líneas de lectura mecánica (MRZ)"
        case .codigoBarras: return "Código de barras o QR"
        case .categoriasPermiso: return "Categorías del permiso"
        case .otro: return "Otra zona"
        case .cara: return "Cara"
        case .matricula: return "Posible matrícula"
        case .texto: return "Texto"
        }
    }

    public var nombreEN: String {
        switch self {
        case .foto: return "Photo"
        case .firma: return "Signature"
        case .nombre: return "Full name"
        case .numeroDocumento: return "Document number"
        case .numeroSoporte: return "Card support number"
        case .can: return "CAN"
        case .fechaNacimiento: return "Date of birth"
        case .fechaExpedicion: return "Date of issue"
        case .fechaValidez: return "Expiry date"
        case .sexo: return "Sex"
        case .nacionalidad: return "Nationality"
        case .domicilio: return "Address"
        case .lugarNacimiento: return "Place of birth"
        case .padres: return "Parents' names"
        case .mrz: return "Machine-readable lines (MRZ)"
        case .codigoBarras: return "Barcode or QR code"
        case .categoriasPermiso: return "Licence categories"
        case .otro: return "Other area"
        case .cara: return "Face"
        case .matricula: return "Possible number plate"
        case .texto: return "Text"
        }
    }
}

/// Un campo de una plantilla de documento.
public struct CampoPlantilla: Codable, Hashable, Sendable, Identifiable {
    /// Identificador único dentro de la plantilla, p. ej. `dni.anverso.can`.
    public var id: String
    public var categoria: CategoriaCampo
    public var rect: RectNorm
    /// Ampliación por cada lado, en unidades normalizadas del documento. Por defecto 0,02.
    public var margen: Double

    public init(id: String, categoria: CategoriaCampo, rect: RectNorm, margen: Double = 0.02) {
        self.id = id
        self.categoria = categoria
        self.rect = rect
        self.margen = margen
    }

    private enum CodingKeys: String, CodingKey { case id, categoria, rect, margen }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        categoria = try c.decode(CategoriaCampo.self, forKey: .categoria)
        rect = try c.decode(RectNorm.self, forKey: .rect)
        margen = try c.decodeIfPresent(Double.self, forKey: .margen) ?? 0.02
    }
}

/// Dónde suele estar cada campo en un tipo de documento.
public struct Plantilla: Codable, Hashable, Sendable {
    public var tipo: TipoDocumento
    public var version: Int
    /// Ancho / alto esperado (ID-1 = 1,586; página de pasaporte = 1,42).
    public var proporcion: Double
    public var campos: [CampoPlantilla]
    /// De dónde salen las medidas.
    public var fuente: String
    /// Modelo del documento («DNI 4.0») cuando un tipo tiene varios; `nil` si solo hay uno.
    public var variante: String?
    /// `true` si las posiciones se midieron sobre un espécimen publicado por un organismo.
    /// Aun así son una propuesta: la foto, el recorte y el modelo cambian el encaje.
    public var contrastada: Bool?

    public init(tipo: TipoDocumento, version: Int, proporcion: Double, campos: [CampoPlantilla], fuente: String,
                variante: String? = nil, contrastada: Bool? = nil) {
        self.tipo = tipo
        self.version = version
        self.proporcion = proporcion
        self.campos = campos
        self.fuente = fuente
        self.variante = variante
        self.contrastada = contrastada
    }
}

public enum OrigenZona: String, Codable, Sendable {
    case plantilla, ocr, cara, matricula, codigo, manual
}

/// Cómo se tapa una zona. Solo hay relleno opaco: un mosaico o un desenfoque conservan
/// información de lo que había debajo y pueden revertirse en parte.
public enum EstiloTapado: String, Codable, Sendable {
    case opaco
}

/// Un rectángulo que se puede tapar.
public struct Zona: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var rect: RectNorm
    public var categoria: CategoriaCampo
    public var origen: OrigenZona
    public var activa: Bool
    public var estilo: EstiloTapado
    /// `true` si algo leído o detectado en la imagen confirma la posición. Una zona que solo
    /// sale de la plantilla es una propuesta y puede no encajar.
    public var localizada: Bool

    public init(
        id: UUID = UUID(), rect: RectNorm, categoria: CategoriaCampo, origen: OrigenZona,
        activa: Bool = true, estilo: EstiloTapado = .opaco, localizada: Bool = false
    ) {
        self.id = id
        self.rect = rect
        self.categoria = categoria
        self.origen = origen
        self.activa = activa
        self.estilo = estilo
        self.localizada = localizada
    }

    /// Zona nueva dibujada por el usuario.
    public static func manual(_ rect: RectNorm) -> Zona {
        Zona(rect: rect.recortado, categoria: .otro, origen: .manual, activa: true, estilo: .opaco)
    }
}

/// Para qué se entrega la copia. Fija qué se tapa de entrada y el texto de la marca.
public struct Finalidad: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    /// Nombre en español; es también la clave de localización de la app.
    public var claveNombre: String
    public var nombreEN: String
    public var categoriasTapadas: [CategoriaCampo]
    /// Si es `true` no se tapa nada: solo se añade la marca.
    public var copiaCompleta: Bool
    /// Aviso en español (clave de localización) o `nil`.
    public var claveAviso: String?
    public var avisoEN: String?
    /// Se abre en Safari. El núcleo no hace peticiones de red.
    public var urlFuente: String?
    public var regiones: [String]

    public init(
        id: String, claveNombre: String, nombreEN: String, categoriasTapadas: [CategoriaCampo],
        copiaCompleta: Bool = false, claveAviso: String? = nil, avisoEN: String? = nil,
        urlFuente: String? = nil, regiones: [String]
    ) {
        self.id = id
        self.claveNombre = claveNombre
        self.nombreEN = nombreEN
        self.categoriasTapadas = categoriasTapadas
        self.copiaCompleta = copiaCompleta
        self.claveAviso = claveAviso
        self.avisoEN = avisoEN
        self.urlFuente = urlFuente
        self.regiones = regiones
    }

    /// Nombre para escribir en la marca de agua.
    public func nombre(idioma: IdiomaMarca) -> String {
        idioma == .en ? nombreEN : claveNombre
    }

    /// ¿Se tapa de entrada esta categoría?
    public func tapa(_ categoria: CategoriaCampo) -> Bool {
        !copiaCompleta && categoriasTapadas.contains(categoria)
    }
}

public enum IntensidadMarca: String, Codable, CaseIterable, Sendable {
    case sutil, normal, fuerte

    /// Opacidad del texto de la marca (PLAN 7.6). Son mínimos: no bajar.
    public var opacidad: Double {
        switch self {
        case .sutil: return 0.22
        case .normal: return 0.34
        case .fuerte: return 0.50
        }
    }
}

/// Idioma del texto fijo de la marca («COPIA · solo para» / «COPY · only for»).
public enum IdiomaMarca: String, Codable, CaseIterable, Sendable {
    case es, en
}

public struct AjustesMarca: Codable, Hashable, Sendable {
    /// Máx. 60 caracteres (se recorta al componer el texto).
    public var destinatario: String
    /// Máx. 60 caracteres.
    public var finalidad: String
    public var fecha: Date
    /// P. ej. `TL-7K4Q-2M9X`. Ver `CodigoCopia.nuevo()`.
    public var codigoCopia: String
    public var intensidad: IntensidadMarca
    public var grises: Bool
    public var idioma: IdiomaMarca

    public init(
        destinatario: String, finalidad: String, fecha: Date = Date(),
        codigoCopia: String = CodigoCopia.nuevo(), intensidad: IntensidadMarca = .normal,
        grises: Bool = false, idioma: IdiomaMarca = .es
    ) {
        self.destinatario = destinatario
        self.finalidad = finalidad
        self.fecha = fecha
        self.codigoCopia = codigoCopia
        self.intensidad = intensidad
        self.grises = grises
        self.idioma = idioma
    }
}

/// Qué metadatos traía (o trae) un archivo de imagen.
public struct InformeMetadatos: Hashable, Sendable {
    public var teniaUbicacion: Bool
    public var teniaFecha: Bool
    public var teniaDispositivo: Bool
    /// Claves sensibles encontradas, p. ej. `{GPS}.Latitude`. Vacío si no hay ninguna.
    public var claves: [String]

    public init(teniaUbicacion: Bool = false, teniaFecha: Bool = false, teniaDispositivo: Bool = false, claves: [String] = []) {
        self.teniaUbicacion = teniaUbicacion
        self.teniaFecha = teniaFecha
        self.teniaDispositivo = teniaDispositivo
        self.claves = claves
    }

    public static let vacio = InformeMetadatos()

    /// `true` si no hay nada que identifique lugar, momento ni aparato.
    public var limpio: Bool { !teniaUbicacion && !teniaFecha && !teniaDispositivo && claves.isEmpty }
}

/// Avisos que puede dar la comprobación. La interfaz los traduce.
public enum AvisoComprobacion: String, Codable, Sendable {
    /// El OCR no pudo ejecutarse: no se puede afirmar que lo tapado no se lee.
    case lecturaNoDisponible
    /// La marca cubre menos celdas de las esperadas.
    case marcaEscasa
    /// No se pudo abrir el archivo exportado.
    case archivoIlegible
}

/// Resultado de volver a leer el archivo exportado (PLAN 7.1, ampliado).
public struct ResultadoComprobacion: Hashable, Sendable {
    public var metadatosLimpios: Bool
    /// Categorías tapadas cuyo texto se ha vuelto a leer en la salida. Debe estar vacío.
    public var cadenasSensiblesEncontradas: [CategoriaCampo]
    /// Zonas opacas cuyos píxeles se han comprobado y están tapados.
    public var zonasVerificadas: Int
    /// Zonas opacas cuyos píxeles NO están tapados en el archivo. Debe ser 0.
    public var zonasFallidas: Int
    /// Categorías de las zonas fallidas, sin repetir.
    public var categoriasSinTapar: [CategoriaCampo]
    /// Fracción de celdas de la rejilla 6 × 6 en las que hay marca (0...1).
    public var cobertura: Double
    /// Si la copia debía llevar marca.
    public var marcaEsperada: Bool
    /// Si el OCR pudo ejecutarse sobre la salida.
    public var lecturaComprobada: Bool
    /// Metadatos sensibles encontrados en la salida (vacío si está limpia).
    public var metadatos: InformeMetadatos
    public var avisos: [AvisoComprobacion]

    public init(
        metadatosLimpios: Bool, cadenasSensiblesEncontradas: [CategoriaCampo], zonasVerificadas: Int,
        zonasFallidas: Int, cobertura: Double, marcaEsperada: Bool, lecturaComprobada: Bool,
        metadatos: InformeMetadatos, avisos: [AvisoComprobacion],
        categoriasSinTapar: [CategoriaCampo] = []
    ) {
        self.metadatosLimpios = metadatosLimpios
        self.cadenasSensiblesEncontradas = cadenasSensiblesEncontradas
        self.zonasVerificadas = zonasVerificadas
        self.zonasFallidas = zonasFallidas
        self.categoriasSinTapar = categoriasSinTapar
        self.cobertura = cobertura
        self.marcaEsperada = marcaEsperada
        self.lecturaComprobada = lecturaComprobada
        self.metadatos = metadatos
        self.avisos = avisos
    }

    /// Cobertura mínima de la marca para darla por buena.
    public static let coberturaMinima = 0.85

    public var marcaCorrecta: Bool { !marcaEsperada || cobertura >= Self.coberturaMinima }
    public var lecturaCorrecta: Bool { cadenasSensiblesEncontradas.isEmpty && zonasFallidas == 0 }

    /// `true` si se puede compartir: sin metadatos, nada tapado legible y la marca puesta.
    public var apta: Bool {
        metadatosLimpios && lecturaCorrecta && marcaCorrecta && !avisos.contains(.archivoIlegible)
    }
}

public enum FormatoSalida: String, Codable, CaseIterable, Sendable {
    case jpeg, pdf

    public var extensionArchivo: String { self == .jpeg ? "jpg" : "pdf" }
}

/// Lado mayor de la imagen exportada, en píxeles.
public enum TamanoSalida: Int, Codable, CaseIterable, Sendable {
    case pequeno = 1600
    case normal = 2000
    case grande = 2600
}

/// Una copia entregada. No contiene imágenes, números de documento ni texto leído.
public struct EntradaRegistro: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var fecha: Date
    /// `"documento"` o `"foto"`.
    public var modo: String
    public var tipoDocumento: TipoDocumento?
    public var destinatario: String
    public var finalidad: String
    public var codigoCopia: String
    public var categoriasTapadas: [CategoriaCampo]
    public var grises: Bool
    /// `"jpeg"` o `"pdf"`.
    public var formato: String
    public var borradoPedido: Date?
    public var avisoBorrado: Date?
    /// Máx. 280 caracteres (se recorta al guardar).
    public var notas: String

    public static let modoDocumento = "documento"
    public static let modoFoto = "foto"
    public static let maximoNotas = 280

    public init(
        id: UUID = UUID(), fecha: Date = Date(), modo: String, tipoDocumento: TipoDocumento? = nil,
        destinatario: String, finalidad: String, codigoCopia: String,
        categoriasTapadas: [CategoriaCampo] = [], grises: Bool = false, formato: String = "jpeg",
        borradoPedido: Date? = nil, avisoBorrado: Date? = nil, notas: String = ""
    ) {
        self.id = id
        self.fecha = fecha
        self.modo = modo
        self.tipoDocumento = tipoDocumento
        self.destinatario = destinatario
        self.finalidad = finalidad
        self.codigoCopia = codigoCopia
        self.categoriasTapadas = categoriasTapadas
        self.grises = grises
        self.formato = formato
        self.borradoPedido = borradoPedido
        self.avisoBorrado = avisoBorrado
        self.notas = notas
    }
}

/// Errores del núcleo. La interfaz los traduce a un mensaje.
public enum ErrorNucleo: Error, Equatable, Sendable {
    /// El archivo no es una imagen ni un PDF que se pueda abrir.
    case formatoNoReconocido
    /// El PDF tiene contraseña.
    case pdfProtegido
    /// El PDF no tiene páginas.
    case pdfVacio
    /// No se pudo crear la imagen en memoria.
    case sinMemoria
    /// No se pudo codificar la salida.
    case codificacion
    /// No se pudo escribir en disco.
    case escritura
    /// Datos de plantilla o finalidad no válidos. El texto dice qué falla.
    case datosNoValidos(String)
    /// No hay nada que exportar.
    case nadaQueExportar
}
