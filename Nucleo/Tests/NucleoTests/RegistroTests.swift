import Foundation
import XCTest
@testable import Nucleo

final class RegistroTests: XCTestCase {
    func entrada(_ destinatario: String, dias: Double = 0, notas: String = "") -> EntradaRegistro {
        EntradaRegistro(
            fecha: Date(timeIntervalSince1970: 1_800_000_000 + dias * 86_400), modo: EntradaRegistro.modoDocumento,
            tipoDocumento: .dniAnverso, destinatario: destinatario, finalidad: "Alquiler", codigoCopia: "TL-7K4Q-2M9X",
            categoriasTapadas: [.firma, .can], grises: true, formato: "jpeg", notas: notas)
    }

    func testGuardarRecargarYOrden() async throws {
        let carpeta = carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let almacen = AlmacenRegistro(carpeta: carpeta)
        let vacio = await almacen.cargar()
        XCTAssertEqual(vacio, CargaRegistro(entradas: [], aviso: nil))
        let antigua = entrada("Inmobiliaria Prueba", dias: 0)
        var nueva = entrada("Compañía de la Luz", dias: 2, notas: String(repeating: "n", count: 400))
        try await almacen.guardar(antigua)
        try await almacen.guardar(nueva)
        let otro = AlmacenRegistro(carpeta: carpeta)
        let leidas = await otro.entradas()
        XCTAssertEqual(leidas.map { $0.destinatario }, ["Compañía de la Luz", "Inmobiliaria Prueba"], "más recientes primero")
        XCTAssertEqual(leidas[0].notas.count, 280)
        XCTAssertEqual(leidas[1], antigua)
        // Sustituir por id.
        nueva.borradoPedido = Date(timeIntervalSince1970: 1_800_500_000)
        nueva.notas = "ok"
        try await otro.guardar(nueva)
        let cuenta = await otro.entradas().count
        XCTAssertEqual(cuenta, 2)
        let releida = await otro.entrada(id: nueva.id)
        XCTAssertEqual(releida?.borradoPedido, nueva.borradoPedido)
        try await otro.eliminar(id: antigua.id)
        let tercero = AlmacenRegistro(carpeta: carpeta)
        let finales = await tercero.entradas()
        XCTAssertEqual(finales.map { $0.id }, [nueva.id])
        // El archivo lleva la versión de esquema y nada que parezca una imagen.
        let crudo = try String(contentsOf: carpeta.appendingPathComponent("registro.json"), encoding: .utf8)
        XCTAssertTrue(crudo.hasPrefix(#"{"entradas":["#))
        XCTAssertTrue(crudo.contains(#""v":1"#))
        try await tercero.borrarTodo()
        XCTAssertFalse(FileManager.default.fileExists(atPath: carpeta.appendingPathComponent("registro.json").path))
        let trasBorrar = await tercero.entradas()
        XCTAssertTrue(trasBorrar.isEmpty)
    }

    func testArchivoCorruptoSeAparta() async throws {
        let carpeta = carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let url = carpeta.appendingPathComponent("registro.json")
        try Data("esto no es json {".utf8).write(to: url)
        let almacen = AlmacenRegistro(carpeta: carpeta)
        let carga = await almacen.cargar()
        let apartado = url.appendingPathExtension("roto")
        XCTAssertEqual(carga, CargaRegistro(entradas: [], aviso: .archivoCorrupto(apartadoEn: apartado)))
        XCTAssertTrue(FileManager.default.fileExists(atPath: apartado.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        // Se puede seguir trabajando.
        try await almacen.guardar(entrada("Nueva"))
        let cuenta = await AlmacenRegistro(carpeta: carpeta).entradas().count
        XCTAssertEqual(cuenta, 1)
        try await almacen.borrarTodo()
        XCTAssertFalse(FileManager.default.fileExists(atPath: apartado.path), "borrar todo se lleva también lo apartado")
    }

    func testMigracionYVersionFutura() async throws {
        let carpeta = carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let url = carpeta.appendingPathComponent("registro.json")
        // Esquema 0: lista sin envoltorio.
        let antiguas = [entrada("Antigua")]
        try AlmacenRegistro.codificador.encode(antiguas).write(to: url)
        let almacen = AlmacenRegistro(carpeta: carpeta)
        let carga = await almacen.cargar()
        XCTAssertEqual(carga.entradas, antiguas)
        XCTAssertNil(carga.aviso)
        let migrado = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(migrado.contains(#""v":1"#), "al cargar se reescribe con el esquema actual")
        // Versión más nueva: no se pisa, se aparta.
        try Data(#"{"v":7,"entradas":[],"algoNuevo":true}"#.utf8).write(to: url)
        let futuro = await AlmacenRegistro(carpeta: carpeta).cargar()
        XCTAssertEqual(futuro.aviso, .versionDesconocida(7, apartadoEn: url.appendingPathExtension("v7")))
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.appendingPathExtension("v7").path))
    }

    func testBusquedaSinAcentosNiMayusculas() async throws {
        let carpeta = carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let almacen = AlmacenRegistro(carpeta: carpeta)
        try await almacen.guardar(entrada("Compañía Eléctrica Ñandú", dias: 1))
        try await almacen.guardar(entrada("Inmobiliaria Prueba", dias: 2, notas: "piso de la calle Mayor"))
        for (texto, esperado) in [("compania", 1), ("ELECTRICA", 1), ("nandu", 1), ("mayor", 1), ("tl-7k4q", 2), ("alquiler", 2), ("  ", 2), ("zzz", 0)] {
            let n = await almacen.buscar(texto).count
            XCTAssertEqual(n, esperado, texto)
        }
    }

    func testCSV() {
        let zona = TimeZone(identifier: "UTC")!
        var e = entrada("Pérez; Hijos, \"S.L.\"", notas: "línea 1\nlínea 2")
        e.borradoPedido = Date(timeIntervalSince1970: 1_800_086_400)
        let formula = entrada("=HYPERLINK(\"http://x\")", dias: 1)
        let csv = ExportadorCSV.csv([e, formula], zona: zona)
        XCTAssertTrue(csv.hasPrefix("\u{FEFF}fecha;modo;documento;destinatario;finalidad;codigo;tapado;grises;formato;borrado_pedido;aviso_borrado;notas\r\n"))
        XCTAssertTrue(csv.contains(#"2027-01-15 08:00;documento;dniAnverso;"Pérez; Hijos, ""S.L.""";Alquiler;TL-7K4Q-2M9X;"firma,can";si;jpeg;2027-01-16 08:00;;"línea 1"#))
        XCTAssertTrue(csv.contains(#";"'=HYPERLINK(""http://x"")";"#), "las fórmulas se desactivan")
        // Una fila por entrada: quitando los saltos entre comillas quedan cabecera + 2.
        let filas = csv.replacingOccurrences(of: "línea 1\nlínea 2", with: "x").components(separatedBy: "\r\n").filter { !$0.isEmpty }
        XCTAssertEqual(filas.count, 3)
        XCTAssertEqual(filas[1].filter { $0 == ";" }.count - 1, 11, "12 columnas (un ; va dentro de comillas)")
        XCTAssertEqual(ExportadorCSV.campo("normal"), "normal")
        XCTAssertEqual(ExportadorCSV.campo("-1"), "'-1")
    }

    func testPreferencias() throws {
        let nombre = "nucleo.pruebas.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: nombre))
        defer { defaults.removePersistentDomain(forName: nombre) }
        let p = Preferencias(defaults: defaults)
        XCTAssertEqual(p.intensidad, .normal)
        XCTAssertEqual(p.tamano, .normal)
        XCTAssertNil(p.regionElegida)
        XCTAssertFalse(p.bloqueoRegistro)
        XCTAssertFalse(p.bienvenidaVista)
        p.intensidad = .fuerte
        p.tamano = .grande
        p.regionElegida = .gb
        p.idiomaMarca = .en
        p.bloqueoRegistro = true
        p.bienvenidaVista = true
        let q = Preferencias(defaults: defaults)
        XCTAssertEqual(q.intensidad, .fuerte)
        XCTAssertEqual(q.tamano, .grande)
        XCTAssertEqual(q.region, .gb)
        XCTAssertEqual(q.idiomaMarca, .en)
        for i in 0..<12 { p.anotarDestinatario("Destinatario \(i)") }
        p.anotarDestinatario("  destinatario 5 ")
        XCTAssertEqual(p.destinatariosRecientes.count, 10)
        XCTAssertEqual(p.destinatariosRecientes.first, "destinatario 5")
        XCTAssertEqual(p.destinatariosRecientes.filter { $0.lowercased() == "destinatario 5" }.count, 1)
        p.anotarDestinatario("   ")
        XCTAssertEqual(p.destinatariosRecientes.count, 10)
        p.borrarTodo()
        XCTAssertEqual(q.intensidad, .normal)
        XCTAssertNil(q.regionElegida)
        XCTAssertTrue(q.destinatariosRecientes.isEmpty)
        XCTAssertFalse(q.bienvenidaVista)
    }

    func testTemporales() throws {
        let raiz = carpetaTemporal().appendingPathComponent("trasluz")
        XCTAssertTrue(Temporales.vacio(en: raiz))
        let a = try Temporales.nuevaCarpeta(en: raiz)
        let b = try Temporales.nuevaCarpeta(en: raiz)
        try Data([1, 2, 3]).write(to: a.appendingPathComponent("x.jpg"))
        XCTAssertFalse(Temporales.vacio(en: raiz))
        Temporales.borrar(a)
        XCTAssertFalse(Temporales.vacio(en: raiz))
        Temporales.borrar(b)
        XCTAssertTrue(Temporales.vacio(en: raiz))
        _ = try Temporales.nuevaCarpeta(en: raiz)
        Temporales.borrarTodo(en: raiz)
        XCTAssertTrue(Temporales.vacio(en: raiz))
        XCTAssertEqual(Temporales.raiz.lastPathComponent, "trasluz")
        XCTAssertEqual(Temporales.nombreArchivo(codigo: "TL-7K4Q-2M9X", indice: 0, total: 1, formato: .jpeg), "Trasluz-TL-7K4Q-2M9X.jpg")
        XCTAssertEqual(Temporales.nombreArchivo(codigo: "../../x", indice: 1, total: 2, formato: .pdf), "Trasluz-X-2.pdf")
        XCTAssertEqual(Temporales.nombreArchivo(codigo: nil, indice: 0, total: 1, formato: .pdf), "Trasluz.pdf")
    }
}
