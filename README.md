# WhatsApp con llamadas en Linux (vía Waydroid)

WhatsApp Android real corriendo en tu escritorio Linux, vinculado como **dispositivo
acompañante** a tu número — con **llamadas de voz funcionando**, que es lo que
`web.whatsapp.com` no te da.

![estado](https://img.shields.io/badge/voz-funciona-brightgreen) ![estado](https://img.shields.io/badge/v%C3%ADdeo-sin%20c%C3%A1mara-orange)

## Qué funciona y qué no

| | Estado |
|---|---|
| Chats, media, sincronización | ✅ |
| **Llamadas de voz** (entrada y salida) | ✅ audio por PipeWire, mic del laptop |
| Notificaciones | ✅ dentro de la ventana |
| Ventana propia de escritorio (no pantalla Android completa) | ✅ `multi_windows` |
| Portapapeles compartido | ✅ Waydroid ≥ 1.4 en Wayland |
| **Cámara / videollamada con tu imagen** | ❌ el vendor MAINLINE no trae HAL de cámara |
| GAPPS / Play Store | ❌ a propósito, imagen VANILLA |

Probado en: Ubuntu 24.04 (Wayland/GNOME), kernel 6.17, ThinkPad T480s (Intel x86_64),
Waydroid 1.6.2, WhatsApp 2.26.28.77.

## Requisitos

- Sesión **Wayland** (X11 no sirve)
- Kernel con `binder_linux` (Ubuntu 24.04 lo trae)
- CPU x86_64 → se usa **libhoudini** para traducir ARM (en AMD puede funcionar peor; ahí prueba `libndk`)
- ~2 GB de disco, ~1.5 GB de RAM en uso
- Tu **teléfono Android con WhatsApp** y depuración USB — de ahí sale el APK, y con él escaneas el QR

## Instalación

```bash
git clone https://github.com/racoi12/waydroid-whatsapp-linux
cd waydroid-whatsapp-linux
./install.sh
```

Al final, en la ventana de WhatsApp: **⋮ → "Link as companion device"**, y desde el
teléfono **WhatsApp → ⋮ → Dispositivos vinculados → Vincular dispositivo** para escanear.

> ⚠️ **No registres el número directamente en Waydroid.** Eso cerraría la sesión de tu
> teléfono. Solo modo companion.

## Por qué el APK sale del teléfono

`https://www.whatsapp.com/android/current/WhatsApp.apk` devuelve **HTTP 400** desde 2026
(sirve HTML, no APK). En vez de recurrir a una tienda de terceros, el script hace `adb pull`
del APK que Play Store ya instaló en tu teléfono: misma app, firmada por Meta, verificable.

Son **splits** (`base.apk` + `split_config.arm64_v8a.apk` + dpi + idioma), así que hay que
instalarlos juntos con `pm install-create` / `install-write` / `install-commit`.
`waydroid app install` no sirve: solo acepta un APK.

## Problemas que te vas a encontrar

| Síntoma | Causa / arreglo |
|---|---|
| Android arranca sin internet | `ufw` bloquea el puente. `sudo ufw allow in on waydroid0` + las reglas `route` |
| WhatsApp crashea al abrir | libhoudini no instalado, o falta reiniciar `waydroid-container`. Verifica: `sudo waydroid shell -- getprop ro.dalvik.vm.native.bridge` → `libhoudini.so` |
| `adb connect <ip-waydroid>:5555` queda `unauthorized`/`offline` | No pelees con eso: usa `sudo waydroid shell -- pm install-*`. Además el diálogo de autorización ADB se queda pegado encima de todo (se quita reiniciando la sesión) |
| El mic se oye saturadísimo | Baja el volumen de captura del host: `pactl set-source-volume @DEFAULT_SOURCE@ 20%` |
| Sin audio en la llamada | Con la llamada activa, `pactl list sink-inputs \| grep Waydroid` y `pactl list source-outputs \| grep Waydroid`. Si no aparecen, reinicia la sesión de Waydroid |
| Pantalla Android completa que no puedes mover | `waydroid prop set persist.waydroid.multi_windows true` + reiniciar el contenedor |
| La videollamada va sin imagen | Conocido. `persist.waydroid.udev=true` expone `/dev/video*` dentro de Android, pero el HAL de cámara no los usa |

## Desinstalar

Primero desvincula el dispositivo desde el teléfono (Dispositivos vinculados → cerrar sesión).

```bash
sudo waydroid container stop
sudo apt purge -y waydroid
sudo rm -rf /var/lib/waydroid ~/.local/share/waydroid ~/waydroid
```

## Créditos

La traducción ARM la instala [casualsnek/waydroid_script](https://github.com/casualsnek/waydroid_script).

MIT.
