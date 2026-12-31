// App mínima para probar el propio robot: cada pieza existe para que una orden tenga algo que encontrar.
// Se compila en el Mac con encender.py cuando se lanza robot.yml con solo=_robot. No va en ninguna app.
import OSLog
import SwiftUI
import UserNotifications

@main struct Ensayo: App { var body: some Scene { WindowGroup { Pantalla() } } }

struct Pantalla: View {
    @State private var aviso = "Sin aviso"
    @State private var red = "Red sin probar"
    @State private var dia = "Día sin mirar"
    @State private var luz = "apagada"
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Robot de ensayo").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Button("Programar aviso") { Task { await programar() } }.buttonStyle(.bordered)
                Text(aviso)
                Button("Escribir registro") { Logger(subsystem: "ensayo", category: "robot").notice("ENSAYO escrito") }.buttonStyle(.bordered)
                Button("Pedir internet") { Task { await pedir() } }.buttonStyle(.bordered)
                Text(red)
                Button("Mirar fecha") { dia = "Hoy es " + Date.now.formatted(.iso8601.year().month().day()) }.buttonStyle(.bordered)
                Text(dia)
                Button("Luz \(luz)") { luz = luz == "apagada" ? "encendida" : "apagada" }.buttonStyle(.bordered)
                Text("Este texto gris se lee mal").foregroundStyle(Color(red: 0.72, green: 0.72, blue: 0.72))
                Text("Este texto se corta porque no cabe").lineLimit(1).frame(width: 150, alignment: .leading)
                Text("Solo se corta con letra grande").lineLimit(1)
                Button("Mini") {}.font(.caption2).frame(height: 14)
                Text("Final de la pantalla").padding(.top, 500)
            }.padding().frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    func programar() async {
        let c = UNUserNotificationCenter.current()
        guard (try? await c.requestAuthorization(options: [.alert, .sound])) == true else { aviso = "Aviso denegado"; return }
        let t = UNMutableNotificationContent(); t.title = "Aviso de ensayo"; t.body = "Llega solo a las diez y media"
        var d = DateComponents(); d.hour = 22; d.minute = 30
        do { try await c.add(UNNotificationRequest(identifier: "uno", content: t, trigger: UNCalendarNotificationTrigger(dateMatching: d, repeats: true))); aviso = "Aviso puesto" } catch { aviso = "Aviso roto" }
    }

    func pedir() async {
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 20
        do { _ = try await URLSession(configuration: c).data(from: URL(string: "https://example.com")!); red = "Con red" } catch { red = "Sin red" }
    }
}
