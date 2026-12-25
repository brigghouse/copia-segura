import Foundation

/// Archivos temporales de un flujo: `tmp/trasluz/<UUID>/`. Se borran al cerrar el flujo y
/// al arrancar la app (PLAN 7.2).
public enum Temporales {
    public static var raiz: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("trasluz", isDirectory: true)
    }

    /// Crea una carpeta nueva para un flujo.
    public static func nuevaCarpeta(en raiz: URL = Temporales.raiz) throws -> URL {
        let carpeta = raiz.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        } catch {
            throw ErrorNucleo.escritura
        }
        return carpeta
    }

    public static func borrar(_ carpeta: URL) {
        try? FileManager.default.removeItem(at: carpeta)
    }

    /// Borra todos los temporales de Trasluz.
    public static func borrarTodo(en raiz: URL = Temporales.raiz) {
        try? FileManager.default.removeItem(at: raiz)
    }

    /// `true` si no queda ningún archivo temporal.
    public static func vacio(en raiz: URL = Temporales.raiz) -> Bool {
        let contenido = (try? FileManager.default.contentsOfDirectory(atPath: raiz.path)) ?? []
        return contenido.isEmpty
    }

    /// Nombre de archivo seguro a partir de un código de copia.
    public static func nombreArchivo(codigo: String?, indice: Int, total: Int, formato: FormatoSalida) -> String {
        let permitido = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-")
        let limpio = String((codigo ?? "").uppercased().filter { permitido.contains($0) }.prefix(20))
        var nombre = limpio.isEmpty ? "Trasluz" : "Trasluz-\(limpio)"
        if total > 1 { nombre += "-\(indice + 1)" }
        return nombre + "." + formato.extensionArchivo
    }
}
