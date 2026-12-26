import SwiftUI
import UIKit

/// Una copia entregada, en la lista de Inicio.
struct FilaApunte: View {
    @Environment(\.dynamicTypeSize) private var tamano
    let apunte: Apunte

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(apunte.destinatario.isEmpty ? L("Sin destinatario") : apunte.destinatario)
                Text(detalle).font(.subheadline).foregroundStyle(.secondary)
                if tamano.isAccessibilitySize {
                    Text(Fechas.corta(apunte.fecha)).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        } icon: {
            Image(systemName: apunte.esDocumento ? "person.text.rectangle" : "photo")
        }
        .badge(tamano.isAccessibilitySize ? nil : Text(Fechas.diaYMes(apunte.fecha)))
        .accessibilityElement(children: .combine)
    }

    private var detalle: String {
        let motivo = apunte.finalidad.isEmpty ? L("Foto") : apunte.finalidad
        return apunte.borradoPedido == nil ? motivo : L("%@, borrado pedido", motivo)
    }
}

/// Detalle de una copia entregada.
struct DetalleView: View {
    @Environment(EstadoApp.self) private var estado
    @Environment(\.dismiss) private var cerrar
    @Environment(\.dynamicTypeSize) private var tamano
    let id: UUID
    @State private var confirmarEliminar = false
    @State private var copiado = false
    @State private var notas = ""
    @FocusState private var enNotas: Bool

    private var apunte: Apunte? { estado.apuntes.first { $0.id == id } }

    var body: some View {
        List {
            if let apunte {
                Section {
                    dato(L("Para qué"), apunte.finalidad.isEmpty ? L("Sin indicar") : apunte.finalidad)
                    dato(L("Fecha"), apunte.fecha.formatted(date: .long, time: .shortened))
                    dato(L("Imagen"), apunte.documento?.nombre ?? L("Foto"))
                    dato(L("Se tapó"), apunte.tapado.isEmpty ? L("Nada") : apunte.tapado.map(\.nombre).formatted(.list(type: .and)))
                    dato(L("Formato"), apunte.grises ? L("%@, blanco y negro", apunte.formato.nombre) : apunte.formato.nombre)
                    LabeledContent(L("Código")) {
                        Text(apunte.codigo).font(.body.monospaced()).textSelection(.enabled)
                    }
                }
                Section {
                    if let pedido = apunte.borradoPedido {
                        Label(L("Pedido el %@", Fechas.corta(pedido)), systemImage: "checkmark.circle.fill")
                        Button(L("Desmarcar")) { marcar(apunte, pedido: nil) }
                            .accessibilityIdentifier("detalle.desmarcar")
                    } else {
                        Button(copiado ? L("Mensaje copiado") : L("Copiar un mensaje para pedirlo")) {
                            UIPasteboard.general.string = textoBorrado(apunte)
                            copiado = true
                        }
                        .accessibilityIdentifier("detalle.copiar")
                        Button(L("Marcar como pedido")) { marcar(apunte, pedido: Date()) }
                            .accessibilityIdentifier("detalle.marcar")
                    }
                } header: {
                    Text(L("Pedir que la borren")).textCase(nil)
                } footer: {
                    if let aviso = apunte.avisoBorrado { Text(L("Te avisaré el %@.", Fechas.corta(aviso))) }
                }
                Section {
                    TextField(L("Notas"), text: $notas, axis: .vertical)
                        .lineLimit(1...6)
                        .focused($enNotas)
                        .accessibilityIdentifier("registro.notas")
                        .onChange(of: notas) { _, nuevas in
                            if nuevas.count > 280 { notas = String(nuevas.prefix(280)) }
                        }
                }
                Section {
                    Button(L("Eliminar del registro"), role: .destructive) { confirmarEliminar = true }
                        .accessibilityIdentifier("detalle.eliminar")
                }
            }
        }
        .navigationTitle(apunte.map { $0.destinatario.isEmpty ? L("Sin destinatario") : $0.destinatario } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { notas = apunte?.notas ?? "" }
        .onChange(of: enNotas) { _, dentro in if !dentro { guardarNotas() } }
        .onDisappear(perform: guardarNotas)
        .confirmationDialog(L("¿Eliminar esta copia del registro?"), isPresented: $confirmarEliminar, titleVisibility: .visible) {
            Button(L("Eliminar"), role: .destructive) {
                if let apunte { Task { await estado.eliminar(apunte) } }
                cerrar()
            }
            Button(L("Cancelar"), role: .cancel) {}
        }
    }

    private func dato(_ rotulo: String, _ valor: String) -> some View {
        LabeledContent(rotulo) { Text(valor).multilineTextAlignment(tamano.isAccessibilitySize ? .leading : .trailing) }
    }

    private func guardarNotas() {
        guard var nuevo = apunte, nuevo.notas != notas else { return }
        nuevo.notas = notas
        Task { _ = await estado.guardar(nuevo) }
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
          Fechas.corta(apunte.fecha), apunte.codigo, apunte.finalidad.isEmpty ? L("Sin indicar") : apunte.finalidad)
    }
}
