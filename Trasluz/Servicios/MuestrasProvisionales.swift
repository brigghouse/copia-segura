import UIKit

/// Documentos y fotos de muestra dibujados en la app: inventados, esquemáticos y con la palabra
/// MUESTRA. No imitan ningún documento real. Devuelven también dónde está cada campo.
enum MuestrasProvisionales {
    struct Dato { let campo: ClaseCampo; let rect: Rect01; let texto: String }
    struct Dibujo { let imagen: CGImage?; let verdad: [Dato] }

    static func dibujar(_ id: String) -> Dibujo {
        switch id {
        case "dni-reverso": return tarjeta(reverso: true)
        case "foto-calle": return foto()
        default: return tarjeta(reverso: false)
        }
    }

    private static let papel = UIColor(red: 0.93, green: 0.94, blue: 0.90, alpha: 1)
    private static let tinta = UIColor(red: 0.08, green: 0.09, blue: 0.10, alpha: 1)
    private static let gris = UIColor(red: 0.37, green: 0.40, blue: 0.42, alpha: 1)

    private static func fuente(_ cuerpo: CGFloat, negrita: Bool = false) -> UIFont {
        UIFont(name: negrita ? Tipografia.negrita : Tipografia.regular, size: cuerpo)
            ?? .monospacedSystemFont(ofSize: cuerpo, weight: negrita ? .bold : .regular)
    }

    private static func renderizador(_ tamano: CGSize) -> UIGraphicsImageRenderer {
        let formato = UIGraphicsImageRendererFormat()
        formato.scale = 1
        formato.opaque = true
        formato.preferredRange = .standard
        return UIGraphicsImageRenderer(size: tamano, format: formato)
    }

    /// Escribe un texto y devuelve su caja normalizada, con un pequeño margen.
    private static func escribir(_ texto: String, en punto: CGPoint, cuerpo: CGFloat, negrita: Bool = false,
                                 color: UIColor, lienzo: CGSize) -> Rect01 {
        let cadena = NSAttributedString(string: texto, attributes: [.font: fuente(cuerpo, negrita: negrita), .foregroundColor: color])
        cadena.draw(at: punto)
        let caja = CGRect(origin: punto, size: cadena.size()).insetBy(dx: -8, dy: -6)
        return Rect01(x: caja.minX / lienzo.width, y: caja.minY / lienzo.height,
                      ancho: caja.width / lienzo.width, alto: caja.height / lienzo.height).acotado(minimo: 0.01)
    }

