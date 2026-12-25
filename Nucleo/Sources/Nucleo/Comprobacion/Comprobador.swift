#if canImport(CoreGraphics) && canImport(ImageIO) && canImport(CoreText)
import CoreGraphics
import Foundation

/// Una cara del documento (o una foto) lista para componer: imagen, zonas y marca.
public struct Cara: Equatable, Sendable {
    /// Imagen ya enderezada.
    public var imagen: Imagen
    /// Solo se pintan las zonas activas.
    public var zonas: [Zona]
    /// `nil` = sin marca (solo tiene sentido en el modo «Antes de enviar»).
    public var marca: AjustesMarca?
    /// Escala de grises aunque no haya marca. Con marca manda `marca.grises`.
    public var grises: Bool
    /// Textos que había bajo las zonas activas (ver `Zonificador.referencias`).
    public var referencias: [Referencia]
    /// Tipo de documento, para buscar en la salida datos de ese tipo que hayan quedado a la
    /// vista. `nil` en las fotos.
    public var tipo: TipoDocumento?

    public init(imagen: Imagen, zonas: [Zona] = [], marca: AjustesMarca? = nil, grises: Bool = false,
                referencias: [Referencia] = [], tipo: TipoDocumento? = nil) {
        self.imagen = imagen
        self.zonas = zonas
        self.marca = marca
        self.grises = grises
        self.referencias = referencias
        self.tipo = tipo
    }

    public var enGrises: Bool { marca?.grises ?? grises }
}

/// Compone la imagen final (PLAN 6, pasos 6 y 7). Se reduce primero y se pinta después, de
/// modo que los rellenos son exactos al tamaño de salida. Orden: reducir → grises →
/// tachado → marca.
public enum Compositor {
    public static func componer(_ cara: Cara, ladoMaximo: Int, conMarca: Bool = true) -> Imagen {
        var imagen = cara.imagen.reducida(ladoMaximo: ladoMaximo)
        if cara.enGrises { imagen = imagen.enGrises() }
        imagen = MotorTachado.aplicar(imagen, zonas: cara.zonas)
        if conMarca, let marca = cara.marca {
            imagen = MotorMarca.aplicar(imagen, ajustes: marca)
        }
        return imagen
    }
}

/// Vuelve a leer el archivo exportado y dice si cumple lo prometido (PLAN 3, punto 3).
/// Trabaja sobre los bytes codificados, no sobre el lienzo.
public enum Comprobador {
    /// Lo que se sabe de cómo debería ser una página de la salida.
    public struct Esperado: Sendable {
        public var zonas: [Zona]
        public var marca: AjustesMarca?
        public var referencias: [Referencia]
        /// La misma página compuesta sin la marca, al tamaño de salida.
        public var sinMarca: Imagen?
        public var tipo: TipoDocumento?

        public init(zonas: [Zona], marca: AjustesMarca?, referencias: [Referencia], sinMarca: Imagen?, tipo: TipoDocumento? = nil) {
            self.zonas = zonas
            self.marca = marca
            self.referencias = referencias
            self.sinMarca = sinMarca
            self.tipo = tipo
        }
    }

    /// Píxeles que se descuentan en el borde de cada zona (un bloque de JPEG).
    public static let bordeZona = 8
    /// Diferencia mínima por canal para contar un píxel como «de marca».
    public static let umbralMarca = 10
    /// Fracción mínima de píxeles de marca para dar una celda por cubierta.
    public static let fraccionCelda = 0.005

    static func fallo(_ esperado: Esperado) -> ResultadoComprobacion {
        ResultadoComprobacion(
            metadatosLimpios: false, cadenasSensiblesEncontradas: [], zonasVerificadas: 0,
            zonasFallidas: esperado.zonas.filter { $0.activa }.count, cobertura: 0,
            marcaEsperada: esperado.marca != nil, lecturaComprobada: false, metadatos: .vacio,
            avisos: [.archivoIlegible])
    }

