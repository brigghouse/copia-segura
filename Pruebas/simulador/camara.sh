#!/bin/bash
# Cámara simulada para el iPhone del Mac (serve-sim 0.1.50), vertical y a 1080x1920.
#   camara.sh preparar                   instala serve-sim y sube la resolución
#   camara.sh abrir <bundle> <escena>    abre la app con esa escena delante de la cámara
#   camara.sh cambiar <escena>           cambia la escena sin reiniciar la app
# Usa $UDID. Una escena es una foto o un vídeo.
set -euo pipefail
otra() { "$@" || { sleep 3; "$@"; }; }   # el ayudante a veces tarda más de lo que espera
case "${1:-}" in
  preparar)
    command -v serve-sim >/dev/null || npm i -g serve-sim@0.1.50 >/dev/null
    A="$(npm root -g)/serve-sim/dist/simcam/serve-sim-camera-helper"
    # De fábrica da 1280x720 apaisado: una foto vertical se queda en 405 px y no se lee nada.
    if [ ! -f "$A.real" ]; then
      mv "$A" "$A.real"
      printf '#!/bin/bash\nexec "%s" "$@" --width 1080 --height 1920\n' "$A.real" > "$A"
      chmod +x "$A"
    fi ;;
  abrir)   # Sin esto, al reabrir la app el iPhone vuelve al inglés.
           I="${IDIOMA:-es-ES}"
           xcrun simctl spawn "$UDID" defaults write -g AppleLanguages -array "$I"
           xcrun simctl spawn "$UDID" defaults write -g AppleLocale -string "${I/-/_}"
           xcrun simctl privacy "$UDID" grant camera "$2"
           otra serve-sim camera "$2" -d "$UDID" --file "$3" --no-mirror ;;
  cambiar) otra serve-sim camera switch "$2" -d "$UDID" ;;
  *) sed -n 2,7p "$0"; exit 2 ;;
esac
