# Luk Games — videojuegos de la sala

Instala en cualquier **Fire TV** (Fire OS 6, 7 u 8) o **Google TV / onn** las mismas apps de videojuegos que tiene el Fire TV Cube de la sala, con la misma configuración:

- **RetroArch** 1.22.2 (32 bits en Fire TV, 64 bits en onn si corresponde)
- **PPSSPP** 1.20.4
- **Daijishō** 1.5.0 (el menú «Retro games»)

Núcleos de RetroArch, tal como en la sala: FinalBurn Neo, MAME 2003-Plus, FCEUmm, Nestopia, Mupen64Plus-Next, Flycast y Beetle PSX HW. Mandos autoconfigurados, con el **8BitDo Pro 2** reservado como jugador 1.

**No incluye ROMs ni BIOS.** Los juegos van en la memoria USB «RETRO GAMES» (o una con las mismas carpetas). El instalador no publica ni copia partidas.

Hay dos formas de instalarlo: este instalador **solo** (las apps de juegos) o la opción **dentro de Luk Home**.

---

## 1. Solo videojuegos (este repositorio)

En el TV: mismo Wi-Fi que la computadora, **Depuración ADB** (o depuración USB) activada, y pulsa **Permitir** si aparece el aviso.

### Mac (Terminal)

```bash
curl -fsSL https://raw.githubusercontent.com/coplic/luk-games-installer/main/install.sh | bash -s -- 192.168.0.x
```

Simulación (no instala nada):

```bash
curl -fsSL https://raw.githubusercontent.com/coplic/luk-games-installer/main/install.sh | bash -s -- 192.168.0.x --simular
```

### Windows (PowerShell)

```powershell
$IP='192.168.0.x'; [Net.ServicePointManager]::SecurityProtocol='Tls12'; irm https://raw.githubusercontent.com/coplic/luk-games-installer/main/install.ps1 | iex
```

Simulación: añade `$DRYRUN=1;` antes de `irm`.

Si Luk Home ya está en ese TV, Daijishō se agrega solo al inicio (dock) con el ícono **Retro games**, sin quitar las demás apps.
Daijishō es la **única entrada de juegos**: RetroArch y PPSSPP quedan instalados (Daijishō los usa para lanzar los juegos) pero se quitan del dock y se **esconden de Luk Home** (`files/hidden.txt`), como en el Cube de la sala. Si Luk Home no está en el TV, no se esconde nada.

---

## 2. Junto con Luk Home

Usa el instalador de [coplic/luk-home-installer](https://github.com/coplic/luk-home-installer) y añade `--juegos` (o `--retroarch`, es lo mismo) / en Windows `$JUEGOS=1` o `$RETROARCH=1`. Instala Luk Home y, además, este mismo paquete de videojuegos (Daijishō queda en el dock).

### Mac (Terminal)

```bash
curl -fsSL https://raw.githubusercontent.com/coplic/luk-home-installer/main/install.sh | bash -s -- 192.168.0.x XXXX todos auto --juegos
```

Cambia `XXXX` por el PIN. Puedes combinarlo con temas, `--estilo=colores`, `--bloquear-botones` y `--kodi` como en el README de Luk Home.

### Windows (PowerShell)

```powershell
$IP='192.168.0.x'; $PIN='XXXX'; $THEME='todos'; $CIUDAD='auto'; $JUEGOS=1; [Net.ServicePointManager]::SecurityProtocol='Tls12'; irm https://raw.githubusercontent.com/coplic/luk-home-installer/main/install.ps1 | iex
```

`$RETROARCH=1` hace exactamente lo mismo que `$JUEGOS=1`.

---

## La memoria USB «RETRO GAMES»

En la sala los juegos están en una USB de 256 GB etiquetada **RETRO GAMES**, no en el almacenamiento interno. El instalador **no** sube esas ROMs (ni las BIOS).

Carpetas de esa USB:

| Carpeta en la USB | Sistema | Núcleo / app |
| --- | --- | --- |
| `NES` | Nintendo NES | FCEUmm (alternativa: Nestopia) |
| `N64` | Nintendo 64 | Mupen64Plus-Next |
| `MAME` | Arcade MAME | MAME 2003-Plus |
| `FBNEO` | Arcade / Neo Geo | FinalBurn Neo |
| `DREAMCAST` | Dreamcast | Flycast |
| `PS1` | PlayStation | Beetle PSX HW |
| `_BIOS/PS1/LISTOS-PARA-EL-EMULADOR` | BIOS de PS1 | `scph5500.bin`, `scph5501.bin`, `scph5502.bin` |

Si conectas esa USB (o una con las mismas carpetas) **mientras** corres el instalador, copia las BIOS de PS1 a `/sdcard/RetroArch/system/` solo si aún no están. Las ROMs se leen directo de la USB; no hace falta copiarlas al TV.

En un TV nuevo, **Daijishō** necesita un paso la primera vez (su base privada no se puede copiar sin root):

1. Abre Daijishō.
2. **Ajustes > Biblioteca > Importar plataforma** y elige los JSON de `/sdcard/Daijishou/platforms/`.
3. En cada plataforma pon la ruta de sincronización (NES, N64, etc.). Las rutas exactas quedan en `/sdcard/Daijishou/RUTAS.txt`.
4. **No** lo actives como inicio ni su accesibilidad: el inicio es Luk Home.

PPSSPP usa `/sdcard/PSP/GAME` (en la USB actual de la sala no hay carpeta PSP).

---

## Qué se instala y qué no

- APKs oficiales con sha256 fijo: RetroArch de [buildbot.libretro.com](https://buildbot.libretro.com) (la misma build 1.22.2 que la sala), PPSSPP 1.20.4 y Daijishō 1.5.0 de [TapiocaFox/Daijishou](https://github.com/TapiocaFox/Daijishou/releases/tag/v1.5.0).
- Si la app ya está, se actualiza con `adb install -r` **sin borrar datos**. Si la firma no coincide, no se desinstala.
- Se conservan partidas, estados y BIOS que el TV ya tenga. Se hace un respaldo de `retroarch.cfg` en `~/.luk-games/respaldos/` (o `%USERPROFILE%\.luk-games\respaldos\`).
- Perfiles de mandos oficiales (libretro) + reserva del 8BitDo Pro 2 y `menu_swap_ok_cancel_buttons` como en la sala.
- Si alguien está jugando, el instalador se detiene y no toca nada.
- No activa Daijishō como launcher ni su servicio de accesibilidad.

## SHA256 de los APKs

```
RetroArch_ra32.apk      9e964f53089a302401a6d5b1451d7ce5539f39b85eb0a305d8d77e6edcbf803f
RetroArch_aarch64.apk   7bd5d208dfe93cc8e2ea6c04608948ce1a045980f160a58ca2d0993aa20ad213
ppsspp-1.20.4.apk       dd702a31270ecd68db37afee311d6efe08b1d4da9601d2750ce1a73bbd316c3f
Daijishou-1.5.0.apk     c09989b5d938f41cc1d53d2f38fa3b1261a40bc4d8dcf8367cce83353457df51
```

## Cambios

### 2026-11-27a

Primera versión pública: apps y configuración actuales del Fire TV Cube de la sala (inspección de solo lectura). Independiente (Mac y Windows) y opción `--juegos` / `$JUEGOS=1` en Luk Home.
