import Foundation

/// Documentos y fotos ficticios para probar la app sin enseñar nada real (PLAN 9).
public enum Muestra: Hashable, Sendable, Identifiable {
    case documento(TipoDocumento)
    case foto

    /// Las ocho tarjetas con plantilla y, si viaja en el paquete, la foto de prueba.
    public static let todas: [Muestra] =
        TipoDocumento.allCases.filter { $0 != .otro }.map { Muestra.documento($0) } + (VerdadMuestras.hayFoto ? [.foto] : [])

    /// Nombre de su imagen en `Recursos/Muestras`, sin extensión, y clave en `Muestras.json`.
    var recurso: String {
        switch self {
        case .documento(let tipo): return tipo.rawValue
        case .foto: return "foto"
        }
    }

    public var id: String {
        switch self {
        case .documento(let tipo): return "documento." + tipo.rawValue
        case .foto: return "foto"
        }
    }

    public var tipo: TipoDocumento? {
        if case .documento(let tipo) = self { return tipo }
        return nil
    }

    /// Texto en español (clave de localización).
    public var claveNombre: String {
        switch self {
        case .documento(let tipo): return tipo.claveNombre
        case .foto: return "Foto de prueba"
        }
    }

    public var nombreEN: String {
        switch self {
        case .documento(let tipo): return tipo.nombreEN
        case .foto: return "Test photo"
        }
    }
}

/// Dónde está cada dato en las imágenes de muestra. El JSON sale de `Herramientas/muestras/generar.py`
/// a la vez que las imágenes, así que siempre coinciden.
enum VerdadMuestras {
    private struct Campo: Decodable {
        var categoria: CategoriaCampo
        var x, y, ancho, alto: Double
        var texto: String
    }

    private static let datos: [String: [Campo]] = {
        guard let url = Bundle.module.url(forResource: "Muestras", withExtension: "json"),
              let datos = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: [Campo]].self, from: datos)) ?? [:]
    }()

    static var hayFoto: Bool { datos["foto"] != nil }

    static func campos(_ muestra: Muestra) -> [CampoVerdad] {
        (datos[muestra.recurso] ?? []).map {
            CampoVerdad(categoria: $0.categoria, rect: RectNorm(x: $0.x, y: $0.y, ancho: $0.ancho, alto: $0.alto), texto: $0.texto)
        }
    }
}

public enum VarianteMuestra: String, Sendable, CaseIterable {
    /// La tarjeta ya enderezada.
    case plana
    /// La tarjeta girada y en perspectiva sobre un fondo, para probar el encuadre.
    case enMesa
}

/// Verdad de referencia de un campo de una muestra: dónde está y qué texto contiene.
public struct CampoVerdad: Hashable, Sendable {
    public var categoria: CategoriaCampo
    public var rect: RectNorm
    /// Vacío para la foto, la firma y los códigos.
    public var texto: String

    public init(categoria: CategoriaCampo, rect: RectNorm, texto: String) {
        self.categoria = categoria
        self.rect = rect
        self.texto = texto
    }
}

public struct MuestraGenerada: Equatable, Sendable {
    public let imagen: Imagen
    /// Campos en coordenadas de la tarjeta enderezada (en `plana`, las de la imagen).
    public let campos: [CampoVerdad]
    /// Dónde están las esquinas de la tarjeta en la imagen (`completo` en `plana`).
    public let esquinas: Cuadrilatero
    public let tipo: TipoDocumento?
    /// Cajas de las caras que hay en la imagen, si alguna.
    public let caras: [RectNorm]

    public init(imagen: Imagen, campos: [CampoVerdad], esquinas: Cuadrilatero, tipo: TipoDocumento?, caras: [RectNorm]) {
        self.imagen = imagen
        self.campos = campos
        self.esquinas = esquinas
        self.tipo = tipo
        self.caras = caras
    }

    /// Detección «perfecta» para alimentar a `DetectorSimulado`.
    public var deteccion: Deteccion {
        Deteccion(
            textos: campos.filter { !$0.texto.isEmpty }.map { TextoDetectado(texto: $0.texto, rect: $0.rect) },
            caras: caras,
            codigos: campos.filter { $0.categoria == .codigoBarras }.map { $0.rect })
    }

    public func rect(_ categoria: CategoriaCampo) -> RectNorm? {
        let rects = campos.filter { $0.categoria == categoria }.map { $0.rect }
        guard var total = rects.first else { return nil }
        for r in rects.dropFirst() { total = total.union(r) }
        return total
    }

    public func textos(_ categoria: CategoriaCampo) -> [String] {
        campos.filter { $0.categoria == categoria && !$0.texto.isEmpty }.map { $0.texto }
    }
}

/// Datos inventados de las muestras. Ninguno corresponde a una persona ni a un documento real.
public enum DatosMuestra {
    public static let dni = "12345678Z"
    public static let nie = "X1234567L"
    public static let soporte = "AAA000000"
    public static let can = "123456"
    public static let pasaporteES = "PAA000000"
    public static let pasaporteGB = "123456789"
    public static let permisoGB = "SAMPL912345AS9ZZ"
    public static let matriculaES = "1234 BCD"
    public static let matriculaGB = "AB12 CDE"

    static func rellenar(_ texto: String, _ largo: Int) -> String {
        let recortado = String(texto.prefix(largo))
        return recortado + String(repeating: "<", count: largo - recortado.count)
    }

