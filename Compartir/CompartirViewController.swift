import UIKit

/// Extensión de compartir de Trasluz. Esqueleto vacío: enseña un aviso y se cierra.
/// La función real (quitar metadatos, tapar caras, marca) es la tarea T14 del plan.
final class CompartirViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        let aviso = UILabel()
        aviso.text = String(localized: "Esta función todavía no está disponible.")
        aviso.font = .preferredFont(forTextStyle: .body)
        aviso.adjustsFontForContentSizeCategory = true
        aviso.numberOfLines = 0
        aviso.textAlignment = .center

        let cerrar = UIButton(type: .system)
        cerrar.setTitle(String(localized: "Cerrar"), for: .normal)
        cerrar.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        cerrar.titleLabel?.adjustsFontForContentSizeCategory = true
        cerrar.accessibilityIdentifier = "compartir.cerrar"
        cerrar.addTarget(self, action: #selector(cerrarExtension), for: .touchUpInside)

        let pila = UIStackView(arrangedSubviews: [aviso, cerrar])
        pila.axis = .vertical
        pila.spacing = 24
        pila.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pila)

        NSLayoutConstraint.activate([
            pila.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            pila.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            pila.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            cerrar.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }

    @objc private func cerrarExtension() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
