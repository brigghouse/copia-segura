import SwiftUI

/// Formatos de fecha comunes de la interfaz.
enum Fechas {
    static func corta(_ fecha: Date) -> String {
        fecha.formatted(date: .abbreviated, time: .omitted)
    }

    static func mes(_ fecha: Date) -> String {
        fecha.formatted(.dateTime.month(.wide).year())
    }
}

/// P1 · Inicio: las dos acciones y las últimas copias apuntadas.
struct InicioView: View {
    @Environment(EstadoApp.self) private var estado
    @Environment(\.dynamicTypeSize) private var tamanoTipo
    let verRegistro: () -> Void
    @State private var flujo: ModeloFlujo?

    var body: some View {
        @Bindable var estado = estado
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ZStack(alignment: .bottomLeading) {
                        TramaView()
                        VStack(alignment: .leading, spacing: 12) {
                            Text("TRASLUZ").tipo(.etiqueta, Tema.Color.tinta3).accessibilityHidden(true)
                            Text(L("Una copia que se nota que es copia."))
                                .tipo(tamanoTipo >= .accessibility1 ? .titulo : .titular)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)
                                .accessibilityIdentifier("inicio.lema")
                            BarraView()
                        }
                        .padding(.horizontal, Tema.Medida.margen)
                        .padding(.vertical, 16)
                    }
                    .frame(minHeight: 132)
                    VStack(alignment: .leading, spacing: 12) {
                        FilaAccion(icono: "person.crop.rectangle", titulo: L("Copia de un documento"),
                                   pie: L("DNI, TIE, pasaporte o permiso. Tapas campos y añades la marca.")) {
                            flujo = ModeloFlujo(modo: .documento, motor: estado.motor)
                        }
                        .accessibilityIdentifier("inicio.documento")
                        FilaAccion(icono: "photo", titulo: L("Antes de enviar una foto"),
                                   pie: L("Quita la ubicación y tapa caras, matrículas o texto.")) {
                            flujo = ModeloFlujo(modo: .foto, motor: estado.motor)
                        }
                        .accessibilityIdentifier("inicio.foto")
                    }
                    .padding(.horizontal, Tema.Medida.margen)
                    .padding(.top, 24)
                    VStack(alignment: .leading, spacing: 8) {
                        if estado.apuntes.isEmpty || estado.registroBloqueado {
                            EstadoVacio(titulo: estado.registroBloqueado ? L("El registro está bloqueado") : L("Sin copias apuntadas"),
                                        texto: estado.registroBloqueado
                                            ? L("Ábrelo desde la pestaña Registro.")
                                            : L("Todavía no has apuntado ninguna copia. Cuando compartas una, aparecerá aquí a quién se la diste."))
                                .accessibilityIdentifier("inicio.vacio")
                        } else {
                            Etiqueta(L("Últimas copias"))
                            HojaView(relleno: 0) {
                                ForEach(Array(estado.apuntes.prefix(3).enumerated()), id: \.element.id) { indice, apunte in
                                    if indice > 0 { Filete() }
                                    FilaApunte(destinatario: apunte.destinatario.isEmpty ? L("Sin destinatario") : apunte.destinatario,
                                               detalle: [apunte.finalidad, Fechas.corta(apunte.fecha)].filter { !$0.isEmpty }.joined(separator: " · "),
                                               codigo: apunte.codigo)
                                }
                            }
                            .accessibilityIdentifier("inicio.ultimas")
                            BotonTexto(L("Ver todo el registro"), accion: verRegistro)
                                .accessibilityIdentifier("inicio.verRegistro")
                        }
                    }
                    .padding(.horizontal, Tema.Medida.margen)
                    .padding(.top, 32)
                    .padding(.bottom, 24)
                }
            }
            .fondoPantalla()
            .toolbar(.hidden, for: .navigationBar)
        }
        .fullScreenCover(item: $flujo, onDismiss: { Task { await estado.recargar() } }) { modelo in
            FlujoView(modelo: modelo)
        }
        .onChange(of: estado.abrirFlujoDocumento) { _, pedir in
            guard pedir else { return }
            estado.abrirFlujoDocumento = false
            flujo = ModeloFlujo(modo: .documento, motor: estado.motor)
        }
    }
}
