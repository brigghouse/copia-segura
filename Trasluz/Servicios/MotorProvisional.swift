import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import Photos
import UIKit
import UniformTypeIdentifiers
import Vision

/// Implementación mínima del `Motor` hecha en la app. Sirve mientras el paquete `Nucleo` no
/// expone su API y como respaldo en vistas previas. La lógica de producto vive en `Nucleo`.
final class MotorProvisional: Motor, @unchecked Sendable {
    private let almacen = AlmacenApuntes()
    private let ci = CIContext(options: nil)

    // MARK: Muestras

    func muestras() -> [MuestraInfo] {
        [
            MuestraInfo(id: "dni-anverso", nombre: L("DNI de muestra (anverso)"), clase: .dniAnverso, esFoto: false),
            MuestraInfo(id: "dni-reverso", nombre: L("DNI de muestra (reverso)"), clase: .dniReverso, esFoto: false),
            MuestraInfo(id: "foto-calle", nombre: L("Foto de muestra con matrículas"), clase: nil, esFoto: true)
        ]
    }

    func cargarMuestra(_ muestra: MuestraInfo) async throws -> Entrada {
        let dibujo = MuestrasProvisionales.dibujar(muestra.id)
        guard let imagen = dibujo.imagen else { throw ErrorMotor.imagenIlegible }
        // La foto de muestra se presenta como si trajera ubicación, para enseñar que se quita.
        let meta = muestra.esFoto ? MetadatosVistos(ubicacion: true, fecha: true, dispositivo: true) : .ninguno
        return Entrada(imagen: imagen, metadatos: meta, muestra: muestra.id, claseSugerida: muestra.clase)
    }

    func miniatura(de muestra: MuestraInfo) async -> CGImage? {
        guard let imagen = MuestrasProvisionales.dibujar(muestra.id).imagen else { return nil }
        return Self.escalar(imagen, ladoMayor: 288)
    }

    // MARK: Entrada

    func cargar(datos: Data, esPDF: Bool) async throws -> Entrada {
        if esPDF { return try Self.cargarPDF(datos) }
        guard let origen = CGImageSourceCreateWithData(datos as CFData, nil),
              CGImageSourceGetCount(origen) > 0 else { throw ErrorMotor.imagenIlegible }
        let propiedades = CGImageSourceCopyPropertiesAtIndex(origen, 0, nil) as? [CFString: Any] ?? [:]
        var meta = MetadatosVistos()
        meta.ubicacion = propiedades[kCGImagePropertyGPSDictionary] != nil
        if let exif = propiedades[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            meta.fecha = exif[kCGImagePropertyExifDateTimeOriginal] != nil
        }
        if let tiff = propiedades[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            meta.dispositivo = tiff[kCGImagePropertyTIFFModel] != nil || tiff[kCGImagePropertyTIFFMake] != nil
            if tiff[kCGImagePropertyTIFFDateTime] != nil { meta.fecha = true }
        }
        let opciones: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 3000,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let bruta = CGImageSourceCreateThumbnailAtIndex(origen, 0, opciones as CFDictionary),
              let imagen = Self.aplanar(bruta) else { throw ErrorMotor.imagenIlegible }
        return Entrada(imagen: imagen, metadatos: meta, muestra: nil, claseSugerida: nil)
    }

    private static func cargarPDF(_ datos: Data) throws -> Entrada {
        guard let proveedor = CGDataProvider(data: datos as CFData),
              let pdf = CGPDFDocument(proveedor) else { throw ErrorMotor.imagenIlegible }
        guard pdf.isUnlocked else { throw ErrorMotor.pdfProtegido }
        guard let pagina = pdf.page(at: 1) else { throw ErrorMotor.imagenIlegible }
        let caja = pagina.getBoxRect(.cropBox)
        guard caja.width > 1, caja.height > 1 else { throw ErrorMotor.imagenIlegible }
        let escala = min(300.0 / 72.0, 3000.0 / max(caja.width, caja.height))
        let tamano = CGSize(width: (caja.width * escala).rounded(), height: (caja.height * escala).rounded())
        guard let contexto = lienzo(tamano) else { throw ErrorMotor.imagenIlegible }
        contexto.setFillColor(UIColor.white.cgColor)
        contexto.fill(CGRect(origin: .zero, size: tamano))
        contexto.scaleBy(x: escala, y: escala)
        contexto.translateBy(x: -caja.minX, y: -caja.minY)
        contexto.drawPDFPage(pagina)
        guard let imagen = contexto.makeImage() else { throw ErrorMotor.imagenIlegible }
        return Entrada(imagen: imagen, metadatos: .ninguno, muestra: nil, claseSugerida: nil)
    }

