import CoreGraphics
import Foundation

// Tipos de la capa de interfaz. Tienen nombres distintos de los del paquete `Nucleo` a
// propósito: las vistas dependen solo de este fichero y un adaptador traduce a `Nucleo`.

/// Rectángulo normalizado (0 a 1) sobre la imagen enderezada, origen arriba a la izquierda.
struct Rect01: Hashable, Sendable, Codable {
    var x: Double
    var y: Double
    var ancho: Double
    var alto: Double

    var cg: CGRect { CGRect(x: x, y: y, width: ancho, height: alto) }

    init(x: Double, y: Double, ancho: Double, alto: Double) {
        self.x = x
        self.y = y
        self.ancho = ancho
        self.alto = alto
    }

    init(_ r: CGRect) {
        self.init(x: r.minX, y: r.minY, ancho: r.width, alto: r.height)
    }

    /// Recortado a 0...1 y con un tamaño mínimo.
    func acotado(minimo: Double = 0.02) -> Rect01 {
        let an = min(max(ancho, minimo), 1)
        let al = min(max(alto, minimo), 1)
        let nx = min(max(x, 0), 1 - an)
        let ny = min(max(y, 0), 1 - al)
        return Rect01(x: nx, y: ny, ancho: an, alto: al)
    }

    func en(_ marco: CGRect) -> CGRect {
        CGRect(x: marco.minX + x * marco.width, y: marco.minY + y * marco.height,
               width: ancho * marco.width, height: alto * marco.height)
    }
}

/// Cuatro esquinas normalizadas (origen arriba a la izquierda) para el encuadre.
struct Cuadro: Equatable, Sendable {
    var supIzq: CGPoint
    var supDer: CGPoint
    var infDer: CGPoint
    var infIzq: CGPoint

    static let porDefecto = Cuadro(supIzq: CGPoint(x: 0.05, y: 0.05), supDer: CGPoint(x: 0.95, y: 0.05),
                                   infDer: CGPoint(x: 0.95, y: 0.95), infIzq: CGPoint(x: 0.05, y: 0.95))
    static let completo = Cuadro(supIzq: CGPoint(x: 0, y: 0), supDer: CGPoint(x: 1, y: 0),
                                 infDer: CGPoint(x: 1, y: 1), infIzq: CGPoint(x: 0, y: 1))

    var puntos: [CGPoint] { [supIzq, supDer, infDer, infIzq] }

    subscript(indice: Int) -> CGPoint {
        get { puntos[indice] }
        set {
            switch indice {
            case 0: supIzq = newValue
            case 1: supDer = newValue
            case 2: infDer = newValue
            default: infIzq = newValue
            }
        }
    }
}

enum ClaseDocumento: String, CaseIterable, Identifiable, Sendable, Codable {
    case dniAnverso, dniReverso, tieAnverso, tieReverso, pasaporteES, pasaporteGB
    case permisoGBAnverso, permisoGBReverso, otro

    var id: String { rawValue }

    var nombre: String {
        switch self {
        case .dniAnverso: return L("DNI (anverso)")
        case .dniReverso: return L("DNI (reverso)")
        case .tieAnverso: return L("TIE (anverso)")
        case .tieReverso: return L("TIE (reverso)")
        case .pasaporteES: return L("Pasaporte español")
        case .pasaporteGB: return L("Pasaporte británico")
        case .permisoGBAnverso: return L("Permiso de conducir británico (anverso)")
        case .permisoGBReverso: return L("Permiso de conducir británico (reverso)")
        case .otro: return L("Otro documento")
        }
    }
}

enum ClaseCampo: String, CaseIterable, Identifiable, Sendable, Codable {
    case foto, firma, nombre, numeroDocumento, numeroSoporte, can, fechaNacimiento
    case fechaExpedicion, fechaValidez, sexo, nacionalidad, domicilio, lugarNacimiento
    case padres, mrz, codigoBarras, categoriasPermiso, otro
    // Solo en el modo «Antes de enviar».
    case cara, matricula, texto

    var id: String { rawValue }

