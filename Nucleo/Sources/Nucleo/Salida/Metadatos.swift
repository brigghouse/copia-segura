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

    /// Core Graphics escribe en todo PDF la versión de iOS (`/Producer`) y la fecha y hora
    /// (`/CreationDate`, `/ModDate`). Se borran poniendo espacios: el archivo mide lo mismo y
    /// su tabla de posiciones sigue siendo válida.
    static func sinFirmaDelPDF(_ pdf: Data) -> Data {
        var bytes = [UInt8](pdf)
        for clave in ["/Producer", "/Creator", "/CreationDate", "/ModDate"] {
            let aguja = Array(clave.utf8)
            var i = 0
            while i + aguja.count < bytes.count {
                guard bytes[i] == aguja[0], Array(bytes[i..<(i + aguja.count)]) == aguja else { i += 1; continue }
                var j = i + aguja.count
                while j < bytes.count, bytes[j] == 0x20 || bytes[j] == 0x0A || bytes[j] == 0x0D { j += 1 }
                i = j
                guard j < bytes.count, bytes[j] == 0x28 else { continue } // «(»
                j += 1
                var nivel = 1
                let inicio = j
                while j < bytes.count, j - inicio < 512 {
                    if bytes[j] == 0x5C { j += 2; continue } // barra de escape
                    if bytes[j] == 0x28 { nivel += 1 }
                    if bytes[j] == 0x29 { nivel -= 1; if nivel == 0 { break } }
                    j += 1
                }
                guard nivel == 0, j < bytes.count else { continue }
                for k in inicio..<j { bytes[k] = 0x20 }
                i = j
            }
        }
        return Data(bytes)
    }
}
