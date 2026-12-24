import UIKit
import Vision
import XCTest

/// Sonda del riesgo 5 del plan: ¿funciona el OCR de Vision en el simulador del runner?
/// No bloquea el CI: si Vision no responde, la prueba se salta y deja el motivo escrito.
final class SondaVisionTests: XCTestCase {
    func testOCRDisponibleEnElSimulador() throws {
        let formato = UIGraphicsImageRendererFormat()
        formato.scale = 1
        formato.opaque = true
        let tamano = CGSize(width: 1400, height: 400)
        let imagen = UIGraphicsImageRenderer(size: tamano, format: formato).image { contexto in
            UIColor.white.setFill()
            contexto.fill(CGRect(origin: .zero, size: tamano))
            let atributos: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 96, weight: .semibold),
                .foregroundColor: UIColor.black
            ]
            ("12345678Z MUESTRA" as NSString).draw(at: CGPoint(x: 60, y: 140), withAttributes: atributos)
        }
        let cgImage = try XCTUnwrap(imagen.cgImage)

        let peticion = VNRecognizeTextRequest()
        peticion.recognitionLevel = .accurate
        peticion.usesLanguageCorrection = false
        peticion.recognitionLanguages = ["es-ES", "en-GB"]

        do {
            try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([peticion])
        } catch {
            print("SONDA_VISION error=\(error)")
            throw XCTSkip("Vision no pudo ejecutar el OCR en este simulador: \(error)")
        }

        let textos = (peticion.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        print("SONDA_VISION textos=\(textos)")
        let leido = textos.joined(separator: " ").replacingOccurrences(of: " ", with: "")
        guard leido.contains("12345678Z") else {
            throw XCTSkip("El OCR respondió, pero no leyó el número de muestra: \(textos)")
        }
    }
}
