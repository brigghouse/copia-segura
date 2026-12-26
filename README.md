# Trasluz

App de iPhone para preparar una copia de un documento de identidad antes de enviarla: tapa
los campos que no hacen falta y estampa una marca de agua con el destinatario, la finalidad
y la fecha. Todo ocurre en el dispositivo: sin red, sin cuentas, sin analítica.

Estado: funciona completa en el simulador; falta probarla con documentos reales en un iPhone y
publicarla. No es una app oficial ni está avalada por ningún organismo.

El repositorio se llama `copia-segura`; el producto y el identificador son `Trasluz` y
`com.brighouse.trasluz`.

## Estructura

| Carpeta | Qué es |
|---|---|
| `project.yml` | Definición del proyecto para [XcodeGen](https://github.com/yonaskolb/XcodeGen). El `.xcodeproj` y los `Info.plist` se generan y no están en el repo. |
| `Trasluz/` | La app (SwiftUI): `App/`, `Pantallas/`, `Componentes/`, `Recursos/`. |
| `Nucleo/` | Paquete Swift local con toda la lógica, sin interfaz. Se prueba solo. |
| `Compartir/` | Extensión de compartir: quita metadatos, tapa caras y añade la marca. |
| `docs/` | Política de privacidad y soporte (GitHub Pages). |
| `TrasluzTests/`, `TrasluzUITests/` | Pruebas unitarias de la app y pruebas de interfaz. |
| `Diseno/` | Material de diseño. |
| `.github/workflows/` | `ci.yml` (compila y pasa las pruebas) e `iphone-lab.yml` (abre la app en un simulador remoto). |

## Compilar

Hace falta un Mac con Xcode 26 y XcodeGen (`brew install xcodegen`).

```sh
xcodegen generate
xcodebuild test -project Trasluz.xcodeproj -scheme Trasluz \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

Sin Mac: cada `git push` a `main` lanza el flujo `ci` en GitHub Actions (`macos-26`), que
genera el proyecto, compila para el simulador y pasa las tres baterías de pruebas
(`NucleoTests`, `TrasluzTests`, `TrasluzUITests`).

## Requisitos y decisiones

- iOS 17.0 o posterior, solo iPhone, en vertical.
- Swift en modo de lenguaje 5 con comprobación de concurrencia completa.
- Sin dependencias de terceros.
- Idiomas: español (base) e inglés (`en-GB`, con `en` de respaldo), en catálogos `.xcstrings`.
- Permisos declarados: cámara, añadir a Fotos y Face ID. Ninguno más.
- `PrivacyInfo.xcprivacy`: sin seguimiento y sin datos recogidos.

## Licencia

MIT. Ver [LICENSE](LICENSE).
