import SwiftUI
import UIKit

/// Recorte: cuatro esquinas arrastrables con lupa, sobre negro como en la cámara del sistema.
struct EncuadreView: View {
    @State private var imagen: CGImage
    @State private var cuadro: Cuadro
    let sinBordes: Bool
    let motor: any Motor
    let alConfirmar: (CGImage, Cuadro) async -> Void
    let alCancelar: () -> Void
    @State private var arrastrando: Int?
    @State private var trabajando = false

    init(imagen: CGImage, cuadro: Cuadro, sinBordes: Bool = false, motor: any Motor,
         alConfirmar: @escaping (CGImage, Cuadro) async -> Void, alCancelar: @escaping () -> Void) {
        _imagen = State(initialValue: imagen)
        _cuadro = State(initialValue: cuadro)
        self.sinBordes = sinBordes
        self.motor = motor
        self.alConfirmar = alConfirmar
        self.alCancelar = alCancelar
    }

    var body: some View {
        VStack(spacing: 0) {
            if sinBordes {
                Text(L("No he encontrado los bordes. Ajusta las esquinas."))
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .accessibilityIdentifier("encuadre.aviso")
            }
            lienzo
        }
        .background(Color.black.ignoresSafeArea())
        .overlay { if trabajando { ProgressView().controlSize(.large).tint(.white) } }
        .disabled(trabajando)
        .navigationTitle(L("Recortar"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar, .bottomBar)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(L("Cancelar"), role: .cancel, action: alCancelar)
                    .accessibilityIdentifier("encuadre.cancelar")
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Button {
                    girar()
                } label: {
                    Label(L("Girar"), systemImage: "rotate.right")
                }
                .accessibilityIdentifier("encuadre.girar")
                Spacer()
                Button(L("Continuar")) { confirmar() }
                    .botonPrincipal()
                    .accessibilityIdentifier("encuadre.continuar")
            }
        }
        .preferredColorScheme(.dark)
    }

    private func girar() {
        trabajando = true
        Task {
            imagen = await motor.girar(imagen)
            cuadro = await motor.esquinas(en: imagen) ?? .porDefecto
            trabajando = false
        }
    }

    private func confirmar() {
        trabajando = true
        Task {
            await alConfirmar(imagen, cuadro)
            trabajando = false
        }
    }

    private var lienzo: some View {
        GeometryReader { geometria in
            let marco = marcoAjustado(imagen: CGSize(width: imagen.width, height: imagen.height), en: geometria.size, margen: 24)
            let puntos = cuadro.puntos.map { CGPoint(x: marco.minX + $0.x * marco.width, y: marco.minY + $0.y * marco.height) }
            ZStack(alignment: .topLeading) {
                Color.black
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
                .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)
                Path { trazo in
                    trazo.addLines(puntos)
                    trazo.closeSubpath()
                }
                .stroke(Color.white, lineWidth: 2)
                .allowsHitTesting(false)
                ForEach(0..<4, id: \.self) { indice in
                    tirador(indice, punto: puntos[indice], marco: marco)
                }
                if let arrastrando {
                    Lupa(imagen: imagen, punto: cuadro[arrastrando])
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
            .frame(width: 22, height: 22)
            .shadow(color: .black.opacity(0.4), radius: 3)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("encuadre"))
                    .onChanged { valor in
                        arrastrando = indice
                        let x = min(max((valor.location.x - marco.minX) / marco.width, 0), 1)
                        let y = min(max((valor.location.y - marco.minY) / marco.height, 0), 1)
                        cuadro[indice] = CGPoint(x: x, y: y)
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
        let actual = cuadro[indice]
        cuadro[indice] = CGPoint(x: min(max(actual.x + dx, 0), 1), y: min(max(actual.y + dy, 0), 1))
    }
}

/// Lupa que sigue a la esquina que se arrastra.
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