    var nombre: String {
        switch self {
        case .foto: return L("Foto")
        case .firma: return L("Firma")
        case .nombre: return L("Nombre y apellidos")
        case .numeroDocumento: return L("Número de documento")
        case .numeroSoporte: return L("Número de soporte")
        case .can: return L("CAN")
        case .fechaNacimiento: return L("Fecha de nacimiento")
        case .fechaExpedicion: return L("Fecha de expedición")
        case .fechaValidez: return L("Fecha de validez")
        case .sexo: return L("Sexo")
        case .nacionalidad: return L("Nacionalidad")
        case .domicilio: return L("Domicilio")
        case .lugarNacimiento: return L("Lugar de nacimiento")
        case .padres: return L("Nombre de los padres")
        case .mrz: return L("Líneas de lectura mecánica (MRZ)")
        case .codigoBarras: return L("Código de barras o QR")
        case .categoriasPermiso: return L("Categorías del permiso")
        case .otro: return L("Zona añadida a mano")
        case .cara: return L("Cara")
        case .matricula: return L("Posible matrícula")
        case .texto: return L("Texto")
        }
    }
}

enum OrigenZonaLienzo: String, Sendable, Codable {
    case plantilla, lectura, cara, matricula, texto, codigo, manual
}

/// De dónde sale la posición de una zona. Lo que solo viene de una plantilla es una propuesta.
enum PosicionZona: String, Sendable, Codable {
    case aproximada, encontrada, aMano
}

/// Zona que el usuario ve y edita sobre el lienzo.
struct ZonaLienzo: Identifiable, Hashable, Sendable {
    var id = UUID()
    var rect: Rect01
    var campo: ClaseCampo
    var origen: OrigenZonaLienzo
    var activa: Bool
    var posicion: PosicionZona = .aMano

    /// «Otro» es una zona manual o, si salió de la lectura, un dato que no se sabe de qué campo es.
    var nombre: String { campo == .otro && origen != .manual ? L("Fecha sin identificar") : campo.nombre }
}

/// Qué metadatos traía la imagen de origen.
struct MetadatosVistos: Sendable, Equatable {
    var ubicacion = false
    var fecha = false
    var dispositivo = false

    static let ninguno = MetadatosVistos()
}

/// Imagen ya decodificada (orientación aplicada, sRGB) y lo que traía.
struct Entrada: @unchecked Sendable {
    let imagen: CGImage
    let metadatos: MetadatosVistos
    /// Si viene de una muestra, su identificador (para usar su verdad de referencia).
    var muestra: String?
    /// Clase de documento que sugiere la muestra.
    var claseSugerida: ClaseDocumento?
}

/// Una cara de la copia con todo lo que hace falta para componerla, exportarla y comprobarla.
struct PaginaCopia: Sendable {
    let carga: Entrada
    var zonas: [ZonaLienzo]
    var marca: DatosMarca?
    var grises: Bool
    /// Tipo de documento; `nil` en las fotos.
    var clase: ClaseDocumento?

    var imagen: CGImage { carga.imagen }
}

struct MuestraInfo: Identifiable, Hashable, Sendable {
    let id: String
    let nombre: String
    let clase: ClaseDocumento?
    let esFoto: Bool
}

/// Finalidad de la copia, con criterio local (PLAN 7.3).
struct Proposito: Identifiable, Hashable, Sendable {
    let id: String
    let nombre: String
    let tapa: Set<ClaseCampo>
    let copiaCompleta: Bool
    let aviso: String?
    let fuente: URL?
    let regiones: Set<String>
}

enum FuerzaMarca: String, CaseIterable, Identifiable, Sendable, Codable {
    case sutil, normal, fuerte

    var id: String { rawValue }

    var nombre: String {
        switch self {
        case .sutil: return L("Sutil")
        case .normal: return L("Normal")
        case .fuerte: return L("Fuerte")
        }
    }

    /// Opacidades fijadas por el plan (7.6).
    var opacidad: Double {
        switch self {
        case .sutil: return 0.22
        case .normal: return 0.34
        case .fuerte: return 0.50
        }
    }
}

struct DatosMarca: Sendable, Equatable {
    var destinatario: String
    var finalidad: String
    var fecha: Date
    var codigo: String
    var fuerza: FuerzaMarca
    var grises: Bool
    var enIngles: Bool
}

