import Foundation
import XCTest
@testable import Nucleo

final class MarcaTextoTests: XCTestCase {
    func testCodigoDeCopia() {
        var generador = Semilla(42)
        var vistos = Set<String>()
        for _ in 0..<10_000 {
            let codigo = CodigoCopia.nuevo(usando: &generador)
            XCTAssertEqual(codigo.count, 12)
            XCTAssertTrue(CodigoCopia.esValido(codigo), codigo)
            vistos.insert(codigo)
        }
        XCTAssertEqual(vistos.count, 10_000, "10 000 códigos sin repetición")
        XCTAssertTrue(CodigoCopia.esValido(CodigoCopia.nuevo()))
        XCTAssertNotEqual(CodigoCopia.nuevo(), CodigoCopia.nuevo())
        XCTAssertEqual(CodigoCopia.alfabeto.count, 32)
        for confuso in "01IO" { XCTAssertFalse(CodigoCopia.alfabeto.contains(confuso)) }
        XCTAssertFalse(CodigoCopia.esValido("TL-7K4Q-2M9"))
        XCTAssertFalse(CodigoCopia.esValido("TL-7K4Q-2M90"))
        XCTAssertFalse(CodigoCopia.esValido("XX-7K4Q-2M9X"))
    }

    func testLineaDeLaMarca() {
        let utc = TimeZone(identifier: "UTC")!
        let fecha = Date(timeIntervalSince1970: 1_798_156_800) // 25/12/2026 00:00 UTC
        var ajustes = AjustesMarca(
            destinatario: "  Inmobiliaria \n Prueba ", finalidad: "Alquiler", fecha: fecha, codigoCopia: "TL-7K4Q-2M9X")
        XCTAssertEqual(TextoMarca.linea(ajustes, zona: utc), "COPIA · solo para Inmobiliaria Prueba · Alquiler · 25/12/2026 · TL-7K4Q-2M9X")
        ajustes.idioma = .en
        ajustes.finalidad = "Renting"
        XCTAssertEqual(TextoMarca.linea(ajustes, zona: utc), "COPY · only for Inmobiliaria Prueba · Renting · 25/12/2026 · TL-7K4Q-2M9X")
        ajustes.destinatario = ""
        ajustes.finalidad = " "
        XCTAssertEqual(TextoMarca.linea(ajustes, zona: utc), "COPY · 25/12/2026 · TL-7K4Q-2M9X")
        ajustes.destinatario = String(repeating: "D", count: 90)
        ajustes.finalidad = String(repeating: "F", count: 90)
        let larga = TextoMarca.linea(ajustes, zona: utc)
        XCTAssertTrue(larga.contains(String(repeating: "D", count: 60) + " · "))
        XCTAssertFalse(larga.contains(String(repeating: "D", count: 61)))
        XCTAssertFalse(larga.contains(String(repeating: "F", count: 61)))
        XCTAssertEqual(IntensidadMarca.sutil.opacidad, 0.22)
        XCTAssertEqual(IntensidadMarca.normal.opacidad, 0.34)
        XCTAssertEqual(IntensidadMarca.fuerte.opacidad, 0.50)
    }

    func testResultadoDeComprobacion() {
        var r = ResultadoComprobacion(
            metadatosLimpios: true, cadenasSensiblesEncontradas: [], zonasVerificadas: 3, zonasFallidas: 0,
            cobertura: 1, marcaEsperada: true, lecturaComprobada: true, metadatos: .vacio, avisos: [])
        XCTAssertTrue(r.apta)
        r.cobertura = 0.2
        XCTAssertFalse(r.apta)
        r.marcaEsperada = false
        XCTAssertTrue(r.apta)
        r.cadenasSensiblesEncontradas = [.numeroDocumento]
        XCTAssertFalse(r.apta)
        r.cadenasSensiblesEncontradas = []
        r.zonasFallidas = 1
        XCTAssertFalse(r.apta)
        r.zonasFallidas = 0
        r.metadatosLimpios = false
        XCTAssertFalse(r.apta)
    }
}
