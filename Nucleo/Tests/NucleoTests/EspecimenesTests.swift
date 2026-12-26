import Foundation
import XCTest
@testable import Nucleo

/// Contraste con especímenes publicados. Las cajas se midieron a mano (±0,01) sobre las imágenes
/// de la Agencia Tributaria (DNI 3.0 y 4.0), HM Passport Office, la DVLA y la Comisión Europea; no
/// salen de `Plantillas.json`. Las imágenes no están en el repo. Los textos son los del espécimen
/// (datos ficticios de los propios organismos).
final class EspecimenesTests: XCTestCase {
    struct Dato {
        let categoria: CategoriaCampo
        let texto: String
        let rect: RectNorm
        init(_ c: CategoriaCampo, _ t: String, _ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) {
            categoria = c; texto = t; rect = RectNorm(x: x0, y: y0, ancho: x1 - x0, alto: y1 - y0)
        }
    }

    static let dni4: [Dato] = [
        Dato(.numeroDocumento, "DNI 99999999R", 0.397, 0.174, 0.745, 0.243),
        Dato(.numeroDocumento, "99999999R", 0.0185, 0.196, 0.173, 0.233),
        Dato(.foto, "", 0.0185, 0.265, 0.375, 0.95),
        Dato(.nombre, "ESPAÑOLA", 0.394, 0.30, 0.54, 0.34), Dato(.nombre, "CARMEN", 0.394, 0.435, 0.50, 0.476),
        Dato(.sexo, "F", 0.394, 0.525, 0.41, 0.568), Dato(.nacionalidad, "ESP", 0.518, 0.525, 0.57, 0.568),
        Dato(.fechaNacimiento, "01 01 1980", 0.79, 0.525, 0.961, 0.568),
        Dato(.fechaExpedicion, "02 06 2021", 0.394, 0.62, 0.564, 0.6625),
        Dato(.fechaValidez, "02 06 2031", 0.586, 0.62, 0.762, 0.6625),
        Dato(.numeroSoporte, "CAA000000", 0.394, 0.71, 0.553, 0.754),
        Dato(.numeroSoporte, "CAA000000", 0.77, 0.15, 0.873, 0.205),
        Dato(.firma, "", 0.437, 0.789, 0.734, 0.90), Dato(.can, "987654", 0.785, 0.838, 0.95, 0.896)
    ]
    static let dni3: [Dato] = [
        Dato(.numeroDocumento, "DNI 99999999R", 0.055, 0.892, 0.36, 0.953),
        Dato(.foto, "", 0.03, 0.19, 0.375, 0.868),
        Dato(.nombre, "ESPAÑOLA", 0.397, 0.31, 0.54, 0.35), Dato(.nombre, "CARMEN", 0.397, 0.445, 0.50, 0.484),
        Dato(.sexo, "F", 0.397, 0.535, 0.415, 0.573), Dato(.nacionalidad, "ESP", 0.54, 0.535, 0.59, 0.573),
        Dato(.fechaNacimiento, "01 01 1980", 0.397, 0.625, 0.572, 0.666),
        Dato(.numeroSoporte, "BAA000589", 0.40, 0.715, 0.555, 0.76),
        Dato(.numeroSoporte, "BAA000589", 0.754, 0.175, 0.855, 0.23),
        Dato(.fechaValidez, "01 01 2025", 0.58, 0.715, 0.755, 0.76),
        Dato(.firma, "", 0.445, 0.79, 0.728, 0.935), Dato(.can, "987654", 0.795, 0.84, 0.967, 0.905)
    ]
    static let pasaporteGB: [Dato] = [
        Dato(.numeroDocumento, "999237144", 0.655, 0.145, 0.79, 0.18),
        Dato(.foto, "", 0.025, 0.195, 0.30, 0.705),
        Dato(.nombre, "TEST", 0.31, 0.215, 0.38, 0.25), Dato(.nombre, "ANGELA ZOE", 0.31, 0.29, 0.47, 0.32),
        Dato(.nacionalidad, "BRITISH CITIZEN", 0.31, 0.36, 0.55, 0.395),
        Dato(.fechaNacimiento, "18 SEP /SEPT 99", 0.31, 0.435, 0.55, 0.47),
        Dato(.sexo, "F", 0.31, 0.50, 0.33, 0.535), Dato(.lugarNacimiento, "LONDON", 0.41, 0.50, 0.505, 0.535),
        Dato(.fechaExpedicion, "13 MAR /MARS 25", 0.31, 0.575, 0.478, 0.61),
        Dato(.fechaValidez, "13 MAR /MARS 27", 0.31, 0.65, 0.55, 0.69),
        Dato(.mrz, "PPGBRTEST<<ANGELA<ZOE<<<<<<<<<<<<<<<<<<<<<<<", 0.04, 0.80, 0.955, 0.85),
        Dato(.mrz, "9992371442GBR9909184F2703132<<<<<<<<<<<<<<00", 0.04, 0.87, 0.955, 0.93)
    ]
    static let permiso21: [Dato] = [
        Dato(.foto, "", 0.05, 0.25, 0.26, 0.665), Dato(.foto, "", 0.055, 0.72, 0.262, 0.915),
        Dato(.nombre, "MORGAN", 0.345, 0.175, 0.48, 0.215), Dato(.nombre, "MEREDYTH", 0.345, 0.29, 0.51, 0.33),
        Dato(.fechaNacimiento, "11.03.1976 UNITED KINGDOM", 0.345, 0.345, 0.755, 0.388),
        Dato(.fechaExpedicion, "06.12.2021", 0.345, 0.40, 0.49, 0.443),
        Dato(.fechaValidez, "05.12.2031", 0.345, 0.455, 0.49, 0.498),
        Dato(.numeroDocumento, "MORGA753116SM9IJ 35", 0.345, 0.51, 0.675, 0.555),
        Dato(.firma, "", 0.41, 0.61, 0.715, 0.705), Dato(.domicilio, "122 BURNS CRESCENT,", 0.345, 0.735, 0.63, 0.775),
        Dato(.domicilio, "EH1 9GP", 0.345, 0.825, 0.45, 0.87), Dato(.categoriasPermiso, "AM/A/B1/B/C1", 0.345, 0.893, 0.83, 0.94)
    ]
    static let permiso13: [Dato] = [
        Dato(.foto, "", 0.058, 0.253, 0.295, 0.712), Dato(.nombre, "MORGAN", 0.365, 0.19, 0.495, 0.235),
        Dato(.nombre, "MEREDYTH", 0.365, 0.30, 0.525, 0.345),
        Dato(.fechaNacimiento, "05.07.1964 WALES", 0.365, 0.355, 0.615, 0.40),
        Dato(.fechaExpedicion, "19.01.2013", 0.365, 0.412, 0.507, 0.46),
        Dato(.fechaValidez, "18.01.2023", 0.575, 0.412, 0.718, 0.46),
        Dato(.numeroDocumento, "MORGA657054SM9IJ 35", 0.365, 0.468, 0.70, 0.512),
        Dato(.firma, "", 0.365, 0.525, 0.72, 0.635), Dato(.domicilio, "122 BURNS CRESENT", 0.365, 0.647, 0.62, 0.69),
        Dato(.domicilio, "SA1 6JL", 0.365, 0.74, 0.46, 0.78), Dato(.categoriasPermiso, "AM/A/B1/B/f/k/l/n/p/q", 0.365, 0.796, 0.585, 0.838)
    ]
    static let casos: [(nombre: String, tipo: TipoDocumento, variante: String, datos: [Dato])] = [
        ("DNI 4.0", .dniAnverso, "DNI 4.0", dni4), ("DNI 3.0", .dniAnverso, "DNI 3.0", dni3),
        ("Pasaporte GB", .pasaporteGB, "Series C y D", pasaporteGB),
        ("Permiso 2021", .permisoGBAnverso, "Desde 2021", permiso21),
        ("Permiso 2013", .permisoGBAnverso, "2013 a 2020", permiso13)
    ]

