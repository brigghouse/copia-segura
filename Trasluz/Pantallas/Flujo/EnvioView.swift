import SwiftUI
import UIKit

/// P6 · Comprobación y envío.
struct EnvioView: View {
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    @Environment(\.openURL) private var abrir
    @Environment(EstadoApp.self) private var estado
    let modelo: ModeloFlujo
    let alTerminar: () -> Void

    @State private var marcaVisible = false
    @State private var lineasVisibles = 0
    @State private var verCompartir = false
    @State private var verArchivos = false
    @State private var verAmpliada = false
    @State private var verApuntar = false
    @State private var avisoFotos: String?
    @State private var guardadoEnFotos = false

    private var aprobado: Bool { modelo.informe?.aprobado == true }

    var body: some View {
        @Bindable var modelo = modelo
        PasoFlujo(modelo: modelo, paso: .envio, nombre: L("Comprobar"), titulo: nil) {
            if let error = modelo.errorEnvio {
                Aviso(clase: .fallo, texto: error, identificador: "envio.error")
            }
            if let informe = modelo.informe, !informe.aprobado {
                Aviso(clase: .fallo, texto: L("La comprobación ha fallado. Vuelve al editor y corrige lo que se indica abajo. Así no se puede compartir."),
                      identificador: "envio.fallo")
            }
            vistaImagen
            if aprobado, modelo.requiereRevision {
                VStack(alignment: .leading, spacing: 8) {
                    Aviso(clase: .reserva, texto: L("La app no puede saber si queda algo a la vista. Amplía la copia y mírala entera antes de enviarla."),
                          identificador: "envio.mirala")
                    HojaView(relleno: 0) {
                        Toggle(isOn: $modelo.revisada) {
                            Text(L("La he mirado: todo lo que quería tapar está en negro")).tipo(.cuerpo)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .tint(Tema.Color.acento)
                        .padding(.horizontal, Tema.Medida.relleno)
                        .padding(.vertical, 6)
                        .frame(minHeight: 52)
                        .accessibilityIdentifier("envio.revisada")
                    }
                }
            }
            if modelo.conMarca {
                TalonView(codigo: modelo.codigo, grande: false)
            }
            VStack(alignment: .leading, spacing: 8) {
                Etiqueta(L("Comprobación"))
                if modelo.comprobando || modelo.informe == nil, modelo.errorEnvio == nil {
                    CargaBarra(texto: L("Volviendo a leer el archivo final…")).padding(.vertical, 8)
                } else if let informe = modelo.informe {
                    HojaView(relleno: 0) {
                        ForEach(Array(lineas(informe).enumerated()), id: \.offset) { indice, linea in
                            if indice > 0 { Filete() }
                            linea
                                .opacity(indice < lineasVisibles ? 1 : 0)
                                .accessibilityHidden(indice >= lineasVisibles)
                                .offset(y: indice < lineasVisibles ? 0 : 6)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Etiqueta(L("Antes de enviar"))
                HojaView {
                    VStack(alignment: .leading, spacing: 12) {
                        PuntoBarra(texto: L("Comprueba quién te la pide y que de verdad la necesita."), tipo: .nota)
                        PuntoBarra(texto: L("Envía solo lo necesario: una cara si basta con una."), tipo: .nota)
                        PuntoBarra(texto: L("Usa un canal de confianza, no un enlace que te llegue por mensaje."), tipo: .nota)
                        PuntoBarra(texto: L("Pide que la borren cuando termine el trámite."), tipo: .nota)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Etiqueta(L("Formato"))
                Picker(L("Formato"), selection: Binding(get: { modelo.formato },
                                                        set: { nuevo in Task { await modelo.cambiar(formato: nuevo) } })) {
                    ForEach(FormatoCopia.allCases) { formato in
                        Text(formato.nombre).tag(formato)
                    }
                }
                .pickerStyle(.segmented)
                .frame(minHeight: Tema.Medida.toque)
                .disabled(modelo.comprobando)
                .accessibilityIdentifier("envio.formato")
            }
            if aprobado {
                VStack(alignment: .leading, spacing: 12) {
                    if let avisoFotos {
                        Aviso(clase: .fallo, texto: avisoFotos, enlace: L("Abrir Ajustes"), alPulsar: {
                            if let url = URL(string: UIApplication.openSettingsURLString) { abrir(url) }
                        }, identificador: "envio.avisoFotos")
                    }
                    if guardadoEnFotos {
                        Aviso(clase: .informativo, texto: L("Guardada en Fotos."), identificador: "envio.guardada")
                    }
                    if modelo.formato == .jpeg {
                        BotonSecundario(L("Guardar en Fotos"), icono: "square.and.arrow.down") { guardarEnFotos() }
                            .disabled(!modelo.puedeSalir)
                            .accessibilityIdentifier("envio.fotos")
                    }
                    BotonSecundario(L("Guardar en Archivos"), icono: "folder.badge.plus") { verArchivos = true }
                        .disabled(!modelo.puedeSalir)
                        .accessibilityIdentifier("envio.archivos")
                    if modelo.modo == .documento, !modelo.haySegundaCara {
                        BotonTexto(L("Añadir otra cara"), icono: "plus") { modelo.anadirOtraCara() }
                            .disabled(!modelo.puedeSalir)
                            .accessibilityIdentifier("envio.otraCara")
                    }
                }
            }
        } pie: {
            FranjaInferior {
                if aprobado {
                    if !modelo.puedeSalir, !modelo.comprobando {
                        Text(L("Mira la copia y márcalo arriba para poder compartirla")).tipo(.pie, Tema.Color.tinta2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    BotonPrincipal(L("Compartir"), icono: "square.and.arrow.up") {
                        if ModoPrueba.activo { verApuntar = true } else { verCompartir = true }
                    }
                    .disabled(!modelo.puedeSalir)
                    .accessibilityIdentifier("envio.compartir")
                } else {
                    BotonPrincipal(L("Volver al editor")) {
                        if !modelo.ruta.isEmpty { modelo.ruta.removeLast() }
                    }
                    .disabled(modelo.comprobando)
                    .accessibilityIdentifier("envio.volver")
                }
            }
        }
        .onChange(of: modelo.informe) { _, nuevo in
            if nuevo != nil { revelar() }
        }
        .onAppear { if modelo.informe != nil { revelar() } }
        .sheet(isPresented: $verCompartir) {
            HojaCompartir(elementos: modelo.archivos) { completado in
                verCompartir = false
                if completado { verApuntar = true }
            }
        }
        .sheet(isPresented: $verArchivos) {
            ExportarArchivos(urls: modelo.archivos) { guardado in
                verArchivos = false
                if guardado { verApuntar = true }
            }
        }
        .sheet(isPresented: $verApuntar) {
            GuardadoRegistroView(modelo: modelo, alTerminar: alTerminar)
                .presentationDetents([.medium, .large])
        }
        .fullScreenCover(isPresented: $verAmpliada) {
            if let imagen = modelo.imagenFinal {
                ImagenAmpliada(imagen: imagen) { verAmpliada = false }
            }
        }
    }

    @ViewBuilder
    private var vistaImagen: some View {
        if let final = modelo.imagenFinal {
            Button { verAmpliada = true } label: {
                ZStack {
                    if let base = modelo.imagenSinMarca {
                        Image(decorative: base, scale: 1).resizable().scaledToFit()
                    }
                    Image(decorative: final, scale: 1).resizable().scaledToFit()
                        .opacity(marcaVisible || modelo.imagenSinMarca == nil ? 1 : 0)
                }
                .frame(maxWidth: .infinity, maxHeight: 240)
                .padding(12)
                .background(marcaVisible ? Tema.Color.hoja : Tema.Color.hundido, in: RoundedRectangle(cornerRadius: Tema.Medida.radioHoja))
                .overlay(RoundedRectangle(cornerRadius: Tema.Medida.radioHoja).strokeBorder(Tema.Color.linea, lineWidth: Tema.Medida.filete))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(modelo.haySegundaCara ? L("Copia final, segunda cara. Toca para ampliar.") : L("Copia final. Toca para ampliar."))
            .accessibilityIdentifier("envio.imagen")
            .onAppear {
                guard !marcaVisible else { return }
                withAnimation(sinMovimiento ? .easeInOut(duration: 0.2) : .easeInOut(duration: 0.6)) { marcaVisible = true }
            }
        }
    }

    private func lineas(_ informe: InformeSalida) -> [LineaInforme] {
        var lista: [LineaInforme] = []
        let ubicacion = informe.habiaUbicacion ? L("Ubicación: había, ya no") : L("Ubicación: no había")
        lista.append(LineaInforme(estado: informe.metadatosLimpios ? .bien : .fallo, rotulo: L("Metadatos"),
                                  valor: informe.metadatosLimpios ? ubicacion : L("Quedan metadatos en el archivo."),
                                  identificador: "informe.metadatos"))
        if !informe.camposLegibles.isEmpty {
            let nombres = informe.camposLegibles.map(\.nombre).joined(separator: ", ")
            lista.append(LineaInforme(estado: .fallo, rotulo: nombres,
                                      valor: L("Todavía se lee en la copia. Vuelve al editor y pon la zona encima del dato."), identificador: "informe.lectura"))
        } else if informe.zonasVerificadas == 0 {
            lista.append(LineaInforme(estado: .reserva, rotulo: L("Zonas tapadas"), valor: L("No has tapado nada."), identificador: "informe.lectura"))
        } else if !informe.lecturaDisponible {
            lista.append(LineaInforme(estado: .reserva, rotulo: L("Zonas tapadas"),
                                      valor: L("No he podido volver a leer el texto. Revisa la imagen antes de enviarla."), identificador: "informe.lectura"))
        } else {
            lista.append(LineaInforme(estado: .bien,
                                      rotulo: informe.zonasVerificadas == 1 ? L("1 zona tapada") : L("%lld zonas tapadas", informe.zonasVerificadas),
                                      valor: L("En negro en el archivo final. Lo que pude leer debajo ya no se lee."), identificador: "informe.lectura"))
        }
        if !informe.porRevisar.isEmpty {
            lista.append(LineaInforme(estado: .reserva, rotulo: informe.porRevisar.map(\.nombre).joined(separator: ", "),
                                      valor: L("Posición aproximada, sin confirmar. Mira que el negro cubra el dato entero."), identificador: "informe.revisar"))
        }
        switch informe.marcaPresente {
        case true?:
            lista.append(LineaInforme(estado: .bien, rotulo: L("Marca de agua"), valor: L("Cubre toda la imagen"), identificador: "informe.marca"))
        case false?:
            lista.append(LineaInforme(estado: .fallo, rotulo: L("Marca de agua"), valor: L("No cubre toda la imagen."), identificador: "informe.marca"))
        case nil:
            lista.append(LineaInforme(estado: .reserva, rotulo: L("Marca de agua"), valor: L("Sin marca de agua"), identificador: "informe.marca"))
        }
        return lista
    }

    private func revelar() {
        let total = 4
        if sinMovimiento {
            lineasVisibles = total
        } else {
            lineasVisibles = 0
            for indice in 1...total {
                withAnimation(.easeOut(duration: 0.2).delay(0.12 * Double(indice))) { lineasVisibles = indice }
            }
        }
        UINotificationFeedbackGenerator().notificationOccurred(aprobado ? .success : .error)
    }

    private func guardarEnFotos() {
        Task {
            let hecho = await modelo.motor.guardarEnFotos(modelo.archivos)
            guardadoEnFotos = hecho
            avisoFotos = hecho ? nil : L("Trasluz no tiene permiso para guardar en Fotos. Puedes darlo en Ajustes.")
            if hecho { verApuntar = true }
        }
    }
}

/// Hoja de compartir del sistema. Avisa de si se completó.
struct HojaCompartir: UIViewControllerRepresentable {
    let elementos: [URL]
    let alTerminar: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controlador = UIActivityViewController(activityItems: elementos, applicationActivities: nil)
        let aviso = alTerminar
        controlador.completionWithItemsHandler = { _, completado, _, _ in aviso(completado) }
        return controlador
    }

    func updateUIViewController(_ controlador: UIActivityViewController, context: Context) {}
}

/// «Guardar en Archivos»: exporta una copia de los archivos temporales.
struct ExportarArchivos: UIViewControllerRepresentable {
    let urls: [URL]
    let alTerminar: (Bool) -> Void

    func makeCoordinator() -> Coordinador { Coordinador(alTerminar: alTerminar) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let controlador = UIDocumentPickerViewController(forExporting: urls, asCopy: true)
        controlador.delegate = context.coordinator
        return controlador
    }

    func updateUIViewController(_ controlador: UIDocumentPickerViewController, context: Context) {}

    final class Coordinador: NSObject, UIDocumentPickerDelegate {
        let alTerminar: (Bool) -> Void

        init(alTerminar: @escaping (Bool) -> Void) {
            self.alTerminar = alTerminar
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            alTerminar(true)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            alTerminar(false)
        }
    }
}

/// Imagen final a pantalla completa, con zoom.
struct ImagenAmpliada: View {
    let imagen: CGImage
    let cerrar: () -> Void
    @State private var escala: CGFloat = 1
    @State private var escalaBase: CGFloat = 1

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            ScrollView([.horizontal, .vertical]) {
                Image(decorative: imagen, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .containerRelativeFrame([.horizontal, .vertical]) { largo, _ in largo * escala }
            }
            .gesture(MagnificationGesture()
                .onChanged { escala = min(max(escalaBase * $0, 1), 5) }
                .onEnded { _ in escalaBase = escala })
            .accessibilityLabel(L("Copia final ampliada"))
            Button(action: cerrar) {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: Tema.Medida.toque, height: Tema.Medida.toque)
                    .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: Tema.Medida.radioControl))
            }
            .padding(12)
            .accessibilityLabel(L("Cerrar"))
            .accessibilityIdentifier("ampliada.cerrar")
        }
    }
}

/// P7 · Guardado en registro: hoja tras compartir.
struct GuardadoRegistroView: View {
    @Environment(EstadoApp.self) private var estado
    @Environment(\.dismiss) private var cerrar
    let modelo: ModeloFlujo
    let alTerminar: () -> Void
    @State private var notas = ""
    @State private var meses = 0
    @State private var guardando = false
    @State private var fallo: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(L("¿Apunto esta copia?")).tipo(.titulo).accessibilityAddTraits(.isHeader)
                Text(L("Solo se guarda a quién, para qué y cuándo. Nunca la imagen."))
                    .tipo(.nota, Tema.Color.tinta2).fixedSize(horizontal: false, vertical: true)
                TalonView(codigo: modelo.codigo)
                HojaView(relleno: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        ParDato(rotulo: L("Destinatario"), valor: modelo.destinatarioLimpio.isEmpty ? L("Sin destinatario") : modelo.destinatarioLimpio)
                        if let proposito = modelo.proposito {
                            Filete(sangria: 0)
                            ParDato(rotulo: L("Finalidad"), valor: proposito.nombre)
                        }
                    }
                    .padding(.horizontal, Tema.Medida.relleno)
                }
                CampoTexto(rotulo: L("Notas"), marcador: L("Opcional"), texto: $notas, maximo: 280,
                           identificador: "registro.notas", variasLineas: true)
                VStack(alignment: .leading, spacing: 6) {
                    Etiqueta(L("Avisarme para pedir que la borren"))
                    HojaView(relleno: 0) {
                        Picker(L("Avisarme para pedir que la borren"), selection: $meses) {
                            Text(L("Nunca")).tag(0)
                            Text(L("Dentro de 1 mes")).tag(1)
                            Text(L("Dentro de 3 meses")).tag(3)
                            Text(L("Dentro de 6 meses")).tag(6)
                            Text(L("Dentro de 12 meses")).tag(12)
                        }
                        .pickerStyle(.menu)
                        .tint(Tema.Color.acento)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: Tema.Medida.altoFila, alignment: .leading)
                        .accessibilityIdentifier("registro.aviso")
                    }
                }
                if let fallo {
                    Aviso(clase: .fallo, texto: fallo, identificador: "registro.fallo")
                }
                BotonPrincipal(L("Apuntar copia")) { apuntar() }
                    .disabled(guardando)
                    .accessibilityIdentifier("registro.guardar")
                BotonTexto(L("No apuntar")) {
                    cerrar()
                    alTerminar()
                }
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("registro.noGuardar")
            }
            .padding(Tema.Medida.margen)
        }
        .fondoPantalla()
    }

    private func apuntar() {
        guardando = true
        Task {
            let aviso = meses > 0 ? Calendar.current.date(byAdding: .month, value: meses, to: Date()) : nil
            var apunte = modelo.apunte(notas: notas, aviso: aviso)
            if aviso != nil, !(await Recordatorios.programar(para: apunte)) {
                // Sin permiso de avisos se apunta igualmente, sin recordatorio.
                apunte.avisoBorrado = nil
            }
            if await estado.guardar(apunte) {
                Prefs.recordar(destinatario: apunte.destinatario)
                cerrar()
                alTerminar()
            } else {
                guardando = false
                fallo = L("No he podido guardar el apunte. Vuelve a intentarlo.")
            }
        }
    }
}
