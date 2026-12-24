import SwiftUI

/// P1 · Inicio. Esqueleto: el contenido llega con la tarea T10.
struct InicioView: View {
    var body: some View {
        NavigationStack {
            Text("Todavía no hay nada que hacer aquí.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding()
                .accessibilityIdentifier("inicio.vacio")
                .navigationTitle("Trasluz")
        }
    }
}
