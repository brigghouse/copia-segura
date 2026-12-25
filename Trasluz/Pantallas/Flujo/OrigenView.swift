import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import VisionKit

/// P2 · Origen: de dónde viene la imagen.
struct OrigenView: View {
    let modelo: ModeloFlujo
    @State private var eleccionFoto: PhotosPickerItem?
    @State private var verFototeca = false
    @State private var verArchivos = false
    @State private var verEscaner = false

    var body: some View {
        PasoFlujo(modelo: modelo, paso: nil, nombre: L("Origen"),
                  titulo: modelo.haySegundaCara ? L("Añade la otra cara") : L("¿De dónde viene la imagen?")) {
            VStack(alignment: .leading, spacing: 12) {
                if let error = modelo.errorOrigen {
                    Aviso(clase: .fallo, texto: error, identificador: "origen.error")
                }
                if modelo.cargando {
                    CargaBarra(texto: L("Abriendo la imagen…")).padding(.vertical, 8)
                }
                if VNDocumentCameraViewController.isSupported, modelo.modo == .documento {
                    FilaAccion(icono: "doc.viewfinder", titulo: L("Escanear con la cámara"),
                               pie: L("Detecta los bordes del documento.")) { verEscaner = true }
                        .accessibilityIdentifier("origen.escanear")
                }
                FilaAccion(icono: "photo.on.rectangle", titulo: L("Elegir de la fototeca"),
                           pie: L("Trasluz solo recibe la foto que elijas.")) { verFototeca = true }
                    .accessibilityIdentifier("origen.fototeca")
                FilaAccion(icono: "folder", titulo: L("Elegir de Archivos"),
                           pie: L("JPEG, PNG, HEIC o la primera página de un PDF.")) { verArchivos = true }
                    .accessibilityIdentifier("origen.archivos")
                FilaAccion(icono: "doc.text.image", titulo: L("Probar con una muestra"),
                           pie: L("Documentos inventados para probar sin enseñar el tuyo.")) { modelo.ruta.append(.muestras) }
                    .accessibilityIdentifier("origen.muestra")
                if let datos = ModoPrueba.imagenDePrueba {
                    FilaAccion(icono: "doc.text.image", titulo: "Imagen de la prueba", pie: "Solo en pruebas de interfaz.") {
                        Task { await modelo.usar(datos: datos) }
                    }
                    .accessibilityIdentifier("origen.prueba")
                }
            }
            .disabled(modelo.cargando)
        } pie: {
            EmptyView()
        }
        .photosPicker(isPresented: $verFototeca, selection: $eleccionFoto, matching: .images, preferredItemEncoding: .compatible)
        .onChange(of: eleccionFoto) { _, nueva in
            guard let nueva else { return }
            eleccionFoto = nil
            Task {
                if let datos = try? await nueva.loadTransferable(type: Data.self) {
                    await modelo.usar(datos: datos)
                } else {
                    modelo.falloDeLectura()
                }
            }
        }
        .fileImporter(isPresented: $verArchivos, allowedContentTypes: [.jpeg, .png, .heic, .pdf, .image]) { resultado in
            guard case .success(let url) = resultado else { return }
            let conAmbito = url.startAccessingSecurityScopedResource()
            let datos = try? Data(contentsOf: url)
            if conAmbito { url.stopAccessingSecurityScopedResource() }
            let esPDF = url.pathExtension.lowercased() == "pdf"
            Task {
                if let datos {
                    await modelo.usar(datos: datos, esPDF: esPDF)
                } else {
                    modelo.falloDeLectura()
                }
            }
        }
        .fullScreenCover(isPresented: $verEscaner) {
            EscanerDocumentos { datos in
                verEscaner = false
                if let datos { Task { await modelo.usar(datos: datos) } }
            }
            .ignoresSafeArea()
        }
    }
}

/// Cámara de documentos de VisionKit. Devuelve la primera página como JPEG, o `nil` si se cancela.
struct EscanerDocumentos: UIViewControllerRepresentable {
    let alTerminar: (Data?) -> Void

    func makeCoordinator() -> Coordinador { Coordinador(alTerminar: alTerminar) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controlador = VNDocumentCameraViewController()
        controlador.delegate = context.coordinator
        return controlador
    }

    func updateUIViewController(_ controlador: VNDocumentCameraViewController, context: Context) {}

    final class Coordinador: NSObject, VNDocumentCameraViewControllerDelegate {
        let alTerminar: (Data?) -> Void

        init(alTerminar: @escaping (Data?) -> Void) {
            self.alTerminar = alTerminar
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            let datos = scan.pageCount > 0 ? scan.imageOfPage(at: 0).jpegData(compressionQuality: 0.95) : nil
            alTerminar(datos)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            alTerminar(nil)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            alTerminar(nil)
        }
    }
}

/// P12 · Muestras: documentos ficticios y foto de prueba.
struct MuestrasView: View {
    let modelo: ModeloFlujo
    @State private var miniaturas: [String: CGImage] = [:]

    private var lista: [MuestraInfo] {
        modelo.motor.muestras().filter { modelo.modo == .foto ? $0.esFoto : !$0.esFoto }
    }

    var body: some View {
        PasoFlujo(modelo: modelo, paso: .muestras, nombre: L("Origen"), titulo: L("Elige una muestra")) {
            VStack(alignment: .leading, spacing: 12) {
                if modelo.cargando {
                    CargaBarra(texto: L("Abriendo la imagen…"))
                }
                ForEach(lista) { muestra in
                    Button {
                        Task { await modelo.usar(muestra: muestra) }
                    } label: {
                        HStack(spacing: 12) {
                            Group {
                                if let miniatura = miniaturas[muestra.id] {
                                    Image(decorative: miniatura, scale: 1).resizable().scaledToFill()
                                } else {
                                    Tema.Color.hundido
                                }
                            }
                            .frame(width: 96, height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 3.5))
                            .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(muestra.nombre).tipo(.cuerpoFuerte).fixedSize(horizontal: false, vertical: true)
                                Text(L("Datos inventados")).tipo(.nota, Tema.Color.tinta2)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                    }
                    .buttonStyle(EstiloFila())
                    .accessibilityIdentifier("muestra.\(muestra.id)")
                }
            }
            .disabled(modelo.cargando)
        } pie: {
            EmptyView()
        }
        .task {
            for muestra in lista where miniaturas[muestra.id] == nil {
                miniaturas[muestra.id] = await modelo.motor.miniatura(de: muestra)
            }
        }
    }
}
