import SwiftUI
import UIKit

/// Pantalla lisa con el nombre de la app. La usan la app y la extensión de compartir.
final class VistaCortina: UIHostingController<AnyView> {
    init() {
        super.init(rootView: AnyView(
            ZStack {
                Color(.systemGroupedBackground).ignoresSafeArea()
                Text(verbatim: "Trasluz").font(.title2.weight(.semibold)).foregroundStyle(.secondary)
            }
            .accessibilityIdentifier("cortina")
        ))
    }

    @available(*, unavailable)
    @MainActor required dynamic init?(coder: NSCoder) { nil }
}
