import Foundation

/// Un texto que estaba debajo de una zona tapada. Sirve para comprobar que ya no se lee.
/// No se guarda en disco.
public struct Referencia: Hashable, Sendable {
    public var categoria: CategoriaCampo
    public var texto: String

    public init(categoria: CategoriaCampo, texto: String) {
        self.categoria = categoria
        self.texto = texto
    }
}

/// Calcula las zonas que se proponen al usuario (PLAN 7.5, «Fusión»). Funciones puras.
public enum Zonificador {
    static let categoriasDeFecha: [CategoriaCampo] = [.fechaNacimiento, .fechaExpedicion, .fechaValidez]

    /// ¿Tiene la imagen la forma del documento? Si no, el encuadre o el tipo están mal y ninguna
    /// zona de plantilla caerá en su sitio. Sin plantilla no hay con qué comparar.
    public static func formaEsperada(proporcion: Double, tipo: TipoDocumento) -> Bool {
        guard let plantilla = Catalogo.plantilla(tipo) else { return true }
        return abs(proporcion / plantilla.proporcion - 1) <= 0.06
    }

    /// Qué documento parece, por lo que se lee en él. `nil` si nada lo dice con claridad: entonces
    /// no se adivina y decide la persona.
    public static func tipoProbable(deteccion: Deteccion) -> TipoDocumento? {
        let textos = deteccion.textos
        if let mrz = Analizadores.mrz(en: textos)?.texto {
            let lineas = mrz.split(separator: "\n").map(String.init)
            func empieza(_ prefijos: [String]) -> Bool { lineas.contains { linea in prefijos.contains { linea.hasPrefix($0) } } }
            if empieza(["P<ESP", "PAESP", "PEESP"]) { return .pasaporteES }
            if empieza(["P<GBR", "PPGBR"]) { return .pasaporteGB }
            if empieza(["IDESP"]) { return .dniReverso }
            if empieza(["IRESP", "IXESP", "I<ESP"]) { return .tieReverso }
            // Bien leída y de otro país: ninguna plantilla vale, y dejar puesta la del DNI taparía donde no es.
            return lineas.contains(where: esDeOtroPais) ? .otro : nil
        }
        if !Analizadores.buscar(.permisoGB, en: textos).isEmpty { return .permisoGBAnverso }
        // La tarjeta de extranjero lleva NIE; el DNI, número con letra y ningún NIE.
        if !Analizadores.buscar(.nie, en: textos).isEmpty { return .tieAnverso }
        if !Analizadores.buscar(.dni, en: textos).isEmpty { return .dniAnverso }
        return nil
    }

    /// Primera línea de una MRZ (tipo de documento y país) que no es ni de España ni del Reino Unido.
    static func esDeOtroPais(_ linea: String) -> Bool {
        let c = Array(linea)
        guard c.count >= 28, c[1] == "<" || c[1].isLetter else { return false }
        // Que no sea una línea de apellidos: la del pasaporte es más larga y la de una tarjeta lleva el número.
        guard c[0] == "P" ? c.count >= 36 : "IAC".contains(c[0]) && c.contains(where: \.isNumber) else { return false }
        let pais = String(c[2..<5])
        let letras = pais.prefix { $0.isLetter }
        // Alemania es «D<<»; el resto, tres letras.
        guard letras.count == 3 || pais == "D<<" else { return false }
        return pais != "ESP" && pais != "GBR"
    }

    /// Zonas de un documento: plantilla del tipo, corregida con lo leído por el OCR, más las
    /// caras y los códigos de barras. `finalidad` decide cuáles salen activas. Si el tipo tiene
    /// varios modelos se usa el que mejor casa con lo leído.
    public static func zonasDocumento(tipo: TipoDocumento, finalidad: Finalidad?, deteccion: Deteccion) -> [Zona] {
        zonasDocumento(
            tipo: tipo, plantilla: modeloQueCasa(Catalogo.modelos(tipo), tipo: tipo, deteccion: deteccion),
            finalidad: finalidad, deteccion: deteccion)
    }

    /// El modelo con más datos leídos en su sitio. Empate o nada leído: el primero.
    static func modeloQueCasa(_ modelos: [Plantilla], tipo: TipoDocumento, deteccion: Deteccion) -> Plantilla? {
        guard modelos.count > 1 else { return modelos.first }
        let anclas = Analizadores.anclas(para: tipo, en: deteccion.textos)
        let fechas = fechasPorCategoria(anclas)
        func puntos(_ plantilla: Plantilla) -> Int {
            anclas.enumerated().filter { i, ancla in
                let categoria = ancla.tipo == .fecha ? fechas[i] : Analizadores.categoria(de: ancla.tipo)
                guard let categoria else { return false }
                return plantilla.campos.contains {
                    $0.categoria == categoria && $0.rect.ampliado(margen: 0.02).contiene(ancla.rect.centro)
                }
            }.count
        }
        var mejor = modelos[0], maximo = puntos(modelos[0])
        for modelo in modelos.dropFirst() {
            let p = puntos(modelo)
            if p > maximo { (mejor, maximo) = (modelo, p) }
        }
        return mejor
    }

