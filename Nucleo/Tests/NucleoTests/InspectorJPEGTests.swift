import Foundation
import XCTest
@testable import Nucleo

final class InspectorJPEGTests: XCTestCase {
    func segmento(_ marca: UInt8, _ cuerpo: [UInt8]) -> [UInt8] {
        let n = cuerpo.count + 2
        return [0xFF, marca, UInt8(n >> 8), UInt8(n & 0xFF)] + cuerpo
    }

    func testReconoceMiniaturasYDatosAnadidos() {
        let scan = segmento(0xDA, [1, 2, 3]) + [0x12, 0xFF, 0x00, 0x34, 0xFF, 0xD0, 0x56, 0xFF, 0xD9]
        let limpio = Data([0xFF, 0xD8] + segmento(0xE0, [74, 70, 73, 70]) + scan)
        XCTAssertTrue(InspectorJPEG.inspeccionar(limpio).soloLaImagen)
        let miniatura = Data([0xFF, 0xD8] + segmento(0xE1, [69, 120, 0xFF, 0xD8, 0xFF, 0xDB, 0xFF, 0xD9]) + scan)
        XCTAssertEqual(InspectorJPEG.inspeccionar(miniatura).miniaturas, 1)
        XCTAssertFalse(InspectorJPEG.inspeccionar(miniatura).soloLaImagen)
        XCTAssertEqual(InspectorJPEG.inspeccionar(limpio + Data([1, 2, 3])).bytesSobrantes, 3)
        XCTAssertFalse(InspectorJPEG.inspeccionar(limpio.dropLast(2)).valido)
        XCTAssertFalse(InspectorJPEG.inspeccionar(Data("nada".utf8)).valido)
    }
}
