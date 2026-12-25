#if canImport(UserNotifications)
import Foundation
import UserNotifications

extension Avisos {
    /// Programa un aviso local para pedir el borrado de una copia. Pide el permiso de
    /// notificaciones si hace falta; devuelve `false` si el usuario no lo concede.
    /// El título y el cuerpo los pone la interfaz, ya traducidos. No incluyas en ellos datos
    /// del documento: una notificación se ve con el teléfono bloqueado.
    public static func programar(id: UUID, fecha: Date, titulo: String, cuerpo: String) async throws -> Bool {
        let centro = UNUserNotificationCenter.current()
        guard try await centro.requestAuthorization(options: [.alert, .sound]) else { return false }
        let contenido = UNMutableNotificationContent()
        contenido.title = titulo
        contenido.body = cuerpo
        contenido.sound = .default
        let componentes = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fecha)
        let disparador = UNCalendarNotificationTrigger(dateMatching: componentes, repeats: false)
        let peticion = UNNotificationRequest(identifier: identificador(id), content: contenido, trigger: disparador)
        try await centro.add(peticion)
        return true
    }

    public static func cancelar(id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identificador(id)])
    }

    /// Cancela todos los avisos pendientes de la app.
    public static func cancelarTodos() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}
#endif
