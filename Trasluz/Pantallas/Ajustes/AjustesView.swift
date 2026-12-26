import SwiftUI

/// P10 · Ajustes.
struct AjustesView: View {
    @Environment(EstadoApp.self) private var estado
    @Environment(\.openURL) private var abrir
    @AppStorage(Prefs.Clave.region) private var region = Prefs.regionDelSistema
    @AppStorage(Prefs.Clave.fuerza) private var fuerza = FuerzaMarca.normal.rawValue
    @AppStorage(Prefs.Clave.ladoMayor) private var ladoMayor = 2000
    @AppStorage(Prefs.Clave.idiomaMarca) private var idiomaMarca = "app"
    @AppStorage(Prefs.Clave.bloqueo) private var bloqueo = false
    @State private var confirmarBorrado = false

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section {
                    Picker(L("País de los documentos"), selection: $region) {
                        Text(L("España")).tag("ES")
                        Text(L("Reino Unido")).tag("GB")
                    }
                    .accessibilityIdentifier("ajustes.region")
                } header: {
                    Etiqueta(L("Región"))
                } footer: {
                    Text(L("Decide qué finalidades y avisos se enseñan.")).tipo(.pie, Tema.Color.tinta2)
                }
                Section {
                    Picker(L("Intensidad por defecto"), selection: $fuerza) {
                        ForEach(FuerzaMarca.allCases) { valor in
                            Text(valor.nombre).tag(valor.rawValue)
                        }
                    }
                    .accessibilityIdentifier("ajustes.intensidad")
                    Picker(L("Idioma de la marca"), selection: $idiomaMarca) {
                        Text(L("El de la app")).tag("app")
                        Text(L("Español")).tag("es")
                        Text(L("Inglés")).tag("en")
                    }
                    .accessibilityIdentifier("ajustes.idiomaMarca")
                } header: {
                    Etiqueta(L("Marca de agua"))
                }
                Section {
                    Picker(L("Tamaño máximo"), selection: $ladoMayor) {
                        Text(L("1600 px")).tag(1600)
                        Text(L("2000 px")).tag(2000)
                        Text(L("2600 px")).tag(2600)
                    }
                    .accessibilityIdentifier("ajustes.tamano")
                } header: {
                    Etiqueta(L("Salida"))
                } footer: {
                    Text(L("Lado mayor de la imagen que se comparte.")).tipo(.pie, Tema.Color.tinta2)
                }
                Section {
                    Toggle(isOn: $bloqueo) {
                        Label(L("Bloquear con Face ID o código"), systemImage: "faceid")
                    }
                    .tint(Tema.Color.acento)
                    .accessibilityIdentifier("ajustes.bloqueo")
                    Button(role: .destructive) {
                        confirmarBorrado = true
                    } label: {
                        Label(L("Borrar todos los datos"), systemImage: "trash").foregroundStyle(Tema.Color.error)
                    }
                    .accessibilityIdentifier("ajustes.borrarTodo")
                } header: {
                    Etiqueta(L("Registro"))
                }
                Section {
                    NavigationLink { AyudaView() } label: { Label(L("Ayuda y fuentes"), systemImage: "info.circle") }
                        .accessibilityIdentifier("ajustes.ayuda")
                    NavigationLink { LicenciasView() } label: { Label(L("Licencias"), systemImage: "doc.text") }
                        .accessibilityIdentifier("ajustes.licencias")
                    NavigationLink { PrivacidadView() } label: { Label(L("Privacidad"), systemImage: "hand.raised") }
                        .accessibilityIdentifier("ajustes.privacidad")
                    enlaceWeb(L("Política de privacidad"), PaginasWeb.privacidad, id: "ajustes.politica")
                    enlaceWeb(L("Soporte"), PaginasWeb.soporte, id: "ajustes.soporte")
                    enlaceWeb(L("Código fuente"), PaginasWeb.codigo, id: "ajustes.codigo")
                } header: {
                    Etiqueta(L("Sobre Trasluz"))
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("Versión %@", Bundle.main.versionVisible))
                            .accessibilityIdentifier("ajustes.version")
                        Text(L("No es una app oficial."))
                    }
                    .tipo(.pie, Tema.Color.tinta3)
                    .padding(.top, 8)
                }
                }
                .listRowBackground(Tema.Color.hoja)
            }
            .scrollContentBackground(.hidden)
            .fondoPantalla()
            .foregroundStyle(Tema.Color.tinta)
            .navigationTitle(L("Ajustes"))
            .confirmationDialog(L("¿Borrar todos los datos? Se borran el registro de copias, los avisos pendientes, los destinatarios recientes y los ajustes. No se puede deshacer."),
                                isPresented: $confirmarBorrado, titleVisibility: .visible) {
                Button(L("Borrar todo"), role: .destructive) { Task { await estado.borrarTodo() } }
                    .accessibilityIdentifier("ajustes.confirmarBorrado")
                Button(L("Cancelar"), role: .cancel) {}
            }
        }
    }

    private func enlaceWeb(_ titulo: String, _ direccion: String, id: String) -> some View {
        Button {
            if let url = URL(string: direccion) { abrir(url) }
        } label: {
            Label(titulo, systemImage: "arrow.up.right")
        }
        .accessibilityHint(L("Se abre en Safari"))
        .accessibilityIdentifier(id)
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
