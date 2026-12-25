import SwiftUI
import UIKit

/// P8 · Registro de copias entregadas.
struct RegistroView: View {
    @Environment(EstadoApp.self) private var estado
    let hacerCopia: () -> Void
    @State private var busqueda = ""
    @State private var porEliminar: Apunte?
    @State private var csv: ArchivoCompartible?
    @State private var falloCSV = false

    private var filtrados: [Apunte] {
        let texto = normalizar(busqueda)
        guard !texto.isEmpty else { return estado.apuntes }
        return estado.apuntes.filter {
            normalizar($0.destinatario).contains(texto) || normalizar($0.finalidad).contains(texto)
                || normalizar($0.codigo).contains(texto)
        }
    }

    private var porMes: [(mes: String, apuntes: [Apunte])] {
        var grupos: [(mes: String, apuntes: [Apunte])] = []
        for apunte in filtrados {
            let mes = Fechas.mes(apunte.fecha)
            if let ultimo = grupos.indices.last, grupos[ultimo].mes == mes {
                grupos[ultimo].apuntes.append(apunte)
            } else {
                grupos.append((mes, [apunte]))
            }
        }
        return grupos
    }

    private func normalizar(_ texto: String) -> String {
        texto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Group {
                if estado.registroBloqueado {
                    bloqueado
                } else if estado.apuntes.isEmpty {
                    ScrollView {
                        EstadoVacio(titulo: L("Sin copias apuntadas"),
                                    texto: L("Aquí verás a quién diste cada copia, para qué y cuándo. Nunca se guarda la imagen."),
                                    accion: L("Hacer una copia"), alPulsar: hacerCopia)
                            .padding(Tema.Medida.margen)
                            .accessibilityIdentifier("registro.vacio")
                    }
                } else {
                    lista
                }
            }
            .fondoPantalla()
            .navigationTitle(L("Registro"))
            .navigationDestination(for: UUID.self) { id in
                DetalleView(id: id)
            }
            .toolbar {
                if !estado.registroBloqueado, !estado.apuntes.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button {
                                Task {
                                    do { csv = ArchivoCompartible(url: try await estado.motor.csv()) } catch { falloCSV = true }
                                }
                            } label: {
                                Label(L("Exportar CSV"), systemImage: "square.and.arrow.up")
                            }
                            .accessibilityIdentifier("registro.csv")
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .accessibilityLabel(L("Más acciones"))
                        }
                        .accessibilityIdentifier("registro.menu")
                    }
                }
            }
        }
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

    private var lista: some View {
        List {
            ForEach(porMes, id: \.mes) { grupo in
                Section {
                    ForEach(grupo.apuntes) { apunte in
                        NavigationLink(value: apunte.id) {
                            FilaApunte(destinatario: apunte.destinatario.isEmpty ? L("Sin destinatario") : apunte.destinatario,
                                       detalle: [apunte.finalidad, Fechas.corta(apunte.fecha)].filter { !$0.isEmpty }.joined(separator: " · "),
                                       codigo: apunte.codigo, borradoPedido: apunte.borradoPedido != nil)
                                .padding(.horizontal, -Tema.Medida.relleno)
                        }
                        .listRowBackground(Tema.Color.hoja)
                        .listRowSeparatorTint(Tema.Color.linea)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(L("Eliminar")) { porEliminar = apunte }.tint(Tema.Color.error)
                        }
                        .accessibilityIdentifier("registro.fila")
                    }
                } header: {
                    Etiqueta(grupo.mes)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .searchable(text: $busqueda, prompt: Text(L("Buscar por destinatario")))
        .overlay {
            if filtrados.isEmpty {
                Text(L("Ninguna copia coincide con la búsqueda.")).tipo(.nota, Tema.Color.tinta2).padding(Tema.Medida.margen)
            }
        }
    }

    private var bloqueado: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "faceid").font(.system(size: 40, weight: .medium)).foregroundStyle(Tema.Color.tinta)
                .accessibilityHidden(true)
            Text(L("El registro está bloqueado")).tipo(.seccion).accessibilityAddTraits(.isHeader)
            BotonPrincipal(L("Desbloquear")) { Task { await estado.desbloquear() } }
                .accessibilityIdentifier("registro.desbloquear")
            Spacer()
        }
        .padding(Tema.Medida.margen)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Archivo temporal listo para la hoja de compartir.
struct ArchivoCompartible: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// P9 · Detalle de una copia apuntada.
struct DetalleView: View {
    @Environment(EstadoApp.self) private var estado
    @Environment(\.dismiss) private var cerrar
    let id: UUID
    @State private var confirmarEliminar = false
    @State private var copiado = false

