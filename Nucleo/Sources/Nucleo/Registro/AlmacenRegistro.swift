import Foundation

/// Qué pasó al abrir el registro.
public enum AvisoRegistro: Equatable, Sendable {
    /// El archivo no se podía leer: se ha apartado a esta ruta y se empieza vacío.
    case archivoCorrupto(apartadoEn: URL)
    /// El archivo es de una versión más nueva: se ha apartado y se empieza vacío.
    case versionDesconocida(Int, apartadoEn: URL)
}

public struct CargaRegistro: Equatable, Sendable {
    public var entradas: [EntradaRegistro]
    public var aviso: AvisoRegistro?
}

/// Registro de copias entregadas (PLAN 7.2): un JSON `{"v":1,"entradas":[…]}` en
/// Application Support, con escritura atómica, protección completa y fuera de las copias de
/// seguridad. No guarda imágenes ni datos del documento.
public actor AlmacenRegistro {
    public static let versionActual = 1
    public static let nombreArchivo = "registro.json"

    struct Archivo: Codable {
        var v: Int
        var entradas: [EntradaRegistro]
    }

    struct Cabecera: Codable {
        var v: Int
    }

    public let carpeta: URL
    private var lista: [EntradaRegistro] = []
    private var cargado = false
    private var ultimoAviso: AvisoRegistro?

    /// - Parameter carpeta: dónde vive `registro.json`. Por defecto, `Application Support/Trasluz`.
    public init(carpeta: URL? = nil) {
        self.carpeta = carpeta ?? Self.carpetaPorDefecto
    }

    public static var carpetaPorDefecto: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Trasluz", isDirectory: true)
    }

    public var urlArchivo: URL { carpeta.appendingPathComponent(Self.nombreArchivo) }

    /// Lee el archivo. Si está corrupto lo aparta (`registro.json.roto`) y empieza vacío.
    @discardableResult
    public func cargar() -> CargaRegistro {
        cargado = true
        ultimoAviso = nil
        lista = []
        let url = urlArchivo
        guard FileManager.default.fileExists(atPath: url.path), let datos = try? Data(contentsOf: url) else {
            return CargaRegistro(entradas: [], aviso: nil)
        }
        let decodificador = Self.decodificador
        if let cabecera = try? decodificador.decode(Cabecera.self, from: datos) {
            if cabecera.v > Self.versionActual {
                let destino = apartar(url, sufijo: "v\(cabecera.v)")
                ultimoAviso = .versionDesconocida(cabecera.v, apartadoEn: destino)
            } else if let archivo = try? decodificador.decode(Archivo.self, from: datos) {
                lista = archivo.entradas
            } else {
                ultimoAviso = .archivoCorrupto(apartadoEn: apartar(url, sufijo: "roto"))
            }
        } else if let antiguas = try? decodificador.decode([EntradaRegistro].self, from: datos) {
            // Esquema 0: una lista sin envoltorio. Se migra al guardar.
            lista = antiguas
            try? escribir()
        } else {
            ultimoAviso = .archivoCorrupto(apartadoEn: apartar(url, sufijo: "roto"))
        }
        ordenar()
        return CargaRegistro(entradas: lista, aviso: ultimoAviso)
    }

    /// Entradas, las más recientes primero.
    public func entradas() -> [EntradaRegistro] {
        asegurarCarga()
        return lista
    }

    public func aviso() -> AvisoRegistro? {
        asegurarCarga()
        return ultimoAviso
    }

    public func entrada(id: UUID) -> EntradaRegistro? {
        asegurarCarga()
        return lista.first { $0.id == id }
    }

    /// Inserta la entrada o sustituye la que tenga el mismo id.
    public func guardar(_ entrada: EntradaRegistro) throws {
        asegurarCarga()
        var limpia = entrada
        limpia.notas = String(limpia.notas.prefix(EntradaRegistro.maximoNotas))
        limpia.destinatario = TextoMarca.limpiar(limpia.destinatario)
        limpia.finalidad = TextoMarca.limpiar(limpia.finalidad)
        if let i = lista.firstIndex(where: { $0.id == limpia.id }) {
            lista[i] = limpia
        } else {
            lista.append(limpia)
        }
        ordenar()
        try escribir()
    }

    public func eliminar(id: UUID) throws {
        asegurarCarga()
        lista.removeAll { $0.id == id }
        try escribir()
    }

    /// Borra todas las entradas y el archivo (y los apartados).
    public func borrarTodo() throws {
        lista = []
        cargado = true
        ultimoAviso = nil
        let fm = FileManager.default
        guard fm.fileExists(atPath: carpeta.path) else { return }
        let contenido = (try? fm.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: nil)) ?? []
        for url in contenido where url.lastPathComponent.hasPrefix(Self.nombreArchivo) {
            do {
                try fm.removeItem(at: url)
            } catch {
                throw ErrorNucleo.escritura
            }
        }
    }

    /// Busca en destinatario, finalidad, código y notas, sin distinguir mayúsculas ni acentos.
    public func buscar(_ texto: String) -> [EntradaRegistro] {
        asegurarCarga()
        return Self.filtrar(lista, texto: texto)
    }

    public func csv() -> String {
        asegurarCarga()
        return ExportadorCSV.csv(lista)
    }

    // MARK: Funciones puras

    public static func plegar(_ texto: String) -> String {
        texto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    }

    public static func filtrar(_ entradas: [EntradaRegistro], texto: String) -> [EntradaRegistro] {
        let aguja = plegar(texto.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !aguja.isEmpty else { return entradas }
        return entradas.filter { entrada in
            [entrada.destinatario, entrada.finalidad, entrada.codigoCopia, entrada.notas]
                .contains { plegar($0).contains(aguja) }
        }
    }

    static var codificador: JSONEncoder {
        let c = JSONEncoder()
        c.dateEncodingStrategy = .iso8601
        c.outputFormatting = [.sortedKeys]
        return c
    }

    static var decodificador: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    static func excluirDeCopias(_ url: URL) {
        #if canImport(Darwin)
        var copia = url
        var valores = URLResourceValues()
        valores.isExcludedFromBackup = true
        try? copia.setResourceValues(valores)
        #endif
    }

    // MARK: Disco

    private func asegurarCarga() {
        if !cargado { cargar() }
    }

    private func ordenar() {
        lista.sort { ($0.fecha, $0.id.uuidString) > ($1.fecha, $1.id.uuidString) }
    }

    private func apartar(_ url: URL, sufijo: String) -> URL {
        let destino = url.appendingPathExtension(sufijo)
        let fm = FileManager.default
        try? fm.removeItem(at: destino)
        try? fm.moveItem(at: url, to: destino)
        return destino
    }

    private func escribir() throws {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: carpeta, withIntermediateDirectories: true)
            let datos = try Self.codificador.encode(Archivo(v: Self.versionActual, entradas: lista))
            let url = urlArchivo
            #if os(iOS)
            try datos.write(to: url, options: [.atomic, .completeFileProtection])
            #else
            try datos.write(to: url, options: [.atomic])
            #endif
            Self.excluirDeCopias(url)
        } catch {
            throw ErrorNucleo.escritura
        }
    }
}