    /// Qué es cada fecha leída, por orden cronológico: la primera es el nacimiento, la última la
    /// validez y las de en medio la expedición. Vale para cualquier disposición del documento.
    /// Con menos de dos fechas distintas no se puede saber. Claves: índice en `anclas`.
    static func fechasPorCategoria(_ anclas: [Ancla]) -> [Int: CategoriaCampo] {
        var valores: [Int: Int] = [:]
        for (i, ancla) in anclas.enumerated() where ancla.tipo == .fecha {
            valores[i] = Analizadores.valorFecha(ancla.texto)
        }
        guard let primera = valores.values.min(), let ultima = valores.values.max(), primera < ultima else { return [:] }
        return valores.mapValues { $0 == primera ? .fechaNacimiento : ($0 == ultima ? .fechaValidez : .fechaExpedicion) }
    }

    public static func zonasDocumento(
        tipo: TipoDocumento, plantilla: Plantilla?, finalidad: Finalidad?, deteccion: Deteccion
    ) -> [Zona] {
        let anclas = Analizadores.anclas(para: tipo, en: deteccion.textos)
        let campos = plantilla?.campos ?? []
        // Las fechas de una tabla (categorías del permiso) no son fechas del titular.
        let sueltas = anclas.map { ancla in
            ancla.tipo != .fecha || !campos.contains { $0.categoria == .categoriasPermiso && $0.rect.contiene(ancla.rect.centro) }
        }
        let fechas = fechasPorCategoria(anclas).filter { sueltas[$0.key] }
        var usadas = Set<Int>()
        var carasUsadas = Set<Int>()
        var zonas: [Zona] = []

        for campo in campos {
            var rect = campo.rect
            var localizada = false
            let alcance = campo.rect.ampliado(fraccion: 0.5)
            for (i, ancla) in anclas.enumerated() where sueltas[i] {
                let casa: Bool
                if ancla.tipo == .fecha {
                    casa = fechas[i].map { $0 == campo.categoria } ?? categoriasDeFecha.contains(campo.categoria)
                } else {
                    casa = Analizadores.categoria(de: ancla.tipo) == campo.categoria
                }
                guard casa else { continue }
                // La MRZ ocupa todo el ancho: basta con que se solape con el alcance.
                let dentro = ancla.tipo == .mrz
                    ? alcance.interseccion(ancla.rect) != nil
                    : alcance.contiene(ancla.rect.centro)
                if dentro {
                    rect = rect.union(ancla.rect)
                    localizada = true
                    usadas.insert(i)
                }
            }
            if campo.categoria == .foto {
                for (i, cara) in deteccion.caras.enumerated() where alcance.contiene(cara.centro) {
                    rect = rect.union(cara)
                    localizada = true
                    carasUsadas.insert(i)
                }
            }
            if campo.categoria == .codigoBarras, deteccion.codigos.contains(where: { rect.contiene($0) }) { localizada = true }
            zonas.append(Zona(
                rect: rect.ampliado(margen: campo.margen).recortado, categoria: campo.categoria,
                origen: .plantilla, activa: finalidad?.tapa(campo.categoria) ?? false, localizada: localizada))
        }

        // Lo reconocido fuera de toda plantilla crea zona propia: nada de lo leído se calla.
        for (i, ancla) in anclas.enumerated() where !usadas.contains(i) && sueltas[i] {
            let categoria = (ancla.tipo == .fecha ? fechas[i] : Analizadores.categoria(de: ancla.tipo)) ?? .otro
            zonas.append(Zona(
                rect: ancla.rect.ampliado(margen: 0.01).recortado, categoria: categoria, origen: .ocr,
                activa: finalidad?.tapa(categoria) ?? false, localizada: true))
        }

        // Una cara fuera del hueco de la foto (documento sin plantilla, foto secundaria).
        for (i, cara) in deteccion.caras.enumerated() where !carasUsadas.contains(i) {
            zonas.append(Zona(
                rect: cara.recortado, categoria: .foto, origen: .cara, activa: finalidad?.tapa(.foto) ?? false,
                localizada: true))
        }

        for codigo in deteccion.codigos {
            let rect = codigo.ampliado(margen: 0.01).recortado
            // Si ya hay una zona de plantilla para el código que lo cubre, no se repite.
            if zonas.contains(where: { $0.categoria == .codigoBarras && $0.rect.contiene(codigo) }) { continue }
            zonas.append(Zona(
                rect: rect, categoria: .codigoBarras, origen: .codigo,
                activa: finalidad?.tapa(.codigoBarras) ?? false, localizada: true))
        }
        return zonas
    }

    /// Cambio de finalidad: recalcula qué zonas están activas. Las manuales no se tocan y
    /// los identificadores se conservan.
    public static func aplicar(finalidad: Finalidad, a zonas: [Zona]) -> [Zona] {
        zonas.map { zona in
            guard zona.origen != .manual else { return zona }
            var nueva = zona
            nueva.activa = finalidad.tapa(zona.categoria)
            return nueva
        }
    }

