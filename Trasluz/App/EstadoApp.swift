import CoreGraphics
import Foundation
import LocalAuthentication
import Observation
import UserNotifications

/// Preferencias guardadas en `UserDefaults`. Las mismas claves se usan con `@AppStorage` en Ajustes.
enum Prefs {
    enum Clave {
        static let region = "region"
        static let fuerza = "marca.fuerza"
        static let ladoMayor = "salida.ladoMayor"
        static let idiomaMarca = "marca.idioma"
        static let bloqueo = "registro.bloqueo"
        static let recientes = "destinatarios.recientes"
        static let todas = [region, fuerza, ladoMayor, idiomaMarca, bloqueo, recientes]
    }

    private static var almacen: UserDefaults { .standard }

    /// «ES» o «GB». Sin elegir, sale de la región del sistema.
    static var region: String {
        if let guardada = almacen.string(forKey: Clave.region), ["ES", "GB"].contains(guardada) { return guardada }
        return regionDelSistema
    }

    static var regionDelSistema: String {
        Locale.current.region?.identifier == "GB" ? "GB" : "ES"
    }

    static var fuerza: FuerzaMarca {
        FuerzaMarca(rawValue: almacen.string(forKey: Clave.fuerza) ?? "") ?? .normal
    }

    static var ladoMayor: Int {
        let valor = almacen.integer(forKey: Clave.ladoMayor)
        return [1600, 2000, 2600].contains(valor) ? valor : 2000
    }

    /// La preferencia vale «app», «es» o «en».
    static var marcaEnIngles: Bool {
        switch almacen.string(forKey: Clave.idiomaMarca) ?? "app" {
        case "es": return false
        case "en": return true
        default: return Bundle.main.preferredLocalizations.first?.hasPrefix("en") ?? false
        }
    }

    /// Se lee solo de lo guardado por la app: `UserDefaults` deja que un argumento de arranque
    /// (`-registro.bloqueo NO`) tape el valor guardado, y con él se abriría el registro sin Face ID.
    static var bloqueo: Bool {
        guard let id = Bundle.main.bundleIdentifier else { return almacen.bool(forKey: Clave.bloqueo) }
        return almacen.persistentDomain(forName: id)?[Clave.bloqueo] as? Bool ?? false
    }

    static var recientes: [String] { almacen.stringArray(forKey: Clave.recientes) ?? [] }

    static func recordar(destinatario: String) {
        let limpio = destinatario.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !limpio.isEmpty else { return }
        var lista = recientes.filter { $0.caseInsensitiveCompare(limpio) != .orderedSame }
        lista.insert(limpio, at: 0)
        almacen.set(Array(lista.prefix(10)), forKey: Clave.recientes)
    }

    static func borrarTodas() {
        for clave in Clave.todas { almacen.removeObject(forKey: clave) }
    }
}

/// Comprobación de identidad del dispositivo; tras un protocolo para poder simularla en pruebas.
protocol Autenticador: Sendable {
    func autenticar(motivo: String) async -> Bool
}

struct AutenticadorDelSistema: Autenticador {
    func autenticar(motivo: String) async -> Bool {
        let contexto = LAContext()
        var fallo: NSError?
        guard contexto.canEvaluatePolicy(.deviceOwnerAuthentication, error: &fallo) else {
            // Sin código ni biometría configurados no hay con qué bloquear: se deja pasar.
            return true
        }
        return (try? await contexto.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: motivo)) ?? false
    }
}

/// Avisos locales para acordarse de pedir el borrado de una copia.
enum Recordatorios {
    static func programar(para apunte: Apunte) async -> Bool {
        guard let fecha = apunte.avisoBorrado else { return true }
        let centro = UNUserNotificationCenter.current()
        guard (try? await centro.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let contenido = UNMutableNotificationContent()
        contenido.title = L("Pide que borren tu copia")
        contenido.body = L("Entregaste una copia a %@ (%@). Ya puedes pedir que la borren.", apunte.destinatario, apunte.codigo)
        contenido.sound = .default
        let partes = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fecha)
        let disparador = UNCalendarNotificationTrigger(dateMatching: partes, repeats: false)
        let peticion = UNNotificationRequest(identifier: apunte.id.uuidString, content: contenido, trigger: disparador)
        do {
            try await centro.add(peticion)
            return true
        } catch {
            return false
        }
    }

    static func cancelar(_ id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString])
    }

    static func cancelarTodos() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}

/// Estado compartido de la app: el motor, el registro en memoria y el bloqueo.
@MainActor
@Observable
final class EstadoApp {
    let motor: any Motor
    let autenticador: any Autenticador
    private(set) var apuntes: [Apunte] = []
    private(set) var registroDesbloqueado = false
    /// El documento de muestra ya tapado y marcado, para enseñar el resultado cuando no hay copias.
    private(set) var ejemplo: CGImage?
    private var muestraDelEjemplo: String?

    init(motor: any Motor = MotorNucleo(), autenticador: any Autenticador = AutenticadorDelSistema()) {
        self.motor = motor
        self.autenticador = autenticador
    }

    var registroBloqueado: Bool { Prefs.bloqueo && !registroDesbloqueado }

    func recargar() async {
        apuntes = await motor.apuntes()
    }

    /// La muestra que toca según el país elegido.
    var muestraDeEjemplo: MuestraInfo? {
        let id = Prefs.region == "GB" ? "documento.pasaporteGB" : "documento.dniAnverso"
        return motor.muestras().first { $0.id == id }
    }

    func prepararEjemplo() async {
        guard let muestra = muestraDeEjemplo, muestra.id != muestraDelEjemplo, let clase = muestra.clase,
              let entrada = try? await motor.cargarMuestra(muestra),
              let proposito = motor.propositos(region: Prefs.region).first else { return }
        var zonas = await motor.zonasDocumento(en: entrada, clase: clase)
        for i in zonas.indices { zonas[i].activa = proposito.tapa.contains(zonas[i].campo) }
        let marca = DatosMarca(destinatario: L("Inmobiliaria Ejemplo"), finalidad: proposito.nombre, fecha: Date(),
                               codigo: motor.nuevoCodigo(), fuerza: .normal, grises: false, enIngles: Prefs.marcaEnIngles)
        muestraDelEjemplo = muestra.id
        ejemplo = await motor.componer(PaginaCopia(carga: entrada, zonas: zonas, marca: marca, grises: false, clase: clase), ladoMayor: 1600)
    }

    func desbloquear() async {
        registroDesbloqueado = await autenticador.autenticar(motivo: L("Desbloquear el registro de copias"))
    }

    func bloquear() {
        registroDesbloqueado = false
    }

    func guardar(_ apunte: Apunte) async -> Bool {
        do {
            try await motor.guardar(apunte)
            await recargar()
            return true
        } catch {
            return false
        }
    }

    func eliminar(_ apunte: Apunte) async {
        Recordatorios.cancelar(apunte.id)
        try? await motor.eliminar(apunte.id)
        await recargar()
    }

    /// Deja la app como recién instalada: sin registro, sin preferencias, sin avisos, sin temporales.
    func borrarTodo() async {
        Recordatorios.cancelarTodos()
        await motor.borrarTodo()
        motor.limpiarTemporales()
        Prefs.borrarTodas()
        registroDesbloqueado = false
        await recargar()
    }
}
