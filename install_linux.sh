#!/bin/bash
set -e

APP_DIR="$HOME/.local/opt/inventario_aaa"
DESKTOP_FILE="$HOME/.local/share/applications/inventario-aaa.desktop"
BUNDLE_DIR="build/linux/x64/release/bundle"
# ruta real de tu logo PNG en el proyecto
ICONO_ORIGEN="assets/icon/app_icon.png" 
# APPLICATION_ID en linux/CMakeLists.txt
WM_CLASS="com.ericdev.inventario.inventario_pro"

echo "1. Compilando versión release para Linux..."
flutter build linux --release

echo "2. Copiando archivos a $APP_DIR..."
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR"
cp -r "$BUNDLE_DIR"/* "$APP_DIR/"
cp "$ICONO_ORIGEN" "$APP_DIR/app_icon.png"

echo "3. Creando lanzador del sistema..."
mkdir -p "$HOME/.local/share/applications"
cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=Inventario AAA
Comment=Sistema de Inventario - Triple AAA
Exec=$APP_DIR/inventario_pro
Path=$APP_DIR
Icon=$APP_DIR/app_icon.png
Terminal=false
Categories=Office;Utility;
StartupWMClass=$WM_CLASS
EOF

chmod +x "$DESKTOP_FILE"
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true

echo "¡Listo! Busca 'Inventario AAA' en tu menú de aplicaciones y ánclalo a la barra."