    static func conControl(_ campo: String) -> String {
        campo + String(Analizadores.digitoControlICAO(campo) ?? 0)
    }

    /// MRZ TD1 (3 × 30) con dígitos de control válidos.
    public static func mrzTD1(tipo: String, pais: String, soporte: String, opcional: String, apellidos: String, nombre: String) -> [String] {
        let l1 = rellenar(tipo + pais + conControl(rellenar(soporte, 9)) + opcional, 30)
        let cuerpo = conControl("900101") + "F" + conControl("300101") + pais + String(repeating: "<", count: 11)
        let c1 = Array(l1), c2 = Array(cuerpo)
        let compuesto = String(c1[5..<30]) + String(c2[0..<7]) + String(c2[8..<15]) + String(c2[18..<29])
        let l2 = cuerpo + String(Analizadores.digitoControlICAO(compuesto) ?? 0)
        let l3 = rellenar(apellidos + "<<" + nombre, 30)
        return [l1, l2, l3]
    }

    /// MRZ TD3 (2 × 44) con dígitos de control válidos.
    public static func mrzTD3(pais: String, numero: String, apellidos: String, nombre: String) -> [String] {
        let l1 = rellenar("P<" + pais + apellidos + "<<" + nombre, 44)
        let personal = String(repeating: "<", count: 14)
        let cuerpo = conControl(rellenar(numero, 9)) + pais + conControl("900101") + "F" + conControl("300101") + personal + "<"
        let c = Array(cuerpo)
        let compuesto = String(c[0..<10]) + String(c[13..<20]) + String(c[21..<43])
        let l2 = cuerpo + String(Analizadores.digitoControlICAO(compuesto) ?? 0)
        return [l1, l2]
    }

    /// Líneas de la MRZ de cada tipo de documento que la lleva.
    public static func mrz(_ tipo: TipoDocumento) -> [String] {
        switch tipo {
        case .dniReverso:
            return mrzTD1(tipo: "ID", pais: "ESP", soporte: soporte, opcional: dni, apellidos: "EJEMPLO<PRUEBA", nombre: "MARTA")
        case .tieReverso:
            return mrzTD1(tipo: "IR", pais: "ESP", soporte: soporte, opcional: nie, apellidos: "EJEMPLO<PRUEBA", nombre: "MARTA")
        case .pasaporteES:
            return mrzTD3(pais: "ESP", numero: pasaporteES, apellidos: "EJEMPLO<PRUEBA", nombre: "MARTA")
        case .pasaporteGB:
            return mrzTD3(pais: "GBR", numero: pasaporteGB, apellidos: "SAMPLE", nombre: "ALEX")
        default:
            return []
        }
    }

    /// Rótulo y líneas de valor de un campo de texto. Vacío si el campo no es de texto.
    public static func valor(_ categoria: CategoriaCampo, tipo: TipoDocumento) -> (rotulo: String, lineas: [String]) {
        let gb = tipo.regiones == [.gb]
        switch categoria {
        case .nombre:
            return gb ? ("SURNAME / GIVEN NAMES", ["SAMPLE", "ALEX"]) : ("APELLIDOS / NOMBRE", ["EJEMPLO PRUEBA", "MARTA"])
        case .numeroDocumento:
            switch tipo {
            case .tieAnverso: return ("NIE", [nie])
            case .pasaporteES: return ("PASAPORTE N.", [pasaporteES])
            case .pasaporteGB: return ("PASSPORT NO.", [pasaporteGB])
            case .permisoGBAnverso: return ("5. LICENCE NO.", [permisoGB])
            default: return ("DNI", [dni])
            }
        case .numeroSoporte: return ("N. SOPORTE", [soporte])
        case .can: return ("CAN", [can])
        case .fechaNacimiento: return gb ? ("DATE OF BIRTH", ["01.01.1990"]) : ("NACIMIENTO", ["01 01 1990"])
        case .fechaExpedicion: return gb ? ("DATE OF ISSUE", ["02.02.2020"]) : ("EXPEDICION", ["02 02 2020"])
        case .fechaValidez: return gb ? ("DATE OF EXPIRY", ["03.03.2030"]) : ("VALIDEZ", ["03 03 2030"])
        case .sexo: return ("SEXO", ["F"])
        case .nacionalidad: return gb ? ("NATIONALITY", ["GBR"]) : ("NACIONALIDAD", ["ESP"])
        case .domicilio:
            return gb ? ("8. ADDRESS", ["1 INVENTED STREET", "NOWHERE ZZ99 9ZZ"]) : ("DOMICILIO", ["CALLE INVENTADA 1", "00000 NINGUNA"])
        case .lugarNacimiento: return gb ? ("PLACE OF BIRTH", ["NOWHERE"]) : ("LUGAR DE NACIMIENTO", ["NINGUNA PARTE"])
        case .padres: return ("HIJA DE", ["ALEX Y CRIS"])
        case .categoriasPermiso:
            return tipo == .permisoGBReverso
                ? ("9. CATEGORIES", ["AM  01.01.2010  03.03.2030", "B   01.01.2010  03.03.2030", "BE  01.01.2010  03.03.2030"])
                : ("9. CATEGORIES", ["AM/B/BE"])
        case .foto, .firma, .mrz, .codigoBarras, .otro, .cara, .matricula, .texto:
            return ("", [])
        }
    }
}
