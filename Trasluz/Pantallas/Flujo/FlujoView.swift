import SwiftUI

/// Un flujo a pantalla completa: el editor y, después, la revisión.
struct FlujoView: View {
    @Environment(\.dismiss) private var cerrar
    @Environment(EstadoApp.self) private var estado
    @State var modelo: ModeloFlujo
    @State private var confirmarCancelar = false

    var body: some View {
        @Bindable var modelo = modelo
        NavigationStack(path: $modelo.ruta) {
            raiz
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(for: ModeloFlujo.Paso.self) { _ in
                    EnvioView(modelo: modelo, alTerminar: terminar)
                }
        }
        .interactiveDismissDisabled()
        .task(id: modelo.aperturas) { await modelo.preparar() }
    }

    @ViewBuilder
    private var raiz: some View {
        if modelo.original == nil {
            // Solo se llega aquí al añadir la segunda cara.
            OrigenView(modelo: modelo, alAbrir: {}, alCancelar: cancelar)
                .confirmationDialog(preguntaCancelar, isPresented: $confirmarCancelar, titleVisibility: .visible) { opcionesCancelar }
        } else if modelo.trabajo != nil {
            EditorView(modelo: modelo, alCancelar: cancelar)
                .confirmationDialog(preguntaCancelar, isPresented: $confirmarCancelar, titleVisibility: .visible) { opcionesCancelar }
        } else if let original = modelo.original, !modelo.preparando, modelo.bordesBuscados {
            EncuadreView(imagen: original.imagen, cuadro: modelo.cuadro, sinBordes: true, motor: modelo.motor,
                         alConfirmar: { imagen, cuadro in await modelo.encuadrar(imagen, cuadro: cuadro) }, alCancelar: terminar)
        } else {
            ProgressView(L("Buscando los bordes…"))
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.systemGroupedBackground))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L("Cancelar"), role: .cancel, action: terminar)
                    }
                }
        }
    }

    private var preguntaCancelar: String { L("¿Descartar esta copia? Se borra la imagen de la app.") }

    @ViewBuilder
    private var opcionesCancelar: some View {
        Button(L("Descartar"), role: .destructive, action: terminar)
            .accessibilityIdentifier("flujo.descartar")
        Button(L("Seguir editando"), role: .cancel) {}
    }

    private func cancelar() { confirmarCancelar = true }

    private func terminar() {
        modelo.cerrar()
        Task { await estado.recargar() }
        cerrar()
    }
}
