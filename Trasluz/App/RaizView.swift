import SwiftUI

/// Raíz de la app: tres pestañas (Inicio, Registro, Ajustes).
struct RaizView: View {
    enum Pestana: Hashable {
        case inicio, registro, ajustes
    }

    @State private var pestana: Pestana = .inicio

    var body: some View {
        TabView(selection: $pestana) {
            InicioView()
                .tabItem { Label("Inicio", systemImage: "doc.viewfinder") }
                .tag(Pestana.inicio)
            RegistroView()
                .tabItem { Label("Registro", systemImage: "list.bullet.rectangle") }
                .tag(Pestana.registro)
            AjustesView()
                .tabItem { Label("Ajustes", systemImage: "gearshape") }
                .tag(Pestana.ajustes)
        }
    }
}

#Preview {
    RaizView()
}
