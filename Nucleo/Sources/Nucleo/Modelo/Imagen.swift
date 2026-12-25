import Foundation

/// Mapa de bits RGBA de 8 bits en sRGB, sin transparencia (el cuarto byte vale siempre 255).
/// La fila 0 es la de arriba. Es un valor: copiarlo no duplica la memoria hasta que se modifica.
///
/// Toda la tubería trabaja sobre este tipo. El archivo final se codifica a partir de estos
/// bytes, así que un píxel tapado aquí ya no existe en ningún otro sitio de la salida.
public struct Imagen: Equatable, Sendable {
    public let ancho: Int
    public let alto: Int
    /// `ancho * alto * 4` bytes, en orden R, G, B, X.
    public internal(set) var pixeles: [UInt8]

    /// Imagen lisa de un color.
    public init(ancho: Int, alto: Int, r: UInt8 = 255, g: UInt8 = 255, b: UInt8 = 255) {
        let w = max(ancho, 1)
        let h = max(alto, 1)
        self.ancho = w
        self.alto = h
        var datos = [UInt8](repeating: 255, count: w * h * 4)
        if r != 255 || g != 255 || b != 255 {
            datos.withUnsafeMutableBufferPointer { p in
                var i = 0
                let n = w * h * 4
                while i < n {
                    p[i] = r
                    p[i + 1] = g
                    p[i + 2] = b
                    i += 4
                }
            }
        }
        self.pixeles = datos
    }

    /// Desde bytes RGBX ya preparados. `nil` si el tamaño no cuadra.
    public init?(ancho: Int, alto: Int, pixeles: [UInt8]) {
        guard ancho > 0, alto > 0, pixeles.count == ancho * alto * 4 else { return nil }
        self.ancho = ancho
        self.alto = alto
        self.pixeles = pixeles
    }

    public var tamano: CGSize { CGSize(width: ancho, height: alto) }
    public var proporcion: Double { Double(ancho) / Double(alto) }
    public var ladoMenor: Int { min(ancho, alto) }
    public var ladoMayor: Int { max(ancho, alto) }

    /// Color del píxel (x, y). Fuera de la imagen devuelve negro.
    public func pixel(x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8) {
        guard x >= 0, y >= 0, x < ancho, y < alto else { return (0, 0, 0) }
        let i = (y * ancho + x) * 4
        return (pixeles[i], pixeles[i + 1], pixeles[i + 2])
    }

    public mutating func ponerPixel(x: Int, y: Int, r: UInt8, g: UInt8, b: UInt8) {
        guard x >= 0, y >= 0, x < ancho, y < alto else { return }
        let i = (y * ancho + x) * 4
        pixeles[i] = r
        pixeles[i + 1] = g
        pixeles[i + 2] = b
        pixeles[i + 3] = 255
    }

    /// Rellena una caja de píxeles con un color exacto.
    public mutating func rellenar(_ caja: CajaPixeles, r: UInt8, g: UInt8, b: UInt8) {
        let x0 = max(caja.x0, 0), y0 = max(caja.y0, 0)
        let x1 = min(caja.x1, ancho), y1 = min(caja.y1, alto)
        guard x1 > x0, y1 > y0 else { return }
        let w = ancho
        pixeles.withUnsafeMutableBufferPointer { p in
            for y in y0..<y1 {
                var i = (y * w + x0) * 4
                for _ in x0..<x1 {
                    p[i] = r
                    p[i + 1] = g
                    p[i + 2] = b
                    p[i + 3] = 255
                    i += 4
                }
            }
        }
    }

    /// Girada 90° en sentido horario.
    public func girada90() -> Imagen {
        let w = ancho, h = alto
        var salida = [UInt8](repeating: 255, count: w * h * 4)
        pixeles.withUnsafeBufferPointer { src in
            salida.withUnsafeMutableBufferPointer { dst in
                // Destino: ancho h, alto w. (x, y) del origen va a (h - 1 - y, x).
                for y in 0..<h {
                    for x in 0..<w {
                        let i = (y * w + x) * 4
                        let j = (x * h + (h - 1 - y)) * 4
                        dst[j] = src[i]
                        dst[j + 1] = src[i + 1]
                        dst[j + 2] = src[i + 2]
                    }
                }
            }
        }
        return Imagen(ancho: h, alto: w, pixeles: salida) ?? self
    }

