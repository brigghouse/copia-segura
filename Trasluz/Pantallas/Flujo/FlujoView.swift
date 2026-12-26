import SwiftUI

/// Contenedor de un flujo a pantalla completa, con su propia navegación y «Cancelar».
struct FlujoView: View {
    @Environment(\.dismiss) private var cerrar
    @Environment(EstadoApp.self) private var estado
    @State var modelo: ModeloFlujo
    @State private var confirmarCancelar = false

    var body: some View {
        @Bindable var modelo = modelo
        NavigationStack(path: $modelo.ruta) {
            OrigenView(modelo: modelo)
                .navigationDestination(for: ModeloFlujo.Paso.self) { paso in
                    switch paso {
                    case .muestras: MuestrasView(modelo: modelo)
                    case .encuadre: EncuadreView(modelo: modelo)
                    case .paraQuien: ParaQuienView(modelo: modelo)
                    case .editor: EditorView(modelo: modelo)
                    case .envio: EnvioView(modelo: modelo, alTerminar: terminar)
                    }
                }
        }
        .tint(Tema.Color.acento)
        .interactiveDismissDisabled()
        .environment(\.cancelarFlujo, CancelarFlujo {
            // Sin imagen elegida no hay nada que descartar.
            if modelo.original == nil { terminar() } else { confirmarCancelar = true }
        })
        .confirmationDialog(L("¿Descartar esta copia? Se borra la imagen de la app."), isPresented: $confirmarCancelar, titleVisibility: .visible) {
            Button(L("Descartar"), role: .destructive) { terminar() }
                .accessibilityIdentifier("flujo.descartar")
            Button(L("Seguir editando"), role: .cancel) {}
        }
    }

    private func terminar() {
        modelo.cerrar()
        Task { await estado.recargar() }
        cerrar()
    }
}

/// Acción de cancelar el flujo, disponible para la barra de cada paso.
struct CancelarFlujo {
    let accion: () -> Void
}

private struct ClaveCancelarFlujo: EnvironmentKey {
    static let defaultValue = CancelarFlujo(accion: {})
}

extension EnvironmentValues {
    var cancelarFlujo: CancelarFlujo {
        get { self[ClaveCancelarFlujo.self] }
        set { self[ClaveCancelarFlujo.self] = newValue }
    }
}

/// Armazón común de un paso: indicador, título, contenido desplazable y franja inferior.
struct PasoFlujo<Contenido: View, Pie: View>: View {
    @Environment(\.cancelarFlujo) private var cancelar
    @State private var conTeclado = false
    let modelo: ModeloFlujo
    let paso: ModeloFlujo.Paso?
    let nombre: String
    let titulo: String?
    var desplazable = true
    @ViewBuilder var contenido: () -> Contenido
    @ViewBuilder var pie: () -> Pie

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                IndicadorPaso(actual: modelo.numero(de: paso), total: modelo.totalPasos, nombre: nombre)
                if let titulo {
                    Text(titulo).tipo(.titulo)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            .padding(.horizontal, Tema.Medida.margen)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            if desplazable {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) { contenido() }
                        .padding(.horizontal, Tema.Medida.margen)
                        .padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollDismissesKeyboard(.interactively)
            } else {
                contenido()
            }
        }
        .fondoPantalla()
        // Con el teclado abierto la franja subiría con él y taparía el campo que se escribe.
        .safeAreaInset(edge: .bottom, spacing: 0) { if !conTeclado { pie() } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in conTeclado = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in conTeclado = false }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(L("Cancelar")) { cancelar.accion() }
                    .accessibilityIdentifier("flujo.cancelar")
            }
        }
    }
}
