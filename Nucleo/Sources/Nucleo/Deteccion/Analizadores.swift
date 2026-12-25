import Foundation

/// Un texto leído por el OCR y dónde está.
public struct TextoDetectado: Hashable, Sendable {
    public var texto: String
    public var rect: RectNorm

    public init(texto: String, rect: RectNorm) {
        self.texto = texto
        self.rect = rect
    }
}

/// Qué clase de dato ha reconocido un analizador.
public enum TipoAncla: String, Sendable, CaseIterable {
    case mrz, dni, nie, soporte, can, permisoGB, pasaporteES, pasaporteGB, fecha, matriculaES, matriculaGB
}

/// Un dato reconocido dentro de un texto, con el rectángulo aproximado que ocupa.
public struct Ancla: Hashable, Sendable {
    public var tipo: TipoAncla
    public var texto: String
    public var rect: RectNorm

    public init(tipo: TipoAncla, texto: String, rect: RectNorm) {
        self.tipo = tipo
        self.texto = texto
        self.rect = rect
    }
}

/// Analizadores de texto (PLAN 7.5). Funciones puras: no guardan nada.
public enum Analizadores {
    // MARK: Dígitos y letras de control

    static let letrasDNI = Array("TRWAGMYFPDXBNJZSQVHLCKE")

    /// Letra que corresponde a un número de DNI (número mod 23).
    public static func letraDNI(_ numero: Int) -> Character {
        letrasDNI[((numero % 23) + 23) % 23]
    }

    static func sonCifras<S: Sequence>(_ s: S) -> Bool where S.Element == Character {
        s.allSatisfy { $0.isASCII && $0.isNumber }
    }

    /// ¿Es un DNI con la letra correcta? Admite un guion o espacio antes de la letra.
    public static func esDNIValido(_ texto: String) -> Bool {
        let t = compacto(texto)
        guard t.count == 9, sonCifras(t.prefix(8)), let numero = Int(t.prefix(8)), let letra = t.last else {
            return false
        }
        return letraDNI(numero) == letra
    }

    /// ¿Es un NIE con la letra correcta? X → 0, Y → 1, Z → 2.
    public static func esNIEValido(_ texto: String) -> Bool {
        let t = compacto(texto)
        guard t.count == 9, let primera = t.first, let letra = t.last else { return false }
        let prefijo: String
        switch primera {
        case "X": prefijo = "0"
        case "Y": prefijo = "1"
        case "Z": prefijo = "2"
        default: return false
        }
        let cifras = String(t.dropFirst().prefix(7))
        guard sonCifras(cifras), let numero = Int(prefijo + cifras) else { return false }
        return letraDNI(numero) == letra
    }

    /// Dígito de control ICAO 9303 (pesos 7, 3, 1; `<` vale 0; A = 10 … Z = 35).
    /// Devuelve `nil` si hay un carácter que no pertenece a la MRZ.
    public static func digitoControlICAO(_ texto: String) -> Int? {
        let pesos = [7, 3, 1]
        var suma = 0
        for (i, c) in texto.enumerated() {
            let valor: Int
            if c == "<" {
                valor = 0
            } else if let ascii = c.asciiValue, ascii >= 48, ascii <= 57 {
                valor = Int(ascii) - 48
            } else if let ascii = c.asciiValue, ascii >= 65, ascii <= 90 {
                valor = Int(ascii) - 55
            } else {
                return nil
            }
            suma += valor * pesos[i % 3]
        }
        return suma % 10
    }

    // MARK: MRZ

    /// ¿Parece una línea de MRZ? TD1 (unos 30 caracteres) o TD3 (unos 44), con al menos dos `<`.
    public static func esLineaMRZ(_ texto: String) -> Bool {
        let t = normalizarMRZ(texto)
        guard t.allSatisfy({ ($0.isASCII && ($0.isNumber || $0.isUppercase)) || $0 == "<" }) else { return false }
        let relleno = t.filter { $0 == "<" }.count
        guard relleno >= 2 else { return false }
        if (28...32).contains(t.count) || (42...46).contains(t.count) { return true }
        // El OCR suele comerse parte del relleno: una línea larga con mucho `<` también cuenta.
        return t.count >= 20 && relleno >= 5
    }

