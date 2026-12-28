#!/usr/bin/env bash
# ==============================================================================
# Script: instalar_sicdoc_linux.sh
# Descripción: Instalador universal, desatendido e idempotente de SICDoc HSB
#              (GeneXus 8 + Visual FoxPro 8) para cualquier estación Linux Mint
#              (20.x / 21.x / 22.x) o Ubuntu/Debian x86_64, tanto local como por SSH.
#
# Qué automatiza de punta a punta:
#  1. Pre-chequeo de red contra //10.0.0.221/f (SMB1 Win2003) y 10.0.0.219:1433 (SQL Server).
#  2. Habilitación de arquitectura i386 e instalación de dependencias APT (Wine 32-bit,
#     unixODBC, FreeTDS i386/amd64, cifs-utils, gcc-multilib, xvfb).
#  3. Automontaje resiliente SMB1 (vers=1.0 + x-systemd.automount + soft) en /mnt/bernardo1
#     para que jamás bloquee el arranque fuera de red ni cuelgue Nemo.
#  4. Perfil GnuTLS dedicado (/etc/sicdoc-gnutls.conf) para handshake TLS 1.0 limpio
#     contra SQL Server 2008 R2 RTM (10.0.0.219) habilitando TDS 7.3 + MARS.
#  5. Configuración no destructiva de /etc/odbcinst.ini y /etc/odbc.ini (WINDOWS-1252)
#     y compilación del shim i386/amd64 libodbc_gx8.so (resuelve el error
#     "[FreeTDS][SQL Server]Invalid option" de atributos propietarios 1200..1300).
#  6. Aprovisionamiento headless (vía xvfb-run, sin requerir sesión gráfica activa)
#     de un prefijo Wine 32-bit aislado (~/.wine-sicdoc) para todos los usuarios
#     del equipo (o --user <usuario>), con auto-aprovisionamiento para usuarios futuros.
#  7. Creación de accesos en Menú de Aplicaciones, Escritorio y Nemo + test real SQL/MARS.
#
# Uso:
#   Local:  sudo bash instalar_sicdoc_linux.sh [--user usuario_opcional]
#   Remoto: sshpass -p '<CLAVE>' ssh <ADMIN>@<IP> "cat > /tmp/inst_sicdoc.sh && echo '<CLAVE>' | sudo -S bash /tmp/inst_sicdoc.sh && rm -f /tmp/inst_sicdoc.sh" < instalar_sicdoc_linux.sh
# ==============================================================================

set -euo pipefail

# Parámetros de infraestructura HSB (sobreescribibles por variables de entorno)
SMB_SERVER="${SMB_SERVER:-10.0.0.221}"
SMB_SHARE="${SMB_SHARE:-f}"
SMB_DOMAIN="${SMB_DOMAIN:-sanbernardo}"
SMB_USER="${SMB_USER:-administrador}"
SMB_PASS="${SMB_PASS:-administrattor1.}"
MOUNT_POINT="${MOUNT_POINT:-/mnt/bernardo1}"

SQL_SERVER="${SQL_SERVER:-10.0.0.219}"
SQL_PORT="${SQL_PORT:-1433}"
SQL_DB="${SQL_DB:-NSICDoc}"
SQL_USER="${SQL_USER:-rafael}"
SQL_PASS="${SQL_PASS:-rr}"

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
echo "   Instalador Universal de SICDoc HSB para Linux Mint / Ubuntu    "
echo "=================================================================="

# ------------------------------------------------------------------------------
# 1. Validaciones tempranas (Fail-Fast)
# ------------------------------------------------------------------------------
echo "[1/7] Verificando soporte de kernel y conectividad a servidores HSB..."

KCONF="/boot/config-$(uname -r)"
if [ -f "$KCONF" ] && ! grep -q "CONFIG_CIFS_ALLOW_INSECURE_LEGACY=y" "$KCONF"; then
    echo "[ERROR] El kernel actual ($(uname -r)) no tiene CONFIG_CIFS_ALLOW_INSECURE_LEGACY=y para SMB1 (Windows 2003)." >&2
    exit 1
