#if canImport(CoreGraphics) && canImport(ImageIO) && canImport(CoreText)
import CoreGraphics
import Foundation
import XCTest
@testable import Nucleo

/// PLAN T8: la comprobación da correcto en una exportación normal de cada muestra y da
/// fallo en tres casos provocados.
final class ComprobadorTests: XCTestCase {
    let documentos = TipoDocumento.allCases.filter { $0 != .otro }

    func marca(_ intensidad: IntensidadMarca = .normal) -> AjustesMarca {
        AjustesMarca(
            destinatario: "Inmobiliaria Prueba", finalidad: "Alquiler", fecha: Date(timeIntervalSince1970: 1_798_156_800),
            codigoCopia: "TL-7K4Q-2M9X", intensidad: intensidad)
    }

    /// Cara de una muestra con todo tapado salvo el nombre, y el detector que «lee» su verdad.
    func preparar(_ tipo: TipoDocumento, intensidad: IntensidadMarca = .normal) throws -> (Cara, DetectorSimulado) {
        let muestra = GeneradorMuestras.generar(.documento(tipo))
        let finalidad = try XCTUnwrap(Catalogo.finalidad(id: "particulares"))
        let zonas = Zonificador.zonasDocumento(tipo: tipo, finalidad: finalidad, deteccion: muestra.deteccion)
        let referencias = Zonificador.referencias(zonas: zonas, deteccion: muestra.deteccion)
        XCTAssertFalse(referencias.isEmpty, "\(tipo)")
        let cara = Cara(imagen: muestra.imagen, zonas: zonas, marca: marca(intensidad), referencias: referencias)
        return (cara, DetectorSimulado(deteccion: muestra.deteccion))
    }

    func esperado(_ cara: Cara, lado: Int) -> Comprobador.Esperado {
        Comprobador.Esperado(
            zonas: cara.zonas, marca: cara.marca, referencias: cara.referencias,
            sinMarca: Compositor.componer(cara, ladoMaximo: lado, conMarca: false))
    }

    func testExportacionNormalDeCadaMuestraEsApta() async throws {
        for tipo in documentos {
            for intensidad in [IntensidadMarca.sutil, .fuerte] {
                let (cara, detector) = try preparar(tipo, intensidad: intensidad)
                let datos = try Exportador.jpeg(Compositor.componer(cara, ladoMaximo: 1600))
                let r = await Comprobador.comprobarJPEG(datos, esperado: esperado(cara, lado: 1600), detector: detector)
                XCTAssertTrue(r.apta, "\(tipo) \(intensidad): \(r)")
                XCTAssertTrue(r.metadatosLimpios)
                XCTAssertEqual(r.cadenasSensiblesEncontradas, [])
                XCTAssertEqual(r.zonasFallidas, 0, "\(tipo) \(intensidad)")
                XCTAssertEqual(r.zonasVerificadas, cara.zonas.filter { $0.activa }.count)
                XCTAssertGreaterThanOrEqual(r.cobertura, 0.95, "\(tipo) \(intensidad)")
                XCTAssertTrue(r.lecturaComprobada)
                XCTAssertEqual(r.avisos, [])
            }
        }
    }

    func testFallaSiUnaZonaQuedaSinTapar() async throws {
        for tipo in documentos {
            let (cara, detector) = try preparar(tipo)
            // Se desactiva una zona con texto, pero se sigue esperando que esté tapada.
            let conTexto = Set(cara.referencias.map { $0.categoria })
            let preferida: CategoriaCampo = conTexto.contains(.numeroDocumento) ? .numeroDocumento : (conTexto.contains(.mrz) ? .mrz : .categoriasPermiso)
            XCTAssertTrue(conTexto.contains(preferida), "\(tipo)")
            var descuidada = cara
            descuidada.zonas = cara.zonas.map { zona in
                var z = zona
                if z.categoria == preferida { z.activa = false }
                return z
            }
            let datos = try Exportador.jpeg(Compositor.componer(descuidada, ladoMaximo: 1600))
            let r = await Comprobador.comprobarJPEG(datos, esperado: esperado(cara, lado: 1600), detector: detector)
            XCTAssertFalse(r.apta, "\(tipo)")
            // Puede saltar además un campo contenido en el que se ha escapado: el CAN de la
            // muestra, 123456, es parte del número 12345678Z.
            XCTAssertTrue(r.cadenasSensiblesEncontradas.contains(preferida), "\(tipo): se vuelve a leer")
            XCTAssertGreaterThan(r.zonasFallidas, 0, "\(tipo): los píxeles no están tapados")
            XCTAssertEqual(r.categoriasSinTapar, [preferida], "\(tipo)")
            XCTAssertFalse(r.lecturaCorrecta)
        }
    }

