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

    /// Zonas de un documento: plantilla del tipo, corregida con lo leído por el OCR, más las
    /// caras y los códigos de barras. `finalidad` decide cuáles salen activas.
    public static func zonasDocumento(tipo: TipoDocumento, finalidad: Finalidad?, deteccion: Deteccion) -> [Zona] {
        zonasDocumento(tipo: tipo, plantilla: Catalogo.plantilla(tipo), finalidad: finalidad, deteccion: deteccion)
    }

    public static func zonasDocumento(
        tipo: TipoDocumento, plantilla: Plantilla?, finalidad: Finalidad?, deteccion: Deteccion
    ) -> [Zona] {
        let anclas = Analizadores.anclas(para: tipo, en: deteccion.textos)
        var usadas = Set<Int>()
        var carasUsadas = Set<Int>()
        var zonas: [Zona] = []

        for campo in plantilla?.campos ?? [] {
            var rect = campo.rect
            let alcance = campo.rect.ampliado(fraccion: 0.5)
            for (i, ancla) in anclas.enumerated() {
                let categoria = Analizadores.categoria(de: ancla.tipo)
                let casa: Bool
                if ancla.tipo == .fecha {
                    casa = categoriasDeFecha.contains(campo.categoria)
                } else {
                    casa = categoria == campo.categoria
                }
                guard casa else { continue }
                // La MRZ ocupa todo el ancho: basta con que se solape con el alcance.
                let dentro = ancla.tipo == .mrz
                    ? alcance.interseccion(ancla.rect) != nil
                    : alcance.contiene(ancla.rect.centro)
                if dentro {
                    rect = rect.union(ancla.rect)
                    usadas.insert(i)
                }
            }
            if campo.categoria == .foto {
                for (i, cara) in deteccion.caras.enumerated() where alcance.contiene(cara.centro) {
                    rect = rect.union(cara)
                    carasUsadas.insert(i)
                }
            }
            zonas.append(Zona(
                rect: rect.ampliado(margen: campo.margen).recortado, categoria: campo.categoria,
                origen: .plantilla, activa: finalidad?.tapa(campo.categoria) ?? false, estilo: .opaco))
        }

        // Lo reconocido fuera de toda plantilla crea zona propia.
        for (i, ancla) in anclas.enumerated() where !usadas.contains(i) {
            let categoria: CategoriaCampo
            if ancla.tipo == .fecha {
                // Una fecha suelta no se sabe de qué es: solo se propone si no hay plantilla.
                guard plantilla == nil else { continue }
                categoria = .otro
            } else {
                categoria = Analizadores.categoria(de: ancla.tipo) ?? .otro
            }
            zonas.append(Zona(
                rect: ancla.rect.ampliado(margen: 0.01).recortado, categoria: categoria, origen: .ocr,
                activa: finalidad?.tapa(categoria) ?? false, estilo: .opaco))
        }

        // Una cara fuera del hueco de la foto (documento sin plantilla, foto secundaria).
        for (i, cara) in deteccion.caras.enumerated() where !carasUsadas.contains(i) {
            zonas.append(Zona(
                rect: cara.recortado, categoria: .foto, origen: .cara, activa: finalidad?.tapa(.foto) ?? false,
                estilo: .opaco))
        }

        for codigo in deteccion.codigos {
            let rect = codigo.ampliado(margen: 0.01).recortado
            // Si ya hay una zona de plantilla para el código que lo cubre, no se repite.
            if zonas.contains(where: { $0.categoria == .codigoBarras && $0.rect.contiene(codigo) }) { continue }
            zonas.append(Zona(
                rect: rect, categoria: .codigoBarras, origen: .codigo,
                activa: finalidad?.tapa(.codigoBarras) ?? false, estilo: .opaco))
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
            zonas.append(Zona(rect: cara.recortado, categoria: .cara, origen: .cara, activa: true, estilo: .opaco))
        }
        let matriculas = Analizadores.matriculas(en: deteccion.textos, regiones: regiones)
        var rectsMatricula: [RectNorm] = []
        for matricula in matriculas {
            let rect = matricula.rect.ampliado(fraccion: 0.15).recortado
            if rectsMatricula.contains(where: { $0.contiene(matricula.rect.centro) }) { continue }
            rectsMatricula.append(rect)
            zonas.append(Zona(rect: rect, categoria: .matricula, origen: .matricula, activa: true, estilo: .opaco))
        }
        for texto in deteccion.textos {
            if rectsMatricula.contains(where: { $0.contiene(texto.rect.centro) && $0.contiene(texto.rect) }) { continue }
            zonas.append(Zona(
                rect: texto.rect.ampliado(margen: 0.005).recortado, categoria: .texto, origen: .ocr,
                activa: false, estilo: .opaco))
        }
        for codigo in deteccion.codigos {
            zonas.append(Zona(
                rect: codigo.ampliado(margen: 0.01).recortado, categoria: .codigoBarras, origen: .codigo,
                activa: false, estilo: .opaco))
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

    /// Categorías tapadas (para apuntar en el registro), sin repetir y en orden estable.
    public static func categoriasTapadas(_ zonas: [Zona]) -> [CategoriaCampo] {
        let activas = Set(zonas.filter { $0.activa }.map { $0.categoria })
        return CategoriaCampo.allCases.filter { activas.contains($0) }
    }
}
