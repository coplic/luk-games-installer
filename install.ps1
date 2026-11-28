# Instalador independiente de las apps de videojuegos del Fire TV Cube de la sala (coplic).
#   $IP='192.168.0.x'; [Net.ServicePointManager]::SecurityProtocol='Tls12'; irm https://raw.githubusercontent.com/coplic/luk-games-installer/main/install.ps1 | iex
# Opcional: $DRYRUN=1
# Funciona en Fire TV (Fire OS 6/7/8) y Google TV / onn. No pide PIN. Sin ROMs ni BIOS.
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Repo = 'coplic/luk-games-installer'
$BundleUrl = $(if ($env:LUK_GAMES_BUNDLE_URL) { $env:LUK_GAMES_BUNDLE_URL } else { "https://github.com/$Repo/archive/refs/heads/main.zip" })
$RelFb = "https://github.com/$Repo/releases/download/v2026-11-27a"
$RaVer = '1.22.2'; $PpVer = '1.20.4'; $DjVer = '1.5.0'
$DjUrl = 'https://github.com/TapiocaFox/Daijishou/releases/download/v1.5.0/416.apk'
$DjSha = 'c09989b5d938f41cc1d53d2f38fa3b1261a40bc4d8dcf8367cce83353457df51'
$PpSha = 'dd702a31270ecd68db37afee311d6efe08b1d4da9601d2750ce1a73bbd316c3f'
$PpPkg = 'org.ppsspp.ppsspp'; $DjPkg = 'com.magneticchen.daijishou'
$RaCores = @('fbneo','mame2003_plus','fceumm','nestopia','mupen64plus_next_gles3','flycast','mednafen_psx_hw')

function Say($m){ Write-Host $m }
function Bien($m){ Write-Host "   ✓ $m" -ForegroundColor Green }
function Aviso($m){ Write-Host "   ! $m" -ForegroundColor Yellow }
function Paso($n,$t,$m){ Write-Host ""; Write-Host "$n/$t  $m" -ForegroundColor White }
function Sha256($f){ (Get-FileHash -Algorithm SHA256 -Path $f).Hash.ToLower() }
function LogQ($m){ Add-Content -Path $Log -Value $m }

if (-not $IP) { Write-Host "Falta la IP. Ejemplo: `$IP='192.168.0.x'; irm https://raw.githubusercontent.com/coplic/luk-games-installer/main/install.ps1 | iex"; exit 2 }
$IP = $IP -replace '^http://','' -replace '/$',''
if ($IP -notmatch ':') { $IP = "${IP}:5555" }
$Dry = 0
if ($DRYRUN -eq 1 -or $DRYRUN -eq '1') { $Dry = 1 }

$HomeDir = $(if ($env:LUK_GAMES_HOME) { $env:LUK_GAMES_HOME } else { Join-Path $env:USERPROFILE '.luk-games' })
New-Item -ItemType Directory -Force -Path (Join-Path $HomeDir 'apps'), (Join-Path $HomeDir 'logs') | Out-Null
$Ts = Get-Date -Format 'yyyyMMdd-HHmmss'
$Log = Join-Path $HomeDir "logs/install-$Ts.log"
$Work = Join-Path $HomeDir "work-$Ts"
New-Item -ItemType Directory -Force -Path $Work | Out-Null
Say "Instalador de videojuegos de la sala (Luk Games $RaVer / PPSSPP $PpVer / Daijishō $DjVer)"
Say "TV: $IP   registro: $Log"
if ($Dry -eq 1) { Say 'Modo simulación: no se instala nada en el TV.' }

function Dl($url, $dest) {
  $tmp = "$dest.part"
  try {
    Invoke-WebRequest -Uri $url -OutFile $tmp -UseBasicParsing
    if (Test-Path $dest) { Remove-Item $dest -Force }
    Move-Item $tmp $dest
    return $true
  } catch { if (Test-Path $tmp) { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }; return $false }
}
function Unz($zip, $dest) {
  if (-not (Test-Path $dest)) { New-Item -ItemType Directory -Force -Path $dest | Out-Null }
  Expand-Archive -Path $zip -DestinationPath $dest -Force
}
function FetchApk($url, $expect, $f, $alt) {
  if ((Test-Path $f) -and (Sha256 $f) -eq $expect) { return $true }
  if (Test-Path $f) { Remove-Item $f -Force }
  if ((Dl $url $f) -and (Sha256 $f) -eq $expect) { return $true }
  if (Test-Path $f) { Remove-Item $f -Force }
  if ($alt -and (Dl $alt $f) -and (Sha256 $f) -eq $expect) { return $true }
  if (Test-Path $f) { Remove-Item $f -Force }
  return $false
}

