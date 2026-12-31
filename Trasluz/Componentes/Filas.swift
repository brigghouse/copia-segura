import SwiftUI

/// Aviso dentro de una lista: símbolo de color y texto normal.
struct Aviso: View {
    enum Clase { case informativo, reserva, fallo }

    let clase: Clase
    let texto: String
    var identificador = "aviso"

    private var simbolo: (nombre: String, color: Color) {
        switch clase {
        case .informativo: return ("info.circle.fill", Tema.acento)
        case .reserva: return ("exclamationmark.triangle.fill", .orange)
        case .fallo: return ("xmark.octagon.fill", .red)
        }
    }

    var body: some View {
        Label {
            Text(texto).font(.subheadline).accessibilityIdentifier(identificador)
        } icon: {
            Image(systemName: simbolo.nombre).foregroundStyle(simbolo.color).accessibilityHidden(true)
        }
    }
}

/// Resultado de una comprobación.
struct LineaInforme: View {
    enum Estado { case bien, reserva, fallo }

    let estado: Estado
    let rotulo: String
    let valor: String
    var identificador: String

    private var simbolo: (nombre: String, color: Color, palabra: String) {
        switch estado {
        case .bien: return ("checkmark.circle.fill", .green, L("Correcto"))
        case .reserva: return ("exclamationmark.triangle.fill", .orange, L("Con reservas"))
        case .fallo: return ("xmark.octagon.fill", .red, L("Fallo"))
        }
    }

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(rotulo)
                Text(valor).font(.footnote).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: simbolo.nombre).foregroundStyle(simbolo.color)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(simbolo.palabra). \(rotulo): \(valor)")
        .accessibilityIdentifier(identificador)
    }
}

/// Dato que se tapa o se deja a la vista.
struct FilaCampo: View {
    let nombre: String
    var detalle: String?
    @Binding var tapado: Bool
    var identificador: String

    var body: some View {
        Toggle(isOn: $tapado) {
            VStack(alignment: .leading, spacing: 2) {
                Text(nombre)
                if let detalle {
                    Text(detalle).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .tint(Tema.relleno)
        .accessibilityLabel(detalle.map { "\(nombre), \($0)" } ?? nombre)
        .accessibilityValue(tapado ? L("tapado") : L("a la vista"))
        .accessibilityIdentifier(identificador)
    }
}

/// Campo de una línea con su rótulo a la izquierda, como en los formularios del sistema.
/// Con letra muy grande, el rótulo pasa arriba.
struct CampoDestinatario: View {
    @Environment(\.dynamicTypeSize) private var tamano
    @Binding var texto: String
    var recientes: [String] = []
    private let maximo = 60

    var body: some View {
        let campo = TextField(L("Para quién"), text: $texto, prompt: Text(L("Inmobiliaria, casero…")))
            .submitLabel(.done)
            .autocorrectionDisabled()
            .accessibilityLabel(L("Para quién"))
            .accessibilityIdentifier("marca.destinatario")
            .onChange(of: texto) { _, nuevo in
                if nuevo.count > maximo { texto = String(nuevo.prefix(maximo)) }
            }
        if tamano.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                rotulo
                HStack { campo; menu }
            }
        } else {
            HStack(spacing: 12) {
                rotulo
                campo.multilineTextAlignment(.trailing)
                menu
            }
        }
    }

    private var rotulo: some View {
        Text(L("Para quién")).accessibilityHidden(true)
    }

    @ViewBuilder
    private var menu: some View {
        if !recientes.isEmpty {
            Menu {
                ForEach(recientes, id: \.self) { nombre in
                    Button(nombre) { texto = nombre }
                }
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
                    // La fila ya deja aire arriba y abajo: no crece por esto.
                    .padding(.vertical, -11)
            }
            .accessibilityLabel(L("Destinatarios recientes"))
        }
    }
}
