import AVFoundation
import Nucleo
import SwiftUI
import UIKit

/// Lo que ve la pantalla de la cámara.
@MainActor
@Observable
final class ModeloCamara {
    enum Estado { case pidiendo, denegada, sinCamara, lista }

    private(set) var estado: Estado = .pidiendo
    private(set) var borde: Cuadrilatero?
    private(set) var fotograma: CGSize = .zero
    private(set) var progreso = 0.0
    private(set) var disparando = false
    var automatico = true { didSet { sesion?.ponerAutomatico(automatico) } }
    private(set) var sesion: SesionCamara?
    var alHacerFoto: (Data) -> Void = { _ in }
    /// Solo en pruebas: imagen fija en lugar de la cámara.
    private(set) var escena: UIImage?

    func empezar() async {
        guard sesion == nil else { return }
        if let datos = ModoPrueba.escenaCamara, let imagen = UIImage(data: datos), let cg = imagen.cgImage {
            escena = imagen
            fotograma = imagen.size
            borde = DetectorVision.borde(en: cg)
            progreso = 0.6
            estado = .lista
            return
        }
        let permiso = AVCaptureDevice.authorizationStatus(for: .video)
        var concedido = permiso == .authorized
        if permiso == .notDetermined { concedido = await AVCaptureDevice.requestAccess(for: .video) }
        guard concedido else {
            estado = .denegada
            return
        }
        let nueva = SesionCamara { [weak self] suceso in
            Task { @MainActor in self?.recibir(suceso) }
        }
        sesion = nueva
        nueva.arrancar()
    }

    func parar() {
        sesion?.parar()
        sesion = nil
    }

    func disparar() {
        guard !disparando else { return }
        disparando = true
        if let datos = ModoPrueba.escenaCamara, escena != nil {
            alHacerFoto(datos)
            return
        }
        sesion?.disparar()
    }

    private func recibir(_ suceso: SesionCamara.Suceso) {
        switch suceso {
        case .lista: estado = .lista
        case .sinCamara: estado = .sinCamara
        case .borde(let visto, let tamano, let avance):
            borde = visto
            fotograma = tamano
            progreso = avance
        case .foto(let datos):
            disparando = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            alHacerFoto(datos)
        }
    }
}

/// Cámara de documentos propia, con el orden de la del sistema: cerrar arriba, disparo abajo.
struct CamaraView: View {
    @Environment(\.openURL) private var abrir
    let alTerminar: (Data?) -> Void
    @State private var modelo = ModeloCamara()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch modelo.estado {
            case .pidiendo:
                ProgressView().controlSize(.large).tint(.white)
            case .denegada:
                ContentUnavailableView {
                    Label(L("Sin acceso a la cámara"), systemImage: "camera")
                } description: {
                    Text(L("Puedes darlo en Ajustes, o elegir una foto que ya tengas."))
                } actions: {
                    BotonPrincipal(L("Abrir Ajustes")) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { abrir(url) }
                    }
                    // Fuera de una barra, el tamaño normal se queda en unos 34 puntos de alto.
                    .controlSize(.large)
                    .accessibilityIdentifier("camara.ajustes")
                }
            case .sinCamara:
                ContentUnavailableView(L("No hay cámara"), systemImage: "camera", description: Text(L("Elige una foto que ya tengas.")))
            case .lista:
                visor
            }
        }
        .safeAreaInset(edge: .top) { barraSuperior }
        .safeAreaInset(edge: .bottom) { if modelo.estado == .lista { barraInferior } }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .task {
            modelo.alHacerFoto = { alTerminar($0) }
            await modelo.empezar()
        }
        .onDisappear { modelo.parar() }
    }

    @ViewBuilder
    private var visor: some View {
        if modelo.escena != nil || modelo.sesion != nil {
            GeometryReader { geometria in
                Group {
                    if let escena = modelo.escena {
                        Image(uiImage: escena).resizable().scaledToFill().frame(width: geometria.size.width, height: geometria.size.height)
                    } else if let sesion = modelo.sesion?.sesion {
                        VistaPrevia(sesion: sesion)
                    }
                }
                    .overlay {
                        if let borde = modelo.borde {
                            let trazo = trazado(borde, en: geometria.size)
                            trazo.fill(Color.accentColor.opacity(0.22))
                            trazo.stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                        }
                    }
                    .clipped()
            }
            .ignoresSafeArea()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L("Vista de la cámara"))
            .accessibilityValue(modelo.borde == nil ? L("Ningún documento a la vista") : L("Documento a la vista"))
            .accessibilityIdentifier("camara.vista")
        }
    }

    /// Pasa el borde del fotograma a la vista, que lo enseña recortado para llenar la pantalla.
    private func trazado(_ borde: Cuadrilatero, en vista: CGSize) -> Path {
        let foto = modelo.fotograma
        guard foto.width > 0, foto.height > 0 else { return Path() }
        let escala = max(vista.width / foto.width, vista.height / foto.height)
        let dx = (vista.width - foto.width * escala) / 2, dy = (vista.height - foto.height * escala) / 2
        return Path { p in
            p.addLines(borde.puntos.map { CGPoint(x: dx + $0.x * foto.width * escala, y: dy + $0.y * foto.height * escala) })
            p.closeSubpath()
        }
    }

    private var barraSuperior: some View {
        HStack {
            Button { alTerminar(nil) } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.45), in: Circle())
            }
            .accessibilityLabel(L("Cerrar"))
            .accessibilityIdentifier("camara.cerrar")
            Spacer()
            if modelo.estado == .lista {
                Button { modelo.automatico.toggle() } label: {
                    Text(modelo.automatico ? L("Automático") : L("Manual"))
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(.black.opacity(0.45), in: Capsule())
                }
                .accessibilityLabel(L("Disparo"))
                .accessibilityValue(modelo.automatico ? L("Automático") : L("Manual"))
                .accessibilityIdentifier("camara.modo")
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private var barraInferior: some View {
        VStack(spacing: 18) {
            Text(modelo.borde == nil ? L("Coloca el documento a la vista") : L("No te muevas"))
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.black.opacity(0.45), in: Capsule())
                .accessibilityHidden(true)
            Button { modelo.disparar() } label: {
                ZStack {
                    Circle().fill(.white).frame(width: 62, height: 62)
                    Circle().stroke(.white.opacity(0.5), lineWidth: 4).frame(width: 76, height: 76)
                    Circle().trim(from: 0, to: modelo.progreso)
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 76, height: 76)
                }
            }
            .buttonStyle(.plain)
            .opacity(modelo.disparando ? 0.4 : 1)
            .disabled(modelo.disparando)
            .accessibilityLabel(L("Hacer la foto"))
            .accessibilityIdentifier("camara.disparo")
        }
        .foregroundStyle(.white)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity)
    }
}

/// Capa de vista previa de AVFoundation.
private struct VistaPrevia: UIViewRepresentable {
    let sesion: AVCaptureSession

    final class Vista: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var capa: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> Vista {
        let vista = Vista()
        vista.capa?.session = sesion
        vista.capa?.videoGravity = .resizeAspectFill
        return vista
    }

    func updateUIView(_ vista: Vista, context: Context) {}
}
