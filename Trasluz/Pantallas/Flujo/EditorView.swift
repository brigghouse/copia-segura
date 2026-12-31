import SwiftUI

/// El documento arriba, tal como va a salir, y debajo lo que se puede decidir sobre él.
struct EditorView: View {
    @Environment(\.openURL) private var abrir
    @Environment(\.dynamicTypeSize) private var tamanoTipo
    let modelo: ModeloFlujo
    let alCancelar: () -> Void
    @State private var recortando = false

    var body: some View {
        GeometryReader { geometria in
            VStack(spacing: 0) {
                lienzo.frame(height: altoLienzo(ancho: geometria.size.width))
                List {
                    if modelo.modo == .documento {
                        seccionDestino
                        seccionDatos
                    } else {
                        seccionesFoto
                    }
                    seccionMarca
                }
                .contentMargins(.top, 6, for: .scrollContent)
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(modelo.modo == .documento ? L("Documento") : L("Foto"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { barra }
        .fullScreenCover(isPresented: $recortando) {
            if let original = modelo.original {
                NavigationStack {
                    EncuadreView(imagen: original.imagen, cuadro: modelo.cuadro, motor: modelo.motor,
                                 alConfirmar: { imagen, cuadro in
                                     recortando = false
                                     await modelo.encuadrar(imagen, cuadro: cuadro)
                                 }, alCancelar: { recortando = false })
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var barra: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(L("Cancelar"), role: .cancel, action: alCancelar)
                .accessibilityIdentifier("flujo.cancelar")
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { modelo.deshacer() } label: { Label(L("Deshacer"), systemImage: "arrow.uturn.backward") }
                .disabled(!modelo.puedeDeshacer)
                .accessibilityIdentifier("editor.deshacer")
            Button { modelo.rehacer() } label: { Label(L("Rehacer"), systemImage: "arrow.uturn.forward") }
                .disabled(!modelo.puedeRehacer)
                .accessibilityIdentifier("editor.rehacer")
        }
        ToolbarItemGroup(placement: .bottomBar) {
            if modelo.modo == .documento {
                Button { recortando = true } label: { Label(L("Recortar"), systemImage: "crop") }
                    .disabled(modelo.analizando)
                    .accessibilityIdentifier("editor.recortar")
            }
            Button { modelo.anadirZona() } label: { Label(L("Tapar otra zona"), systemImage: "plus.rectangle") }
                .disabled(modelo.analizando)
                .accessibilityIdentifier("editor.anadir")
            Spacer()
            BotonPrincipal(L("Revisar")) { Task { await modelo.comprobar() } }
                .disabled(!modelo.puedeRevisar)
                .accessibilityHint(modelo.puedeRevisar ? "" : L("Escribe para quién es"))
                .accessibilityIdentifier("editor.comprobar")
        }
    }

    // MARK: Imagen

    private func altoLienzo(ancho: CGFloat) -> CGFloat {
        guard let imagen = modelo.trabajo?.imagen, imagen.width > 0 else { return 260 }
        let justo = (ancho - 32) * CGFloat(imagen.height) / CGFloat(imagen.width) + 32
        return min(justo, tamanoTipo.isAccessibilitySize ? 220 : 340)
    }

    @ViewBuilder
    private var lienzo: some View {
        @Bindable var modelo = modelo
        ZStack {
            if let trabajo = modelo.trabajo {
                Lienzo(imagen: trabajo.imagen, grises: modelo.grises, zonas: modelo.zonas, seleccion: $modelo.seleccion,
                       textoMarca: modelo.conMarca && !modelo.analizando ? modelo.textoMarca : nil, opacidadMarca: modelo.fuerza.opacidad,
                       alEmpezarCambio: { modelo.anotarCambio() },
                       alAjustar: { id, rect in modelo.ajustar(id, rect: rect) },
                       alAlternar: { id in modelo.alternar(id) },
                       alEliminar: { id in modelo.eliminar(id) })
            }
            if modelo.analizando {
                ProgressView(L("Leyendo…"))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    // MARK: Documento

    @ViewBuilder
    private var seccionDestino: some View {
        @Bindable var modelo = modelo
        Section {
            CampoDestinatario(texto: $modelo.destinatario, recientes: Prefs.recientes)
            Picker(L("Para qué"), selection: Binding(get: { modelo.proposito?.id ?? "" }, set: { id in
                if let nuevo = modelo.propositos.first(where: { $0.id == id }) { modelo.cambiar(proposito: nuevo) }
            })) {
                ForEach(modelo.propositos) { Text($0.nombre).tag($0.id) }
            }
            .accessibilityIdentifier("finalidad.selector")
            Picker(L("Tipo"), selection: Binding(get: { modelo.clase }, set: { nueva in Task { await modelo.cambiar(clase: nueva) } })) {
                ForEach(ClaseDocumento.allCases) { Text($0.nombre).tag($0) }
            }
            .disabled(modelo.analizando)
            .accessibilityIdentifier("tipo.selector")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if modelo.proposito?.copiaCompleta == true {
                    Text(L("Copia completa: solo se añade la marca."))
                }
                if let aviso = modelo.proposito?.aviso {
                    Text(aviso).accessibilityIdentifier("finalidad.aviso")
                    if let fuente = modelo.proposito?.fuente {
                        Button { abrir(fuente) } label: {
                            Text(L("Ver fuente"))
                                .font(.footnote)
                                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                                .contentShape(.rect)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var seccionDatos: some View {
        Section {
            if modelo.encajeDudoso {
                VStack(alignment: .leading, spacing: 0) {
                    Aviso(clase: .fallo, texto: L("La imagen no tiene la forma de este documento, así que los recuadros no caerán en su sitio. Revisa el recorte o el tipo."),
                          identificador: "editor.encaje")
                    Button { recortando = true } label: {
                        Text(L("Recortar")).frame(minWidth: 44, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }
                }
            }
            if !modelo.analizando {
                Aviso(clase: .reserva, texto: modelo.clase == .otro
                      ? L("Este documento no tiene plantilla. Solo he buscado números, líneas de lectura mecánica, caras y códigos: añade a mano la firma y lo demás.")
                      : L("Es una propuesta. Mira que cada recuadro cubra su dato y muévelo si hace falta."),
                      identificador: "editor.propuesta")
            }
            ForEach(modelo.zonas) { zona in
                FilaCampo(nombre: nombreNumerado(zona), detalle: detalle(zona), tapado: enlace(zona.id),
                          identificador: zona.origen == .manual ? "campo.manual" : "campo.\(zona.campo.rawValue)")
            }
        } header: {
            HStack {
                Text(L("Datos que se tapan"))
                Spacer()
                Text("\(modelo.zonasActivas)")
                    .monospacedDigit()
                    .accessibilityLabel(modelo.zonasActivas == 1 ? L("1 zona tapada") : L("%lld zonas tapadas", modelo.zonasActivas))
                    .accessibilityIdentifier("editor.recuento")
            }
            .textCase(nil)
        }
        .disabled(modelo.analizando)
    }

    // MARK: Foto

    @ViewBuilder
    private var seccionesFoto: some View {
        seccionFoto(.matricula, L("Matrículas"))
        seccionFoto(.cara, L("Caras"))
        seccionFoto(.texto, L("Texto"))
        seccionFoto(.codigo, L("Códigos"))
        seccionFoto(.manual, L("Zonas añadidas"))
        if !modelo.analizando {
            Section {
                Aviso(clase: modelo.zonas.isEmpty ? .informativo : .reserva,
                      texto: modelo.zonas.isEmpty ? L("No he encontrado nada. Añade zonas a mano.") : L("Puede escaparse algo. Mira la foto y tapa a mano lo que falte."),
                      identificador: modelo.zonas.isEmpty ? "editor.nada" : "editor.propuesta")
            }
        }
    }

    @ViewBuilder
    private func seccionFoto(_ origen: OrigenZonaLienzo, _ titulo: String) -> some View {
        let propias = modelo.zonas.filter { $0.origen == origen }
        if !propias.isEmpty {
            Section {
                if propias.count > 1, origen != .manual {
                    FilaCampo(nombre: L("Tapar todas"),
                              tapado: Binding(get: { propias.allSatisfy(\.activa) }, set: { modelo.fijarTodas(origen: origen, activa: $0) }),
                              identificador: "todas.\(origen.rawValue)")
                }
                ForEach(Array(propias.enumerated()), id: \.element.id) { indice, zona in
                    FilaCampo(nombre: propias.count == 1 && origen != .texto ? zona.campo.nombre : "\(zona.campo.nombre) \(indice + 1)", tapado: enlace(zona.id),
                              identificador: origen == .manual ? "campo.manual" : "campo.\(origen.rawValue).\(indice + 1)")
                }
            } header: {
                Text(titulo).textCase(nil)
            }
            .disabled(modelo.analizando)
        }
    }

    // MARK: Marca

    @ViewBuilder
    private var seccionMarca: some View {
        @Bindable var modelo = modelo
        Section {
            if modelo.modo == .foto {
                Toggle(L("Añadir marca de agua"), isOn: $modelo.conMarca)
                    .tint(Tema.relleno)
                    .accessibilityIdentifier("marca.activar")
                if modelo.conMarca {
                    CampoDestinatario(texto: $modelo.destinatario, recientes: Prefs.recientes)
                }
            }
            if modelo.conMarca {
                Picker(L("Intensidad"), selection: $modelo.fuerza) {
                    ForEach(FuerzaMarca.allCases) { Text($0.nombre).tag($0) }
                }
                .accessibilityIdentifier("marca.intensidad")
            }
            Toggle(L("Blanco y negro"), isOn: $modelo.grises)
                .tint(Tema.relleno)
                .accessibilityIdentifier("marca.grises")
        } header: {
            Text(L("Marca de agua")).textCase(nil)
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if modelo.conMarca {
                    Text(modelo.textoMarca).accessibilityIdentifier("marca.texto")
                }
                if modelo.grises, modelo.modo == .documento {
                    Text(L("Un banco u otra entidad puede rechazar una copia en blanco y negro."))
                        .accessibilityIdentifier("marca.avisoGrises")
                }
            }
        }
    }

    /// «Número de soporte 2»: hay documentos que repiten el dato en dos sitios.
    private func nombreNumerado(_ zona: ZonaLienzo) -> String {
        let iguales = modelo.zonas.filter { $0.nombre == zona.nombre }
        guard iguales.count > 1, let indice = iguales.firstIndex(where: { $0.id == zona.id }) else { return zona.nombre }
        return "\(zona.nombre) \(indice + 1)"
    }

    private func detalle(_ zona: ZonaLienzo) -> String {
        switch zona.posicion {
        case .aproximada: return L("Posición aproximada")
        case .encontrada: return L("Encontrado en la imagen")
        case .aMano: return L("Colocada por ti")
        }
    }

    private func enlace(_ id: UUID) -> Binding<Bool> {
        Binding(get: { modelo.zonas.first(where: { $0.id == id })?.activa ?? false },
                set: { modelo.fijar(id, activa: $0) })
    }
}