    /// Zona mal encajada: el dato está en otro sitio y la primera lectura no lo vio. Los píxeles
    /// de la zona están en negro y no hay referencias, pero la copia no puede darse por buena.
    func testFallaSiElDatoEstaFueraDeSuZona() async throws {
        let (buena, detector) = try preparar(.dniAnverso)
        var cara = buena
        cara.referencias = []
        cara.tipo = .dniAnverso
        cara.zonas = buena.zonas.map { zona in
            var z = zona
            if z.categoria == .numeroSoporte { z.rect = RectNorm(x: 0.02, y: 0.02, ancho: 0.1, alto: 0.05) }
            return z
        }
        var espera = esperado(cara, lado: 1600)
        let datos = try Exportador.jpeg(Compositor.componer(cara, ladoMaximo: 1600))
        let ciega = await Comprobador.comprobarJPEG(datos, esperado: espera, detector: detector)
        XCTAssertTrue(ciega.apta, "sin saber el tipo no hay qué buscar")
        espera.tipo = .dniAnverso
        let r = await Comprobador.comprobarJPEG(datos, esperado: espera, detector: detector)
        XCTAssertEqual(r.cadenasSensiblesEncontradas, [.numeroSoporte])
        XCTAssertEqual(r.zonasFallidas, 0)
        XCTAssertFalse(r.apta)
        var bien = esperado(buena, lado: 1600)
        bien.tipo = .dniAnverso
        let correcta = await Comprobador.comprobarJPEG(
            try Exportador.jpeg(Compositor.componer(buena, ladoMaximo: 1600)), esperado: bien, detector: detector)
        XCTAssertTrue(correcta.apta, "\(correcta)")
    }

    func testFallaSiVuelvenLosMetadatos() async throws {
        for tipo in documentos {
            let (cara, detector) = try preparar(tipo)
            let limpia = Compositor.componer(cara, ladoMaximo: 1600)
            let conGPS = GeneradorMuestras.conExif(limpia)
            let r = await Comprobador.comprobarJPEG(conGPS, esperado: esperado(cara, lado: 1600), detector: detector)
            XCTAssertFalse(r.apta, "\(tipo)")
            XCTAssertFalse(r.metadatosLimpios)
            XCTAssertTrue(r.metadatos.teniaUbicacion)
            XCTAssertTrue(r.metadatos.teniaDispositivo)
            XCTAssertTrue(r.lecturaCorrecta, "lo demás sigue bien")
        }
    }

    func testFallaSiFaltaLaMarca() async throws {
        for tipo in documentos {
            let (cara, detector) = try preparar(tipo)
            let sinMarca = Compositor.componer(cara, ladoMaximo: 1600, conMarca: false)
            let r = await Comprobador.comprobarJPEG(try Exportador.jpeg(sinMarca), esperado: esperado(cara, lado: 1600), detector: detector)
            XCTAssertFalse(r.apta, "\(tipo)")
            XCTAssertEqual(r.cobertura, 0, "\(tipo)")
            XCTAssertFalse(r.marcaCorrecta)
            XCTAssertEqual(r.avisos, [.marcaEscasa])
            XCTAssertTrue(r.lecturaCorrecta)
        }
    }

