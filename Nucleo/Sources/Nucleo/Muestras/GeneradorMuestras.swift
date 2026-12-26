#if canImport(CoreGraphics) && canImport(ImageIO)
import CoreGraphics
import Foundation
import ImageIO

/// Abre las muestras que viajan en el paquete. Las maqueta `Herramientas/muestras/generar.py`:
/// documentos ficticios, sin escudos, banderas ni diseños oficiales, con MUESTRA / SPECIMEN
/// impreso y cada campo dentro del rectángulo que le da la plantilla de su tipo.
public enum GeneradorMuestras {
    /// Ancho de las tarjetas, en píxeles.
    public static let anchoTarjeta = 1600

    public static func generar(_ muestra: Muestra, variante: VarianteMuestra = .plana) -> MuestraGenerada {
        let campos = VerdadMuestras.campos(muestra)
        let plana = MuestraGenerada(
            imagen: imagen(muestra) ?? Imagen(ancho: anchoTarjeta, alto: 1009, r: 255, g: 255, b: 255),
            campos: campos, esquinas: .completo, tipo: muestra.tipo,
            caras: campos.filter { $0.categoria == .cara }.map { $0.rect })
        guard variante == .enMesa, muestra != .foto else { return plana }
        return sobreLaMesa(plana)
    }

    private static func imagen(_ muestra: Muestra) -> Imagen? {
        guard let url = Bundle.module.url(forResource: muestra.recurso, withExtension: "jpg"),
              let datos = try? Data(contentsOf: url) else { return nil }
        return try? Cargador.cargar(datos: datos, ladoMaximo: anchoTarjeta).imagen
    }

    /// JPEG de la foto de prueba con ubicación, fecha y modelo de cámara inventados, para
    /// probar que la salida no los conserva.
    public static func fotoConExif() -> Data {
        conExif(generar(.foto).imagen)
    }

    /// Codifica una imagen en JPEG añadiéndole metadatos inventados (GPS, fecha, aparato).
    public static func conExif(_ imagen: Imagen, orientacion: Int = 1) -> Data {
        guard let cg = imagen.cgImage else { return Data() }
        let datos = NSMutableData()
        guard let destino = CGImageDestinationCreateWithData(datos as CFMutableData, "public.jpeg" as CFString, 1, nil) else {
            return Data()
        }
        let propiedades: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.9,
            kCGImagePropertyOrientation: orientacion,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 0.5, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 0.5, kCGImagePropertyGPSLongitudeRef: "E"
            ] as [CFString: Any],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:12:24 10:00:00",
                kCGImagePropertyExifLensModel: "Objetivo de muestra"
            ] as [CFString: Any],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "Trasluz", kCGImagePropertyTIFFModel: "Camara de muestra"
            ] as [CFString: Any]
        ]
        CGImageDestinationAddImage(destino, cg, propiedades as CFDictionary)
        guard CGImageDestinationFinalize(destino) else { return Data() }
        return datos as Data
    }

    // MARK: Variante sobre la mesa

    /// Esquinas de la tarjeta en la escena: girada 8° y con el lado superior algo más corto.
    static func esquinasEnMesa(proporcion: Double, lienzo: (ancho: Double, alto: Double)) -> Cuadrilatero {
        let anchoTarjeta = lienzo.ancho * 0.62
        let altoTarjeta = anchoTarjeta / proporcion
        let cx = lienzo.ancho / 2, cy = lienzo.alto / 2
        let angulo = 8.0 * Double.pi / 180
        func esquina(_ dx: Double, _ dy: Double, estrechar: Double) -> PuntoNorm {
            let x = dx * anchoTarjeta / 2 * estrechar, y = dy * altoTarjeta / 2
            let gx = x * cos(angulo) - y * sin(angulo), gy = x * sin(angulo) + y * cos(angulo)
            return PuntoNorm(x: (cx + gx) / lienzo.ancho, y: (cy + gy) / lienzo.alto)
        }
        return Cuadrilatero(
            supIzq: esquina(-1, -1, estrechar: 0.93), supDer: esquina(1, -1, estrechar: 0.93),
            infDer: esquina(1, 1, estrechar: 1), infIzq: esquina(-1, 1, estrechar: 1))
    }

    static func sobreLaMesa(_ plana: MuestraGenerada) -> MuestraGenerada {
        let w = 2000, h = 1500
        var mesa = Imagen(ancho: w, alto: h, r: 124, g: 96, b: 70)
        // Vetas de la mesa, para que no sea un fondo liso.
        var y = 0
        var n = 0
        while y < h {
            let tono = UInt8(116 + (n * 7) % 14)
            mesa.rellenar(CajaPixeles(x0: 0, y0: y, x1: w, y1: min(y + 6, h)), r: tono, g: tono - 26, b: tono - 50)
            y += 37
            n += 1
        }
        let esquinas = esquinasEnMesa(proporcion: plana.imagen.proporcion, lienzo: (Double(w), Double(h)))
        let escena = plana.imagen.proyectada(sobre: mesa, esquinas: esquinas)
        return MuestraGenerada(imagen: escena, campos: plana.campos, esquinas: esquinas, tipo: plana.tipo, caras: plana.caras)
    }
}
#endif
