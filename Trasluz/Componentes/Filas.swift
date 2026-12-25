import SwiftUI

/// Fila grande de acción (Inicio y Origen): toda la fila es el botón (DISENO 10).
struct FilaAccion: View {
    let icono: String
    let titulo: String
    let pie: String
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: icono)
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(Tema.Color.tinta)
                    .frame(width: 44)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(titulo).tipo(.cuerpoFuerte).fixedSize(horizontal: false, vertical: true)
                    Text(pie).tipo(.nota, Tema.Color.tinta2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Tema.Color.tinta3)
                    .accessibilityHidden(true)
            }
            .padding(Tema.Medida.relleno)
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        }
        .buttonStyle(EstiloFila())
    }
}

/// Estilo de fila pulsable sobre hoja: pulsada, fondo hundido.
struct EstiloFila: ButtonStyle {
    var conHoja = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Tema.Color.hundido : (conHoja ? Tema.Color.hoja : SwiftUI.Color.clear),
                        in: RoundedRectangle(cornerRadius: conHoja ? Tema.Medida.radioHoja : 0))
            .overlay {
                if conHoja {
                    RoundedRectangle(cornerRadius: Tema.Medida.radioHoja)
                        .strokeBorder(Tema.Color.linea, lineWidth: Tema.Medida.filete)
                }
            }
            .contentShape(Rectangle())
    }
}

/// Fila de opción única (finalidades): radio a la izquierda (DISENO 10).
struct FilaOpcion: View {
    let titulo: String
    var detalle: String?
    let elegida: Bool
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Circle().strokeBorder(elegida ? Tema.Color.acento : Tema.Color.borde, lineWidth: 1.5)
                    if elegida {
                        Circle().fill(Tema.Color.acento)
                        Circle().fill(Tema.Color.sobreAcento).frame(width: 8, height: 8)
                    }
                }
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(titulo).tipo(.cuerpo).fixedSize(horizontal: false, vertical: true)
                    if let detalle {
                        Text(detalle).tipo(.pie, Tema.Color.tinta2).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Tema.Medida.relleno)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: Tema.Medida.altoFila, alignment: .leading)
            .background(elegida ? Tema.Color.acentoSuave : SwiftUI.Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(elegida ? [.isSelected] : [])
    }
}

/// Fila de campo del editor: muestra de estado, nombre e interruptor (DISENO 10).
struct FilaCampo: View {
    let nombre: String
    var detalle: String?
    @Binding var tapado: Bool
    var identificador: String