    private static func tarjeta(reverso: Bool) -> Dibujo {
        let tamano = CGSize(width: 1586, height: 1000)
        var verdad: [Dato] = []
        let imagen = renderizador(tamano).image { lienzo in
            let contexto = lienzo.cgContext
            papel.setFill()
            contexto.fill(CGRect(origin: .zero, size: tamano))
            // Trama geométrica propia: no reproduce ningún fondo de seguridad.
            contexto.setStrokeColor(UIColor(white: 0.80, alpha: 1).cgColor)
            contexto.setLineWidth(2)
            var x: CGFloat = -tamano.height
            while x < tamano.width {
                contexto.move(to: CGPoint(x: x, y: tamano.height))
                contexto.addLine(to: CGPoint(x: x + tamano.height * 0.6, y: 0))
                x += 46
            }
            contexto.strokePath()
            _ = escribir("DOCUMENTO DE MUESTRA · SAMPLE DOCUMENT", en: CGPoint(x: 70, y: 48), cuerpo: 38, negrita: true, color: tinta, lienzo: tamano)
            _ = escribir("MUESTRA · SPECIMEN · DATOS INVENTADOS", en: CGPoint(x: 70, y: 100), cuerpo: 30, color: gris, lienzo: tamano)

            func campo(_ clase: ClaseCampo, rotulo: String, valor: String, x: CGFloat, y: CGFloat, cuerpo: CGFloat = 44) {
                _ = escribir(rotulo, en: CGPoint(x: x, y: y), cuerpo: 22, color: gris, lienzo: tamano)
                let caja = escribir(valor, en: CGPoint(x: x, y: y + 28), cuerpo: cuerpo, negrita: true, color: tinta, lienzo: tamano)
                verdad.append(Dato(campo: clase, rect: caja, texto: valor))
            }

            if reverso {
                campo(.domicilio, rotulo: "DOMICILIO / ADDRESS", valor: "CALLE INVENTADA 1, 00000 NINGUNA", x: 70, y: 190)
                campo(.lugarNacimiento, rotulo: "LUGAR DE NACIMIENTO / PLACE OF BIRTH", valor: "NINGUNA PARTE", x: 70, y: 310)
                campo(.padres, rotulo: "HIJA DE / PARENTS", valor: "ANA / LUIS", x: 70, y: 430)
                let lineas = mrz()
                var union = CGRect.null
                for (indice, linea) in lineas.enumerated() {
                    let caja = escribir(linea, en: CGPoint(x: 70, y: 640 + CGFloat(indice) * 96), cuerpo: 66, color: tinta, lienzo: tamano)
                    union = union.union(caja.cg)
                }
                verdad.append(Dato(campo: .mrz, rect: Rect01(x: 0, y: union.minY, ancho: 1, alto: union.height), texto: lineas.joined(separator: "\n")))
            } else {
                // Silueta en lugar de foto.
                let marcoFoto = CGRect(x: 70, y: 190, width: 400, height: 520)
                UIColor(white: 0.78, alpha: 1).setFill()
                contexto.fill(marcoFoto)
                UIColor(white: 0.52, alpha: 1).setFill()
                contexto.fillEllipse(in: CGRect(x: 190, y: 270, width: 160, height: 180))
                contexto.fillEllipse(in: CGRect(x: 120, y: 480, width: 300, height: 360))
                papel.setFill()
                contexto.fill(CGRect(x: 60, y: 710, width: 420, height: 140))
                verdad.append(Dato(campo: .foto, rect: Rect01(x: marcoFoto.minX / tamano.width, y: marcoFoto.minY / tamano.height,
                                                               ancho: marcoFoto.width / tamano.width, alto: marcoFoto.height / tamano.height), texto: ""))
                campo(.nombre, rotulo: "APELLIDOS Y NOMBRE / NAME", valor: "EJEMPLO PRUEBA, MARTA", x: 520, y: 190)
                campo(.sexo, rotulo: "SEXO", valor: "F", x: 520, y: 310)
                campo(.nacionalidad, rotulo: "NACIONALIDAD", valor: "ESP", x: 700, y: 310)
                campo(.fechaNacimiento, rotulo: "NACIMIENTO", valor: "01 01 1990", x: 1000, y: 310)
                campo(.numeroSoporte, rotulo: "NÚM. SOPORTE", valor: "AAA000000", x: 520, y: 430)
                campo(.fechaValidez, rotulo: "VALIDEZ", valor: "01 01 2031", x: 1000, y: 430)
                // Firma: trazo fijo.
                let firma = CGRect(x: 520, y: 570, width: 460, height: 150)
                _ = escribir("FIRMA", en: CGPoint(x: 520, y: 548), cuerpo: 22, color: gris, lienzo: tamano)
                contexto.setStrokeColor(tinta.cgColor)
                contexto.setLineWidth(5)
                contexto.move(to: CGPoint(x: 540, y: 680))
                contexto.addCurve(to: CGPoint(x: 720, y: 620), control1: CGPoint(x: 580, y: 560), control2: CGPoint(x: 640, y: 760))
                contexto.addCurve(to: CGPoint(x: 950, y: 650), control1: CGPoint(x: 790, y: 520), control2: CGPoint(x: 860, y: 760))
                contexto.strokePath()
                verdad.append(Dato(campo: .firma, rect: Rect01(x: firma.minX / tamano.width, y: firma.minY / tamano.height,
                                                                ancho: firma.width / tamano.width, alto: firma.height / tamano.height), texto: ""))
                campo(.numeroDocumento, rotulo: "DNI", valor: "12345678Z", x: 70, y: 790, cuerpo: 64)
                campo(.can, rotulo: "CAN", valor: "123456", x: 1240, y: 800, cuerpo: 52)
            }
        }
        return Dibujo(imagen: imagen.cgImage, verdad: verdad)
    }

