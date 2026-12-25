#if canImport(CoreGraphics) && canImport(CoreText) && canImport(ImageIO)
import CoreGraphics
import CoreText
import Foundation
import ImageIO

/// Dibuja las muestras con Core Graphics y Core Text, sin recursos de terceros. La
/// disposición es propia y esquemática: sin escudos, banderas ni diseños oficiales, y con la
/// palabra MUESTRA / SPECIMEN impresa. Cada campo se dibuja dentro del rectángulo que la
/// plantilla de su tipo le asigna, y se devuelve dónde ha quedado exactamente.
public enum GeneradorMuestras {
    /// Ancho de las tarjetas, en píxeles.
    public static let anchoTarjeta = 1600

    public static func generar(_ muestra: Muestra, variante: VarianteMuestra = .plana) -> MuestraGenerada {
        let plana: MuestraGenerada
        switch muestra {
        case .documento(let tipo): plana = tarjeta(tipo)
        case .foto: plana = foto()
        }
        guard variante == .enMesa, muestra != .foto else { return plana }
        return sobreLaMesa(plana)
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

    // MARK: Lienzo de dibujo (coordenadas en píxeles, origen arriba a la izquierda)

    struct Pluma {
        let contexto: CGContext
        let ancho: CGFloat
        let alto: CGFloat

        func color(_ r: Int, _ g: Int, _ b: Int) {
            contexto.setFillColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
            contexto.setStrokeColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
        }

        /// Rectángulo en píxeles con origen arriba, pasado a las coordenadas de Core Graphics.
        func cg(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: x, y: alto - y - h, width: w, height: h)
        }

        func cg(_ r: RectNorm) -> CGRect {
            cg(CGFloat(r.x) * ancho, CGFloat(r.y) * alto, CGFloat(r.ancho) * ancho, CGFloat(r.alto) * alto)
        }

        func punto(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: alto - y) }

