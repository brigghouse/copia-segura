import CoreText
import Foundation

/// Registro de la tipografía propia (Courier Prime, SIL OFL 1.1).
/// Los archivos viajan en el paquete de la app y en el de la extensión.
enum Tipografia {
    static let regular = "CourierPrime-Regular"
    static let negrita = "CourierPrime-Bold"

    private static let cerrojo = NSLock()
    nonisolated(unsafe) private static var hecho = false

    /// Se llama una vez por proceso. Si falla, la interfaz sigue con la fuente del sistema.
    static func registrar(en paquete: Bundle = .main) {
        cerrojo.lock()
        defer { cerrojo.unlock() }
        guard !hecho else { return }
        hecho = true
        for nombre in [regular, negrita] {
            guard let url = paquete.url(forResource: nombre, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

/// Texto localizado. La clave es el texto en español; la traducción vive en `Localizable.xcstrings`.
func L(_ clave: String) -> String {
    Bundle.main.localizedString(forKey: clave, value: clave, table: nil)
}

/// Texto localizado con formato (`%@`, `%lld`).
func L(_ clave: String, _ argumentos: CVarArg...) -> String {
    String(format: L(clave), locale: Locale.current, arguments: argumentos)
}
