#if canImport(Vision) && canImport(CoreGraphics)
import CoreGraphics
import Foundation
import Vision

/// Detector real, con la API clásica de Vision (disponible en iOS 17). Todo ocurre en el
/// dispositivo. Los textos leídos se devuelven a quien llama y no se guardan.
public struct DetectorVision: Detector {
    /// Cuánto se amplía cada cara por lado, respecto a su tamaño (PLAN 6).
    public static let ampliacionCara = 0.25

    public init() {}

    public func detectar(en imagen: Imagen, opciones: OpcionesDeteccion) async throws -> Deteccion {
        guard let cg = imagen.cgImage else { throw ErrorNucleo.sinMemoria }
        let manejador = VNImageRequestHandler(cgImage: cg, options: [:])
        var resultado = Deteccion()

        if opciones.contains(.texto) {
            let peticion = VNRecognizeTextRequest()
            peticion.recognitionLevel = .accurate
            peticion.usesLanguageCorrection = false
            peticion.recognitionLanguages = ["es-ES", "en-GB"]
            do {
                try manejador.perform([peticion])
                for observacion in peticion.results ?? [] {
                    guard let candidato = observacion.topCandidates(1).first else { continue }
                    resultado.textos.append(TextoDetectado(
                        texto: candidato.string, rect: RectNorm(vision: observacion.boundingBox).recortado))
                }
            } catch {
                resultado.lecturaDisponible = false
            }
        }
        if opciones.contains(.caras) {
            let peticion = VNDetectFaceRectanglesRequest()
            if (try? manejador.perform([peticion])) != nil {
                for observacion in peticion.results ?? [] {
                    resultado.caras.append(
                        RectNorm(vision: observacion.boundingBox).ampliado(fraccion: Self.ampliacionCara).recortado)
                }
            }
        }
        if opciones.contains(.codigos) {
            let peticion = VNDetectBarcodesRequest()
            if (try? manejador.perform([peticion])) != nil {
                for observacion in peticion.results ?? [] {
                    resultado.codigos.append(RectNorm(vision: observacion.boundingBox).recortado)
                }
            }
        }
        return resultado
    }

    public func esquinas(en imagen: Imagen) async throws -> Cuadrilatero? {
        guard let cg = imagen.cgImage else { throw ErrorNucleo.sinMemoria }
        let manejador = VNImageRequestHandler(cgImage: cg, options: [:])
        let segmentacion = VNDetectDocumentSegmentationRequest()
        if (try? manejador.perform([segmentacion])) != nil, let observacion = segmentacion.results?.first {
            let q = Self.cuadrilatero(observacion)
            if q.esBordeCreible(proporcionDeLaImagen: imagen.proporcion) { return q }
        }
        let rectangulos = VNDetectRectanglesRequest()
        rectangulos.minimumConfidence = 0.6
        rectangulos.minimumAspectRatio = 0.3
        rectangulos.maximumObservations = 5
        rectangulos.minimumSize = 0.3
        if (try? manejador.perform([rectangulos])) != nil, let observaciones = rectangulos.results {
            return observaciones.map(Self.cuadrilatero)
                .filter { $0.esBordeCreible(proporcionDeLaImagen: imagen.proporcion) }
                .max { $0.superficie < $1.superficie }
        }
        return nil
    }

    static func cuadrilatero(_ o: VNRectangleObservation) -> Cuadrilatero {
        Cuadrilatero(
            supIzq: PuntoNorm(vision: o.topLeft), supDer: PuntoNorm(vision: o.topRight),
            infDer: PuntoNorm(vision: o.bottomRight), infIzq: PuntoNorm(vision: o.bottomLeft)
        ).recortado
    }
}
#endif
