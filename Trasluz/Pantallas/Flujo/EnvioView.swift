import SwiftUI
import UIKit

/// La copia final: mirarla, ver qué se ha comprobado y compartirla.
struct EnvioView: View {
    @Environment(EstadoApp.self) private var estado
    let modelo: ModeloFlujo
    let alTerminar: () -> Void

    @State private var verCompartir = false
    @State private var verAmpliada = false
    @State private var falloApunte = false

    private var aprobado: Bool { modelo.informe?.aprobado == true }

    var body: some View {
        @Bindable var modelo = modelo
        List {
            if let error = modelo.errorEnvio {
                Section { Aviso(clase: .fallo, texto: error, identificador: "envio.error") }
            } else if modelo.informe != nil, !aprobado {
                Section {
                    Aviso(clase: .fallo, texto: L("Así no se puede compartir. Vuelve atrás y corrige lo que se indica abajo."), identificador: "envio.fallo")
                }
            }
            Section {
                vistaImagen
                    .listRowInsets(EdgeInsets(top: 6, leading: 2, bottom: 14, trailing: 2))
                    .listRowBackground(Color.clear)
            }
            if aprobado, modelo.requiereRevision {
                Section {
                    Toggle(L("La he mirado: todo lo que quería tapar está en negro"), isOn: $modelo.revisada)
                        .tint(Tema.relleno)
                        .accessibilityIdentifier("envio.revisada")
                } footer: {
                    Text(L("La app no puede saber si queda algo a la vista. Amplía la copia y mírala entera antes de enviarla."))
                        .accessibilityIdentifier("envio.mirala")
                }
            }
            Section {
                if modelo.informe == nil, modelo.errorEnvio == nil {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text(L("Volviendo a leer el archivo final…")).foregroundStyle(.secondary)
                    }
                } else if let informe = modelo.informe {
                    ForEach(lineas(informe), id: \.identificador) { $0 }
                }
            } header: {
                Text(L("Comprobación")).textCase(nil)
            }
            Section {
                Picker(L("Formato"), selection: Binding(get: { modelo.formato }, set: { nuevo in Task { await modelo.cambiar(formato: nuevo) } })) {
                    ForEach(FormatoCopia.allCases) { Text($0.nombre).tag($0) }
                }
                .disabled(modelo.comprobando)
                .accessibilityIdentifier("envio.formato")
                if modelo.modo == .documento, !modelo.haySegundaCara, aprobado {
                    Button(L("Añadir otra cara")) { modelo.anadirOtraCara() }
                        .disabled(!modelo.puedeSalir)
                        .accessibilityIdentifier("envio.otraCara")
                }
            }
            if !modelo.destinatarioLimpio.isEmpty {
                Section {
                    Toggle(L("Apuntar a quién se la doy"), isOn: $modelo.apuntar)
                        .tint(Tema.relleno)
                        .accessibilityIdentifier("registro.apuntar")
                    if modelo.apuntar {
                        Picker(L("Avisarme para pedir el borrado"), selection: $modelo.mesesAviso) {
                            Text(L("Nunca")).tag(0)
                            Text(L("En 1 mes")).tag(1)
                            Text(L("En 3 meses")).tag(3)
                            Text(L("En 6 meses")).tag(6)
                            Text(L("En 12 meses")).tag(12)
                        }
                        .accessibilityIdentifier("registro.aviso")
                    }
                } footer: {
                    Text(L("Solo se guarda a quién, para qué y cuándo. Nunca la imagen."))
                }
            }
            if modelo.modo == .documento {
                Section {
                    consejo("person.fill.questionmark", L("Comprueba quién te la pide y que de verdad la necesita."))
                    consejo("rectangle.portrait.on.rectangle.portrait", L("Envía solo lo necesario: una cara si basta con una."))
                    consejo("lock", L("Usa un canal de confianza, no un enlace que te llegue por mensaje."))
                    consejo("trash", L("Pide que la borren cuando termine el trámite."))
                } header: {
                    Text(L("Antes de enviar")).textCase(nil)
                }
            }
        }
        .navigationTitle(L("Revisar"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                Spacer()
                if modelo.informe != nil, !aprobado {
                    Button(L("Volver al editor")) { modelo.ruta = [] }
                        .botonPrincipal()
                        .accessibilityIdentifier("envio.volver")
                } else {
                    Button(L("Compartir")) {
                        if ModoPrueba.activo { terminar() } else { verCompartir = true }
                    }
                    .botonPrincipal()
                    .disabled(!modelo.puedeSalir)
                    .accessibilityHint(modelo.puedeSalir ? "" : L("Antes marca que has mirado la copia"))
                    .accessibilityIdentifier("envio.compartir")
                }
            }
        }
        .onChange(of: modelo.informe) { _, nuevo in
            if let nuevo { UINotificationFeedbackGenerator().notificationOccurred(nuevo.aprobado ? .success : .error) }
        }
        .sheet(isPresented: $verCompartir) {
            HojaCompartir(elementos: modelo.archivos) { completado in
                verCompartir = false
                if completado { terminar() }
            }
            .presentationDetents([.medium, .large])
        }
        .fullScreenCover(isPresented: $verAmpliada) {
            if let imagen = modelo.imagenFinal {
                ImagenAmpliada(imagen: imagen) { verAmpliada = false }
            }
        }
        .alert(L("La copia se ha compartido, pero no he podido apuntarla."), isPresented: $falloApunte) {
            Button(L("Aceptar"), action: alTerminar)
        }
    }

    @ViewBuilder
    private var vistaImagen: some View {
        if let final = modelo.imagenFinal {
            Button { verAmpliada = true } label: {
                Image(decorative: final, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .comoTarjeta(radio: modelo.modo == .documento ? 10 : 6)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(.black.opacity(0.55), in: Circle())
                            .padding(8)
                    }
                    .frame(maxWidth: .infinity, maxHeight: 380)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(modelo.haySegundaCara ? L("Copia final, segunda cara. Toca para ampliar.") : L("Copia final. Toca para ampliar."))
            .accessibilityIdentifier("envio.imagen")
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 220)
        }
    }

    private func consejo(_ simbolo: String, _ texto: String) -> some View {
        Label {
            Text(texto).font(.subheadline)
        } icon: {
            Image(systemName: simbolo).foregroundStyle(.secondary)
        }
    }

    private func lineas(_ informe: InformeSalida) -> [LineaInforme] {
        var lista: [LineaInforme] = []
        if !informe.camposLegibles.isEmpty {
            let nombres = informe.camposLegibles.map(\.nombre).joined(separator: ", ")
            lista.append(LineaInforme(estado: .fallo, rotulo: nombres,
                                      valor: L("Todavía se lee en la copia. Pon la zona encima del dato."), identificador: "informe.lectura"))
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
            lista.append(LineaInforme(estado: .bien, rotulo: L("Marca de agua"), valor: L("Cubre toda la imagen. Código %@", modelo.codigo), identificador: "informe.marca"))
        case false?:
            lista.append(LineaInforme(estado: .fallo, rotulo: L("Marca de agua"), valor: L("No cubre toda la imagen."), identificador: "informe.marca"))
        case nil where modelo.modo == .foto:
            // En una foto la marca es opcional: que no la lleve no es un aviso.
            break
        case nil:
            lista.append(LineaInforme(estado: .reserva, rotulo: L("Marca de agua"), valor: L("Sin marca de agua"), identificador: "informe.marca"))
        }
        let ubicacion = informe.habiaUbicacion ? L("Ubicación: había, ya no") : L("Ubicación: no había")
        lista.append(LineaInforme(estado: informe.metadatosLimpios ? .bien : .fallo, rotulo: L("Metadatos"),
                                  valor: informe.metadatosLimpios ? ubicacion : L("Quedan metadatos en el archivo."),
                                  identificador: "informe.metadatos"))
        return lista
    }

    /// La copia ya ha salido: se apunta, si se pidió, y se cierra.
    private func terminar() {
        guard modelo.seApunta else {
            alTerminar()
            return
        }
        Task {
            var apunte = modelo.apunte()
            if apunte.avisoBorrado != nil, !(await Recordatorios.programar(para: apunte)) {
                // Sin permiso de avisos se apunta igualmente, sin recordatorio.
                apunte.avisoBorrado = nil
            }
            if await estado.guardar(apunte) {
                Prefs.recordar(destinatario: apunte.destinatario)
                alTerminar()
            } else {
                falloApunte = true
            }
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

/// Imagen final a pantalla completa, con el zoom del sistema.
struct ImagenAmpliada: View {
    let imagen: CGImage
    let cerrar: () -> Void

    var body: some View {
        NavigationStack {
            VistaConZoom(imagen: imagen)
                .ignoresSafeArea()
                .background(Color.black.ignoresSafeArea())
                .accessibilityLabel(L("Copia final ampliada"))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(action: cerrar) { Label(L("Cerrar"), systemImage: "xmark") }
                            .accessibilityIdentifier("ampliada.cerrar")
                    }
                }
        }
        .preferredColorScheme(.dark)
    }
}