    // MARK: Encuadre

    func esquinas(en imagen: CGImage) async -> Cuadro? {
        let peticion = VNDetectDocumentSegmentationRequest()
        let gestor = VNImageRequestHandler(cgImage: imagen, options: [:])
        guard (try? gestor.perform([peticion])) != nil,
              let hallado = peticion.results?.first, hallado.confidence > 0.5 else { return nil }
        func p(_ punto: CGPoint) -> CGPoint { CGPoint(x: punto.x, y: 1 - punto.y) }
        return Cuadro(supIzq: p(hallado.topLeft), supDer: p(hallado.topRight),
                      infDer: p(hallado.bottomRight), infIzq: p(hallado.bottomLeft))
    }

    func enderezar(_ imagen: CGImage, cuadro: Cuadro) async -> CGImage {
        guard cuadro != .completo else { return imagen }
        let ancho = CGFloat(imagen.width), alto = CGFloat(imagen.height)
        func p(_ punto: CGPoint) -> CGPoint { CGPoint(x: punto.x * ancho, y: (1 - punto.y) * alto) }
        let filtro = CIFilter.perspectiveCorrection()
        filtro.inputImage = CIImage(cgImage: imagen)
        filtro.topLeft = p(cuadro.supIzq)
        filtro.topRight = p(cuadro.supDer)
        filtro.bottomRight = p(cuadro.infDer)
        filtro.bottomLeft = p(cuadro.infIzq)
        guard let salida = filtro.outputImage, salida.extent.width >= 8, salida.extent.height >= 8,
              let corregida = ci.createCGImage(salida, from: salida.extent),
              let plana = Self.aplanar(corregida) else { return imagen }
        return plana
    }

    func girar(_ imagen: CGImage) async -> CGImage {
        let tamano = CGSize(width: imagen.height, height: imagen.width)
        guard let contexto = Self.lienzo(tamano) else { return imagen }
        contexto.translateBy(x: tamano.width / 2, y: tamano.height / 2)
        contexto.rotate(by: -.pi / 2)
        contexto.draw(imagen, in: CGRect(x: -CGFloat(imagen.width) / 2, y: -CGFloat(imagen.height) / 2,
                                         width: CGFloat(imagen.width), height: CGFloat(imagen.height)))
        return contexto.makeImage() ?? imagen
    }

    // MARK: Zonas

    func propositos(region: String) -> [Proposito] {
        TablaPropositos.todos.filter { $0.regiones.contains(region) }
    }

    func zonasDocumento(en carga: Entrada, clase: ClaseDocumento) async -> [ZonaLienzo] {
        if let muestra = carga.muestra {
            return MuestrasProvisionales.dibujar(muestra).verdad
                .sorted { $0.rect.y < $1.rect.y }
                .map { ZonaLienzo(rect: $0.rect, campo: $0.campo, origen: .plantilla, activa: false) }
        }
        // Sin plantillas en esta implementación: solo lo que se reconoce leyendo.
        var zonas: [ZonaLienzo] = []
        for linea in Self.leer(carga.imagen) {
            let limpio = linea.texto.replacingOccurrences(of: " ", with: "").uppercased()
            if limpio.count >= 28, limpio.filter({ $0 == "<" }).count >= 2 {
                zonas.append(ZonaLienzo(rect: Rect01(x: 0, y: linea.rect.y, ancho: 1, alto: linea.rect.alto).acotado(),
                                        campo: .mrz, origen: .lectura, activa: false))
            } else if limpio.range(of: #"(\d{8}[A-Z]|[XYZ]\d{7}[A-Z])"#, options: .regularExpression) != nil {
                zonas.append(ZonaLienzo(rect: linea.rect, campo: .numeroDocumento, origen: .lectura, activa: false))
            }
        }
        for cara in Self.caras(carga.imagen) {
            zonas.append(ZonaLienzo(rect: cara, campo: .foto, origen: .cara, activa: false))
        }
        return zonas
    }

