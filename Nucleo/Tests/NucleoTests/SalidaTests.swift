#if canImport(CoreGraphics) && canImport(ImageIO) && canImport(CoreText)
import CoreGraphics
import Foundation
import ImageIO
import XCTest
@testable import Nucleo

/// Pruebas de la salida: lo tapado no se recupera, no hay metadatos, no hay capas.
final class SalidaTests: XCTestCase {
    let rectSecreto = RectNorm(x: 0.25, y: 0.30, ancho: 0.40, alto: 0.25)

    func zona(_ r: RectNorm, estilo: EstiloTapado = .opaco) -> Zona {
        Zona(rect: r, categoria: .numeroDocumento, origen: .manual, activa: true, estilo: estilo)
    }

    /// Imagen con un «secreto» (ruido propio de cada semilla) dentro de `rectSecreto` y lo
    /// mismo fuera.
    func conSecreto(_ semilla: UInt64, ancho: Int = 800, alto: Int = 500) -> Imagen {
        var imagen = Sinteticas.cuadrantes(ancho: ancho, alto: alto)
        let secreto = Sinteticas.ruido(ancho: ancho, alto: alto, semilla: semilla)
        let caja = rectSecreto.cajaPixeles(ancho: ancho, alto: alto)
        for y in caja.y0..<caja.y1 {
            for x in caja.x0..<caja.x1 {
                let p = secreto.pixel(x: x, y: y)
                imagen.ponerPixel(x: x, y: y, r: p.r, g: p.g, b: p.b)
            }
        }
        return imagen
    }

    /// La garantía central: dos originales que solo difieren en lo tapado producen archivos
    /// idénticos byte a byte. El archivo no contiene nada con lo que distinguirlos, así que
    /// lo tapado no se puede recuperar de la imagen exportada.
    func testLoTapadoNoSePuedeRecuperarDelArchivoExportado() throws {
        let a = conSecreto(1), b = conSecreto(2)
        XCTAssertNotEqual(a, b)
        let marca = AjustesMarca(
            destinatario: "Inmobiliaria Prueba", finalidad: "Alquiler", fecha: Date(timeIntervalSince1970: 1_798_156_800),
            codigoCopia: "TL-7K4Q-2M9X", intensidad: .normal)
        for conMarca in [false, true] {
            for formato in FormatoSalida.allCases {
                let caraA = Cara(imagen: a, zonas: [zona(rectSecreto)], marca: conMarca ? marca : nil)
                let caraB = Cara(imagen: b, zonas: [zona(rectSecreto)], marca: conMarca ? marca : nil)
                let pa = Compositor.componer(caraA, ladoMaximo: 2000)
                let pb = Compositor.componer(caraB, ladoMaximo: 2000)
                XCTAssertEqual(pa, pb, "los píxeles compuestos son idénticos")
                let da = try formato == .jpeg ? Exportador.jpeg(pa) : Exportador.pdf(paginas: [pa])
                let db = try formato == .jpeg ? Exportador.jpeg(pb) : Exportador.pdf(paginas: [pb])
                if formato == .jpeg {
                    XCTAssertEqual(da, db, "JPEG idéntico byte a byte (marca: \(conMarca))")
                } else {
                    // El PDF lleva fecha de creación e identificador: se compara ya rasterizado.
                    let ra = try Cargador.paginaPDF(da, pagina: 1, puntosPorPulgada: 200)
                    let rb = try Cargador.paginaPDF(db, pagina: 1, puntosPorPulgada: 200)
                    XCTAssertEqual(ra, rb, "PDF idéntico una vez rasterizado (marca: \(conMarca))")
                }
            }
        }
        // Y sin tapar sí se distinguen: la prueba anterior no pasa por casualidad.
        let sinTaparA = try Exportador.jpeg(Compositor.componer(Cara(imagen: a), ladoMaximo: 2000))
        let sinTaparB = try Exportador.jpeg(Compositor.componer(Cara(imagen: b), ladoMaximo: 2000))
        XCTAssertNotEqual(sinTaparA, sinTaparB)
    }

