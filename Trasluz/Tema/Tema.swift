import SwiftUI

/// Lo poco que no pone el sistema: el tinte y los colores que van sobre una imagen.
enum Tema {
    /// Tinte para texto e iconos.
    static let acento = Color("Acento")
    /// Tinte de los botones rellenos: el texto blanco se lee en claro y en oscuro.
    static let relleno = Color("AcentoRelleno")
    /// Sobre la imagen del documento el tinte no cambia con el aspecto: el papel es claro siempre.
    static let sobreImagen = Color(red: 0.14, green: 0.38, blue: 0.86)
}

extension View {
    /// Acción principal: cristal en iOS 26 y relleno normal en versiones anteriores.
    @ViewBuilder
    func botonPrincipal() -> some View {
        if #available(iOS 26.0, *) {
            buttonStyle(.glassProminent).tint(Tema.relleno)
        } else {
            buttonStyle(.borderedProminent).tint(Tema.relleno)
        }
    }

    /// Un documento apoyado en la pantalla: canto redondeado y sombra corta.
    func comoTarjeta(radio: CGFloat = 12) -> some View {
        clipShape(RoundedRectangle(cornerRadius: radio, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radio, style: .continuous).strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.16), radius: 9, y: 4)
    }
}

/// Botón de la acción principal. El blanco va puesto en el texto: en oscuro, el cristal elige negro.
struct BotonPrincipal: View {
    let titulo: String
    let accion: () -> Void

    init(_ titulo: String, accion: @escaping () -> Void) {
        self.titulo = titulo
        self.accion = accion
    }

    var body: some View {
        Button(action: accion) {
            Text(titulo).fontWeight(.semibold).foregroundStyle(Color.white)
        }
        .botonPrincipal()
    }
}
