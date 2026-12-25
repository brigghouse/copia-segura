import Foundation
import XCTest
@testable import Nucleo

final class ZonasTests: XCTestCase {
    func testDatosEmpaquetadosValidos() throws {
        XCTAssertNil(Catalogo.errorDeCarga)
        XCTAssertEqual(Catalogo.plantillas.count, 8)
        XCTAssertNil(Catalogo.plantilla(.otro))
        for plantilla in Catalogo.plantillas {
            XCTAssertNoThrow(try Catalogo.validar(plantilla))
            XCTAssertFalse(plantilla.fuente.isEmpty)
        }
        XCTAssertEqual(Catalogo.plantilla(.dniAnverso)?.proporcion, 1.586)
        XCTAssertEqual(Catalogo.plantilla(.pasaporteGB)?.proporcion, 1.42)
        XCTAssertEqual(
            Catalogo.finalidades.map { $0.id },
            ["alquiler", "hospedaje", "suministros", "trabajo", "banco", "rightToRent", "particulares", "otro"])
        XCTAssertEqual(
            Catalogo.finalidades(region: .gb).map { $0.id },
            ["alquiler", "suministros", "banco", "rightToRent", "particulares", "otro"])
        XCTAssertFalse(Catalogo.finalidades(region: .es).contains { $0.id == "rightToRent" })
        XCTAssertEqual(Catalogo.tipos(region: .gb), [.pasaporteGB, .permisoGBAnverso, .permisoGBReverso, .otro])
        XCTAssertEqual(Region(codigoRegion: "gb"), .gb)
        XCTAssertEqual(Region(codigoRegion: "FR"), .es)
        XCTAssertEqual(Region(codigoRegion: nil), .es)
    }

    func testCamposDeCadaPlantillaSegunElPlan() {
        let esperado: [TipoDocumento: Set<CategoriaCampo>] = [
            .dniAnverso: [.foto, .firma, .nombre, .sexo, .nacionalidad, .fechaNacimiento, .fechaExpedicion, .numeroSoporte, .fechaValidez, .numeroDocumento, .can],
            .dniReverso: [.domicilio, .lugarNacimiento, .padres, .mrz],
            .tieAnverso: [.foto, .firma, .nombre, .numeroDocumento, .numeroSoporte, .fechaValidez, .can],
            .tieReverso: [.domicilio, .lugarNacimiento, .padres, .mrz],
            .pasaporteES: [.foto, .firma, .nombre, .numeroDocumento, .nacionalidad, .fechaNacimiento, .lugarNacimiento, .fechaExpedicion, .fechaValidez, .mrz],
            .pasaporteGB: [.foto, .sexo, .nombre, .numeroDocumento, .nacionalidad, .fechaNacimiento, .lugarNacimiento, .fechaExpedicion, .fechaValidez, .mrz],
            .permisoGBAnverso: [.foto, .nombre, .fechaNacimiento, .fechaExpedicion, .fechaValidez, .numeroDocumento, .firma, .domicilio, .categoriasPermiso],
            .permisoGBReverso: [.categoriasPermiso, .numeroSoporte]
        ]
        for (tipo, categorias) in esperado {
            XCTAssertEqual(Set(Catalogo.plantilla(tipo)?.campos.map { $0.categoria } ?? []), categorias, "\(tipo)")
        }
    }