fi

if ! timeout 4 bash -c "</dev/tcp/${SMB_SERVER}/445" 2>/dev/null; then
    echo "[ERROR] No hay conexión TCP con el servidor de archivos ${SMB_SERVER}:445." >&2
    exit 1
fi

if ! timeout 4 bash -c "</dev/tcp/${SQL_SERVER}/${SQL_PORT}" 2>/dev/null; then
    echo "[ERROR] No hay conexión TCP con SQL Server ${SQL_SERVER}:${SQL_PORT}." >&2
    exit 1
fi
echo "      -> Conectividad OK (${SMB_SERVER}:445 y ${SQL_SERVER}:${SQL_PORT})."

# ------------------------------------------------------------------------------
# 2. Arquitectura i386 y paquetes APT (compatible con Mint 20, 21 y 22+)
# ------------------------------------------------------------------------------
echo "[2/7] Habilitando multiarquitectura i386 e instalando dependencias..."
if ! dpkg --print-foreign-architectures | grep -qx "i386"; then
    dpkg --add-architecture i386
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq

if apt-cache show libgnutls30t64:i386 >/dev/null 2>&1; then
    GNUTLS_I386_PKG="libgnutls30t64:i386"
else
    GNUTLS_I386_PKG="libgnutls30:i386"
fi

apt-get install -y -qq \
    cifs-utils \
    keyutils \
    wine \
    wine32:i386 \
    "$GNUTLS_I386_PKG" \
    winetricks \
    unixodbc \
    odbcinst \
    tdsodbc \
    tdsodbc:i386 \
    freetds-bin \
    cabextract \
    gcc \
    gcc-multilib \
    xvfb \
    python3

# ------------------------------------------------------------------------------
# 3. Montaje resiliente SMB1 (//10.0.0.221/f -> /mnt/bernardo1)
# ------------------------------------------------------------------------------
echo "[3/7] Configurando automontaje SMB1 resiliente en ${MOUNT_POINT}..."
mkdir -p "$MOUNT_POINT"

CREDS_FILE="/etc/cifs-bernardo1.creds"
cat > "$CREDS_FILE" << EOF
username=${SMB_USER}
password=${SMB_PASS}
domain=${SMB_DOMAIN}
EOF
chown root:root "$CREDS_FILE"
chmod 600 "$CREDS_FILE"

if [ ! -f /etc/fstab.bak.sicdoc ]; then
    cp -a /etc/fstab /etc/fstab.bak.sicdoc
fi

# Actualizar solo la línea de MOUNT_POINT sin tocar otros montajes existentes
sed -i "\|[[:space:]]${MOUNT_POINT}[[:space:]]|d" /etc/fstab
echo "//${SMB_SERVER}/${SMB_SHARE} ${MOUNT_POINT} cifs vers=1.0,credentials=${CREDS_FILE},gid=100,file_mode=0666,dir_mode=0777,iocharset=utf8,noperm,cache=none,_netdev,soft,noauto,x-systemd.automount,x-systemd.mount-timeout=10 0 0" >> /etc/fstab

UNIT_ESCAPED="$(systemd-escape -p --suffix=automount "$MOUNT_POINT")"
systemctl daemon-reload
systemctl restart remote-fs.target || true
systemctl start "$UNIT_ESCAPED" || mount "$MOUNT_POINT"

MSI_HOST_PATH="${MOUNT_POINT}/SISTEMAS/INSTALADORES GX8/SICDoc/Build1/Setup.msi"
NEW_DIR_HOST="${MOUNT_POINT}/SISTEMAS/New_SiCDoc"
if [ ! -f "$MSI_HOST_PATH" ] || [ ! -f "${NEW_DIR_HOST}/uSICDOC_NEW_Web.EXE" ]; then
    echo "[ERROR] No se encontraron los instaladores de SICDoc en ${MOUNT_POINT}/SISTEMAS." >&2
    exit 1
