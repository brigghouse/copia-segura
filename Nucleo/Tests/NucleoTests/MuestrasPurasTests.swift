import Foundation
import XCTest
@testable import Nucleo

final class MuestrasPurasTests: XCTestCase {
    func testMRZDeLasMuestrasConDigitosDeControlValidos() {
        XCTAssertTrue(Analizadores.mrzTD1Valida(DatosMuestra.mrz(.dniReverso)))
        XCTAssertTrue(Analizadores.mrzTD1Valida(DatosMuestra.mrz(.tieReverso)))
        XCTAssertTrue(Analizadores.mrzTD3Valida(DatosMuestra.mrz(.pasaporteES)))
        XCTAssertTrue(Analizadores.mrzTD3Valida(DatosMuestra.mrz(.pasaporteGB)))
        XCTAssertTrue(DatosMuestra.mrz(.dniAnverso).isEmpty)
        for tipo in [TipoDocumento.dniReverso, .tieReverso, .pasaporteES, .pasaporteGB] {
            XCTAssertTrue(DatosMuestra.mrz(tipo).allSatisfy(Analizadores.esLineaMRZ), "\(tipo)")
        }
    }

    func testDatosInventadosValidos() {
        XCTAssertTrue(Analizadores.esDNIValido(DatosMuestra.dni))
        XCTAssertTrue(Analizadores.esNIEValido(DatosMuestra.nie))
        XCTAssertTrue(Analizadores.casa(DatosMuestra.soporte, .soporte))
        XCTAssertTrue(Analizadores.casa(DatosMuestra.can, .can))
        XCTAssertTrue(Analizadores.casa(DatosMuestra.permisoGB, .permisoGB))
        XCTAssertTrue(Analizadores.casa(DatosMuestra.pasaporteES, .pasaporteES))
        XCTAssertTrue(Analizadores.casa(DatosMuestra.pasaporteGB, .pasaporteGB))
        XCTAssertTrue(Analizadores.casa(DatosMuestra.matriculaES, .matriculaES))
        XCTAssertTrue(Analizadores.casa(DatosMuestra.matriculaGB, .matriculaGB))
        XCTAssertEqual(Muestra.todas.count, 9)
        XCTAssertEqual(Set(Muestra.todas.map { $0.id }).count, 9)
        // Todo campo de texto de cada plantilla tiene valor de muestra.
        for plantilla in Catalogo.plantillas {
            for campo in plantilla.campos where ![.foto, .firma, .mrz, .codigoBarras].contains(campo.categoria) {
                XCTAssertFalse(DatosMuestra.valor(campo.categoria, tipo: plantilla.tipo).lineas.isEmpty, campo.id)
            }
        }
    }

    func testMetadatosSensibles() {
        let limpio: [String: Any] = [
            "ColorModel": "RGB", "PixelWidth": 2000, "Orientation": 1, "ProfileName": "sRGB IEC61966-2.1",
            "{Exif}": ["ColorSpace": 1, "PixelXDimension": 2000, "PixelYDimension": 1261],
            "{JFIF}": ["DensityUnit": 0, "XDensity": 72],
            "{TIFF}": ["Orientation": 1, "XResolution": 72, "ResolutionUnit": 2]
        ]
        XCTAssertTrue(Metadatos.analizar(limpio).limpio)
        var sucio = limpio
        sucio["{GPS}"] = ["Latitude": 0.5, "LatitudeRef": "N"]
        sucio["{Exif}"] = ["ColorSpace": 1, "DateTimeOriginal": "2026:12:24 10:00:00", "LensModel": "x"]
        sucio["{TIFF}"] = ["Orientation": 1, "Make": "Trasluz", "Model": "Camara"]
        let informe = Metadatos.analizar(sucio)
        XCTAssertFalse(informe.limpio)
        XCTAssertTrue(informe.teniaUbicacion)
        XCTAssertTrue(informe.teniaFecha)
        XCTAssertTrue(informe.teniaDispositivo)
        XCTAssertEqual(informe.claves, [
            "{Exif}.DateTimeOriginal", "{Exif}.LensModel", "{GPS}.Latitude", "{GPS}.LatitudeRef", "{TIFF}.Make", "{TIFF}.Model"
        ])
        let apple = Metadatos.analizar(["{MakerApple}": ["1": 14]])
        XCTAssertTrue(apple.teniaDispositivo)
        XCTAssertFalse(apple.teniaUbicacion)
        XCTAssertFalse(Metadatos.analizar(["{IPTC}": ["Byline": "Alguien"]]).limpio)
        XCTAssertTrue(Metadatos.analizar([:]).limpio)
    }

    func testFechaDeAviso() {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(identifier: "UTC")!
        let desde = Date(timeIntervalSince1970: 1_798_156_800 + 3600 * 17) // 25/12/2026 17:00 UTC
        let aviso = Avisos.fecha(desde: desde, meses: 3, calendario: calendario)
        let c = calendario.dateComponents([.year, .month, .day, .hour, .minute], from: aviso)
        XCTAssertEqual([c.year, c.month, c.day, c.hour, c.minute], [2027, 3, 25, 10, 0])
        let id = UUID()
        XCTAssertEqual(Avisos.identificador(id), "trasluz.borrado." + id.uuidString)
    }
}