    /// MRZ de tres líneas de 30 con dígitos de control ICAO 9303 válidos.
    private static func mrz() -> [String] {
        func control(_ texto: String) -> String {
            let pesos = [7, 3, 1]
            var suma = 0
            for (indice, caracter) in texto.enumerated() {
                let valor: Int
                if let cifra = caracter.wholeNumberValue {
                    valor = cifra
                } else if caracter == "<" {
                    valor = 0
                } else {
                    valor = Int(caracter.asciiValue ?? 65) - 55
                }
                suma += valor * pesos[indice % 3]
            }
            return String(suma % 10)
        }
        func rellenar(_ texto: String) -> String { String((texto + String(repeating: "<", count: 30)).prefix(30)) }
        let soporte = "AAA000000"
        let nacimiento = "900101"
        let validez = "310101"
        let uno = rellenar("IDESP" + soporte + control(soporte) + "12345678Z")
        let dosBase = nacimiento + control(nacimiento) + "F" + validez + control(validez) + "ESP"
        let dos = rellenar(dosBase)
        let tres = rellenar("EJEMPLO<PRUEBA<<MARTA")
        return [uno, dos, tres]
    }

    private static func foto() -> Dibujo {
        let tamano = CGSize(width: 1600, height: 1200)
        var verdad: [Dato] = []
        let imagen = renderizador(tamano).image { lienzo in
            let contexto = lienzo.cgContext
            UIColor(red: 0.72, green: 0.80, blue: 0.86, alpha: 1).setFill()
            contexto.fill(CGRect(x: 0, y: 0, width: tamano.width, height: 520))
            UIColor(red: 0.45, green: 0.46, blue: 0.47, alpha: 1).setFill()
            contexto.fill(CGRect(x: 0, y: 520, width: tamano.width, height: 680))
            // Fachada con cartel.
            UIColor(red: 0.80, green: 0.74, blue: 0.64, alpha: 1).setFill()
            contexto.fill(CGRect(x: 100, y: 120, width: 760, height: 480))
            UIColor.white.setFill()
            contexto.fill(CGRect(x: 180, y: 200, width: 600, height: 150))
            let cartel = escribir("SE ALQUILA · MUESTRA", en: CGPoint(x: 210, y: 245), cuerpo: 46, negrita: true, color: tinta, lienzo: tamano)
            verdad.append(Dato(campo: .texto, rect: cartel, texto: "SE ALQUILA · MUESTRA"))

            func coche(x: CGFloat, y: CGFloat, color: UIColor, matricula: String) {
                color.setFill()
                contexto.fill(CGRect(x: x, y: y, width: 520, height: 230))
                contexto.fill(CGRect(x: x + 70, y: y - 120, width: 380, height: 130))
                UIColor(white: 0.12, alpha: 1).setFill()
                contexto.fillEllipse(in: CGRect(x: x + 40, y: y + 170, width: 120, height: 120))
                contexto.fillEllipse(in: CGRect(x: x + 360, y: y + 170, width: 120, height: 120))
                let placa = CGRect(x: x + 130, y: y + 90, width: 260, height: 76)
                UIColor.white.setFill()
                contexto.fill(placa)
                _ = escribir(matricula, en: CGPoint(x: placa.minX + 22, y: placa.minY + 12), cuerpo: 46, negrita: true, color: tinta, lienzo: tamano)
                verdad.append(Dato(campo: .matricula, rect: Rect01(x: placa.minX / tamano.width, y: placa.minY / tamano.height,
                                                                    ancho: placa.width / tamano.width, alto: placa.height / tamano.height), texto: matricula))
            }
            coche(x: 140, y: 760, color: UIColor(red: 0.20, green: 0.30, blue: 0.45, alpha: 1), matricula: "1234 BCD")
            coche(x: 920, y: 700, color: UIColor(red: 0.55, green: 0.22, blue: 0.20, alpha: 1), matricula: "AB12 CDE")
            _ = escribir("MUESTRA · SPECIMEN", en: CGPoint(x: 980, y: 60), cuerpo: 40, negrita: true, color: tinta, lienzo: tamano)
        }
        return Dibujo(imagen: imagen.cgImage, verdad: verdad)
    }
}

