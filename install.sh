#!/usr/bin/env bash
# Instalador independiente de las apps de videojuegos del Fire TV Cube de la sala (coplic).
#   curl -fsSL https://raw.githubusercontent.com/coplic/luk-games-installer/main/install.sh | bash -s -- <IP>
# Opciones: --simular   no instala, solo muestra lo que haría.
# Funciona en Fire TV (Fire OS 6/7/8) y Google TV / onn. No pide PIN.
# No incluye ROMs ni BIOS. No toca el Cube de la sala; solo el TV cuya IP indiques.
set -euo pipefail

REPO=coplic/luk-games-installer
BUNDLE_URL="${LUK_GAMES_BUNDLE_URL:-https://github.com/${REPO}/archive/refs/heads/main.zip}"
RA_VER=1.22.2
PP_VER=1.20.4
DJ_VER=1.5.0
DJ_URL="https://github.com/TapiocaFox/Daijishou/releases/download/v1.5.0/416.apk"
DJ_SHA=c09989b5d938f41cc1d53d2f38fa3b1261a40bc4d8dcf8367cce83353457df51
PP_SHA=dd702a31270ecd68db37afee311d6efe08b1d4da9601d2750ce1a73bbd316c3f
PP_PKG=org.ppsspp.ppsspp
DJ_PKG=com.magneticchen.daijishou
REL_FALLBACK="https://github.com/${REPO}/releases/download/v2026-11-27a"
RA_CORES="fbneo mame2003_plus fceumm nestopia mupen64plus_next_gles3 flycast mednafen_psx_hw"

