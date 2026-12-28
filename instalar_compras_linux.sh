#!/usr/bin/env bash
# ==============================================================================
# Script: instalar_compras_linux.sh
# Descripción: Instalador universal, desatendido e idempotente de COMPRAS HSB
#              (Microsoft FoxPro 2.6 16-bit, ANIO20..ANIO26 x 3 fondos) para
#              cualquier estación Linux Mint (20.x / 21.x / 22.x) o Ubuntu/Debian
#              x86_64, tanto local como remotamente por SSH.
#
# Qué automatiza sin modificar nada en el servidor remoto:
#  1. Pre-chequeo de kernel (SMB1) y conectividad TCP contra //10.0.0.221/f.
#  2. Habilitación de i386 e instalación de Wine 32-bit, cifs-utils, zenity y xvfb.
#  3. Automontaje SMB1 resiliente (vers=1.0 + x-systemd.automount + soft) en /mnt/bernardo1.
#  4. Instalación de las fuentes Windows desde //10.0.0.221/f/SISTEMAS/Fuentes
#     en el sistema (/usr/local/share/fonts/hsb-windows) y en Wine.
#  5. Aprovisionamiento headless (xvfb-run) de prefijo Wine 32-bit aislado
#     (~/.wine-compras16) para todos los usuarios locales (o --user <usuario>).
#  6. Lanzador /usr/local/bin/compras-hsb con selector gráfico de Año y Fondo
#     + accesos directos en Menú de Aplicaciones, Escritorio y Nemo.
#
# Uso:
#   Local:  sudo bash instalar_compras_linux.sh [--user usuario_opcional]
#   Remoto: sshpass -p '<CLAVE>' ssh <ADMIN>@<IP> "cat > /tmp/inst_compras.sh && echo '<CLAVE>' | sudo -S bash /tmp/inst_compras.sh && rm -f /tmp/inst_compras.sh" < instalar_compras_linux.sh
# ==============================================================================

set -euo pipefail

SMB_SERVER="${SMB_SERVER:-10.0.0.221}"
SMB_SHARE="${SMB_SHARE:-f}"
SMB_DOMAIN="${SMB_DOMAIN:-sanbernardo}"
SMB_USER="${SMB_USER:-administrador}"
SMB_PASS="${SMB_PASS:-administrattor1.}"
MOUNT_POINT="${MOUNT_POINT:-/mnt/bernardo1}"

TARGET_USER=""
while [ $# -gt 0 ]; do
    case "$1" in
        --user|-u)
            TARGET_USER="${2:-}"
            shift 2
            ;;
        *)
            echo "[ERROR] Argumento desconocido: $1 (uso: sudo $0 [--user <usuario>])" >&2
            exit 1
            ;;
    esac
done

if [ "$(id -u)" -ne 0 ]; then
    echo "[ERROR] Este script debe ejecutarse como root (con sudo)." >&2
    exit 1
fi

ARCH="$(dpkg --print-architecture)"
if [ "$ARCH" != "amd64" ]; then
    echo "[ERROR] Arquitectura no soportada ($ARCH). Se requiere x86_64 (amd64)." >&2
    exit 1
fi

echo "=================================================================="
echo "   Instalador Universal de COMPRAS HSB para Linux Mint / Ubuntu   "
echo "=================================================================="

# 1. Validaciones tempranas
echo "[1/6] Verificando soporte de kernel y conectividad a ${SMB_SERVER}:445..."
KCONF="/boot/config-$(uname -r)"
if [ -f "$KCONF" ] && ! grep -q "CONFIG_CIFS_ALLOW_INSECURE_LEGACY=y" "$KCONF"; then
    echo "[ERROR] El kernel actual ($(uname -r)) no tiene CONFIG_CIFS_ALLOW_INSECURE_LEGACY=y para SMB1." >&2
    exit 1
fi

if ! timeout 4 bash -c "</dev/tcp/${SMB_SERVER}/445" 2>/dev/null; then
    echo "[ERROR] No hay conexión TCP con el servidor ${SMB_SERVER}:445." >&2
    exit 1
fi
echo "      -> Conectividad OK."

# 2. Paquetes APT
echo "[2/6] Habilitando i386 e instalando Wine 32-bit, cifs-utils, zenity y xvfb..."
if ! dpkg --print-foreign-architectures | grep -qx "i386"; then
    dpkg --add-architecture i386
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq \
    cifs-utils \
    keyutils \
    wine \
    wine32:i386 \
    zenity \
    xvfb \
    fontconfig

# 3. Automontaje SMB1 resiliente
echo "[3/6] Configurando automontaje SMB1 resiliente en ${MOUNT_POINT}..."
mkdir -p "$MOUNT_POINT"

CREDS_FILE="/etc/cifs-bernardo1.creds"
cat > "$CREDS_FILE" << EOF
username=${SMB_USER}
password=${SMB_PASS}
domain=${SMB_DOMAIN}
EOF
chown root:root "$CREDS_FILE"
chmod 600 "$CREDS_FILE"

