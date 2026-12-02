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

# Menú de selección de opciones
cmd=(dialog --separate-output --checklist "Elige un opcion:" 22 76 18)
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
    esac
done
