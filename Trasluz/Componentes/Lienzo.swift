import SwiftUI
import UIKit

/// Marco «aspect fit» centrado de una imagen dentro de un tamaño, con margen.
func marcoAjustado(imagen: CGSize, en tamano: CGSize, margen: CGFloat = 12) -> CGRect {
    let disponible = CGSize(width: max(tamano.width - margen * 2, 1), height: max(tamano.height - margen * 2, 1))
    guard imagen.width > 0, imagen.height > 0 else { return CGRect(origin: .zero, size: tamano) }
    let escala = min(disponible.width / imagen.width, disponible.height / imagen.height)
    let ajustado = CGSize(width: imagen.width * escala, height: imagen.height * escala)
    return CGRect(x: (tamano.width - ajustado.width) / 2, y: (tamano.height - ajustado.height) / 2,
                  width: ajustado.width, height: ajustado.height)
}

/// Vista previa de la marca de agua: renglones de texto a −30° con la opacidad real.
struct MarcaPrevia: View {
    let texto: String
    let opacidad: Double

    var body: some View {
        Canvas { contexto, tamano in
            let lado = min(tamano.width, tamano.height)
            let cuerpo = max(lado * 0.026, 5)
            let fuente = Font.custom(Tipografia.negrita, fixedSize: cuerpo)
            let claro = contexto.resolve(Text(texto + "   ·   ").font(fuente).foregroundStyle(Color.white.opacity(opacidad)))
            let oscuro = contexto.resolve(Text(texto + "   ·   ").font(fuente).foregroundStyle(Color.black.opacity(opacidad)))
            let ancho = max(claro.measure(in: CGSize(width: 10_000, height: 100)).width, 10)
            let renglon = cuerpo * 3.2
            let diagonal = hypot(tamano.width, tamano.height)
            let borde = max(cuerpo * 0.06, 0.5)
            contexto.translateBy(x: tamano.width / 2, y: tamano.height / 2)
            contexto.rotate(by: .degrees(-30))
            var fila = 0
            var y = -diagonal / 2
            while y < diagonal / 2 {
                var x = -diagonal / 2 - (fila % 2 == 0 ? 0 : ancho / 2)
                while x < diagonal / 2 {
                    contexto.draw(oscuro, at: CGPoint(x: x + borde, y: y + borde), anchor: .topLeading)
                    contexto.draw(oscuro, at: CGPoint(x: x - borde, y: y - borde), anchor: .topLeading)
                    contexto.draw(claro, at: CGPoint(x: x, y: y), anchor: .topLeading)
                    x += ancho
                }
                y += renglon
                fila += 1
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Lienzo del editor: la imagen, las zonas (lo que se ve tapado es lo que saldrá tapado) y la
/// marca de agua por encima. Zoom con pellizco; con zoom, arrastrar el fondo desplaza.
struct Lienzo: View {
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    let imagen: CGImage
    let grises: Bool
    let zonas: [ZonaLienzo]
    @Binding var seleccion: UUID?
    let textoMarca: String?
    let opacidadMarca: Double
    let alEmpezarCambio: () -> Void
    let alAjustar: (UUID, Rect01) -> Void
    let alAlternar: (UUID) -> Void
    let alEliminar: (UUID) -> Void

    @State private var escala: CGFloat = 1
    @State private var escalaBase: CGFloat = 1
    @State private var desplazamiento: CGSize = .zero
    @State private var desplazamientoBase: CGSize = .zero
    @State private var rectInicial: Rect01?

    var body: some View {
        GeometryReader { geometria in
            let marco = marcoAjustado(imagen: CGSize(width: imagen.width, height: imagen.height), en: geometria.size)
            ZStack(alignment: .topLeading) {
                Tema.Color.hundido
                    .contentShape(Rectangle())
                    .onTapGesture { seleccion = nil }
                    .accessibilityHidden(true)
                ZStack(alignment: .topLeading) {
                    Image(decorative: imagen, scale: 1)
                        .resizable()
                        .interpolation(.medium)
                        .saturation(grises ? 0 : 1)
                        .frame(width: marco.width, height: marco.height)
                        .onTapGesture { seleccion = nil }
                        .accessibilityHidden(true)
                    ForEach(zonas) { zona in
                        vistaZona(zona, marco: CGRect(origin: .zero, size: marco.size))
                    }
                    if let textoMarca {
                        MarcaPrevia(texto: textoMarca, opacidad: opacidadMarca)
                            .frame(width: marco.width, height: marco.height)
                    }
                    if let elegida = zonas.first(where: { $0.id == seleccion }) {
                        tiradores(elegida, marco: CGRect(origin: .zero, size: marco.size))
                    }
                }
                .frame(width: marco.width, height: marco.height, alignment: .topLeading)
                .offset(x: marco.minX, y: marco.minY)
                .scaleEffect(escala, anchor: .center)
                .offset(desplazamiento)
            }
            .frame(width: geometria.size.width, height: geometria.size.height)
            .clipped()
            .gesture(pellizco)
            .simultaneousGesture(arrastreFondo)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Imagen con las zonas que se tapan"))
        .accessibilityIdentifier("editor.lienzo")
    }

    private var pellizco: some Gesture {
        MagnificationGesture()
            .onChanged { valor in escala = min(max(escalaBase * valor, 1), 4) }
            .onEnded { _ in
                escalaBase = escala
                if escala <= 1.01 {
                    desplazamiento = .zero
                    desplazamientoBase = .zero
                }
            }
    }

    private var arrastreFondo: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { valor in
                guard escala > 1.01, rectInicial == nil else { return }
                desplazamiento = CGSize(width: desplazamientoBase.width + valor.translation.width,
                                        height: desplazamientoBase.height + valor.translation.height)
            }
            .onEnded { _ in desplazamientoBase = desplazamiento }
    }

    @ViewBuilder
    private func vistaZona(_ zona: ZonaLienzo, marco: CGRect) -> some View {
        let caja = zona.rect.en(marco)
        let elegida = zona.id == seleccion
        ZStack {
            if zona.activa {
                if zona.mosaico {
                    Rectangle().fill(Color(white: 0.45))
                    Image(systemName: "square.grid.3x3.fill").foregroundStyle(Color(white: 0.3))
                        .font(.system(size: min(caja.width, caja.height) * 0.6))
                } else {
                    Rectangle().fill(Tema.Color.tachado)
                }
            } else {
                Rectangle().strokeBorder(Color.black, style: StrokeStyle(lineWidth: 3.5, dash: [6, 4]))
                Rectangle().strokeBorder(Color.white, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])).padding(1)
            }
            if elegida {
                Rectangle().strokeBorder(Tema.Color.seleccion, lineWidth: 2)
            }
        }
        .animation(sinMovimiento ? nil : .easeOut(duration: 0.12), value: zona.activa)
        .frame(width: max(caja.width, 4), height: max(caja.height, 4))
        .contentShape(Rectangle())
        .onTapGesture {
            if elegida {
                alAlternar(zona.id)
                UISelectionFeedbackGenerator().selectionChanged()
            } else {
                seleccion = zona.id
            }
        }
        .gesture(elegida ? mover(zona, marco: marco) : nil)
        .accessibilityElement()
        .accessibilityLabel("\(zona.campo.nombre), \(zona.activa ? L("tapado") : L("a la vista"))")
        .accessibilityAddTraits(elegida ? [.isButton, .isSelected] : [.isButton])
        .accessibilityAction { alAlternar(zona.id) }
        .accessibilityAction(named: Text(zona.activa ? L("Destapar") : L("Tapar"))) { alAlternar(zona.id) }
        .accessibilityAction(named: Text(L("Mover arriba"))) { empujar(zona, dx: 0, dy: -0.02) }
        .accessibilityAction(named: Text(L("Mover abajo"))) { empujar(zona, dx: 0, dy: 0.02) }
        .accessibilityAction(named: Text(L("Mover a la izquierda"))) { empujar(zona, dx: -0.02, dy: 0) }
        .accessibilityAction(named: Text(L("Mover a la derecha"))) { empujar(zona, dx: 0.02, dy: 0) }
        .accessibilityAction(named: Text(L("Agrandar"))) { redimensionar(zona, factor: 1.15) }
        .accessibilityAction(named: Text(L("Reducir"))) { redimensionar(zona, factor: 0.87) }
        .accessibilityIdentifier("zona.\(zona.campo.rawValue)")
        .position(x: caja.midX, y: caja.midY)
    }

    private func mover(_ zona: ZonaLienzo, marco: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { valor in
                if rectInicial == nil {
                    rectInicial = zona.rect
                    alEmpezarCambio()
                }
                guard let inicio = rectInicial else { return }
                var nuevo = inicio
                nuevo.x += valor.translation.width / marco.width
                nuevo.y += valor.translation.height / marco.height
                alAjustar(zona.id, nuevo)
            }
            .onEnded { _ in
                rectInicial = nil
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
    }

    @ViewBuilder
    private func tiradores(_ zona: ZonaLienzo, marco: CGRect) -> some View {
        let caja = zona.rect.en(marco)
        ForEach(0..<4, id: \.self) { esquina in
            let izquierda = esquina == 0 || esquina == 3
            let arriba = esquina == 0 || esquina == 1
            Rectangle()
                .fill(Tema.Color.seleccion)
                .overlay(Rectangle().strokeBorder(Color.black, lineWidth: 1))
                .frame(width: 12, height: 12)
                .frame(width: Tema.Medida.toque, height: Tema.Medida.toque)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { valor in
                            if rectInicial == nil {
                                rectInicial = zona.rect
                                alEmpezarCambio()
                            }
                            guard let inicio = rectInicial else { return }
                            let dx = valor.translation.width / marco.width
                            let dy = valor.translation.height / marco.height
                            var x0 = inicio.x, y0 = inicio.y, x1 = inicio.x + inicio.ancho, y1 = inicio.y + inicio.alto
                            if izquierda { x0 = min(x0 + dx, x1 - 0.03) } else { x1 = max(x1 + dx, x0 + 0.03) }
                            if arriba { y0 = min(y0 + dy, y1 - 0.03) } else { y1 = max(y1 + dy, y0 + 0.03) }
                            x0 = max(x0, 0); y0 = max(y0, 0); x1 = min(x1, 1); y1 = min(y1, 1)
                            alAjustar(zona.id, Rect01(x: x0, y: y0, ancho: x1 - x0, alto: y1 - y0))
                        }
                        .onEnded { _ in
                            rectInicial = nil
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                )
                .position(x: izquierda ? caja.minX : caja.maxX, y: arriba ? caja.minY : caja.maxY)
                .accessibilityHidden(true)
        }
        if zona.origen == .manual {
            Button {
                alEliminar(zona.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color.black)
                    .frame(width: 32, height: 32)
                    .background(Tema.Color.seleccion, in: RoundedRectangle(cornerRadius: Tema.Medida.radioControl))
                    .frame(width: Tema.Medida.toque, height: Tema.Medida.toque)
            }
            .position(x: caja.midX, y: min(caja.maxY + 26, marco.maxY - 22))
            .accessibilityLabel(L("Eliminar zona"))
            .accessibilityIdentifier("editor.eliminarZona")
        }
    }

    private func empujar(_ zona: ZonaLienzo, dx: Double, dy: Double) {
        alEmpezarCambio()
        var nuevo = zona.rect
        nuevo.x += dx
        nuevo.y += dy
        alAjustar(zona.id, nuevo)
    }

    private func redimensionar(_ zona: ZonaLienzo, factor: Double) {
        alEmpezarCambio()
        let centroX = zona.rect.x + zona.rect.ancho / 2
        let centroY = zona.rect.y + zona.rect.alto / 2
        let ancho = min(zona.rect.ancho * factor, 1)
        let alto = min(zona.rect.alto * factor, 1)
        alAjustar(zona.id, Rect01(x: centroX - ancho / 2, y: centroY - alto / 2, ancho: ancho, alto: alto))
    }
}