/// Exporta el registro a CSV: separador `;`, una fila por entrada, con BOM para que las
/// hojas de cálculo reconozcan UTF-8.
public enum ExportadorCSV {
    public static let cabecera = [
        "fecha", "modo", "documento", "destinatario", "finalidad", "codigo", "tapado", "grises",
        "formato", "borrado_pedido", "aviso_borrado", "notas"
    ]

    public static func csv(_ entradas: [EntradaRegistro], zona: TimeZone = .current) -> String {
        var lineas = [cabecera.joined(separator: ";")]
        for e in entradas {
            let campos = [
                fecha(e.fecha, zona: zona), e.modo, e.tipoDocumento?.rawValue ?? "", e.destinatario, e.finalidad,
                e.codigoCopia, e.categoriasTapadas.map { $0.rawValue }.joined(separator: ","),
                e.grises ? "si" : "no", e.formato, e.borradoPedido.map { fecha($0, zona: zona) } ?? "",
                e.avisoBorrado.map { fecha($0, zona: zona) } ?? "", e.notas
            ]
            lineas.append(campos.map(campo).joined(separator: ";"))
        }
        return "\u{FEFF}" + lineas.joined(separator: "\r\n") + "\r\n"
    }

    /// Entrecomilla lo que haga falta y desactiva las fórmulas (un campo que empieza por
    /// `=`, `+`, `-` o `@` se antepone con un apóstrofo).
    public static func campo(_ texto: String) -> String {
        var t = texto
        if let primero = t.first, "=+-@\t\r".contains(primero) { t = "'" + t }
        if t.contains(";") || t.contains("\"") || t.contains("\n") || t.contains("\r") || t.contains(",") {
            return "\"" + t.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return t
    }

    static func fecha(_ fecha: Date, zona: TimeZone) -> String {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = zona
        let c = calendario.dateComponents([.year, .month, .day, .hour, .minute], from: fecha)
        return String(format: "%04d-%02d-%02d %02d:%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }
}
