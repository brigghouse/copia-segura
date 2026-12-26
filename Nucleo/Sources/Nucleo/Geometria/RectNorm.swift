import Foundation

/// Punto normalizado (0...1), origen arriba a la izquierda.
public struct PuntoNorm: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    /// Desde un punto normalizado de Vision (origen abajo a la izquierda).
    public init(vision p: CGPoint) {
        self.init(x: Double(p.x), y: 1 - Double(p.y))
    }

    public var vision: CGPoint { CGPoint(x: x, y: 1 - y) }

    public var recortado: PuntoNorm {
        PuntoNorm(x: min(max(x, 0), 1), y: min(max(y, 0), 1))
    }

    /// A puntos de pantalla, dado el marco en el que se pinta la imagen.
    public func enVista(marco: CGRect) -> CGPoint {
        CGPoint(x: marco.minX + CGFloat(x) * marco.width, y: marco.minY + CGFloat(y) * marco.height)
    }

    /// Desde puntos de pantalla.
    public init(vista p: CGPoint, marco: CGRect) {
        guard marco.width > 0, marco.height > 0 else {
            self.init(x: 0, y: 0)
            return
        }
        self.init(x: Double((p.x - marco.minX) / marco.width), y: Double((p.y - marco.minY) / marco.height))
    }
}