# adb
$Adb = $null
if ($env:LUK_ADB -and (Test-Path $env:LUK_ADB)) { $Adb = $env:LUK_ADB }
elseif (Get-Command adb -ErrorAction SilentlyContinue) { $Adb = (Get-Command adb).Source }
else {
  Say '   Descargando las herramientas de Google (platform-tools)...'
  $pt = Join-Path $Work 'pt.zip'
  if (-not (Dl 'https://dl.google.com/android/repository/platform-tools-latest-windows.zip' $pt)) {
    Say 'No se pudo descargar platform-tools de Google.'; exit 1
  }
  Unz $pt $Work
  $Adb = Join-Path $Work 'platform-tools/adb.exe'
}
function A { param([Parameter(ValueFromRemainingArguments=$true)]$Args) & $Adb -s $IP @Args }
function Sh { param($c) (A shell $c | Out-String).Trim() -replace "`r",'' }

Paso 1 6 'Descargar el paquete de configuración de la sala'
$Bundle = $null
if ($env:LUK_GAMES_BUNDLE -and (Test-Path $env:LUK_GAMES_BUNDLE)) { $Bundle = $env:LUK_GAMES_BUNDLE; Bien "Paquete local: $Bundle" }
else {
  $z = Join-Path $Work 'bundle.zip'
  if (-not (Dl $BundleUrl $z)) {
    Aviso 'No se pudo bajar el paquete de main; se intenta el release fijo.'
    if (-not (Dl "$RelFb/bundle.zip" $z)) { Say 'No se pudo descargar el paquete de configuración.'; exit 1 }
  }
  $unz = Join-Path $Work 'unz'
  Unz $z $unz
  $Bundle = Get-ChildItem -Path $unz -Recurse -Directory -Filter bundle | Where-Object { Test-Path (Join-Path $_.FullName 'tv-games.sh') } | Select-Object -First 1 -ExpandProperty FullName
  if (-not $Bundle) { Say 'El paquete no trae tv-games.sh.'; exit 1 }
  Bien 'Paquete de la sala listo'
}

Paso 2 6 'Conectar al TV por ADB'
& $Adb start-server | Out-Null
& $Adb connect $IP 2>&1 | Out-Null
$st = ''
for ($i=0; $i -lt 30; $i++) {
  try { $st = ((A get-state) | Out-String).Trim() } catch { $st = '' }
  if ($st -eq 'device') { break }
  Start-Sleep -Seconds 1
  & $Adb connect $IP 2>&1 | Out-Null
}
if ($st -ne 'device') {
  Say "No hay conexión ADB con $IP."
  Say 'En el TV: Depuración ADB activada, mismo Wi-Fi, y pulsa Permitir si aparece el aviso.'
  exit 1
}
Bien "Conectado a $IP"
$Model = Sh 'getprop ro.product.model'
$Sdk = [int](Sh 'getprop ro.build.version.sdk')
$Abis = Sh 'getprop ro.product.cpu.abilist'
if (-not $Abis) { $Abis = Sh 'getprop ro.product.cpu.abi' }
Bien "Modelo $Model  API $Sdk  ABI $Abis"
$Cabi = $null; $Rpkg = $null; $Rapk = $null; $Rsha = $null; $Rvc = 0; $Bits = 32
if ($Abis -match 'armeabi-v7a') {
  $Cabi='armeabi-v7a'; $Rpkg='com.retroarch.ra32'; $Rapk='RetroArch_ra32.apk'; $Bits=32
  $Rsha='9e964f53089a302401a6d5b1451d7ce5539f39b85eb0a305d8d77e6edcbf803f'; $Rvc=1763607285
} elseif ($Abis -match 'arm64-v8a') {
  $Cabi='arm64-v8a'; $Rpkg='com.retroarch.aarch64'; $Rapk='RetroArch_aarch64.apk'; $Bits=64
  $Rsha='7bd5d208dfe93cc8e2ea6c04608948ce1a045980f160a58ca2d0993aa20ad213'; $Rvc=1763607214
} else { Say "Este TV no tiene procesador ARM ($Abis)."; exit 1 }

