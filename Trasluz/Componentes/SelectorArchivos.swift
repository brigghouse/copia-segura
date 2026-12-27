import SwiftUI
import UniformTypeIdentifiers

extension View {
    /// Selector de Archivos. Usa el de UIKit: el de SwiftUI (`fileImporter`) a menudo se queda abierto
    /// al tocar un fichero y no lo entrega (iOS 26; medido en el simulador, 2 de 10 contra 7 de 7).
    /// Avisa cuando el selector ya se ha cerrado, para poder enseñar otra pantalla sin que iOS la descarte.
    func selectorDeArchivos(mostrar: Binding<Bool>, tipos: [UTType], alElegir: @escaping (URL) -> Void) -> some View {
        modifier(ConSelectorDeArchivos(mostrar: mostrar, tipos: tipos, alElegir: alElegir))
    }
}

/// iOS entrega una copia temporal del fichero elegido: se borra en cuanto se ha leído.
enum CopiaTemporal {
    static func borrar(_ url: URL) {
        let temporal = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path
        guard url.resolvingSymlinksInPath().path.hasPrefix(temporal + "/") else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

private struct ConSelectorDeArchivos: ViewModifier {
    @Binding var mostrar: Bool
    let tipos: [UTType]
    let alElegir: (URL) -> Void
    @State private var elegido: URL?
    @State private var cerrado = false

    func body(content: Content) -> some View {
        content
            .onChange(of: mostrar) { _, abierto in
                if abierto { cerrado = false; elegido = nil }
            }
            .sheet(isPresented: $mostrar, onDismiss: alCerrar) {
                SelectorArchivos(tipos: tipos, alTerminar: alTerminar)
                    .ignoresSafeArea()
            }
    }

    // iOS cierra el selector y entrega el fichero en cualquier orden: se espera a las dos cosas.
    private func alTerminar(_ url: URL?) {
        if cerrado {
            if let url { alElegir(url) }
        } else {
            elegido = url
            mostrar = false
        }
    }

    private func alCerrar() {
        cerrado = true
        guard let url = elegido else { return }
        elegido = nil
        alElegir(url)
    }
}

private struct SelectorArchivos: UIViewControllerRepresentable {
    let tipos: [UTType]
    let alTerminar: (URL?) -> Void

    func makeCoordinator() -> Coordinador { Coordinador(alTerminar: alTerminar) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let selector = UIDocumentPickerViewController(forOpeningContentTypes: tipos, asCopy: true)
        selector.allowsMultipleSelection = false
        selector.delegate = context.coordinator
        return selector
    }

    func updateUIViewController(_: UIDocumentPickerViewController, context _: Context) {}

    final class Coordinador: NSObject, UIDocumentPickerDelegate {
        private let alTerminar: (URL?) -> Void

        init(alTerminar: @escaping (URL?) -> Void) { self.alTerminar = alTerminar }

        func documentPicker(_: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { alTerminar(urls.first) }
        func documentPickerWasCancelled(_: UIDocumentPickerViewController) { alTerminar(nil) }
    }
}