/// Finalidades del plan (7.3). Los avisos citan su fuente y no dan órdenes.
enum TablaPropositos {
    static var todos: [Proposito] {
        [
            Proposito(id: "alquiler", nombre: L("Alquiler de vivienda"),
                      tapa: [.firma, .can, .numeroSoporte, .mrz, .padres, .lugarNacimiento, .codigoBarras],
                      copiaCompleta: false, aviso: nil, fuente: nil, regiones: ["ES", "GB"]),
            Proposito(id: "hospedaje", nombre: L("Hotel u hospedaje"),
                      tapa: [.foto, .firma, .can, .numeroSoporte, .mrz, .padres, .domicilio, .lugarNacimiento],
                      copiaCompleta: false,
                      aviso: L("Los hospedajes no están autorizados a pedirte una copia del documento (AEPD, junio de 2025). Puedes dar los datos sin enviar la imagen."),
                      fuente: URL(string: "https://www.aepd.es/prensa-y-comunicacion/notas-de-prensa/aepd-informa-de-que-no-esta-permitido-solicitar-copia-dni-o-pasaporte-en-hospedajes"), regiones: ["ES"]),
            Proposito(id: "suministros", nombre: L("Luz, agua o telefonía"),
                      tapa: [.firma, .can, .numeroSoporte, .mrz, .padres, .lugarNacimiento],
                      copiaCompleta: false, aviso: nil, fuente: nil, regiones: ["ES", "GB"]),
            Proposito(id: "trabajo", nombre: L("Trabajo"),
                      tapa: [.firma, .can, .numeroSoporte, .mrz, .padres],
                      copiaCompleta: false, aviso: L("Antes de firmar el contrato no suelen necesitar una copia."),
                      fuente: nil, regiones: ["ES"]),
            Proposito(id: "banco", nombre: L("Banco o entidad financiera"), tapa: [], copiaCompleta: true,
                      aviso: L("Los bancos y otras entidades obligadas por la normativa de blanqueo pueden exigir la copia completa. Se añade solo la marca."),
                      fuente: nil, regiones: ["ES", "GB"]),
            Proposito(id: "rightToRent", nombre: L("Right to rent (alquiler en Reino Unido)"), tapa: [], copiaCompleta: true,
                      aviso: L("El casero debe hacer y conservar una copia clara. Una copia tapada puede no valerle."),
                      fuente: URL(string: "https://www.gov.uk/check-tenant-right-to-rent-documents"), regiones: ["GB"]),
            Proposito(id: "particulares", nombre: L("Compraventa entre particulares"),
                      tapa: Set(ClaseCampo.allCases).subtracting([.nombre, .cara, .matricula, .texto]),
                      copiaCompleta: false,
                      aviso: L("No es obligatorio enviar tu documento a otro particular. Desconfía si insiste."),
                      fuente: nil, regiones: ["ES", "GB"]),
            Proposito(id: "otro", nombre: L("Otra finalidad"),
                      tapa: [.firma, .can, .numeroSoporte, .mrz],
                      copiaCompleta: false, aviso: nil, fuente: nil, regiones: ["ES", "GB"])
        ]
    }
}
