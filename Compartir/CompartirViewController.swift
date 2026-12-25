import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Extensión de compartir de Trasluz (E1): quita los metadatos de una imagen, tapa las caras
/// detectadas, añade la marca si se pide y vuelve a abrir la hoja de compartir.
final class CompartirViewController: UIViewController {
    private let modelo = ModeloCompartir()
    private var cortina: UIViewController?

    override func viewDidLoad() {
        super.viewDidLoad()
        Tipografia.registrar()
        let vista = CompartirView(modelo: modelo,
                                  alCompartir: { [weak self] urls in self?.compartir(urls) },
                                  alCerrar: { [weak self] in self?.terminar() })
        let anfitrion = UIHostingController(rootView: vista)
        addChild(anfitrion)
        anfitrion.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(anfitrion.view)
        NSLayoutConstraint.activate([
            anfitrion.view.topAnchor.constraint(equalTo: view.topAnchor),
            anfitrion.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            anfitrion.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            anfitrion.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        anfitrion.didMove(toParent: self)
        // Lo mismo que en la app: la imagen no debe salir en el conmutador de apps.
        let centro = NotificationCenter.default
        centro.addObserver(self, selector: #selector(correrCortina), name: .NSExtensionHostWillResignActive, object: nil)
        centro.addObserver(self, selector: #selector(descorrerCortina), name: .NSExtensionHostDidBecomeActive, object: nil)
        cargarAdjunto()
    }

    @objc private func correrCortina() {
        guard cortina == nil else { return }
        let tapa = VistaCortina()
        addChild(tapa)
        tapa.view.frame = view.bounds
        tapa.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(tapa.view)
        tapa.didMove(toParent: self)
        cortina = tapa
    }

    @objc private func descorrerCortina() {
        cortina?.willMove(toParent: nil)
        cortina?.view.removeFromSuperview()
        cortina?.removeFromParent()
        cortina = nil
    }

    private func cargarAdjunto() {
        let elementos = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        let proveedor = elementos.flatMap { $0.attachments ?? [] }
            .first { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
        guard let proveedor else {
            modelo.fallar()
            return
        }
        let modelo = self.modelo
        _ = proveedor.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { datos, _ in
            Task { @MainActor in
                if let datos {
                    await modelo.cargar(datos)
                } else {
                    modelo.fallar()
                }
            }
        }
    }

    private func compartir(_ urls: [URL]) {
        let hoja = UIActivityViewController(activityItems: urls, applicationActivities: nil)
        hoja.completionWithItemsHandler = { [weak self] _, completado, _, _ in
            if completado { self?.terminar() }
        }
        present(hoja, animated: true)
    }

    private func terminar() {
        modelo.cerrar()
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}

@MainActor
@Observable
final class ModeloCompartir {
    // Se trabaja a 2000 px como máximo: una extensión tiene poca memoria.
    private let motor = MotorNucleo(ladoDeTrabajo: 2000)
    private(set) var entrada: Entrada?
    private(set) var caras: [ZonaLienzo] = []
    /// La imagen tal como saldrá, para que se vea qué queda tapado.
    private(set) var previa: CGImage?
    private(set) var cargando = true
    private(set) var ilegible = false
    private(set) var trabajando = false
    private(set) var guardada = false
    var fallo: String?
    var taparCaras = true { didSet { Task { await actualizarPrevia() } } }
    var conMarca = false
    var destinatario = ""

    var puedeSalir: Bool {
        entrada != nil && !trabajando && (!conMarca || !destinatario.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    func fallar() {
        cargando = false
        ilegible = true
    }

    func cargar(_ datos: Data) async {
        // Si iOS cerró la extensión a medias, aquí quedaría el archivo de la vez anterior.
        motor.limpiarTemporales()
        do {
            let leida = try await motor.cargar(datos: datos, esPDF: false)
            entrada = leida
            caras = await motor.caras(en: leida)
            await actualizarPrevia()
            cargando = false
        } catch {
            fallar()
        }
    }

    private func actualizarPrevia() async {
        guard let entrada else { return }
        let pagina = PaginaCopia(carga: entrada, zonas: taparCaras ? caras : [], marca: nil, grises: false)
        previa = await motor.componer(pagina, ladoMayor: 900)
    }

    /// Compone y exporta la imagen sin metadatos. Devuelve los archivos temporales.
    func preparar() async -> [URL] {
        guard let entrada, !trabajando else { return [] }
        trabajando = true
        fallo = nil
        defer { trabajando = false }
        let marca = conMarca ? DatosMarca(destinatario: destinatario.trimmingCharacters(in: .whitespaces), finalidad: "", fecha: Date(),
                                          codigo: motor.nuevoCodigo(), fuerza: .normal, grises: false,
                                          enIngles: Bundle.main.preferredLocalizations.first?.hasPrefix("en") ?? false) : nil
        let pagina = PaginaCopia(carga: entrada, zonas: taparCaras ? caras : [], marca: marca, grises: false)
        guard let urls = try? await motor.exportar(paginas: [pagina], formato: .jpeg, ladoMayor: 2000) else {
            fallo = L("No he podido preparar el archivo. Comprueba que queda espacio en el iPhone y vuelve a intentarlo.")
            return []
        }
        guard motor.sinMetadatos(urls) else {
            fallo = L("Quedan metadatos en el archivo.")
            return []
        }
        return urls
    }

    func guardarEnFotos() async {
        let urls = await preparar()
        guard !urls.isEmpty else { return }
        if await motor.guardarEnFotos(urls) {
            guardada = true
        } else {
            fallo = L("Trasluz no tiene permiso para guardar en Fotos. Puedes darlo en Ajustes.")
        }
    }

    func cerrar() {
        entrada = nil
        previa = nil
        caras = []
        motor.limpiarTemporales()
    }
}

struct CompartirView: View {
    let modelo: ModeloCompartir
    let alCompartir: ([URL]) -> Void
    let alCerrar: () -> Void

    var body: some View {
        @Bindable var modelo = modelo
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Trasluz").tipo(.titulo).accessibilityAddTraits(.isHeader)
                    Spacer()
                    BotonTexto(L("Cerrar"), accion: alCerrar)
                        .accessibilityIdentifier("compartir.cerrar")
                }
                if modelo.cargando {
                    CargaBarra(texto: L("Abriendo la imagen…"))
                } else if modelo.ilegible {
                    Aviso(clase: .fallo, texto: L("No he podido abrir esa imagen. Prueba con otra o con otro formato."), identificador: "compartir.error")
                } else if let entrada = modelo.entrada {
                    HojaView(relleno: 12) {
                        Image(decorative: modelo.previa ?? entrada.imagen, scale: 1).resizable().scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 200)
                            .accessibilityHidden(true)
                    }
                    HojaView(relleno: 0) {
                        LineaInforme(estado: .bien, rotulo: L("Metadatos"), valor: L("Se quitan al compartir"), identificador: "compartir.metadatos")
                        Filete()
                        FilaCampo(nombre: L("Tapar caras (%lld)", modelo.caras.count), tapado: $modelo.taparCaras, identificador: "compartir.caras")
                            .disabled(modelo.caras.isEmpty)
                        Filete()
                        FilaCampo(nombre: L("Marca de agua"), tapado: $modelo.conMarca, identificador: "compartir.marca")
                    }
                    Aviso(clase: .reserva, texto: L("Aquí solo busco caras, y puede escaparse alguna. Para un documento, una matrícula o un texto, abre la app Trasluz."),
                          identificador: "compartir.limite")
                    if modelo.conMarca {
                        CampoTexto(rotulo: L("Destinatario"), marcador: L("Inmobiliaria, casero, empresa…"),
                                   texto: $modelo.destinatario, maximo: 60, identificador: "marca.destinatario")
                    }
                    if let fallo = modelo.fallo {
                        Aviso(clase: .fallo, texto: fallo, identificador: "compartir.fallo")
                    }
                    if modelo.guardada {
                        Aviso(clase: .informativo, texto: L("Guardada en Fotos."), identificador: "compartir.guardada")
                    }
                    BotonPrincipal(L("Compartir"), icono: "square.and.arrow.up") {
                        Task {
                            let urls = await modelo.preparar()
                            if !urls.isEmpty { alCompartir(urls) }
                        }
                    }
                    .disabled(!modelo.puedeSalir)
                    .accessibilityIdentifier("compartir.compartir")
                    BotonSecundario(L("Guardar en Fotos"), icono: "square.and.arrow.down") {
                        Task { await modelo.guardarEnFotos() }
                    }
                    .disabled(!modelo.puedeSalir)
                    .accessibilityIdentifier("compartir.fotos")
                }
            }
            .padding(Tema.Medida.margen)
        }
        .fondoPantalla()
        .tint(Tema.Color.acento)
    }
}
