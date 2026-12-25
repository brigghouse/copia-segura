import Foundation

/// Decide qué metadatos de un archivo de imagen son sensibles. Trabaja sobre el diccionario
/// de propiedades tal como lo da ImageIO, con las claves como texto, así que no depende de
/// ninguna API de Apple y se puede probar en cualquier sitio.
public enum Metadatos {
    /// Claves técnicas que cualquier JPEG o PNG lleva y que no dicen nada de la persona.
    static let permitidas: [String: Set<String>] = [
        "{Exif}": ["ColorSpace", "PixelXDimension", "PixelYDimension", "ComponentsConfiguration",
                   "ExifVersion", "FlashPixVersion", "SceneCaptureType"],
        "{TIFF}": ["Orientation", "XResolution", "YResolution", "ResolutionUnit", "PhotometricInterpretation"],
        "{PNG}": ["InterlaceType", "XPixelsPerMeter", "YPixelsPerMeter", "Gamma", "Chromaticities", "sRGBIntent"]
    ]

    /// Grupos enteros sin interés.
    static let gruposPermitidos: Set<String> = ["{JFIF}", "{GIF}", "{HEICS}", "{HEIF}", "{WebP}"]

    static let clavesDeFecha: Set<String> = [
        "DateTime", "DateTimeOriginal", "DateTimeDigitized", "SubsecTime", "SubsecTimeOriginal",
        "SubsecTimeDigitized", "OffsetTime", "OffsetTimeOriginal", "OffsetTimeDigitized", "DateStamp",
        "TimeStamp", "DateCreated", "TimeCreated", "DigitalCreationDate", "DigitalCreationTime", "CreationTime"
    ]

    static let clavesDeDispositivo: Set<String> = [
        "Make", "Model", "Software", "HostComputer", "LensMake", "LensModel", "LensSpecification",
        "BodySerialNumber", "LensSerialNumber", "CameraOwnerName", "Artist", "Copyright", "ImageUniqueID"
    ]

    public static func analizar(_ propiedades: [String: Any]) -> InformeMetadatos {
        var informe = InformeMetadatos()
        var claves: [String] = []
        for (grupo, valor) in propiedades {
            guard let diccionario = valor as? [String: Any], !diccionario.isEmpty else { continue }
            if gruposPermitidos.contains(grupo) { continue }
            let permitidasDelGrupo = permitidas[grupo] ?? []
            for clave in diccionario.keys where !permitidasDelGrupo.contains(clave) {
                claves.append("\(grupo).\(clave)")
                if clavesDeFecha.contains(clave) { informe.teniaFecha = true }
                if clavesDeDispositivo.contains(clave) { informe.teniaDispositivo = true }
            }
            let hayAlgo = diccionario.keys.contains { !permitidasDelGrupo.contains($0) }
            if grupo == "{GPS}" && hayAlgo { informe.teniaUbicacion = true }
            if (grupo.hasPrefix("{Maker") || grupo == "{ExifAux}") && hayAlgo { informe.teniaDispositivo = true }
        }
        informe.claves = claves.sorted()
        return informe
    }
}

/// Avisos locales para pedir el borrado de una copia (PLAN, registro).
public enum Avisos {
    static let prefijo = "trasluz.borrado."

    public static func identificador(_ id: UUID) -> String { prefijo + id.uuidString }

    /// Fecha del aviso: `meses` después de `desde`, a las 10:00 de ese día.
    public static func fecha(desde: Date, meses: Int, calendario: Calendar = .current) -> Date {
        let sumada = calendario.date(byAdding: .month, value: meses, to: desde) ?? desde
        var c = calendario.dateComponents([.year, .month, .day], from: sumada)
        c.hour = 10
        c.minute = 0
        return calendario.date(from: c) ?? sumada
    }
}
