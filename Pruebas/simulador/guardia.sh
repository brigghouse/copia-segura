#!/bin/bash
# En el Mac: prepara cámara, Fotos y Archivos, y atiende los cambios de escena que pide el portátil.
#   guardia.sh preparar <carpeta>   /   guardia.sh vigilar <carpeta>
# El portátil pide una escena copiando «escena:nombre» en el portapapeles del iPhone.
set -uo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"; E="$(cd "$2" && pwd)"
case "$1" in
  preparar)
    # Archivos > En mi iPhone
    F=$(find "$HOME/Library/Developer/CoreSimulator/Devices/$UDID/data/Containers/Shared/AppGroup" \
          -maxdepth 2 -name "File Provider Storage" 2>/dev/null | head -1)
    if ls "$E"/*.ndjson >/dev/null 2>&1; then
      if [ -n "$F" ]; then cp "$E"/*.ndjson "$F"/; else echo "::warning::no encuentro la carpeta de Archivos"; fi
    fi
    if ls "$E"/*.jpg >/dev/null 2>&1; then
      xcrun simctl addmedia "$UDID" "$E"/*.jpg
      bash "$AQUI/camara.sh" preparar
      bash "$AQUI/camara.sh" abrir "$BUNDLE" "$(ls "$E"/*.jpg | head -1)"
    fi ;;
  vigilar)
    P=$(xcrun simctl pbpaste "$UDID" 2>/dev/null | head -c 80)
    if [[ "$P" =~ ^escena:([a-z0-9-]{1,60})$ ]]; then
      N="${BASH_REMATCH[1]}"; printf '' | xcrun simctl pbcopy "$UDID"
      f=$(ls "$E/$N".jpg "$E/$N".mp4 2>/dev/null | head -1)
      if [ -n "$f" ]; then bash "$AQUI/camara.sh" cambiar "$f"; else echo "No hay escena $N"; fi
    fi ;;
esac
exit 0