    /// Comprueba un JPEG exportado.
    public static func comprobarJPEG(_ datos: Data, esperado: Esperado, detector: any Detector) async -> ResultadoComprobacion {
        guard LectorMetadatos.numeroDeImagenes(datos: datos) == 1,
              let cargada = try? Cargador.cargar(datos: datos, ladoMaximo: 20_000) else {
            return fallo(esperado)
        }
        var resultado = await comprobar(cargada.imagen, metadatos: cargada.metadatos, esperado: esperado, detector: detector)
        // Ni miniaturas incrustadas ni datos añadidos detrás de la imagen.
        if !InspectorJPEG.inspeccionar(datos).soloLaImagen { resultado.metadatosLimpios = false }
        return resultado
    }

    /// Comprueba un PDF exportado: una entrada de `esperado` por página.
    public static func comprobarPDF(_ datos: Data, esperado: [Esperado], detector: any Detector) async -> ResultadoComprobacion {
        let estructura = InspectorPDF.paginas(datos)
        guard !esperado.isEmpty, estructura.count == esperado.count,
              estructura.allSatisfy({ $0.imagenes == 1 && $0.fuentes == 0 }) else {
            return fallo(esperado.first ?? Esperado(zonas: [], marca: nil, referencias: [], sinMarca: nil))
        }
        var resultados: [ResultadoComprobacion] = []
        for (i, pagina) in esperado.enumerated() {
            guard let imagen = try? Cargador.paginaPDF(
                datos, pagina: i + 1, ladoMaximo: 20_000, puntosPorPulgada: Exportador.puntosPorPulgadaPDF) else {
                return fallo(pagina)
            }
            resultados.append(await comprobar(imagen, metadatos: .vacio, esperado: pagina, detector: detector))
        }
        return combinar(resultados)
    }

    /// Comprueba una imagen ya decodificada de la salida.
    public static func comprobar(
        _ salida: Imagen, metadatos: InformeMetadatos, esperado: Esperado, detector: any Detector
    ) async -> ResultadoComprobacion {
        var avisos: [AvisoComprobacion] = []

        // 1. Zonas opacas: en el archivo tienen que seguir siendo negras.
        var verificadas = 0, fallidas = 0
        var sinTapar: [CategoriaCampo] = []
        func anotar(_ zona: Zona, tapada: Bool) {
            if tapada {
                verificadas += 1
            } else {
                fallidas += 1
                if !sinTapar.contains(zona.categoria) { sinTapar.append(zona.categoria) }
            }
        }
        for zona in esperado.zonas where zona.activa {
            let caja = zona.rect.cajaPixeles(ancho: salida.ancho, alto: salida.alto).encogida(bordeZona)
            guard !caja.vacia else {
                // Demasiado pequeña para medirla descontando el borde: se mide entera con más margen.
                let entera = zona.rect.cajaPixeles(ancho: salida.ancho, alto: salida.alto)
                anotar(zona, tapada: entera.vacia || Pixeles.fraccionOscura(en: salida, caja: entera, umbral: 48) >= 0.5)
                continue
            }
            anotar(zona, tapada: zonaTapada(salida, caja: caja, opacidadMarca: esperado.marca?.intensidad.opacidad))
        }

        // 2. Lectura: ningún texto de referencia debe poder leerse.
        var encontradas: [CategoriaCampo] = []
        var lecturaComprobada = false
        if let deteccion = try? await detector.detectar(en: salida, opciones: .texto), deteccion.lecturaDisponible {
            lecturaComprobada = true
            let leido = deteccion.textos.map { $0.texto }.joined(separator: " ")
            let textoMarca = esperado.marca.map { TextoMarca.linea($0) } ?? ""
            for referencia in esperado.referencias where seLee(referencia.texto, en: leido) {
                // Lo que ya dice la marca (un nombre, la fecha de hoy) no es una fuga.
                if seLee(referencia.texto, en: textoMarca) { continue }
                if !encontradas.contains(referencia.categoria) { encontradas.append(referencia.categoria) }
            }
            // La marca estorba al OCR pero no a una persona: se lee también la misma página sin
            // marca, y ahí se buscan datos que hayan quedado fuera de una zona mal encajada.
            var limpios: [TextoDetectado]? = esperado.marca == nil ? deteccion.textos : nil
            if esperado.marca != nil, let sinMarca = esperado.sinMarca {
                if let otra = try? await detector.detectar(en: sinMarca, opciones: .texto), otra.lecturaDisponible {
                    limpios = otra.textos
                } else {
                    lecturaComprobada = false
                    avisos.append(.lecturaNoDisponible)
                }
            }
            if let limpios {
                let textoLimpio = limpios.map { $0.texto }.joined(separator: " ")
                for referencia in esperado.referencias where seLee(referencia.texto, en: textoLimpio) {
                    if !encontradas.contains(referencia.categoria) { encontradas.append(referencia.categoria) }
                }
                if let tipo = esperado.tipo {
                    for categoria in Zonificador.fugas(tipo: tipo, zonas: esperado.zonas, textos: limpios)
                    where !encontradas.contains(categoria) { encontradas.append(categoria) }
                }
            }
        } else {
            avisos.append(.lecturaNoDisponible)
        }

        // 3. Marca: tiene que estar en toda la imagen.
        var cobertura = 0.0
        if esperado.marca != nil {
            cobertura = coberturaMarca(salida, sinMarca: esperado.sinMarca)
            if cobertura < ResultadoComprobacion.coberturaMinima { avisos.append(.marcaEscasa) }
        }

        return ResultadoComprobacion(
            metadatosLimpios: metadatos.limpio, cadenasSensiblesEncontradas: encontradas,
            zonasVerificadas: verificadas, zonasFallidas: fallidas, cobertura: cobertura,
            marcaEsperada: esperado.marca != nil, lecturaComprobada: lecturaComprobada,
            metadatos: metadatos, avisos: avisos, categoriasSinTapar: sinTapar)
    }

