import Foundation

/// Lo que se ha encontrado en una imagen. Vive solo en memoria mientras dura el flujo.
public struct Deteccion: Equatable, Sendable {
    public var textos: [TextoDetectado]
    public var caras: [RectNorm]
    public var codigos: [RectNorm]
    /// `false` si el reconocimiento de texto no pudo ejecutarse.
    public var lecturaDisponible: Bool

    public init(textos: [TextoDetectado] = [], caras: [RectNorm] = [], codigos: [RectNorm] = [], lecturaDisponible: Bool = true) {
        self.textos = textos
        self.caras = caras
        self.codigos = codigos
        self.lecturaDisponible = lecturaDisponible
    }

    public static let vacia = Deteccion()
    public static let fallida = Deteccion(lecturaDisponible: false)

    public var sinNada: Bool { textos.isEmpty && caras.isEmpty && codigos.isEmpty }
}

/// Qué buscar. La comprobación de la salida solo necesita el texto.
public struct OpcionesDeteccion: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let texto = OpcionesDeteccion(rawValue: 1)
    public static let caras = OpcionesDeteccion(rawValue: 2)
    public static let codigos = OpcionesDeteccion(rawValue: 4)
    public static let todo: OpcionesDeteccion = [.texto, .caras, .codigos]
}

/// Detector de texto, caras, códigos y esquinas. `DetectorVision` es el real;
/// `DetectorSimulado` sirve para pruebas.
public protocol Detector: Sendable {
    func detectar(en imagen: Imagen, opciones: OpcionesDeteccion) async throws -> Deteccion
    func esquinas(en imagen: Imagen) async throws -> Cuadrilatero?
}

/// Detector de pruebas: devuelve una detección fija. Con `soloVisible`, solo «lee» los
/// textos, caras y códigos que no están tapados en la imagen que recibe, de modo que sirve
/// también para probar la comprobación de la salida.
public struct DetectorSimulado: Detector {
    public var deteccion: Deteccion
    public var cuadrilatero: Cuadrilatero?
    public var soloVisible: Bool

    public init(deteccion: Deteccion = .vacia, esquinas: Cuadrilatero? = nil, soloVisible: Bool = true) {
        self.deteccion = deteccion
        self.cuadrilatero = esquinas
        self.soloVisible = soloVisible
    }

    public func detectar(en imagen: Imagen, opciones: OpcionesDeteccion) async throws -> Deteccion {
        var resultado = Deteccion(lecturaDisponible: deteccion.lecturaDisponible)
        if opciones.contains(.texto) {
            resultado.textos = deteccion.textos.filter { !soloVisible || !Self.tapado($0.rect, en: imagen) }
        }
        if opciones.contains(.caras) {
            resultado.caras = deteccion.caras.filter { !soloVisible || !Self.tapado($0, en: imagen) }
        }
        if opciones.contains(.codigos) {
            resultado.codigos = deteccion.codigos.filter { !soloVisible || !Self.tapado($0, en: imagen) }
        }
        return resultado
    }

    public func esquinas(en imagen: Imagen) async throws -> Cuadrilatero? { cuadrilatero }

    /// Una zona cuenta como tapada si al menos el 60 % de sus píxeles son casi negros.
    public static func tapado(_ rect: RectNorm, en imagen: Imagen) -> Bool {
        Pixeles.fraccionOscura(en: imagen, caja: rect.cajaPixeles(ancho: imagen.ancho, alto: imagen.alto), umbral: 24) >= 0.6
    }
}

/// Medidas sobre píxeles que comparten el comprobador, el detector simulado y las pruebas.
public enum Pixeles {
    /// Fracción de píxeles de la caja cuyos tres canales son menores o iguales que `umbral`.
    public static func fraccionOscura(en imagen: Imagen, caja: CajaPixeles, umbral: UInt8) -> Double {
        guard !caja.vacia else { return 0 }
        var oscuros = 0
        let w = imagen.ancho
        imagen.pixeles.withUnsafeBufferPointer { p in
            for y in caja.y0..<caja.y1 {
                var i = (y * w + caja.x0) * 4
                for _ in caja.x0..<caja.x1 {
                    if p[i] <= umbral && p[i + 1] <= umbral && p[i + 2] <= umbral { oscuros += 1 }
                    i += 4
                }
            }
        }
        return Double(oscuros) / Double(caja.ancho * caja.alto)
    }

    /// Valor máximo de cualquier canal y varianza de la luminancia dentro de la caja.
    public static func maximoYVarianza(en imagen: Imagen, caja: CajaPixeles) -> (maximo: Int, varianza: Double) {
        guard !caja.vacia else { return (0, 0) }
        var maximo = 0
        var suma = 0.0, suma2 = 0.0
        let w = imagen.ancho
        imagen.pixeles.withUnsafeBufferPointer { p in
            for y in caja.y0..<caja.y1 {
                var i = (y * w + caja.x0) * 4
                for _ in caja.x0..<caja.x1 {
                    let r = Int(p[i]), g = Int(p[i + 1]), b = Int(p[i + 2])
                    maximo = max(maximo, r, g, b)
                    let l = Double(r + g + b) / 3
                    suma += l
                    suma2 += l * l
                    i += 4
                }
            }
        }
        let n = Double(caja.ancho * caja.alto)
        let media = suma / n
        return (maximo, max(suma2 / n - media * media, 0))
    }

    /// Diferencia máxima entre canales de un mismo píxel (0 = gris puro) dentro de la caja.
    public static func cromaMaxima(en imagen: Imagen, caja: CajaPixeles) -> Int {
        guard !caja.vacia else { return 0 }
        var maxima = 0
        let w = imagen.ancho
        imagen.pixeles.withUnsafeBufferPointer { p in
            for y in caja.y0..<caja.y1 {
                var i = (y * w + caja.x0) * 4
                for _ in caja.x0..<caja.x1 {
                    let r = Int(p[i]), g = Int(p[i + 1]), b = Int(p[i + 2])
                    maxima = max(maxima, max(r, g, b) - min(r, g, b))
                    i += 4
                }
            }
        }
        return maxima
    }

    /// Por cada celda de una rejilla `lado × lado`, fracción de píxeles en los que las dos
    /// imágenes difieren en más de `umbral` en algún canal. Las imágenes deben medir lo mismo.
    public static func diferenciaPorCeldas(_ a: Imagen, _ b: Imagen, lado: Int = 6, umbral: Int = 0) -> [Double] {
        guard a.ancho == b.ancho, a.alto == b.alto, lado > 0 else { return [] }
        var distintos = [Int](repeating: 0, count: lado * lado)
        var totales = [Int](repeating: 0, count: lado * lado)
        let w = a.ancho, h = a.alto
        a.pixeles.withUnsafeBufferPointer { pa in
            b.pixeles.withUnsafeBufferPointer { pb in
                for y in 0..<h {
                    let fila = min(y * lado / h, lado - 1)
                    for x in 0..<w {
                        let celda = fila * lado + min(x * lado / w, lado - 1)
                        let i = (y * w + x) * 4
                        totales[celda] += 1
                        let d = max(
                            abs(Int(pa[i]) - Int(pb[i])), abs(Int(pa[i + 1]) - Int(pb[i + 1])),
                            abs(Int(pa[i + 2]) - Int(pb[i + 2])))
                        if d > umbral { distintos[celda] += 1 }
                    }
                }
            }
        }
        return zip(distintos, totales).map { $1 == 0 ? 0 : Double($0) / Double($1) }
    }
}