    /// PLAN 9: tras exportar a JPEG y volver a decodificar, la zona es negra y plana.
    func testZonaNegraTrasElJPEG() throws {
        let original = conSecreto(3)
        let compuesta = Compositor.componer(Cara(imagen: original, zonas: [zona(rectSecreto)]), ladoMaximo: 2000)
        let caja = rectSecreto.cajaPixeles(ancho: compuesta.ancho, alto: compuesta.alto)
        XCTAssertEqual(Pixeles.maximoYVarianza(en: compuesta, caja: caja.encogida(1)).maximo, 0, "antes de codificar es exacto")
        let datos = try Exportador.jpeg(compuesta)
        let leida = try Cargador.cargar(datos: datos).imagen
        XCTAssertEqual(leida.ancho, compuesta.ancho)
        XCTAssertEqual(leida.alto, compuesta.alto)
        let dentro = Pixeles.maximoYVarianza(en: leida, caja: caja.encogida(8))
        let borde = Pixeles.maximoYVarianza(en: leida, caja: caja.encogida(1))
        print("SONDA_VISION medida zona-jpeg dentro=\(dentro) borde1px=\(borde)")
        XCTAssertLessThanOrEqual(dentro.maximo, 12)
        XCTAssertLessThanOrEqual(dentro.varianza, 4)
        // En el original esa zona era ruido: nada que ver.
        XCTAssertGreaterThan(Pixeles.maximoYVarianza(en: original, caja: caja).varianza, 1000)
    }

    func testSinMetadatosNiCapasEnElJPEG() throws {
        let origen = GeneradorMuestras.fotoConExif()
        let habia = LectorMetadatos.leer(datos: origen)
        XCTAssertTrue(habia.teniaUbicacion)
        XCTAssertTrue(habia.teniaFecha)
        XCTAssertTrue(habia.teniaDispositivo)
        let cargada = try Cargador.cargar(datos: origen)
        XCTAssertEqual(cargada.metadatos, habia, "el informe de «qué había» sale del archivo de origen")
        let salida = try Exportador.jpeg(Compositor.componer(Cara(imagen: cargada.imagen), ladoMaximo: 2000))
        let queda = LectorMetadatos.leer(datos: salida)
        XCTAssertTrue(queda.limpio, "quedan: \(queda.claves)")
        let propiedades = LectorMetadatos.propiedades(datos: salida)
        for grupo in ["{GPS}", "{IPTC}", "{MakerApple}", "{ExifAux}"] { XCTAssertNil(propiedades[grupo], grupo) }
        if let orientacion = propiedades["Orientation"] as? Int { XCTAssertEqual(orientacion, 1) }
        XCTAssertEqual(LectorMetadatos.numeroDeImagenes(datos: salida), 1)
        // Sin miniatura incrustada ni datos al final, mirando los bytes. (ImageIO no sirve para
        // esto: devuelve una miniatura aunque el archivo no la lleve.)
        XCTAssertTrue(InspectorJPEG.inspeccionar(salida).soloLaImagen, "\(InspectorJPEG.inspeccionar(salida))")
        // Los textos inventados de los metadatos no aparecen en los bytes.
        for texto in ["Trasluz", "Camara de muestra", "Objetivo de muestra", "2026:12:24"] {
            XCTAssertNil(salida.range(of: Data(texto.utf8)), texto)
        }
        XCTAssertNotNil(origen.range(of: Data("Camara de muestra".utf8)))
    }

    /// Core Graphics firma los PDF con la versión de iOS y la hora: no deben salir.
    func testElPDFNoDiceVersionNiHora() throws {
        let pdf = try Exportador.pdf(paginas: [Sinteticas.cuadrantes(ancho: 300, alto: 200)])
        for texto in ["Quartz", "Version", "(D:"] { XCTAssertNil(pdf.range(of: Data(texto.utf8)), texto) }
        XCTAssertEqual(InspectorPDF.paginas(pdf).count, 1, "sigue siendo un PDF válido")
        XCTAssertNoThrow(try Cargador.paginaPDF(pdf, pagina: 1, ladoMaximo: 1000, puntosPorPulgada: 200))
    }