/// Rectángulo normalizado (0...1) respecto a la imagen enderezada, origen arriba a la izquierda.
public struct RectNorm: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var ancho: Double
    public var alto: Double

    public init(x: Double, y: Double, ancho: Double, alto: Double) {
        self.x = x
        self.y = y
        self.ancho = ancho
        self.alto = alto
    }

    public static let completo = RectNorm(x: 0, y: 0, ancho: 1, alto: 1)
    public static let nulo = RectNorm(x: 0, y: 0, ancho: 0, alto: 0)

    public var maxX: Double { x + ancho }
    public var maxY: Double { y + alto }
    public var centro: PuntoNorm { PuntoNorm(x: x + ancho / 2, y: y + alto / 2) }
    public var area: Double { max(ancho, 0) * max(alto, 0) }
    public var vacio: Bool { ancho <= 0 || alto <= 0 }

    /// ¿Está entero dentro de 0...1 (con tolerancia de redondeo)?
    public var dentroDeLaImagen: Bool {
        let e = 1e-9
        return x >= -e && y >= -e && maxX <= 1 + e && maxY <= 1 + e && ancho >= 0 && alto >= 0
    }

    /// El mismo rectángulo limitado a 0...1.
    public var recortado: RectNorm {
        let x0 = min(max(x, 0), 1)
        let y0 = min(max(y, 0), 1)
        let x1 = min(max(maxX, 0), 1)
        let y1 = min(max(maxY, 0), 1)
        return RectNorm(x: x0, y: y0, ancho: max(x1 - x0, 0), alto: max(y1 - y0, 0))
    }

    /// El menor rectángulo que contiene a los dos. Un rectángulo vacío no cuenta.
    public func union(_ otro: RectNorm) -> RectNorm {
        if vacio { return otro }
        if otro.vacio { return self }
        let x0 = min(x, otro.x)
        let y0 = min(y, otro.y)
        let x1 = max(maxX, otro.maxX)
        let y1 = max(maxY, otro.maxY)
        return RectNorm(x: x0, y: y0, ancho: x1 - x0, alto: y1 - y0)
    }

    /// La parte común, o `nil` si no se tocan.
    public func interseccion(_ otro: RectNorm) -> RectNorm? {
        let x0 = max(x, otro.x)
        let y0 = max(y, otro.y)
        let x1 = min(maxX, otro.maxX)
        let y1 = min(maxY, otro.maxY)
        guard x1 > x0, y1 > y0 else { return nil }
        return RectNorm(x: x0, y: y0, ancho: x1 - x0, alto: y1 - y0)
    }

    public func contiene(_ p: PuntoNorm) -> Bool {
        p.x >= x && p.x <= maxX && p.y >= y && p.y <= maxY
    }

    public func contiene(_ otro: RectNorm) -> Bool {
        let e = 1e-9
        return otro.x >= x - e && otro.y >= y - e && otro.maxX <= maxX + e && otro.maxY <= maxY + e
    }

    /// Ampliado `margen` unidades normalizadas por cada lado (sin recortar).
    public func ampliado(margen: Double) -> RectNorm {
        RectNorm(x: x - margen, y: y - margen, ancho: max(ancho + 2 * margen, 0), alto: max(alto + 2 * margen, 0))
    }

    /// Ampliado por cada lado una fracción de su propio tamaño (0,25 = un 25 % por lado).
    public func ampliado(fraccion: Double) -> RectNorm {
        let dx = ancho * fraccion
        let dy = alto * fraccion
        return RectNorm(x: x - dx, y: y - dy, ancho: max(ancho + 2 * dx, 0), alto: max(alto + 2 * dy, 0))
    }

    // MARK: Vision (normalizado, origen abajo a la izquierda)

    public init(vision r: CGRect) {
        self.init(
            x: Double(r.origin.x), y: 1 - Double(r.origin.y) - Double(r.size.height),
            ancho: Double(r.size.width), alto: Double(r.size.height))
    }

    public var vision: CGRect {
        CGRect(x: x, y: 1 - y - alto, width: ancho, height: alto)
    }

    // MARK: Píxeles de imagen (origen arriba a la izquierda)

    public init(pixeles r: CGRect, en tamano: CGSize) {
        guard tamano.width > 0, tamano.height > 0 else {
            self = .nulo
            return
        }
        self.init(
            x: Double(r.origin.x / tamano.width), y: Double(r.origin.y / tamano.height),
            ancho: Double(r.size.width / tamano.width), alto: Double(r.size.height / tamano.height))
    }

    public func enPixeles(_ tamano: CGSize) -> CGRect {
        CGRect(
            x: CGFloat(x) * tamano.width, y: CGFloat(y) * tamano.height,
            width: CGFloat(ancho) * tamano.width, height: CGFloat(alto) * tamano.height)
    }

    /// Caja de píxeles enteros que cubre el rectángulo entero (redondeo hacia fuera), recortada
    /// a la imagen. `x1` e `y1` son exclusivos. Si no cubre nada, `x1 <= x0` o `y1 <= y0`.
    public func cajaPixeles(ancho anchoImagen: Int, alto altoImagen: Int) -> CajaPixeles {
        let r = recortado
        guard !r.vacio, anchoImagen > 0, altoImagen > 0 else { return CajaPixeles(x0: 0, y0: 0, x1: 0, y1: 0) }
        let e = 1e-9
        let x0 = Int((r.x * Double(anchoImagen) + e).rounded(.down))
        let y0 = Int((r.y * Double(altoImagen) + e).rounded(.down))
        let x1 = Int((r.maxX * Double(anchoImagen) - e).rounded(.up))
        let y1 = Int((r.maxY * Double(altoImagen) - e).rounded(.up))
        return CajaPixeles(
            x0: min(max(x0, 0), anchoImagen), y0: min(max(y0, 0), altoImagen),
            x1: min(max(x1, 0), anchoImagen), y1: min(max(y1, 0), altoImagen))
    }

    // MARK: Vista (puntos de pantalla)

    public func enVista(marco: CGRect) -> CGRect {
        CGRect(
            x: marco.minX + CGFloat(x) * marco.width, y: marco.minY + CGFloat(y) * marco.height,
            width: CGFloat(ancho) * marco.width, height: CGFloat(alto) * marco.height)
    }

    public init(vista r: CGRect, marco: CGRect) {
        guard marco.width > 0, marco.height > 0 else {
            self = .nulo
            return
        }
        self.init(
            x: Double((r.minX - marco.minX) / marco.width), y: Double((r.minY - marco.minY) / marco.height),
            ancho: Double(r.width / marco.width), alto: Double(r.height / marco.height))
    }

    // MARK: Orientación EXIF

    /// Pasa un rectángulo de la imagen tal como está guardada a la imagen ya orientada
    /// (como se ve), según la orientación EXIF 1...8.
    public func orientado(exif: Int) -> RectNorm {
        let a = Orientacion.aplicar(PuntoNorm(x: x, y: y), exif: exif)
        let b = Orientacion.aplicar(PuntoNorm(x: maxX, y: maxY), exif: exif)
        return RectNorm(x: min(a.x, b.x), y: min(a.y, b.y), ancho: abs(a.x - b.x), alto: abs(a.y - b.y))
    }

    /// Inversa de `orientado(exif:)`.
    public func sinOrientar(exif: Int) -> RectNorm {
        let a = Orientacion.deshacer(PuntoNorm(x: x, y: y), exif: exif)
        let b = Orientacion.deshacer(PuntoNorm(x: maxX, y: maxY), exif: exif)
        return RectNorm(x: min(a.x, b.x), y: min(a.y, b.y), ancho: abs(a.x - b.x), alto: abs(a.y - b.y))
    }
}

/// Caja de píxeles enteros; `x1` e `y1` exclusivos.
public struct CajaPixeles: Hashable, Sendable {
    public var x0: Int
    public var y0: Int
    public var x1: Int
    public var y1: Int

    public init(x0: Int, y0: Int, x1: Int, y1: Int) {
        self.x0 = x0
        self.y0 = y0
        self.x1 = x1
        self.y1 = y1
    }