    /// ¿Sigue tapada la caja? Sin marca debe ser negra. Con marca se admite el texto blanco
    /// de la marca encima, pero nada más: ni color ni valores por encima de su opacidad.
    static func zonaTapada(_ imagen: Imagen, caja: CajaPixeles, opacidadMarca: Double?) -> Bool {
        let medida = Pixeles.maximoYVarianza(en: imagen, caja: caja)
        guard let opacidad = opacidadMarca else {
            return medida.maximo <= 24 && Pixeles.fraccionOscura(en: imagen, caja: caja, umbral: 12) >= 0.9
        }
        let techo = Int(opacidad * 255) + 40
        return medida.maximo <= techo
            && Pixeles.cromaMaxima(en: imagen, caja: caja) <= 40
            && Pixeles.fraccionOscura(en: imagen, caja: caja, umbral: 16) >= 0.5
    }

    /// Una referencia cuenta como leída si aparece con una errata como mucho (PLAN 9). Las
    /// muy cortas no se comprueban: darían falsos positivos.
    static func seLee(_ referencia: String, en leido: String) -> Bool {
        let largo = Analizadores.compacto(referencia).count
        guard largo >= 4 else { return false }
        return Analizadores.aparece(referencia, en: leido, distancia: largo >= 6 ? 1 : 0)
    }

    /// Fracción de celdas 6 × 6 en las que la salida difiere de la versión sin marca. La
    /// versión sin marca pasa por el mismo JPEG, para comparar en igualdad de condiciones.
    static func coberturaMarca(_ salida: Imagen, sinMarca: Imagen?) -> Double {
        guard let sinMarca, sinMarca.ancho == salida.ancho, sinMarca.alto == salida.alto,
              let comprimida = try? Exportador.jpeg(sinMarca),
              let base = try? Cargador.cargar(datos: comprimida, ladoMaximo: 20_000).imagen,
              base.ancho == salida.ancho, base.alto == salida.alto else { return 0 }
        let celdas = Pixeles.diferenciaPorCeldas(salida, base, lado: 6, umbral: umbralMarca)
        guard !celdas.isEmpty else { return 0 }
        return Double(celdas.filter { $0 > fraccionCelda }.count) / Double(celdas.count)
    }