$Installed = (Sh 'pm list packages -3') -split '\n' | ForEach-Object { $_ -replace '^package:','' } | Where-Object { $_ }
if (($Installed -contains 'com.retroarch.aarch64') -and -not ($Installed -contains 'com.retroarch.ra32')) {
  $Cabi='arm64-v8a'; $Rpkg='com.retroarch.aarch64'; $Rapk='RetroArch_aarch64.apk'; $Bits=64
  $Rsha='7bd5d208dfe93cc8e2ea6c04608948ce1a045980f160a58ca2d0993aa20ad213'; $Rvc=1763607214
}
if ($Sdk -lt 21) { Say "Android muy viejo (API $Sdk)."; exit 1 }
$focus = Sh "dumpsys window 2>/dev/null | grep -E 'mCurrentFocus|mFocusedApp' | head -3"
if ($focus -match 'com.retroarch|org.ppsspp|com.magneticchen.daijishou') {
  Say 'Hay un juego o el emulador abierto en el TV ahora mismo. Ciérralo y repite la línea.'; exit 1
}

function ApkInstall($f, $p, $nm) {
  if ($Dry -eq 1) { Aviso "(simulación) adb install -r -g $nm"; return $true }
  $out = (A install -r -g $f | Out-String)
  LogQ "install $p : $out"
  if ($out -match 'Success') { return $true }
  if ($out -match 'UPDATE_INCOMPATIBLE|SIGNATURES') { throw 'el TV ya tiene esa app con otra firma (no se desinstala)' }
  if ($out -match 'INSUFFICIENT_STORAGE') { throw 'no hay espacio en el TV' }
  throw $out.Trim()
}

Paso 3 6 'Instalar RetroArch, PPSSPP y Daijishō (oficiales, misma versión que la sala)'
$Dir = Join-Path $HomeDir 'apps'
New-Item -ItemType Directory -Force -Path $Dir | Out-Null
Say "   Descargando RetroArch $RaVer oficial ($Cabi)..."
$rf = Join-Path $Dir $Rapk
if (-not (FetchApk "https://buildbot.libretro.com/stable/$RaVer/android/$Rapk" $Rsha $rf "$RelFb/$Rapk")) { Say 'No se pudo bajar RetroArch oficial (sha256).'; exit 1 }
Bien "RetroArch $RaVer verificado (sha256 $($Rsha.Substring(0,12))…)"
Say "   Descargando PPSSPP $PpVer oficial..."
$pf = Join-Path $Dir "ppsspp-$PpVer.apk"
if (-not (FetchApk "$RelFb/ppsspp-$PpVer.apk" $PpSha $pf "$RelFb/ppsspp.apk")) { Say "No se pudo bajar PPSSPP $PpVer (sha256)."; exit 1 }
Bien "PPSSPP $PpVer verificado (sha256 $($PpSha.Substring(0,12))…)"
Say "   Descargando Daijishō $DjVer oficial..."
$df = Join-Path $Dir "Daijishou-$DjVer.apk"
if (-not (FetchApk $DjUrl $DjSha $df "$RelFb/Daijishou-$DjVer.apk")) { Say 'No se pudo bajar Daijishō oficial (sha256).'; exit 1 }
Bien "Daijishō $DjVer verificado (sha256 $($DjSha.Substring(0,12))…)"

try {
  if ($Installed -contains $Rpkg) {
    $ivc = 0
    $dump = Sh "dumpsys package $Rpkg"
    if ($dump -match 'versionCode=(\d+)') { $ivc = [int]$Matches[1] }
    if ($ivc -gt $Rvc) { Bien "RetroArch del TV es más nuevo ($ivc): no se baja de versión" }
    else { [void](ApkInstall $rf $Rpkg "RetroArch $RaVer"); Bien "RetroArch $RaVer listo" }
  } else { [void](ApkInstall $rf $Rpkg "RetroArch $RaVer"); Bien "RetroArch $RaVer instalado" }
} catch { Say "No se pudo instalar RetroArch: $_"; exit 1 }
try { [void](ApkInstall $pf $PpPkg "PPSSPP $PpVer"); Bien "PPSSPP $PpVer instalado (datos conservados si ya estaba)" } catch { Aviso "PPSSPP: $_" }
try { [void](ApkInstall $df $DjPkg "Daijishō $DjVer"); Bien "Daijishō $DjVer instalado (datos conservados si ya estaba)" } catch { Aviso "Daijishō: $_" }