    func textos(_ datos: [Dato], dx: Double = 0, dy: Double = 0) -> [TextoDetectado] {
        datos.filter { !$0.texto.isEmpty }.map {
            TextoDetectado(texto: $0.texto, rect: RectNorm(x: $0.rect.x + dx, y: $0.rect.y + dy, ancho: $0.rect.ancho, alto: $0.rect.alto))
        }
    }

    func modelo(_ tipo: TipoDocumento, _ variante: String) throws -> Plantilla {
        try XCTUnwrap(Catalogo.modelos(tipo).first { $0.variante == variante }, variante)
    }

    /// Con un recorte perfecto y sin leer nada, la plantilla medida cubre cada dato del espécimen.
    func testLaPlantillaCubreElEspecimenBienRecortado() throws {
        let todo = try XCTUnwrap(Catalogo.finalidad(id: "particulares"))
        for caso in Self.casos {
            let zonas = Zonificador.zonasDocumento(
                tipo: caso.tipo, plantilla: try modelo(caso.tipo, caso.variante), finalidad: todo, deteccion: .vacia)
            for dato in caso.datos {
                XCTAssertTrue(
                    zonas.contains { $0.categoria == dato.categoria && $0.rect.contiene(dato.rect) },
                    "\(caso.nombre): \(dato.categoria) «\(dato.texto)» \(dato.rect) queda fuera")
            }
            XCTAssertTrue(zonas.allSatisfy { !$0.localizada }, "sin leer nada, todo es una propuesta")
        }
    }

