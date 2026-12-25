#if canImport(CoreGraphics) && canImport(CoreText)
import CoreGraphics
import CoreText
import Foundation

/// Fuentes que usa el núcleo para dibujar. Courier Prime la registra la app (y la extensión)
/// para todo el proceso; si no está, se usa la del sistema y se sigue.
enum FuentesDibujo {
    /// Tipografía de la marca de agua (DISENO 3).
    static let marca = "CourierPrime-Bold"
    /// Fuentes de iOS para las muestras: están siempre y sus medidas no cambian.
    static let datos = "Menlo-Bold"
    static let mrz = "Menlo-Regular"
    static let rotulo = "Helvetica"
    static let cabecera = "Helvetica-Bold"

    static func fuente(_ nombre: String, tamano: CGFloat) -> CTFont {
        let pedida = CTFontCreateWithName(nombre as CFString, tamano, nil)
        if (CTFontCopyPostScriptName(pedida) as String) == nombre { return pedida }
        return CTFontCreateUIFontForLanguage(.emphasizedSystem, tamano, nil) ?? pedida
    }

    /// Una línea de texto lista para dibujar con el color de relleno del contexto.
    static func linea(_ texto: String, fuente: CTFont) -> CTLine {
        let atributos: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): fuente,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: texto, attributes: atributos))
    }
}

/// Marca de agua (PLAN 7.6): una línea de texto repetida en diagonal por toda la imagen,
/// con relleno blanco y contorno negro para que se lea sobre cualquier fondo.
public enum MotorMarca {
    /// Inclinación de los renglones, en grados (suben hacia la derecha).
    public static let grados = 30.0
    /// Tamaño de letra como fracción del lado menor.
    public static let fraccionLetra = 0.026
    /// Separación entre renglones, en tamaños de letra.
    public static let interlinea = 3.2
    /// Grosor del contorno visible, como fracción del tamaño de letra (DISENO 3).
    public static let contorno = 0.06
    /// Hueco entre dos repeticiones de la línea, en tamaños de letra.
    public static let hueco = 2.0

    public static func aplicar(_ imagen: Imagen, ajustes: AjustesMarca) -> Imagen {
        aplicar(imagen, texto: TextoMarca.linea(ajustes), opacidad: ajustes.intensidad.opacidad)
    }

    /// Dibuja la marca sobre una copia de la imagen. Se pinta después del tachado, así que
    /// cruza también las zonas tapadas.
    public static func aplicar(_ imagen: Imagen, texto: String, opacidad: Double) -> Imagen {
        guard !texto.isEmpty, opacidad > 0 else { return imagen }
        var salida = imagen
        let w = CGFloat(imagen.ancho), h = CGFloat(imagen.alto)
        let tamano = max(CGFloat(Double(imagen.ladoMenor) * fraccionLetra), 6)
        let fuente = FuentesDibujo.fuente(FuentesDibujo.marca, tamano: tamano)
        let linea = FuentesDibujo.linea(texto, fuente: fuente)
        let anchoLinea = CGFloat(CTLineGetTypographicBounds(linea, nil, nil, nil))
        guard anchoLinea > 1 else { return imagen }
        let periodo = anchoLinea + tamano * CGFloat(hueco)
        let paso = tamano * CGFloat(interlinea)
        let radio = (w * w + h * h).squareRoot() / 2 + tamano
        let renglones = Int((radio / paso).rounded(.up))

        salida.dibujar { contexto in
            contexto.setAlpha(CGFloat(opacidad))
            contexto.beginTransparencyLayer(auxiliaryInfo: nil)
            contexto.translateBy(x: w / 2, y: h / 2)
            contexto.rotate(by: CGFloat(grados * Double.pi / 180))
            contexto.textMatrix = .identity
            contexto.setLineJoin(.round)
            contexto.setLineCap(.round)

            func pasada() {
                for k in -renglones...renglones {
                    let y = CGFloat(k) * paso
                    // Renglones alternos desplazados medio periodo.
                    let desfase = (k % 2 == 0) ? 0 : periodo / 2
                    var x = -radio - desfase - periodo
                    while x < radio {
                        contexto.textPosition = CGPoint(x: x, y: y)
                        CTLineDraw(linea, contexto)
                        x += periodo
                    }
                }
            }
            // Primero el contorno negro (el doble de ancho, la mitad queda bajo el relleno)…
            contexto.setTextDrawingMode(.stroke)
            contexto.setStrokeColor(red: 0, green: 0, blue: 0, alpha: 1)
            contexto.setLineWidth(tamano * CGFloat(contorno) * 2)
            pasada()
            // …y encima el relleno blanco.
            contexto.setTextDrawingMode(.fill)
            contexto.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            pasada()
            contexto.endTransparencyLayer()
        }
        return salida
    }
}
#endif
