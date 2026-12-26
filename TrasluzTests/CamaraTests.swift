import CoreVideo
import Nucleo
import UIKit
import XCTest

/// El detector de bordes de la cámara propia, con las escenas de `Pruebas/escenas/`.
final class CamaraTests: XCTestCase {
    private func escena(_ nombre: String) throws -> CGImage {
        let url = try XCTUnwrap(Bundle(for: CamaraTests.self).url(forResource: nombre, withExtension: "jpg"), nombre)
        return try XCTUnwrap(UIImage(contentsOfFile: url.path)?.cgImage)
    }

    private func fotograma(_ imagen: CGImage) throws -> CVPixelBuffer {
        var salida: CVPixelBuffer?
        let opciones = [kCVPixelBufferCGImageCompatibilityKey: true, kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary
        CVPixelBufferCreate(kCFAllocatorDefault, imagen.width, imagen.height, kCVPixelFormatType_32BGRA, opciones, &salida)
        let buffer = try XCTUnwrap(salida)
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let contexto = try XCTUnwrap(CGContext(
            data: CVPixelBufferGetBaseAddress(buffer), width: imagen.width, height: imagen.height, bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue))
        contexto.draw(imagen, in: CGRect(x: 0, y: 0, width: imagen.width, height: imagen.height))
        return buffer
    }

    /// Cada escena, como imagen y como fotograma: el borde encierra la tarjeta (medida a mano, en fracciones).
    func testEncuentraElDocumentoEnLasEscenas() throws {
        let esperado: [(String, CGRect)] = [
            ("documento-anverso", CGRect(x: 0.06, y: 0.32, width: 0.88, height: 0.32)),
            ("documento-inclinado", CGRect(x: 0.115, y: 0.32, width: 0.83, height: 0.34)),
            ("documento-pasaporte", CGRect(x: 0.03, y: 0.29, width: 0.94, height: 0.38))
        ]
        for (nombre, caja) in esperado {
            let imagen = try escena(nombre)
            for (via, borde) in [("imagen", DetectorVision.borde(en: imagen)), ("fotograma", DetectorVision.borde(en: try fotograma(imagen)))] {
                let q = try XCTUnwrap(borde, "\(nombre), \(via): no se ve el borde")
                let xs = q.puntos.map(\.x), ys = q.puntos.map(\.y)
                let vista = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
                print("SONDA_VISION borde \(nombre) \(via) \(vista)")
                for (a, b) in [(vista.minX, caja.minX), (vista.minY, caja.minY), (vista.maxX, caja.maxX), (vista.maxY, caja.maxY)] {
                    XCTAssertEqual(a, b, accuracy: 0.04, "\(nombre), \(via): \(vista)")
                }
            }
        }
    }

    func testEnUnaMesaVaciaNoHayDocumento() throws {
        XCTAssertNil(DetectorVision.borde(en: try fotograma(escena("mesa-vacia"))))
    }
}