    /// PLAN 9: con orientación EXIF 3, 6 y 8 la zona tapada cae sobre el mismo contenido.
    func testLaOrientacionNoRompeLasZonas() throws {
        let guardada = Sinteticas.cuadrantes(ancho: 480, alto: 240)
        // El cuadro rojo está arriba a la izquierda en la imagen tal como se guarda.
        let rojoGuardado = RectNorm(x: 0.125, y: 0.125, ancho: 0.25, alto: 0.25)
        for exif in [1, 3, 6, 8] {
            let datos = GeneradorMuestras.conExif(guardada, orientacion: exif)
            let cargada = try Cargador.cargar(datos: datos).imagen
            let girada = Orientacion.giraUnCuarto(exif: exif)
            XCTAssertEqual(cargada.ancho, girada ? 240 : 480, "exif \(exif)")
            XCTAssertEqual(cargada.alto, girada ? 480 : 240, "exif \(exif)")
            let rojo = rojoGuardado.orientado(exif: exif)
            let c = rojo.centro
            let p = cargada.pixel(x: Int(c.x * Double(cargada.ancho)), y: Int(c.y * Double(cargada.alto)))
            XCTAssertGreaterThan(Int(p.r), 170, "exif \(exif): \(p)")
            XCTAssertLessThan(Int(p.g), 90, "exif \(exif): \(p)")
            // Se tapa el cuadro rojo en la imagen orientada y desaparece de la salida.
            let salida = try Exportador.jpeg(Compositor.componer(Cara(imagen: cargada, zonas: [zona(rojo.ampliado(margen: 0.02))]), ladoMaximo: 2000))
            let leida = try Cargador.cargar(datos: salida).imagen
            var rojos = 0
            for y in 0..<leida.alto {
                for x in 0..<leida.ancho {
                    let q = leida.pixel(x: x, y: y)
                    if q.r > 170 && q.g < 90 && q.b < 90 { rojos += 1 }
                }
            }
            XCTAssertEqual(rojos, 0, "exif \(exif)")
        }
    }

    func testTamanosDeSalida() throws {
        let grande = Sinteticas.cuadrantes(ancho: 3000, alto: 1900)
        for tamano in TamanoSalida.allCases {
            let datos = try Exportador.jpeg(Compositor.componer(Cara(imagen: grande), ladoMaximo: tamano.rawValue))
            let leida = try Cargador.cargar(datos: datos, ladoMaximo: 10_000).imagen
            XCTAssertEqual(leida.ladoMayor, tamano.rawValue)
            XCTAssertEqual(Double(leida.proporcion), 3000.0 / 1900.0, accuracy: 0.01)
        }
        // Nunca se amplía.
        let pequena = Sinteticas.cuadrantes(ancho: 640, alto: 400)
        XCTAssertEqual(Compositor.componer(Cara(imagen: pequena), ladoMaximo: 2600).ancho, 640)
        // La carga limita a 3000 px.
        let enorme = try Exportador.jpeg(Sinteticas.cuadrantes(ancho: 4200, alto: 1000))
        XCTAssertEqual(try Cargador.cargar(datos: enorme).imagen.ancho, 3000)
    }

    func codificar(_ cg: CGImage, tipo: String) -> Data? {
        let datos = NSMutableData()
        guard let destino = CGImageDestinationCreateWithData(datos as CFMutableData, tipo as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destino, cg, nil)
        guard CGImageDestinationFinalize(destino) else { return nil }
        return datos as Data
    }