fi
echo "      -> Recurso //${SMB_SERVER}/${SMB_SHARE} activo y verificado en ${MOUNT_POINT}."

# ------------------------------------------------------------------------------
# 4. Perfil GnuTLS TLS 1.0 + ODBC Multiarch + Shim libodbc_gx8.so
# ------------------------------------------------------------------------------
echo "[4/7] Configurando GnuTLS TLS 1.0, FreeTDS 7.3 (MARS) y compilando shim libodbc_gx8.so..."

cat > /etc/sicdoc-gnutls.conf << 'EOF'
[priorities]
SYSTEM = NORMAL:-VERS-ALL:+VERS-TLS1.0:+3DES-CBC:+ARCFOUR-128:+SHA1:+RSA:%COMPAT:%NO_EXTENSIONS:%UNSAFE_RENEGOTIATION

[overrides]
default-priority-string = NORMAL:-VERS-ALL:+VERS-TLS1.0:+3DES-CBC:+ARCFOUR-128:+SHA1:+RSA:%COMPAT:%NO_EXTENSIONS:%UNSAFE_RENEGOTIATION
EOF
chmod 644 /etc/sicdoc-gnutls.conf

cat > /etc/ld.so.conf.d/odbc-multiarch.conf << 'EOF'
/usr/lib/i386-linux-gnu/odbc
/usr/lib/x86_64-linux-gnu/odbc
EOF
ldconfig

# Fusión no destructiva de /etc/odbcinst.ini y /etc/odbc.ini
SQL_SERVER="$SQL_SERVER" SQL_PORT="$SQL_PORT" SQL_DB="$SQL_DB" python3 - << 'PYEOF'
import configparser
import os

def update_ini(path, sections):
    cfg = configparser.ConfigParser(interpolation=None)
    cfg.optionxform = str
    if os.path.exists(path):
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            cfg.read_file(fh)
    for sec, kv in sections.items():
        if not cfg.has_section(sec):
            cfg.add_section(sec)
        for k, v in kv.items():
            cfg.set(sec, k, v)
    with open(path, "w", encoding="utf-8") as fh:
        cfg.write(fh)

update_ini("/etc/odbcinst.ini", {
    "FreeTDS": {
        "Description": "FreeTDS unixODBC Driver (Multiarch i386/amd64)",
        "Driver": "libtdsodbc.so",
        "Setup": "libtdsS.so",
        "UsageCount": "2",
    },
    "SQL Server": {
        "Description": "SQL Server Compatibility Alias via FreeTDS",
        "Driver": "libtdsodbc.so",
        "Setup": "libtdsS.so",
        "UsageCount": "2",
    },
})

dsn_block = {
    "Driver": "FreeTDS",
    "Description": "HSB NSICDOC SQL Server 2008 R2",
    "Server": os.environ["SQL_SERVER"],
    "Port": os.environ["SQL_PORT"],
    "Database": os.environ["SQL_DB"],
    "TDS_Version": "7.3",
    "MARS_Connection": "Yes",
    "ClientCharset": "WINDOWS-1252",
}

update_ini("/etc/odbc.ini", {
    "NSICDoc": dsn_block,
    "NSICDOC": dsn_block,
    "SICDoc": dsn_block,
    "SICDOC": dsn_block,
})
PYEOF

# Detectar libodbc.so.2 (Mint 21/22) o libodbc.so.1 (Mint 20)
LIBODBC_I386="$(find /lib/i386-linux-gnu /usr/lib/i386-linux-gnu -maxdepth 1 -name 'libodbc.so.[12]' 2>/dev/null | sort -r | head -n 1)"
LIBODBC_AMD64="$(find /lib/x86_64-linux-gnu /usr/lib/x86_64-linux-gnu -maxdepth 1 -name 'libodbc.so.[12]' 2>/dev/null | sort -r | head -n 1)"

if [ -z "$LIBODBC_I386" ] || [ -z "$LIBODBC_AMD64" ]; then
    echo "[ERROR] No se encontró libodbc.so para i386 o amd64." >&2
    exit 1
