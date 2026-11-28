#!/system/bin/sh
# Luk Games: deja RetroArch, PPSSPP y Daijishō como en el Fire TV Cube de la sala.
# Corre EN EL TV. El instalador ya copió aquí: ext/, ra/, cores/, info/, ppsspp/, daijishou/, tiles/.
# Nunca borra ROMs, partidas (saves), estados (states) ni BIOS que ya estén: solo agrega o actualiza ajustes.
# Nunca toca Kodi ni otras apps. No activa Daijishō como inicio ni su accesibilidad.
P="$1"; SDK="${2:-28}"; CABI="${3:-armeabi-v7a}"
D=/data/local/tmp/lukgames
[ -d /data/local/tmp/lukra/ext ] && D=/data/local/tmp/lukra
[ -d /data/local/tmp/lukgames/ext ] && D=/data/local/tmp/lukgames
SD=/storage/emulated/0
EXT=$SD/Android/data/$P/files
RA=$SD/RetroArch
ROMS=$SD/ROMs
PSP=$SD/PSP
LUK=com.ivantrj.glasslauncher
DJ=com.magneticchen.daijishou
PP=org.ppsspp.ppsspp
TS=$(date +%Y%m%d-%H%M%S)
fail() { echo "GAMES_FAIL $*"; exit 1; }
[ -d "$D/ext" ] || fail "faltan los archivos en $D"

pm grant "$P" android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1
pm grant "$P" android.permission.WRITE_EXTERNAL_STORAGE >/dev/null 2>&1
pm grant "$PP" android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1
pm grant "$PP" android.permission.WRITE_EXTERNAL_STORAGE >/dev/null 2>&1
pm grant "$DJ" android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1
pm grant "$DJ" android.permission.WRITE_EXTERNAL_STORAGE >/dev/null 2>&1
if [ "$SDK" -ge 30 ]; then
  cmd appops set "$P" MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
  cmd appops set "$PP" MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
  cmd appops set "$DJ" MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
fi