    func testEligeElModeloPorLoLeido() {
        for caso in Self.casos {
            let elegido = Zonificador.modeloQueCasa(
                Catalogo.modelos(caso.tipo), tipo: caso.tipo, deteccion: Deteccion(textos: textos(caso.datos)))
            XCTAssertEqual(elegido?.variante, caso.variante, caso.nombre)
        }
    }

    /// Recorte malo (todo desplazado): lo que el OCR reconoce queda cubierto igualmente, y la
    /// firma, que no se puede leer, no se da por localizada.
    func testUnMalEncajeNoDejaALaVistaLoQueSeReconoce() throws {
        let todo = try XCTUnwrap(Catalogo.finalidad(id: "particulares"))
        for caso in Self.casos {
            for (dx, dy) in [(0.0, 0.0), (0.03, 0.04), (-0.015, -0.12), (0.0, 0.06)] {
                let leidos = textos(caso.datos, dx: dx, dy: dy)
                let zonas = Zonificador.zonasDocumento(tipo: caso.tipo, finalidad: todo, deteccion: Deteccion(textos: leidos))
                let activas = zonas.filter { $0.activa }
                for ancla in Analizadores.anclas(para: caso.tipo, en: leidos) {
                    XCTAssertTrue(activas.contains { $0.rect.contiene(ancla.rect.recortado) },
                                  "\(caso.nombre) \(dx),\(dy): «\(ancla.texto)» a la vista")
                }
                XCTAssertTrue(zonas.filter { $0.categoria == .firma }.allSatisfy { !$0.localizada }, caso.nombre)
                XCTAssertEqual(Zonificador.fugas(tipo: caso.tipo, zonas: zonas, textos: leidos.filter { leido in
                    !activas.contains { $0.rect.contiene(leido.rect.centro) }
                }), [], "\(caso.nombre) \(dx),\(dy)")
            }
        }
    }

    /// Si la primera lectura no vio el número y la zona cae en otro sitio, la relectura avisa.
    func testLaRelecturaAvisaDeUnDatoFueraDeSuZona() throws {
        let todo = try XCTUnwrap(Catalogo.finalidad(id: "particulares"))
        // Se usa el modelo 3.0, pero el documento es un DNI 4.0.
        let zonas = Zonificador.zonasDocumento(
            tipo: .dniAnverso, plantilla: try modelo(.dniAnverso, "DNI 3.0"), finalidad: todo, deteccion: .vacia)
        let visibles = textos(Self.dni4).filter { leido in !zonas.contains { $0.activa && $0.rect.contiene(leido.rect) } }
        XCTAssertTrue(visibles.contains { $0.texto.contains("99999999R") }, "el caso tiene sentido")
        XCTAssertTrue(Zonificador.fugas(tipo: .dniAnverso, zonas: zonas, textos: visibles).contains(.numeroDocumento))
        // Si la persona destapa el número a propósito, no es una fuga.
        let destapado = zonas.map { zona in
            var z = zona
            if z.categoria == .numeroDocumento { z.activa = false }
            return z
        }
        XCTAssertFalse(Zonificador.fugas(tipo: .dniAnverso, zonas: destapado, textos: visibles).contains(.numeroDocumento))
        // Una fecha a la vista solo cuenta si se querían tapar todas.
        let fecha = [TextoDetectado(texto: "01 01 1980", rect: RectNorm(x: 0.1, y: 0.02, ancho: 0.2, alto: 0.04))]
        XCTAssertEqual(Zonificador.fugas(tipo: .dniAnverso, zonas: zonas, textos: fecha), [.fechaNacimiento])
        let alquiler = Zonificador.aplicar(finalidad: try XCTUnwrap(Catalogo.finalidad(id: "alquiler")), a: zonas)
        XCTAssertEqual(Zonificador.fugas(tipo: .dniAnverso, zonas: alquiler, textos: fecha), [])
    }

