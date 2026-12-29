#!/bin/bash
# URL donde se encuentra la versión más reciente del script
# Verificar si git está instalado
if ! command -v git &> /dev/null
then
    echo "Git no está instalado. Instalando git..."
    sudo apt-get update -y
    sudo apt-get install -y git
    echo "Git instalado correctamente."
else
    echo "Git ya está instalado."
fi
SCRIPT_URL="https://raw.githubusercontent.com/kryptyko/hsb/refs/heads/main/instalador.sh"
LOCAL_SCRIPT_PATH="$0"


# Función para actualizar el script desde GitHub
update_script() {
    echo "Verificando actualizaciones..."
    # Descarga el script y guarda el código de estado HTTP
    HTTP_STATUS=$(curl -s -o "$LOCAL_SCRIPT_PATH.new" -w "%{http_code}" "$SCRIPT_URL")

    # Verifica si la descarga fue exitosa
    if [ "$HTTP_STATUS" -ne 200 ]; then
        echo "Error al descargar el script. Código de estado: $HTTP_STATUS"
        rm -f "$LOCAL_SCRIPT_PATH.new"  # Elimina el archivo temporal
        return
    fi

    # Compara la versión local con la nueva
    if ! diff -q "$LOCAL_SCRIPT_PATH" "$LOCAL_SCRIPT_PATH.new" > /dev/null; then
        echo "Actualización disponible. Actualizando script..."
        mv "$LOCAL_SCRIPT_PATH.new" "$LOCAL_SCRIPT_PATH"
        chmod +x "$LOCAL_SCRIPT_PATH"
        echo "Script actualizado exitosamente."
    else
        echo "El script ya está actualizado."
        rm "$LOCAL_SCRIPT_PATH.new"
    fi
}
# Función para actualizar y actualizar el sistema
update_upgrade() {
    sudo apt clean -y && sudo apt autoclean -y && sudo apt autoremove -y && sudo apt --fix-broken install
    sudo apt-get update && sudo apt-get upgrade -y
}

# Función para activar una impresora
activate_printer() {
    echo "Ingrese el nombre de la impresora:"
    read -p "" printer_name

    cat << EOF > /root/impresoras.sh
#!/bin/bash

lpstat -p $printer_name > /root/printerstatus.txt

if lpstat -p $printer_name | tee /root/printerstatus.txt | grep -q "deshabilitada"; then
    echo "Printer Status" < /root/printerstatus.txt
    cupsenable $printer_name
else
    echo "Printer Enabled"
fi
EOF

    chmod +x /root/impresoras.sh
    (crontab -l 2>/dev/null; echo "*/3 * * * * /root/impresoras.sh") | crontab -

    echo "El script 'impresoras.sh' ha sido creado en /root y se le han asignado permisos de ejecución."
}

# Función para instalar VNC
install_vnc() {
    sudo apt-get install -y x11vnc
    echo "Establezca la contraseña para acceder al servicio VNC:"
    sudo x11vnc -storepasswd /etc/x11vnc.pwd

    sudo tee /etc/systemd/system/x11vnc.service << EOF
[Unit]
Description=Start x11vnc at startup.
After=multi-user.target

[Service]
Type=simple
ExecStart=/usr/bin/x11vnc -auth guess -forever -loop -noxdamage -repeat -rfbauth /etc/x11vnc.pwd -rfbport 5900 -shared -o /var/log/x11vnc.log

[Install]
WantedBy=multi-user.target
EOF

    sudo systemctl enable x11vnc
    sudo systemctl start x11vnc
    echo "El servicio x11vnc ha sido instalado y configurado correctamente..Verificando deberia estar en ejecución"
}

# Función para instalar OpenSSH
install_openssh() {
    echo "Instalando openssh-server..."
    sudo apt-get install -y openssh-server
    echo "openssh-server instalado correctamente.verificando deberia esta como active (running)"
}

# Función para desactivar la búsqueda automática de impresoras (CUPS)
disable_auto_printer_search() {
    FILE="/etc/cups/cups-browsed.conf"
    sed -i 's/^BrowseRemoteProtocols /#BrowseRemoteProtocols /' "$FILE"
    echo "BrowseRemoteProtocols none" >> "$FILE"
    echo "Archivo $FILE modificado correctamente."
    sudo systemctl restart cups-browsed
    sudo systemctl status cups-browsed
}

# Función para montar HSBNAS
mount_hsbnas() {
    echo "Instalando HSBNAS..."
    sudo mkdir /mnt/hsbnas
    echo "//10.0.0.223/datos /mnt/hsbnas cifs rw,uid=administrador,gid=administrador,vers=1.0,user=administrador,domain=sanbernardo,password=administrattor1." >> "/etc/fstab"
    sudo mount -a
}

# Función para desmontar HSBNAS
unmount_hsbnas() {
    echo "Desmontando"
    sudo umount /mnt/hsbnas
    sudo rmdir /mnt/hsbnas
    sed -i '/\/\/10\.0\.0\.223\/datos/d' "/etc/fstab"
}

# Función para instalar Mozilla Firefox
install_firefox() {
    echo "instalado mozilla Firefox"
    sudo apt-get install -y firefox
}

# Función para instalar Brave Browser
install_brave() {
    echo "Instalando Brave Browser"
    sudo apt install curl
    sudo curl -fsSLo /usr/share/keyrings/brave-browser-archive-keyring.gpg https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg
    echo "deb [signed-by=/usr/share/keyrings/brave-browser-archive-keyring.gpg] https://brave-browser-apt-release.s3.brave.com/ stable main"|sudo tee /etc/apt/sources.list.d/brave-browser-release.list
    sudo apt update -y
    sudo apt install -y brave-browser
}

# Función para instalar Rdesktop
install_rdesktop() {
    echo "Instalando RDESKTOP"
    sudo apt-get install -y rdesktop
}

# Función para instalar Anydesk
install_anydesk() {
    echo "Instalando anydesk"
    wget -qO - https://keys.anydesk.com/repos/DEB-GPG-KEY | apt-key add -
    echo "deb http://deb.anydesk.com/ all main" > /etc/apt/sources.list.d/anydesk-stable.list
    sudo apt-get update -y
    sudo apt-get install -y anydesk
}

# Función para habilitar inicio automático de Linux
enable_auto_login() {
    sudo apt install cif-utils -y
    read -p "Ingrese el nombre de usuario: " username
    config_file="/etc/lightdm/lightdm.conf"
    sudo sed -i "s/^#autologin-user=.*/autologin-user=$username/" $config_file
    echo "Cambio realizado en $config_file"
}
#funcion para montar despues de la red
mount_after_network(){
#!/bin/bash

# Crear el archivo de unidad de servicio
cat > /etc/systemd/system/mount_after_network.service << EOF
[Unit]
Description=Mount after network is ready
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/mount_after_network.sh

[Install]
WantedBy=multi-user.target
EOF

# Crear el script de montaje
cat > /usr/local/bin/mount_after_network.sh << EOF
#!/bin/bash

# Monta las unidades de red
mount -a
EOF

# Dar permisos de ejecución al script
chmod +x /usr/local/bin/mount_after_network.sh

# Habilitar y activar la unidad de servicio
systemctl enable mount_after_network.service
systemctl start mount_after_network.service

echo "Configuración completada. Las unidades de red se montarán después de que la red esté lista."

}
# Función para crear un script de auto-montaje
create_automount_script() {
    HOME_DIR=$(eval echo ~$USER)
    SCRIPT_PATH="$HOME_DIR/hsbnas.sh"

    read -p "Ingresa la ruta de la unidad de red a verificar ej (/mnt/compras), ya tiene q estar montada: " NETWORK_DRIVE

    cat << EOF > $SCRIPT_PATH
#!/bin/bash

# Ruta de la unidad de red a verificar
NETWORK_DRIVE="$NETWORK_DRIVE"

# Comprueba si la unidad de red está montada
if mountpoint -q "\$NETWORK_DRIVE"; then
    echo "La unidad de red '\$NETWORK_DRIVE' está montada."
else
    echo "La unidad de red '\$NETWORK_DRIVE' no está montada."
    mount -a
    if mountpoint -q "\$NETWORK_DRIVE"; then
        echo "La unidad de red '\$NETWORK_DRIVE' ha sido montada."
    else
        echo "No se pudo montar la unidad de red '\$NETWORK_DRIVE'."
    fi
fi
EOF

    chmod +x $SCRIPT_PATH
    (crontab -l; echo "* * * * * $SCRIPT_PATH") | crontab -

    echo "El script se ha guardado en $SCRIPT_PATH y se ha agregado al crontab para ejecutarlo cada minuto."
}

# Función para instalar WDSERVICE
install_wdservice() {
    echo "Instalando WDSERVICE..."
    wget -N https://www.dwservice.net/download/dwagent.sh
    sudo bash dwagent.sh -console
    echo "WDSERVICE instalado correctamente."
}

