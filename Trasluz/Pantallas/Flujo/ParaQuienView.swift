import SwiftUI

/// P4 · Para quién: tipo de documento, destinatario y finalidad.
struct ParaQuienView: View {
    @Environment(\.openURL) private var abrir
    let modelo: ModeloFlujo

    var body: some View {
        @Bindable var modelo = modelo
        PasoFlujo(modelo: modelo, paso: .paraQuien, nombre: L("Para quién"), titulo: L("¿Para quién es la copia?")) {
            VStack(alignment: .leading, spacing: 8) {
                Etiqueta(L("Documento"))
                HojaView(relleno: 0) {
                    Picker(L("Tipo de documento"), selection: $modelo.clase) {
                        ForEach(ClaseDocumento.allCases) { clase in
                            Text(clase.nombre).tag(clase)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(Tema.Color.acento)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: Tema.Medida.altoFila, alignment: .leading)
                    .accessibilityIdentifier("tipo.selector")
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                CampoTexto(rotulo: L("Destinatario"), marcador: L("Inmobiliaria, casero, empresa…"),
                           texto: $modelo.destinatario, maximo: 60, identificador: "marca.destinatario")
                let recientes = Prefs.recientes
                if !recientes.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(recientes, id: \.self) { nombre in
                                Button { modelo.destinatario = nombre } label: {
                                    Distintivo(texto: nombre, color: Tema.Color.acento)
                                        .frame(minHeight: Tema.Medida.toque)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint(L("Usar este destinatario"))
                            }
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Etiqueta(L("Finalidad"))
                HojaView(relleno: 0) {
                    ForEach(Array(modelo.propositos.enumerated()), id: \.element.id) { indice, proposito in
                        if indice > 0 { Filete() }
                        FilaOpcion(titulo: proposito.nombre,
                                   detalle: proposito.copiaCompleta ? L("Copia completa: solo se añade la marca.") : nil,
                                   elegida: modelo.proposito?.id == proposito.id) {
                            modelo.cambiar(proposito: proposito)
                        }
                        .accessibilityIdentifier("finalidad.\(proposito.id)")
                    }
                }
                if let aviso = modelo.proposito?.aviso {
                    if let fuente = modelo.proposito?.fuente {
                        Aviso(clase: .reserva, texto: aviso, enlace: L("Ver fuente"), alPulsar: { abrir(fuente) }, identificador: "finalidad.aviso")
                    } else {
                        Aviso(clase: .reserva, texto: aviso, identificador: "finalidad.aviso")
                    }
                }
            }
        } pie: {
            FranjaInferior {
                if modelo.destinatarioLimpio.isEmpty {
                    Text(L("Escribe para quién es")).tipo(.pie, Tema.Color.tinta2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                BotonPrincipal(L("Continuar")) { Task { await modelo.confirmarParaQuien() } }
                    .disabled(!modelo.puedeContinuarParaQuien)
                    .accessibilityIdentifier("paraQuien.continuar")
            }
        }
    }
}