Paso 4 6 "Descargar los 7 núcleos oficiales de la sala ($Cabi)"
$st = Join-Path $Work 'stage/lukgames'
New-Item -ItemType Directory -Force -Path (Join-Path $st 'cores'), (Join-Path $st 'info') | Out-Null
Copy-Item -Path (Join-Path $Bundle '*') -Destination $st -Recurse -Force
$coreDir = Join-Path $Dir "cores-$Cabi"
New-Item -ItemType Directory -Force -Path $coreDir | Out-Null
$ok = 0
Say '   Descargando núcleos de buildbot.libretro.com...'
foreach ($c in $RaCores) {
  $zip = Join-Path $Dir "tmp-$c.zip"
  $tmp = Join-Path $Dir "tmp-$c"
  $so = Join-Path $coreDir "${c}_libretro_android.so"
  $u = "https://buildbot.libretro.com/nightly/android/latest/$Cabi/${c}_libretro_android.so.zip"
  $got = $false
  if (Dl $u $zip) {
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    Unz $zip $tmp
    $found = Get-ChildItem -Path $tmp -Recurse -Filter '*.so' | Select-Object -First 1
    if ($found) { Copy-Item $found.FullName $so -Force; $got = $true }
    Remove-Item $tmp, $zip -Recurse -Force -ErrorAction SilentlyContinue
  }
  if (-not $got -and (Test-Path $so)) { Aviso "No se pudo bajar $c ahora; se usa el que ya estaba en la computadora"; $got = $true }
  if ($got -and (Test-Path $so)) { Copy-Item $so (Join-Path $st "cores/${c}_libretro_android.so") -Force; $ok++ } else { Aviso "Falta el núcleo $c" }
}
Bien "Núcleos preparados: $ok/7 (FinalBurn Neo, MAME 2003-Plus, FCEUmm, Nestopia, Mupen64Plus-Next, Flycast, Beetle PSX HW)"
$infoZip = Join-Path $Dir 'info.zip'
if ((Dl 'https://buildbot.libretro.com/assets/frontend/info.zip' $infoZip)) {
  Unz $infoZip (Join-Path $st 'info'); Bien 'Fichas de núcleos (info) listas'
} else { Aviso 'No se pudieron bajar las fichas de núcleos (info); RetroArch funciona igual' }