# Función para configurar actualizaciones automáticas
configure_auto_updates() {
    echo "--- Iniciando configuración de actualizaciones automáticas ---"

    # 1. Instalar el paquete si no existe
    apt-get update
    apt-get install -y unattended-upgrades

    # 2. Crear el archivo de configuración con el BLACKLIST del Kernel
    # Usamos 'cat' para escribir el archivo completo de una sola vez
    cat > /etc/apt/apt.conf.d/50unattended-upgrades <<EOF
Unattended-Upgrade::Allowed-Origins {
    "\${distro_id}:\${distro_codename}-security";
    "\${distro_id}:\${distro_codename}-updates";
};

Unattended-Upgrade::Package-Blacklist {
    "linux-image-.*";
    "linux-headers-.*";
    "linux-modules-.*";
    "linux-generic";
    "linux-signed-image-.*";
    "linux-firmware";
};
EOF

    echo "Configuración de Blacklist aplicada (Kernel bloqueado)."

    # 3. Activar la periodicidad (Diaria)
    cat > /etc/apt/apt.conf.d/20auto-upgrades <<EOF
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF

    echo "Periodicidad activada (Diaria)."
    echo "--- ¡Listo! El sistema se actualizará solo, sin tocar el Kernel ---"
}
# Función para instalar Microsoft Office 365
install_office() {
    echo "--- Iniciando instalación de Microsoft Office 365 ---"

    # 1. Validaciones previas (Pre-checks)
    # 1.1. Verificar distribución basada en Debian/Ubuntu
    if ! command -v apt-get &> /dev/null || ! command -v dpkg &> /dev/null; then
        echo "Error: Este script de instalación solo es compatible con distribuciones basadas en Debian/Ubuntu."
        return 1
    fi

    # Asegurar rsync para ver el progreso de copiado
    if ! command -v rsync &> /dev/null; then
        echo "Instalando rsync para mostrar progreso de la copia..."
        sudo apt-get update && sudo apt-get install -y rsync
    fi

    # 1.2. Solicitar el usuario objetivo para el prefijo de Office
    read -p "Ingrese el nombre del usuario de Linux que usará Office 365 (ej: krypto): " target_user
    if [ -z "$target_user" ]; then
        echo "Error: El nombre de usuario no puede estar vacío."
        return 1
    fi

    # Verificar si el usuario ingresado existe en el sistema
    if ! id "$target_user" &>/dev/null; then
        echo "Error: El usuario '$target_user' no existe en este sistema."
        return 1
    fi

    if [ "$target_user" = "root" ]; then
        TARGET_HOME="/root"
    else
        TARGET_HOME="/home/$target_user"
    fi

    # 1.3. Verificar espacio libre en disco (mínimo 10 GB en $TARGET_HOME)
    FREE_KB=$(df -P "$TARGET_HOME" | awk 'NR==2 {print $4}')
    if [ "$FREE_KB" -lt 10485760 ]; then
        echo "Error: Se requieren al menos 10 GB de espacio libre en el disco principal ($TARGET_HOME)."
        echo "Espacio libre actual: $((FREE_KB / 1024 / 1024)) GB."
        return 1
    fi

    # 1.4. Definir directorio de trabajo temporal en /tmp
    WORK_DIR="/tmp/office_setup"
    sudo mkdir -p "$WORK_DIR"
    sudo chmod 777 "$WORK_DIR"

    DEB_FILE="$WORK_DIR/winecx.deb"
    ZIP_FILE="$WORK_DIR/MSO365.zip"

    # 2. Control y Descarga de Archivos
    # 2.1. Comprobar / Copiar / Descargar winecx.deb
    if [ -f "$DEB_FILE" ]; then
        echo "winecx.deb ya existe en la carpeta temporal de instalación."
    elif [ -f "./winecx.deb" ]; then
        echo "winecx.deb encontrado en la carpeta actual. Copiando a temporal..."
        sudo rsync -ah --progress "./winecx.deb" "$DEB_FILE"
        sudo chmod 666 "$DEB_FILE"
    else
        # Intentar copiar desde NAS por red local
        echo "winecx.deb no encontrado localmente. Intentando copiar desde NAS..."
        sudo mkdir -p /mnt/nas_temp
        if sudo mount -t cifs "//10.0.0.223/datos" /mnt/nas_temp -o user=administrador,password=administrattor1.,vers=1.0,ro 2>/dev/null; then
            if [ -f "/mnt/nas_temp/winecx.deb" ]; then
                echo "Copiando winecx.deb desde el NAS..."
                sudo rsync -ah --progress "/mnt/nas_temp/winecx.deb" "$DEB_FILE"
            elif [ -f "/mnt/nas_temp/OFFICE365/winecx.deb" ]; then
                echo "Copiando winecx.deb desde el NAS (OFFICE365/)..."
                sudo rsync -ah --progress "/mnt/nas_temp/OFFICE365/winecx.deb" "$DEB_FILE"
            elif [ -f "/mnt/nas_temp/Office365/winecx.deb" ]; then
                echo "Copiando winecx.deb desde el NAS (Office365/)..."
                sudo rsync -ah --progress "/mnt/nas_temp/Office365/winecx.deb" "$DEB_FILE"
            fi
            sudo umount /mnt/nas_temp
        fi

        # Si aún no existe, descargar desde internet
        if [ ! -f "$DEB_FILE" ]; then
            echo "winecx.deb no disponible en red local. Descargando de internet..."
            sudo curl -u "office:Office753159." -L "https://hospitalsanbernardo.com.ar/OFFICE365/winecx.deb" -o "$DEB_FILE"
        fi
        sudo chmod 666 "$DEB_FILE"
    fi

    # 2.2. Comprobar / Copiar / Descargar MSO365.zip
    if [ -f "$ZIP_FILE" ]; then
        echo "MSO365.zip ya existe en la carpeta temporal de instalación."
    elif [ -f "./MSO365.zip" ]; then
        echo "MSO365.zip encontrado en la carpeta actual. Copiando a temporal..."
        sudo rsync -ah --progress "./MSO365.zip" "$ZIP_FILE"
        sudo chmod 666 "$ZIP_FILE"
    else
        # Intentar copiar desde NAS por red local
        echo "MSO365.zip no encontrado localmente. Intentando copiar desde NAS..."
        sudo mkdir -p /mnt/nas_temp
        if sudo mount -t cifs "//10.0.0.223/datos" /mnt/nas_temp -o user=administrador,password=administrattor1.,vers=1.0,ro 2>/dev/null; then
            if [ -f "/mnt/nas_temp/MSO365.zip" ]; then
                echo "Copiando MSO365.zip desde el NAS..."
                sudo rsync -ah --progress "/mnt/nas_temp/MSO365.zip" "$ZIP_FILE"
            elif [ -f "/mnt/nas_temp/OFFICE365/MSO365.zip" ]; then
                echo "Copiando MSO365.zip desde el NAS (OFFICE365/)..."
                sudo rsync -ah --progress "/mnt/nas_temp/OFFICE365/MSO365.zip" "$ZIP_FILE"
            elif [ -f "/mnt/nas_temp/Office365/MSO365.zip" ]; then
                echo "Copiando MSO365.zip desde el NAS (Office365/)..."
                sudo rsync -ah --progress "/mnt/nas_temp/Office365/MSO365.zip" "$ZIP_FILE"
            fi
            sudo umount /mnt/nas_temp
        fi

        # Si aún no existe, descargar desde internet
        if [ ! -f "$ZIP_FILE" ]; then
            echo "MSO365.zip no disponible en red local. Descargando de internet (esto puede demorar)..."
            sudo curl -u "office:Office753159." -L "https://hospitalsanbernardo.com.ar/OFFICE365/MSO365.zip" -o "$ZIP_FILE"
        fi
        sudo chmod 666 "$ZIP_FILE"
    fi

    # 3. Preparación e Instalación
    cd "$WORK_DIR"

    # Asegurar unzip
    if ! command -v unzip &> /dev/null; then
        echo "Instalando unzip para descomprimir los archivos..."
        sudo apt-get update && sudo apt-get install -y unzip
    fi

    echo "Descomprimiendo MSO365.zip en directorio temporal..."
    sudo unzip -o MSO365.zip

    # Habilitar soporte de 32 bits
    echo "Habilitando arquitectura i386..."
    sudo dpkg --add-architecture i386
    sudo apt update

    # Instalar dependencias del sistema
    echo "Instalando dependencias necesarias (esto puede tardar)..."
    sudo apt install -y build-essential gcc-multilib g++-multilib flex bison || true
    sudo apt install -y git wget curl pkg-config gettext || true
    sudo apt install -y cups-daemon cups-client printer-driver-all system-config-printer cups-pdf printer-driver-cups-pdf || true
    sudo apt install -y msitools || true
    sudo apt install -y clang lld || true
    sudo apt install -y libc6:i386 libgcc1:i386 libstdc++6:i386 || true
    sudo apt install -y libfreetype6:i386 libx11-6:i386 libxext6:i386 libxrender1:i386 libxrandr2:i386 || true
    sudo apt install -y libfreetype6:i386 || true
    sudo apt install -y winbind samba-common samba-libs gnutls-bin || true
    
    # Pre-aceptar licencia de MS Core Fonts
    echo "ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true" | sudo debconf-set-selections
    sudo apt install -y ttf-mscorefonts-installer || true
    
    sudo apt install -y wine32:i386 || true
    sudo apt install -y winetricks || true

    # Instalar winecx
    echo "Instalando motor Winecx..."
    cd "$WORK_DIR"
    sudo dpkg -i winecx.deb || true
    sudo apt install -f -y || true

    # Copiar Prefijo Office a Home del usuario objetivo
    echo "Copiando prefijo de Office 365 (esto puede tomar un momento)..."
    sudo mkdir -p "$TARGET_HOME"
    sudo rsync -ah --progress "$WORK_DIR/MSO365/.Microsoft_Office_365" "$TARGET_HOME/"
    sudo chown -R "$target_user:$target_user" "$TARGET_HOME/.Microsoft_Office_365"
    sudo chmod -R u+rwX "$TARGET_HOME/.Microsoft_Office_365"

    # Copiar iconos
    echo "Copiando iconos..."
    sudo mkdir -p /usr/share/icons/hicolor/256x256/apps
    sudo cp "$WORK_DIR/MSO365/Office2016Icons/"*365.svg /usr/share/icons/hicolor/256x256/apps/
    sudo gtk-update-icon-cache /usr/share/icons/hicolor/

    # Crear lanzadores
    echo "Creando lanzadores..."
    sudo mkdir -p /opt/winecx/launchers
    sudo chmod 755 /opt/winecx/launchers

    create_launcher() {
        local name="$1"
        local exe="$2"

        sudo tee "/opt/winecx/launchers/${name}.sh" > /dev/null <<EOF
#!/bin/bash
set -e
export PATH="/opt/winecx/bin:\$PATH"
export WINEPREFIX="${TARGET_HOME}/.Microsoft_Office_365"
export LANG=es_AR.UTF-8
export WINEDEBUG=-all

app="C:\\\\Program Files\\\\Microsoft Office\\\\root\\\\Office16\\\\${exe}"
/opt/winecx/bin/wineserver -p >/dev/null 2>&1 || true

if [ \$# -eq 0 ]; then
    exec /opt/winecx/bin/wine "\$app"
else
    for file in "\$@"; do
        fullpath=\$(realpath "\$file")
        winpath="Z:\${fullpath//\//\\\\}"
        /opt/winecx/bin/wine "\$app" "\$winpath"
    done
fi
EOF

        sudo chmod +x "/opt/winecx/launchers/${name}.sh"
    }

    create_launcher "word365" "WINWORD.EXE"
    sudo tee /usr/share/applications/word365.desktop > /dev/null <<EOF
[Desktop Entry]
Name=Microsoft Word 365
Comment=Procesador de textos de Microsoft Office 365
Exec=/opt/winecx/launchers/word365.sh %F
Type=Application
StartupNotify=true
Terminal=false
Icon=Word365
Categories=Office;WordProcessor;
MimeType=application/msword;application/vnd.openxmlformats-officedocument.wordprocessingml.document;application/vnd.ms-word.document.macroEnabled.12;application/rtf;text/plain;
EOF

    create_launcher "excel365" "EXCEL.EXE"
    sudo tee /usr/share/applications/excel365.desktop > /dev/null <<EOF
[Desktop Entry]
Name=Microsoft Excel 365
Comment=Hoja de cálculo de Microsoft Office 365
Exec=/opt/winecx/launchers/excel365.sh %F
Type=Application
StartupNotify=true
Terminal=false
Icon=Excel365
Categories=Office;Spreadsheet;
MimeType=application/vnd.ms-excel;application/vnd.openxmlformats-officedocument.spreadsheetml.sheet;application/vnd.ms-excel.sheet.macroEnabled.12;text/csv;
EOF

    create_launcher "powerpoint365" "POWERPNT.EXE"
    sudo tee /usr/share/applications/powerpoint365.desktop > /dev/null <<EOF
[Desktop Entry]
Name=Microsoft PowerPoint 365
Comment=Presentaciones de Microsoft Office 365
Exec=/opt/winecx/launchers/powerpoint365.sh %F
Type=Application
StartupNotify=true
Terminal=false
Icon=Powerpoint365
Categories=Office;Presentation;
MimeType=application/vnd.ms-powerpoint;application/vnd.openxmlformats-officedocument.presentationml.presentation;application/vnd.ms-powerpoint.presentation.macroEnabled.12;
EOF

    create_launcher "outlook365" "OUTLOOK.EXE"
    sudo tee /usr/share/applications/outlook365.desktop > /dev/null <<EOF
[Desktop Entry]
Name=Microsoft Outlook 365
Comment=Cliente de correo electrónico de Microsoft Office 365
Exec=/opt/winecx/launchers/outlook365.sh %F
Type=Application
StartupNotify=true
Terminal=false
Icon=Outlook365
Categories=Office;Email;
MimeType=application/vnd.ms-outlook;application/mbox;message/rfc822;
EOF

    create_launcher "access365" "MSACCESS.EXE"
    sudo tee /usr/share/applications/access365.desktop > /dev/null <<EOF
[Desktop Entry]
Name=Microsoft Access 365
Comment=Base de datos de Microsoft Office 365
Exec=/opt/winecx/launchers/access365.sh %F
Type=Application
StartupNotify=true
Terminal=false
Icon=Access365
Categories=Office;Database;
MimeType=application/vnd.ms-access;application/x-msaccess;
EOF

    create_launcher "publisher365" "MSPUB.EXE"
    sudo tee /usr/share/applications/publisher365.desktop > /dev/null <<EOF
[Desktop Entry]
Name=Microsoft Publisher 365
Comment=Editor de publicaciones de Microsoft Office 365
Exec=/opt/winecx/launchers/publisher365.sh %F
Type=Application
StartupNotify=true
Terminal=false
Icon=Publisher365
Categories=Office;Publishing;
MimeType=application/x-mspublisher;
EOF

    # Actualizar base de datos de aplicaciones
    sudo update-desktop-database /usr/share/applications

    # Reconstruir enlaces a unidades/carpetas
    echo "Reconstruyendo enlaces a unidades..."
    sudo rm -rf "${TARGET_HOME}/.Microsoft_Office_365/dosdevices"
    sudo -u "$target_user" mkdir -p "${TARGET_HOME}/.Microsoft_Office_365/dosdevices"
    sudo -u "$target_user" ln -s ../drive_c "${TARGET_HOME}/.Microsoft_Office_365/dosdevices/c:"
    sudo -u "$target_user" ln -s / "${TARGET_HOME}/.Microsoft_Office_365/dosdevices/z:"
    sudo -u "$target_user" ln -s /dev/null "${TARGET_HOME}/.Microsoft_Office_365/dosdevices/c::"
    sudo -u "$target_user" ln -s /dev/null "${TARGET_HOME}/.Microsoft_Office_365/dosdevices/z::"
    sudo -u "$target_user" ln -s /media "${TARGET_HOME}/.Microsoft_Office_365/dosdevices/d:"
    sudo -u "$target_user" ln -s "${TARGET_HOME}" "${TARGET_HOME}/.Microsoft_Office_365/dosdevices/e:"

    # Reconstruir carpetas de usuario
    sudo -u "$target_user" mkdir -p "${TARGET_HOME}/.Microsoft_Office_365/drive_c/users/crossover"
    sudo -u "$target_user" mkdir -p "${TARGET_HOME}/.Microsoft_Office_365/drive_c/users/crossover/AppData/Local"
    sudo -u "$target_user" mkdir -p "${TARGET_HOME}/.Microsoft_Office_365/drive_c/users/crossover/AppData/Roaming"

    # Actualizar prefijo
    echo "Inicializando prefijo (wineboot)..."
    sudo -u "$target_user" env WINEPREFIX="${TARGET_HOME}/.Microsoft_Office_365" /opt/winecx/bin/wine wineboot -u

    # Instalar fuentes via winetricks
    echo "Instalando fuentes básicas de Wine..."
    sudo -u "$target_user" env WINEPREFIX="${TARGET_HOME}/.Microsoft_Office_365" winetricks -q corefonts
    sudo -u "$target_user" env WINEPREFIX="${TARGET_HOME}/.Microsoft_Office_365" winetricks -q fontsmooth=rgb
    sudo -u "$target_user" env WINEPREFIX="${TARGET_HOME}/.Microsoft_Office_365" winetricks -q fontsmooth-gray
    sudo -u "$target_user" env WINEPREFIX="${TARGET_HOME}/.Microsoft_Office_365" winetricks -q tahoma
    sudo -u "$target_user" env WINEPREFIX="${TARGET_HOME}/.Microsoft_Office_365" winetricks -q fakejapanese

    # Reiniciar prefijo para aplicar cambios
    echo "Reiniciando prefijo de Wine..."
    pkill -9 -u "$target_user" -f wineserver || true
    pkill -9 -u "$target_user" -f wine || true
    pkill -9 -u "$target_user" -f EXCEL.EXE || true
    pkill -9 -u "$target_user" -f WINWORD.EXE || true
    pkill -9 -u "$target_user" -f POWERPNT.EXE || true
    pkill -9 -u "$target_user" -f OUTLOOK.EXE || true
    pkill -9 -u "$target_user" -f MSACCESS.EXE || true
    pkill -9 -u "$target_user" -f MSPUB.EXE || true
    pkill -9 -u "$target_user" -f OFFICEC2RCLIENT.EXE || true
    pkill -9 -u "$target_user" -f OfficeClickToRun.exe || true

    sudo -u "$target_user" env WINEPREFIX="${TARGET_HOME}/.Microsoft_Office_365" /opt/winecx/bin/wineserver -k
    sudo -u "$target_user" env WINEPREFIX="${TARGET_HOME}/.Microsoft_Office_365" /opt/winecx/bin/wineserver -w

    # Copiar fuentes de Office 365
    echo "Copiando fuentes adicionales de Office 365..."
    sudo -u "$target_user" mkdir -p "${TARGET_HOME}/.Microsoft_Office_365/drive_c/windows/Fonts"
    sudo cp "$WORK_DIR/MSO365/Fuentes Office365/"*.ttf "$WORK_DIR/MSO365/Fuentes Office365/"*.TTF "$WORK_DIR/MSO365/Fuentes Office365/"*.ttc "${TARGET_HOME}/.Microsoft_Office_365/drive_c/windows/Fonts/" 2>/dev/null || true
    sudo chown -R "$target_user:$target_user" "${TARGET_HOME}/.Microsoft_Office_365/drive_c/windows/Fonts"

    # Registrar las fuentes
    echo "Registrando fuentes..."
    sudo -u "$target_user" env WINEPREFIX="${TARGET_HOME}/.Microsoft_Office_365" bash -c '
    FONTDIR="$WINEPREFIX/drive_c/windows/Fonts"
    REGFILE="$WINEPREFIX/allfonts.reg"

    echo "REGEDIT4" > "$REGFILE"
    echo "" >> "$REGFILE"
    echo "[HKEY_LOCAL_MACHINE\\Software\\Microsoft\\Windows NT\\CurrentVersion\\Fonts]" >> "$REGFILE"

    for f in "$FONTDIR"/*.ttf "$FONTDIR"/*.TTF "$FONTDIR"/*.otf "$FONTDIR"/*.OTF; do
        [ -e "$f" ] || continue
        base=$(basename "$f")
        name="${base%.*}"

        label=$(echo "$name" | sed "s/_/ /g" | sed "s/Regular//g" )

        echo "\"$label (TrueType)\"=\"${base}\"" >> "$REGFILE"
    done

    /opt/winecx/bin/wine regedit "$REGFILE"
    '

    # Limpiar directorio temporal MSO365 extraído (dejamos los .zip y .deb como cache)
    echo "Limpiando directorio temporal de extracción..."
    sudo rm -rf "$WORK_DIR/MSO365"

    echo "--- ¡Listo! Microsoft Office 365 se ha instalado correctamente para el usuario $target_user ---"
    read -p "Presione [Enter] para continuar..."
}


# Función para desinstalar Microsoft Office 365
uninstall_office() {
    echo "--- Iniciando desinstalación de Microsoft Office 365 ---"

    read -p "Ingrese el nombre del usuario de Linux al que desea desinstalar Office: " target_user
    if [ -z "$target_user" ]; then
        echo "Error: El nombre de usuario no puede estar vacío."
        return 1
    fi

    if [ "$target_user" = "root" ]; then
        TARGET_HOME="/root"
    else
        TARGET_HOME="/home/$target_user"
    fi

    # Cerrar todos los procesos activos de Wine o Office para el usuario
    echo "Cerrando procesos de Office y Wine para el usuario $target_user..."
    pkill -9 -u "$target_user" -f wineserver || true
    pkill -9 -u "$target_user" -f wine || true
    pkill -9 -u "$target_user" -f EXCEL.EXE || true
    pkill -9 -u "$target_user" -f WINWORD.EXE || true
    pkill -9 -u "$target_user" -f POWERPNT.EXE || true
    pkill -9 -u "$target_user" -f OUTLOOK.EXE || true
    pkill -9 -u "$target_user" -f MSACCESS.EXE || true
    pkill -9 -u "$target_user" -f MSPUB.EXE || true
    pkill -9 -u "$target_user" -f OFFICEC2RCLIENT.EXE || true
    pkill -9 -u "$target_user" -f OfficeClickToRun.exe || true

    # Eliminar el prefijo
    if [ -d "${TARGET_HOME}/.Microsoft_Office_365" ]; then
        echo "Eliminando prefijo de Office 365..."
        sudo rm -rf "${TARGET_HOME}/.Microsoft_Office_365"
    fi

    # Preguntar si eliminar el motor winecx
    read -p "¿Desea eliminar el motor Winecx del sistema? (Esto afectará a todos los usuarios) (s/N): " remove_engine
    if [[ "$remove_engine" =~ ^[sS]$ ]]; then
        if [ -d "/opt/winecx" ]; then
            echo "Eliminando motor winecx..."
            sudo rm -rf /opt/winecx
        fi
    fi

    # Eliminar lanzadores
    echo "Eliminando accesos directos..."
    sudo rm -f /usr/share/applications/word365.desktop
    sudo rm -f /usr/share/applications/excel365.desktop
    sudo rm -f /usr/share/applications/powerpoint365.desktop
    sudo rm -f /usr/share/applications/outlook365.desktop
    sudo rm -f /usr/share/applications/access365.desktop
    sudo rm -f /usr/share/applications/publisher365.desktop
    sudo update-desktop-database /usr/share/applications

    # Eliminar iconos svg
    echo "Eliminando iconos de Office..."
    sudo rm -f "/usr/share/icons/hicolor/256x256/apps/"*365.svg
    sudo gtk-update-icon-cache /usr/share/icons/hicolor/

    echo "--- ¡Listo! Microsoft Office 365 ha sido desinstalado para el usuario $target_user ---"
    read -p "Presione [Enter] para continuar..."
}


# Función para cambiar hostname, regenerar machine-id y desactivar IPv6
configure_host_identity() {
    echo "--- Configuración de identidad del equipo y red (IPv6) ---"

    read -rp "Nuevo hostname (ej. TE0184): " NEW_HOST
    if [[ ! "$NEW_HOST" =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$ ]]; then
        echo "Error: Hostname inválido: '$NEW_HOST'"
        read -p "Presione [Enter] para continuar..."
        return 1
    fi

    OLD_HOST="$(hostname)"

    echo "[1/5] Regenerando /etc/machine-id..."
    sudo rm -f /etc/machine-id /var/lib/dbus/machine-id
    sudo systemd-machine-id-setup
    sudo mkdir -p /var/lib/dbus
    sudo ln -sf /etc/machine-id /var/lib/dbus/machine-id

    echo "[2/5] Cambiando hostname ($OLD_HOST -> $NEW_HOST)..."
    sudo hostnamectl set-hostname "$NEW_HOST"

    echo "[3/5] Actualizando /etc/hosts..."
    if sudo grep -qE '^127\.0\.1\.1\s' /etc/hosts; then
        sudo sed -i "s/^127\.0\.1\.1.*/127.0.1.1\t$NEW_HOST/" /etc/hosts
    else
        echo -e "127.0.1.1\t$NEW_HOST" | sudo tee -a /etc/hosts >/dev/null
    fi

    echo "[4/5] Desactivando avahi-daemon..."
    sudo systemctl disable --now avahi-daemon.socket avahi-daemon.service 2>/dev/null || true

    echo "[5/5] Desactivando IPv6 (sysctl + NetworkManager)..."
    sudo tee /etc/sysctl.d/99-disable-ipv6.conf >/dev/null <<'EOF'
net.ipv6.conf.all.disable_ipv6 = 1
net.ipv6.conf.default.disable_ipv6 = 1
net.ipv6.conf.lo.disable_ipv6 = 1
EOF
    sudo sysctl --system >/dev/null

    if command -v nmcli >/dev/null 2>&1; then
        while IFS=: read -r uuid type; do
            [[ -z "$uuid" || "$type" == "loopback" ]] && continue
            sudo nmcli connection modify "$uuid" ipv6.method disabled || true
        done < <(nmcli -t -f UUID,TYPE connection show)
    fi

    echo "Listo. machine-id: $(cat /etc/machine-id) | hostname: $(hostname)"
    echo "IPv6 desactivado: $(sysctl -n net.ipv6.conf.all.disable_ipv6)"
    echo "Recomendación: reinicia la PC para que todos los servicios tomen el nuevo hostname y machine-id."
    read -p "Presione [Enter] para continuar..."
}


# Función para instalar wallpaper con datos del equipo (BGInfo HSB)
install_bginfo() {
    local auto_mode=0
    [ "${1:-}" = "--auto" ] && auto_mode=1

    echo "--- Instalando Wallpaper con datos del equipo (HSB BGInfo) ---"

    local default_user="${SUDO_USER:-$(logname 2>/dev/null || echo "$USER")}"
    if [ "$default_user" = "root" ]; then
        local first_user
        first_user="$(awk -F: '$3>=1000 && $3<65534 {print $1; exit}' /etc/passwd)"
        [ -n "$first_user" ] && default_user="$first_user"
    fi

    local target_user
    if [ "$auto_mode" -eq 1 ]; then
        target_user="$default_user"
    else
        read -rp "Usuario de Linux donde se aplicará el fondo [$default_user]: " target_user
        target_user="${target_user:-$default_user}"
    fi

    if ! id "$target_user" &>/dev/null; then
        echo "Error: El usuario '$target_user' no existe en este sistema."
        [ "$auto_mode" -eq 0 ] && read -p "Presione [Enter] para continuar..."
        return 1
    fi

    local target_home target_group target_uid
    target_home="$(getent passwd "$target_user" | cut -d: -f6)"
    target_group="$(id -gn "$target_user")"
    target_uid="$(id -u "$target_user")"

    if [ -f "${target_home}/.local/bin/hsb-bginfo.py" ] && [ -f "${target_home}/.config/systemd/user/hsb-bginfo.timer" ]; then
        echo "[OK] HSB BGInfo ya está instalado para '${target_user}'. Omitiendo instalación."
        [ "$auto_mode" -eq 0 ] && read -p "Presione [Enter] para continuar..."
        return 0
    fi

    echo "[1/4] Instalando dependencias (python3-pil, fonts-dejavu-core, x11-xserver-utils)..."
    sudo apt-get update -y
    sudo apt-get install -y python3 python3-pil fonts-dejavu-core x11-xserver-utils iproute2

    echo "[2/4] Creando script ${target_home}/.local/bin/hsb-bginfo.py..."
    sudo -u "$target_user" mkdir -p "${target_home}/.local/bin" "${target_home}/.config/systemd/user"

    cat <<'EOF' | sudo tee "${target_home}/.local/bin/hsb-bginfo.py" >/dev/null
#!/usr/bin/env python3
"""Genera un wallpaper con datos de asistencia remota (hostname, usuario, IPs)
sin sobrescribir el fondo original del usuario."""

import datetime
import getpass
import os
import re
import socket
import subprocess
import urllib.parse
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageOps

CACHE_DIR = Path.home() / ".cache" / "hsb-bginfo"
ORIG_FILE = CACHE_DIR / "original_uri"
OUT_FILE = CACHE_DIR / "wallpaper_actual.png"


def get_desktop() -> str:
    desk = os.environ.get("XDG_CURRENT_DESKTOP", "").lower()
    if desk:
        return desk
    if subprocess.run(["pgrep", "-u", getpass.getuser(), "-x", "xfce4-session"], capture_output=True).returncode == 0:
        return "xfce"
    if subprocess.run(["pgrep", "-u", getpass.getuser(), "-x", "cinnamon"], capture_output=True).returncode == 0:
        return "cinnamon"
    if subprocess.run(["pgrep", "-u", getpass.getuser(), "-x", "mate-session"], capture_output=True).returncode == 0:
        return "mate"
    return ""


def get_current_wallpaper() -> str:
    desk = get_desktop()
    if "cinnamon" in desk:
        res = subprocess.run(
            ["gsettings", "get", "org.cinnamon.desktop.background", "picture-uri"],
            capture_output=True, text=True, check=False
        )
        return res.stdout.strip().strip("'")
    if "mate" in desk:
        res = subprocess.run(
            ["gsettings", "get", "org.mate.background", "picture-filename"],
            capture_output=True, text=True, check=False
        )
        val = res.stdout.strip().strip("'")
        return f"file://{val}" if val and not val.startswith("file://") else val
    if "xfce" in desk:
        res = subprocess.run(
            ["xfconf-query", "-c", "xfce4-desktop", "-l"],
            capture_output=True, text=True, check=False
        )
        for line in res.stdout.splitlines():
            if line.endswith("/last-image"):
                val = subprocess.run(
                    ["xfconf-query", "-c", "xfce4-desktop", "-p", line],
                    capture_output=True, text=True, check=False
                ).stdout.strip()
                if val:
                    return f"file://{val}" if not val.startswith("file://") else val
    return ""


def set_wallpaper(path: Path) -> None:
    desk = get_desktop()
    uri = f"file://{path}"
    if "cinnamon" in desk:
        subprocess.run(
            ["gsettings", "set", "org.cinnamon.desktop.background", "picture-uri", uri],
            check=False
        )
    elif "mate" in desk:
        subprocess.run(
            ["gsettings", "set", "org.mate.background", "picture-filename", str(path)],
            check=False
        )
    elif "xfce" in desk:
        res = subprocess.run(
            ["xfconf-query", "-c", "xfce4-desktop", "-l"],
            capture_output=True, text=True, check=False
        )
        for line in res.stdout.splitlines():
            if line.endswith("/last-image"):
                subprocess.run(
                    ["xfconf-query", "-c", "xfce4-desktop", "-p", line, "-s", str(path)],
                    check=False
                )


def uri_to_path(uri: str) -> Path:
    if uri.startswith("file://"):
        return Path(urllib.parse.unquote(uri[7:]))
    return Path(uri)


def get_active_ips() -> list[tuple[str, str]]:
    res = subprocess.run(
        ["ip", "-4", "-br", "addr", "show", "scope", "global"],
        capture_output=True, text=True, check=False
    )
    ips: list[tuple[str, str]] = []
    for line in res.stdout.splitlines():
        parts = line.split()
        if len(parts) < 3:
            continue
        iface = parts[0].split("@")[0]
        state = parts[1]
        if state == "DOWN":
            continue
        if not re.match(r"^(en|eth|wl|tailscale|wg|tun|wt)", iface):
            continue
        addr_list = [a.split("/")[0] for a in parts[2:]]
        ips.append((iface, ", ".join(addr_list)))
    return ips


def get_screen_size() -> tuple[int, int]:
    res = subprocess.run(["xrandr", "--current"], capture_output=True, text=True, check=False)
    for line in res.stdout.splitlines():
        if "*" in line:
            m = re.search(r"(\d+)x(\d+)", line)
            if m:
                return int(m.group(1)), int(m.group(2))
    return 1920, 1080


def load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = (
        ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
         "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"]
        if bold else
        ["/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
         "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"]
    )
    for p in candidates:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def main() -> None:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)

    current_uri = get_current_wallpaper()
    out_uri = f"file://{OUT_FILE}"

    if current_uri and current_uri != out_uri:
        ORIG_FILE.write_text(current_uri, encoding="utf-8")

    orig_uri = ORIG_FILE.read_text(encoding="utf-8").strip() if ORIG_FILE.exists() else current_uri
    orig_path = uri_to_path(orig_uri) if orig_uri else None

    screen_w, screen_h = get_screen_size()
    if not orig_path or not orig_path.exists():
        img = Image.new("RGBA", (screen_w, screen_h), (24, 30, 38, 255))
    else:
        img = Image.open(orig_path).convert("RGBA")
        img = ImageOps.fit(img, (screen_w, screen_h), method=Image.Resampling.LANCZOS)

    w, h = img.size
    scale = max(1.0, min(w / 1920.0, h / 1080.0))
    font_title = load_font(int(20 * scale), bold=True)
    font_body = load_font(int(17 * scale), bold=False)

    hostname = socket.gethostname()
    user = getpass.getuser()
    ips = get_active_ips()
    now = datetime.datetime.now().strftime("%d/%m/%Y %H:%M")

    lines = [
        ("Asistencia Remota HSB", True),
        (f"Equipo: {hostname}", False),
        (f"Usuario: {user}", False),
    ]
    if ips:
        for iface, ip_str in ips:
            lines.append((f"IP ({iface}): {ip_str}", False))
    else:
        lines.append(("IP: Sin conexión", False))
    lines.append((f"Actualizado: {now}", False))

    overlay = Image.new("RGBA", img.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)

    pad_x = int(18 * scale)
    pad_y = int(14 * scale)
    line_gap = int(6 * scale)
    margin = int(28 * scale)

    max_w = 0
    total_h = 0
    heights = []
    for text, is_title in lines:
        f = font_title if is_title else font_body
        bbox = draw.textbbox((0, 0), text, font=f)
        tw = bbox[2] - bbox[0]
        th = bbox[3] - bbox[1]
        max_w = max(max_w, tw)
        heights.append(th)
        total_h += th + line_gap
    total_h -= line_gap

    box_w = max_w + pad_x * 2
    box_h = total_h + pad_y * 2
    x0 = w - box_w - margin
    y0 = margin
    x1 = w - margin
    y1 = y0 + box_h

    draw.rounded_rectangle(
        [x0, y0, x1, y1],
        radius=int(12 * scale),
        fill=(15, 20, 28, 175),
        outline=(110, 170, 255, 160),
        width=max(1, int(1.5 * scale)),
    )

    cy = y0 + pad_y
    for (text, is_title), th in zip(lines, heights):
        f = font_title if is_title else font_body
        color = (140, 200, 255, 255) if is_title else (240, 244, 248, 255)
        draw.text((x0 + pad_x, cy), text, font=f, fill=color)
        cy += th + line_gap

    combined = Image.alpha_composite(img, overlay).convert("RGB")
    combined.save(OUT_FILE, "PNG")
    set_wallpaper(OUT_FILE)