    func testPNGConTransparenciaYHEIC() throws {
        // Mitad izquierda transparente, mitad derecha azul opaco.
        let espacio = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let contexto = try XCTUnwrap(CGContext(
            data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0, space: espacio,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        contexto.clear(CGRect(x: 0, y: 0, width: 200, height: 100))
        contexto.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
        contexto.fill(CGRect(x: 100, y: 0, width: 100, height: 100))
        let cg = try XCTUnwrap(contexto.makeImage())
        let png = try XCTUnwrap(codificar(cg, tipo: "public.png"))
        let imagen = try Cargador.cargar(datos: png).imagen
        XCTAssertTrue(imagen.pixel(x: 50, y: 50) == (255, 255, 255), "lo transparente queda blanco")
        let azul = imagen.pixel(x: 150, y: 50)
        XCTAssertLessThan(Int(azul.r), 20)
        XCTAssertGreaterThan(Int(azul.b), 235)
        // HEIC: el codificador puede no existir en el simulador.
        let opaca = try XCTUnwrap(Sinteticas.cuadrantes(ancho: 320, alto: 200).cgImage)
        if let heic = codificar(opaca, tipo: "public.heic") {
            let leida = try Cargador.cargar(datos: heic).imagen
            XCTAssertEqual(leida.ancho, 320)
            let rojo = leida.pixel(x: 80, y: 50)
            XCTAssertGreaterThan(Int(rojo.r), 170)
            print("SONDA_VISION medida heic=codificado-y-leido")
        } else {
            print("SONDA_VISION medida heic=sin-codificador-en-este-simulador")
        }
        XCTAssertThrowsError(try Cargador.cargar(datos: Data("esto no es una imagen".utf8))) { error in
            XCTAssertEqual(error as? ErrorNucleo, .formatoNoReconocido)
        }
    }

    func testPDFDeDosPaginas() throws {
        let a = Compositor.componer(Cara(imagen: conSecreto(5), zonas: [zona(rectSecreto)]), ladoMaximo: 1600)
        let b = Sinteticas.cuadrantes(ancho: 500, alto: 800)
        let pdf = try Exportador.pdf(paginas: [a, b])
        XCTAssertTrue(Cargador.esPDF(pdf))
        XCTAssertEqual(Cargador.paginasPDF(pdf), 2)
        // Por página, un único objeto de imagen y ninguna fuente (no hay texto encima).
        XCTAssertEqual(InspectorPDF.paginas(pdf), [
            InspectorPDF.Pagina(imagenes: 1, fuentes: 0), InspectorPDF.Pagina(imagenes: 1, fuentes: 0)
        ])
        let pagina1 = try Cargador.paginaPDF(pdf, pagina: 1, ladoMaximo: 20_000, puntosPorPulgada: Exportador.puntosPorPulgadaPDF)
        XCTAssertEqual(pagina1.ancho, a.ancho)
        XCTAssertEqual(pagina1.alto, a.alto)
        let caja = rectSecreto.cajaPixeles(ancho: pagina1.ancho, alto: pagina1.alto).encogida(8)
        let medida = Pixeles.maximoYVarianza(en: pagina1, caja: caja)
        print("SONDA_VISION medida zona-pdf=\(medida)")
        XCTAssertLessThanOrEqual(medida.maximo, 12)
        XCTAssertLessThanOrEqual(medida.varianza, 4)
        let pagina2 = try Cargador.paginaPDF(pdf, pagina: 2, ladoMaximo: 20_000, puntosPorPulgada: Exportador.puntosPorPulgadaPDF)
        XCTAssertEqual(pagina2.ancho, 500)
        XCTAssertEqual(pagina2.alto, 800)
        // Importar un PDF: primera página a 300 ppp.
        let importada = try Cargador.cargar(datos: pdf).imagen
        XCTAssertEqual(importada.ancho, Int((Double(a.ancho) * 1.5).rounded()))
        XCTAssertThrowsError(try Cargador.paginaPDF(pdf, pagina: 3)) { XCTAssertEqual($0 as? ErrorNucleo, .pdfVacio) }
        XCTAssertThrowsError(try Exportador.pdf(paginas: [])) { XCTAssertEqual($0 as? ErrorNucleo, .nadaQueExportar) }
    }

    func testPDFProtegido() throws {
        let datos = NSMutableData()
        let consumidor = try XCTUnwrap(CGDataConsumer(data: datos as CFMutableData))
        var caja = CGRect(x: 0, y: 0, width: 200, height: 100)
        let opciones = [kCGPDFContextUserPassword: "secreta", kCGPDFContextOwnerPassword: "secreta"] as CFDictionary
        let contexto = try XCTUnwrap(CGContext(consumer: consumidor, mediaBox: &caja, opciones))
        contexto.beginPage(mediaBox: &caja)
        contexto.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        contexto.fill(caja)
        contexto.endPage()
        contexto.closePDF()
        XCTAssertThrowsError(try Cargador.cargar(datos: datos as Data)) { error in
            XCTAssertEqual(error as? ErrorNucleo, .pdfProtegido)
        }
    }

    /// PLAN 9, «sin restos»: al cerrar el flujo no queda ningún temporal.
    func testSinRestosAlCerrar() async throws {
        let raiz = carpetaTemporal().appendingPathComponent("trasluz")
        let procesador = ProcesadorImagen(detector: DetectorSimulado(), temporales: raiz)
        let cara = Cara(imagen: conSecreto(6), zonas: [zona(rectSecreto)])
        let primera = try await procesador.exportar([cara, cara], formato: .jpeg, tamano: .pequeno)
        XCTAssertEqual(primera.archivos.count, 2)
        XCTAssertTrue(primera.archivos.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        XCTAssertEqual(primera.archivos.map { $0.lastPathComponent }, ["Trasluz-1.jpg", "Trasluz-2.jpg"])
        let segunda = try await procesador.exportar([cara, cara], formato: .pdf, tamano: .pequeno)
        XCTAssertEqual(segunda.archivos.map { $0.lastPathComponent }, ["Trasluz.pdf"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: primera.archivos[0].path), "la exportación anterior se borra")
        XCTAssertFalse(Temporales.vacio(en: raiz))
        await procesador.cerrar()
        XCTAssertTrue(Temporales.vacio(en: raiz))
        do {
            _ = try await procesador.exportar([], formato: .jpeg, tamano: .normal)
            XCTFail("sin caras no se exporta")
        } catch {
            XCTAssertEqual(error as? ErrorNucleo, .nadaQueExportar)
        }
    }
}
#endif