enum FormatoCopia: String, CaseIterable, Identifiable, Sendable, Codable {
    case jpeg, pdf

    var id: String { rawValue }
    var nombre: String { self == .jpeg ? "JPEG" : "PDF" }
}

/// Resultado de volver a leer el archivo final.
struct InformeSalida: Sendable, Equatable {
    var metadatosLimpios: Bool
    var habiaUbicacion: Bool
    /// Campos que deberían estar tapados y todavía se leen o se ven. Debe estar vacío.
    var camposLegibles: [ClaseCampo]
    var zonasVerificadas: Int
    /// `nil` si no se pidió marca (modo foto sin marca).
    var marcaPresente: Bool?
    /// `false` si la lectura de texto no estuvo disponible: se avisa, no se da por bueno.
    var lecturaDisponible: Bool
    /// Campos tapados cuya posición nadie ha confirmado: salen de la plantilla.
    var porRevisar: [ClaseCampo] = []
    /// Veredicto del comprobador del núcleo.
    var apta: Bool

    var aprobado: Bool { apta && metadatosLimpios && camposLegibles.isEmpty && marcaPresente != false }
}

/// Copia apuntada en el registro. Nunca lleva imágenes ni datos del documento.
struct Apunte: Identifiable, Hashable, Sendable, Codable {
    var id = UUID()
    var fecha: Date
    var esDocumento: Bool
    var documento: ClaseDocumento?
    var destinatario: String
    var finalidad: String
    var codigo: String
    var tapado: [ClaseCampo]
    var grises: Bool
    var formato: FormatoCopia
    var borradoPedido: Date?
    var avisoBorrado: Date?
    var notas: String
}

enum ErrorMotor: Error, Equatable {
    case imagenIlegible
    case pdfProtegido
    case sinEspacio
    case registroIlegible
}

/// Todo lo que la interfaz pide a la lógica. La implementación real adapta el paquete `Nucleo`.
protocol Motor: Sendable {
    // Entrada
    func muestras() -> [MuestraInfo]
    func cargarMuestra(_ muestra: MuestraInfo) async throws -> Entrada
    func miniatura(de muestra: MuestraInfo) async -> CGImage?
    func cargar(datos: Data, esPDF: Bool) async throws -> Entrada
    // Encuadre
    func esquinas(en imagen: CGImage) async -> Cuadro?
    func enderezar(_ imagen: CGImage, cuadro: Cuadro) async -> CGImage
    func girar(_ imagen: CGImage) async -> CGImage
    // Zonas
    func propositos(region: String) -> [Proposito]
    /// `false` si la imagen no tiene la forma de ese documento: encuadre o tipo equivocados.
    func formaEsperada(_ imagen: CGImage, clase: ClaseDocumento) -> Bool
    /// Qué documento parece por lo que se lee, o `nil` si no está claro.
    func claseProbable(en carga: Entrada) async -> ClaseDocumento?
    func zonasDocumento(en carga: Entrada, clase: ClaseDocumento) async -> [ZonaLienzo]
    func zonasFoto(en carga: Entrada) async -> [ZonaLienzo]
    /// Solo caras (para la extensión de compartir, que no lee texto).
    func caras(en carga: Entrada) async -> [ZonaLienzo]
    // Marca
    func nuevoCodigo() -> String
    func textoMarca(_ datos: DatosMarca) -> String
    // Salida
    func componer(_ pagina: PaginaCopia, ladoMayor: Int) async -> CGImage
    func exportar(paginas: [PaginaCopia], formato: FormatoCopia, ladoMayor: Int) async throws -> [URL]
    /// Lo que se puede asegurar sin leer texto (para la extensión): ni metadatos ni datos añadidos.
    func sinMetadatos(_ archivos: [URL]) -> Bool
    /// Vuelve a leer los archivos: todas las caras, no solo la última.
    func comprobar(archivos: [URL], paginas: [PaginaCopia], formato: FormatoCopia, ladoMayor: Int) async -> InformeSalida
    func limpiarTemporales()
    // Registro
    func apuntes() async -> [Apunte]
    func guardar(_ apunte: Apunte) async throws
    func eliminar(_ id: UUID) async throws
    func borrarTodo() async
    func csv() async throws -> URL
}