    func zonasFoto(en carga: Entrada) async -> [ZonaLienzo] {
        var zonas: [ZonaLienzo] = []
        if let muestra = carga.muestra {
            for dato in MuestrasProvisionales.dibujar(muestra).verdad {
                let origen: OrigenZonaLienzo = dato.campo == .matricula ? .matricula : .texto
                zonas.append(ZonaLienzo(rect: dato.rect, campo: dato.campo, origen: origen, activa: dato.campo == .matricula))
            }
            return zonas
        }
        for cara in Self.caras(carga.imagen) {
            zonas.append(ZonaLienzo(rect: cara, campo: .cara, origen: .cara, activa: true))
        }
        for linea in Self.leer(carga.imagen) {
            let texto = linea.texto.uppercased()
            let esMatricula = texto.range(of: #"\b\d{4}\s?[BCDFGHJKLMNPRSTVWXYZ]{3}\b"#, options: .regularExpression) != nil
                || texto.range(of: #"\b[A-Z]{2}\d{2}\s?[A-Z]{3}\b"#, options: .regularExpression) != nil
            zonas.append(ZonaLienzo(rect: linea.rect, campo: esMatricula ? .matricula : .texto,
                                    origen: esMatricula ? .matricula : .texto, activa: esMatricula))
        }
        return zonas
    }

    // MARK: Marca

    func nuevoCodigo() -> String {
        let alfabeto = Array("23456789ABCDEFGHJKLMNPQRSTUVWXYZ")
        var generador = SystemRandomNumberGenerator()
        func grupo() -> String { String((0..<4).map { _ in alfabeto.randomElement(using: &generador) ?? "2" }) }
        return "TL-\(grupo())-\(grupo())"
    }

    func textoMarca(_ datos: DatosMarca) -> String {
        let formato = DateFormatter()
        formato.dateFormat = "dd/MM/yyyy"
        formato.locale = Locale(identifier: "es_ES")
        let fecha = formato.string(from: datos.fecha)
        let cabeza = datos.enIngles ? "COPY · only for" : "COPIA · solo para"
        return [cabeza + " " + datos.destinatario, datos.finalidad, fecha, datos.codigo]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    // MARK: Salida

    func componer(_ imagen: CGImage, zonas: [ZonaLienzo], marca: DatosMarca?, grises: Bool) async -> CGImage {
        let tamano = CGSize(width: imagen.width, height: imagen.height)
        let marco = CGRect(origin: .zero, size: tamano)
        let formato = UIGraphicsImageRendererFormat()
        formato.scale = 1
        formato.opaque = true
        formato.preferredRange = .standard
        let texto = marca.map(textoMarca)
        let dibujada = UIGraphicsImageRenderer(size: tamano, format: formato).image { lienzo in
            let contexto = lienzo.cgContext
            UIColor.white.setFill()
            contexto.fill(marco)
            var base = imagen
            if grises, let gris = Self.enGrises(imagen, ci: ci) { base = gris }
            UIImage(cgImage: base).draw(in: marco)
            for zona in zonas where zona.activa {
                let r = zona.rect.en(marco).integral.intersection(marco)
                guard r.width >= 1, r.height >= 1 else { continue }
                if zona.mosaico, zona.campo == .cara || zona.campo == .matricula,
                   let trozo = base.cropping(to: r), let grueso = Self.mosaico(trozo) {
                    contexto.interpolationQuality = .none
                    UIImage(cgImage: grueso).draw(in: r)
                    contexto.interpolationQuality = .default
                } else {
                    UIColor.black.setFill()
                    contexto.fill(r)
                }
            }
            if let texto, let marca {
                Self.dibujarMarca(texto, opacidad: marca.fuerza.opacidad, en: marco, contexto: contexto)
            }
        }
        return dibujada.cgImage ?? imagen
    }

    private static func dibujarMarca(_ texto: String, opacidad: Double, en marco: CGRect, contexto: CGContext) {
        let lado = min(marco.width, marco.height)
        let cuerpo = max(lado * 0.026, 8)
        let fuente = UIFont(name: Tipografia.negrita, size: cuerpo) ?? .systemFont(ofSize: cuerpo, weight: .semibold)
        let atributos: [NSAttributedString.Key: Any] = [
            .font: fuente,
            .foregroundColor: UIColor.white.withAlphaComponent(opacidad),
            .strokeColor: UIColor.black.withAlphaComponent(opacidad),
            .strokeWidth: -6.0
        ]
        let linea = NSAttributedString(string: texto + "   ·   ", attributes: atributos)
        let anchoLinea = max(linea.size().width, 10)
        let renglon = cuerpo * 3.2
        let diagonal = hypot(marco.width, marco.height)
        contexto.saveGState()
        contexto.translateBy(x: marco.midX, y: marco.midY)
        contexto.rotate(by: -.pi / 6)
        var fila = 0
        var y = -diagonal / 2
        while y < diagonal / 2 {
            var x = -diagonal / 2 - (fila % 2 == 0 ? 0 : anchoLinea / 2)
            while x < diagonal / 2 {
                linea.draw(at: CGPoint(x: x, y: y))
                x += anchoLinea
            }
            y += renglon
            fila += 1
        }
        contexto.restoreGState()
    }

    func exportar(paginas: [CGImage], formato: FormatoCopia, ladoMayor: Int) async throws -> [URL] {
        let carpeta = Self.carpetaTemporal().appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let reducidas = paginas.map { Self.escalar($0, ladoMayor: ladoMayor) }
        switch formato {
        case .jpeg:
            var urls: [URL] = []
            for (indice, imagen) in reducidas.enumerated() {
                let nombre = reducidas.count > 1 ? "copia-\(indice + 1).jpg" : "copia.jpg"
                let url = carpeta.appendingPathComponent(nombre)
                guard let destino = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
                    throw ErrorMotor.sinEspacio
                }
                CGImageDestinationAddImage(destino, imagen, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
                guard CGImageDestinationFinalize(destino) else { throw ErrorMotor.sinEspacio }
                urls.append(url)
            }
            return urls
        case .pdf:
            let url = carpeta.appendingPathComponent("copia.pdf")
            guard let primera = reducidas.first else { throw ErrorMotor.imagenIlegible }
            let formatoPDF = UIGraphicsPDFRendererFormat()
            formatoPDF.documentInfo = [:]
            let caja = CGRect(x: 0, y: 0, width: primera.width, height: primera.height)
            try UIGraphicsPDFRenderer(bounds: caja, format: formatoPDF).writePDF(to: url) { pdf in
                for imagen in reducidas {
                    let pagina = CGRect(x: 0, y: 0, width: imagen.width, height: imagen.height)
                    pdf.beginPage(withBounds: pagina, pageInfo: [:])
                    UIImage(cgImage: imagen).draw(in: pagina)
                }
            }
            return [url]
        }
    }

    func comprobar(archivos: [URL], carga: Entrada, zonas: [ZonaLienzo], conMarca: Bool) async -> InformeSalida {
        var limpio = true
        var salida: CGImage?
        for url in archivos where url.pathExtension.lowercased() != "pdf" {
            guard let origen = CGImageSourceCreateWithURL(url as CFURL, nil) else { continue }
            let propiedades = CGImageSourceCopyPropertiesAtIndex(origen, 0, nil) as? [CFString: Any] ?? [:]
            if propiedades[kCGImagePropertyGPSDictionary] != nil || propiedades[kCGImagePropertyIPTCDictionary] != nil
                || propiedades[kCGImagePropertyMakerAppleDictionary] != nil { limpio = false }
            if let exif = propiedades[kCGImagePropertyExifDictionary] as? [CFString: Any],
               exif[kCGImagePropertyExifDateTimeOriginal] != nil { limpio = false }
            if let tiff = propiedades[kCGImagePropertyTIFFDictionary] as? [CFString: Any],
               tiff[kCGImagePropertyTIFFModel] != nil || tiff[kCGImagePropertyTIFFMake] != nil { limpio = false }
            if salida == nil { salida = CGImageSourceCreateImageAtIndex(origen, 0, nil) }
        }
        if salida == nil, let pdf = archivos.first(where: { $0.pathExtension.lowercased() == "pdf" }),
           let datos = try? Data(contentsOf: pdf), let pagina = try? Self.cargarPDF(datos) {
            salida = pagina.imagen
        }
        let activas = zonas.filter(\.activa)
        var legibles: [ClaseCampo] = []
        var hayLectura = false
        if let salida {
            // Lo que se leía bajo cada zona en el original no debe leerse en la salida.
            let antes = Self.leer(carga.imagen)
            let despues = Self.leer(salida)
            hayLectura = !antes.isEmpty || !despues.isEmpty
            func dentro(_ lineas: [LineaLeida], de zona: ZonaLienzo) -> [String] {
                lineas.filter { linea in
                    let corte = linea.rect.cg.intersection(zona.rect.cg)
                    return !corte.isNull && corte.width * corte.height > 0.6 * linea.rect.ancho * linea.rect.alto
                }
                .map { Self.normalizar($0.texto) }
                .filter { $0.count >= 4 }
            }
            for zona in activas where !zona.mosaico {
                // Se compara en el mismo sitio: un número tapado puede ser parte de otro que sigue a la vista.
                let referencias = dentro(antes, de: zona)
                let ahora = dentro(despues, de: zona)
                let sigue = referencias.contains { referencia in ahora.contains { $0.contains(referencia) || referencia.contains($0) } }
                if sigue, !legibles.contains(zona.campo) { legibles.append(zona.campo) }
            }
        }
        return InformeSalida(metadatosLimpios: limpio, habiaUbicacion: carga.metadatos.ubicacion,
                             camposLegibles: legibles, zonasVerificadas: activas.count,
                             marcaPresente: conMarca ? true : nil, lecturaDisponible: hayLectura)
    }

    func guardarEnFotos(_ archivos: [URL]) async -> Bool {
        let estado = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard estado == .authorized || estado == .limited else { return false }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                for url in archivos where url.pathExtension.lowercased() != "pdf" {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: url, options: nil)
                }
            }
            return true
        } catch {
            return false
        }
    }

