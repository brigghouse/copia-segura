import SwiftUI

/// Fichas de diseño de Trasluz (DISENO.md, secciones 3 a 5). Ninguna vista escribe un valor suelto.
enum Tema {
    enum Color {
        static let fondo = SwiftUI.Color("TemaFondo")
        static let hoja = SwiftUI.Color("TemaHoja")
        static let hundido = SwiftUI.Color("TemaHundido")
        static let tinta = SwiftUI.Color("TemaTinta")
        static let tinta2 = SwiftUI.Color("TemaTinta2")
        static let tinta3 = SwiftUI.Color("TemaTinta3")
        static let borde = SwiftUI.Color("TemaBorde")
        static let linea = SwiftUI.Color("TemaLinea")
        static let trama = SwiftUI.Color("TemaTrama")
        static let acento = SwiftUI.Color("TemaAcento")
        static let sobreAcento = SwiftUI.Color("TemaSobreAcento")
        static let acentoSuave = SwiftUI.Color("TemaAcentoSuave")
        static let correcto = SwiftUI.Color("TemaCorrecto")
        static let aviso = SwiftUI.Color("TemaAviso")
        static let error = SwiftUI.Color("TemaError")
        /// Solo sobre la imagen del documento: el relleno real del tachado.
        static let tachado = SwiftUI.Color.black
        /// Acento claro fijo: contorno de selección sobre la imagen (se ve sobre negro y sobre papel).
        static let seleccion = SwiftUI.Color(red: 0xD2 / 255.0, green: 0xA8 / 255.0, blue: 0xF0 / 255.0)
    }

    enum Medida {
        static let margen: CGFloat = 20
        static let radioHoja: CGFloat = 4
        static let radioControl: CGFloat = 6
        static let filete: CGFloat = 1
        static let toque: CGFloat = 44
        static let altoBoton: CGFloat = 52
        static let altoFila: CGFloat = 56
        static let relleno: CGFloat = 16
    }

    /// Escala tipográfica. Títulos, rótulos y códigos en Courier Prime; el cuerpo, en la fuente del sistema.
    enum Tipo {
        case titular, titulo, seccion, cuerpo, cuerpoFuerte, nota, pie, etiqueta, codigo, codigoGrande

        func fuente(negrita: Bool) -> Font {
            switch self {
            case .titular: return .custom(Tipografia.negrita, size: 28, relativeTo: .largeTitle)
            case .titulo: return .custom(Tipografia.negrita, size: 22, relativeTo: .title2)
            case .seccion: return .custom(Tipografia.negrita, size: 18, relativeTo: .title3)
            case .cuerpo: return .body
            case .cuerpoFuerte: return .body.weight(.semibold)
            case .nota: return .subheadline
            case .pie: return .footnote
            case .etiqueta: return .custom(Tipografia.negrita, size: 12, relativeTo: .caption)
            case .codigo: return .custom(negrita ? Tipografia.negrita : Tipografia.regular, size: 15, relativeTo: .subheadline)
            case .codigoGrande: return .custom(Tipografia.negrita, size: 22, relativeTo: .title2)
            }
        }

        var interlinea: CGFloat {
            switch self {
            case .cuerpo, .nota: return 3
            case .titular, .titulo: return 2
            default: return 0
            }
        }
    }
}

private struct EstiloTipo: ViewModifier {
    @Environment(\.legibilityWeight) private var peso
    let tipo: Tema.Tipo
    let color: Color

    func body(content: Content) -> some View {
        content
            .font(tipo.fuente(negrita: peso == .bold))
            .lineSpacing(tipo.interlinea)
            .tracking(tipo == .etiqueta ? 0.8 : 0)
            .foregroundStyle(color)
            .multilineTextAlignment(.leading)
    }
}

extension View {
    /// Aplica una ficha tipográfica y su color.
    func tipo(_ tipo: Tema.Tipo, _ color: Color = Tema.Color.tinta) -> some View {
        modifier(EstiloTipo(tipo: tipo, color: color))
    }

    /// Fondo de pantalla de la app.
    func fondoPantalla() -> some View {
        background(Tema.Color.fondo.ignoresSafeArea())
    }
}

/// Rótulo de bloque en mayúsculas («ANTES DE ENVIAR»). Para VoiceOver es una cabecera.
struct Etiqueta: View {
    let texto: String
    var color: Color = Tema.Color.tinta3

    init(_ texto: String, color: Color = Tema.Color.tinta3) {
        self.texto = texto
        self.color = color
    }

    var body: some View {
        Text(texto.uppercased(with: Locale.current))
            .tipo(.etiqueta, color)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(texto)
            .accessibilityAddTraits(.isHeader)
    }
}
