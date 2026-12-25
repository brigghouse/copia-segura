import Foundation

/// Código de copia: `TL-` + 8 caracteres en dos grupos, sin caracteres que se confundan.
public enum CodigoCopia {
    public static let alfabeto = Array("23456789ABCDEFGHJKLMNPQRSTUVWXYZ")
    public static let prefijo = "TL-"

    /// Código nuevo con el generador aleatorio del sistema.
    public static func nuevo() -> String {
        var generador = SystemRandomNumberGenerator()
        return nuevo(usando: &generador)
    }

    public static func nuevo<G: RandomNumberGenerator>(usando generador: inout G) -> String {
        var texto = prefijo
        for i in 0..<8 {
            if i == 4 { texto.append("-") }
            texto.append(alfabeto[Int.random(in: 0..<alfabeto.count, using: &generador)])
        }
        return texto
    }

    /// ¿Tiene la forma `TL-XXXX-XXXX` con el alfabeto correcto?
    public static func esValido(_ codigo: String) -> Bool {
        let partes = codigo.split(separator: "-", omittingEmptySubsequences: false)
        guard partes.count == 3, partes[0] == "TL", partes[1].count == 4, partes[2].count == 4 else { return false }
        return (partes[1] + partes[2]).allSatisfy { alfabeto.contains($0) }
    }
}

/// Texto de la marca de agua (PLAN 7.6).
public enum TextoMarca {
    public static let maximoCampo = 60

    /// Quita saltos de línea y espacios repetidos y recorta a 60 caracteres.
    public static func limpiar(_ texto: String) -> String {
        let palabras = texto.split(whereSeparator: { $0.isWhitespace || $0.isNewline })
        let unido = palabras.joined(separator: " ")
        return String(unido.prefix(maximoCampo)).trimmingCharacters(in: .whitespaces)
    }

    public static func fecha(_ fecha: Date, zona: TimeZone = .current) -> String {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = zona
        let c = calendario.dateComponents([.day, .month, .year], from: fecha)
        return String(format: "%02d/%02d/%04d", c.day ?? 1, c.month ?? 1, c.year ?? 2000)
    }

    /// La línea que se repite: `COPIA · solo para {destinatario} · {finalidad} · {fecha} · {código}`.
    /// Los trozos vacíos se omiten.
    public static func linea(_ ajustes: AjustesMarca, zona: TimeZone = .current) -> String {
        let destinatario = limpiar(ajustes.destinatario)
        let finalidad = limpiar(ajustes.finalidad)
        var trozos: [String] = []
        switch ajustes.idioma {
        case .es:
            trozos.append(destinatario.isEmpty ? "COPIA" : "COPIA · solo para \(destinatario)")
        case .en:
            trozos.append(destinatario.isEmpty ? "COPY" : "COPY · only for \(destinatario)")
        }
        if !finalidad.isEmpty { trozos.append(finalidad) }
        trozos.append(fecha(ajustes.fecha, zona: zona))
        let codigo = limpiar(ajustes.codigoCopia)
        if !codigo.isEmpty { trozos.append(codigo) }
        return trozos.joined(separator: " · ")
    }
}
