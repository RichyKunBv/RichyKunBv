#!/usr/bin/env bash
set -euo pipefail
shopt -s extglob

# ==========================================
# CONFIGURACIÓN
# ==========================================
SOURCE_DIR="$HOME/Music"
DEST_DIR="$HOME/Desktop/Musica_Para_Llevar"

# Modo simulación (1 = Solo muestra en pantalla, 0 = COPIA/ACTUALIZA REALMENTE)
DRY_RUN=0
VERBOSE=1

# Colores
ROJO='\033[0;31m'
VERDE='\033[0;32m'
AMARILLO='\033[0;33m'
AZUL='\033[0;34m'
CIAN='\033[0;36m'
NC='\033[0m'

# Evitar cierre abrupto si ocurre un error inesperado
trap 'echo -e "\n${ROJO}[ERROR] El script se detuvo inesperadamente en la línea $LINENO.${NC}"; read -r -p "Presiona [Enter] para cerrar..."' ERR

echo -e "${AZUL}=== Sincronizador y Aplanador de Biblioteca Musical ===${NC}"
[[ $DRY_RUN -eq 1 ]] && echo -e "${ROJO}⚠️ MODO DRY-RUN ACTIVADO: Solo se simulará el proceso.⚠️${NC}\n"

# Detectar si la carpeta destino ya existe para modo actualización
if [[ -d "$DEST_DIR" ]]; then
    echo -e "${CIAN}📂 Carpeta existente detectada en destino.${NC}"
    echo -e "${CIAN}🔄 Modo actualización: solo se copiarán canciones nuevas o modificadas.${NC}\n"
else
    echo -e "${VERDE}📁 Creando nueva carpeta destino en: $DEST_DIR${NC}\n"
    [[ $DRY_RUN -eq 0 ]] && mkdir -p "$DEST_DIR"
fi

# Contadores para el resumen final
COPIADAS=0
ACTUALIZADAS=0
OMITIDAS=0