if __name__ == "__main__":
    main()
EOF
    sudo chmod 755 "${target_home}/.local/bin/hsb-bginfo.py"
    sudo chown "${target_user}:${target_group}" "${target_home}/.local/bin/hsb-bginfo.py"

    echo "[3/4] Creando servicio y timer systemd de usuario..."
    cat <<'EOF' | sudo tee "${target_home}/.config/systemd/user/hsb-bginfo.service" >/dev/null
[Unit]
Description=Actualiza el wallpaper con informacion de asistencia remota HSB

[Service]
Type=oneshot
ExecStart=%h/.local/bin/hsb-bginfo.py
EOF

    cat <<'EOF' | sudo tee "${target_home}/.config/systemd/user/hsb-bginfo.timer" >/dev/null
[Unit]
Description=Timer cada 5 minutos para HSB BGInfo Wallpaper

[Timer]
OnBootSec=15s
OnUnitActiveSec=5min
Persistent=true

[Install]
WantedBy=timers.target
EOF

    sudo chown -R "${target_user}:${target_group}" "${target_home}/.config/systemd/user"

    echo "[4/4] Habilitando y ejecutando hsb-bginfo..."
    if [ -S "/run/user/${target_uid}/bus" ]; then
        sudo -u "$target_user" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/${target_uid}/bus" \
            systemctl --user daemon-reload
        sudo -u "$target_user" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/${target_uid}/bus" \
            systemctl --user enable --now hsb-bginfo.timer
        sudo -u "$target_user" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/${target_uid}/bus" \
            systemctl --user start hsb-bginfo.service || true
    else
        sudo -u "$target_user" mkdir -p "${target_home}/.config/systemd/user/timers.target.wants"
        sudo -u "$target_user" ln -sf ../hsb-bginfo.timer "${target_home}/.config/systemd/user/timers.target.wants/hsb-bginfo.timer"
        echo "Nota: No hay sesión gráfica/DBus activa para '${target_user}'. El timer quedó habilitado para el próximo inicio de sesión."
    fi

    echo "¡Listo! HSB BGInfo instalado (actualización automática cada 5 minutos)."
    [ "$auto_mode" -eq 0 ] && read -p "Presione [Enter] para continuar..."
    return 0
}