Paso 5 6 'Copiar la configuración de la sala al TV'
if ($Dry -eq 1) { Aviso '(simulación) push configuración y tv-games.sh' }
else {
  $extd = "/storage/emulated/0/Android/data/$Rpkg/files"
  if ((Sh "[ -f $extd/retroarch.cfg ] && echo y") -eq 'y') {
    $bkr = Join-Path $HomeDir "respaldos/retroarch-$($IP.Split(':')[0])-$Ts"
    New-Item -ItemType Directory -Force -Path $bkr | Out-Null
    A exec-out cat "$extd/retroarch.cfg" | Set-Content -Path (Join-Path $bkr 'retroarch.cfg') -Encoding Byte -ErrorAction SilentlyContinue
    Bien "Respaldo de retroarch.cfg: $bkr"
  }
  A shell 'rm -rf /data/local/tmp/lukgames' 2>&1 | Out-Null
  A shell 'mkdir -p /data/local/tmp/lukgames' 2>&1 | Out-Null
  A push $st '/data/local/tmp/lukgames' 2>&1 | Out-Null
  if ((Sh '[ -f /data/local/tmp/lukgames/tv-games.sh ] && echo y') -ne 'y') {
    if ((Sh '[ -f /data/local/tmp/lukgames/lukgames/tv-games.sh ] && echo y') -eq 'y') {
      A shell 'cp -R /data/local/tmp/lukgames/lukgames/* /data/local/tmp/lukgames/ && rm -rf /data/local/tmp/lukgames/lukgames' | Out-Null
    } else {
      A push (Join-Path $st '.') '/data/local/tmp/lukgames' 2>&1 | Out-Null
    }
  }
  if ((Sh '[ -f /data/local/tmp/lukgames/tv-games.sh ] && echo y') -ne 'y') { Say 'tv-games.sh no llegó al TV.'; exit 1 }
  Say '   Aplicando configuración (RetroArch se abre y se cierra solo unas veces para instalar núcleos)...'
  $out = (A shell sh /data/local/tmp/lukgames/tv-games.sh $Rpkg $Sdk $Cabi | Out-String) -replace "`r",''
  LogQ "apply: $out"
  foreach ($line in ($out -split '\n')) {
    if ($line -like 'RA_CORES*') { Bien "Núcleos en RetroArch: $($line.Substring(8).Trim())" }
    elseif ($line -like 'RA_OK*') { Bien 'RetroArch configurado como en la sala' }
    elseif ($line -like 'RA_BIOS*') { Bien "BIOS de PS1 en el TV: $($line.Substring(8).Trim()) (desde la USB, si estaba)" }
    elseif ($line -eq 'PPSSPP_OK') { Bien 'PPSSPP configurado como en la sala (mandos 8BitDo, OpenGL, sin botones táctiles)' }
    elseif ($line -like 'DAI_OK*') { Bien 'Plataformas de Daijishō copiadas a /sdcard/Daijishou/platforms/' }
    elseif ($line -eq 'GAMES_USB none') { Aviso 'No hay una USB con las carpetas NES/N64/PS1/etc. conectada; los juegos siguen en la memoria RETRO GAMES' }
    elseif ($line -like 'GAMES_USB*') { Bien "USB de juegos detectada: $($line.Substring(9).Trim())" }
    elseif ($line -like 'DOCK_ADD*') { Bien 'Daijishō agregado al inicio de Luk Home' }
    elseif ($line -like 'DOCK_OK*') { Bien 'Daijishō ya estaba en el inicio de Luk Home' }
    elseif ($line -eq 'TILE_OK') { Bien 'Ícono Retro games en el dock de Luk Home' }
    elseif ($line -like 'HIDDEN_OK*') { Bien 'RetroArch y PPSSPP escondidos de Luk Home (siguen instalados: Daijishō los usa para jugar)' }
    elseif ($line -like 'GAMES_FAIL*') { Aviso $line }
  }
  if ($out -match 'GAMES_OK') { Bien 'Configuración aplicada' } elseif ($out -match 'GAMES_FAIL') { Aviso "La configuración no terminó bien. Revisa $Log" }
  A shell 'input keyevent KEYCODE_HOME' 2>&1 | Out-Null
}

Paso 6 6 'Resumen'
Say ''
Say 'Listo. En el TV quedaron las mismas apps de videojuegos que en el Cube de la sala:'
Say "  • RetroArch $RaVer ($Bits bits) con 7 núcleos, mandos (8BitDo Pro 2 reservado) y ajustes de la sala"
Say "  • PPSSPP $PpVer (ajustes y controles de la sala)"
Say "  • Daijishō $DjVer (ícono Retro games; si hay Luk Home, va al dock y es la única entrada de juegos: RetroArch y PPSSPP quedan escondidos de Luk Home)"
Say ''
Say 'Lo que NO se copia (va en la memoria USB «RETRO GAMES»):'
Say '  ROMs (NES, N64, MAME, FBNEO, DREAMCAST, PS1) ni BIOS de PS1/Neo Geo.'
Say '  Conecta esa USB (o una con las mismas carpetas) en el TV nuevo.'
Say ''
Say 'Daijishō (primera vez en un TV nuevo):'
Say '  Ajustes > Biblioteca > Importar plataforma, elige los JSON en /sdcard/Daijishou/platforms/'
Say '  y pon la ruta de cada sistema (están en /sdcard/Daijishou/RUTAS.txt).'
Say '  No lo actives como inicio ni su accesibilidad: el inicio es Luk Home.'
Say ''
Say "Registro: $Log"
Remove-Item $Work -Recurse -Force -ErrorAction SilentlyContinue
