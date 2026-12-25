import SwiftUI

/// P0 · Bienvenida (una vez): tres ideas y «Empezar».
struct BienvenidaView: View {
    @Environment(\.dynamicTypeSize) private var tamanoTipo
    let alEmpezar: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    TramaView()
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Trasluz").tipo(.titular).accessibilityAddTraits(.isHeader)
                        BarraView()
                    }
                    .padding(Tema.Medida.margen)
                }
                .frame(height: tamanoTipo.isAccessibilitySize ? 120 : 300)
                VStack(alignment: .leading, spacing: 24) {
                    PuntoBarra(texto: L("Todo pasa en tu iPhone. Trasluz no se conecta a internet."))
                    PuntoBarra(texto: L("No guarda ninguna imagen. Al terminar, la copia se borra de la app."))
                    PuntoBarra(texto: L("No hace milagros. Dificulta el uso indebido y deja escrito para quién era."))
                }
                .padding(.horizontal, Tema.Medida.margen)
                .padding(.vertical, 32)
            }
        }
        .fondoPantalla()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FranjaInferior {
                BotonPrincipal(L("Empezar"), accion: alEmpezar)
                    .accessibilityIdentifier("bienvenida.empezar")
            }
        }
        .interactiveDismissDisabled()
    }
}