install_sicdoc() {
    echo "Instalando SIC DOC (Wine 32-bit + FreeTDS ODBC)..."
    local tmp_sc="/tmp/instalar_sicdoc_linux.sh"
    if curl -fsSL "https://raw.githubusercontent.com/kryptyko/hsb/main/instalar_sicdoc_linux.sh" -o "$tmp_sc"; then
        sudo bash "$tmp_sc"
        rm -f "$tmp_sc"
    elif [ -f "/mnt/bernardo1/SISTEMAS/New_SiCDoc/instalar_sicdoc_linux.sh" ]; then
        sudo bash "/mnt/bernardo1/SISTEMAS/New_SiCDoc/instalar_sicdoc_linux.sh"
    else
        echo "[ERROR] No se pudo descargar instalar_sicdoc_linux.sh desde GitHub ni desde /mnt/bernardo1."
    fi
    read -p "Presione [Enter] para continuar..."
}


install_compras() {
    echo "Instalando COMPRAS HSB (FoxPro 2.6 + Fuentes Windows)..."
    local tmp_sc="/tmp/instalar_compras_linux.sh"
    if curl -fsSL "https://raw.githubusercontent.com/kryptyko/hsb/main/instalar_compras_linux.sh" -o "$tmp_sc"; then
        sudo bash "$tmp_sc"
        rm -f "$tmp_sc"
    else
        echo "[ERROR] No se pudo descargar instalar_compras_linux.sh desde GitHub."
    fi
    read -p "Presione [Enter] para continuar..."
}