    /// Girada 180°.
    public func girada180() -> Imagen {
        let w = ancho, h = alto
        var salida = [UInt8](repeating: 255, count: w * h * 4)
        pixeles.withUnsafeBufferPointer { src in
            salida.withUnsafeMutableBufferPointer { dst in
                let n = w * h
                for k in 0..<n {
                    let i = k * 4
                    let j = (n - 1 - k) * 4
                    dst[j] = src[i]
                    dst[j + 1] = src[i + 1]
                    dst[j + 2] = src[i + 2]
                }
            }
        }
        return Imagen(ancho: w, alto: h, pixeles: salida) ?? self
    }

    /// En escala de grises (luminancia Rec. 601), conservando el formato RGBX.
    public func enGrises() -> Imagen {
        var copia = self
        copia.pixeles.withUnsafeMutableBufferPointer { p in
            var i = 0
            let n = p.count
            while i < n {
                let l = (Int(p[i]) * 299 + Int(p[i + 1]) * 587 + Int(p[i + 2]) * 114 + 500) / 1000
                let v = UInt8(min(max(l, 0), 255))
                p[i] = v
                p[i + 1] = v
                p[i + 2] = v
                i += 4
            }
        }
        return copia
    }

    /// Recorte por una caja de píxeles. Si la caja no cubre nada devuelve la imagen entera.
    public func recortada(_ caja: CajaPixeles) -> Imagen {
        let x0 = max(caja.x0, 0), y0 = max(caja.y0, 0)
        let x1 = min(caja.x1, ancho), y1 = min(caja.y1, alto)
        guard x1 > x0, y1 > y0 else { return self }
        let w = x1 - x0, h = y1 - y0
        var salida = [UInt8](repeating: 255, count: w * h * 4)
        let anchoOrigen = ancho
        pixeles.withUnsafeBufferPointer { src in
            salida.withUnsafeMutableBufferPointer { dst in
                for y in 0..<h {
                    let i = ((y + y0) * anchoOrigen + x0) * 4
                    let j = y * w * 4
                    for k in 0..<(w * 4) { dst[j + k] = src[i + k] }
                }
            }
        }
        return Imagen(ancho: w, alto: h, pixeles: salida) ?? self
    }

    /// Corrección de perspectiva: lo que hay dentro de `esquinas` pasa a ser un rectángulo.
    /// El tamaño de salida sale de los lados del cuadrilátero y se limita a `ladoMaximo`.
    /// Si el cuadrilátero no es válido devuelve la imagen sin tocar.
    public func enderezada(esquinas: Cuadrilatero, ladoMaximo: Int = 3000) -> Imagen {
        let q = esquinas.recortado
        guard q.valido, let h = Homografia(unidadA: q) else { return self }
        let w0 = Double(ancho), h0 = Double(alto)
        func distancia(_ a: PuntoNorm, _ b: PuntoNorm) -> Double {
            let dx = (a.x - b.x) * w0, dy = (a.y - b.y) * h0
            return (dx * dx + dy * dy).squareRoot()
        }
        let anchoReal = max(distancia(q.supIzq, q.supDer), distancia(q.infIzq, q.infDer))
        let altoReal = max(distancia(q.supIzq, q.infIzq), distancia(q.supDer, q.infDer))
        guard anchoReal >= 2, altoReal >= 2 else { return self }
        let limite = Geometria.tamanoLimitado(
            ancho: Int(anchoReal.rounded()), alto: Int(altoReal.rounded()), ladoMaximo: ladoMaximo)
        let w = limite.ancho, alt = limite.alto
        var salida = [UInt8](repeating: 255, count: w * alt * 4)
        let m = h.m
        let anchoOrigen = ancho, altoOrigen = alto
        pixeles.withUnsafeBufferPointer { src in
            salida.withUnsafeMutableBufferPointer { dst in
                for y in 0..<alt {
                    let v = (Double(y) + 0.5) / Double(alt)
                    for x in 0..<w {
                        let u = (Double(x) + 0.5) / Double(w)
                        let d = m[6] * u + m[7] * v + m[8]
                        let sx = (m[0] * u + m[1] * v + m[2]) / d * w0 - 0.5
                        let sy = (m[3] * u + m[4] * v + m[5]) / d * h0 - 0.5
                        // Muestreo bilineal con el borde repetido.
                        let fx = sx.rounded(.down), fy = sy.rounded(.down)
                        let tx = sx - fx, ty = sy - fy
                        let xa = min(max(Int(fx), 0), anchoOrigen - 1)
                        let xb = min(max(Int(fx) + 1, 0), anchoOrigen - 1)
                        let ya = min(max(Int(fy), 0), altoOrigen - 1)
                        let yb = min(max(Int(fy) + 1, 0), altoOrigen - 1)
                        let i00 = (ya * anchoOrigen + xa) * 4
                        let i10 = (ya * anchoOrigen + xb) * 4
                        let i01 = (yb * anchoOrigen + xa) * 4
                        let i11 = (yb * anchoOrigen + xb) * 4
                        let j = (y * w + x) * 4
                        for c in 0..<3 {
                            let arriba = Double(src[i00 + c]) * (1 - tx) + Double(src[i10 + c]) * tx
                            let abajo = Double(src[i01 + c]) * (1 - tx) + Double(src[i11 + c]) * tx
                            let valor = arriba * (1 - ty) + abajo * ty
                            dst[j + c] = UInt8(min(max(valor.rounded(), 0), 255))
                        }
                    }
                }
            }
        }
        return Imagen(ancho: w, alto: alt, pixeles: salida) ?? self
    }

