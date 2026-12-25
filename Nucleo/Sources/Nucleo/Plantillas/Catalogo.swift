import Foundation

/// Plantillas de documentos y finalidades (PLAN 7.3 y 7.4). Los datos son dos JSON
/// empaquetados con el núcleo (`Recursos/Datos`); se validan al cargarlos.
public enum Catalogo {
    struct Datos: Sendable {
        var plantillas: [TipoDocumento: [Plantilla]]
        var finalidades: [Finalidad]
        var error: String?
    }

    static let datos: Datos = cargarEmpaquetados()

    /// Texto del error de carga de los datos empaquetados, o `nil` si todo es válido.
    public static var errorDeCarga: String? { datos.error }

    /// Plantilla principal de un tipo de documento. `nil` para `.otro`.
    public static func plantilla(_ tipo: TipoDocumento) -> Plantilla? { datos.plantillas[tipo]?.first }

    /// Todos los modelos conocidos de un tipo (p. ej. DNI 4.0 y DNI 3.0), el principal primero.
    public static func modelos(_ tipo: TipoDocumento) -> [Plantilla] { datos.plantillas[tipo] ?? [] }

    public static var plantillas: [Plantilla] {
        TipoDocumento.allCases.compactMap { plantilla($0) }
    }

    /// Todas las finalidades, en el orden del plan.
    public static var finalidades: [Finalidad] { datos.finalidades }

    public static func finalidades(region: Region) -> [Finalidad] {
        datos.finalidades.filter { $0.regiones.contains(region.rawValue) }
    }

    public static func finalidad(id: String) -> Finalidad? {
        datos.finalidades.first { $0.id == id }
    }

    public static func tipos(region: Region) -> [TipoDocumento] {
        TipoDocumento.allCases.filter { $0.regiones.contains(region) }
    }

    // MARK: Carga y validación

    /// Decodifica y valida un JSON de plantillas (una lista).
    public static func cargarPlantillas(_ json: Data) throws -> [Plantilla] {
        let plantillas: [Plantilla]
        do {
            plantillas = try JSONDecoder().decode([Plantilla].self, from: json)
        } catch {
            throw ErrorNucleo.datosNoValidos("Plantillas: el JSON no se puede leer (\(descripcion(error)))")
        }
        var tipos = Set<String>()
        for plantilla in plantillas {
            guard tipos.insert(plantilla.tipo.rawValue + "/" + (plantilla.variante ?? "")).inserted else {
                throw ErrorNucleo.datosNoValidos("Plantillas: el tipo \(plantilla.tipo.rawValue) está repetido")
            }
            try validar(plantilla)
        }
        return plantillas
    }

    /// Rectángulos dentro de 0...1 y con tamaño, ids únicos, proporción positiva.
    public static func validar(_ plantilla: Plantilla) throws {
        let nombre = plantilla.tipo.rawValue
        guard plantilla.proporcion > 0 else {
            throw ErrorNucleo.datosNoValidos("Plantilla \(nombre): la proporción debe ser positiva")
        }
        guard !plantilla.campos.isEmpty else {
            throw ErrorNucleo.datosNoValidos("Plantilla \(nombre): no tiene campos")
        }
        var ids = Set<String>()
        for campo in plantilla.campos {
            guard ids.insert(campo.id).inserted else {
                throw ErrorNucleo.datosNoValidos("Plantilla \(nombre): el id \(campo.id) está repetido")
            }
            guard campo.rect.dentroDeLaImagen, !campo.rect.vacio else {
                throw ErrorNucleo.datosNoValidos("Plantilla \(nombre): el campo \(campo.id) se sale de 0...1 o está vacío")
            }
            guard campo.margen >= 0, campo.margen <= 0.2 else {
                throw ErrorNucleo.datosNoValidos("Plantilla \(nombre): el margen de \(campo.id) no está entre 0 y 0,2")
            }
        }
    }

    /// Decodifica y valida un JSON de finalidades (una lista).
    public static func cargarFinalidades(_ json: Data) throws -> [Finalidad] {
        let finalidades: [Finalidad]
        do {
            finalidades = try JSONDecoder().decode([Finalidad].self, from: json)
        } catch {
            throw ErrorNucleo.datosNoValidos("Finalidades: el JSON no se puede leer (\(descripcion(error)))")
        }
        var ids = Set<String>()
        let regionesValidas = Set(Region.allCases.map { $0.rawValue })
        for finalidad in finalidades {
            guard !finalidad.id.isEmpty, ids.insert(finalidad.id).inserted else {
                throw ErrorNucleo.datosNoValidos("Finalidades: el id «\(finalidad.id)» está vacío o repetido")
            }
            guard !finalidad.claveNombre.isEmpty, !finalidad.nombreEN.isEmpty else {
                throw ErrorNucleo.datosNoValidos("Finalidad \(finalidad.id): falta el nombre")
            }
            guard !finalidad.regiones.isEmpty, finalidad.regiones.allSatisfy({ regionesValidas.contains($0) }) else {
                throw ErrorNucleo.datosNoValidos("Finalidad \(finalidad.id): regiones no válidas")
            }
            if finalidad.copiaCompleta && !finalidad.categoriasTapadas.isEmpty {
                throw ErrorNucleo.datosNoValidos("Finalidad \(finalidad.id): una copia completa no tapa categorías")
            }
            if (finalidad.claveAviso == nil) != (finalidad.avisoEN == nil) {
                throw ErrorNucleo.datosNoValidos("Finalidad \(finalidad.id): el aviso debe estar en los dos idiomas")
            }
        }
        return finalidades
    }

    static func descripcion(_ error: Error) -> String {
        if let decodificacion = error as? DecodingError {
            switch decodificacion {
            case .dataCorrupted(let contexto): return "dato no válido en \(ruta(contexto)): \(contexto.debugDescription)"
            case .keyNotFound(let clave, let contexto): return "falta la clave «\(clave.stringValue)» en \(ruta(contexto))"
            case .typeMismatch(_, let contexto): return "tipo incorrecto en \(ruta(contexto))"
            case .valueNotFound(_, let contexto): return "falta un valor en \(ruta(contexto))"
            @unknown default: return "error de decodificación"
            }
        }
        return "error de lectura"
    }

    static func ruta(_ contexto: DecodingError.Context) -> String {
        let partes = contexto.codingPath.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }
        return partes.isEmpty ? "la raíz" : partes.joined(separator: ".")
    }

    static func cargarEmpaquetados() -> Datos {
        var datos = Datos(plantillas: [:], finalidades: [], error: nil)
        do {
            guard let urlPlantillas = Bundle.module.url(forResource: "Plantillas", withExtension: "json"),
                  let urlFinalidades = Bundle.module.url(forResource: "Finalidades", withExtension: "json") else {
                throw ErrorNucleo.datosNoValidos("Faltan los datos empaquetados del núcleo")
            }
            let plantillas = try cargarPlantillas(Data(contentsOf: urlPlantillas))
            for plantilla in plantillas { datos.plantillas[plantilla.tipo, default: []].append(plantilla) }
            datos.finalidades = try cargarFinalidades(Data(contentsOf: urlFinalidades))
        } catch ErrorNucleo.datosNoValidos(let texto) {
            datos.error = texto
        } catch {
            datos.error = "No se pudieron leer los datos empaquetados"
        }
        return datos
    }
}
