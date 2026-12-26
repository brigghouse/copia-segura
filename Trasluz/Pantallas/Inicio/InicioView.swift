import SwiftUI

/// Formatos de fecha comunes de la interfaz.
enum Fechas {
    static func corta(_ fecha: Date) -> String {
        fecha.formatted(date: .abbreviated, time: .omitted)
    }

    static func diaYMes(_ fecha: Date) -> String {
        fecha.formatted(.dateTime.day().month(.abbreviated))
    }

    static func mes(_ fecha: Date) -> String {
        let texto = fecha.formatted(.dateTime.month(.wide).year())
        return texto.prefix(1).uppercased() + texto.dropFirst()
    }
}

/// Única pantalla de la raíz: empezar una copia y ver las que ya se han entregado.
struct InicioView: View {
    @Environment(EstadoApp.self) private var estado
    @Environment(\.scenePhase) private var fase
    @Environment(\.dynamicTypeSize) private var tamano
    /// Flujo que está eligiendo imagen, el que ya la tiene y el que está abierto.
    @State private var origen: ModeloFlujo?
    @State private var elegido: ModeloFlujo?
    @State private var flujo: ModeloFlujo?
    @State private var busqueda = ""
    @State private var verAjustes = false
    @State private var porEliminar: Apunte?
    @State private var csv: ArchivoCompartible?
    @State private var falloCSV = false

    private var hayRegistro: Bool { !estado.registroBloqueado && !estado.apuntes.isEmpty }
    private var buscando: Bool { !normalizar(busqueda).isEmpty }