    static func normalizarMRZ(_ texto: String) -> String {
        var t = ""
        for c in texto.uppercased() where !c.isWhitespace {
            // El OCR confunde el relleno con comillas angulares.
            if c == "«" || c == "‹" { t.append("<") } else { t.append(c) }
        }
        return t
    }

    /// Zona de la MRZ: unión de las líneas reconocidas, a todo el ancho del documento.
    public static func mrz(en textos: [TextoDetectado]) -> Ancla? {
        let lineas = textos.filter { esLineaMRZ($0.texto) }
        guard let primera = lineas.first else { return nil }
        var rect = primera.rect
        for linea in lineas.dropFirst() { rect = rect.union(linea.rect) }
        let ancho = RectNorm(x: 0, y: rect.y, ancho: 1, alto: rect.alto)
        let orden = lineas.sorted { $0.rect.y < $1.rect.y }
        return Ancla(tipo: .mrz, texto: orden.map { normalizarMRZ($0.texto) }.joined(separator: "\n"), rect: ancho)
    }

    static func controlCorrecto(_ campo: String, _ digito: Character) -> Bool {
        guard let d = digitoControlICAO(campo), let esperado = digito.wholeNumberValue else { return false }
        return d == esperado
    }

    /// ¿Son coherentes los dígitos de control de una MRZ TD1 (3 × 30)?
    public static func mrzTD1Valida(_ lineas: [String]) -> Bool {
        guard lineas.count == 3, lineas.allSatisfy({ $0.count == 30 }) else { return false }
        let l1 = Array(lineas[0]), l2 = Array(lineas[1])
        let documento = controlCorrecto(String(l1[5..<14]), l1[14])
        let nacimiento = controlCorrecto(String(l2[0..<6]), l2[6])
        let validez = controlCorrecto(String(l2[8..<14]), l2[14])
        let compuesto = String(l1[5..<30]) + String(l2[0..<7]) + String(l2[8..<15]) + String(l2[18..<29])
        let global = controlCorrecto(compuesto, l2[29])
        return documento && nacimiento && validez && global
    }

    /// ¿Son coherentes los dígitos de control de una MRZ TD3 (2 × 44)?
    public static func mrzTD3Valida(_ lineas: [String]) -> Bool {
        guard lineas.count == 2, lineas.allSatisfy({ $0.count == 44 }) else { return false }
        let l2 = Array(lineas[1])
        let documento = controlCorrecto(String(l2[0..<9]), l2[9])
        let nacimiento = controlCorrecto(String(l2[13..<19]), l2[19])
        let validez = controlCorrecto(String(l2[21..<27]), l2[27])
        let personal: Bool
        if l2[42] == "<" {
            personal = digitoControlICAO(String(l2[28..<42])) == 0
        } else {
            personal = controlCorrecto(String(l2[28..<42]), l2[42])
        }
        let compuesto = String(l2[0..<10]) + String(l2[13..<20]) + String(l2[21..<43])
        let global = controlCorrecto(compuesto, l2[43])
        return documento && nacimiento && validez && personal && global
    }

    // MARK: Expresiones

