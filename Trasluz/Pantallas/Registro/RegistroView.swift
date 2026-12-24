import SwiftUI

/// P8 · Registro. Esqueleto: el contenido llega con la tarea T12.
struct RegistroView: View {
    var body: some View {
        NavigationStack {
            Text("Aún no has apuntado ninguna copia.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding()
                .accessibilityIdentifier("registro.vacio")
                .navigationTitle("Registro")
        }
    }
}
