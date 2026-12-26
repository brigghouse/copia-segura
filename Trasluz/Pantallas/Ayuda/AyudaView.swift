import SwiftUI

/// Página de texto corrido con ancho de línea limitado.
struct PaginaTexto<Contenido: View>: View {
    let titulo: String
    @ViewBuilder var contenido: () -> Contenido

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) { contenido() }
                .frame(maxWidth: 600, alignment: .leading)
                .padding(Tema.Medida.margen)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fondoPantalla()
        .navigationTitle(titulo)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct BloqueTexto: View {
    let titulo: String
    let puntos: [String]
    var conBarra = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(titulo).tipo(.seccion).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            ForEach(puntos, id: \.self) { punto in
                if conBarra {
                    PuntoBarra(texto: punto)
                } else {
                    Text(punto).tipo(.cuerpo).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// P11 · Ayuda y fuentes.
struct AyudaView: View {
    @Environment(\.openURL) private var abrir

    private struct Fuente: Identifiable {
        let id: String
        let organismo: String
        let detalle: String
        let url: String
    }

    private var fuentes: [Fuente] {
        [
            Fuente(id: "aepd", organismo: L("AEPD, 17 de junio de 2025"),
                   detalle: L("Los hospedajes no pueden pedir copia del DNI o del pasaporte."),
                   url: "https://www.aepd.es/prensa-y-comunicacion/notas-de-prensa/aepd-informa-de-que-no-esta-permitido-solicitar-copia-dni-o-pasaporte-en-hospedajes"),
            Fuente(id: "incibe", organismo: L("INCIBE, 4 de diciembre de 2023"),
                   detalle: L("Precauciones si vas a enviar tu DNI por internet."),
                   url: "https://www.incibe.es/ciudadania/blog/precauciones-tener-en-cuenta-si-vas-enviar-tu-dni-por-internet"),
            Fuente(id: "ocu", organismo: L("OCU, 14 de agosto de 2025"),
                   detalle: L("Qué tapar y cómo marcar la copia del DNI."),
                   url: "https://www.ocu.org/consumo-familia/derechos-consumidor/noticias/compartir-dni-con-seguridad/"),
            Fuente(id: "maldita", organismo: L("Maldita.es, 9 de julio de 2024"),
                   detalle: L("Cómo compartir una foto del DNI y cuándo es mejor no hacerlo."),
                   url: "https://maldita.es/malditatecnologia/20240709/compartir-forma-segura-foto-dni-recop/"),
            Fuente(id: "govuk", organismo: L("GOV.UK, right to rent"),
                   detalle: L("El casero hace y conserva su propia copia del documento."),
                   url: "https://www.gov.uk/check-tenant-right-to-rent-documents")
        ]
    }

    var body: some View {
        PaginaTexto(titulo: L("Ayuda y fuentes")) {
            BloqueTexto(titulo: L("Qué hace"), puntos: [
                L("Tapa de verdad los campos que elijas: en el archivo final esos píxeles ya no existen."),
                L("Escribe por toda la imagen para quién es la copia, para qué y en qué fecha."),
                L("Quita los metadatos (ubicación, fecha, modelo del teléfono) y vuelve a leer el archivo antes de compartirlo."),
                L("Apunta a quién diste cada copia, sin guardar la imagen.")
            ])
            BloqueTexto(titulo: L("Qué no hace"), puntos: [
                L("No impide el fraude. Dificulta el uso indebido y deja constancia de para qué era la copia."),
                L("Las posiciones de los campos son aproximadas y la lectura puede fallar. Revisa siempre la copia antes de enviarla."),
                L("No guarda fotos ni copias, ni se conecta a internet."),
                L("No crea ni imita documentos. Úsala con documentos tuyos o que tengas permiso para compartir."),
                L("No comprueba si un documento es auténtico."),
                L("No es una app oficial ni está avalada por ningún organismo.")
            ], conBarra: true)
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Fuentes")).tipo(.seccion).accessibilityAddTraits(.isHeader)
                Text(L("No hay una guía oficial única. Trasluz aplica recomendaciones habituales y cita de dónde salen."))
                    .tipo(.nota, Tema.Color.tinta2).fixedSize(horizontal: false, vertical: true)
                HojaView(relleno: 0) {
                    ForEach(Array(fuentes.enumerated()), id: \.element.id) { indice, fuente in
                        if indice > 0 { Filete() }
                        Button {
                            if let url = URL(string: fuente.url) { abrir(url) }
                        } label: {
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(fuente.organismo).tipo(.cuerpoFuerte).fixedSize(horizontal: false, vertical: true)
                                    Text(fuente.detalle).tipo(.nota, Tema.Color.tinta2).fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "arrow.up.right").font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(Tema.Color.acento).accessibilityHidden(true)
                            }
                            .padding(.horizontal, Tema.Medida.relleno)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, minHeight: Tema.Medida.altoFila, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(L("Se abre en Safari"))
                        .accessibilityIdentifier("ayuda.fuente.\(fuente.id)")
                    }
                }
            }
            BloqueTexto(titulo: L("Si usan tu identidad"), puntos: [
                L("En España: denuncia ante la Policía Nacional o la Guardia Civil y avisa a tu banco. El 017 de INCIBE es una línea gratuita de ayuda en ciberseguridad."),
                L("En Reino Unido: avisa a Report Fraud, pide tu informe de crédito y valora el registro protector de Cifas.")
            ])
            BotonSecundario(L("Llamar al 017")) {
                if let url = URL(string: "tel:017") { abrir(url) }
            }
            .accessibilityIdentifier("ayuda.017")
        }
    }
}

/// Licencias de terceros.
struct LicenciasView: View {
    private var textoOFL: String {
        guard let url = Bundle.main.url(forResource: "OFL-CourierPrime", withExtension: "txt"),
              let texto = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return texto
    }

    var body: some View {
        PaginaTexto(titulo: L("Licencias")) {
            BloqueTexto(titulo: "Courier Prime", puntos: [
                L("Tipografía de títulos, rótulos y códigos. Copyright 2015 The Courier Prime Project Authors. Se distribuye sin modificar bajo la SIL Open Font License 1.1.")
            ])
            Text(textoOFL).tipo(.pie, Tema.Color.tinta2).textSelection(.enabled)
                .accessibilityIdentifier("licencias.ofl")
            BloqueTexto(titulo: L("Iconos"), puntos: [
                L("Los iconos son SF Symbols, que Apple proporciona con el sistema.")
            ])
            BloqueTexto(titulo: "Trasluz", puntos: [
                L("El código de Trasluz es abierto y se publica bajo la licencia MIT.")
            ])
        }
    }
}

/// Resumen de privacidad dentro de la app.
struct PrivacidadView: View {
    var body: some View {
        PaginaTexto(titulo: L("Privacidad")) {
            BloqueTexto(titulo: L("Lo que Trasluz hace con tus datos"), puntos: [
                L("No recoge ningún dato. No hay cuentas, anuncios, analítica ni servidores."),
                L("Las imágenes solo viven en memoria y en un archivo temporal que se borra al cerrar el flujo y al arrancar la app."),
                L("El texto que se lee de la imagen sirve para situar las zonas y para la comprobación, y se descarta al terminar."),
                L("El registro se guarda solo en este iPhone, protegido y fuera de la copia de seguridad. No contiene imágenes, y tampoco números de documento salvo que los escribas tú en las notas."),
                L("Tus ajustes y los últimos 10 destinatarios sí pueden ir en la copia de seguridad del iPhone, si la tienes activada."),
                L("Los permisos de cámara, de añadir a Fotos, de Face ID y de avisos se piden solo cuando usas esa función.")
            ], conBarra: true)
        }
    }
}
