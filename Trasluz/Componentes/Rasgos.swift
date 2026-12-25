import SwiftUI

/// Trama al trasluz: renglones rectos a −30°, tono sobre tono (DISENO 6.1). Decorativa.
struct TramaView: View {
    @Environment(\.colorSchemeContrast) private var contraste
    @Environment(\.accessibilityReduceTransparency) private var sinTransparencia
    var color: Color = Tema.Color.trama

    var body: some View {
        Canvas { contexto, tamano in
            guard contraste != .increased, !sinTransparencia else { return }
            let grosor: CGFloat = 10
            let paso: CGFloat = 34
            // −30°: la línea sube hacia la derecha. Separación medida en vertical.
            let pendiente = tan(CGFloat.pi / 6)
            let pasoVertical = paso / cos(CGFloat.pi / 6)
            var trazo = Path()
            var y: CGFloat = -grosor
            let fin = tamano.height + tamano.width * pendiente + grosor
            while y < fin {
                trazo.move(to: CGPoint(x: 0, y: y))
                trazo.addLine(to: CGPoint(x: tamano.width, y: y - tamano.width * pendiente))
                y += pasoVertical
            }
            contexto.stroke(trazo, with: .color(color), lineWidth: grosor)
        }
        .clipped()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// Barra maciza de esquinas vivas (DISENO 6.2).
struct BarraView: View {
    var ancho: CGFloat? = 56
    var alto: CGFloat = 8
    var color: Color = Tema.Color.tinta

    var body: some View {
        Rectangle()
            .fill(color)
            .frame(width: ancho, height: alto)
            .accessibilityHidden(true)
    }
}

/// Indicador de paso de un flujo: tramos hechos, actual y pendientes, con su rótulo.
struct IndicadorPaso: View {
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    let actual: Int
    let total: Int
    let nombre: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                ForEach(1...max(total, 1), id: \.self) { paso in
                    Group {
                        if paso < actual {
                            Rectangle().fill(Tema.Color.tinta)
                        } else if paso == actual {
                            Rectangle().fill(Tema.Color.acento)
                        } else {
                            Rectangle().strokeBorder(Tema.Color.borde, lineWidth: 1)
                        }
                    }
                    .frame(height: 8)
                }
            }
            .animation(sinMovimiento ? nil : .easeOut(duration: 0.25), value: actual)
            Text(L("Paso %lld de %lld · %@", actual, total, nombre).uppercased(with: Locale.current))
                .tipo(.etiqueta, Tema.Color.tinta3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Paso %lld de %lld, %@", actual, total, nombre))
        .accessibilityIdentifier("flujo.paso")
    }
}

/// Carga con barra (DISENO 6.2). Con «Reducir movimiento», indicador del sistema.
struct CargaBarra: View {
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    let texto: String
    @State private var avance = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if sinMovimiento {
                ProgressView().tint(Tema.Color.tinta)
            } else {
                ZStack(alignment: .leading) {
                    Rectangle().fill(Tema.Color.hundido)
                    Rectangle().fill(Tema.Color.tinta)
                        .frame(width: 40)
                        .offset(x: avance ? 80 : 0)
                }
                .frame(width: 120, height: 8)
                .clipped()
                .onAppear {
                    withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { avance = true }
                }
                .accessibilityHidden(true)
            }
            Text(texto).tipo(.nota, Tema.Color.tinta)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("carga")
    }
}

/// Contenedor base: fondo de hoja, filete y radio de 4 pt (DISENO 6).
struct HojaView<Contenido: View>: View {
    var relleno: CGFloat = Tema.Medida.relleno
    @ViewBuilder var contenido: () -> Contenido

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { contenido() }
            .padding(relleno)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tema.Color.hoja, in: RoundedRectangle(cornerRadius: Tema.Medida.radioHoja))
            .overlay(RoundedRectangle(cornerRadius: Tema.Medida.radioHoja).strokeBorder(Tema.Color.linea, lineWidth: Tema.Medida.filete))
    }
}

/// Filete entre filas, con sangría de 16 pt.
struct Filete: View {
    var sangria: CGFloat = 16

    var body: some View {
        Rectangle().fill(Tema.Color.linea).frame(height: Tema.Medida.filete).padding(.leading, sangria)
            .accessibilityHidden(true)
    }
}

/// Talón: el código de copia como resguardo (DISENO 6.3).
struct TalonView: View {
    let codigo: String
    var grande = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("Código de copia").uppercased(with: Locale.current)).tipo(.etiqueta, Tema.Color.tinta3)
            Text(codigo)
                .tipo(grande ? .codigoGrande : .codigo)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(Tema.Medida.relleno)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                Tema.Color.hoja
                TramaView()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Tema.Medida.radioHoja))
        .overlay(RoundedRectangle(cornerRadius: Tema.Medida.radioHoja).strokeBorder(Tema.Color.linea, lineWidth: Tema.Medida.filete))
        .overlay(alignment: .bottom) {
            LineaDiscontinua().stroke(Tema.Color.borde, style: StrokeStyle(lineWidth: 1, dash: [6, 4])).frame(height: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Código de copia: %@", codigo))
        .accessibilityIdentifier("talon.codigo")
    }
}

struct LineaDiscontinua: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

/// Punto de lista con barra vertical a la izquierda (no casillas: no es un formulario).
struct PuntoBarra: View {
    let texto: String
    var tipo: Tema.Tipo = .cuerpo

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Rectangle().fill(Tema.Color.tinta).frame(width: 4).accessibilityHidden(true)
            Text(texto).tipo(tipo).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Estado vacío: trama, titular, barra, texto y acción opcional (DISENO 10).
struct EstadoVacio: View {
    let titulo: String
    let texto: String
    var accion: String?
    var alPulsar: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TramaView().frame(height: 120).frame(maxWidth: .infinity)
                .background(Tema.Color.fondo)
            Text(titulo).tipo(.seccion).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            BarraView()
            Text(texto).tipo(.nota, Tema.Color.tinta2).fixedSize(horizontal: false, vertical: true)
            if let accion, let alPulsar {
                BotonSecundario(accion, accion: alPulsar).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
