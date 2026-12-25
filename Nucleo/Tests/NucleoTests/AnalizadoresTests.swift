import Foundation
import XCTest
@testable import Nucleo

final class AnalizadoresTests: XCTestCase {
    func texto(_ t: String, _ r: RectNorm = RectNorm(x: 0.1, y: 0.1, ancho: 0.4, alto: 0.05)) -> TextoDetectado {
        TextoDetectado(texto: t, rect: r)
    }

    func testDigitosDeControlICAO() {
        // Vectores del documento 9303 de la OACI.
        XCTAssertEqual(Analizadores.digitoControlICAO("L898902C3"), 6)
        XCTAssertEqual(Analizadores.digitoControlICAO("740812"), 2)
        XCTAssertEqual(Analizadores.digitoControlICAO("120415"), 9)
        XCTAssertEqual(Analizadores.digitoControlICAO("<<<<<<"), 0)
        XCTAssertNil(Analizadores.digitoControlICAO("abc"))
    }

    func testMRZDeEspecimenOACI() {
        // Espécimen TD3 del documento 9303 (datos ficticios publicados por la OACI).
        let td3 = [
            "P<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<",
            "L898902C36UTO7408122F1204159ZE184226B<<<<<10"
        ]
        XCTAssertTrue(Analizadores.mrzTD3Valida(td3))
        var roto = td3
        roto[1] = "L898902C37UTO7408122F1204159ZE184226B<<<<<10"
        XCTAssertFalse(Analizadores.mrzTD3Valida(roto))
        // Espécimen TD1 del documento 9303.
        let td1 = [
            "I<UTOD231458907<<<<<<<<<<<<<<<",
            "7408122F1204159UTO<<<<<<<<<<<6",
            "ERIKSSON<<ANNA<MARIA<<<<<<<<<<"
        ]
        XCTAssertTrue(Analizadores.mrzTD1Valida(td1))
        XCTAssertFalse(Analizadores.mrzTD1Valida(Array(td1.prefix(2))))
        XCTAssertTrue(td3.allSatisfy(Analizadores.esLineaMRZ))
        XCTAssertTrue(td1.allSatisfy(Analizadores.esLineaMRZ))
        XCTAssertTrue(Analizadores.esLineaMRZ("I<UTOD231458907 <<<<<<<<<<<<<<<"))
        XCTAssertFalse(Analizadores.esLineaMRZ("CALLE INVENTADA 1, 00000 NINGUNA"))
        XCTAssertFalse(Analizadores.esLineaMRZ("MARTA EJEMPLO PRUEBA"))
    }

    func testZonaDeLaMRZOcupaTodoElAncho() throws {
        let lineas = [
            texto("I<UTOD231458907<<<<<<<<<<<<<<<", RectNorm(x: 0.06, y: 0.66, ancho: 0.85, alto: 0.07)),
            texto("7408122F1204159UTO<<<<<<<<<<<6", RectNorm(x: 0.06, y: 0.76, ancho: 0.85, alto: 0.07)),
            texto("ERIKSSON<<ANNA<MARIA<<<<<<<<<<", RectNorm(x: 0.06, y: 0.86, ancho: 0.85, alto: 0.07)),
            texto("DOMICILIO")
        ]
        let ancla = try XCTUnwrap(Analizadores.mrz(en: lineas))
        XCTAssertEqual(ancla.rect.x, 0)
        XCTAssertEqual(ancla.rect.ancho, 1)
        XCTAssertEqual(ancla.rect.y, 0.66, accuracy: 1e-9)
        XCTAssertEqual(ancla.rect.maxY, 0.93, accuracy: 1e-9)
        XCTAssertNil(Analizadores.mrz(en: [texto("DOMICILIO")]))
    }

    func testDNIyNIE() {
        XCTAssertTrue(Analizadores.esDNIValido("12345678Z"))
        XCTAssertTrue(Analizadores.esDNIValido("12345678-Z"))
        XCTAssertTrue(Analizadores.esDNIValido("00000000T"))
        XCTAssertFalse(Analizadores.esDNIValido("12345678A"))
        XCTAssertFalse(Analizadores.esDNIValido("1234567Z"))
        XCTAssertTrue(Analizadores.esNIEValido("X1234567L"))
        XCTAssertTrue(Analizadores.esNIEValido("Y1234567X"))
        XCTAssertTrue(Analizadores.esNIEValido("Z1234567R"))
        XCTAssertFalse(Analizadores.esNIEValido("X1234567A"))
        XCTAssertFalse(Analizadores.esNIEValido("A1234567L"))
        XCTAssertEqual(Analizadores.buscar(.dni, en: [texto("DNI 12345678Z")]).map { $0.texto }, ["12345678Z"])
        XCTAssertTrue(Analizadores.buscar(.dni, en: [texto("DNI 12345678A")]).isEmpty)
        XCTAssertEqual(Analizadores.buscar(.nie, en: [texto("nie x1234567l")]).map { $0.texto }, ["X1234567L"])
    }