    /// Junta los resultados de varias páginas: vale el peor de cada línea.
    public static func combinar(_ resultados: [ResultadoComprobacion]) -> ResultadoComprobacion {
        guard var total = resultados.first else {
            return ResultadoComprobacion(
                metadatosLimpios: false, cadenasSensiblesEncontradas: [], zonasVerificadas: 0, zonasFallidas: 0,
                cobertura: 0, marcaEsperada: false, lecturaComprobada: false, metadatos: .vacio,
                avisos: [.archivoIlegible])
        }
        for r in resultados.dropFirst() {
            total.metadatosLimpios = total.metadatosLimpios && r.metadatosLimpios
            for categoria in r.cadenasSensiblesEncontradas where !total.cadenasSensiblesEncontradas.contains(categoria) {
                total.cadenasSensiblesEncontradas.append(categoria)
            }
            total.zonasVerificadas += r.zonasVerificadas
            total.zonasFallidas += r.zonasFallidas
            for categoria in r.categoriasSinTapar where !total.categoriasSinTapar.contains(categoria) {
                total.categoriasSinTapar.append(categoria)
            }
            if r.marcaEsperada {
                total.cobertura = total.marcaEsperada ? min(total.cobertura, r.cobertura) : r.cobertura
                total.marcaEsperada = true
            }
            total.lecturaComprobada = total.lecturaComprobada && r.lecturaComprobada
            total.metadatos.teniaUbicacion = total.metadatos.teniaUbicacion || r.metadatos.teniaUbicacion
            total.metadatos.teniaFecha = total.metadatos.teniaFecha || r.metadatos.teniaFecha
            total.metadatos.teniaDispositivo = total.metadatos.teniaDispositivo || r.metadatos.teniaDispositivo
            total.metadatos.claves = Array(Set(total.metadatos.claves + r.metadatos.claves)).sorted()
            for aviso in r.avisos where !total.avisos.contains(aviso) { total.avisos.append(aviso) }
        }
        return total
    }
}

/// Archivos que salen de una exportación.
public struct Exportacion: Equatable, Sendable {
    public let archivos: [URL]
    public let formato: FormatoSalida
    public let codigoCopia: String?
    /// Lado mayor pedido, para repetir la composición en la comprobación.
    public let ladoMaximo: Int

    public init(archivos: [URL], formato: FormatoSalida, codigoCopia: String?, ladoMaximo: Int) {
        self.archivos = archivos
        self.formato = formato
        self.codigoCopia = codigoCopia
        self.ladoMaximo = ladoMaximo
    }
}

public struct EsquinasDetectadas: Equatable, Sendable {
    public let cuadrilatero: Cuadrilatero
    /// `false` si no se encontraron y se devuelve el marco al 5 % del borde.
    public let detectadas: Bool
}

