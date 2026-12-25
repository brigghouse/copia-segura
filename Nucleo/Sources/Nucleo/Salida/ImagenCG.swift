#if canImport(CoreGraphics) && canImport(ImageIO)
import CoreGraphics
import Foundation
import ImageIO

extension Imagen {
    static var espacioSRGB: CGColorSpace {
        CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    }

    /// RGBX de 8 bits: el cuarto byte se ignora.
    static let infoDeMapa: UInt32 = CGImageAlphaInfo.noneSkipLast.rawValue

    /// La imagen como `CGImage` (copia los píxeles). Para pintarla en pantalla.
    public var cgImage: CGImage? {
        guard let proveedor = CGDataProvider(data: Data(pixeles) as CFData) else { return nil }
        return CGImage(
            width: ancho, height: alto, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: ancho * 4,
            space: Imagen.espacioSRGB, bitmapInfo: CGBitmapInfo(rawValue: Imagen.infoDeMapa), provider: proveedor,
            decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Redibuja un `CGImage` en sRGB de 8 bits sobre fondo blanco, limitando el lado mayor.
    /// No aplica ninguna orientación: para archivos usa `Cargador`.
    public init?(cgImage: CGImage, ladoMaximo: Int = 3000) {
        let t = Geometria.tamanoLimitado(ancho: cgImage.width, alto: cgImage.height, ladoMaximo: ladoMaximo)
        guard t.ancho > 0, t.alto > 0 else { return nil }
        var lienzo = Imagen(ancho: t.ancho, alto: t.alto)
        let rect = CGRect(x: 0, y: 0, width: t.ancho, height: t.alto)
        let hecho = lienzo.dibujar { contexto in
            contexto.interpolationQuality = .high
            contexto.draw(cgImage, in: rect)
        }
        guard hecho else { return nil }
        self = lienzo
    }

    /// Abre un contexto de Core Graphics sobre los píxeles (origen abajo a la izquierda, como
    /// es habitual en Core Graphics) y deja el cuarto byte a 255 al terminar.
    @discardableResult
    mutating func dibujar(_ cuerpo: (CGContext) -> Void) -> Bool {
        let w = ancho, h = alto
        let hecho: Bool = pixeles.withUnsafeMutableBytes { bytes -> Bool in
            guard let base = bytes.baseAddress,
                  let contexto = CGContext(
                    data: base, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: Imagen.espacioSRGB, bitmapInfo: Imagen.infoDeMapa) else { return false }
            cuerpo(contexto)
            contexto.flush()
            return true
        }
        guard hecho else { return false }
        pixeles.withUnsafeMutableBufferPointer { p in
            var i = 3
            let n = p.count
            while i < n {
                p[i] = 255
                i += 4
            }
        }
        return true
    }

    /// Reducida para que el lado mayor no pase de `ladoMaximo`. Nunca amplía.
    public func reducida(ladoMaximo: Int) -> Imagen {
        guard ladoMayor > ladoMaximo, ladoMaximo > 0, let cg = cgImage,
              let pequena = Imagen(cgImage: cg, ladoMaximo: ladoMaximo) else { return self }
        return pequena
    }
}

/// Una imagen recién abierta y lo que su archivo decía de ella.
public struct ImagenCargada: Sendable {
    public let imagen: Imagen
    /// Metadatos sensibles que traía el archivo de origen («qué había»).
    public let metadatos: InformeMetadatos

    public init(imagen: Imagen, metadatos: InformeMetadatos) {
        self.imagen = imagen
        self.metadatos = metadatos
    }
}

/// Abre archivos de imagen y PDF (PLAN 6, pasos 1 y 2 de la tubería).
public enum Cargador {
    /// Lado mayor de la imagen de trabajo.
    public static let ladoDeTrabajo = 3000
    /// Resolución a la que se pasa a imagen la primera página de un PDF.
    public static let puntosPorPulgadaPDF = 300.0

    public static func esPDF(_ datos: Data) -> Bool {
        datos.prefix(1024).range(of: Data("%PDF-".utf8)) != nil
    }

    /// Decodifica aplicando la orientación EXIF, pasa a sRGB de 8 bits y limita el tamaño.
    public static func cargar(datos: Data, ladoMaximo: Int = ladoDeTrabajo) throws -> ImagenCargada {
        if esPDF(datos) {
            return ImagenCargada(imagen: try paginaPDF(datos, pagina: 1, ladoMaximo: ladoMaximo), metadatos: .vacio)
        }
        guard let fuente = CGImageSourceCreateWithData(datos as CFData, nil), CGImageSourceGetCount(fuente) > 0 else {
            throw ErrorNucleo.formatoNoReconocido
        }
        let opciones: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: ladoMaximo,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(fuente, 0, opciones as CFDictionary) else {
            throw ErrorNucleo.formatoNoReconocido
        }
        guard let imagen = Imagen(cgImage: cg, ladoMaximo: ladoMaximo) else { throw ErrorNucleo.sinMemoria }
        return ImagenCargada(imagen: imagen, metadatos: LectorMetadatos.leer(fuente: fuente))
    }

    public static func cargar(url: URL, ladoMaximo: Int = ladoDeTrabajo) throws -> ImagenCargada {
        guard let datos = try? Data(contentsOf: url, options: [.mappedIfSafe]) else {
            throw ErrorNucleo.formatoNoReconocido
        }
        return try cargar(datos: datos, ladoMaximo: ladoMaximo)
    }

    /// Número de páginas de un PDF, o 0 si no se puede abrir.
    public static func paginasPDF(_ datos: Data) -> Int {
        guard let proveedor = CGDataProvider(data: datos as CFData), let documento = CGPDFDocument(proveedor) else { return 0 }
        return documento.numberOfPages
    }

    /// Pasa a imagen una página de un PDF (la primera es la 1) sobre fondo blanco.
    public static func paginaPDF(
        _ datos: Data, pagina numero: Int, ladoMaximo: Int = ladoDeTrabajo,
        puntosPorPulgada: Double = puntosPorPulgadaPDF
    ) throws -> Imagen {
        guard let proveedor = CGDataProvider(data: datos as CFData), let documento = CGPDFDocument(proveedor) else {
            throw ErrorNucleo.formatoNoReconocido
        }
        if documento.isEncrypted && !documento.isUnlocked {
            guard documento.unlockWithPassword("") else { throw ErrorNucleo.pdfProtegido }
        }
        guard documento.numberOfPages >= numero, numero >= 1, let pagina = documento.page(at: numero) else {
            throw ErrorNucleo.pdfVacio
        }
        let caja = pagina.getBoxRect(.cropBox)
        let girada = (pagina.rotationAngle / 90) % 2 != 0
        let anchoPuntos = Double(girada ? caja.height : caja.width)
        let altoPuntos = Double(girada ? caja.width : caja.height)
        guard anchoPuntos >= 1, altoPuntos >= 1 else { throw ErrorNucleo.pdfVacio }
        var escala = puntosPorPulgada / 72
        let mayor = max(anchoPuntos, altoPuntos) * escala
        if mayor > Double(ladoMaximo) { escala *= Double(ladoMaximo) / mayor }
        let w = max(Int((anchoPuntos * escala).rounded()), 1)
        let h = max(Int((altoPuntos * escala).rounded()), 1)
        var lienzo = Imagen(ancho: w, alto: h)
        let destino = CGRect(x: 0, y: 0, width: anchoPuntos, height: altoPuntos)
        let hecho = lienzo.dibujar { contexto in
            contexto.interpolationQuality = .high
            contexto.scaleBy(x: CGFloat(w) / CGFloat(anchoPuntos), y: CGFloat(h) / CGFloat(altoPuntos))
            contexto.concatenate(pagina.getDrawingTransform(.cropBox, rect: destino, rotate: 0, preserveAspectRatio: true))
            contexto.drawPDFPage(pagina)
        }
        guard hecho else { throw ErrorNucleo.sinMemoria }
        return lienzo
    }
}

/// Lee los metadatos de un archivo de imagen con ImageIO.
public enum LectorMetadatos {
    public static func leer(datos: Data) -> InformeMetadatos {
        guard let fuente = CGImageSourceCreateWithData(datos as CFData, nil), CGImageSourceGetCount(fuente) > 0 else {
            return .vacio
        }
        return leer(fuente: fuente)
    }

    static func leer(fuente: CGImageSource) -> InformeMetadatos {
        guard let propiedades = CGImageSourceCopyPropertiesAtIndex(fuente, 0, nil) as? [String: Any] else {
            return .vacio
        }
        return Metadatos.analizar(propiedades)
    }

    /// Propiedades en bruto, para depurar y para las pruebas.
    public static func propiedades(datos: Data) -> [String: Any] {
        guard let fuente = CGImageSourceCreateWithData(datos as CFData, nil), CGImageSourceGetCount(fuente) > 0 else {
            return [:]
        }
        return (CGImageSourceCopyPropertiesAtIndex(fuente, 0, nil) as? [String: Any]) ?? [:]
    }

    /// Número de imágenes que contiene el archivo (debe ser 1 en una exportación).
    public static func numeroDeImagenes(datos: Data) -> Int {
        guard let fuente = CGImageSourceCreateWithData(datos as CFData, nil) else { return 0 }
        return CGImageSourceGetCount(fuente)
    }
}

/// Codifica la salida (PLAN 6, paso 8). Siempre a partir de los píxeles ya tapados; no se
/// pasa ningún diccionario de propiedades, así que el archivo no hereda metadatos.
public enum Exportador {
    public static let calidadJPEG = 0.85
    /// Resolución con la que se calcula el tamaño de página del PDF.
    public static let puntosPorPulgadaPDF = 200.0

    public static func jpeg(_ imagen: Imagen, calidad: Double = calidadJPEG) throws -> Data {
        guard let cg = imagen.cgImage else { throw ErrorNucleo.sinMemoria }
        let datos = NSMutableData()
        guard let destino = CGImageDestinationCreateWithData(datos as CFMutableData, "public.jpeg" as CFString, 1, nil) else {
            throw ErrorNucleo.codificacion
        }
        let opciones: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: calidad]
        CGImageDestinationAddImage(destino, cg, opciones as CFDictionary)
        guard CGImageDestinationFinalize(destino) else { throw ErrorNucleo.codificacion }
        return datos as Data
    }

    /// Tamaño de la página de PDF para una imagen, en puntos.
    public static func tamanoPagina(_ imagen: Imagen) -> CGSize {
        let f = 72 / puntosPorPulgadaPDF
        return CGSize(width: Double(imagen.ancho) * f, height: Double(imagen.alto) * f)
    }

    /// PDF con una página por imagen. Cada página es solo el mapa de bits ya aplanado
    /// (codificado en JPEG): no hay texto ni vectores por encima.
    public static func pdf(paginas: [Imagen], calidad: Double = calidadJPEG) throws -> Data {
        guard !paginas.isEmpty else { throw ErrorNucleo.nadaQueExportar }
        let datos = NSMutableData()
        guard let consumidor = CGDataConsumer(data: datos as CFMutableData) else { throw ErrorNucleo.codificacion }
        var primera = CGRect(origin: .zero, size: tamanoPagina(paginas[0]))
        guard let contexto = CGContext(consumer: consumidor, mediaBox: &primera, nil) else {
            throw ErrorNucleo.codificacion
        }
        for pagina in paginas {
            let comprimida = try jpeg(pagina, calidad: calidad)
            guard let proveedor = CGDataProvider(data: comprimida as CFData),
                  let cg = CGImage(jpegDataProviderSource: proveedor, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else {
                throw ErrorNucleo.codificacion
            }
            var caja = CGRect(origin: .zero, size: tamanoPagina(pagina))
            contexto.beginPage(mediaBox: &caja)
            contexto.draw(cg, in: caja)
            contexto.endPage()
        }
        contexto.closePDF()
        return Metadatos.sinFirmaDelPDF(datos as Data)
    }

    /// Escribe los datos en una carpeta temporal del flujo.
    public static func escribir(_ datos: Data, nombre: String, en carpeta: URL) throws -> URL {
        let url = carpeta.appendingPathComponent(nombre)
        do {
            try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
            #if os(iOS)
            try datos.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
            #else
            try datos.write(to: url, options: [.atomic])
            #endif
        } catch {
            throw ErrorNucleo.escritura
        }
        return url
    }
}

/// Mira por dentro un PDF exportado: cuántas imágenes y cuántas fuentes declara cada página.
public enum InspectorPDF {
    public struct Pagina: Equatable, Sendable {
        public var imagenes: Int
        public var fuentes: Int
    }

    public static func paginas(_ datos: Data) -> [Pagina] {
        guard let proveedor = CGDataProvider(data: datos as CFData), let documento = CGPDFDocument(proveedor) else { return [] }
        var resultado: [Pagina] = []
        guard documento.numberOfPages >= 1 else { return [] }
        for numero in 1...documento.numberOfPages {
            guard let pagina = documento.page(at: numero), let diccionario = pagina.dictionary else { continue }
            var recursos: CGPDFDictionaryRef?
            var nodo: CGPDFDictionaryRef? = diccionario
            // Los recursos pueden heredarse del nodo padre.
            var saltos = 0
            while let actual = nodo, recursos == nil, saltos < 8 {
                var encontrados: CGPDFDictionaryRef?
                if CGPDFDictionaryGetDictionary(actual, "Resources", &encontrados) {
                    recursos = encontrados
                } else {
                    var padre: CGPDFDictionaryRef?
                    nodo = CGPDFDictionaryGetDictionary(actual, "Parent", &padre) ? padre : nil
                }
                saltos += 1
            }
            var imagenes = 0, fuentes = 0
            if let recursos {
                var objetos: CGPDFDictionaryRef?
                if CGPDFDictionaryGetDictionary(recursos, "XObject", &objetos), let objetos {
                    imagenes = CGPDFDictionaryGetCount(objetos)
                }
                var tipos: CGPDFDictionaryRef?
                if CGPDFDictionaryGetDictionary(recursos, "Font", &tipos), let tipos {
                    fuentes = CGPDFDictionaryGetCount(tipos)
                }
            }
            resultado.append(Pagina(imagenes: imagenes, fuentes: fuentes))
        }
        return resultado
    }
}
#endif