    /// OACI 9303 (partes 3, 4 y 5): la MRZ ocupa los 23,2 mm inferiores a todo el ancho, con ±1 mm.
    func testLaMRZOcupaLaZonaDeLaOACI() throws {
        for (tipo, alto) in [(TipoDocumento.dniReverso, 53.98), (.tieReverso, 53.98), (.pasaporteES, 88.0), (.pasaporteGB, 88.0)] {
            let campo = try XCTUnwrap(Catalogo.plantilla(tipo)?.campos.first { $0.categoria == .mrz })
            let zona = campo.rect.ampliado(margen: campo.margen).recortado
            XCTAssertEqual(zona.x, 0, "\(tipo)")
            XCTAssertEqual(zona.ancho, 1, accuracy: 1e-9)
            XCTAssertLessThanOrEqual(zona.y, 1 - 23.2 / alto, "\(tipo)")
            XCTAssertEqual(zona.y + zona.alto, 1, accuracy: 1e-9)
        }
    }

    func testFormatosVistosEnLosEspecimenes() {
        func tipos(_ t: String, _ d: TipoDocumento) -> [TipoAncla] {
            Analizadores.anclas(para: d, en: [TextoDetectado(texto: t, rect: RectNorm(x: 0.1, y: 0.1, ancho: 0.3, alto: 0.05))]).map { $0.tipo }
        }
        XCTAssertEqual(tipos("DNI99999999R", .dniAnverso), [.dni], "rótulo pegado")
        XCTAssertEqual(tipos("AAA-000000", .dniAnverso), [.soporte], "IDESP con guion")
        XCTAssertEqual(tipos("E00000000", .tieAnverso), [.soporte], "IXESP")
        XCTAssertEqual(tipos("18 SEP /SEPT 99", .pasaporteGB), [.fecha])
        XCTAssertNil(Analizadores.valorFecha("18SEP/SEPT99"), "sin siglo no se ordena")
        XCTAssertEqual(Analizadores.valorFecha("02062031"), 20_310_602)
    }

    func testElPDFNoLlevaVersionNiFecha() {
        let pdf = Data("1 0 obj\n<< /Producer (iOS Version 26 \\(Build X\\) Quartz) /CreationDate (D:20261225101010Z00'00') >>\nendobj".utf8)
        let limpio = Metadatos.sinFirmaDelPDF(pdf)
        let texto = String(decoding: limpio, as: UTF8.self)
        XCTAssertEqual(limpio.count, pdf.count)
        XCTAssertFalse(texto.contains("iOS") || texto.contains("Quartz") || texto.contains("2026"))
        XCTAssertTrue(texto.contains("/Producer (") && texto.hasSuffix(") >>\nendobj"))
    }

    /// La foto entera no es el borde de la tarjeta, salvo que ya venga recortada.
    func testBordesYFormaDelDocumento() {
        XCTAssertEqual(Cuadrilatero.completo.superficie, 1, accuracy: 1e-9)
        XCTAssertFalse(Cuadrilatero.completo.esBordeCreible(proporcionDeLaImagen: 4.0 / 3))
        XCTAssertTrue(Cuadrilatero.completo.esBordeCreible(proporcionDeLaImagen: 1.6))
        XCTAssertTrue(Cuadrilatero.marco(margen: 0.1).esBordeCreible(proporcionDeLaImagen: 4.0 / 3))
        XCTAssertTrue(Zonificador.formaEsperada(proporcion: 1.60, tipo: .dniAnverso))
        XCTAssertFalse(Zonificador.formaEsperada(proporcion: 4.0 / 3, tipo: .dniAnverso))
        XCTAssertFalse(Zonificador.formaEsperada(proporcion: 1 / 1.586, tipo: .dniAnverso), "de pie")
        XCTAssertTrue(Zonificador.formaEsperada(proporcion: 3, tipo: .otro))
    }
}