    func limpiarTemporales() {
        try? FileManager.default.removeItem(at: Self.carpetaTemporal())
    }

    // MARK: Registro

    func apuntes() async -> [Apunte] { await almacen.todos() }
    func guardar(_ apunte: Apunte) async throws { try await almacen.guardar(apunte) }
    func eliminar(_ id: UUID) async throws { try await almacen.eliminar(id) }
    func borrarTodo() async { await almacen.borrarTodo() }

    func csv() async throws -> URL {
        let filas = await almacen.todos()
        let fecha = ISO8601DateFormatter()
        func campo(_ texto: String) -> String { "\"" + texto.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lineas = ["fecha;destinatario;finalidad;codigo;documento;tapado;formato;borrado_pedido;notas"]
        for a in filas {
            lineas.append([
                fecha.string(from: a.fecha), campo(a.destinatario), campo(a.finalidad), a.codigo,
                a.documento?.rawValue ?? "foto", campo(a.tapado.map(\.rawValue).joined(separator: ",")),
                a.formato.rawValue, a.borradoPedido.map { fecha.string(from: $0) } ?? "", campo(a.notas)
            ].joined(separator: ";"))
        }
        let carpeta = Self.carpetaTemporal().appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let url = carpeta.appendingPathComponent("registro-trasluz.csv")
        try Data(("\u{FEFF}" + lineas.joined(separator: "\r\n") + "\r\n").utf8).write(to: url, options: .atomic)
        return url
    }

    // MARK: Utilidades de imagen

    static func carpetaTemporal() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("trasluz", isDirectory: true)
    }