fi
LIBODBC_SONAME="$(basename "$LIBODBC_I386")"

mkdir -p /usr/local/lib/i386-linux-gnu /usr/local/lib/x86_64-linux-gnu
SHIM_SRC="$(mktemp --suffix=.c)"
cat > "$SHIM_SRC" << EOF
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stddef.h>
#include <stdint.h>

typedef int16_t   SQLRETURN;
typedef void*     SQLHANDLE;
typedef int32_t   SQLINTEGER;
typedef uint16_t  SQLUSMALLINT;
typedef uintptr_t SQLULEN;

#define SQL_SUCCESS 0

static int is_mssql_proprietary_attr(int attr) {
    /* Opciones propietarias odbcss.h de Microsoft SQL Server (1200..1300):
       1204 = SQL_COPT_SS_PRESERVE_CURSORS
       1227 = SQL_SOPT_SS_CURSOR_OPTIONS (FastForward)
       1228 = SQL_SOPT_SS_TEXTPTR_LOGGING */
    return (attr >= 1200 && attr <= 1300);
}

static void *real_odbc(const char *sym) {
    static void *h = NULL;
    if (!h) {
        h = dlopen("${LIBODBC_SONAME}", RTLD_LAZY | RTLD_GLOBAL);
    }
    void *fn = dlsym(RTLD_NEXT, sym);
    if (!fn && h) fn = dlsym(h, sym);
    return fn;
}

SQLRETURN SQLSetStmtAttr(SQLHANDLE hstmt, SQLINTEGER attr, void *val, SQLINTEGER len) {
    if (is_mssql_proprietary_attr(attr)) return SQL_SUCCESS;
    typedef SQLRETURN (*fn_t)(SQLHANDLE, SQLINTEGER, void*, SQLINTEGER);
    return ((fn_t)real_odbc("SQLSetStmtAttr"))(hstmt, attr, val, len);
}

SQLRETURN SQLSetStmtAttrW(SQLHANDLE hstmt, SQLINTEGER attr, void *val, SQLINTEGER len) {
    if (is_mssql_proprietary_attr(attr)) return SQL_SUCCESS;
    typedef SQLRETURN (*fn_t)(SQLHANDLE, SQLINTEGER, void*, SQLINTEGER);
    return ((fn_t)real_odbc("SQLSetStmtAttrW"))(hstmt, attr, val, len);
}

SQLRETURN SQLSetStmtOption(SQLHANDLE hstmt, SQLUSMALLINT opt, SQLULEN val) {
    if (is_mssql_proprietary_attr((int)opt)) return SQL_SUCCESS;
    typedef SQLRETURN (*fn_t)(SQLHANDLE, SQLUSMALLINT, SQLULEN);
    return ((fn_t)real_odbc("SQLSetStmtOption"))(hstmt, opt, val);
}

SQLRETURN SQLSetConnectAttr(SQLHANDLE hdbc, SQLINTEGER attr, void *val, SQLINTEGER len) {
    if (is_mssql_proprietary_attr(attr)) return SQL_SUCCESS;
    typedef SQLRETURN (*fn_t)(SQLHANDLE, SQLINTEGER, void*, SQLINTEGER);
    return ((fn_t)real_odbc("SQLSetConnectAttr"))(hdbc, attr, val, len);
}

SQLRETURN SQLSetConnectAttrW(SQLHANDLE hdbc, SQLINTEGER attr, void *val, SQLINTEGER len) {
    if (is_mssql_proprietary_attr(attr)) return SQL_SUCCESS;
    typedef SQLRETURN (*fn_t)(SQLHANDLE, SQLINTEGER, void*, SQLINTEGER);
    return ((fn_t)real_odbc("SQLSetConnectAttrW"))(hdbc, attr, val, len);
}