# ==============================================================================
# Módulo de Relevamiento y Configuración Guiada (sin requerir sudo de entrada)
# ==============================================================================
_rel_obtener_hostname() {
    hostname 2>/dev/null || cat /etc/hostname 2>/dev/null || echo "Desconocido"
}

_rel_obtener_os() {
    if [ -f /etc/os-release ]; then
        grep -E '^PRETTY_NAME=' /etc/os-release | cut -d= -f2- | tr -d '"'
    else
        uname -srm
    fi
}

_rel_obtener_machine_id() {
    if [ -s /etc/machine-id ]; then
        tr -d '[:space:]' < /etc/machine-id
    else
        echo "NO_DEFINIDO"
    fi
}

_rel_obtener_ipv6() {
    local val
    val=$(cat /proc/sys/net/ipv6/conf/all/disable_ipv6 2>/dev/null || echo "?")
    if [ "$val" = "1" ]; then
        echo "DESACTIVADO"
    elif [ "$val" = "0" ]; then
        echo "ACTIVADO"
    else
        echo "DESCONOCIDO"
    fi
}

_rel_obtener_gateway() {
    ip -4 route show default 2>/dev/null | awk '{print $3; exit}' || echo "Sin gateway"
}

_rel_obtener_interfaces() {
    local path iface state mac ipv4 ipv6
    for path in /sys/class/net/*; do
        iface=$(basename "$path")
        case "$iface" in
            lo|docker*|veth*|br-*|virbr*|tun*|tap*) continue ;;
        esac
        state=$(cat "$path/operstate" 2>/dev/null || echo "?")
        mac=$(cat "$path/address" 2>/dev/null || echo "Sin MAC")
        ipv4=$(ip -4 -o addr show dev "$iface" 2>/dev/null | awk '{print $4}' | paste -sd "," -)
        ipv6=$(ip -6 -o addr show dev "$iface" scope global 2>/dev/null | awk '{print $4}' | paste -sd "," -)
        [ -z "$ipv4" ] && ipv4="Sin IP"
        [ -z "$ipv6" ] && ipv6="Ninguna"
        echo "${iface}|${state}|${mac}|${ipv4}|${ipv6}"
    done
}

_rel_pedir_root() {
    if [ "$(id -u)" -eq 0 ]; then
        return 0
    fi
    echo ""
    echo -e "\033[1;33m[!] Esta acción requiere permisos de administrador (root).\033[0m"
    echo "    (Para solo ver los datos y guardar el reporte no hace falta root)."
    echo ""
    local resp script_abs
    read -r -p "¿Querés ingresar como root ahora para hacer cambios? [s/N]: " resp
    if [[ "$resp" =~ ^[sS]$ ]]; then
        script_abs="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
        if groups 2>/dev/null | grep -qwE 'sudo|wheel|admin'; then
            if sudo bash "$script_abs" --relevamiento; then
                return 2
            fi
        else
            echo "Ingresá la contraseña de root:"
            if su -c "bash \"$script_abs\" --relevamiento" root; then
                return 2
            fi
        fi
        echo -e "\033[0;31m[ERROR] No se pudo obtener permisos de root.\033[0m"
    fi
    return 1
}

_rel_mostrar_resumen() {
    clear 2>/dev/null || true
    echo -e "\033[0;36m================================================================\033[0m"
    echo -e "\033[1m        RELEVAMIENTO Y CONFIGURACIÓN DE PC - ENFERMERÍAS        \033[0m"
    echo -e "\033[0;36m================================================================\033[0m"
    if [ "$(id -u)" -eq 0 ]; then
        echo -e "\033[1mPermisos   :\033[0m \033[0;32mADMINISTRADOR (root) - Puede ver y modificar\033[0m"
    else
        echo -e "\033[1mPermisos   :\033[0m \033[1;33mSOLO LECTURA (sin root) - Solo relevamiento\033[0m"
    fi
    echo -e "\033[1mFecha/Hora :\033[0m $(date '+%Y-%m-%d %H:%M:%S')"
    echo -e "\033[1mSistema    :\033[0m $(_rel_obtener_os)"
    echo -e "\033[1mHostname   :\033[0m \033[0;32m$(_rel_obtener_hostname)\033[0m"
    echo -e "\033[1mMachine-ID :\033[0m $(_rel_obtener_machine_id)"

    local ipv6_est
    ipv6_est=$(_rel_obtener_ipv6)
    if [ "$ipv6_est" = "DESACTIVADO" ]; then
        echo -e "\033[1mEstado IPv6:\033[0m \033[0;32mDESACTIVADO\033[0m"
    else
        echo -e "\033[1mEstado IPv6:\033[0m \033[0;31mACTIVADO (Se recomienda desactivar)\033[0m"
    fi

    echo -e "\033[1mGateway    :\033[0m $(_rel_obtener_gateway)"
    echo -e "\033[0;36m----------------------------------------------------------------\033[0m"
    echo -e "\033[1mInterfaces de Red:\033[0m"

    local hay_red=0
    while IFS='|' read -r iface state mac ipv4 ipv6; do
        hay_red=1
        if [ "$state" = "up" ]; then
            echo -e "  * \033[1m$iface\033[0m [\033[0;32mCONECTADA\033[0m]"
        else
            echo -e "  * \033[1m$iface\033[0m [\033[1;33m$state\033[0m]"
        fi
        echo -e "    MAC  : \033[0;36m$mac\033[0m"
        echo -e "    IPv4 : \033[0;32m$ipv4\033[0m"
        if [ "$ipv6" != "Ninguna" ]; then
            echo -e "    IPv6 : \033[0;31m$ipv6\033[0m"
        fi
    done < <(_rel_obtener_interfaces)

    if [ "$hay_red" -eq 0 ]; then
        echo "  No se detectaron placas de red físicas."
    fi
    echo -e "\033[0;36m================================================================\033[0m"
}

_rel_cambiar_hostname() {
    local actual nuevo
    actual=$(_rel_obtener_hostname)
    echo ""
    echo "--- CAMBIAR NOMBRE DE LA PC (HOSTNAME) ---"
    echo "Nombre actual: $actual"
    echo "Reglas: minúsculas, números y guion medio (-). Sin espacios. Ej: enf-guardia-01"
    read -r -p "Escribí el nuevo nombre (vacío para cancelar): " nuevo
    nuevo=$(echo "$nuevo" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')

    [ -z "$nuevo" ] && { echo "Cancelado."; return 0; }
    if ! [[ "$nuevo" =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]]; then
        echo -e "\033[0;31m[ERROR] Nombre inválido: '$nuevo'.\033[0m"
        return 1
    fi
    if [ "$nuevo" = "$actual" ]; then
        echo "El nombre ya es '$nuevo'."
        return 0
    fi

    if command -v hostnamectl >/dev/null 2>&1; then
        hostnamectl set-hostname "$nuevo"
    else
        echo "$nuevo" > /etc/hostname
        hostname "$nuevo"
    fi

    if [ -f /etc/hosts ]; then
        cp /etc/hosts "/etc/hosts.bak.$(date +%Y%m%d%H%M%S)"
        if grep -qE "^127\.0\.1\.1[[:space:]]" /etc/hosts; then
            sed -i -E "s/^127\.0\.1\.1[[:space:]].*/127.0.1.1\t${nuevo}/" /etc/hosts
        else
            echo -e "127.0.1.1\t${nuevo}" >> /etc/hosts
        fi
    fi
    echo -e "\033[0;32m[OK] Hostname cambiado de '$actual' a '$nuevo'.\033[0m"
    REL_ACCIONES+=("Hostname:$actual->$nuevo")
    REL_REINICIO=1
}