# USB "RETRO GAMES" o una memoria con las carpetas de la sala (no se lee el contenido de las ROMs).
USB=""
for d in /storage/*; do
  case "$d" in */emulated|*/self|*/emulated/*) continue ;; esac
  [ -d "$d" ] || continue
  if [ -d "$d/NES" ] || [ -d "$d/N64" ] || [ -d "$d/PS1" ] || [ -d "$d/FBNEO" ] || [ -d "$d/DREAMCAST" ] || [ -d "$d/MAME" ]; then
    USB="$d"; break
  fi
done
if [ -n "$USB" ]; then echo "GAMES_USB $USB"; else echo "GAMES_USB none"; fi

put() {
  if cat "$1" > "$2" 2>/dev/null; then :; else
    mv -f "$2" "$2.lukold-$TS" 2>/dev/null; cat "$1" > "$2" 2>/dev/null || return 1
  fi
  chmod 666 "$2" 2>/dev/null; return 0
}
mkd() { mkdir -p "$1" 2>/dev/null; touch "$1/.lukw" 2>/dev/null && { rm -f "$1/.lukw"; return 0; }
        mv "$1" "$1.lukold-$TS" 2>/dev/null; mkdir -p "$1" && chmod 777 "$1" 2>/dev/null; }

# ---- RetroArch (si el APK ya está) ----
RA_OK=no
if pm path "$P" 2>/dev/null | grep -q package:; then
  if [ ! -f "$EXT/retroarch.cfg" ]; then
    am start -n "$P/com.retroarch.browser.mainmenu.MainMenuActivity" >/dev/null 2>&1
    i=0; while [ $i -lt 60 ] && [ ! -f "$EXT/retroarch.cfg" ]; do sleep 2; i=$((i + 1)); done
    [ -f "$EXT/retroarch.cfg" ] || { am force-stop "$P"; fail "RetroArch no creó su configuración (¿hay un aviso en la pantalla del TV?)"; }
    i=0; while [ $i -lt 45 ]; do
      cur=$(grep '^bundle_assets_extract_version_current' "$EXT/retroarch.cfg" | cut -d'"' -f2)
      last=$(grep '^bundle_assets_extract_last_version' "$EXT/retroarch.cfg" | cut -d'"' -f2)
      [ -n "$cur" ] && [ "$cur" = "$last" ] && break
      sleep 2; i=$((i + 1))
    done
    sleep 3
    echo "RA_FIRSTRUN"
  fi
  am force-stop "$P"; sleep 1

  mkdir -p "$EXT/lukra-cores"
  n=0; ok=0; okl=""; bad=""
  for so in "$D"/cores/*.so; do
    [ -f "$so" ] || continue
    n=$((n + 1)); b=${so##*/}
    cp -f "$so" "$EXT/lukra-cores/$b" && chmod 666 "$EXT/lukra-cores/$b"
    t=$(date '+%m-%d %H:%M:%S.000')
    am start -n "$P/com.retroarch.browser.debug.CoreSideloadActivity" --es LIBRETRO "$EXT/lukra-cores/$b" >/dev/null 2>&1
    i=0; got=0
    while [ $i -lt 45 ]; do
      if logcat -d -v brief -T "$t" -s sideload 2>/dev/null | grep -q "Running RetroArch with core .*/$b"; then got=1; break; fi
      sleep 1; i=$((i + 1))
    done
    sleep 2; am force-stop "$P"; sleep 1
    if [ "$got" = 1 ]; then ok=$((ok + 1)); okl="$okl ${b%_libretro_android.so}"; else bad="$bad ${b%_libretro_android.so}"; fi
  done
  rm -rf "$EXT/lukra-cores"
  echo "RA_CORES $ok/$n${okl:+ ok:$okl}${bad:+ FALLARON:$bad}"

  CFG="$EXT/retroarch.cfg"; NEW="$D/retroarch.cfg.new"
  KEEP="bundle_assets_src_path bundle_assets_dst_path bundle_assets_dst_path_subdir bundle_assets_extract_last_version bundle_assets_extract_version_current libretro_directory audio_out_rate"
  pat="^(libretro_info_path"; for k in $KEEP; do pat="$pat|$k"; done; pat="$pat) = "
  sed -e "s#com\.retroarch\.ra32#$P#g" -e "s#/nightly/android/latest/armeabi-v7a/#/nightly/android/latest/$CABI/#" "$D/ext/retroarch.cfg" \
    | grep -vE "$pat" > "$NEW"
  for k in $KEEP; do grep -E "^$k = " "$CFG" 2>/dev/null | head -1 >> "$NEW"; done
  echo "libretro_info_path = \"$EXT/info\"" >> "$NEW"
  grep -q '^libretro_directory = ' "$NEW" || echo "libretro_directory = \"/data/user/0/$P/cores/\"" >> "$NEW"
  put "$NEW" "$CFG" || fail "no se pudo escribir $CFG"

  mkd "$EXT/autoconfig"; mkd "$EXT/autoconfig/android"; na=0
  for f in "$D"/ext/autoconfig/*.cfg; do [ -f "$f" ] && put "$f" "$EXT/autoconfig/${f##*/}" && na=$((na + 1)); done
  for f in "$D"/ext/autoconfig/android/*.cfg; do [ -f "$f" ] && put "$f" "$EXT/autoconfig/android/${f##*/}" && na=$((na + 1)); done
  mkd "$EXT/info"; ni=0
  for f in "$D"/info/*.info; do [ -f "$f" ] && put "$f" "$EXT/info/${f##*/}" && ni=$((ni + 1)); done

  mkdir -p "$RA/config/FCEUmm" "$RA/config/Nestopia" "$RA/config/MAME 2003-Plus" \
    "$RA/config/Mupen64Plus-Next" "$RA/config/FinalBurn Neo" "$RA/config/Flycast" "$RA/config/Beetle PSX HW" \
    "$RA/system/mame2003-plus" "$RA/system/Mupen64plus" \
    "$RA/saves" "$RA/states" "$RA/screenshots" "$RA/playlists" "$RA/cheats" "$RA/config/remaps" \
    "$RA/downloads" "$RA/temp" "$RA/thumbnails" "$RA/logs"
  no=0
  for cdir in FCEUmm Nestopia "MAME 2003-Plus" "Mupen64Plus-Next" "FinalBurn Neo" Flycast "Beetle PSX HW"; do
    for f in "$D/ra/config/$cdir/"*.opt; do
      [ -f "$f" ] && put "$f" "$RA/config/$cdir/${f##*/}" && no=$((no + 1))
    done
  done
  hs=ya
  [ -f "$RA/system/mame2003-plus/hiscore.dat" ] || { put "$D/ra/system/mame2003-plus/hiscore.dat" "$RA/system/mame2003-plus/hiscore.dat" && hs=nuevo; }
  [ -f "$RA/system/Mupen64plus/mupen64plus.ini" ] || put "$D/ra/system/Mupen64plus/mupen64plus.ini" "$RA/system/Mupen64plus/mupen64plus.ini"

  # BIOS de PS1 desde la USB del usuario (no vienen en el instalador).
  bios=0
  if [ -n "$USB" ]; then
    for b in scph5500.bin scph5501.bin scph5502.bin; do
      [ -f "$RA/system/$b" ] && { bios=$((bios + 1)); continue; }
      src=""
      [ -f "$USB/_BIOS/PS1/LISTOS-PARA-EL-EMULADOR/$b" ] && src="$USB/_BIOS/PS1/LISTOS-PARA-EL-EMULADOR/$b"
      [ -z "$src" ] && [ -f "$USB/_BIOS/PS1/$b" ] && src="$USB/_BIOS/PS1/$b"
      if [ -n "$src" ]; then put "$src" "$RA/system/$b" && bios=$((bios + 1)); fi
    done
  fi
  echo "RA_BIOS $bios"

  for f in NES N64 MAME FBNEO DREAMCAST PS1; do mkdir -p "$ROMS/$f"; done
  [ "$SDK" -ge 30 ] && chmod -R a+rwX "$EXT/autoconfig" "$EXT/info" "$CFG" >/dev/null 2>&1
  echo "RA_OK cores=$ok/$n autoconfig=$na info=$ni opt=$no hiscore=$hs roms=$ROMS"
  RA_OK=yes