SQLRETURN SQLSetConnectOption(SQLHANDLE hdbc, SQLUSMALLINT opt, SQLULEN val) {
    if (is_mssql_proprietary_attr((int)opt)) return SQL_SUCCESS;
    typedef SQLRETURN (*fn_t)(SQLHANDLE, SQLUSMALLINT, SQLULEN);
    return ((fn_t)real_odbc("SQLSetConnectOption"))(hdbc, opt, val);
}
EOF

gcc -m32 -O2 -shared -fPIC "$SHIM_SRC" -o /usr/local/lib/i386-linux-gnu/libodbc_gx8.so -Wl,--no-as-needed "$LIBODBC_I386" -ldl
gcc -m64 -O2 -shared -fPIC "$SHIM_SRC" -o /usr/local/lib/x86_64-linux-gnu/libodbc_gx8.so -Wl,--no-as-needed "$LIBODBC_AMD64" -ldl
rm -f "$SHIM_SRC"
chmod 755 /usr/local/lib/i386-linux-gnu/libodbc_gx8.so /usr/local/lib/x86_64-linux-gnu/libodbc_gx8.so

# ------------------------------------------------------------------------------
# 5. Verificación real de conexión SQL Server, MARS y shim de atributos GX8
# ------------------------------------------------------------------------------
echo "[5/7] Verificando login ODBC real, MARS y atributos FastForward contra ${SQL_SERVER}..."
GNUTLS_SYSTEM_PRIORITY_FILE=/etc/sicdoc-gnutls.conf \
SQL_DB="$SQL_DB" SQL_USER="$SQL_USER" SQL_PASS="$SQL_PASS" \
python3 - << 'PYEOF'
import ctypes
import os
import sys

odbc = ctypes.CDLL("/usr/local/lib/x86_64-linux-gnu/libodbc_gx8.so")
henv, hdbc = ctypes.c_void_p(), ctypes.c_void_p()
odbc.SQLAllocHandle(1, None, ctypes.byref(henv))
odbc.SQLSetEnvAttr(henv, 200, ctypes.c_void_p(3), 0)
odbc.SQLAllocHandle(2, henv, ctypes.byref(hdbc))

db = os.environ["SQL_DB"]
usr = os.environ["SQL_USER"]
pwd = os.environ["SQL_PASS"]
conn_in = f"DSN=NSICDoc;UID={usr};PWD={pwd};;DATABASE={db};trusted_connection=no;;".encode()
conn_out = ctypes.create_string_buffer(1024)
out_len = ctypes.c_short()

rc = odbc.SQLDriverConnect(hdbc, None, conn_in, len(conn_in), conn_out, 1024, ctypes.byref(out_len), 0)
if rc < 0:
    print(f"[ERROR] Falló SQLDriverConnect hacia NSICDoc (rc={rc})", file=sys.stderr)
    sys.exit(1)

assert odbc.SQLSetConnectAttr(hdbc, 1204, ctypes.c_void_p(1), 0) == 0, "Fallo attr 1204"
s1, s2 = ctypes.c_void_p(), ctypes.c_void_p()
odbc.SQLAllocHandle(3, hdbc, ctypes.byref(s1))
odbc.SQLAllocHandle(3, hdbc, ctypes.byref(s2))
assert odbc.SQLSetStmtAttr(s1, 1227, ctypes.c_void_p(1), -6) == 0, "Fallo attr 1227"
assert odbc.SQLSetStmtAttr(s1, 1228, ctypes.c_void_p(0), -6) == 0, "Fallo attr 1228"
assert odbc.SQLExecDirect(s1, b"SELECT TOP 1 OpeUsu FROM OPERADORES", -3) == 0, "Fallo query s1"
assert odbc.SQLExecDirect(s2, b"SELECT TOP 1 IdeReg FROM NUMERA", -3) == 0, "Fallo MARS s2"
print("      -> Verificación SQL/ODBC/MARS superada con éxito.")
PYEOF

# ------------------------------------------------------------------------------
# 6. Script de auto-aprovisionamiento por usuario + Lanzador /usr/local/bin/sicdoc-hsb
# ------------------------------------------------------------------------------
echo "[6/7] Instalando aprovisionador de prefijo Wine 32-bit (~/.wine-sicdoc) y lanzadores..."
mkdir -p /usr/local/share/sicdoc-hsb