if [ ! -f /etc/fstab.bak.compras ]; then
    cp -a /etc/fstab /etc/fstab.bak.compras
fi

sed -i "\|[[:space:]]${MOUNT_POINT}[[:space:]]|d" /etc/fstab
echo "//${SMB_SERVER}/${SMB_SHARE} ${MOUNT_POINT} cifs vers=1.0,credentials=${CREDS_FILE},gid=100,file_mode=0666,dir_mode=0777,iocharset=utf8,noperm,cache=none,_netdev,soft,noauto,x-systemd.automount,x-systemd.mount-timeout=10 0 0" >> /etc/fstab

UNIT_ESCAPED="$(systemd-escape -p --suffix=automount "$MOUNT_POINT")"
systemctl daemon-reload
systemctl restart remote-fs.target || true
systemctl start "$UNIT_ESCAPED" || mount "$MOUNT_POINT"

if [ ! -d "${MOUNT_POINT}/SISTEMAS/COMPRAS/ANIO26/FDOARAN" ]; then
    echo "[ERROR] No se encontró ${MOUNT_POINT}/SISTEMAS/COMPRAS/ANIO26/FDOARAN." >&2
    exit 1
fi
echo "      -> Recurso //${SMB_SERVER}/${SMB_SHARE} activo."

# 4. Fuentes de Windows desde //10.0.0.221/f/SISTEMAS/Fuentes
echo "[4/6] Instalando fuentes de Windows en /usr/local/share/fonts/hsb-windows..."
mkdir -p /usr/local/share/fonts/hsb-windows
FONT_SRC="$(find "${MOUNT_POINT}/SISTEMAS" -maxdepth 1 -iname "fuentes" -type d | head -n 1 || true)"
if [ -n "$FONT_SRC" ]; then
    find "$FONT_SRC" -maxdepth 2 -type f \( -iname "*.ttf" -o -iname "*.otf" -o -iname "*.fon" -o -iname "*.ttc" \) -exec cp -f {} /usr/local/share/fonts/hsb-windows/ \;
    chmod 644 /usr/local/share/fonts/hsb-windows/* 2>/dev/null || true
    fc-cache -f /usr/local/share/fonts/hsb-windows
    echo "      -> Fuentes instaladas: $(ls -1 /usr/local/share/fonts/hsb-windows | wc -l)"
else
    echo "      -> [AVISO] No se encontró carpeta Fuentes en ${MOUNT_POINT}/SISTEMAS."
fi

# 5. Aprovisionador por usuario + Lanzador /usr/local/bin/compras-hsb
echo "[5/6] Instalando aprovisionador de prefijo ~/.wine-compras16 y lanzador compras-hsb..."
mkdir -p /usr/local/share/compras-hsb

cat > /usr/local/share/compras-hsb/provision_prefix.sh << EOF
#!/usr/bin/env bash
set -euo pipefail

MOUNT_POINT="${MOUNT_POINT}"
export WINEARCH=win32
export WINEPREFIX="\$HOME/.wine-compras16"
export WINEDLLOVERRIDES="mscoree,mshtml="
export WINEDEBUG=-all

run_wine_setup() {
    if [ -n "\${DISPLAY:-}" ] && xset q >/dev/null 2>&1; then
        "\$@"
    else
        xvfb-run -a "\$@"
    fi
}

mkdir -p "\$WINEPREFIX"
cd "\$HOME"
run_wine_setup wineboot -u

mkdir -p "\$WINEPREFIX/dosdevices/unc/bernardo1"
ln -sfn "\$MOUNT_POINT" "\$WINEPREFIX/dosdevices/f:"
ln -sfn "\$MOUNT_POINT" "\$WINEPREFIX/dosdevices/unc/bernardo1/f"
mkdir -p "\$WINEPREFIX/drive_c/windows/temp"

if [ -d /usr/local/share/fonts/hsb-windows ]; then
    mkdir -p "\$WINEPREFIX/drive_c/windows/Fonts"
    cp -f /usr/local/share/fonts/hsb-windows/* "\$WINEPREFIX/drive_c/windows/Fonts/" 2>/dev/null || true
fi

touch "\$WINEPREFIX/.compras_provisioned_v1"
wineserver -w || true
EOF
chmod 755 /usr/local/share/compras-hsb/provision_prefix.sh

cat > /usr/local/bin/compras-hsb << EOF
#!/usr/bin/env bash
set -u

MOUNT_POINT="${MOUNT_POINT}"
BASE_DIR="\${MOUNT_POINT}/SISTEMAS/COMPRAS"
export WINEARCH=win32
export WINEPREFIX="\$HOME/.wine-compras16"
export WINEDLLOVERRIDES="mscoree,mshtml="
export WINEDEBUG=-all

ls "\$BASE_DIR" >/dev/null 2>&1 || true
if [ ! -d "\$BASE_DIR" ]; then
    zenity --error --title="Compras HSB" --text="No se puede acceder a \$BASE_DIR.\nVerifique la conexión a la red del hospital."
    exit 1
fi

if [ ! -f "\$WINEPREFIX/.compras_provisioned_v1" ]; then
    /usr/local/share/compras-hsb/provision_prefix.sh
fi

ANIO=\$(zenity --list \
    --title="Compras HSB — Seleccionar Año" \
    --text="Seleccione el año contable:" \
    --radiolist \
    --column="Sel" --column="Año" \
    TRUE  "ANIO26" \
    FALSE "ANIO25" \
    FALSE "ANIO24" \
    FALSE "ANIO23" \
    FALSE "ANIO22" \
    FALSE "ANIO21" \
    FALSE "ANIO20" \
    --height=310 --width=320) || exit 0

FONDO_SEL=\$(zenity --list \
    --title="Compras HSB (\$ANIO) — Seleccionar Fondo" \
    --text="Seleccione el fondo a abrir:" \
    --radiolist \
    --column="Sel" --column="Carpeta" --column="Descripción" \
    TRUE  "FDOARAN" "Fondo Arancelamiento" \
    FALSE "FDOEPRE" "Fondo Presupuestario" \
    FALSE "FDOPERM" "Fondo Permanente" \
    --hide-column=2 \
    --height=240 --width=380) || exit 0

TARGET_DIR="\${BASE_DIR}/\${ANIO}/\${FONDO_SEL}"
if [ ! -f "\${TARGET_DIR}/RR.EXE" ]; then
    zenity --error --title="Compras HSB" --text="No se encontró RR.EXE en:\n\${TARGET_DIR}"
    exit 1
fi

cd "\$TARGET_DIR" || exit 1
export LC_ALL=C
export LANG=C
exec wine explorer /desktop=ComprasHSB,1280x720 RR.EXE
EOF
chmod 755 /usr/local/bin/compras-hsb

cat > /usr/share/applications/compras-hsb.desktop << 'EOF'
[Desktop Entry]
Version=1.0
Type=Application
Name=COMPRAS HSB
Name[es_AR]=COMPRAS HSB
Comment=Sistema de Compras HSB (FoxPro 2.6 - ANIO20..26)
Exec=/usr/local/bin/compras-hsb
Icon=applications-office
Terminal=false
Categories=Office;
EOF
chmod 644 /usr/share/applications/compras-hsb.desktop

# 6. Aprovisionar usuarios locales y accesos directos
echo "[6/6] Aprovisionando usuarios locales y accesos directos..."
USERS=()
while IFS=: read -r username _ uid _ _ homedir _; do
    if [ "$uid" -ge 1000 ] && [ "$uid" -le 60000 ] && [ -d "$homedir" ]; then
        if [ -z "$TARGET_USER" ] || [ "$username" = "$TARGET_USER" ]; then
            USERS+=("$username:$homedir")
        fi
    fi
done < /etc/passwd

for entry in "${USERS[@]}"; do
    u="${entry%%:*}"
    h="${entry##*:}"
    g="$(id -gn "$u")"
    echo "      -> Configurando usuario: $u ($h)..."

    sudo -u "$u" env HOME="$h" /usr/local/share/compras-hsb/provision_prefix.sh

    DESK_DIR=""
    [ -d "$h/Escritorio" ] && DESK_DIR="$h/Escritorio"
    [ -z "$DESK_DIR" ] && [ -d "$h/Desktop" ] && DESK_DIR="$h/Desktop"

    if [ -n "$DESK_DIR" ]; then
        cp -f /usr/share/applications/compras-hsb.desktop "$DESK_DIR/COMPRAS HSB.desktop"
        chown "$u:$g" "$DESK_DIR/COMPRAS HSB.desktop"
        chmod 755 "$DESK_DIR/COMPRAS HSB.desktop"
    fi

    mkdir -p "$h/.config/gtk-3.0"
    touch "$h/.config/gtk-3.0/bookmarks"
    sed -i "\|file://${MOUNT_POINT}|d" "$h/.config/gtk-3.0/bookmarks"
    echo "file://${MOUNT_POINT} bernardo1%20(10.0.0.221-F)" >> "$h/.config/gtk-3.0/bookmarks"
    chown -R "$u:$g" "$h/.config/gtk-3.0"
done

echo "=================================================================="
echo "[EXITO] COMPRAS HSB instalado y verificado correctamente."
echo "        - Lanzador: /usr/local/bin/compras-hsb ('COMPRAS HSB' en Menú y Escritorio)"
echo "        - Recurso SMB1: ${MOUNT_POINT} (//${SMB_SERVER}/${SMB_SHARE})"
echo "=================================================================="