    static func lienzo(_ tamano: CGSize) -> CGContext? {
        guard tamano.width >= 1, tamano.height >= 1,
              let espacio = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGContext(data: nil, width: Int(tamano.width), height: Int(tamano.height), bitsPerComponent: 8,
                         bytesPerRow: 0, space: espacio, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    }

    /// Redibuja sobre blanco en sRGB de 8 bits (sin alfa).
    static func aplanar(_ imagen: CGImage) -> CGImage? {
        let tamano = CGSize(width: imagen.width, height: imagen.height)
        guard let contexto = lienzo(tamano) else { return nil }
        contexto.setFillColor(UIColor.white.cgColor)
        contexto.fill(CGRect(origin: .zero, size: tamano))
        contexto.draw(imagen, in: CGRect(origin: .zero, size: tamano))
        return contexto.makeImage()
    }

    static func escalar(_ imagen: CGImage, ladoMayor: Int) -> CGImage {
        let mayor = max(imagen.width, imagen.height)
        guard mayor > ladoMayor, ladoMayor > 0 else { return imagen }
        let factor = CGFloat(ladoMayor) / CGFloat(mayor)
        let tamano = CGSize(width: (CGFloat(imagen.width) * factor).rounded(), height: (CGFloat(imagen.height) * factor).rounded())
        guard let contexto = lienzo(tamano) else { return imagen }
        contexto.interpolationQuality = .high
        contexto.draw(imagen, in: CGRect(origin: .zero, size: tamano))
        return contexto.makeImage() ?? imagen
    }

    private static func enGrises(_ imagen: CGImage, ci: CIContext) -> CGImage? {
        let filtro = CIFilter.colorControls()
        filtro.inputImage = CIImage(cgImage: imagen)
        filtro.saturation = 0
        guard let salida = filtro.outputImage else { return nil }
        return ci.createCGImage(salida, from: salida.extent)
    }

    private static func mosaico(_ trozo: CGImage) -> CGImage? {
        // Bloques gruesos: como mucho 6 por lado, así no queda ningún detalle del original.
        let bloques = 6
        let proporcion = CGFloat(trozo.width) / CGFloat(max(trozo.height, 1))
        let tamano = proporcion >= 1
            ? CGSize(width: CGFloat(bloques), height: max(1, (CGFloat(bloques) / proporcion).rounded()))
            : CGSize(width: max(1, (CGFloat(bloques) * proporcion).rounded()), height: CGFloat(bloques))
        guard let contexto = lienzo(tamano) else { return nil }
        contexto.interpolationQuality = .low
        contexto.draw(trozo, in: CGRect(origin: .zero, size: tamano))
        return contexto.makeImage()
    }

    struct LineaLeida { let texto: String; let rect: Rect01 }

    static func leer(_ imagen: CGImage) -> [LineaLeida] {
        let peticion = VNRecognizeTextRequest()
        peticion.recognitionLevel = .accurate
        peticion.usesLanguageCorrection = false
        peticion.recognitionLanguages = ["es-ES", "en-GB"]
        let gestor = VNImageRequestHandler(cgImage: imagen, options: [:])
        guard (try? gestor.perform([peticion])) != nil, let hallados = peticion.results else { return [] }
        return hallados.compactMap { observacion in
            guard let mejor = observacion.topCandidates(1).first else { return nil }
            let caja = observacion.boundingBox
            let rect = Rect01(x: caja.minX, y: 1 - caja.maxY, ancho: caja.width, alto: caja.height)
            return LineaLeida(texto: mejor.string, rect: rect)
        }
    }

    static func caras(_ imagen: CGImage) -> [Rect01] {
        let peticion = VNDetectFaceRectanglesRequest()
        let gestor = VNImageRequestHandler(cgImage: imagen, options: [:])
        guard (try? gestor.perform([peticion])) != nil, let hallados = peticion.results else { return [] }
        return hallados.map { cara in
            let caja = cara.boundingBox.insetBy(dx: -cara.boundingBox.width * 0.25, dy: -cara.boundingBox.height * 0.25)
            return Rect01(x: caja.minX, y: 1 - caja.maxY, ancho: caja.width, alto: caja.height).acotado()
        }
    }

    static func normalizar(_ texto: String) -> String {
        texto.uppercased().filter { $0.isLetter || $0.isNumber || $0 == "<" }
    }
}

/// Registro provisional: un JSON en Application Support, protegido y fuera de la copia de seguridad.
actor AlmacenApuntes {
    private struct Archivo: Codable {
        var v = 1
        var entradas: [Apunte]
    }

    private var cache: [Apunte]?

    private var url: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("registro.json")
    }