    /// Proyecta esta imagen sobre un lienzo, de modo que sus esquinas caigan en `esquinas`
    /// (normalizadas respecto al lienzo). Inversa de `enderezada`. Sirve para las muestras
    /// «sobre la mesa».
    public func proyectada(sobre lienzo: Imagen, esquinas: Cuadrilatero) -> Imagen {
        guard esquinas.valido, let directa = Homografia(unidadA: esquinas), let inversa = directa.inversa else {
            return lienzo
        }
        var salida = lienzo
        let xs = esquinas.puntos.map { $0.x }, ys = esquinas.puntos.map { $0.y }
        let caja = RectNorm(
            x: xs.min() ?? 0, y: ys.min() ?? 0,
            ancho: (xs.max() ?? 1) - (xs.min() ?? 0), alto: (ys.max() ?? 1) - (ys.min() ?? 0)
        ).cajaPixeles(ancho: lienzo.ancho, alto: lienzo.alto)
        let m = inversa.m
        let w0 = Double(ancho), h0 = Double(alto)
        let anchoOrigen = ancho, altoOrigen = alto
        let anchoLienzo = lienzo.ancho, altoLienzo = lienzo.alto
        pixeles.withUnsafeBufferPointer { src in
            salida.pixeles.withUnsafeMutableBufferPointer { dst in
                for y in caja.y0..<max(caja.y1, caja.y0) {
                    let v = (Double(y) + 0.5) / Double(altoLienzo)
                    for x in caja.x0..<max(caja.x1, caja.x0) {
                        let u = (Double(x) + 0.5) / Double(anchoLienzo)
                        let d = m[6] * u + m[7] * v + m[8]
                        guard abs(d) > 1e-12 else { continue }
                        let px = (m[0] * u + m[1] * v + m[2]) / d
                        let py = (m[3] * u + m[4] * v + m[5]) / d
                        guard px >= 0, px < 1, py >= 0, py < 1 else { continue }
                        let sx = px * w0 - 0.5, sy = py * h0 - 0.5
                        let fx = sx.rounded(.down), fy = sy.rounded(.down)
                        let tx = sx - fx, ty = sy - fy
                        let xa = min(max(Int(fx), 0), anchoOrigen - 1)
                        let xb = min(max(Int(fx) + 1, 0), anchoOrigen - 1)
                        let ya = min(max(Int(fy), 0), altoOrigen - 1)
                        let yb = min(max(Int(fy) + 1, 0), altoOrigen - 1)
                        let i00 = (ya * anchoOrigen + xa) * 4
                        let i10 = (ya * anchoOrigen + xb) * 4
                        let i01 = (yb * anchoOrigen + xa) * 4
                        let i11 = (yb * anchoOrigen + xb) * 4
                        let j = (y * anchoLienzo + x) * 4
                        for c in 0..<3 {
                            let arriba = Double(src[i00 + c]) * (1 - tx) + Double(src[i10 + c]) * tx
                            let abajo = Double(src[i01 + c]) * (1 - tx) + Double(src[i11 + c]) * tx
                            let valor = arriba * (1 - ty) + abajo * ty
                            dst[j + c] = UInt8(min(max(valor.rounded(), 0), 255))
                        }
                    }
                }
            }
        }
        return salida
    }

    /// Huella de los píxeles (FNV-1a de 64 bits). Sirve para comprobar el determinismo.
    public var huella: UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        pixeles.withUnsafeBufferPointer { p in
            for byte in p {
                h ^= UInt64(byte)
                h = h &* 0x0000_0100_0000_01b3
            }
        }
        h ^= UInt64(ancho)
        h = h &* 0x0000_0100_0000_01b3
        return h
    }
}