/// Punto de entrada para la interfaz: todo el trabajo de imagen, fuera del hilo principal.
/// Un `ProcesadorImagen` por flujo; `cerrar()` borra sus temporales.
public actor ProcesadorImagen {
    private let detector: any Detector
    private let raizTemporales: URL
    private var carpeta: URL?

    #if canImport(Vision)
    /// Con el detector real (Vision).
    public init() {
        self.detector = DetectorVision()
        self.raizTemporales = Temporales.raiz
    }
    #endif

    /// Con otro detector (pruebas) y, si se quiere, otra raíz de temporales.
    public init(detector: any Detector, temporales: URL = Temporales.raiz) {
        self.detector = detector
        self.raizTemporales = temporales
    }

    // MARK: Entrada

    public func cargar(datos: Data) throws -> ImagenCargada {
        try Cargador.cargar(datos: datos)
    }

    /// Si la URL viene de un selector de archivos, quien llama abre y cierra el acceso con
    /// ámbito de seguridad.
    public func cargar(url: URL) throws -> ImagenCargada {
        try Cargador.cargar(url: url)
    }

    public func muestra(_ muestra: Muestra, variante: VarianteMuestra = .plana) -> MuestraGenerada {
        GeneradorMuestras.generar(muestra, variante: variante)
    }

    // MARK: Encuadre

    public func esquinas(de imagen: Imagen) async -> EsquinasDetectadas {
        if let q = try? await detector.esquinas(en: imagen), q.valido {
            return EsquinasDetectadas(cuadrilatero: q, detectadas: true)
        }
        return EsquinasDetectadas(cuadrilatero: .marco(margen: 0.05), detectadas: false)
    }

    public func enderezar(_ imagen: Imagen, esquinas: Cuadrilatero) -> Imagen {
        imagen.enderezada(esquinas: esquinas, ladoMaximo: Cargador.ladoDeTrabajo)
    }

    /// 90° en sentido horario.
    public func girar90(_ imagen: Imagen) -> Imagen {
        imagen.girada90()
    }

    // MARK: Análisis

    /// Texto, caras y códigos. Si la detección falla devuelve `Deteccion.fallida` (vacía y
    /// con `lecturaDisponible == false`): la app sigue y el usuario añade zonas a mano.
    public func analizar(_ imagen: Imagen) async -> Deteccion {
        (try? await detector.detectar(en: imagen, opciones: .todo)) ?? .fallida
    }

    // MARK: Composición y salida

    /// Imagen con tachado, grises y marca, para la vista previa o para exportar.
    public func componer(_ cara: Cara, ladoMaximo: Int) -> Imagen {
        Compositor.componer(cara, ladoMaximo: ladoMaximo)
    }

    /// Escribe la salida en la carpeta temporal del flujo. JPEG: un archivo por cara. PDF: un
    /// archivo con una página por cara. Una exportación nueva sustituye a la anterior.
    public func exportar(_ caras: [Cara], formato: FormatoSalida, tamano: TamanoSalida) throws -> Exportacion {
        guard !caras.isEmpty else { throw ErrorNucleo.nadaQueExportar }
        if let anterior = carpeta { Temporales.borrar(anterior) }
        let destino = try Temporales.nuevaCarpeta(en: raizTemporales)
        carpeta = destino
        let codigo = caras.compactMap { $0.marca?.codigoCopia }.first
        let paginas = caras.map { Compositor.componer($0, ladoMaximo: tamano.rawValue) }
        var archivos: [URL] = []
        switch formato {
        case .jpeg:
            for (i, pagina) in paginas.enumerated() {
                let nombre = Temporales.nombreArchivo(codigo: codigo, indice: i, total: paginas.count, formato: .jpeg)
                archivos.append(try Exportador.escribir(try Exportador.jpeg(pagina), nombre: nombre, en: destino))
            }
        case .pdf:
            let nombre = Temporales.nombreArchivo(codigo: codigo, indice: 0, total: 1, formato: .pdf)
            archivos.append(try Exportador.escribir(try Exportador.pdf(paginas: paginas), nombre: nombre, en: destino))
        }
        return Exportacion(archivos: archivos, formato: formato, codigoCopia: codigo, ladoMaximo: tamano.rawValue)
    }

    /// Vuelve a leer los archivos exportados y comprueba metadatos, lectura y marca.
    public func comprobar(_ exportacion: Exportacion, caras: [Cara]) async -> ResultadoComprobacion {
        let esperado = caras.map { cara in
            Comprobador.Esperado(
                zonas: cara.zonas, marca: cara.marca, referencias: cara.referencias,
                sinMarca: cara.marca == nil ? nil : Compositor.componer(cara, ladoMaximo: exportacion.ladoMaximo, conMarca: false),
                tipo: cara.tipo)
        }
        switch exportacion.formato {
        case .jpeg:
            guard exportacion.archivos.count == esperado.count, !esperado.isEmpty else {
                return Comprobador.combinar([])
            }
            var resultados: [ResultadoComprobacion] = []
            for (url, pagina) in zip(exportacion.archivos, esperado) {
                guard let datos = try? Data(contentsOf: url) else {
                    resultados.append(Comprobador.fallo(pagina))
                    continue
                }
                resultados.append(await Comprobador.comprobarJPEG(datos, esperado: pagina, detector: detector))
            }
            return Comprobador.combinar(resultados)
        case .pdf:
            guard let url = exportacion.archivos.first, let datos = try? Data(contentsOf: url) else {
                return Comprobador.combinar([])
            }
            return await Comprobador.comprobarPDF(datos, esperado: esperado, detector: detector)
        }
    }

    /// Borra los archivos temporales de este flujo. Llamar al cerrar o cancelar.
    public func cerrar() {
        if let carpeta { Temporales.borrar(carpeta) }
        carpeta = nil
    }
}
#endif