    func todos() -> [Apunte] {
        if let cache { return cache }
        var leidos: [Apunte] = []
        if let datos = try? Data(contentsOf: url) {
            let lector = JSONDecoder()
            lector.dateDecodingStrategy = .iso8601
            if let archivo = try? lector.decode(Archivo.self, from: datos) {
                leidos = archivo.entradas
            } else {
                // Archivo dañado: se aparta y se empieza vacío.
                try? FileManager.default.moveItem(at: url, to: url.appendingPathExtension("roto"))
            }
        }
        leidos.sort { $0.fecha > $1.fecha }
        cache = leidos
        return leidos
    }

    func guardar(_ apunte: Apunte) throws {
        var lista = todos()
        if let indice = lista.firstIndex(where: { $0.id == apunte.id }) {
            lista[indice] = apunte
        } else {
            lista.append(apunte)
        }
        try escribir(lista)
    }

    func eliminar(_ id: UUID) throws {
        try escribir(todos().filter { $0.id != id })
    }

    func borrarTodo() {
        cache = []
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.removeItem(at: url.appendingPathExtension("roto"))
    }

    private func escribir(_ lista: [Apunte]) throws {
        let ordenada = lista.sorted { $0.fecha > $1.fecha }
        let carpeta = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let escritor = JSONEncoder()
        escritor.dateEncodingStrategy = .iso8601
        let datos = try escritor.encode(Archivo(v: 1, entradas: ordenada))
        try datos.write(to: url, options: [.atomic, .completeFileProtection])
        var destino = url
        var valores = URLResourceValues()
        valores.isExcludedFromBackup = true
        try? destino.setResourceValues(valores)
        cache = ordenada
    }
}
