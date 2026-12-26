import SwiftUI

@main
struct TrasluzApp: App {
    @State private var estado: EstadoApp

    init() {
        Tipografia.registrar()
        #if DEBUG
        ModoPrueba.preparar()
        #endif
        let inicial = EstadoApp()
        // Los temporales de un flujo anterior no sobreviven a un arranque.
        inicial.motor.limpiarTemporales()
        _estado = State(initialValue: inicial)
        Cortina.compartida.vigilar()
    }

    var body: some Scene {
        WindowGroup {
            RaizView()
                .environment(estado)
                .tint(Tema.Color.acento)
                .preferredColorScheme(ModoPrueba.oscuro ? .dark : nil)
        }
    }
}

/// Ganchos para las pruebas de interfaz. Solo actúan en compilaciones de depuración.
enum ModoPrueba {
    static var activo: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-pruebasInterfaz")
        #else
        return false
        #endif
    }

    /// Las capturas en oscuro: cambiar el aspecto del simulador desde la prueba no surte efecto.
    static var oscuro: Bool {
        #if DEBUG
        return activo && ProcessInfo.processInfo.arguments.contains("-oscuro")
        #else
        return false
        #endif
    }

    /// Imagen que la prueba de interfaz trae en sus recursos (ruta o datos en base64).
    static var imagenDePrueba: Data? {
        #if DEBUG
        let entorno = ProcessInfo.processInfo.environment
        if let ruta = entorno["TRASLUZ_IMAGEN_PRUEBA"], let datos = FileManager.default.contents(atPath: ruta) {
            return datos
        }
        if let base64 = entorno["TRASLUZ_IMAGEN_PRUEBA_B64"], let datos = Data(base64Encoded: base64) {
            return datos
        }
        #endif
        return nil
    }

    #if DEBUG
    static func preparar() {
        let argumentos = ProcessInfo.processInfo.arguments
        guard argumentos.contains("-pruebasInterfaz") else { return }
        if argumentos.contains("-reiniciar") {
            Prefs.borrarTodas()
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            try? FileManager.default.removeItem(at: base.appendingPathComponent("registro.json"))
            try? FileManager.default.removeItem(at: base.appendingPathComponent("Trasluz", isDirectory: true))
        }
        if !argumentos.contains("-conBienvenida") {
            UserDefaults.standard.set(true, forKey: Prefs.Clave.bienvenidaVista)
        }
    }
    #endif
}