    func testFlujoCompletoPorElProcesadorEnJPEGyPDF() async throws {
        let (anverso, _) = try preparar(.dniAnverso)
        let (reverso, _) = try preparar(.dniReverso)
        let a = GeneradorMuestras.generar(.documento(.dniAnverso)), b = GeneradorMuestras.generar(.documento(.dniReverso))
        let union = Deteccion(textos: a.deteccion.textos + b.deteccion.textos)
        let raiz = carpetaTemporal().appendingPathComponent("trasluz")
        // Ojo: el detector simulado comparte rectángulos entre las dos caras; se usa uno por cara.
        for formato in FormatoSalida.allCases {
            let procesadorA = ProcesadorImagen(detector: DetectorSimulado(deteccion: a.deteccion), temporales: raiz)
            let soloAnverso = try await procesadorA.exportar([anverso], formato: formato, tamano: .normal)
            let ra = await procesadorA.comprobar(soloAnverso, caras: [anverso])
            XCTAssertTrue(ra.apta, "\(formato): \(ra)")
            XCTAssertEqual(soloAnverso.codigoCopia, "TL-7K4Q-2M9X")
            XCTAssertEqual(soloAnverso.archivos.first?.lastPathComponent, "Trasluz-TL-7K4Q-2M9X." + formato.extensionArchivo)
            await procesadorA.cerrar()
        }
        // Dos caras en un PDF de dos páginas (el detector no lee nada: solo píxeles, metadatos y marca).
        let procesador = ProcesadorImagen(detector: DetectorSimulado(deteccion: union, soloVisible: false), temporales: raiz)
        let pdf = try await procesador.exportar([anverso, reverso], formato: .pdf, tamano: .normal)
        XCTAssertEqual(pdf.archivos.count, 1)
        let datos = try Data(contentsOf: pdf.archivos[0])
        XCTAssertEqual(InspectorPDF.paginas(datos).count, 2)
        var sinReferencias = [anverso, reverso]
        sinReferencias[0].referencias = []
        sinReferencias[1].referencias = []
        let r = await procesador.comprobar(pdf, caras: sinReferencias)
        XCTAssertTrue(r.apta, "\(r)")
        XCTAssertEqual(r.zonasVerificadas, (anverso.zonas + reverso.zonas).filter { $0.activa }.count)
        // Con ese mismo detector, que «lee» todo, las referencias saltan.
        let conReferencias = await procesador.comprobar(pdf, caras: [anverso, reverso])
        XCTAssertFalse(conReferencias.apta)
        await procesador.cerrar()
        XCTAssertTrue(Temporales.vacio(en: raiz))
        // Un archivo que no es lo exportado no pasa.
        let roto = await Comprobador.comprobarJPEG(Data("nada".utf8), esperado: esperado(anverso, lado: 1600), detector: DetectorSimulado())
        XCTAssertFalse(roto.apta)
        XCTAssertEqual(roto.avisos, [.archivoIlegible])
    }

    func testModoFotoSinMarca() async throws {
        let foto = GeneradorMuestras.generar(.foto)
        let cargada = try Cargador.cargar(datos: GeneradorMuestras.fotoConExif())
        XCTAssertTrue(cargada.metadatos.teniaUbicacion)
        let zonas = Zonificador.zonasFoto(deteccion: foto.deteccion)
        let cara = Cara(imagen: cargada.imagen, zonas: zonas, marca: nil, referencias: Zonificador.referencias(zonas: zonas, deteccion: foto.deteccion))
        XCTAssertEqual(Set(cara.referencias.map { $0.texto }), [DatosMuestra.matriculaES, DatosMuestra.matriculaGB])
        let procesador = ProcesadorImagen(detector: DetectorSimulado(deteccion: foto.deteccion), temporales: carpetaTemporal())
        let exportacion = try await procesador.exportar([cara], formato: .jpeg, tamano: .normal)
        let r = await procesador.comprobar(exportacion, caras: [cara])
        XCTAssertTrue(r.apta, "\(r)")
        XCTAssertTrue(r.metadatosLimpios, "había ubicación y ya no")
        XCTAssertFalse(r.marcaEsperada)
        XCTAssertEqual(r.zonasVerificadas, 3, "la cara también va en negro")
        XCTAssertEqual(r.avisos, [])
        XCTAssertNil(exportacion.codigoCopia)
        await procesador.cerrar()
    }
}
#endif
