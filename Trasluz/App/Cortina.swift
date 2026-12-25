import UIKit

/// Tapa toda la app cuando deja de estar activa, para que el conmutador de apps (y la captura que
/// iOS guarda en disco para él) no enseñe el documento. Es una ventana propia por encima de las
/// demás: así cubre también las hojas y las pantallas completas.
@MainActor
final class Cortina {
    static let compartida = Cortina()

    private(set) var ventana: UIWindow?
    private var observadores: [NSObjectProtocol] = []

    func vigilar() {
        guard observadores.isEmpty else { return }
        let centro = NotificationCenter.default
        observadores = [
            centro.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Cortina.compartida.correr() }
            },
            centro.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Cortina.compartida.descorrer() }
            }
        ]
    }

    func correr() {
        guard ventana == nil,
              let escena = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let nueva = UIWindow(windowScene: escena)
        nueva.windowLevel = .alert + 1
        nueva.rootViewController = VistaCortina()
        nueva.isHidden = false
        ventana = nueva
    }

    func descorrer() {
        ventana?.isHidden = true
        ventana = nil
    }
}