_rel_desactivar_ipv6() {
    echo ""
    echo "--- DESACTIVAR IPv6 ---"
    if [ "$(_rel_obtener_ipv6)" = "DESACTIVADO" ]; then
        echo -e "\033[0;32m[OK] IPv6 ya está DESACTIVADO.\033[0m"
        return 0
    fi

    cat << 'EOF' > /etc/sysctl.d/99-desactivar-ipv6.conf
net.ipv6.conf.all.disable_ipv6 = 1
net.ipv6.conf.default.disable_ipv6 = 1
net.ipv6.conf.lo.disable_ipv6 = 1
EOF
    sysctl -p /etc/sysctl.d/99-desactivar-ipv6.conf >/dev/null 2>&1 || sysctl --system >/dev/null 2>&1

    if command -v nmcli >/dev/null 2>&1 && systemctl is-active --quiet NetworkManager 2>/dev/null; then
        while IFS= read -r uuid; do
            [ -n "$uuid" ] && nmcli connection modify "$uuid" ipv6.method disabled >/dev/null 2>&1 || true
        done < <(nmcli -t -f UUID connection show 2>/dev/null)
    fi

    if [ "$(_rel_obtener_ipv6)" = "DESACTIVADO" ]; then
        echo -e "\033[0;32m[OK] IPv6 desactivado correctamente.\033[0m"
    else
        echo -e "\033[1;33m[!] Guardado en /etc/sysctl.d/99-desactivar-ipv6.conf (se aplicará al reiniciar).\033[0m"
        REL_REINICIO=1
    fi
    REL_ACCIONES+=("IPv6_Desactivado")
}

