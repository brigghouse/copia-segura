@preconcurrency import AVFoundation
import CoreImage
import Nucleo
import UIKit

/// Cámara propia para los iPhone sin el escáner de VisionKit. Busca el borde del documento en los
/// fotogramas, fuera del hilo principal y de uno en uno, y hace la foto.
final class SesionCamara: NSObject, @unchecked Sendable {
    enum Suceso: Sendable {
        case lista
        case sinCamara
        /// Borde visto (o no), tamaño del fotograma y cuánto falta para el disparo automático.
        case borde(Cuadrilatero?, CGSize, Double)
        case foto(Data)
    }

    let sesion = AVCaptureSession()
    private let aviso: @Sendable (Suceso) -> Void
    /// Configurar, arrancar y parar.
    private let colaSesion = DispatchQueue(label: "trasluz.camara.sesion")
    /// Fotogramas y Vision. Todo lo de abajo se toca solo desde aquí.
    private let colaVideo = DispatchQueue(label: "trasluz.camara.video", qos: .userInitiated)
    private let salidaVideo = AVCaptureVideoDataOutput()
    private let salidaFoto = AVCapturePhotoOutput()
    private var configurada = false
    private var estabilizador = Estabilizador()
    private var automatico = true
    private var disparando = false
    private var entregada = false
    private var quiereFotograma = false

    init(aviso: @escaping @Sendable (Suceso) -> Void) {
        self.aviso = aviso
    }

    func arrancar() {
        colaSesion.async { [self] in
            if !configurada { configurar() }
            guard configurada else {
                aviso(.sinCamara)
                return
            }
            if !sesion.isRunning { sesion.startRunning() }
            aviso(.lista)
        }
    }

    func parar() {
        salidaVideo.setSampleBufferDelegate(nil, queue: nil)
        colaSesion.async { [self] in
            if sesion.isRunning { sesion.stopRunning() }
        }
    }

    func ponerAutomatico(_ valor: Bool) {
        colaVideo.async { [self] in
            automatico = valor
            estabilizador.reiniciar()
        }
    }

    func disparar() {
        colaVideo.async { [self] in disparo() }
    }

    private func configurar() {
        let trasera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        guard let camara = trasera ?? AVCaptureDevice.default(for: .video),
              let entrada = try? AVCaptureDeviceInput(device: camara) else { return }
        sesion.beginConfiguration()
        defer { sesion.commitConfiguration() }
        if sesion.canSetSessionPreset(.photo) { sesion.sessionPreset = .photo }
        guard sesion.canAddInput(entrada) else { return }
        sesion.addInput(entrada)
        guard sesion.canAddOutput(salidaVideo) else { return }
        salidaVideo.alwaysDiscardsLateVideoFrames = true
        salidaVideo.setSampleBufferDelegate(self, queue: colaVideo)
        sesion.addOutput(salidaVideo)
        if sesion.canAddOutput(salidaFoto) { sesion.addOutput(salidaFoto) }
        for conexion in [salidaVideo.connection(with: .video), salidaFoto.connection(with: .video)].compactMap({ $0 })
        where conexion.isVideoRotationAngleSupported(90) {
            // La app va siempre en vertical.
            conexion.videoRotationAngle = 90
        }
        if (try? camara.lockForConfiguration()) != nil {
            if camara.isFocusModeSupported(.continuousAutoFocus) { camara.focusMode = .continuousAutoFocus }
            camara.unlockForConfiguration()
        }
        configurada = true
    }

    /// En `colaVideo`.
    private func disparo() {
        guard !disparando, !entregada else { return }
        disparando = true
        if let conexion = salidaFoto.connection(with: .video), conexion.isActive, conexion.isEnabled {
            salidaFoto.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
            // Si la foto no llega, vale un fotograma.
            colaVideo.asyncAfter(deadline: .now() + 2.5) { [self] in quiereFotograma = !entregada }
        } else {
            quiereFotograma = true
        }
    }

    /// En `colaVideo`. Solo sale una foto.
    private func entregar(_ datos: Data) {
        guard !entregada else { return }
        entregada = true
        aviso(.foto(datos))
    }
}

extension SesionCamara: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput muestra: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !entregada, let fotograma = CMSampleBufferGetImageBuffer(muestra) else { return }
        if quiereFotograma {
            let imagen = CIImage(cvPixelBuffer: fotograma)
            if let cg = CIContext().createCGImage(imagen, from: imagen.extent),
               let datos = UIImage(cgImage: cg).jpegData(compressionQuality: 0.95) {
                entregar(datos)
            }
            return
        }
        guard !disparando else { return }
        let borde = DetectorVision.borde(en: fotograma)
        let quieto = estabilizador.anadir(borde)
        aviso(.borde(borde, CGSize(width: CVPixelBufferGetWidth(fotograma), height: CVPixelBufferGetHeight(fotograma)),
                     automatico ? estabilizador.progreso : 0))
        if quieto, automatico { disparo() }
    }
}

extension SesionCamara: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto foto: AVCapturePhoto, error: Error?) {
        let datos = error == nil ? foto.fileDataRepresentation() : nil
        colaVideo.async { [self] in
            if let datos { entregar(datos) } else { quiereFotograma = true }
        }
    }
}