    /// Zonas de una foto cualquiera: caras y posibles matrículas (activas), y bloques de
    /// texto y códigos (inactivos, para que el usuario elija).
    public static func zonasFoto(deteccion: Deteccion, matriculas regiones: [Region] = [.es, .gb]) -> [Zona] {
        var zonas: [Zona] = []
        for cara in deteccion.caras {
            zonas.append(Zona(rect: cara.recortado, categoria: .cara, origen: .cara, activa: true, localizada: true))
        }
        let matriculas = Analizadores.matriculas(en: deteccion.textos, regiones: regiones)
        var rectsMatricula: [RectNorm] = []
        for matricula in matriculas {
            let rect = matricula.rect.ampliado(fraccion: 0.15).recortado
            if rectsMatricula.contains(where: { $0.contiene(matricula.rect.centro) }) { continue }
            rectsMatricula.append(rect)
            zonas.append(Zona(rect: rect, categoria: .matricula, origen: .matricula, activa: true, localizada: true))
        }
        for texto in deteccion.textos {
            if rectsMatricula.contains(where: { $0.contiene(texto.rect.centro) && $0.contiene(texto.rect) }) { continue }
            zonas.append(Zona(
                rect: texto.rect.ampliado(margen: 0.005).recortado, categoria: .texto, origen: .ocr,
                activa: false, localizada: true))
        }
        for codigo in deteccion.codigos {
            zonas.append(Zona(
                rect: codigo.ampliado(margen: 0.01).recortado, categoria: .codigoBarras, origen: .codigo,
                activa: false, localizada: true))
        }
        return zonas
    }

    /// Textos leídos cuyo centro cae dentro de una zona activa. Son lo que la comprobación
    /// intentará volver a leer en la salida. Se descartan los que también se leen fuera de
    /// las zonas (un rótulo repetido, por ejemplo): seguirían a la vista por decisión del
    /// usuario y darían un falso aviso.
    public static func referencias(zonas: [Zona], deteccion: Deteccion) -> [Referencia] {
        let activas = zonas.filter { $0.activa }
        func cubierto(_ texto: TextoDetectado) -> Bool {
            activas.contains { $0.rect.contiene(texto.rect.centro) }
        }
        let visible = deteccion.textos.filter { !cubierto($0) }.map { $0.texto }.joined(separator: " ")
        var resultado: [Referencia] = []
        var vistas = Set<Referencia>()
        for zona in activas {
            for texto in deteccion.textos where zona.rect.contiene(texto.rect.centro) {
                let largo = Analizadores.compacto(texto.texto).count
                if largo < 4 { continue }
                if Analizadores.aparece(texto.texto, en: visible, distancia: largo >= 6 ? 1 : 0) { continue }
                let referencia = Referencia(categoria: zona.categoria, texto: texto.texto)
                if vistas.insert(referencia).inserted { resultado.append(referencia) }
            }
        }
        return resultado
    }

    /// Datos que la persona quería tapar y que se siguen leyendo FUERA de las zonas, porque la
    /// zona no cayó donde está el dato. `textos` es lo leído en la salida sin la marca de agua
    /// (la marca lleva una fecha y estorba al OCR). Lo que cae en una zona que la persona ha
    /// destapado es decisión suya y no cuenta.
    public static func fugas(tipo: TipoDocumento, zonas: [Zona], textos: [TextoDetectado]) -> [CategoriaCampo] {
        let activas = Set(zonas.filter { $0.activa }.map { $0.categoria })
        let destapadas = zonas.filter { !$0.activa }
        // Una fecha suelta no dice cuál es: solo cuenta si se querían tapar todas.
        let fechas = categoriasDeFecha.filter { activas.contains($0) }
        let todasLasFechas = !fechas.isEmpty && !destapadas.contains { categoriasDeFecha.contains($0.categoria) }
        var resultado: [CategoriaCampo] = []
        for ancla in Analizadores.anclas(para: tipo, en: textos) {
            if destapadas.contains(where: { $0.rect.contiene(ancla.rect.centro) }) { continue }
            let categoria: CategoriaCampo?
            if ancla.tipo == .fecha {
                categoria = todasLasFechas ? fechas[0] : nil
            } else {
                categoria = Analizadores.categoria(de: ancla.tipo).flatMap { activas.contains($0) ? $0 : nil }
            }
            if let categoria, !resultado.contains(categoria) { resultado.append(categoria) }
        }
        return resultado
    }

    /// Categorías tapadas (para apuntar en el registro), sin repetir y en orden estable.
    public static func categoriasTapadas(_ zonas: [Zona]) -> [CategoriaCampo] {
        let activas = Set(zonas.filter { $0.activa }.map { $0.categoria })
        return CategoriaCampo.allCases.filter { activas.contains($0) }
    }
}