_rel_regenerar_machine_id() {
    echo ""
    echo "--- REGENERAR MACHINE-ID (PC CLONADA) ---"
    echo "Machine-ID actual: $(_rel_obtener_machine_id)"
    read -r -p "Hacé esto SOLO si esta PC fue clonada. ¿Generar nuevo Machine-ID? [s/N]: " resp
    [[ ! "$resp" =~ ^[sS]$ ]] && { echo "Cancelado."; return 0; }

    rm -f /etc/machine-id
    if command -v systemd-machine-id-setup >/dev/null 2>&1; then
        systemd-machine-id-setup >/dev/null 2>&1
    elif command -v dbus-uuidgen >/dev/null 2>&1; then
        dbus-uuidgen --ensure=/etc/machine-id
    else
        tr -dc 'a-f0-9' < /dev/urandom | head -c 32 > /etc/machine-id
        echo "" >> /etc/machine-id
    fi

    if [ -e /var/lib/dbus/machine-id ] && [ ! -L /var/lib/dbus/machine-id ]; then
        rm -f /var/lib/dbus/machine-id
        ln -sf /etc/machine-id /var/lib/dbus/machine-id
    fi

    echo -e "\033[0;32m[OK] Nuevo Machine-ID:\033[0m $(_rel_obtener_machine_id)"
    REL_ACCIONES+=("MachineID_Regenerado")
    REL_REINICIO=1
}

_rel_cargar_notas() {
    echo ""
    echo "--- DATOS DEL LUGAR Y OBSERVACIONES ---"
    echo "(Dejá vacío o presioná ENTER si no aplica o querés mantener el actual)"
    local inp
    read -r -p "Oficina / Sector [${REL_OFICINA:-ej. Enfermería Guardia}]: " inp
    [ -n "$inp" ] && REL_OFICINA="$inp"

    read -r -p "Switch / Boca de red [${REL_SWITCH:-ej. SW-Guardia pto 12}]: " inp
    [ -n "$inp" ] && REL_SWITCH="$inp"

    read -r -p "Observaciones [${REL_OBS:-ninguna}]: " inp
    [ -n "$inp" ] && REL_OBS="$inp"
}