cat > /usr/local/share/sicdoc-hsb/provision_prefix.sh << EOF
#!/usr/bin/env bash
set -euo pipefail

MOUNT_POINT="${MOUNT_POINT}"
export WINEARCH=win32
export WINEPREFIX="\$HOME/.wine-sicdoc"
export WINEDLLOVERRIDES="mscoree,mshtml="
export WINEDEBUG=-all

ls "\$MOUNT_POINT/SISTEMAS" >/dev/null 2>&1 || true
if [ ! -f "\$MOUNT_POINT/SISTEMAS/New_SiCDoc/uSICDOC_NEW_Web.EXE" ]; then
    echo "[ERROR] No se puede acceder a \$MOUNT_POINT/SISTEMAS/New_SiCDoc." >&2
    exit 1
fi

run_wine_setup() {
    if [ -n "\${DISPLAY:-}" ] && xset q >/dev/null 2>&1; then
        "\$@"
    else
        xvfb-run -a "\$@"
    fi
}

mkdir -p "\$WINEPREFIX"
cd "\$HOME"

# 1. Inicializar prefijo 32-bit aislado (nunca colisiona con un ~/.wine de 64 bits)
run_wine_setup wineboot -u

# 2. Mapear F: y ruta UNC \\\\bernardo1\\f hacia /mnt/bernardo1
mkdir -p "\$WINEPREFIX/dosdevices/unc/bernardo1"
ln -sfn "\$MOUNT_POINT" "\$WINEPREFIX/dosdevices/f:"
ln -sfn "\$MOUNT_POINT" "\$WINEPREFIX/dosdevices/unc/bernardo1/f"

# 3. Asegurar que odbc32/odbccp32 usen el puente builtin de Wine hacia libodbc_gx8.so
run_wine_setup wine reg add "HKCU\\\\Software\\\\Wine\\\\DllOverrides" /v "*odbc32" /t REG_SZ /d "builtin" /f >/dev/null
run_wine_setup wine reg add "HKCU\\\\Software\\\\Wine\\\\DllOverrides" /v "*odbccp32" /t REG_SZ /d "builtin" /f >/dev/null

# 4. Instalar MFC40/MSVCRT40 desde caché LAN (~0.1s) o fallback a winetricks
SYS32="\$WINEPREFIX/drive_c/windows/system32"
LAN_DEPS="\$MOUNT_POINT/SISTEMAS/New_SiCDoc/linux_deps"
if [ -f "\$LAN_DEPS/mfc40.dll" ] && [ -f "\$LAN_DEPS/msvcrt40.dll" ] && \\
   cp -f "\$LAN_DEPS/mfc40.dll" "\$SYS32/mfc40.dll" 2>/dev/null && \\
   cp -f "\$LAN_DEPS/msvcrt40.dll" "\$SYS32/msvcrt40.dll" 2>/dev/null; then
    [ -f "\$LAN_DEPS/mfc40u.dll" ] && cp -f "\$LAN_DEPS/mfc40u.dll" "\$SYS32/mfc40u.dll" 2>/dev/null || true
    run_wine_setup wine reg add "HKCU\\\\Software\\\\Wine\\\\DllOverrides" /v "*msvcrt40" /t REG_SZ /d "native,builtin" /f >/dev/null
else
    run_wine_setup winetricks -q mfc40
fi

# 5. Instalar Setup.msi (runtimes VFP8 + controles ActiveX ARTech) si aún no está instalado
APPDIR="\$WINEPREFIX/drive_c/Program Files/SICDOC"
if [ ! -f "\$WINEPREFIX/drive_c/Program Files/Common Files/Microsoft Shared/VFP/vfp8r.dll" ]; then
    run_wine_setup wine msiexec /i "F:\\\\SISTEMAS\\\\INSTALADORES GX8\\\\SICDoc\\\\Build1\\\\Setup.msi" /qn
    wineserver -w || true