    var body: some View {
        Toggle(isOn: $tapado) {
            HStack(spacing: 12) {
                Group {
                    if tapado {
                        Rectangle().fill(Tema.Color.tinta)
                    } else {
                        Rectangle().strokeBorder(Tema.Color.borde, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    }
                }
                .frame(width: 28, height: 12)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(nombre).tipo(.cuerpo).fixedSize(horizontal: false, vertical: true)
                    if let detalle {
                        Text(detalle).tipo(.pie, Tema.Color.tinta2).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .tint(Tema.Color.acento)
        .padding(.horizontal, Tema.Medida.relleno)
        .padding(.vertical, 6)
        .frame(minHeight: 52)
        .accessibilityLabel(detalle.map { "\(nombre), \($0)" } ?? nombre)
        .accessibilityValue(tapado ? L("tapado") : L("a la vista"))
        .accessibilityIdentifier(identificador)
    }
}

/// Campo de texto con rótulo y contador (DISENO 10).
struct CampoTexto: View {
    let rotulo: String
    let marcador: String
    @Binding var texto: String
    let maximo: Int
    var identificador: String
    var variasLineas = false
    @FocusState private var conFoco: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Etiqueta(rotulo)
            Group {
                if variasLineas {
                    TextField(marcador, text: $texto, axis: .vertical).lineLimit(2...5)
                } else {
                    TextField(marcador, text: $texto)
                }
            }
            .font(.body)
            .foregroundStyle(Tema.Color.tinta)
            .focused($conFoco)
            .submitLabel(.done)
            .autocorrectionDisabled()
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(minHeight: 52)
            .background(Tema.Color.hoja, in: RoundedRectangle(cornerRadius: Tema.Medida.radioControl))
            .overlay(RoundedRectangle(cornerRadius: Tema.Medida.radioControl)
                .strokeBorder(conFoco ? Tema.Color.acento : Tema.Color.borde, lineWidth: conFoco ? 2 : 1))
            .accessibilityLabel(rotulo)
            .accessibilityIdentifier(identificador)
            .onChange(of: texto) { _, nuevo in
                if nuevo.count > maximo { texto = String(nuevo.prefix(maximo)) }
            }
            Text("\(texto.count)/\(maximo)")
                .tipo(.pie, Tema.Color.tinta3)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityLabel(L("%lld de %lld caracteres", texto.count, maximo))
        }
    }
}

/// Aviso con barra vertical a la izquierda: informativo, de reserva o de fallo (DISENO 10).
struct Aviso: View {
    enum Clase { case informativo, reserva, fallo }

    let clase: Clase
    let texto: String
    var enlace: String?
    var alPulsar: (() -> Void)?
    var identificador: String = "aviso"

    private var color: Color {
        switch clase {
        case .informativo: return Tema.Color.acento
        case .reserva: return Tema.Color.aviso
        case .fallo: return Tema.Color.error
        }
    }

    private var icono: String {
        switch clase {
        case .informativo: return "info.circle"
        case .reserva: return "exclamationmark.triangle.fill"
        case .fallo: return "xmark.octagon.fill"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle().fill(color).frame(width: 4).accessibilityHidden(true)
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: icono)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(texto).tipo(.nota).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier(identificador)
                    if let enlace, let alPulsar {
                        BotonTexto(enlace, icono: "arrow.up.right", accion: alPulsar)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tema.Color.hoja)
        .overlay(Rectangle().strokeBorder(Tema.Color.linea, lineWidth: Tema.Medida.filete))
    }
}

/// Línea del informe de comprobación: icono de estado, rótulo y valor (DISENO 10).
struct LineaInforme: View {
    enum Estado { case bien, reserva, fallo }

    let estado: Estado
    let rotulo: String
    let valor: String
    var identificador: String

    private var color: Color {
        switch estado {
        case .bien: return Tema.Color.correcto
        case .reserva: return Tema.Color.aviso
        case .fallo: return Tema.Color.error
        }
    }

    private var icono: String {
        switch estado {
        case .bien: return "checkmark.circle.fill"
        case .reserva: return "exclamationmark.triangle.fill"
        case .fallo: return "xmark.octagon.fill"
        }
    }

    private var palabra: String {
        switch estado {
        case .bien: return L("Correcto")
        case .reserva: return L("Con reservas")
        case .fallo: return L("Fallo")
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icono)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(rotulo).tipo(.cuerpo, estado == .fallo ? Tema.Color.error : Tema.Color.tinta)
                    .fixedSize(horizontal: false, vertical: true)
                Text(valor).tipo(.codigo, Tema.Color.tinta2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tema.Medida.relleno)
        .padding(.vertical, 10)
        .frame(minHeight: 48)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(palabra). \(rotulo): \(valor)")
        .accessibilityIdentifier(identificador)
    }
}

/// Distintivo: texto de etiqueta con contorno, sin fondo (DISENO 10).
struct Distintivo: View {
    let texto: String
    var color: Color = Tema.Color.tinta3

    var body: some View {
        Text(texto.uppercased(with: Locale.current))
            .tipo(.etiqueta, color)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(color, lineWidth: 1))
            .accessibilityLabel(texto)
    }
}

/// Par rótulo / valor de las hojas de detalle.
struct ParDato: View {
    let rotulo: String
    let valor: String
    var codigo = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(rotulo.uppercased(with: Locale.current)).tipo(.etiqueta, Tema.Color.tinta3)
            Text(valor).tipo(codigo ? .codigo : .cuerpo).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(rotulo): \(valor)")
    }
}

/// Fila de una copia apuntada (Inicio y Registro).
struct FilaApunte: View {
    @Environment(\.dynamicTypeSize) private var tamano
    let destinatario: String
    let detalle: String
    let codigo: String
    var borradoPedido: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if tamano.isAccessibilitySize {
                Text(destinatario).tipo(.cuerpoFuerte).fixedSize(horizontal: false, vertical: true)
                Text(detalle).tipo(.nota, Tema.Color.tinta2).fixedSize(horizontal: false, vertical: true)
                Text(codigo).tipo(.codigo, Tema.Color.tinta3)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(destinatario).tipo(.cuerpoFuerte).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Text(codigo).tipo(.codigo, Tema.Color.tinta3).lineLimit(1)
                }
                Text(detalle).tipo(.nota, Tema.Color.tinta2).fixedSize(horizontal: false, vertical: true)
            }
            if let borradoPedido {
                Distintivo(texto: borradoPedido ? L("Borrado pedido") : L("Pendiente"),
                           color: borradoPedido ? Tema.Color.correcto : Tema.Color.tinta3)
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, Tema.Medida.relleno)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: Tema.Medida.altoFila, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
