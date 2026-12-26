import XCTest
@testable import Nucleo

final class EstabilizadorTests: XCTestCase {
    private func borde(_ d: Double = 0) -> Cuadrilatero {
        Cuadrilatero(supIzq: PuntoNorm(x: 0.1 + d, y: 0.3), supDer: PuntoNorm(x: 0.9 + d, y: 0.3),
                     infDer: PuntoNorm(x: 0.9 + d, y: 0.6), infIzq: PuntoNorm(x: 0.1 + d, y: 0.6))
    }

    func testDisparaCuandoLlevaQuietoLosFotogramasPedidos() {
        var e = Estabilizador(fotogramas: 5, tolerancia: 0.01)
        XCTAssertEqual((0..<5).map { e.anadir(borde(Double($0 % 2) * 0.005)) }, [false, false, false, false, true])
        XCTAssertEqual(e.progreso, 1)
    }

    func testSiSeMueveEmpiezaDeNuevo() {
        var e = Estabilizador(fotogramas: 3, tolerancia: 0.01)
        XCTAssertFalse(e.anadir(borde()))
        XCTAssertFalse(e.anadir(borde()))
        XCTAssertFalse(e.anadir(borde(0.05)))
        XCTAssertFalse(e.anadir(borde(0.05)))
        XCTAssertTrue(e.anadir(borde(0.05)))
    }

    func testAguantaFallosSueltosPeroNoUnaPerdida() {
        var e = Estabilizador(fotogramas: 3, tolerancia: 0.01)
        _ = e.anadir(borde()); _ = e.anadir(borde())
        XCTAssertFalse(e.anadir(nil))
        XCTAssertTrue(e.anadir(borde()))
        for _ in 0..<4 { XCTAssertFalse(e.anadir(nil)) }
        XCTAssertEqual(e.progreso, 0)
    }
}