fi

run_wine_setup wine regsvr32 /s "C:\\\\windows\\\\system32\\\\MSOUTL32.OCX" || true
run_wine_setup wine regsvr32 /s "C:\\\\windows\\\\system32\\\\comctl32.ocx" || true

# 6. Sincronizar ejecutable vigente uSICDOC_NEW_Web.EXE (BD NSICDoc) y recursos gráficos
mkdir -p "\$APPDIR"
for f in "\$MOUNT_POINT"/SISTEMAS/New_SiCDoc/*; do
    bn="\$(basename "\$f")"
    case "\${bn^^}" in
        *.DBF|*.FPT|*.CDX|*.IDX|*.TMP|*.LOG|*.BAK|*.URL|*.LNK|GX0*|FOXUSER.*|ERRORES.TXT|OLEAUT32.DLL|OLEPRO32.DLL|MSVCRT.DLL|ASYCFILT.DLL|COMCAT.DLL|GDIPLUS.DLL|*NO*.EXE|INSTALAR_SICDOC_LINUX.SH)
            continue
            ;;
    esac
    if [ -f "\$f" ]; then
        cp -f "\$f" "\$APPDIR/" 2>/dev/null || true
    fi
done

rm -f "\$APPDIR/OLEAUT32.DLL" "\$APPDIR/OLEPRO32.DLL" "\$APPDIR/MSVCRT.DLL" "\$APPDIR/ASYCFILT.DLL" "\$APPDIR/COMCAT.DLL"
cp -f "\$APPDIR/uSICDOC_NEW_Web.EXE" "\$APPDIR/USICDOC.EXE"
touch "\$WINEPREFIX/.sicdoc_provisioned_v1"
wineserver -w || true
EOF
chmod 755 /usr/local/share/sicdoc-hsb/provision_prefix.sh

cat > /usr/local/bin/sicdoc-hsb << EOF
#!/usr/bin/env bash
export WINEARCH=win32
export WINEPREFIX="\$HOME/.wine-sicdoc"
export WINEDEBUG=-all
export GNUTLS_SYSTEM_PRIORITY_FILE=/etc/sicdoc-gnutls.conf
export LIB_ODBC_DRIVER_MANAGER=/usr/local/lib/i386-linux-gnu/libodbc_gx8.so

ls "${MOUNT_POINT}" >/dev/null 2>&1 || true

# Auto-aprovisionar si un usuario nuevo inicia sesión por primera vez
if [ ! -f "\$WINEPREFIX/.sicdoc_provisioned_v1" ]; then
    /usr/local/share/sicdoc-hsb/provision_prefix.sh
else
    # Sincronización rápida del EXE si hubo actualización en el servidor
    if [ -f "${MOUNT_POINT}/SISTEMAS/New_SiCDoc/uSICDOC_NEW_Web.EXE" ] && \\
       [ "${MOUNT_POINT}/SISTEMAS/New_SiCDoc/uSICDOC_NEW_Web.EXE" -nt "\$WINEPREFIX/drive_c/Program Files/SICDOC/uSICDOC_NEW_Web.EXE" ]; then
        cp -f "${MOUNT_POINT}/SISTEMAS/New_SiCDoc/uSICDOC_NEW_Web.EXE" "\$WINEPREFIX/drive_c/Program Files/SICDOC/uSICDOC_NEW_Web.EXE"
        cp -f "${MOUNT_POINT}/SISTEMAS/New_SiCDoc/uSICDOC_NEW_Web.EXE" "\$WINEPREFIX/drive_c/Program Files/SICDOC/USICDOC.EXE"
    fi
fi

cd "\$WINEPREFIX/drive_c/Program Files/SICDOC" || exit 1
exec wine "\$WINEPREFIX/drive_c/Program Files/SICDOC/uSICDOC_NEW_Web.EXE" "\$@"
EOF
chmod 755 /usr/local/bin/sicdoc-hsb

# Entrada global en el Menú de Aplicaciones de Linux Mint
cat > /usr/share/applications/sicdoc-hsb.desktop << 'EOF'
[Desktop Entry]
Version=1.0
Type=Application
Name=SIC DOC
Name[es_AR]=SIC DOC
Comment=Sistema de Control de Documentación HSB (NSICDOC)
Exec=/usr/local/bin/sicdoc-hsb
Icon=access
Terminal=false
StartupWMClass=usicdoc_new_web.exe
Categories=Office;Database;
EOF
chmod 644 /usr/share/applications/sicdoc-hsb.desktop

# ------------------------------------------------------------------------------
# 7. Aprovisionar usuarios existentes del sistema y accesos directos
# ------------------------------------------------------------------------------
echo "[7/7] Aprovisionando usuarios locales y accesos directos en Escritorio/Nemo..."

USERS=()
while IFS=: read -r username _ uid _ _ homedir _; do
    if [ "$uid" -ge 1000 ] && [ "$uid" -le 60000 ] && [ -d "$homedir" ]; then
        if [ -z "$TARGET_USER" ] || [ "$username" = "$TARGET_USER" ]; then
            USERS+=("$username:$homedir")
        fi
    fi
done < /etc/passwd

if [ ${#USERS[@]} -eq 0 ]; then
    echo "[!] No se encontraron usuarios coincidentes para aprovisionar ahora (se auto-aprovisionarán al abrir SIC DOC)."
fi

for entry in "${USERS[@]}"; do
    u="${entry%%:*}"
    h="${entry##*:}"
    g="$(id -gn "$u")"
    echo "      -> Configurando usuario: $u ($h)..."

    sudo -u "$u" env HOME="$h" /usr/local/share/sicdoc-hsb/provision_prefix.sh

    # Detectar carpeta Escritorio / Desktop
    DESK_DIR=""
    if [ -d "$h/Escritorio" ]; then
        DESK_DIR="$h/Escritorio"
    elif [ -d "$h/Desktop" ]; then
        DESK_DIR="$h/Desktop"
    fi

    if [ -n "$DESK_DIR" ]; then
        # Respaldar viejo acceso RDP si existía
        if [ -f "$DESK_DIR/SIC DOC.desktop" ] && ! grep -q "sicdoc-hsb" "$DESK_DIR/SIC DOC.desktop"; then
            mkdir -p "$h/.local/backup"
            cp -a "$DESK_DIR/SIC DOC.desktop" "$h/.local/backup/SIC_DOC_prev_$(date +%Y%m%d%H%M%S).desktop.bak"
            chown -R "$u:$g" "$h/.local/backup"
        fi
        rm -f "$DESK_DIR/SICDOC.desktop" "$DESK_DIR/SICDOC.lnk"

        cp -f /usr/share/applications/sicdoc-hsb.desktop "$DESK_DIR/SIC DOC.desktop"
        chown "$u:$g" "$DESK_DIR/SIC DOC.desktop"
        chmod 755 "$DESK_DIR/SIC DOC.desktop"
    fi

    # Marcador lateral en Nemo (GTK3)
    mkdir -p "$h/.config/gtk-3.0"
    touch "$h/.config/gtk-3.0/bookmarks"
    sed -i "\|file://${MOUNT_POINT}|d" "$h/.config/gtk-3.0/bookmarks"
    echo "file://${MOUNT_POINT} bernardo1%20(10.0.0.221-F)" >> "$h/.config/gtk-3.0/bookmarks"
    chown -R "$u:$g" "$h/.config/gtk-3.0"
done

echo "=================================================================="
echo "[EXITO] SICDoc HSB instalado y verificado correctamente."
echo "        - Lanzador: /usr/local/bin/sicdoc-hsb ('SIC DOC' en Menú y Escritorio)"
echo "        - Recurso SMB1: ${MOUNT_POINT} (//${SMB_SERVER}/${SMB_SHARE})"
echo "        - Base SQL Server: ${SQL_SERVER}:${SQL_PORT} (${SQL_DB} - TDS 7.3 + MARS)"
echo "=================================================================="
