import SwiftUI

/// Raíz de la app: tres pestañas (Inicio, Registro, Ajustes) y la bienvenida la primera vez.
struct RaizView: View {
    enum Pestana: Hashable {
        case inicio, registro, ajustes
    }

    @Environment(EstadoApp.self) private var estado
    @Environment(\.scenePhase) private var fase
    @State private var pestana: Pestana = .inicio

    var body: some View {
        @Bindable var estado = estado
        TabView(selection: $pestana) {
            InicioView(verRegistro: { pestana = .registro })
                .tabItem { Label(L("Inicio"), systemImage: "doc.on.doc") }
                .tag(Pestana.inicio)
            RegistroView(hacerCopia: {
                pestana = .inicio
                estado.abrirFlujoDocumento = true
            })
            .tabItem { Label(L("Registro"), systemImage: "list.bullet.rectangle") }
            .tag(Pestana.registro)
            AjustesView()
                .tabItem { Label(L("Ajustes"), systemImage: "gearshape") }
                .tag(Pestana.ajustes)
        }
        .fullScreenCover(isPresented: $estado.bienvenidaPendiente) {
            BienvenidaView { estado.terminarBienvenida() }
        }
        .task { await estado.recargar() }
        .onChange(of: fase) { _, nueva in
            if nueva == .background { estado.bloquear() }
        }
    }
}
