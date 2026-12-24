import SwiftUI
import Nucleo

/// P10 · Ajustes. Esqueleto: el contenido llega con la tarea T12.
struct AjustesView: View {
    var body: some View {
        NavigationStack {
            Text("Versión \(Bundle.main.versionVisible)")
                .font(.body)
                .foregroundStyle(.secondary)
                .padding()
                .accessibilityIdentifier("ajustes.version")
                .navigationTitle("Ajustes")
        }
    }
}

extension Bundle {
    /// Versión de la app tal como se enseña al usuario, por ejemplo «0.1.0 (1)».
    var versionVisible: String {
        let version = object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let compilacion = object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(version) (\(compilacion))"
    }
}
