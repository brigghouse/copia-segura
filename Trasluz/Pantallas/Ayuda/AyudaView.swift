import SwiftUI

/// Sección de frases sueltas, una por fila.
private struct Puntos: View {
    let titulo: String
    let puntos: [String]

    var body: some View {
        Section {
            ForEach(puntos, id: \.self) { Text($0).font(.subheadline) }
        } header: {
            Text(titulo).textCase(nil)
        }
    }
}

/// Qué hace, qué no hace y de dónde salen las recomendaciones.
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
        List {
            Puntos(titulo: L("Qué hace"), puntos: [
                L("Tapa de verdad los campos que elijas: en el archivo final esos píxeles ya no existen."),
                L("Escribe por toda la imagen para quién es la copia, para qué y en qué fecha."),
                L("Quita los metadatos (ubicación, fecha, modelo del teléfono) y vuelve a leer el archivo antes de compartirlo."),
                L("Apunta a quién diste cada copia, sin guardar la imagen.")
            ])
            Puntos(titulo: L("Qué no hace"), puntos: [
                L("No impide el fraude. Dificulta el uso indebido y deja constancia de para qué era la copia."),
                L("Las posiciones de los campos son aproximadas y la lectura puede fallar. Revisa siempre la copia antes de enviarla."),
                L("No guarda fotos ni copias, ni se conecta a internet."),
                L("No crea ni imita documentos. Úsala con documentos tuyos o que tengas permiso para compartir."),
                L("No comprueba si un documento es auténtico."),
                L("No es una app oficial ni está avalada por ningún organismo.")
            ])
            Section {
                ForEach(fuentes) { fuente in
                    if let url = URL(string: fuente.url) {
                        EnlaceSafari(titulo: fuente.organismo, detalle: fuente.detalle, url: url)
                            .accessibilityIdentifier("ayuda.fuente.\(fuente.id)")
                    }
                }
            } header: {
                Text(L("Fuentes")).textCase(nil)
            } footer: {
                Text(L("No hay una guía oficial única. Trasluz aplica recomendaciones habituales y cita de dónde salen."))
            }
            Section {
                Text(L("En España: denuncia ante la Policía Nacional o la Guardia Civil y avisa a tu banco. El 017 de INCIBE es una línea gratuita de ayuda en ciberseguridad."))
                    .font(.subheadline)
                Text(L("En Reino Unido: avisa a Report Fraud, pide tu informe de crédito y valora el registro protector de Cifas."))
                    .font(.subheadline)
                Button {
                    if let url = URL(string: "tel:017") { abrir(url) }
                } label: {
                    Label(L("Llamar al 017"), systemImage: "phone")
                }
                .accessibilityIdentifier("ayuda.017")
            } header: {
                Text(L("Si usan tu identidad")).textCase(nil)
            }
        }
        .navigationTitle(L("Ayuda y fuentes"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Licencias y créditos.
struct LicenciasView: View {
    var body: some View {
        List {
            Section {
                Text(L("El código de Trasluz es abierto y se publica bajo la licencia MIT.")).font(.subheadline)
            }
            Section {
                credito("Calle", L("Foto de Nilo Velez en WordPress Photos, CC0. Recortada y retocada, con una matrícula inventada."))
                credito("Retrato", L("Retrato romano de mármol, siglo II. The Metropolitan Museum of Art, dominio público."))
            } header: {
                Text(L("Imágenes de las muestras")).textCase(nil)
            }
            Section {
                credito("Phosphor", L("La persona del icono de la app es de Phosphor Icons. Copyright 2023 Phosphor Icons, licencia MIT."))
                credito("SF Symbols", L("Los iconos de la interfaz son SF Symbols, que Apple proporciona con el sistema."))
            } header: {
                Text(L("Iconos")).textCase(nil)
            }
            Section {
                Text(verbatim: Self.mit).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
            } header: {
                Text(verbatim: "MIT License (Phosphor Icons)").textCase(nil)
            }
        }
        .navigationTitle(L("Licencias"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func credito(_ id: String, _ texto: String) -> some View {
        Text(texto).font(.subheadline).accessibilityIdentifier("licencias.\(id.lowercased())")
    }

    /// La licencia MIT pide que su texto acompañe a la obra.
    private static let mit = """
    Copyright (c) 2023 Phosphor Icons

    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """
}

/// Resumen de privacidad dentro de la app.
struct PrivacidadView: View {
    var body: some View {
        List {
            Puntos(titulo: L("Lo que Trasluz hace con tus datos"), puntos: [
                L("No recoge ningún dato. No hay cuentas, anuncios, analítica ni servidores."),
                L("Las imágenes solo viven en memoria y en un archivo temporal que se borra al cerrar el flujo y al arrancar la app."),
                L("El texto que se lee de la imagen sirve para situar las zonas y para la comprobación, y se descarta al terminar."),
                L("El registro se guarda solo en este iPhone, protegido y fuera de la copia de seguridad. No contiene imágenes, y tampoco números de documento salvo que los escribas tú en las notas."),
                L("Tus ajustes y los últimos 10 destinatarios sí pueden ir en la copia de seguridad del iPhone, si la tienes activada."),
                L("Los permisos de cámara, de añadir a Fotos, de Face ID y de avisos se piden solo cuando usas esa función.")
            ])
        }
        .navigationTitle(L("Privacidad"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