        func rellenar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
            contexto.fill(cg(x, y, w, h))
        }

        func anchoDe(_ texto: String, fuente: String, tamano: CGFloat) -> CGFloat {
            let linea = Fuentes.linea(texto, fuente: Fuentes.fuente(fuente, tamano: tamano, negrita: fuente.hasSuffix("Bold")))
            return CGFloat(CTLineGetTypographicBounds(linea, nil, nil, nil))
        }

        /// Dibuja una línea de texto con su esquina superior izquierda en (x, y) y devuelve
        /// el rectángulo normalizado que ocupa.
        @discardableResult
        func texto(_ texto: String, fuente nombre: String, tamano: CGFloat, x: CGFloat, y: CGFloat) -> RectNorm {
            let fuente = Fuentes.fuente(nombre, tamano: tamano, negrita: nombre.hasSuffix("Bold"))
            let linea = Fuentes.linea(texto, fuente: fuente)
            var ascenso: CGFloat = 0, descenso: CGFloat = 0, interlineado: CGFloat = 0
            let largo = CGFloat(CTLineGetTypographicBounds(linea, &ascenso, &descenso, &interlineado))
            contexto.textMatrix = .identity
            contexto.setTextDrawingMode(.fill)
            contexto.textPosition = punto(x, y + ascenso)
            CTLineDraw(linea, contexto)
            return RectNorm(
                x: Double(x / ancho), y: Double(y / alto),
                ancho: Double(largo / ancho), alto: Double((ascenso + descenso) / alto))
        }
    }

    static func dibujar(ancho: Int, alto: Int, _ cuerpo: (Pluma) -> Void) -> Imagen {
        var imagen = Imagen(ancho: ancho, alto: alto)
        imagen.dibujar { contexto in
            contexto.setShouldAntialias(true)
            cuerpo(Pluma(contexto: contexto, ancho: CGFloat(ancho), alto: CGFloat(alto)))
        }
        return imagen
    }

    // MARK: Tarjetas

    static func fondo(_ tipo: TipoDocumento) -> (Int, Int, Int) {
        switch tipo {
        case .dniAnverso, .dniReverso: return (232, 238, 243)
        case .tieAnverso, .tieReverso: return (240, 234, 226)
        case .pasaporteES, .pasaporteGB: return (238, 240, 232)
        case .permisoGBAnverso, .permisoGBReverso: return (243, 232, 236)
        case .otro: return (236, 236, 236)
        }
    }

    static func tarjeta(_ tipo: TipoDocumento) -> MuestraGenerada {
        let plantilla = Catalogo.plantilla(tipo)
        let proporcion = plantilla?.proporcion ?? 1.586
        let w = anchoTarjeta
        let h = Int((Double(w) / proporcion).rounded())
        var campos: [CampoVerdad] = []

        let imagen = dibujar(ancho: w, alto: h) { p in
            let W = p.ancho, H = p.alto
            let base = fondo(tipo)
            p.color(base.0, base.1, base.2)
            p.rellenar(0, 0, W, H)
            // Trama geométrica: rayas diagonales finas, un poco más oscuras que el fondo.
            p.color(base.0 - 10, base.1 - 10, base.2 - 10)
            p.contexto.setLineWidth(2)
            var d: CGFloat = -H
            while d < W {
                p.contexto.move(to: p.punto(d, H))
                p.contexto.addLine(to: p.punto(d + H, 0))
                d += 46
            }
            p.contexto.strokePath()
            // Cabecera: deja claro que no es un documento.
            p.color(70, 78, 86)
            p.texto("MUESTRA · SPECIMEN · documento ficticio de Trasluz", fuente: Fuentes.nextBold, tamano: H * 0.030, x: W * 0.04, y: H * 0.012)

            for campo in plantilla?.campos ?? [] {
                let r = campo.rect
                let x = CGFloat(r.x) * W, y = CGFloat(r.y) * H
                let rw = CGFloat(r.ancho) * W, rh = CGFloat(r.alto) * H
                switch campo.categoria {
                case .foto:
                    p.contexto.saveGState()
                    p.contexto.clip(to: p.cg(r))
                    p.color(201, 211, 218)
                    p.contexto.fill(p.cg(r))
                    // Silueta: cabeza y hombros.
                    p.color(138, 152, 163)
                    let radio = min(rw, rh) * 0.22
                    p.contexto.fillEllipse(in: p.cg(x + rw / 2 - radio, y + rh * 0.20, radio * 2, radio * 2))
                    p.contexto.fillEllipse(in: p.cg(x + rw * 0.12, y + rh * 0.62, rw * 0.76, rh * 0.70))
                    p.contexto.restoreGState()
                    campos.append(CampoVerdad(categoria: .foto, rect: r, texto: ""))
                case .firma:
                    p.color(40, 48, 92)
                    p.contexto.setLineWidth(max(H * 0.004, 2))
                    p.contexto.setLineCap(.round)
                    let x0 = x + rw * 0.08, x1 = x + rw * 0.92, medio = y + rh * 0.55
                    p.contexto.move(to: p.punto(x0, medio))
                    p.contexto.addCurve(
                        to: p.punto(x + rw * 0.45, medio),
                        control1: p.punto(x + rw * 0.18, y + rh * 0.05), control2: p.punto(x + rw * 0.30, y + rh * 0.98))
                    p.contexto.addCurve(
                        to: p.punto(x1, y + rh * 0.42),
                        control1: p.punto(x + rw * 0.58, y + rh * 0.10), control2: p.punto(x + rw * 0.72, y + rh * 0.95))
                    p.contexto.strokePath()
                    campos.append(CampoVerdad(categoria: .firma, rect: r, texto: ""))
                case .codigoBarras:
                    p.color(255, 255, 255)
                    p.contexto.fill(p.cg(r))
                    p.color(20, 20, 20)
                    var bx = x + rw * 0.04
                    var n = 0
                    while bx < x + rw * 0.96 {
                        let grosor = CGFloat([3, 6, 3, 9, 6, 3, 3, 9][n % 8])
                        p.rellenar(bx, y + rh * 0.1, grosor, rh * 0.8)
                        bx += grosor + CGFloat([5, 3, 7, 3, 5, 9, 3, 5][n % 8])
                        n += 1
                    }
                    campos.append(CampoVerdad(categoria: .codigoBarras, rect: r, texto: ""))
                case .mrz:
                    let lineas = DatosMuestra.mrz(tipo)
                    guard let larga = lineas.map({ $0.count }).max(), larga > 0 else { break }
                    p.color(255, 255, 255)
                    p.contexto.fill(p.cg(r))
                    p.color(20, 20, 20)
                    // La Mono avanza 0,632 em por carácter.
                    let porAncho = rw * 0.94 / (CGFloat(larga) * 0.632)
                    let porAlto = rh / (CGFloat(lineas.count) * 1.45)
                    let tamano = min(porAncho, porAlto)
                    let salto = rh / CGFloat(lineas.count)
                    for (i, linea) in lineas.enumerated() {
                        let rect = p.texto(
                            linea, fuente: Fuentes.monoRegular, tamano: tamano,
                            x: x + rw * 0.03, y: y + salto * CGFloat(i) + (salto - tamano * 1.3) / 2)
                        campos.append(CampoVerdad(categoria: .mrz, rect: rect, texto: linea))
                    }
                default:
                    let valor = DatosMuestra.valor(campo.categoria, tipo: tipo)
                    guard !valor.lineas.isEmpty else { break }
                    let tamanoRotulo = min(H * 0.020, rh * 0.26)
                    p.color(90, 98, 106)
                    p.texto(valor.rotulo, fuente: Fuentes.nextRegular, tamano: tamanoRotulo, x: x + 4, y: y + 2)
                    let libre = rh - tamanoRotulo * 1.35
                    var tamano = min(H * 0.046, libre / (CGFloat(valor.lineas.count) * 1.3))
                    // Que la línea más larga quepa en el ancho del campo.
                    for linea in valor.lineas {
                        let largo = p.anchoDe(linea, fuente: Fuentes.monoBold, tamano: tamano)
                        if largo > rw - 8 { tamano *= (rw - 8) / largo }
                    }
                    p.color(22, 26, 32)
                    for (i, linea) in valor.lineas.enumerated() {
                        let rect = p.texto(
                            linea, fuente: Fuentes.monoBold, tamano: tamano,
                            x: x + 4, y: y + tamanoRotulo * 1.35 + CGFloat(i) * tamano * 1.3)
                        campos.append(CampoVerdad(categoria: campo.categoria, rect: rect, texto: linea))
                    }
                }
            }
        }
        return MuestraGenerada(imagen: imagen, campos: campos, esquinas: .completo, tipo: tipo, caras: [])
    }

    // MARK: Foto de prueba (modo «Antes de enviar»)

    static func foto() -> MuestraGenerada {
        let w = 1600, h = 1200
        var campos: [CampoVerdad] = []
        var caras: [RectNorm] = []
        let imagen = dibujar(ancho: w, alto: h) { p in
            let W = p.ancho, H = p.alto
            // Cielo, fachada y calle.
            p.color(196, 216, 232)
            p.rellenar(0, 0, W, H * 0.30)
            p.color(214, 204, 188)
            p.rellenar(0, H * 0.30, W, H * 0.38)
            p.color(110, 112, 116)
            p.rellenar(0, H * 0.68, W, H * 0.32)
            // Cartel con texto.
            p.color(250, 248, 240)
            p.rellenar(W * 0.10, H * 0.34, W * 0.52, H * 0.12)
            p.color(30, 34, 40)
            let cartel = p.texto("PANADERIA LA ESQUINA", fuente: Fuentes.nextBold, tamano: H * 0.062, x: W * 0.12, y: H * 0.36)
            campos.append(CampoVerdad(categoria: .otro, rect: cartel, texto: "PANADERIA LA ESQUINA"))
            p.color(90, 98, 106)
            p.texto("MUESTRA · SPECIMEN · escena dibujada", fuente: Fuentes.nextRegular, tamano: H * 0.026, x: W * 0.04, y: H * 0.02)
            // Una persona esquemática: la cara es un óvalo; su caja se da como verdad.
            let cara = RectNorm(x: 0.74, y: 0.36, ancho: 0.10, alto: 0.17)
            p.color(226, 190, 160)
            p.contexto.fillEllipse(in: p.cg(cara))
            p.color(60, 44, 36)
            p.contexto.fillEllipse(in: p.cg(W * 0.765, H * 0.42, W * 0.012, W * 0.012))
            p.contexto.fillEllipse(in: p.cg(W * 0.803, H * 0.42, W * 0.012, W * 0.012))
            p.rellenar(W * 0.775, H * 0.485, W * 0.03, H * 0.006)
            p.color(52, 84, 120)
            p.rellenar(W * 0.72, H * 0.53, W * 0.14, H * 0.20)
            caras.append(cara)
            campos.append(CampoVerdad(categoria: .foto, rect: cara, texto: ""))
            // Dos coches con matrícula.
            let coches: [(CGFloat, (Int, Int, Int), String)] = [
                (0.08, (150, 40, 44), DatosMuestra.matriculaES), (0.52, (36, 70, 110), DatosMuestra.matriculaGB)
            ]
            for (cx, tinta, matricula) in coches {
                p.color(tinta.0, tinta.1, tinta.2)
                p.rellenar(W * cx, H * 0.72, W * 0.36, H * 0.17)
                p.rellenar(W * (cx + 0.06), H * 0.64, W * 0.24, H * 0.09)
                p.color(24, 24, 26)
                p.contexto.fillEllipse(in: p.cg(W * (cx + 0.03), H * 0.86, W * 0.07, W * 0.07))
                p.contexto.fillEllipse(in: p.cg(W * (cx + 0.26), H * 0.86, W * 0.07, W * 0.07))
                p.color(252, 252, 250)
                p.rellenar(W * (cx + 0.09), H * 0.775, W * 0.18, H * 0.065)
                p.color(16, 16, 18)
                let rect = p.texto(matricula, fuente: Fuentes.monoBold, tamano: H * 0.050, x: W * (cx + 0.10), y: H * 0.776)
                campos.append(CampoVerdad(categoria: .otro, rect: rect, texto: matricula))
            }
        }
        return MuestraGenerada(imagen: imagen, campos: campos, esquinas: .completo, tipo: nil, caras: caras)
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