# Usamos < <(find ...) para mantener los contadores en el proceso principal y evitar fallos de pipefail
while IFS= read -r -d '' file; do
    dir="${file%/*}"
    base="${file##*/}"
    clean_base="$base"

    # 1. Quitar espacios iniciales
    clean_base="${clean_base##+([[:space:]])}"

    # 2. Quitar numeración de pista ("01 ", "1-01. ", "02 - ", etc.)
    if [[ "$clean_base" =~ ^([0-9]+(-[0-9]+)?)[[:space:]\.\-]+(.*)$ ]]; then
        if [[ "${BASH_REMATCH[3]}" == *"."* ]]; then
            clean_base="${BASH_REMATCH[3]}"
        fi
    fi

    # 3. Limpieza final de espacios
    clean_base="${clean_base##+([[:space:]])}"
    [[ -z "$clean_base" ]] && clean_base="$base"

    # Nombres candidatos según estructura Música/Artista/Álbum/Canción
    album_dir="${dir##*/}"
    parent_dir="${dir%/*}"
    artist_dir="${parent_dir##*/}"

    filename="${clean_base%.*}"
    extension="${clean_base##*.}"

    cand_base="$DEST_DIR/$clean_base"
    cand_artist="$DEST_DIR/${filename} (${artist_dir}).${extension}"
    cand_full="$DEST_DIR/${filename} (${artist_dir} - ${album_dir}).${extension}"

    # 1) Verificar si la canción exacta ya existe bajo cualquiera de los 3 nombres posibles
    if { [[ -f "$cand_base" ]] && cmp -s "$file" "$cand_base"; } || \
       { [[ -f "$cand_artist" ]] && cmp -s "$file" "$cand_artist"; } || \
       { [[ -f "$cand_full" ]] && cmp -s "$file" "$cand_full"; }; then
        [[ $VERBOSE -eq 1 ]] && echo -e "${NC}[OMITIENDO] '$clean_base' (Sin cambios)${NC}"
        OMITIDAS=$((OMITIDAS + 1))
        continue
    fi

    # 2) Si no existe el nombre base, copiar directamente
    if [[ ! -e "$cand_base" ]]; then
        [[ $VERBOSE -eq 1 ]] && echo -e "${VERDE}[COPIANDO]${NC} '$base' -> '$clean_base'"
        [[ $DRY_RUN -eq 0 ]] && cp -p "$file" "$cand_base"
        COPIADAS=$((COPIADAS + 1))

    # 3) Si existe cand_base pero es distinto, revisar variante con (Artista)
    elif [[ ! -e "$cand_artist" ]]; then
        [[ $VERBOSE -eq 1 ]] && echo -e "${AMARILLO}[CONFLICTO RESUELTO]${NC} '$base' -> '${filename} (${artist_dir}).${extension}'"
        [[ $DRY_RUN -eq 0 ]] && cp -p "$file" "$cand_artist"
        COPIADAS=$((COPIADAS + 1))

    # 4) Si existe cand_artist y el origen es más reciente, actualizarlo en su lugar
    elif [[ "$file" -nt "$cand_artist" ]]; then
        [[ $VERBOSE -eq 1 ]] && echo -e "${CIAN}[ACTUALIZANDO]${NC} '${filename} (${artist_dir}).${extension}' (Archivo modificado)"
        [[ $DRY_RUN -eq 0 ]] && cp -p "$file" "$cand_artist"
        ACTUALIZADAS=$((ACTUALIZADAS + 1))

    # 5) Si sigue habiendo colisión de distinto álbum del mismo artista, usar variante completa
    elif [[ ! -e "$cand_full" ]]; then
        [[ $VERBOSE -eq 1 ]] && echo -e "${AMARILLO}[CONFLICTO RESUELTO]${NC} '$base' -> '${filename} (${artist_dir} - ${album_dir}).${extension}'"
        [[ $DRY_RUN -eq 0 ]] && cp -p "$file" "$cand_full"
        COPIADAS=$((COPIADAS + 1))

    # 6) Actualizar variante completa si fue modificada
    elif [[ "$file" -nt "$cand_full" ]]; then
        [[ $VERBOSE -eq 1 ]] && echo -e "${CIAN}[ACTUALIZANDO]${NC} '${filename} (${artist_dir} - ${album_dir}).${extension}'"
        [[ $DRY_RUN -eq 0 ]] && cp -p "$file" "$cand_full"
        ACTUALIZADAS=$((ACTUALIZADAS + 1))
    else
        OMITIDAS=$((OMITIDAS + 1))
    fi

done < <(find "$SOURCE_DIR" -type f \( -iname "*.mp3" -o -iname "*.m4a" -o -iname "*.aac" -o -iname "*.alac" -o -iname "*.flac" -o -iname "*.wav" -o -iname "*.aiff" \) -print0 2>/dev/null || true)

# ==========================================
# RESUMEN Y AVISO FINAL
# ==========================================
echo -e "\n${AZUL}==========================================${NC}"
echo -e "${AZUL}✅ Proceso finalizado${NC}"
echo -e "   • Nuevas copiadas: ${VERDE}$COPIADAS${NC}"
echo -e "   • Actualizadas:    ${CIAN}$ACTUALIZADAS${NC}"
echo -e "   • Omitidas:        $OMITIDAS"
echo -e "   • Carpeta:         $DEST_DIR"
echo -e "${AZUL}==========================================${NC}"

# Notificación nativa en macOS (si está disponible)
if command -v osascript >/dev/null 2>&1; then
    osascript -e "display notification \"Nuevas: $COPIADAS | Actualizadas: $ACTUALIZADAS | Omitidas: $OMITIDAS\" with title \"Biblioteca Musical Lista\"" 2>/dev/null || true
fi

# Pausa final para evitar que la ventana se cierre sola
echo ""
read -r -p "Presiona [Enter] para salir..."