    public var ancho: Int { max(x1 - x0, 0) }
    public var alto: Int { max(y1 - y0, 0) }
    public var vacia: Bool { ancho == 0 || alto == 0 }

    /// Encogida `n` píxeles por cada lado.
    public func encogida(_ n: Int) -> CajaPixeles {
        CajaPixeles(x0: x0 + n, y0: y0 + n, x1: x1 - n, y1: y1 - n)
    }
}

/// Orientaciones EXIF (1...8) sobre puntos normalizados.
public enum Orientacion {
    /// De coordenadas de la imagen guardada a coordenadas de la imagen orientada.
    public static func aplicar(_ p: PuntoNorm, exif: Int) -> PuntoNorm {
        switch exif {
        case 2: return PuntoNorm(x: 1 - p.x, y: p.y)
        case 3: return PuntoNorm(x: 1 - p.x, y: 1 - p.y)
        case 4: return PuntoNorm(x: p.x, y: 1 - p.y)
        case 5: return PuntoNorm(x: p.y, y: p.x)
        case 6: return PuntoNorm(x: 1 - p.y, y: p.x)
        case 7: return PuntoNorm(x: 1 - p.y, y: 1 - p.x)
        case 8: return PuntoNorm(x: p.y, y: 1 - p.x)
        default: return p
        }
    }

    /// Inversa de `aplicar`.
    public static func deshacer(_ p: PuntoNorm, exif: Int) -> PuntoNorm {
        switch exif {
        case 2: return PuntoNorm(x: 1 - p.x, y: p.y)
        case 3: return PuntoNorm(x: 1 - p.x, y: 1 - p.y)
        case 4: return PuntoNorm(x: p.x, y: 1 - p.y)
        case 5: return PuntoNorm(x: p.y, y: p.x)
        case 6: return PuntoNorm(x: p.y, y: 1 - p.x)
        case 7: return PuntoNorm(x: 1 - p.y, y: 1 - p.x)
        case 8: return PuntoNorm(x: 1 - p.y, y: p.x)
        default: return p
        }
    }

    /// ¿Intercambia ancho y alto?
    public static func giraUnCuarto(exif: Int) -> Bool { (5...8).contains(exif) }
}

/// Cuatro esquinas de un documento en la foto, normalizadas, origen arriba a la izquierda.
public struct Cuadrilatero: Codable, Hashable, Sendable {
    public var supIzq: PuntoNorm
    public var supDer: PuntoNorm
    public var infDer: PuntoNorm
    public var infIzq: PuntoNorm

    public init(supIzq: PuntoNorm, supDer: PuntoNorm, infDer: PuntoNorm, infIzq: PuntoNorm) {
        self.supIzq = supIzq
        self.supDer = supDer
        self.infDer = infDer
        self.infIzq = infIzq
    }

    /// Marco rectangular a `margen` del borde (el de P3 cuando no se detectan esquinas).
    public static func marco(margen: Double = 0.05) -> Cuadrilatero {
        Cuadrilatero(
            supIzq: PuntoNorm(x: margen, y: margen), supDer: PuntoNorm(x: 1 - margen, y: margen),
            infDer: PuntoNorm(x: 1 - margen, y: 1 - margen), infIzq: PuntoNorm(x: margen, y: 1 - margen))
    }

    public static let completo = Cuadrilatero.marco(margen: 0)

    public var puntos: [PuntoNorm] { [supIzq, supDer, infDer, infIzq] }

    public var recortado: Cuadrilatero {
        Cuadrilatero(supIzq: supIzq.recortado, supDer: supDer.recortado, infDer: infDer.recortado, infIzq: infIzq.recortado)
    }

    /// Fracción de la imagen que ocupa (fórmula del área de Gauss).
    public var superficie: Double {
        let p = [supIzq, supDer, infDer, infIzq]
        var suma = 0.0
        for i in 0..<4 {
            let a = p[i], b = p[(i + 1) % 4]
            suma += a.x * b.y - b.x * a.y
        }
        return abs(suma) / 2
    }

    /// ¿Puede ser el borde de una tarjeta dentro de una foto? Vision a veces devuelve la foto
    /// entera; eso solo vale si la propia foto ya tiene forma de tarjeta (un escaneo recortado).
    public func esBordeCreible(proporcionDeLaImagen: Double) -> Bool {
        guard valido else { return false }
        return superficie < 0.92 || abs(proporcionDeLaImagen / 1.586 - 1) <= 0.05
    }

    /// ¿Es convexo y con área apreciable? Si no, no se puede enderezar con él.
    public var valido: Bool {
        let p = puntos
        var signo = 0.0
        var area = 0.0
        for i in 0..<4 {
            let a = p[i], b = p[(i + 1) % 4], c = p[(i + 2) % 4]
            let cruz = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
            if abs(cruz) < 1e-9 { return false }
            if signo == 0 { signo = cruz } else if (cruz > 0) != (signo > 0) { return false }
            area += a.x * b.y - b.x * a.y
        }
        return abs(area) / 2 > 1e-4
    }
}

