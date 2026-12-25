import SwiftUI
import UIKit

/// Pantalla lisa con el nombre de la app. La usan la app y la extensión de compartir.
final class VistaCortina: UIHostingController<AnyView> {
    init() {
        super.init(rootView: AnyView(
            ZStack {
                Tema.Color.fondo.ignoresSafeArea()
                Text("Trasluz").tipo(.titular)
            }
            .accessibilityIdentifier("cortina")
        ))
    }

    @available(*, unavailable)
    @MainActor required dynamic init?(coder: NSCoder) { nil }
}