    private var apunte: Apunte? { estado.apuntes.first { $0.id == id } }

    var body: some View {
        ScrollView {
            if let apunte {
                VStack(alignment: .leading, spacing: 16) {
                    TalonView(codigo: apunte.codigo)
                    HojaView(relleno: 0) {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(datos(apunte).enumerated()), id: \.offset) { indice, dato in
                                if indice > 0 { Filete(sangria: 0) }
                                ParDato(rotulo: dato.rotulo, valor: dato.valor, codigo: dato.codigo)
                            }
                        }
                        .padding(.horizontal, Tema.Medida.relleno)
                    }
                    if let pedido = apunte.borradoPedido {
                        HStack(spacing: 12) {
                            Distintivo(texto: L("Borrado pedido el %@", Fechas.corta(pedido)), color: Tema.Color.correcto)
                            Spacer(minLength: 0)
                        }
                        BotonTexto(L("Desmarcar")) { marcar(apunte, pedido: nil) }
                            .accessibilityIdentifier("detalle.desmarcar")
                    } else {
                        BotonPrincipal(L("Marcar que pedí el borrado"), icono: "checkmark.circle") { marcar(apunte, pedido: Date()) }
                            .accessibilityIdentifier("detalle.marcar")
                    }
                    BotonSecundario(copiado ? L("Texto copiado") : L("Copiar texto para pedir el borrado")) {
                        UIPasteboard.general.string = textoBorrado(apunte)
                        copiado = true
                    }
                    .accessibilityIdentifier("detalle.copiar")
                    BotonSecundario(L("Eliminar del registro"), icono: "trash", destructivo: true) { confirmarEliminar = true }
                        .accessibilityIdentifier("detalle.eliminar")
                }
                .padding(Tema.Medida.margen)
            }
        }
        .fondoPantalla()
        .navigationTitle(L("Copia apuntada"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(L("¿Eliminar esta copia del registro?"), isPresented: $confirmarEliminar, titleVisibility: .visible) {
            Button(L("Eliminar"), role: .destructive) {
                if let apunte {
                    Task { await estado.eliminar(apunte) }
                }
                cerrar()
            }
            Button(L("Cancelar"), role: .cancel) {}
        }
    }

    private struct Dato {
        let rotulo: String
        let valor: String
        var codigo = false
    }

    private func datos(_ apunte: Apunte) -> [Dato] {
        var lista = [
            Dato(rotulo: L("Destinatario"), valor: apunte.destinatario.isEmpty ? L("Sin destinatario") : apunte.destinatario),
            Dato(rotulo: L("Finalidad"), valor: apunte.finalidad.isEmpty ? "—" : apunte.finalidad),
            Dato(rotulo: L("Fecha"), valor: apunte.fecha.formatted(date: .long, time: .shortened), codigo: true),
            Dato(rotulo: L("Documento"), valor: apunte.documento?.nombre ?? L("Foto")),
            Dato(rotulo: L("Qué se tapó"), valor: apunte.tapado.isEmpty ? L("Nada") : apunte.tapado.map(\.nombre).joined(separator: ", ")),
            Dato(rotulo: L("Formato"), valor: apunte.formato.nombre + (apunte.grises ? " · " + L("Escala de grises") : ""), codigo: true)
        ]
        if !apunte.notas.isEmpty { lista.append(Dato(rotulo: L("Notas"), valor: apunte.notas)) }
        if let aviso = apunte.avisoBorrado {
            lista.append(Dato(rotulo: L("Aviso para pedir el borrado"), valor: Fechas.corta(aviso), codigo: true))
        }
        return lista
    }

    private func marcar(_ apunte: Apunte, pedido: Date?) {
        var nuevo = apunte
        nuevo.borradoPedido = pedido
        if pedido != nil {
            Recordatorios.cancelar(apunte.id)
            nuevo.avisoBorrado = nil
        }
        Task { _ = await estado.guardar(nuevo) }
    }

    private func textoBorrado(_ apunte: Apunte) -> String {
        L("Hola. El %@ os envié una copia de mi documento de identidad (código de copia %@) para: %@. El trámite ya ha terminado, así que os pido que suprimáis esa copia y me lo confirméis por escrito, conforme al derecho de supresión del artículo 17 del Reglamento General de Protección de Datos. Gracias.",
          Fechas.corta(apunte.fecha), apunte.codigo, apunte.finalidad.isEmpty ? "—" : apunte.finalidad)
    }
}