    static let patrones: [TipoAncla: String] = [
        // Sin límite de palabra por delante: el OCR pega el rótulo («DNI99999999R»). La
        // letra de control evita los falsos positivos.
        .dni: #"(?<!\d)\d{8}[ -]?[A-Z](?![A-Z0-9])"#,
        .nie: #"\b[XYZ][ -]?\d{7}[ -]?[A-Z]\b"#,
        // DNI: tres letras y seis cifras (los antiguos, con guion). Tarjetas de extranjero: E y ocho cifras.
        .soporte: #"\b(?:[A-Z]{3}-?\d{6}|E\d{8})\b"#,
        .can: #"\b\d{6}\b"#,
        .permisoGB: #"\b[A-Z9]{5}\d{6}[A-Z9]{2}\d[A-Z]{2}\b"#,
        .pasaporteES: #"\b[A-Z]{3}\d{6}\b"#,
        .pasaporteGB: #"\b\d{9}\b"#,
        // Numérica, o con el mes en letra y en dos idiomas como en los pasaportes («18 SEP /SEPT 99»).
        .fecha: #"\b(?:\d{2}[ ./-]\d{2}[ ./-]\d{4}|\d{2} ?[A-Z]{3,4}\.? ?/ ?[A-Z]{3,4}\.? ?\d{2}(?:\d{2})?)\b"#,
        .matriculaES: #"\b\d{4}[ -]?[BCDFGHJKLMNPRSTVWXYZ]{3}\b"#,
        .matriculaGB: #"\b[A-Z]{2}\d{2}\s?[A-Z]{3}\b"#
    ]

    static func expresion(_ tipo: TipoAncla) -> NSRegularExpression? {
        guard let patron = patrones[tipo] else { return nil }
        return try? NSRegularExpression(pattern: patron)
    }

    /// Todas las apariciones de un tipo de dato en los textos. Aplica las validaciones de
    /// letra (DNI, NIE). El rectángulo se estima por la posición de los caracteres en la línea.
    public static func buscar(_ tipo: TipoAncla, en textos: [TextoDetectado]) -> [Ancla] {
        if tipo == .mrz { return mrz(en: textos).map { [$0] } ?? [] }
        guard let expresion = expresion(tipo) else { return [] }
        var anclas: [Ancla] = []
        for texto in textos {
            let mayusculas = texto.texto.uppercased()
            let ns = mayusculas as NSString
            guard ns.length > 0 else { continue }
            for coincidencia in expresion.matches(in: mayusculas, range: NSRange(location: 0, length: ns.length)) {
                let trozo = ns.substring(with: coincidencia.range)
                if tipo == .dni && !esDNIValido(trozo) { continue }
                if tipo == .nie && !esNIEValido(trozo) { continue }
                let inicio = Double(coincidencia.range.location) / Double(ns.length)
                let largo = Double(coincidencia.range.length) / Double(ns.length)
                // Margen de un carácter por cada lado: la posición es una estimación.
                let holgura = 1.0 / Double(ns.length)
                let x0 = max(inicio - holgura, 0), x1 = min(inicio + largo + holgura, 1)
                let rect = RectNorm(
                    x: texto.rect.x + texto.rect.ancho * x0, y: texto.rect.y,
                    ancho: texto.rect.ancho * (x1 - x0), alto: texto.rect.alto)
                anclas.append(Ancla(tipo: tipo, texto: compacto(trozo), rect: rect))
            }
        }
        return anclas
    }

    /// ¿Casa el texto entero con el patrón del tipo (y con su validación)?
    public static func casa(_ texto: String, _ tipo: TipoAncla) -> Bool {
        let anclas = buscar(tipo, en: [TextoDetectado(texto: texto, rect: .completo)])
        return anclas.contains { $0.texto == compacto(texto) }
    }

    /// Una fecha numérica (dd mm aaaa) como número comparable aaaammdd. `nil` si no es numérica
    /// o si el año solo tiene dos cifras: no se adivina el siglo.
    static func valorFecha(_ texto: String) -> Int? {
        let cifras = texto.filter { $0.isASCII && $0.isNumber }
        guard cifras.count == 8, !texto.contains(where: { $0.isLetter }),
              let dia = Int(cifras.prefix(2)), let mes = Int(cifras.dropFirst(2).prefix(2)), let ano = Int(cifras.suffix(4)),
              (1...31).contains(dia), (1...12).contains(mes) else { return nil }
        return ano * 10_000 + mes * 100 + dia
    }

