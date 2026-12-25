import SwiftUI
import UIKit

/// P3 · Encuadre: cuatro esquinas arrastrables con lupa.
struct EncuadreView: View {
    @Environment(\.dynamicTypeSize) private var tamanoTipo
    let modelo: ModeloFlujo
    @State private var arrastrando: Int?

    var body: some View {
        PasoFlujo(modelo: modelo, paso: .encuadre, nombre: L("Encuadre"), titulo: nil, desplazable: false) {
            VStack(spacing: 0) {
                if !modelo.esquinasHalladas {
                    Aviso(clase: .reserva, texto: L("No he encontrado los bordes. Ajusta las esquinas."), identificador: "encuadre.aviso")
                        .padding(.horizontal, Tema.Medida.margen)
                        .padding(.bottom, 8)
                }
                if let imagen = modelo.imagenEncuadre {
                    lienzo(imagen)
                } else {
                    Tema.Color.hundido
                }
            }
        } pie: {
            FranjaInferior {
                let botones = Group {
                    BotonSecundario(L("Girar"), icono: "rotate.right") { Task { await modelo.girar() } }
                        .frame(maxWidth: tamanoTipo.isAccessibilitySize ? .infinity : 130)
                        .accessibilityIdentifier("encuadre.girar")
                    BotonPrincipal(L("Continuar")) { Task { await modelo.confirmarEncuadre() } }
                        .accessibilityIdentifier("encuadre.continuar")
                }
                if tamanoTipo.isAccessibilitySize {
                    VStack(spacing: 8) { botones }
                } else {
                    HStack(spacing: 12) { botones }
                }
            }
            .disabled(modelo.cargando)
        }
    }

    private func lienzo(_ imagen: CGImage) -> some View {
        GeometryReader { geometria in
            let marco = marcoAjustado(imagen: CGSize(width: imagen.width, height: imagen.height), en: geometria.size, margen: 24)
            let puntos = modelo.cuadro.puntos.map { CGPoint(x: marco.minX + $0.x * marco.width, y: marco.minY + $0.y * marco.height) }
            ZStack(alignment: .topLeading) {
                Tema.Color.hundido
                Image(decorative: imagen, scale: 1)
                    .resizable()
                    .frame(width: marco.width, height: marco.height)
                    .position(x: marco.midX, y: marco.midY)
                    .accessibilityHidden(true)
                // Exterior oscurecido y contorno del recorte.
                Path { trazo in
                    trazo.addRect(marco)
                    trazo.addLines(puntos)
                    trazo.closeSubpath()
                }
                .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)
                Path { trazo in
                    trazo.addLines(puntos)
                    trazo.closeSubpath()
                }
                .stroke(Tema.Color.seleccion, lineWidth: 2)
                .allowsHitTesting(false)
                ForEach(0..<4, id: \.self) { indice in
                    tirador(indice, punto: puntos[indice], marco: marco)
                }
                if let arrastrando {
                    Lupa(imagen: imagen, punto: modelo.cuadro[arrastrando])
                        .position(x: min(max(puntos[arrastrando].x, 56), geometria.size.width - 56),
                                  y: max(puntos[arrastrando].y - 72 - 48, 52))
                        .allowsHitTesting(false)
                }
            }
            .coordinateSpace(name: "encuadre")
            .accessibilityElement(children: .contain)
        }
    }

    private func tirador(_ indice: Int, punto: CGPoint, marco: CGRect) -> some View {
        let nombres = [L("Esquina superior izquierda"), L("Esquina superior derecha"),
                       L("Esquina inferior derecha"), L("Esquina inferior izquierda")]
        return Circle()
            .fill(Color.white)
            .overlay(Circle().strokeBorder(Color.black, lineWidth: 1))
            .frame(width: 28, height: 28)
            .frame(width: Tema.Medida.toque, height: Tema.Medida.toque)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("encuadre"))
                    .onChanged { valor in
                        arrastrando = indice
                        let x = min(max((valor.location.x - marco.minX) / marco.width, 0), 1)
                        let y = min(max((valor.location.y - marco.minY) / marco.height, 0), 1)
                        modelo.cuadro[indice] = CGPoint(x: x, y: y)
                    }
                    .onEnded { _ in
                        arrastrando = nil
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(nombres[indice])
            .accessibilityAction(named: Text(L("Mover arriba"))) { empujar(indice, dx: 0, dy: -0.01) }
            .accessibilityAction(named: Text(L("Mover abajo"))) { empujar(indice, dx: 0, dy: 0.01) }
            .accessibilityAction(named: Text(L("Mover a la izquierda"))) { empujar(indice, dx: -0.01, dy: 0) }
            .accessibilityAction(named: Text(L("Mover a la derecha"))) { empujar(indice, dx: 0.01, dy: 0) }
            .accessibilityIdentifier("encuadre.esquina.\(indice)")
            .position(punto)
    }

    private func empujar(_ indice: Int, dx: CGFloat, dy: CGFloat) {
        let actual = modelo.cuadro[indice]
        modelo.cuadro[indice] = CGPoint(x: min(max(actual.x + dx, 0), 1), y: min(max(actual.y + dy, 0), 1))
    }
}

/// Lupa del encuadre: la única forma circular de la app, porque es una lente (DISENO 10).
struct Lupa: View {
    let imagen: CGImage
    /// Punto normalizado que se amplía.
    let punto: CGPoint

    var body: some View {
        let diametro: CGFloat = 96
        let aumento: CGFloat = 2.5
        // La imagen se pinta a un tamaño tal que 96 pt de lupa cubren 96/2,5 pt de una vista de 320 pt.
        let base: CGFloat = 320 * aumento
        let proporcion = CGFloat(imagen.height) / CGFloat(max(imagen.width, 1))
        let tamano = CGSize(width: base, height: base * proporcion)
        ZStack {
            Image(decorative: imagen, scale: 1)
                .resizable()
                .frame(width: tamano.width, height: tamano.height)
                .offset(x: tamano.width / 2 - punto.x * tamano.width, y: tamano.height / 2 - punto.y * tamano.height)
            Rectangle().fill(Color.white).frame(width: 1, height: 20)
            Rectangle().fill(Color.white).frame(width: 20, height: 1)
        }
        .frame(width: diametro, height: diametro)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
        .overlay(Circle().strokeBorder(Color.black, lineWidth: 1).padding(-1))
        .accessibilityHidden(true)
    }
}
