#!/bin/bash
# XuperTV para Fire TV (Vega OS) - instalador todo en uno para Ubuntu.
# Uso (en la Terminal de Ubuntu):
#   bash <(wget -qO- https://nhe29.github.io/xupertv-web/xupertv.sh)
# Hace solo lo que falte y solo te pregunta lo necesario.

set -e
REPO="NHE29/xupertv-vega"
CFG="$HOME/.xupertv"
mkdir -p "$CFG"
preguntar() { read -r -p "$1" RESP < /dev/tty; echo "$RESP"; }
titulo() { echo; echo "==================== $1 ===================="; }
pausa() { read -r -p "$1 (pulsa Enter para seguir) " _ < /dev/tty; }

# ---------- 1. Herramientas (solo la primera vez) ----------
if [ ! -f "$HOME/vega/env" ]; then
  titulo "1/5 Instalando herramientas (solo la primera vez, tarda un rato)"
  sudo apt update
  sudo apt install -y curl jq build-essential lz4 unzip gh
  sudo add-apt-repository -y ppa:deadsnakes/ppa && sudo apt update && \
    sudo apt install -y libpython3.8-dev || echo "AVISO: libpython3.8-dev no se instaló (normalmente no importa)"
  if ! command -v node >/dev/null || [ "$(node -v | cut -d. -f1 | tr -d v)" -lt 18 ]; then
    curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
    sudo apt install -y nodejs
  fi
  export SKIP_VVD_INSTALL=true
  curl -fsSL https://sdk-installer.vega.labcollab.net/get_vvm.sh | bash < /dev/null
else
  titulo "1/5 Herramientas ya instaladas"
fi
command -v gh >/dev/null || sudo apt install -y gh
source "$HOME/vega/env"
vega --version

# ---------- 2. Descargar la última app compilada ----------
titulo "2/5 Descargando la app desde GitHub"
if ! gh auth status >/dev/null 2>&1; then
  echo "Hay que conectar GitHub (solo la primera vez)."
  echo "Copia el código que aparece, pulsa Enter y apruébalo en el navegador."
  gh auth login -h github.com -p https -w < /dev/tty
fi
RUN=$(gh run list -R "$REPO" -w compilar.yml -s success -L 1 --json databaseId -q '.[0].databaseId')
if [ -z "$RUN" ]; then echo "No hay ninguna compilación correcta todavía en GitHub Actions."; exit 1; fi
rm -rf "$CFG/vpkg"
gh run download "$RUN" -R "$REPO" -n xupertv-vpkg -D "$CFG/vpkg"
VPKG=$(find "$CFG/vpkg" -name "*armv7*.vpkg" | head -1)
[ -z "$VPKG" ] && VPKG=$(find "$CFG/vpkg" -name "*.vpkg" | grep -v x86_64 | grep -v aarch64 | head -1)
echo "App: $VPKG"

# ---------- 3. Modo desarrollador ----------
titulo "3/5 Modo desarrollador del Fire TV"
if [ ! -f "$CFG/devmode-ok" ]; then
  R=$(preguntar "¿El Fire TV YA tiene el Modo desarrollador ACTIVADO? (s/n): ")
  if [ "$R" != "s" ] && [ "$R" != "S" ]; then
    echo "Primero inicia sesión con tu cuenta de Amazon Developer (se abre el navegador)."
    vega devmode login
    echo
    echo "Ahora en el Fire TV:"
    echo "  Configuración > Mi Fire TV > Acerca de > (sobre el nombre) pulsa OK 7 veces"
    echo "  Atrás > Opciones para desarrolladores > Modo desarrollador > Continuar"
    CODE=$(preguntar "Escribe el código de 6 caracteres que sale en la tele: ")
    vega devmode enable-device --code "$CODE" < /dev/tty
    echo
    echo "El Fire TV se reinicia. Cuando vuelva a encender:"
    echo "  Opciones para desarrolladores > Connection Mode > TCP/IP (puerto 5555)"
    pausa "Cuando el Fire TV se haya reiniciado en modo TCP/IP"
  fi
  touch "$CFG/devmode-ok"
fi

# ---------- 4. Conectar por WiFi ----------
titulo "4/5 Conectando por WiFi"
IP=$(cat "$CFG/ip" 2>/dev/null || true)
if [ -n "$IP" ]; then
  R=$(preguntar "¿La IP del Fire TV sigue siendo $IP? (Enter = sí, o escribe la nueva): ")
  [ -n "$R" ] && IP="$R"
else
  echo "La IP está en el Fire TV: Configuración > Mi Fire TV > Acerca de > Red"
  IP=$(preguntar "IP del Fire TV (ej. 192.168.1.50): ")
fi
echo "$IP" > "$CFG/ip"
vega exec vda connect "$IP:5555"
export VEGA_SERIAL="$IP:5555"
vega exec vda devices

# ---------- 5. Instalar y abrir ----------
titulo "5/5 Instalando y abriendo XuperTV"
vega device install-app --packagePath "$VPKG"
APP=$(vega device installed-apps | grep -o 'com\.xupertv\.shell[^ ]*' | head -1)
if [ -n "$APP" ]; then
  vega device launch-app --appName "$APP"
  echo
  echo "LISTO. Mira la tele: debe verse el canal de prueba."
else
  echo "Instalada, pero no encontré su nombre. Apps instaladas:"
  vega device installed-apps
fi
