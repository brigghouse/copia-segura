import Foundation

/// Decide cuándo un borde visto por la cámara lleva quieto lo suficiente para disparar solo.
public struct Estabilizador: Sendable {
    /// Fotogramas seguidos que tiene que durar.
    public let fotogramas: Int
    /// Cuánto puede moverse una esquina, en fracción del lado de la imagen.
    public let tolerancia: Double
    private var referencia: Cuadrilatero?
    private var seguidos = 0
    private var fallos = 0

    public init(fotogramas: Int = 24, tolerancia: Double = 0.015) {
        self.fotogramas = fotogramas
        self.tolerancia = tolerancia
    }

    /// De 0 a 1.
    public var progreso: Double { min(Double(seguidos) / Double(fotogramas), 1) }

    /// Añade lo visto en un fotograma. Devuelve `true` cuando ya está quieto.
    public mutating func anadir(_ borde: Cuadrilatero?) -> Bool {
        guard let borde else {
            // Vision pierde el borde algún fotograma suelto: no se empieza de cero por eso.
            fallos += 1
            if fallos > 3 { reiniciar() }
            return false
        }
        fallos = 0
        if let referencia, Self.distancia(referencia, borde) <= tolerancia {
            seguidos += 1
        } else {
            referencia = borde
            seguidos = 1
        }
        return seguidos >= fotogramas
    }

    public mutating func reiniciar() {
        referencia = nil
        seguidos = 0
        fallos = 0
    }

    /// Lo que se ha movido la esquina que más se ha movido.
    static func distancia(_ a: Cuadrilatero, _ b: Cuadrilatero) -> Double {
        zip(a.puntos, b.puntos).map { max(abs($0.x - $1.x), abs($0.y - $1.y)) }.max() ?? 0
    }
}
