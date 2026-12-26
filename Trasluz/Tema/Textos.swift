import Foundation

/// Texto localizado. La clave es el texto en español; la traducción vive en `Localizable.xcstrings`.
func L(_ clave: String) -> String {
    Bundle.main.localizedString(forKey: clave, value: clave, table: nil)
}

/// Texto localizado con formato (`%@`, `%lld`).
func L(_ clave: String, _ argumentos: CVarArg...) -> String {
    String(format: L(clave), locale: Locale.current, arguments: argumentos)
}
