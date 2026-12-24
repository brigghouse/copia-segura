import XCTest
import Nucleo
@testable import Trasluz

final class TrasluzTests: XCTestCase {
    /// La app anfitriona arranca con su identificador, sus idiomas y el paquete Nucleo enlazado.
    func testArranca() {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.brighouse.trasluz")
        XCTAssertEqual(Nucleo.versionEsquema, 1)

        let idiomas = Set(Bundle.main.localizations)
        XCTAssertTrue(idiomas.contains("es"), "falta el español: \(idiomas)")
        XCTAssertTrue(idiomas.contains("en-GB"), "falta el inglés británico: \(idiomas)")
        XCTAssertTrue(idiomas.contains("en"), "falta el inglés de respaldo: \(idiomas)")
    }

    /// Los tres textos de permiso del plan están en el Info.plist y no hay ninguno de más.
    func testPermisosDeclarados() {
        let info = Bundle.main.infoDictionary ?? [:]
        for clave in ["NSCameraUsageDescription", "NSPhotoLibraryAddUsageDescription", "NSFaceIDUsageDescription"] {
            let texto = info[clave] as? String ?? ""
            XCTAssertFalse(texto.isEmpty, "falta \(clave)")
        }
        let permisos = info.keys.filter { $0.hasSuffix("UsageDescription") }
        XCTAssertEqual(permisos.count, 3, "permisos declarados: \(permisos.sorted())")
    }

    /// El manifiesto de privacidad viaja en la app y declara que no hay seguimiento.
    func testManifiestoDePrivacidad() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let datos = try Data(contentsOf: url)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: datos, format: nil) as? [String: Any])
        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual((plist["NSPrivacyCollectedDataTypes"] as? [Any])?.count, 0)
        XCTAssertEqual((plist["NSPrivacyTrackingDomains"] as? [Any])?.count, 0)
    }
}