else
  echo "RA_SKIP no-instalado"
fi

# ---- PPSSPP ----
if pm path "$PP" 2>/dev/null | grep -q package:; then
  mkdir -p "$PSP/SYSTEM" "$PSP/GAME" "$PSP/SAVEDATA" "$PSP/PPSSPP_STATE" "$PSP/Cheats" "$PSP/TEXTURES" "$PSP/PLUGINS"
  PPINI="$D/ppsspp/ppsspp.ini"
  if [ -n "$USB" ] && [ -d "$USB/PSP" ]; then
    sed "s#CurrentDirectory = .*#CurrentDirectory = $USB/PSP#" "$D/ppsspp/ppsspp.ini" > "$D/ppsspp.ini.usb"
    PPINI="$D/ppsspp.ini.usb"
  fi
  [ -f "$PSP/SYSTEM/ppsspp.ini" ] && cp "$PSP/SYSTEM/ppsspp.ini" "$PSP/SYSTEM/ppsspp.ini.lukold-$TS" 2>/dev/null
  [ -f "$PSP/SYSTEM/controls.ini" ] && cp "$PSP/SYSTEM/controls.ini" "$PSP/SYSTEM/controls.ini.lukold-$TS" 2>/dev/null
  put "$PPINI" "$PSP/SYSTEM/ppsspp.ini"
  put "$D/ppsspp/controls.ini" "$PSP/SYSTEM/controls.ini"
  echo "PPSSPP_OK"
else
  echo "PPSSPP_SKIP no-instalado"
fi

# ---- Daijishō: plataformas oficiales listas para importar (la base privada no se puede copiar sin root) ----
if pm path "$DJ" 2>/dev/null | grep -q package:; then
  mkd "$SD/Daijishou/platforms"
  nj=0
  for f in "$D"/daijishou/platforms/*.json; do
    [ -f "$f" ] && put "$f" "$SD/Daijishou/platforms/${f##*/}" && nj=$((nj + 1))
  done
  {
    echo "Memoria USB detectada: ${USB:-ninguna}"
    echo "Si conectas la USB RETRO GAMES (o una con las mismas carpetas), en Daijishō:"
    echo "  Ajustes > Biblioteca > Importar plataforma  (archivos en /sdcard/Daijishou/platforms/)"
    echo "  y en cada plataforma pon la ruta de sincronización:"
    if [ -n "$USB" ]; then
      echo "  NES        = $USB/NES        (FCEUmm / Nestopia)"
      echo "  N64        = $USB/N64        (Mupen64Plus-Next)"
      echo "  MAME       = $USB/MAME       (MAME 2003-Plus)"
      echo "  FBNEO      = $USB/FBNEO      (FinalBurn Neo)"
      echo "  DREAMCAST  = $USB/DREAMCAST  (Flycast)"
      echo "  PS1        = $USB/PS1        (Beetle PSX HW)"
    else
      echo "  (sin USB ahora: puedes usar $ROMS/NES, $ROMS/N64, $ROMS/MAME, $ROMS/FBNEO, $ROMS/DREAMCAST, $ROMS/PS1)"
    fi
    echo "  PSP        = $PSP/GAME     (PPSSPP)"
    echo "No actives Daijishō como inicio ni su accesibilidad: el inicio es Luk Home."
  } > "$SD/Daijishou/RUTAS.txt"
  echo "DAI_OK platforms=$nj dir=$SD/Daijishou/platforms"