main() {
  local IP="" DRY=0 a
  for a in "$@"; do
    case "$a" in
      --simular|--dry-run|-n) DRY=1 ;;
      --help|-h) usage; exit 0 ;;
      --*) echo "Opción no reconocida: $a" >&2; usage; exit 2 ;;
      *) [ -z "$IP" ] && IP="$a" || { echo "Sobra el argumento: $a" >&2; exit 2; } ;;
    esac
  done
  [ -n "$IP" ] || { echo "Falta la IP del TV."; usage; exit 2; }
  IP="${IP#http://}"; IP="${IP%/}"
  case "$IP" in *:*) ;; *) IP="${IP}:5555" ;; esac

  N=$'\n'; R=$'\033[0m'; G=$'\033[32m'; Y=$'\033[33m'; B=$'\033[1m'; C=$'\033[36m'
  [ -t 1 ] || { G=""; Y=""; B=""; C=""; R=""; }
  say() { printf '%s\n' "$*"; }
  bien() { say "   ${G}✓${R} $*"; }
  aviso() { say "   ${Y}!${R} $*"; }
  paso() { say ""; say "${B}$1/$2  $3${R}"; }
  sim() { say "   ${C}(simulación)${R} $*"; }
  logq() { printf '%s\n' "$*" >>"$LOG"; }
  falla() { say ""; say "No se pudo completar: $1"; [ -n "${2:-}" ] && say "$2"; [ -n "${LOG:-}" ] && say "Registro: $LOG"; exit 1; }
  sha() { if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | awk '{print $1}'; else sha256sum "$1" | awk '{print $1}'; fi; }
  inlist() { case " $2 " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

  dl() { # url dest
    local u="$1" f="$2"
    if command -v curl >/dev/null 2>&1; then curl -fL --retry 3 --retry-delay 2 -o "$f" "$u"
    elif command -v wget >/dev/null 2>&1; then wget -q --tries=3 -O "$f" "$u"
    else return 1; fi
  }
  unz() { # zip dest
    if command -v unzip >/dev/null 2>&1; then unzip -qo "$1" -d "$2"
    else python3 -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" "$1" "$2"
    fi
  }

  HOME_DIR="${LUK_GAMES_HOME:-$HOME/.luk-games}"
  mkdir -p "$HOME_DIR/apps" "$HOME_DIR/logs"
  TS=$(date +%Y%m%d-%H%M%S)
  LOG="$HOME_DIR/logs/install-$TS.log"
  WORK="$HOME_DIR/work-$TS"
  mkdir -p "$WORK"
  exec 3>&1
  say "Instalador de videojuegos de la sala (Luk Games $RA_VER / PPSSPP $PP_VER / Daijishō $DJ_VER)"
  say "TV: $IP   registro: $LOG"
  [ "$DRY" = 1 ] && say "Modo simulación: no se instala nada en el TV."
  logq "start ip=$IP dry=$DRY os=$(uname -a)"

  # ---- adb ----
  local ADB="" os
  case "$(uname -s)" in Darwin) os=darwin ;; Linux) os=linux ;; *) falla "Este instalador de Terminal es para Mac o Linux. En Windows usa install.ps1." ;; esac
  if [ -n "${LUK_ADB:-}" ] && [ -x "${LUK_ADB}" ]; then ADB="$LUK_ADB"
  elif command -v adb >/dev/null 2>&1; then ADB=$(command -v adb)
  else
    say "   Descargando las herramientas de Google (platform-tools)..."
    dl "https://dl.google.com/android/repository/platform-tools-latest-$os.zip" "$WORK/pt.zip" \
      || falla "No se pudo descargar platform-tools de Google." "Revisa que la computadora tenga internet."
    unz "$WORK/pt.zip" "$WORK" || falla "No se pudo descomprimir platform-tools."
    ADB="$WORK/platform-tools/adb"
  fi
  A() { "$ADB" -s "$IP" "$@"; }
  S() { A shell "$@"; }
  logq "adb=$ADB"

  # ---- paquete (bundle) ----
  paso 1 6 "Descargar el paquete de configuración de la sala"
  local z="$WORK/bundle.zip" bdir=""
  if [ -n "${LUK_GAMES_BUNDLE:-}" ] && [ -d "${LUK_GAMES_BUNDLE}" ]; then
    BUNDLE="${LUK_GAMES_BUNDLE}"; bien "Paquete local: $BUNDLE"
  else
    if ! dl "$BUNDLE_URL" "$z"; then
      aviso "No se pudo bajar $BUNDLE_URL; se intenta el release fijo."
      dl "${REL_FALLBACK}/bundle.zip" "$z" || falla "No se pudo descargar el paquete de configuración."
    fi
    unz "$z" "$WORK/unz" || falla "No se pudo descomprimir el paquete."
    bdir=$(find "$WORK/unz" -type d -name bundle | head -1)
    [ -n "$bdir" ] && [ -f "$bdir/tv-games.sh" ] || falla "El paquete no trae tv-games.sh."
    BUNDLE="$bdir"
    bien "Paquete de la sala listo"
  fi

  # ---- conectar ----
  paso 2 6 "Conectar al TV por ADB"
  "$ADB" start-server >/dev/null 2>&1 || true
  "$ADB" connect "$IP" >>"$LOG" 2>&1 || true
  local i=0 st=""
  while [ $i -lt 30 ]; do
    st=$(A get-state 2>/dev/null | tr -d '\r' || true)
    [ "$st" = device ] && break
    sleep 1; i=$((i + 1))
    "$ADB" connect "$IP" >>"$LOG" 2>&1 || true
  done
  [ "$st" = device ] || falla "No hay conexión ADB con $IP." "En el TV: Depuración ADB activada, mismo Wi-Fi, y pulsa Permitir si aparece el aviso. Si Terminal en Mac da 'No route to host', prueba: adb kill-server && adb start-server, o deja que lo instale el asistente desde el iMac."
  bien "Conectado a $IP"

  local MODEL SDK ABIS ABI CABI RPKG RAPK RSHA RVC BITS
  MODEL=$(S getprop ro.product.model | tr -d '\r')
  SDK=$(S getprop ro.build.version.sdk | tr -d '\r')
  ABIS=$(S getprop ro.product.cpu.abilist | tr -d '\r')
  [ -n "$ABIS" ] || ABIS=$(S getprop ro.product.cpu.abi | tr -d '\r')
  bien "Modelo $MODEL  API $SDK  ABI $ABIS"
  logq "model=$MODEL sdk=$SDK abis=$ABIS"
  case "$ABIS" in
    *armeabi-v7a*) CABI=armeabi-v7a; RPKG=com.retroarch.ra32; RAPK=RetroArch_ra32.apk
                   RSHA=9e964f53089a302401a6d5b1451d7ce5539f39b85eb0a305d8d77e6edcbf803f; RVC=1763607285; BITS=32 ;;
    *arm64-v8a*)   CABI=arm64-v8a; RPKG=com.retroarch.aarch64; RAPK=RetroArch_aarch64.apk
                   RSHA=7bd5d208dfe93cc8e2ea6c04608948ce1a045980f160a58ca2d0993aa20ad213; RVC=1763607214; BITS=64 ;;
    *) falla "Este TV no tiene procesador ARM ($ABIS): RetroArch no se instala." ;;
  esac
  # Si ya hay un RetroArch 64 y no el 32, respeta el de 64 aunque el TV también liste armeabi-v7a.
  local INSTALLED
  INSTALLED=$(S pm list packages -3 | tr -d '\r' | sed 's/^package://' | tr '\n' ' ')
  if inlist com.retroarch.aarch64 "$INSTALLED" && ! inlist com.retroarch.ra32 "$INSTALLED"; then
    CABI=arm64-v8a; RPKG=com.retroarch.aarch64; RAPK=RetroArch_aarch64.apk
    RSHA=7bd5d208dfe93cc8e2ea6c04608948ce1a045980f160a58ca2d0993aa20ad213; RVC=1763607214; BITS=64
  fi
  [ "$SDK" -ge 21 ] || falla "Android muy viejo para estas apps (API $SDK)."

  local focus
  focus=$(S "dumpsys window 2>/dev/null | grep -E 'mCurrentFocus|mFocusedApp' | head -3" | tr -d '\r' || true)
  logq "focus=$focus"
  if printf '%s' "$focus" | grep -Eq 'com.retroarch|org.ppsspp|com.magneticchen.daijishou'; then
    falla "Hay un juego o el emulador abierto en el TV ahora mismo." "Ciérralo (o vuelve al inicio) y repite la línea."
  fi

  apk_install() { # file pkg name
    local f="$1" p="$2" nm="$3" out
    if [ "$DRY" = 1 ]; then sim "adb install -r -g $nm"; return 0; fi
    out=$(A install -r -g "$f" 2>&1 | tr -d '\r') || true
    logq "install $p: $out"
    case "$out" in
      *Success*) return 0 ;;
      *UPDATE_INCOMPATIBLE*|*SIGNATURES*) echo "firma distinta"; return 1 ;;
      *INSUFFICIENT_STORAGE*) echo "sin espacio"; return 1 ;;
      *INSTALL_FAILED_OLDER_SDK*) echo "API insuficiente"; return 1 ;;
      *) echo "$out"; return 1 ;;
    esac
  }

  fetch_apk() { # url sha dest [alturl]
    local u="$1" expect="$2" f="$3" alt="${4:-}"
    if [ -f "$f" ] && [ "$(sha "$f")" = "$expect" ]; then return 0; fi
    rm -f "$f"
    if dl "$u" "$f.part" && [ "$(sha "$f.part")" = "$expect" ]; then mv "$f.part" "$f"; return 0; fi
    rm -f "$f.part"
    if [ -n "$alt" ] && dl "$alt" "$f.part" && [ "$(sha "$f.part")" = "$expect" ]; then mv "$f.part" "$f"; return 0; fi
    rm -f "$f.part"; return 1
  }

  # ---- APKs ----
  paso 3 6 "Instalar RetroArch, PPSSPP y Daijishō (oficiales, misma versión que la sala)"
  local dir="$HOME_DIR/apps"
  mkdir -p "$dir"

  say "   Descargando RetroArch $RA_VER oficial ($CABI)..."
  local rf="$dir/$RAPK"
  if fetch_apk "https://buildbot.libretro.com/stable/$RA_VER/android/$RAPK" "$RSHA" "$rf" "${REL_FALLBACK}/$RAPK"; then
    bien "RetroArch $RA_VER verificado (sha256 ${RSHA:0:12}…)"
  else
    falla "No se pudo bajar RetroArch oficial (o no coincide el sha256)."
  fi

  say "   Descargando PPSSPP $PP_VER oficial..."
  local pf="$dir/ppsspp-$PP_VER.apk"
  if fetch_apk "${REL_FALLBACK}/ppsspp-$PP_VER.apk" "$PP_SHA" "$pf" "${REL_FALLBACK}/ppsspp.apk"; then
    bien "PPSSPP $PP_VER verificado (sha256 ${PP_SHA:0:12}…)"
  else
    falla "No se pudo bajar PPSSPP $PP_VER (sha256). Está en el release de GitHub del instalador."
  fi

  say "   Descargando Daijishō $DJ_VER oficial..."
  local df="$dir/Daijishou-$DJ_VER.apk"
  if fetch_apk "$DJ_URL" "$DJ_SHA" "$df" "${REL_FALLBACK}/Daijishou-$DJ_VER.apk"; then
    bien "Daijishō $DJ_VER verificado (sha256 ${DJ_SHA:0:12}…)"
  else
    falla "No se pudo bajar Daijishō oficial (o no coincide el sha256)."
  fi

  local have_ra=0 have_pp=0 have_dj=0
  inlist "$RPKG" "$INSTALLED" && have_ra=1
  inlist "$PP_PKG" "$INSTALLED" && have_pp=1
  inlist "$DJ_PKG" "$INSTALLED" && have_dj=1

  inst_one() {  # file pkg label
    local err
    if err=$(apk_install "$1" "$2" "$3"); then bien "$3 instalado (si ya estaba, se conservan los datos)"
    else
      if [ "$4" = "req" ]; then falla "No se pudo instalar $3: $err"; else aviso "$3: $err"; fi
    fi
  }
  if [ "$have_ra" = 1 ]; then
    local ivc; ivc=$(S dumpsys package "$RPKG" | sed -n 's/.*versionCode=\([0-9]*\).*/\1/p' | head -1 | tr -d '\r')
    if [ "${ivc:-0}" -gt "$RVC" ]; then bien "RetroArch del TV es más nuevo ($ivc): no se baja de versión"
    else inst_one "$rf" "$RPKG" "RetroArch $RA_VER" req; fi
  else
    inst_one "$rf" "$RPKG" "RetroArch $RA_VER" req
  fi
  inst_one "$pf" "$PP_PKG" "PPSSPP $PP_VER" opt
  inst_one "$df" "$DJ_PKG" "Daijishō $DJ_VER" opt

  # ---- núcleos ----
  paso 4 6 "Descargar los 7 núcleos oficiales de la sala ($CABI)"
  local st="$WORK/stage/lukgames" c u ok=0
  rm -rf "$WORK/stage"; mkdir -p "$st/cores" "$st/info"
  cp -R "$BUNDLE/." "$st/" || falla "No se pudo copiar el paquete de configuración."
  mkdir -p "$dir/cores-$CABI"
  say "   Descargando núcleos de buildbot.libretro.com..."
  for c in $RA_CORES; do
    u="https://buildbot.libretro.com/nightly/android/latest/$CABI/${c}_libretro_android.so.zip"
    if dl "$u" "$dir/tmp-$c.zip" && unz "$dir/tmp-$c.zip" "$dir/tmp-$c" 2>/dev/null; then
      find "$dir/tmp-$c" -name '*.so' -exec mv -f {} "$dir/cores-$CABI/${c}_libretro_android.so" \;
      rm -rf "$dir/tmp-$c" "$dir/tmp-$c.zip"
    elif [ -f "$dir/cores-$CABI/${c}_libretro_android.so" ]; then
      aviso "No se pudo bajar $c ahora; se usa el que ya estaba en la computadora"
    fi
    if [ -f "$dir/cores-$CABI/${c}_libretro_android.so" ]; then
      cp "$dir/cores-$CABI/${c}_libretro_android.so" "$st/cores/" && ok=$((ok + 1))
    else
      aviso "Falta el núcleo $c"
    fi
  done
  bien "Núcleos preparados: $ok/7 (FinalBurn Neo, MAME 2003-Plus, FCEUmm, Nestopia, Mupen64Plus-Next, Flycast, Beetle PSX HW)"
  if dl https://buildbot.libretro.com/assets/frontend/info.zip "$dir/info.zip" && unz "$dir/info.zip" "$st/info"; then
    bien "Fichas de núcleos (info) listas"
  else aviso "No se pudieron bajar las fichas de núcleos (info); RetroArch funciona igual"; fi

  # ---- aplicar ----
  paso 5 6 "Copiar la configuración de la sala al TV"
  if [ "$DRY" = 1 ]; then
    sim "push configuración, núcleos, mandos, PPSSPP y plataformas de Daijishō; tv-games.sh"
  else
    # respaldo breve si ya hay cfg
    local EXTD="/storage/emulated/0/Android/data/$RPKG/files"
    if [ "$(S "[ -f $EXTD/retroarch.cfg ] && echo y")" = y ]; then
      local bkr="$HOME_DIR/respaldos/retroarch-${IP%%:*}-$TS"
      mkdir -p "$bkr"
      A exec-out cat "$EXTD/retroarch.cfg" > "$bkr/retroarch.cfg" 2>>"$LOG" || true
      bien "Respaldo de retroarch.cfg: $bkr"
    fi
    A shell rm -rf /data/local/tmp/lukgames >>"$LOG" 2>&1 || true
    A shell mkdir -p /data/local/tmp/lukgames >>"$LOG" 2>&1
    # push may be large (cores); do it in one go
    A push "$st" /data/local/tmp/lukgames >>"$LOG" 2>&1 || {
      # adb push of a dir named lukgames into lukgames may nest; accept either
      true
    }
    # If push created lukgames/lukgames, flatten
    if [ "$(S "[ -f /data/local/tmp/lukgames/tv-games.sh ] && echo y")" != y ]; then
      if [ "$(S "[ -f /data/local/tmp/lukgames/lukgames/tv-games.sh ] && echo y")" = y ]; then
        S "cp -R /data/local/tmp/lukgames/lukgames/* /data/local/tmp/lukgames/ && rm -rf /data/local/tmp/lukgames/lukgames"
      else
        A push "$st/." /data/local/tmp/lukgames >>"$LOG" 2>&1 || falla "No se pudieron copiar los archivos al TV."
      fi
    fi
    [ "$(S "[ -f /data/local/tmp/lukgames/tv-games.sh ] && echo y")" = y ] || falla "tv-games.sh no llegó al TV."
    say "   Aplicando configuración (RetroArch se abre y se cierra solo unas veces para instalar núcleos)..."
    local out
    out=$(A shell sh /data/local/tmp/lukgames/tv-games.sh "$RPKG" "$SDK" "$CABI" 2>&1 | tr -d '\r')
    logq "apply: $out"
    printf '%s\n' "$out" | while IFS= read -r line; do
      case "$line" in
        RA_CORES*) bien "Núcleos en RetroArch: ${line#RA_CORES }" ;;
        RA_OK*) bien "RetroArch configurado como en la sala" ;;
        RA_BIOS*) bien "BIOS de PS1 en el TV: ${line#RA_BIOS } (desde la USB, si estaba)" ;;
        RA_FIRSTRUN) bien "Primera apertura de RetroArch completada" ;;
        PPSSPP_OK) bien "PPSSPP configurado como en la sala (mandos 8BitDo, OpenGL, sin botones táctiles)" ;;
        DAI_OK*) bien "Plataformas de Daijishō copiadas a /sdcard/Daijishou/platforms/" ;;
        GAMES_USB\ none) aviso "No hay una USB con las carpetas NES/N64/PS1/etc. conectada; los juegos siguen en la memoria RETRO GAMES" ;;
        GAMES_USB*) bien "USB de juegos detectada: ${line#GAMES_USB }" ;;
        DOCK_ADD*) bien "Daijishō agregado al inicio de Luk Home" ;;
        DOCK_OK*) bien "Daijishō ya estaba en el inicio de Luk Home" ;;
        TILE_OK) bien "Ícono Retro games en el dock de Luk Home" ;;
        HIDDEN_OK*) bien "RetroArch y PPSSPP escondidos de Luk Home (siguen instalados: Daijishō los usa para jugar)" ;;
        GAMES_FAIL*) aviso "$line" ;;
      esac
    done
    case "$out" in
      *GAMES_OK*) bien "Configuración aplicada" ;;
      *GAMES_FAIL*) aviso "La configuración no terminó bien. Revisa $LOG" ;;
    esac
    A shell input keyevent KEYCODE_HOME >/dev/null 2>&1 || true
  fi

  paso 6 6 "Resumen"
  say ""
  say "${B}Listo.${R} En el TV quedaron las mismas apps de videojuegos que en el Cube de la sala:"
  say "  • RetroArch $RA_VER ($BITS bits) con 7 núcleos, mandos (8BitDo Pro 2 reservado) y ajustes de la sala"
  say "  • PPSSPP $PP_VER (ajustes y controles de la sala)"
  say "  • Daijishō $DJ_VER (ícono Retro games; si hay Luk Home, va al dock y es la única entrada de juegos: RetroArch y PPSSPP quedan escondidos de Luk Home)"
  say ""
  say "Lo que NO se copia (va en la memoria USB «RETRO GAMES»):"
  say "  ROMs (NES, N64, MAME, FBNEO, DREAMCAST, PS1) ni BIOS de PS1/Neo Geo."
  say "  Conecta esa USB (o una con las mismas carpetas) en el TV nuevo."
  say "  Si la USB estaba conectada, el instalador copió las BIOS de PS1 a RetroArch/system cuando faltaban."
  say ""
  say "Daijishō (primera vez en un TV nuevo):"
  say "  Ajustes > Biblioteca > Importar plataforma, elige los JSON en /sdcard/Daijishou/platforms/"
  say "  y pon la ruta de cada sistema (están en /sdcard/Daijishou/RUTAS.txt)."
  say "  No lo actives como inicio ni su accesibilidad: el inicio es Luk Home."
  say ""
  say "Registro: $LOG"
  rm -rf "$WORK"
}

usage() {
  cat <<EOF
Uso:  install.sh <IP> [--simular]

  <IP>        IP del Fire TV u onn (se usa el puerto 5555).
  --simular   No instala; solo muestra lo que haría.

Ejemplo (Mac):
  curl -fsSL https://raw.githubusercontent.com/coplic/luk-games-installer/main/install.sh | bash -s -- 192.168.0.x
EOF
}

main "$@"