    func testTablaDeExpresiones() {
        let casos: [(TipoAncla, [String], [String])] = [
            (.soporte, ["AAA000000", "BCD123456"], ["AA000000", "AAAA00000", "AAA00000"]),
            (.can, ["123456"], ["12345", "1234567", "12A456"]),
            (.permisoGB, ["SAMPL912345AS9ZZ", "MORGA753116SM9IJ"], ["SAMPL912345AS9Z", "SAMP912345AS9ZZ"]),
            (.pasaporteES, ["PAA123456"], ["PA1234567"]),
            (.pasaporteGB, ["123456789"], ["12345678", "1234567890"]),
            (.fecha, ["01/02/1990", "01 02 1990", "01.02.1990", "01-02-1990"], ["1/2/1990", "01/02/90", "2020-01-02"]),
            (.matriculaES, ["1234 BCD", "1234BCD", "0000-ZZZ"], ["1234 ABC", "123 BCD", "1234 BCQ", "1234 BC"]),
            (.matriculaGB, ["AB12 CDE", "AB12CDE"], ["A12 CDE", "AB1 CDE", "AB12 CD"])
        ]
        for (tipo, validos, invalidos) in casos {
            for v in validos { XCTAssertTrue(Analizadores.casa(v, tipo), "\(v) debería casar con \(tipo)") }
            for i in invalidos { XCTAssertFalse(Analizadores.casa(i, tipo), "\(i) no debería casar con \(tipo)") }
        }
    }

    func testRectanguloDelAnclaDentroDeLaLinea() throws {
        let linea = texto("NUM 12345678Z FIN", RectNorm(x: 0.2, y: 0.5, ancho: 0.34, alto: 0.04))
        let ancla = try XCTUnwrap(Analizadores.buscar(.dni, en: [linea]).first)
        XCTAssertTrue(linea.rect.contiene(ancla.rect))
        XCTAssertLessThan(ancla.rect.ancho, linea.rect.ancho)
        XCTAssertGreaterThan(ancla.rect.x, linea.rect.x)
        // Cubre al menos la parte proporcional del número (caracteres 4 a 13 de 17).
        XCTAssertLessThanOrEqual(ancla.rect.x, 0.2 + 0.34 * 4 / 17 + 1e-9)
        XCTAssertGreaterThanOrEqual(ancla.rect.maxX, 0.2 + 0.34 * 13 / 17 - 1e-9)
    }

    func testAnclasPorTipoDeDocumento() {
        let textos = [
            texto("12345678Z", RectNorm(x: 0.05, y: 0.88, ancho: 0.2, alto: 0.05)),
            texto("AAA000000", RectNorm(x: 0.4, y: 0.55, ancho: 0.2, alto: 0.05)),
            texto("123456", RectNorm(x: 0.8, y: 0.88, ancho: 0.1, alto: 0.05)),
            texto("654321", RectNorm(x: 0.1, y: 0.1, ancho: 0.1, alto: 0.05)),
            texto("01 01 1990", RectNorm(x: 0.7, y: 0.43, ancho: 0.2, alto: 0.05))
        ]
        let anclas = Analizadores.anclas(para: .dniAnverso, en: textos)
        XCTAssertEqual(Set(anclas.map { $0.tipo }), [.dni, .soporte, .can, .fecha])
        XCTAssertEqual(anclas.filter { $0.tipo == .can }.map { $0.texto }, ["123456"], "el CAN solo vale abajo a la derecha")
        XCTAssertTrue(Analizadores.anclas(para: .pasaporteGB, en: textos).allSatisfy { $0.tipo == .fecha })
        let matriculas = Analizadores.matriculas(en: [texto("1234 BCD"), texto("AB12 CDE"), texto("HOLA")])
        XCTAssertEqual(matriculas.map { $0.tipo }, [.matriculaES, .matriculaGB])
        XCTAssertEqual(Analizadores.matriculas(en: [texto("AB12 CDE")], regiones: [.es]).count, 0)
    }

    func testApareceConDistanciaDeEdicion() {
        XCTAssertTrue(Analizadores.aparece("12345678Z", en: "DNI 12345678Z"))
        XCTAssertTrue(Analizadores.aparece("12345678Z", en: "dni 1234 5678 z"))
        XCTAssertTrue(Analizadores.aparece("12345678Z", en: "DNI 12345679Z"), "un carácter mal leído cuenta como aparición")
        XCTAssertTrue(Analizadores.aparece("12345678Z", en: "1234578Z"))
        XCTAssertFalse(Analizadores.aparece("12345678Z", en: "DNI 12345600Z"))
        XCTAssertFalse(Analizadores.aparece("12345678Z", en: ""))
        XCTAssertFalse(Analizadores.aparece("", en: "ALGO"))
        XCTAssertTrue(Analizadores.aparece("AAA000000", en: "AAA000000", distancia: 0))
        XCTAssertFalse(Analizadores.aparece("AAA000000", en: "AAA000001", distancia: 0))
    }
}
