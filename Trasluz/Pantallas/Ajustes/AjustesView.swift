import SwiftUI

/// Ajustes, en una hoja desde Inicio.
struct AjustesView: View {
    @Environment(EstadoApp.self) private var estado
    @Environment(\.dismiss) private var cerrar
    @AppStorage(Prefs.Clave.region) private var region = Prefs.regionDelSistema
    @AppStorage(Prefs.Clave.fuerza) private var fuerza = FuerzaMarca.normal.rawValue
    @AppStorage(Prefs.Clave.ladoMayor) private var ladoMayor = 2000
    @AppStorage(Prefs.Clave.idiomaMarca) private var idiomaMarca = "app"
    @AppStorage(Prefs.Clave.bloqueo) private var bloqueo = false
    @State private var confirmarBorrado = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(L("País de los documentos"), selection: $region) {
                        Text(L("España")).tag("ES")
                        Text(L("Reino Unido")).tag("GB")
                    }
                    .accessibilityIdentifier("ajustes.region")
                    Picker(L("Tamaño máximo"), selection: $ladoMayor) {
                        Text(L("1600 px")).tag(1600)
                        Text(L("2000 px")).tag(2000)
                        Text(L("2600 px")).tag(2600)
                    }
                    .accessibilityIdentifier("ajustes.tamano")
                }
                Section {
                    Picker(L("Intensidad"), selection: $fuerza) {
                        ForEach(FuerzaMarca.allCases) { Text($0.nombre).tag($0.rawValue) }
                    }
                    .accessibilityIdentifier("ajustes.intensidad")
                    Picker(L("Idioma"), selection: $idiomaMarca) {
                        Text(L("El de la app")).tag("app")
                        Text(L("Español")).tag("es")
                        Text(L("Inglés")).tag("en")
                    }
                    .accessibilityIdentifier("ajustes.idiomaMarca")
                } header: {
                    Text(L("Marca de agua")).textCase(nil)
                }
                Section {
                    Toggle(L("Bloquear con Face ID o código"), isOn: $bloqueo)
                        .tint(Tema.relleno)
                        .accessibilityIdentifier("ajustes.bloqueo")
                    Button(L("Borrar todos los datos"), role: .destructive) { confirmarBorrado = true }
                        .accessibilityIdentifier("ajustes.borrarTodo")
                } header: {
                    Text(L("Copias entregadas")).textCase(nil)
                }
                Section {
                    NavigationLink(L("Ayuda y fuentes")) { AyudaView() }
                        .accessibilityIdentifier("ajustes.ayuda")
                    NavigationLink(L("Privacidad")) { PrivacidadView() }
                        .accessibilityIdentifier("ajustes.privacidad")
                    NavigationLink(L("Licencias")) { LicenciasView() }
                        .accessibilityIdentifier("ajustes.licencias")
                    enlaceWeb(L("Política de privacidad"), PaginasWeb.privacidad, id: "ajustes.politica")
                    enlaceWeb(L("Soporte"), PaginasWeb.soporte, id: "ajustes.soporte")
                    enlaceWeb(L("Código fuente"), PaginasWeb.codigo, id: "ajustes.codigo")
                } footer: {
                    Text(L("Versión %@. No es una app oficial.", Bundle.main.versionVisible))
                        .accessibilityIdentifier("ajustes.version")
                }
            }
            .navigationTitle(L("Ajustes"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Listo")) { cerrar() }
                        .accessibilityIdentifier("ajustes.listo")
                }
            }
            .confirmationDialog(L("¿Borrar todos los datos? Se borran el registro de copias, los avisos pendientes, los destinatarios recientes y los ajustes. No se puede deshacer."),
                                isPresented: $confirmarBorrado, titleVisibility: .visible) {
                Button(L("Borrar todo"), role: .destructive) { Task { await estado.borrarTodo() } }
                    .accessibilityIdentifier("ajustes.confirmarBorrado")
                Button(L("Cancelar"), role: .cancel) {}
            }
        }
    }

    @ViewBuilder
    private func enlaceWeb(_ titulo: String, _ direccion: String, id: String) -> some View {
        if let url = URL(string: direccion) { EnlaceSafari(titulo: titulo, url: url).accessibilityIdentifier(id) }
    }
}

/// Fila que abre una página en Safari.
struct EnlaceSafari: View {
    let titulo: String
    var detalle: String?
    let url: URL

    var body: some View {
        Link(destination: url) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(titulo).foregroundStyle(.primary)
                    if let detalle { Text(detalle).font(.subheadline).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 12)
                Image(systemName: "arrow.up.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .tint(.primary)
        .accessibilityHint(L("Se abre en Safari"))
    }
}

/// Páginas públicas de la app (carpeta `docs/`, servida por GitHub Pages). App Review exige que la
/// política de privacidad se pueda abrir desde la app (directriz 5.1.1).
enum PaginasWeb {
    private static let base = "https://brigghouse.github.io/copia-segura/"
    private static var enEspanol: Bool { Bundle.main.preferredLocalizations.first?.hasPrefix("es") ?? true }

    static var privacidad: String { base + (enEspanol ? "privacidad.html" : "privacy.html") }
    static let soporte = base + "soporte.html"
    static let codigo = "https://github.com/brigghouse/copia-segura"
}

extension Bundle {
    /// Versión de la app tal como se enseña al usuario, por ejemplo «0.1.0 (1)».
    var versionVisible: String {
        let version = object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let compilacion = object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(version) (\(compilacion))"
    }
}