/// Pellizco, doble toque y desplazamiento con `UIScrollView`.
struct VistaConZoom: UIViewRepresentable {
    let imagen: CGImage

    func makeUIView(context: Context) -> Zoom { Zoom(imagen: UIImage(cgImage: imagen)) }
    func updateUIView(_ vista: Zoom, context: Context) {}

    final class Zoom: UIScrollView, UIScrollViewDelegate {
        private let foto: UIImageView
        private var ultimo: CGSize = .zero

        init(imagen: UIImage) {
            foto = UIImageView(image: imagen)
            super.init(frame: .zero)
            delegate = self
            backgroundColor = .black
            contentInsetAdjustmentBehavior = .never
            showsHorizontalScrollIndicator = false
            showsVerticalScrollIndicator = false
            minimumZoomScale = 1
            maximumZoomScale = 6
            foto.contentMode = .scaleAspectFit
            addSubview(foto)
            let toque = UITapGestureRecognizer(target: self, action: #selector(alternar(_:)))
            toque.numberOfTapsRequired = 2
            addGestureRecognizer(toque)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            if bounds.size != ultimo, let medida = foto.image?.size, medida.width > 0, bounds.width > 0 {
                ultimo = bounds.size
                zoomScale = 1
                let escala = min(bounds.width / medida.width, bounds.height / medida.height)
                foto.frame = CGRect(origin: .zero, size: CGSize(width: medida.width * escala, height: medida.height * escala))
                contentSize = foto.frame.size
            }
            centrar()
        }

        private func centrar() {
            contentInset = UIEdgeInsets(top: max((bounds.height - foto.frame.height) / 2, 0), left: max((bounds.width - foto.frame.width) / 2, 0),
                                        bottom: 0, right: 0)
        }

        @objc private func alternar(_ toque: UITapGestureRecognizer) {
            if zoomScale > 1 {
                setZoomScale(1, animated: true)
            } else {
                let p = toque.location(in: foto)
                let lado = CGSize(width: bounds.width / 3, height: bounds.height / 3)
                zoom(to: CGRect(x: p.x - lado.width / 2, y: p.y - lado.height / 2, width: lado.width, height: lado.height), animated: true)
            }
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { foto }
        func scrollViewDidZoom(_ scrollView: UIScrollView) { centrar() }
    }
}
