import AVFoundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import VisionKit

/// De dónde viene la imagen, y las muestras para probar sin enseñar nada propio.
struct OrigenView: View {
    let modelo: ModeloFlujo
    let alAbrir: () -> Void
    let alCancelar: () -> Void
    @State private var eleccionFoto: PhotosPickerItem?
    @State private var verFototeca = false
    @State private var verArchivos = false
    @State private var verCamara = false
    @State private var miniaturas: [String: CGImage] = [:]

    private var titulo: String {
        if modelo.haySegundaCara { return L("Otra cara") }
        return modelo.modo == .documento ? L("Documento") : L("Foto")
    }

    /// Hay cámara de documentos del sistema o, si no, cualquier cámara de vídeo.
    private var hayCamara: Bool {
        modelo.modo == .documento && (VNDocumentCameraViewController.isSupported || AVCaptureDevice.default(for: .video) != nil || ModoPrueba.escenaCamara != nil)
    }

    private var muestras: [MuestraInfo] {
        let region = Prefs.region
        let lista = modelo.motor.muestras().filter { modelo.modo == .foto ? $0.esFoto : !$0.esFoto }
        let propias = lista.filter { ($0.clase?.esBritanica ?? false) == (region == "GB") }
        return propias + lista.filter { !propias.contains($0) }
    }

    var body: some View {
        List {
            if let error = modelo.errorOrigen {
                Section { Aviso(clase: .fallo, texto: error, identificador: "origen.error") }
            }
            Section {
                if hayCamara {
                    fila(L("Escanear"), "doc.viewfinder", id: "origen.escanear") { verCamara = true }
                }
                fila(L("Elegir de Fotos"), "photo.on.rectangle", id: "origen.fototeca") { verFototeca = true }
                fila(L("Elegir de Archivos"), "folder", id: "origen.archivos") { verArchivos = true }
                if let datos = ModoPrueba.imagenDePrueba {
                    fila("Imagen de la prueba", "testtube.2", id: "origen.prueba") {
                        abrir { await modelo.usar(datos: datos) }
                    }
                }
            }
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(muestras) { muestra in tarjeta(muestra) }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } header: {
                Text(L("Probar con una muestra")).textCase(nil)
            }
        }
        .disabled(modelo.cargando)
        .overlay {
            if modelo.cargando { ProgressView().controlSize(.large) }
        }
        .navigationTitle(titulo)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(L("Cancelar"), role: .cancel, action: alCancelar)
                    .accessibilityIdentifier("flujo.cancelar")
            }
        }
        .task {
            for muestra in muestras where miniaturas[muestra.id] == nil {
                miniaturas[muestra.id] = await modelo.motor.miniatura(de: muestra)
            }
        }
        .photosPicker(isPresented: $verFototeca, selection: $eleccionFoto, matching: .images, preferredItemEncoding: .compatible)
        .onChange(of: eleccionFoto) { _, nueva in
            guard let nueva else { return }
            eleccionFoto = nil
            abrir {
                guard let datos = try? await nueva.loadTransferable(type: Data.self) else {
                    modelo.falloDeLectura()
                    return false
                }
                return await modelo.usar(datos: datos)
            }
        }
        .fileImporter(isPresented: $verArchivos, allowedContentTypes: [.jpeg, .png, .heic, .pdf, .image]) { resultado in
            guard case .success(let url) = resultado else { return }
            let conAmbito = url.startAccessingSecurityScopedResource()
            let datos = try? Data(contentsOf: url)
            if conAmbito { url.stopAccessingSecurityScopedResource() }
            guard let datos else {
                modelo.falloDeLectura()
                return
            }
            abrir { await modelo.usar(datos: datos, esPDF: url.pathExtension.lowercased() == "pdf") }
        }
        .fullScreenCover(isPresented: $verCamara) {
            Group {
                if VNDocumentCameraViewController.isSupported {
                    EscanerDocumentos(alTerminar: recibir).ignoresSafeArea()
                } else {
                    CamaraView(alTerminar: recibir)
                }
            }
        }
    }

    private func recibir(_ datos: Data?) {
        verCamara = false
        if let datos { abrir { await modelo.usar(datos: datos) } }
    }

    private func abrir(_ accion: @escaping @MainActor () async -> Bool) {
        Task { if await accion() { alAbrir() } }
    }

    private func fila(_ titulo: String, _ simbolo: String, id: String, accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Label {
                Text(titulo).foregroundStyle(Color.primary)
            } icon: {
                Image(systemName: simbolo)
            }
        }
        .accessibilityIdentifier(id)
    }

    private func tarjeta(_ muestra: MuestraInfo) -> some View {
        Button {
            abrir { await modelo.usar(muestra: muestra) }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Color(.tertiarySystemFill)
                    .overlay {
                        if let miniatura = miniaturas[muestra.id] {
                            Image(decorative: miniatura, scale: 1).resizable().scaledToFill()
                        }
                    }
                    .frame(width: 164, height: 104)
                    .comoTarjeta(radio: 9)
                Text(muestra.nombre)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(width: 164, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("muestra.\(muestra.id)")
    }
}

extension ClaseDocumento {
    var esBritanica: Bool {
        switch self {
        case .pasaporteGB, .permisoGBAnverso, .permisoGBReverso: return true
        default: return false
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
            alTerminar(scan.pageCount > 0 ? scan.imageOfPage(at: 0).jpegData(compressionQuality: 0.95) : nil)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            alTerminar(nil)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            alTerminar(nil)
        }
    }
}