    private func normalizar(_ texto: String) -> String {
        texto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filtrados: [Apunte] {
        let texto = normalizar(busqueda)
        guard !texto.isEmpty else { return estado.apuntes }
        return estado.apuntes.filter {
            normalizar($0.destinatario).contains(texto) || normalizar($0.finalidad).contains(texto) || normalizar($0.codigo).contains(texto)
        }
    }

    private var porMes: [(mes: String, apuntes: [Apunte])] {
        var grupos: [(mes: String, apuntes: [Apunte])] = []
        for apunte in filtrados {
            let mes = Fechas.mes(apunte.fecha)
            if grupos.last?.mes == mes {
                grupos[grupos.count - 1].apuntes.append(apunte)
            } else {
                grupos.append((mes, [apunte]))
            }
        }
        return grupos
    }

    var body: some View {
        NavigationStack {
            List {
                if !buscando { acciones }
                if estado.registroBloqueado {
                    bloqueado
                } else if estado.apuntes.isEmpty {
                    ejemplo
                } else {
                    copias
                }
            }
            .overlay {
                if hayRegistro, buscando, filtrados.isEmpty { ContentUnavailableView.search(text: busqueda) }
            }
            .modifier(ConBusqueda(activa: hayRegistro, texto: $busqueda))
            .navigationTitle(Text(verbatim: "Trasluz"))
            .navigationDestination(for: UUID.self) { DetalleView(id: $0) }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if hayRegistro {
                        Menu {
                            Button { exportar() } label: { Label(L("Exportar el registro"), systemImage: "square.and.arrow.up") }
                        } label: {
                            Label(L("Más acciones"), systemImage: "ellipsis")
                        }
                        .accessibilityIdentifier("registro.menu")
                    }
                    Button { verAjustes = true } label: { Label(L("Ajustes"), systemImage: "gearshape") }
                        .accessibilityIdentifier("inicio.ajustes")
                }
            }
        }
        .task { await estado.recargar() }
        .onChange(of: fase) { _, nueva in
            if nueva == .background { estado.bloquear() }
        }
        .sheet(item: $origen, onDismiss: abrirElegido) { modelo in
            NavigationStack {
                OrigenView(modelo: modelo, alAbrir: {
                    elegido = modelo
                    origen = nil
                }, alCancelar: { origen = nil })
            }
            .presentationDetents(tamano.isAccessibilitySize ? [.large] : [.medium, .large])
            .presentationBackground(Color(.systemGroupedBackground))
        }
        .fullScreenCover(item: $flujo, onDismiss: { Task { await estado.recargar() } }) { FlujoView(modelo: $0) }
        .sheet(isPresented: $verAjustes, onDismiss: { Task { await estado.prepararEjemplo() } }) { AjustesView() }
        .sheet(item: $csv) { archivo in
            HojaCompartir(elementos: [archivo.url]) { _ in csv = nil }
        }
        .alert(L("No he podido exportar el registro."), isPresented: $falloCSV) {
            Button(L("Aceptar"), role: .cancel) {}
        }
        .confirmationDialog(L("¿Eliminar esta copia del registro?"), isPresented: Binding(get: { porEliminar != nil }, set: { if !$0 { porEliminar = nil } }),
                            titleVisibility: .visible) {
            Button(L("Eliminar"), role: .destructive) {
                if let apunte = porEliminar { Task { await estado.eliminar(apunte) } }
                porEliminar = nil
            }
            Button(L("Cancelar"), role: .cancel) { porEliminar = nil }
        }
    }

    // MARK: Empezar

    private var acciones: some View {
        Section {
            let disposicion = tamano.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
            disposicion {
                BotonGrande(simbolo: "person.text.rectangle", titulo: L("Documento"), pie: L("DNI, pasaporte, permiso")) {
                    origen = ModeloFlujo(modo: .documento, motor: estado.motor)
                }
                .accessibilityIdentifier("inicio.documento")
                BotonGrande(simbolo: "photo", titulo: L("Foto"), pie: L("Matrículas, caras, ubicación")) {
                    origen = ModeloFlujo(modo: .foto, motor: estado.motor)
                }
                .accessibilityIdentifier("inicio.foto")
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    private func abrirElegido() {
        flujo = elegido
        elegido = nil
    }

    // MARK: Sin copias

    private var ejemplo: some View {
        Section {
            Button {
                guard let muestra = estado.muestraDeEjemplo else { return }
                let modelo = ModeloFlujo(modo: .documento, motor: estado.motor)
                Task { if await modelo.usar(muestra: muestra) { flujo = modelo } }
            } label: {
                VStack(spacing: 14) {
                    Group {
                        if let imagen = estado.ejemplo {
                            Image(decorative: imagen, scale: 1).resizable().scaledToFit().comoTarjeta(radio: 11)
                        } else {
                            Color.clear.aspectRatio(1.586, contentMode: .fit)
                        }
                    }
                    HStack {
                        Text(L("Probar con este ejemplo")).foregroundStyle(Tema.acento)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L("Probar con este ejemplo"))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("inicio.ejemplo")
        } footer: {
            Text(L("Todo pasa en el iPhone. Las imágenes no se guardan ni salen de aquí si tú no las compartes."))
        }
        .task { await estado.prepararEjemplo() }
    }

    // MARK: Copias entregadas

    private var copias: some View {
        ForEach(porMes, id: \.mes) { grupo in
            Section {
                ForEach(grupo.apuntes) { apunte in
                    NavigationLink(value: apunte.id) { FilaApunte(apunte: apunte) }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) { porEliminar = apunte } label: { Label(L("Eliminar"), systemImage: "trash") }
                                .tint(.red)
                        }
                        .accessibilityIdentifier("registro.fila")
                }
            } header: {
                Text(grupo.mes).textCase(nil)
            }
        }
    }

    private var bloqueado: some View {
        Section {
            Button { Task { await estado.desbloquear() } } label: {
                Label(L("Ver las copias entregadas"), systemImage: "lock")
            }
            .accessibilityIdentifier("registro.desbloquear")
        }
    }

    private func exportar() {
        Task {
            do { csv = ArchivoCompartible(url: try await estado.motor.csv()) } catch { falloCSV = true }
        }
    }
}

/// Archivo temporal listo para la hoja de compartir.
struct ArchivoCompartible: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// La búsqueda solo está cuando hay algo que buscar.
private struct ConBusqueda: ViewModifier {
    let activa: Bool
    @Binding var texto: String

    func body(content: Content) -> some View {
        if activa {
            content.searchable(text: $texto, prompt: Text(L("Destinatario, motivo o código")))
        } else {
            content
        }
    }
}

/// Una de las dos maneras de empezar.
private struct BotonGrande: View {
    let simbolo: String
    let titulo: String
    let pie: String
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: simbolo)
                    .font(.title2.weight(.medium))
                    .foregroundStyle(Tema.acento)
                    .frame(height: 34, alignment: .topLeading)
                    .padding(.bottom, 10)
                    .accessibilityHidden(true)
                Text(titulo).font(.headline)
                Text(pie).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(EstiloBotonGrande())
        .accessibilityElement(children: .combine)
    }
}

private struct EstiloBotonGrande: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color(uiColor: configuration.isPressed ? .tertiarySystemGroupedBackground : .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
