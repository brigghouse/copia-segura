import SwiftUI

/// P5 · Editor: qué se tapa y cómo queda la marca.
struct EditorView: View {
    @Environment(\.dynamicTypeSize) private var tamanoTipo
    let modelo: ModeloFlujo

    var body: some View {
        PasoFlujo(modelo: modelo, paso: .editor, nombre: L("Qué se tapa"), titulo: nil, desplazable: false) {
            GeometryReader { geometria in
                if tamanoTipo.isAccessibilitySize {
                    ScrollView {
                        VStack(spacing: 0) {
                            zonaLienzo.frame(height: 220)
                            panel
                        }
                    }
                } else {
                    VStack(spacing: 0) {
                        zonaLienzo.frame(height: max(geometria.size.height * 0.46, min(260, geometria.size.height * 0.6)))
                        ScrollView { panel }
                            .scrollDismissesKeyboard(.interactively)
                    }
                }
            }
        } pie: {
            FranjaInferior {
                if modelo.modo == .foto, modelo.conMarca, modelo.destinatarioLimpio.isEmpty {
                    Text(L("Escribe para quién es")).tipo(.pie, Tema.Color.tinta2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                BotonPrincipal(L("Comprobar")) { Task { await modelo.comprobar() } }
                    .disabled(modelo.analizando || modelo.comprobando
                              || (modelo.modo == .foto && modelo.conMarca && modelo.destinatarioLimpio.isEmpty))
                    .accessibilityIdentifier("editor.comprobar")
            }
        }
    }

    @ViewBuilder
    private var zonaLienzo: some View {
        @Bindable var modelo = modelo
        ZStack {
            if let trabajo = modelo.trabajo {
                Lienzo(imagen: trabajo.imagen, grises: modelo.grises, zonas: modelo.zonas, seleccion: $modelo.seleccion,
                       textoMarca: modelo.conMarca ? modelo.textoMarca : nil, opacidadMarca: modelo.fuerza.opacidad,
                       alEmpezarCambio: { modelo.anotarCambio() },
                       alAjustar: { id, rect in modelo.ajustar(id, rect: rect) },
                       alAlternar: { id in modelo.alternar(id) },
                       alEliminar: { id in modelo.eliminar(id) })
            } else {
                Tema.Color.hundido
            }
            if modelo.analizando {
                Tema.Color.fondo.opacity(0.7)
                CargaBarra(texto: L("Buscando campos en la imagen…"))
            }
        }
    }

    @ViewBuilder
    private var panel: some View {
        @Bindable var modelo = modelo
        VStack(alignment: .leading, spacing: 24) {
            barraHerramientas
            if modelo.modo == .documento {
                seccionCampos
            } else {
                seccionFoto(origen: .cara, titulo: L("Caras"), icono: "face.dashed", conMosaico: true)
                seccionFoto(origen: .matricula, titulo: L("Posibles matrículas"), icono: "car", conMosaico: true)
                seccionFoto(origen: .texto, titulo: L("Texto"), icono: "textformat", conMosaico: false)
                seccionManuales
                if !modelo.analizando, modelo.zonas.isEmpty {
                    Aviso(clase: .informativo, texto: L("No he encontrado nada. Añade zonas a mano."), identificador: "editor.nada")
                }
            }
            seccionMarca
        }
        .padding(.horizontal, Tema.Medida.margen)
        .padding(.bottom, 24)
        .opacity(modelo.analizando ? 0.4 : 1)
        .disabled(modelo.analizando)
    }

    private var barraHerramientas: some View {
        let recuento = Etiqueta(modelo.zonasActivas == 1 ? L("1 zona tapada") : L("%lld zonas tapadas", modelo.zonasActivas))
            .accessibilityIdentifier("editor.recuento")
        let botones = HStack(spacing: 4) {
            botonIcono("arrow.uturn.backward", L("Deshacer"), "editor.deshacer", activo: modelo.puedeDeshacer) { modelo.deshacer() }
            botonIcono("arrow.uturn.forward", L("Rehacer"), "editor.rehacer", activo: modelo.puedeRehacer) { modelo.rehacer() }
            BotonTexto(L("Añadir zona"), icono: "plus.rectangle") { modelo.anadirZona() }
                .accessibilityIdentifier("editor.anadir")
        }
        return Group {
            if tamanoTipo.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { botones; recuento }
            } else {
                HStack(spacing: 8) { botones; Spacer(minLength: 8); recuento.fixedSize() }
            }
        }
        .frame(minHeight: 48)
    }

    private func botonIcono(_ icono: String, _ nombre: String, _ identificador: String, activo: Bool, accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Image(systemName: icono)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(activo ? Tema.Color.tinta : Tema.Color.tinta3)
                .frame(width: Tema.Medida.toque, height: Tema.Medida.toque)
                .contentShape(Rectangle())
        }
        .disabled(!activo)
        .accessibilityLabel(nombre)
        .accessibilityIdentifier(identificador)
    }

