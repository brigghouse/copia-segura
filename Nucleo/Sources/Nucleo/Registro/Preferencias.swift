import Foundation

/// Preferencias de la app sobre `UserDefaults` (PLAN 7.2). No guarda datos de documentos.
public struct Preferencias: @unchecked Sendable {
    public static let prefijo = "trasluz."
    public static let maximoRecientes = 10

    enum Clave: String, CaseIterable {
        case region, intensidad, tamano, idiomaMarca, bloqueoRegistro, bienvenidaVista, recientes
        var nombre: String { Preferencias.prefijo + rawValue }
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Región elegida, o `nil` si se sigue la del sistema.
    public var regionElegida: Region? {
        get { defaults.string(forKey: Clave.region.nombre).flatMap(Region.init(rawValue:)) }
        nonmutating set { poner(newValue?.rawValue, .region) }
    }

    /// Región efectiva: la elegida o la del sistema (GB → Reino Unido; el resto → España).
    public var region: Region {
        regionElegida ?? Region(codigoRegion: Locale.current.region?.identifier)
    }

    public var intensidad: IntensidadMarca {
        get { defaults.string(forKey: Clave.intensidad.nombre).flatMap(IntensidadMarca.init(rawValue:)) ?? .normal }
        nonmutating set { poner(newValue.rawValue, .intensidad) }
    }

    public var tamano: TamanoSalida {
        get { TamanoSalida(rawValue: defaults.integer(forKey: Clave.tamano.nombre)) ?? .normal }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Clave.tamano.nombre) }
    }

    /// Idioma de la marca elegido, o `nil` si se sigue el de la app.
    public var idiomaMarca: IdiomaMarca? {
        get { defaults.string(forKey: Clave.idiomaMarca.nombre).flatMap(IdiomaMarca.init(rawValue:)) }
        nonmutating set { poner(newValue?.rawValue, .idiomaMarca) }
    }

    public var bloqueoRegistro: Bool {
        get { defaults.bool(forKey: Clave.bloqueoRegistro.nombre) }
        nonmutating set { defaults.set(newValue, forKey: Clave.bloqueoRegistro.nombre) }
    }

    public var bienvenidaVista: Bool {
        get { defaults.bool(forKey: Clave.bienvenidaVista.nombre) }
        nonmutating set { defaults.set(newValue, forKey: Clave.bienvenidaVista.nombre) }
    }

    /// Últimos destinatarios, el más reciente primero (máx. 10).
    public var destinatariosRecientes: [String] {
        defaults.stringArray(forKey: Clave.recientes.nombre) ?? []
    }

    public func anotarDestinatario(_ nombre: String) {
        let limpio = TextoMarca.limpiar(nombre)
        guard !limpio.isEmpty else { return }
        var lista = destinatariosRecientes.filter { AlmacenRegistro.plegar($0) != AlmacenRegistro.plegar(limpio) }
        lista.insert(limpio, at: 0)
        defaults.set(Array(lista.prefix(Self.maximoRecientes)), forKey: Clave.recientes.nombre)
    }

    public func borrarRecientes() {
        defaults.removeObject(forKey: Clave.recientes.nombre)
    }

    /// Quita todas las preferencias de Trasluz.
    public func borrarTodo() {
        for clave in Clave.allCases { defaults.removeObject(forKey: clave.nombre) }
    }

    private func poner(_ valor: String?, _ clave: Clave) {
        if let valor {
            defaults.set(valor, forKey: clave.nombre)
        } else {
            defaults.removeObject(forKey: clave.nombre)
        }
    }
}