else
  echo "DAI_SKIP no-instalado"
fi

# ---- Dock de Luk Home (solo si ya está instalado) ----
# 2026-11-28a: Daijishō ("Retro games") es la única entrada de juegos. RetroArch y PPSSPP siguen instalados (Daijishō los usa
# para jugar) pero se quitan del dock y se esconden de "Otras apps" (files/hidden.txt). No quita ninguna otra app.
if pm path "$LUK" 2>/dev/null | grep -q package: && pm path "$DJ" 2>/dev/null | grep -q package:; then
  if run-as "$LUK" ls files/dock.txt >/dev/null 2>&1; then
    run-as "$LUK" cat files/dock.txt > "$D/dock.cur" 2>/dev/null
    : > "$D/dock.new"
    while IFS= read -r l || [ -n "$l" ]; do
      t=$(printf '%s' "$l" | tr -d ' \t\r')
      case "$t" in com.retroarch.ra32|com.retroarch.aarch64|org.ppsspp.ppsspp) continue ;; esac
      printf '%s\n' "$l" >> "$D/dock.new"
    done < "$D/dock.cur"
    if grep -qx "$DJ" "$D/dock.new"; then echo "DOCK_OK ya-estaba"; else echo "$DJ" >> "$D/dock.new"; echo "DOCK_ADD $DJ"; fi
    run-as "$LUK" sh -c "cat > files/dock.txt" < "$D/dock.new" 2>/dev/null
    run-as "$LUK" mkdir -p files/tiles 2>/dev/null
    if [ -f "$D/tiles/com.magneticchen.daijishou.png" ]; then
      run-as "$LUK" sh -c "cat > files/tiles/com.magneticchen.daijishou.png" < "$D/tiles/com.magneticchen.daijishou.png" 2>/dev/null
      run-as "$LUK" sh -c "cat > files/tiles/com.magneticchen.daijishou.txt" < "$D/tiles/com.magneticchen.daijishou.txt" 2>/dev/null
      echo "TILE_OK"
    fi
  else
    echo "DOCK_SKIP sin-dock"
  fi
  # Esconder RetroArch y PPSSPP (los que estén instalados) de "Otras apps", sin pisar lo que ya tenga hidden.txt.
  run-as "$LUK" cat files/hidden.txt > "$D/hid.cur" 2>/dev/null || : > "$D/hid.cur"
  [ -s "$D/hid.cur" ] && [ -n "$(tail -c1 "$D/hid.cur")" ] && echo >> "$D/hid.cur"
  nh=0
  for h in "$P" com.retroarch.ra32 com.retroarch.aarch64 "$PP"; do
    pm path "$h" 2>/dev/null | grep -q package: || continue
    grep -qx "$h" "$D/hid.cur" 2>/dev/null || { echo "$h" >> "$D/hid.cur"; nh=$((nh + 1)); }
  done
  run-as "$LUK" sh -c "cat > files/hidden.txt" < "$D/hid.cur" 2>/dev/null && echo "HIDDEN_OK +$nh"
else
  echo "DOCK_SKIP no-luk-home"
fi

# Recarga Luk Home para que el dock (Daijishō) se vea al momento.
if pm path "$LUK" 2>/dev/null | grep -q package:; then
  am start -n "$LUK/.HomeActivity" --ez reload true >/dev/null 2>&1
  echo "RELOAD_OK"
fi

rm -rf "$D"
echo "GAMES_OK ra=$RA_OK usb=${USB:-none}"