    @ViewBuilder
    private var seccionCampos: some View {
        VStack(alignment: .leading, spacing: 8) {
            Etiqueta(L("Campos"))
            if modelo.zonas.isEmpty, !modelo.analizando {
                Aviso(clase: .informativo, texto: L("No he encontrado nada. Añade zonas a mano."), identificador: "editor.nada")
            } else {
                HojaView(relleno: 0) {
                    ForEach(Array(modelo.zonas.enumerated()), id: \.element.id) { indice, zona in
                        if indice > 0 { Filete() }
                        FilaCampo(nombre: zona.campo.nombre, tapado: enlace(zona.id),
                                  identificador: zona.origen == .manual ? "campo.manual" : "campo.\(zona.campo.rawValue)")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func seccionFoto(origen: OrigenZonaLienzo, titulo: String, icono: String, conMosaico: Bool) -> some View {
        let propias = modelo.zonas.filter { $0.origen == origen }
        if !propias.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: icono).font(.system(size: 20, weight: .medium)).foregroundStyle(Tema.Color.tinta)
                        .accessibilityHidden(true)
                    Etiqueta("\(titulo) (\(propias.count))")
                }
                HojaView(relleno: 0) {
                    FilaCampo(nombre: L("Tapar todas"),
                              tapado: Binding(get: { propias.allSatisfy(\.activa) },
                                              set: { modelo.fijarTodas(origen: origen, activa: $0) }),
                              identificador: "todas.\(origen.rawValue)")
                    ForEach(Array(propias.enumerated()), id: \.element.id) { indice, zona in
                        Filete()
                        FilaCampo(nombre: "\(zona.campo.nombre) \(indice + 1)", tapado: enlace(zona.id),
                                  identificador: "campo.\(origen.rawValue).\(indice + 1)")
                    }
                }
                if conMosaico {
                    Picker(L("Estilo del tapado"), selection: Binding(get: { propias.contains(where: \.mosaico) },
                                                                    set: { modelo.fijarMosaico(origen: origen, mosaico: $0) })) {
                        Text(L("Opaco")).tag(false)
                        Text(L("Mosaico")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: Tema.Medida.toque)
                    .accessibilityIdentifier("estilo.\(origen.rawValue)")
                }
            }
        }
    }

    @ViewBuilder
    private var seccionManuales: some View {
        let manuales = modelo.zonas.filter { $0.origen == .manual }
        if !manuales.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Etiqueta(L("Zonas añadidas a mano"))
                HojaView(relleno: 0) {
                    ForEach(Array(manuales.enumerated()), id: \.element.id) { indice, zona in
                        if indice > 0 { Filete() }
                        FilaCampo(nombre: "\(zona.campo.nombre) \(indice + 1)", tapado: enlace(zona.id), identificador: "campo.manual")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var seccionMarca: some View {
        @Bindable var modelo = modelo
        VStack(alignment: .leading, spacing: 12) {
            Etiqueta(L("Marca de agua"))
            if modelo.modo == .foto {
                HojaView(relleno: 0) {
                    Toggle(isOn: $modelo.conMarca) {
                        Text(L("Añadir marca de agua")).tipo(.cuerpo)
                    }
                    .tint(Tema.Color.acento)
                    .padding(.horizontal, Tema.Medida.relleno)
                    .frame(minHeight: 52)
                    .accessibilityIdentifier("marca.activar")
                }
                if modelo.conMarca {
                    CampoTexto(rotulo: L("Destinatario"), marcador: L("Inmobiliaria, casero, empresa…"),
                               texto: $modelo.destinatario, maximo: 60, identificador: "marca.destinatario")
                }
            }
            if modelo.conMarca {
                HojaView {
                    Text(modelo.textoMarca).tipo(.codigo).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("marca.texto")
                }
                Picker(L("Intensidad de la marca"), selection: $modelo.fuerza) {
                    ForEach(FuerzaMarca.allCases) { fuerza in
                        Text(fuerza.nombre).tag(fuerza)
                    }
                }
                .pickerStyle(.segmented)
                .frame(minHeight: Tema.Medida.toque)
                .accessibilityIdentifier("marca.intensidad")
            }
            HojaView(relleno: 0) {
                Toggle(isOn: $modelo.grises) {
                    HStack(spacing: 12) {
                        Image(systemName: "circle.lefthalf.filled").font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Tema.Color.tinta).accessibilityHidden(true)
                        Text(L("Escala de grises")).tipo(.cuerpo)
                    }
                }
                .tint(Tema.Color.acento)
                .padding(.horizontal, Tema.Medida.relleno)
                .frame(minHeight: 52)
                .accessibilityIdentifier("marca.grises")
            }
            if modelo.grises, modelo.modo == .documento {
                Aviso(clase: .reserva, texto: L("Un banco u otra entidad puede rechazar una copia en blanco y negro."), identificador: "marca.avisoGrises")
            }
        }
    }

    private func enlace(_ id: UUID) -> Binding<Bool> {
        Binding(get: { modelo.zonas.first(where: { $0.id == id })?.activa ?? false },
                set: { modelo.fijar(id, activa: $0) })
    }
}
