import SwiftUI

/// Botón principal: relleno de acento, uno por pantalla (DISENO 5).
struct EstiloBotonPrincipal: ButtonStyle {
    @Environment(\.isEnabled) private var activo

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .tipo(.cuerpoFuerte, activo ? Tema.Color.sobreAcento : Tema.Color.tinta3)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: Tema.Medida.altoBoton)
            .background(activo ? Tema.Color.acento : Tema.Color.hundido,
                        in: RoundedRectangle(cornerRadius: Tema.Medida.radioControl))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .contentShape(Rectangle())
    }
}

/// Botón secundario: contorno de tinta. Destructivo: contorno y texto de error.
struct EstiloBotonSecundario: ButtonStyle {
    @Environment(\.isEnabled) private var activo
    var destructivo = false

    func makeBody(configuration: Configuration) -> some View {
        let color = !activo ? Tema.Color.tinta3 : (destructivo ? Tema.Color.error : Tema.Color.tinta)
        configuration.label
            .tipo(.cuerpoFuerte, color)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: Tema.Medida.altoBoton)
            .background(configuration.isPressed ? Tema.Color.hundido : SwiftUI.Color.clear,
                        in: RoundedRectangle(cornerRadius: Tema.Medida.radioControl))
            .overlay(RoundedRectangle(cornerRadius: Tema.Medida.radioControl).strokeBorder(color, lineWidth: 1.5))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .contentShape(Rectangle())
    }
}

/// Botón terciario: solo texto de acento, 44 pt de alto táctil.
struct EstiloBotonTexto: ButtonStyle {
    @Environment(\.isEnabled) private var activo

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .tipo(.cuerpoFuerte, activo ? Tema.Color.acento : Tema.Color.tinta3)
            .frame(minHeight: Tema.Medida.toque)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}

/// Contenido habitual de un botón: icono opcional a la izquierda y texto.
struct RotuloBoton: View {
    let texto: String
    var icono: String?

    init(_ texto: String, icono: String? = nil) {
        self.texto = texto
        self.icono = icono
    }

    var body: some View {
        HStack(spacing: 8) {
            if let icono {
                Image(systemName: icono)
                    .font(.system(size: 20, weight: .medium))
                    .accessibilityHidden(true)
            }
            Text(texto).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct BotonPrincipal: View {
    let texto: String
    var icono: String?
    let accion: () -> Void

    init(_ texto: String, icono: String? = nil, accion: @escaping () -> Void) {
        self.texto = texto
        self.icono = icono
        self.accion = accion
    }

    var body: some View {
        Button(action: accion) { RotuloBoton(texto, icono: icono) }
            .buttonStyle(EstiloBotonPrincipal())
    }
}

struct BotonSecundario: View {
    let texto: String
    var icono: String?
    var destructivo = false
    let accion: () -> Void

    init(_ texto: String, icono: String? = nil, destructivo: Bool = false, accion: @escaping () -> Void) {
        self.texto = texto
        self.icono = icono
        self.destructivo = destructivo
        self.accion = accion
    }

    var body: some View {
        Button(action: accion) { RotuloBoton(texto, icono: icono) }
            .buttonStyle(EstiloBotonSecundario(destructivo: destructivo))
    }
}

struct BotonTexto: View {
    let texto: String
    var icono: String?
    let accion: () -> Void

    init(_ texto: String, icono: String? = nil, accion: @escaping () -> Void) {
        self.texto = texto
        self.icono = icono
        self.accion = accion
    }

    var body: some View {
        Button(action: accion) { RotuloBoton(texto, icono: icono) }
            .buttonStyle(EstiloBotonTexto())
    }
}

/// Franja inferior fija con la acción principal de un paso (DISENO 5).
struct FranjaInferior<Contenido: View>: View {
    @ViewBuilder var contenido: () -> Contenido

    var body: some View {
        VStack(spacing: 8) { contenido() }
            .padding(.horizontal, Tema.Medida.margen)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .background(Tema.Color.fondo)
            .overlay(alignment: .top) {
                Rectangle().fill(Tema.Color.linea).frame(height: Tema.Medida.filete)
            }
    }
}