    func testJSONMalFormadoDaErrorClaro() {
        func error(_ json: String, plantillas: Bool = true) -> String {
            do {
                if plantillas { _ = try Catalogo.cargarPlantillas(Data(json.utf8)) } else { _ = try Catalogo.cargarFinalidades(Data(json.utf8)) }
            } catch ErrorNucleo.datosNoValidos(let texto) {
                return texto
            } catch {
                return "otro error"
            }
            return ""
        }
        XCTAssertTrue(error("{no es json").contains("no se puede leer"))
        let campo = #"{"id":"a","categoria":"foto","rect":{"x":0.9,"y":0,"ancho":0.3,"alto":0.1}}"#
        XCTAssertTrue(error(#"[{"tipo":"dniAnverso","version":1,"proporcion":1.586,"fuente":"x","campos":[\#(campo)]}]"#).contains("se sale de 0...1"))
        let bueno = #"{"id":"a","categoria":"foto","rect":{"x":0.1,"y":0,"ancho":0.3,"alto":0.1}}"#
        XCTAssertTrue(error(#"[{"tipo":"dniAnverso","version":1,"proporcion":1.586,"fuente":"x","campos":[\#(bueno),\#(bueno)]}]"#).contains("repetido"))
        XCTAssertEqual(error(#"[{"tipo":"dniAnverso","version":1,"proporcion":1.586,"fuente":"x","campos":[\#(bueno)]}]"#), "")
        XCTAssertTrue(error(#"[{"tipo":"dniAnverso","version":1,"proporcion":1.586,"fuente":"x","campos":[{"id":"a","categoria":"inventada","rect":{"x":0,"y":0,"ancho":1,"alto":1}}]}]"#).contains("categoria"))
        XCTAssertTrue(error(#"[{"id":"x","claveNombre":"X","nombreEN":"X","categoriasTapadas":["firma"],"copiaCompleta":true,"regiones":["ES"]}]"#, plantillas: false).contains("copia completa"))
        XCTAssertTrue(error(#"[{"id":"x","claveNombre":"X","nombreEN":"X","categoriasTapadas":[],"copiaCompleta":false,"regiones":["FR"]}]"#, plantillas: false).contains("regiones"))
        XCTAssertTrue(error(#"[{"id":"x","claveNombre":"X","nombreEN":"X","categoriasTapadas":["inventada"],"copiaCompleta":false,"regiones":["ES"]}]"#, plantillas: false).contains("no se puede leer"))
    }

    /// PLAN T5: cada finalidad produce el conjunto de zonas activas esperado.
    func testFinalidadesActivanLasCategoriasEsperadas() throws {
        func activas(_ tipo: TipoDocumento, _ id: String) throws -> Set<CategoriaCampo> {
            let finalidad = try XCTUnwrap(Catalogo.finalidad(id: id))
            let zonas = Zonificador.zonasDocumento(tipo: tipo, finalidad: finalidad, deteccion: .vacia)
            XCTAssertEqual(zonas.count, Catalogo.plantilla(tipo)?.campos.count)
            XCTAssertTrue(zonas.allSatisfy { $0.rect.dentroDeLaImagen && $0.origen == .plantilla && $0.estilo == .opaco })
            return Set(Zonificador.categoriasTapadas(zonas))
        }
        XCTAssertEqual(try activas(.dniAnverso, "alquiler"), [.firma, .can, .numeroSoporte])
        XCTAssertEqual(try activas(.dniReverso, "alquiler"), [.mrz, .padres, .lugarNacimiento])
        XCTAssertEqual(try activas(.dniAnverso, "hospedaje"), [.foto, .firma, .can, .numeroSoporte])
        XCTAssertEqual(try activas(.dniReverso, "hospedaje"), [.mrz, .padres, .domicilio, .lugarNacimiento])
        XCTAssertEqual(try activas(.dniReverso, "trabajo"), [.mrz, .padres])
        XCTAssertEqual(try activas(.dniAnverso, "banco"), [])
        XCTAssertEqual(try activas(.pasaporteGB, "rightToRent"), [])
        XCTAssertEqual(try activas(.dniAnverso, "otro"), [.firma, .can, .numeroSoporte])
        let particulares = try activas(.dniAnverso, "particulares")
        XCTAssertFalse(particulares.contains(.nombre))
        XCTAssertEqual(particulares.count, 10)
        XCTAssertEqual(try activas(.permisoGBReverso, "alquiler"), [.numeroSoporte])
        // Sin finalidad no se tapa nada de entrada.
        XCTAssertTrue(Zonificador.zonasDocumento(tipo: .dniAnverso, finalidad: nil, deteccion: .vacia).allSatisfy { !$0.activa })
    }

    func testFusionDePlantillaYAnclas() throws {
        let plantilla = try XCTUnwrap(Catalogo.modelos(.dniAnverso).first { $0.variante == "DNI 3.0" })
        let campo = try XCTUnwrap(plantilla.campos.first { $0.categoria == .numeroDocumento })
        let finalidad = try XCTUnwrap(Catalogo.finalidad(id: "particulares"))
        func zonaNumero(_ textos: [TextoDetectado]) -> [Zona] {
            Zonificador.zonasDocumento(tipo: .dniAnverso, plantilla: plantilla, finalidad: finalidad, deteccion: Deteccion(textos: textos))
                .filter { $0.categoria == .numeroDocumento }
        }
        // Sin ancla: queda la de plantilla con su margen.
        let sola = zonaNumero([])
        XCTAssertEqual(sola.count, 1)
        XCTAssertEqual(sola[0].rect, campo.rect.ampliado(margen: campo.margen).recortado)
        // Ancla dentro del alcance (algo desplazada): la zona crece para cubrir las dos.
        let desplazado = RectNorm(x: campo.rect.x + 0.05, y: campo.rect.y - 0.03, ancho: 0.3, alto: 0.06)
        let dentro = zonaNumero([TextoDetectado(texto: "12345678Z", rect: desplazado)])
        XCTAssertEqual(dentro.count, 1)
        XCTAssertTrue(dentro[0].rect.contiene(campo.rect))
        XCTAssertTrue(dentro[0].rect.contiene(desplazado.recortado))
        XCTAssertTrue(dentro[0].activa)
        // Ancla lejos de la plantilla: zona propia de origen OCR, además de la de plantilla.
        let lejos = RectNorm(x: 0.6, y: 0.05, ancho: 0.3, alto: 0.06)
        let fuera = zonaNumero([TextoDetectado(texto: "12345678Z", rect: lejos)])
        XCTAssertEqual(fuera.count, 2)
        XCTAssertEqual(fuera.filter { $0.origen == .ocr }.count, 1)
        XCTAssertTrue(fuera.first { $0.origen == .ocr }!.rect.contiene(lejos))
        XCTAssertEqual(fuera.first { $0.origen == .plantilla }!.rect, sola[0].rect)
        XCTAssertFalse(sola[0].localizada)
        XCTAssertTrue(dentro[0].localizada)
        XCTAssertEqual(fuera.map { $0.localizada }, [false, true], "la de plantilla sigue siendo una propuesta")
    }

    func testMRZDetectadaCorrigeLaPlantillaYTipoOtro() throws {
        let lineas = [
            TextoDetectado(texto: "IDESPAAA000000412345678Z<<<<<<", rect: RectNorm(x: 0.05, y: 0.56, ancho: 0.9, alto: 0.08)),
            TextoDetectado(texto: "9001011F3001019ESP<<<<<<<<<<<6", rect: RectNorm(x: 0.05, y: 0.66, ancho: 0.9, alto: 0.08)),
            TextoDetectado(texto: "EJEMPLO<PRUEBA<<MARTA<<<<<<<<<", rect: RectNorm(x: 0.05, y: 0.76, ancho: 0.9, alto: 0.08))
        ]
        let alquiler = try XCTUnwrap(Catalogo.finalidad(id: "alquiler"))
        let zonas = Zonificador.zonasDocumento(tipo: .dniReverso, finalidad: alquiler, deteccion: Deteccion(textos: lineas))
        let mrz = zonas.filter { $0.categoria == .mrz }
        XCTAssertEqual(mrz.count, 1)
        XCTAssertTrue(mrz[0].activa)
        XCTAssertEqual(mrz[0].rect.x, 0)
        XCTAssertEqual(mrz[0].rect.ancho, 1)
        XCTAssertLessThanOrEqual(mrz[0].rect.y, 0.56)
        // Las líneas de la MRZ no generan anclas de número de documento sueltas.
        XCTAssertFalse(zonas.contains { $0.origen == .ocr })
        // Con tipo «otro» solo hay anclas.
        let otro = Zonificador.zonasDocumento(tipo: .otro, finalidad: alquiler, deteccion: Deteccion(
            textos: lineas + [TextoDetectado(texto: "DNI 12345678Z", rect: RectNorm(x: 0.1, y: 0.1, ancho: 0.3, alto: 0.05))],
            codigos: [RectNorm(x: 0.7, y: 0.1, ancho: 0.2, alto: 0.2)]))
        XCTAssertEqual(Set(otro.map { $0.origen }), [.ocr, .codigo])
        XCTAssertEqual(Set(otro.map { $0.categoria }), [.mrz, .numeroDocumento, .codigoBarras])
        XCTAssertTrue(otro.first { $0.categoria == .mrz }!.activa)
        XCTAssertFalse(otro.first { $0.categoria == .numeroDocumento }!.activa)
        XCTAssertTrue(otro.first { $0.categoria == .codigoBarras }!.activa)
    }

    func testLasCarasCorrigenLaFotoOCreanZona() throws {
        let hospedaje = try XCTUnwrap(Catalogo.finalidad(id: "hospedaje"))
        let hueco = try XCTUnwrap(Catalogo.plantilla(.dniAnverso)?.campos.first { $0.categoria == .foto }).rect
        let enFoto = RectNorm(x: hueco.x + 0.02, y: hueco.y - 0.05, ancho: 0.2, alto: 0.4)
        let aparte = RectNorm(x: 0.85, y: 0.1, ancho: 0.08, alto: 0.12)
        let fotos = Zonificador.zonasDocumento(tipo: .dniAnverso, finalidad: hospedaje, deteccion: Deteccion(caras: [enFoto, aparte]))
            .filter { $0.categoria == .foto }
        XCTAssertEqual(fotos.map { $0.origen }, [.plantilla, .cara])
        XCTAssertTrue(fotos[0].rect.contiene(enFoto))
        XCTAssertTrue(fotos.allSatisfy { $0.activa })
        let sinPlantilla = Zonificador.zonasDocumento(tipo: .otro, finalidad: hospedaje, deteccion: Deteccion(caras: [enFoto]))
        XCTAssertEqual(sinPlantilla.map { $0.origen }, [.cara])
    }

    func testCambioDeFinalidadConservaManualesEIds() throws {
        let alquiler = try XCTUnwrap(Catalogo.finalidad(id: "alquiler"))
        let banco = try XCTUnwrap(Catalogo.finalidad(id: "banco"))
        var zonas = Zonificador.zonasDocumento(tipo: .dniAnverso, finalidad: alquiler, deteccion: .vacia)
        let manual = Zona.manual(RectNorm(x: 0.5, y: 0.5, ancho: 0.2, alto: 0.1))
        zonas.append(manual)
        let conBanco = Zonificador.aplicar(finalidad: banco, a: zonas)
        XCTAssertEqual(conBanco.map { $0.id }, zonas.map { $0.id })
        XCTAssertEqual(conBanco.filter { $0.activa }, [manual])
        let deVuelta = Zonificador.aplicar(finalidad: alquiler, a: conBanco)
        XCTAssertEqual(deVuelta, zonas)
    }

    func testZonasDeFotoYReferencias() {
        let deteccion = Deteccion(
            textos: [
                TextoDetectado(texto: "1234 BCD", rect: RectNorm(x: 0.1, y: 0.7, ancho: 0.2, alto: 0.06)),
                TextoDetectado(texto: "AB12 CDE", rect: RectNorm(x: 0.6, y: 0.7, ancho: 0.2, alto: 0.06)),
                TextoDetectado(texto: "PANADERIA LA ESQUINA", rect: RectNorm(x: 0.2, y: 0.1, ancho: 0.5, alto: 0.08))
            ],
            caras: [RectNorm(x: 0.4, y: 0.3, ancho: 0.1, alto: 0.15)],
            codigos: [RectNorm(x: 0.8, y: 0.1, ancho: 0.1, alto: 0.1)])
        let zonas = Zonificador.zonasFoto(deteccion: deteccion)
        XCTAssertEqual(zonas.filter { $0.origen == .cara && $0.activa }.count, 1)
        XCTAssertEqual(zonas.filter { $0.origen == .matricula && $0.activa }.count, 2)
        XCTAssertEqual(zonas.filter { $0.origen == .ocr }.count, 1, "las matrículas no se repiten como texto")
        XCTAssertTrue(zonas.filter { $0.origen == .ocr || $0.origen == .codigo }.allSatisfy { !$0.activa })
        XCTAssertEqual(Zonificador.zonasFoto(deteccion: deteccion, matriculas: [.es]).filter { $0.origen == .matricula }.count, 1)
        let referencias = Zonificador.referencias(zonas: zonas, deteccion: deteccion)
        XCTAssertEqual(Set(referencias.map { $0.texto }), ["1234 BCD", "AB12 CDE"])
    }
}
