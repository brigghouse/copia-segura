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
        XCTAssertEqual(Muestra.todas.count, VerdadMuestras.hayFoto ? 9 : 8)
        XCTAssertEqual(Set(Muestra.todas.map { $0.id }).count, Muestra.todas.count)
        // Todo campo de texto de cada plantilla tiene valor de muestra.
        for plantilla in Catalogo.plantillas {
            for campo in plantilla.campos where ![.foto, .firma, .mrz, .codigoBarras].contains(campo.categoria) {
                XCTAssertFalse(DatosMuestra.valor(campo.categoria, tipo: plantilla.tipo).lineas.isEmpty, campo.id)
            }
        }
    }

    /// Lo impreso en las imágenes es lo que dicen los datos inventados, campo a campo.
    func testLasImagenesLlevanLosDatosInventados() {
        for plantilla in TipoDocumento.allCases.compactMap({ Catalogo.plantilla($0) }) {
            let campos = VerdadMuestras.campos(.documento(plantilla.tipo))
            XCTAssertFalse(campos.isEmpty, "\(plantilla.tipo)")
            for categoria in Set(plantilla.campos.map(\.categoria)) {
                let textos = Set(campos.filter { $0.categoria == categoria && !$0.texto.isEmpty }.map(\.texto))
                let esperado = categoria == .mrz ? DatosMuestra.mrz(plantilla.tipo) : DatosMuestra.valor(categoria, tipo: plantilla.tipo).lineas
                XCTAssertEqual(textos, Set(esperado), "\(plantilla.tipo) \(categoria)")
            }
        }
    }

    func testReconoceElTipoPorLoQueLee() {
        for tipo in TipoDocumento.allCases where tipo != .otro && tipo != .permisoGBReverso {
            let textos = VerdadMuestras.campos(.documento(tipo)).filter { !$0.texto.isEmpty }
                .map { TextoDetectado(texto: $0.texto, rect: $0.rect) }
            XCTAssertEqual(Zonificador.tipoProbable(deteccion: Deteccion(textos: textos)), tipo)
        }
        XCTAssertNil(Zonificador.tipoProbable(deteccion: .vacia))
        XCTAssertNil(Zonificador.tipoProbable(deteccion: Deteccion(textos: [TextoDetectado(texto: "Factura 1234", rect: .completo)])))
    }

    func testDocumentoDeOtroPaisNoSeQuedaComoDNI() {
        func tipo(_ lineas: String...) -> TipoDocumento? {
            Zonificador.tipoProbable(deteccion: Deteccion(textos: lineas.enumerated().map { i, l in
                TextoDetectado(texto: l, rect: RectNorm(x: 0.03, y: 0.8 + 0.06 * Double(i), ancho: 0.9, alto: 0.05))
            }))
        }
        let relleno = String(repeating: "<", count: 25)
        XCTAssertEqual(tipo("P<UTOEJEMPLO<<LUCIA" + relleno), .otro)
        XCTAssertEqual(tipo("P<D<<EJEMPLO<<LUCIA" + relleno), .otro)
        XCTAssertEqual(tipo("I<UTOX9041027A5" + String(repeating: "<", count: 15)), .otro)
        // Una línea de apellidos suelta no dice de qué país es.
        XCTAssertNil(tipo("PADILLA<<JUAN" + String(repeating: "<", count: 17)))
        XCTAssertNil(tipo("IBARRA<<ANA" + String(repeating: "<", count: 19)))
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
}