public enum Geometria {
    /// Marco en el que queda una imagen ajustada («aspect fit») y centrada en un contenedor.
    public static func marcoAjustado(imagen: CGSize, en contenedor: CGSize) -> CGRect {
        guard imagen.width > 0, imagen.height > 0, contenedor.width > 0, contenedor.height > 0 else { return .zero }
        let escala = min(contenedor.width / imagen.width, contenedor.height / imagen.height)
        let w = imagen.width * escala
        let h = imagen.height * escala
        return CGRect(x: (contenedor.width - w) / 2, y: (contenedor.height - h) / 2, width: w, height: h)
    }

    /// Tamaño tras limitar el lado mayor, sin ampliar nunca.
    public static func tamanoLimitado(ancho: Int, alto: Int, ladoMaximo: Int) -> (ancho: Int, alto: Int) {
        let mayor = max(ancho, alto)
        guard mayor > ladoMaximo, ladoMaximo > 0 else { return (ancho, alto) }
        let f = Double(ladoMaximo) / Double(mayor)
        return (max(Int((Double(ancho) * f).rounded()), 1), max(Int((Double(alto) * f).rounded()), 1))
    }
}

/// Transformación proyectiva 3 × 3 entre dos planos.
public struct Homografia: Hashable, Sendable {
    /// Coeficientes por filas: [a b c; d e f; g h 1].
    public var m: [Double]

    public init(m: [Double]) {
        precondition(m.count == 9)
        self.m = m
    }

    public static let identidad = Homografia(m: [1, 0, 0, 0, 1, 0, 0, 0, 1])

    /// La homografía que lleva cada `origen[i]` a `destino[i]` (cuatro puntos). `nil` si es degenerada.
    public init?(origen: [PuntoNorm], destino: [PuntoNorm]) {
        guard origen.count == 4, destino.count == 4 else { return nil }
        var a = [[Double]](repeating: [Double](repeating: 0, count: 9), count: 8)
        for i in 0..<4 {
            let x = origen[i].x, y = origen[i].y, u = destino[i].x, v = destino[i].y
            a[2 * i] = [x, y, 1, 0, 0, 0, -u * x, -u * y, u]
            a[2 * i + 1] = [0, 0, 0, x, y, 1, -v * x, -v * y, v]
        }
        // Eliminación de Gauss con pivote parcial sobre la matriz ampliada 8 × 9.
        for col in 0..<8 {
            var pivote = col
            for fila in (col + 1)..<8 where abs(a[fila][col]) > abs(a[pivote][col]) { pivote = fila }
            guard abs(a[pivote][col]) > 1e-12 else { return nil }
            a.swapAt(col, pivote)
            let d = a[col][col]
            for k in col..<9 { a[col][k] /= d }
            for fila in 0..<8 where fila != col {
                let f = a[fila][col]
                if f != 0 {
                    for k in col..<9 { a[fila][k] -= f * a[col][k] }
                }
            }
        }
        self.m = [a[0][8], a[1][8], a[2][8], a[3][8], a[4][8], a[5][8], a[6][8], a[7][8], 1]
    }

    /// Lleva el cuadrado unidad (0,0)-(1,0)-(1,1)-(0,1) a las esquinas del cuadrilátero.
    public init?(unidadA q: Cuadrilatero) {
        self.init(
            origen: [PuntoNorm(x: 0, y: 0), PuntoNorm(x: 1, y: 0), PuntoNorm(x: 1, y: 1), PuntoNorm(x: 0, y: 1)],
            destino: q.puntos)
    }

    public func aplicar(_ p: PuntoNorm) -> PuntoNorm {
        let w = m[6] * p.x + m[7] * p.y + m[8]
        guard abs(w) > 1e-15 else { return p }
        return PuntoNorm(x: (m[0] * p.x + m[1] * p.y + m[2]) / w, y: (m[3] * p.x + m[4] * p.y + m[5]) / w)
    }

    public var inversa: Homografia? {
        let a = m[0], b = m[1], c = m[2], d = m[3], e = m[4], f = m[5], g = m[6], h = m[7], i = m[8]
        let det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
        guard abs(det) > 1e-15 else { return nil }
        let r = [
            (e * i - f * h), (c * h - b * i), (b * f - c * e),
            (f * g - d * i), (a * i - c * g), (c * d - a * f),
            (d * h - e * g), (b * g - a * h), (a * e - b * d)
        ].map { $0 / det }
        return Homografia(m: r)
    }
}