    /// Posibles matrículas españolas y británicas en los textos de una foto.
    public static func matriculas(en textos: [TextoDetectado], regiones: [Region] = [.es, .gb]) -> [Ancla] {
        var anclas: [Ancla] = []
        if regiones.contains(.es) { anclas += buscar(.matriculaES, en: textos) }
        if regiones.contains(.gb) { anclas += buscar(.matriculaGB, en: textos) }
        return anclas
    }

    /// Anclas útiles para un tipo de documento (PLAN 7.5).
    public static func anclas(para tipo: TipoDocumento, en textos: [TextoDetectado]) -> [Ancla] {
        var anclas: [Ancla] = []
        let sinMRZ = textos.filter { !esLineaMRZ($0.texto) }
        anclas += buscar(.mrz, en: textos)
        anclas += buscar(.fecha, en: sinMRZ)
        switch tipo {
        case .dniAnverso, .dniReverso:
            anclas += buscar(.dni, en: sinMRZ)
            anclas += buscar(.soporte, en: sinMRZ)
        case .tieAnverso, .tieReverso:
            anclas += buscar(.nie, en: sinMRZ)
            anclas += buscar(.soporte, en: sinMRZ)
        case .pasaporteES:
            anclas += buscar(.pasaporteES, en: sinMRZ)
        case .pasaporteGB:
            anclas += buscar(.pasaporteGB, en: sinMRZ)
        case .permisoGBAnverso, .permisoGBReverso:
            anclas += buscar(.permisoGB, en: sinMRZ)
        case .otro:
            anclas += buscar(.dni, en: sinMRZ)
            anclas += buscar(.nie, en: sinMRZ)
            anclas += buscar(.permisoGB, en: sinMRZ)
        }
        if tipo == .dniAnverso || tipo == .tieAnverso {
            // El CAN son seis cifras en el cuarto inferior derecho del anverso.
            anclas += buscar(.can, en: sinMRZ).filter { $0.rect.centro.x > 0.5 && $0.rect.centro.y > 0.5 }
        }
        return anclas
    }

    /// Categoría de campo a la que corresponde un ancla. Las fechas no la tienen por sí
    /// solas: la decide la plantilla.
    public static func categoria(de tipo: TipoAncla) -> CategoriaCampo? {
        switch tipo {
        case .mrz: return .mrz
        case .dni, .nie, .permisoGB, .pasaporteES, .pasaporteGB: return .numeroDocumento
        case .soporte: return .numeroSoporte
        case .can: return .can
        case .fecha: return nil
        case .matriculaES, .matriculaGB: return .matricula
        }
    }

    // MARK: Comparación de cadenas (para la comprobación)

    /// Mayúsculas, sin espacios ni signos de separación.
    public static func compacto(_ texto: String) -> String {
        String(texto.uppercased().filter { !$0.isWhitespace && $0 != "-" && $0 != "." })
    }

    /// ¿Aparece `aguja` dentro de `pajar` con una distancia de edición de como mucho
    /// `distancia`? Se compara sin espacios y en mayúsculas.
    public static func aparece(_ aguja: String, en pajar: String, distancia: Int = 1) -> Bool {
        let a = Array(compacto(aguja)), p = Array(compacto(pajar))
        guard !a.isEmpty, !p.isEmpty else { return false }
        // Algoritmo de Sellers: distancia de edición contra cualquier subcadena del pajar.
        var anterior = [Int](0...a.count)
        var actual = [Int](repeating: 0, count: a.count + 1)
        for c in p {
            actual[0] = 0
            for i in 1...a.count {
                let coste = a[i - 1] == c ? 0 : 1
                actual[i] = min(anterior[i - 1] + coste, anterior[i] + 1, actual[i - 1] + 1)
            }
            if actual[a.count] <= distancia { return true }
            swap(&anterior, &actual)
        }
        return false
    }
}
