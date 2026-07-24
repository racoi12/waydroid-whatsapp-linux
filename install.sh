#!/usr/bin/env bash
# WhatsApp con llamadas en Linux vía Waydroid.
# Uso: ./install.sh   (necesita sudo y un teléfono Android con WhatsApp + depuración USB)
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
say() { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
die() { printf '\n\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

[ "$XDG_SESSION_TYPE" = wayland ] || die "Waydroid necesita una sesión Wayland (la tuya es '$XDG_SESSION_TYPE')."
command -v adb >/dev/null || die "Falta adb: sudo apt install adb"

say "1/6 Instalando Waydroid"
if ! command -v waydroid >/dev/null; then
  curl -s https://repo.waydro.id | sudo bash
  sudo apt install -y waydroid
fi

say "2/6 Inicializando imagen VANILLA (sin GAPPS, ~1 GB)"
[ -d /var/lib/waydroid/images ] || sudo waydroid init
sudo systemctl enable --now waydroid-container
waydroid session start >/dev/null 2>&1 &
until waydroid status 2>/dev/null | grep -q 'IP address:\s*[0-9]'; do sleep 3; done

# ufw bloquea el puente de Waydroid: sin esto Android arranca sin internet.
if sudo ufw status 2>/dev/null | grep -q '^Status: active'; then
  say "Abriendo waydroid0 en ufw"
  sudo ufw allow in on waydroid0
  sudo ufw route allow in on waydroid0
  sudo ufw route allow out on waydroid0
fi
sudo waydroid shell -- ping -c2 -W3 google.com >/dev/null 2>&1 || die "Android sin internet. Revisa firewall/dnsmasq."

say "3/6 Traducción ARM (libhoudini) — el APK de WhatsApp solo trae libs ARM"
if [ "$(sudo waydroid shell -- getprop ro.dalvik.vm.native.bridge 2>/dev/null | tr -d '\r')" != "libhoudini.so" ]; then
  sudo apt install -y python3-venv git lzip
  [ -d "$DIR/waydroid_script" ] || git clone https://github.com/casualsnek/waydroid_script "$DIR/waydroid_script"
  cd "$DIR/waydroid_script"
  python3 -m venv venv && venv/bin/pip install -q -r requirements.txt
  sudo venv/bin/python3 main.py install libhoudini
  cd "$DIR"
fi

say "4/6 Extrayendo el APK oficial de tu teléfono"
# whatsapp.com/android/current/WhatsApp.apk devuelve HTTP 400 desde 2026; el APK
# instalado por Play Store es la misma app firmada por Meta y son splits (base + abi + dpi).
echo "Conecta el teléfono por USB con depuración USB activada y acepta el diálogo."
until adb devices | grep -qw device; do sleep 3; done
mkdir -p "$DIR/apk"
PATHS=$(adb shell pm path com.whatsapp | sed 's|package:||' | tr -d '\r')
[ -n "$PATHS" ] || die "WhatsApp no está instalado en el teléfono."
SPLITS=()
for p in $PATHS; do
  n=$(basename "$p")
  adb pull "$p" "$DIR/apk/$n" >/dev/null
  SPLITS+=("$n")
done
echo "Obtenidos: ${SPLITS[*]}"

say "5/6 Instalando WhatsApp en Waydroid"
# adb sobre TCP contra Waydroid queda 'unauthorized'; pm install-* vía waydroid shell no.
WD=/sdcard/Download
sudo mkdir -p /var/lib/waydroid/data/media/0/Download
for n in "${SPLITS[@]}"; do sudo cp "$DIR/apk/$n" "/var/lib/waydroid/data/media/0/Download/$n"; done
S=$(sudo waydroid shell -- pm install-create -r 2>&1 | grep -o '\[[0-9]*\]' | tr -d '[]')
for n in "${SPLITS[@]}"; do
  sudo waydroid shell -- pm install-write -S "$(stat -c %s "$DIR/apk/$n")" "$S" "${n%.apk}" "$WD/$n" >/dev/null
done
sudo waydroid shell -- pm install-commit "$S"
for p in RECORD_AUDIO CAMERA POST_NOTIFICATIONS READ_CONTACTS; do
  sudo waydroid shell -- pm grant com.whatsapp "android.permission.$p" 2>/dev/null || true
done

say "6/6 Ventana propia en vez de pantalla Android completa"
waydroid prop set persist.waydroid.multi_windows true
waydroid session stop || true
sudo systemctl restart waydroid-container
sleep 5
waydroid session start >/dev/null 2>&1 &
until waydroid status 2>/dev/null | grep -q 'Session:\s*RUNNING'; do sleep 3; done
sleep 20
waydroid app launch com.whatsapp

cat <<'EOF'

Listo. En la ventana de WhatsApp:
  ⋮ → "Link as companion device" → escanea el QR desde tu teléfono
      (WhatsApp → ⋮ → Dispositivos vinculados → Vincular dispositivo)

NO registres el número directamente: eso desconectaría tu teléfono.
EOF