_rel_guardar_reporte() {
    local fecha host os mid ipv6_est gw macs ips acciones_str
    local ofi sw obs ofi_csv sw_csv obs_csv
    local local_dir csv_local txt_local

    if [ -z "$REL_OFICINA" ] && [ -z "$REL_SWITCH" ] && [ -z "$REL_OBS" ]; then
        local resp_notas
        read -r -p "¿Querés agregar Oficina, Switch u Observaciones antes de guardar? [S/n]: " resp_notas
        [[ ! "$resp_notas" =~ ^[nN]$ ]] && _rel_cargar_notas
    fi

    fecha=$(date '+%Y-%m-%d %H:%M:%S')
    host=$(_rel_obtener_hostname)
    os=$(_rel_obtener_os)
    mid=$(_rel_obtener_machine_id)
    ipv6_est=$(_rel_obtener_ipv6)
    gw=$(_rel_obtener_gateway)
    macs=$(_rel_obtener_interfaces | awk -F'|' '{print $1":"$3}' | paste -sd "; " -)
    ips=$(_rel_obtener_interfaces | awk -F'|' '{print $1":"$4}' | paste -sd "; " -)
    [ -z "$macs" ] && macs="Ninguna"
    [ -z "$ips" ] && ips="Ninguna"

    if [ ${#REL_ACCIONES[@]} -eq 0 ]; then
        acciones_str="Solo_Relevamiento"
    else
        acciones_str=$(IFS=';'; echo "${REL_ACCIONES[*]}")
    fi

    ofi="${REL_OFICINA:-Sin especificar}"
    sw="${REL_SWITCH:-Sin especificar}"
    obs="${REL_OBS:-Ninguna}"
    # Escapar comillas dobles para CSV válido
    ofi_csv="${ofi//\"/\'}"
    sw_csv="${sw//\"/\'}"
    obs_csv="${obs//\"/\'}"

    local csv_header="Fecha,Hostname,Oficina,Switch_Puerto,IPs,MACs,IPv6,Gateway,MachineID,SO,Acciones,Observaciones"
    local csv_row="\"$fecha\",\"$host\",\"$ofi_csv\",\"$sw_csv\",\"$ips\",\"$macs\",\"$ipv6_est\",\"$gw\",\"$mid\",\"$os\",\"$acciones_str\",\"$obs_csv\""

    # 1. Guardar localmente en $HOME (o /tmp si no tiene escritura)
    local_dir="${HOME:-/tmp}"
    [ ! -w "$local_dir" ] && local_dir="/tmp"
    csv_local="$local_dir/relevamiento_enfermerias.csv"
    txt_local="$local_dir/relevamiento_${host}_$(date +%Y%m%d_%H%M%S).txt"

    [ ! -f "$csv_local" ] && echo "$csv_header" > "$csv_local"
    echo "$csv_row" >> "$csv_local"

    {
        echo "=========================================="
        echo "REPORTE DE PC - ENFERMERIA"
        echo "=========================================="
        echo "Fecha        : $fecha"
        echo "Hostname     : $host"
        echo "Oficina      : $ofi"
        echo "Switch/Boca  : $sw"
        echo "Sistema      : $os"
        echo "Machine-ID   : $mid"
        echo "IPv6         : $ipv6_est"
        echo "Gateway      : $gw"
        echo "Acciones     : $acciones_str"
        echo "Observaciones: $obs"
        echo "------------------------------------------"
        _rel_obtener_interfaces | while IFS='|' read -r iface state mac ipv4 ipv6; do
            echo "  - $iface ($state) | MAC: $mac | IPv4: $ipv4 | IPv6: $ipv6"
        done
        echo "=========================================="
    } > "$txt_local"

    echo ""
    echo -e "\033[0;32m[OK] Reporte guardado localmente:\033[0m"
    echo "  * $txt_local"
    echo "  * $csv_local"

    # 2. Enviar en línea a Google Sheets (Apps Script Webhook)
    local webhook_url="https://script.google.com/macros/s/AKfycbyx22_EIJEB8_RCK8H7q6xntsChyN56MdUrUJQFvES_RHIKDreH6YaFCUhgxptA4x-HoQ/exec"
    local tecnico_user="${SUDO_USER:-${USER:-root}}"
    local redes_fmt
    redes_fmt=$(_rel_obtener_interfaces | awk -F'|' '
        {
            iface=$1; state=$2; mac=$3; ip4=$4
            line = iface " (" state "): " ip4
            if (mac != "" && mac != "N/A") line = line " | MAC: " mac
            print line
        }')
    [ -z "$redes_fmt" ] && redes_fmt="Sin interfaces"
    redes_fmt="${redes_fmt}"$'\n'"GW: ${gw} | IPv6: ${ipv6_est}"

    if command -v curl &>/dev/null; then
        local resp_gs
        resp_gs=$(curl -fsSL --max-time 10 \
            --data-urlencode "hostname=$host" \
            --data-urlencode "usuario=$tecnico_user" \
            --data-urlencode "ip=$redes_fmt" \
            --data-urlencode "so=$os (MID: $mid)" \
            --data-urlencode "sector=$ofi (Switch: $sw)" \
            --data-urlencode "tecnico=$tecnico_user" \
            --data-urlencode "observaciones=$obs | Acciones: $acciones_str" \
            "$webhook_url" 2>/dev/null)
        if echo "$resp_gs" | grep -q '"ok":true'; then
            echo -e "\033[0;32m[OK] Relevamiento enviado en línea a Google Sheets.\033[0m"
        else
            echo -e "\033[1;33m[AVISO] No se pudo enviar a Google Sheets (sin internet o error de red). El respaldo local se guardó.\033[0m"
        fi
    fi
    REL_GUARDADO=1
}

relevamiento_enfermeria() {
    REL_ACCIONES=()
    REL_REINICIO=0
    REL_GUARDADO=0
    REL_OFICINA=""
    REL_SWITCH=""
    REL_OBS=""
    local opcion rc

    while true; do
        _rel_mostrar_resumen
        if [ -n "$REL_OFICINA" ] || [ -n "$REL_SWITCH" ] || [ -n "$REL_OBS" ]; then
            echo -e "\033[1mOficina    :\033[0m ${REL_OFICINA:-Sin especificar} | \033[1mSwitch:\033[0m ${REL_SWITCH:-Sin especificar}"
            echo -e "\033[1mObservación:\033[0m ${REL_OBS:-Ninguna}"
            echo -e "\033[0;36m================================================================\033[0m"
        fi
        echo ""
        echo "1) Asistente guiado (revisa nombre, IPv6, PC clonada y notas)"
        echo "2) Cambiar nombre de la PC (Hostname)"
        echo "3) Desactivar IPv6"
        echo "4) Cambiar Machine-ID (solo si la PC es clonada)"
        echo "5) Cargar Oficina, Switch y Observaciones"
        echo "6) Guardar reporte ahora"
        echo "0) Guardar reporte y Salir"
        echo ""
        read -r -p "Elegí una opción [0-6]: " opcion

        case "$opcion" in
            1|2|3|4)
                _rel_pedir_root
                rc=$?
                [ "$rc" -eq 2 ] && return 0
                if [ "$rc" -eq 0 ]; then
                    case "$opcion" in
                        1)
                            echo ""
                            read -r -p "1) ¿Cambiar el nombre actual ($(_rel_obtener_hostname))? [s/N]: " r1
                            [[ "$r1" =~ ^[sS]$ ]] && _rel_cambiar_hostname
                            echo ""
                            if [ "$(_rel_obtener_ipv6)" != "DESACTIVADO" ]; then
                                echo "2) Desactivando IPv6 automáticamente..."
                                _rel_desactivar_ipv6
                            else
                                echo "2) IPv6 ya está DESACTIVADO."
                            fi
                            echo ""
                            echo "3) Verificando/instalando Wallpaper con datos del equipo (HSB BGInfo)..."
                            install_bginfo --auto
                            echo ""
                            read -r -p "4) ¿Esta PC fue CLONADA? (cambiar Machine-ID) [s/N]: " r3
                            [[ "$r3" =~ ^[sS]$ ]] && _rel_regenerar_machine_id
                            _rel_cargar_notas
                            _rel_guardar_reporte
                            ;;
                        2) _rel_cambiar_hostname; REL_GUARDADO=0 ;;
                        3) _rel_desactivar_ipv6; REL_GUARDADO=0 ;;
                        4) _rel_regenerar_machine_id; REL_GUARDADO=0 ;;
                    esac
                fi
                read -r -p "Presioná ENTER para continuar..." _
                ;;
            5)
                _rel_cargar_notas
                REL_GUARDADO=0
                read -r -p "Presioná ENTER para continuar..." _
                ;;
            6)
                _rel_guardar_reporte
                read -r -p "Presioná ENTER para continuar..." _
                ;;
            0)
                if [ "$REL_GUARDADO" -eq 0 ]; then
                    _rel_guardar_reporte
                else
                    echo "Reporte ya guardado y enviado (sin cambios nuevos)."
                fi
                if [ "$REL_REINICIO" -eq 1 ]; then
                    read -r -p "¿Querés reiniciar la PC ahora para aplicar los cambios? [s/N]: " rein
                    [[ "$rein" =~ ^[sS]$ ]] && reboot
                fi
                return 0
                ;;
            *)
                echo "Opción no válida."
                sleep 1
                ;;
        esac
    done
}

# Permitir entrar directo al módulo de relevamiento (usado al elevar a root)
if [ "${1:-}" = "--relevamiento" ]; then
    relevamiento_enfermeria
    exit 0
fi

# Menú de selección de opciones
cmd=(dialog --separate-output --checklist "Elige un opcion:" 24 78 20)
options=(0 "Actualizar Script" off
         1 "Update y upgrade de linux" off
         2 "Script para mantener activa una impresora" off
         3 "Instalar VNC" off
         4 "Instalar OPENSSH" off
         5 "Desactivar Busqueda automatica de impresoras (cups)" off
         6 "montar HSBNAS" off
         7 "Desmontar HSBNAS" off
         8 "instalar Mozilla Firefox" off
         9 "instalar Brave" off
         10 "instalar Rdesktop" off
         11 "instalar Anydesk" off
         12 "inicio automagico de linux" off
         13 "monitorear si esta montada una unidad" off
         14 "montar unidad despues de la red" off
         15 "Instalar WDSERVICE" off
         16 "Configurar actualizaciones automáticas" off
         17 "Instalar Microsoft Office 365" off
         18 "Desinstalar Microsoft Office 365" off
         19 "Cambiar Hostname, regenerar Machine-ID y desactivar IPv6" off
         20 "Instalar Wallpaper con datos del equipo (BGInfo HSB)" off
         21 "Instalar SIC DOC (Wine + ODBC SQL Server)" off
         22 "Instalar COMPRAS HSB (FoxPro 2.6 + Fuentes)" off
         23 "Relevamiento de PC (IP, MAC, Hostname, IPv6, Machine-ID)" off
         )

choices=$("${cmd[@]}" "${options[@]}" 2>&1 >/dev/tty)
clear

for choice in $choices
do
    case $choice in
        0) update_script ;;
        1) update_upgrade ;;
        2) activate_printer ;;
        3) install_vnc ;;
        4) install_openssh ;;
        5) disable_auto_printer_search ;;
        6) mount_hsbnas ;;
        7) unmount_hsbnas ;;
        8) install_firefox ;;
        9) install_brave ;;
        10) install_rdesktop ;;
        11) install_anydesk ;;
        12) enable_auto_login ;;
        13) create_automount_script ;;
        14) mount_after_network ;;
        15) install_wdservice ;;
        16) configure_auto_updates ;;
        17) install_office ;;
        18) uninstall_office ;;
        19) configure_host_identity ;;
        20) install_bginfo ;;
        21) install_sicdoc ;;
        22) install_compras ;;
        23) relevamiento_enfermeria ;;
    esac
done
