#!/bin/bash

# Script de pruebas de rendimiento con FIO
# Autor: Script de pruebas de I/O
# Descripción: Realiza pruebas de lectura/escritura secuencial y aleatoria con FIO
#              y mide el tiempo de listado de directorios con muchos archivos

set -e

# Colores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Variables configurables
TEST_DIR="./fio_test_results"
TEST_FILE_SIZE="1G"
RUNTIME="60"
JOBS="4"
IODEPTH="32"
BLOCKSIZE="4k"
MANY_FILES_DIR="./test_many_files"
NUM_FILES=5000

# Función para imprimir mensajes con formato
print_msg() {
    echo -e "${BLUE}[$(date '+%Y-%m-%d %H:%M:%S')]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[✓]${NC} $1"
}

print_error() {
    echo -e "${RED}[✗]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[!]${NC} $1"
}

# Verificar si FIO está instalado
check_fio() {
    if ! command -v fio &> /dev/null; then
        print_error "FIO no está instalado. Por favor, instálalo primero:"
        echo "  Ubuntu/Debian: sudo apt-get install fio"
        echo "  CentOS/RHEL: sudo yum install fio"
        echo "  Arch: sudo pacman -S fio"
        exit 1
    fi
    print_success "FIO está instalado: $(fio --version)"
}

# Crear directorio de resultados
setup_directories() {
    print_msg "Creando directorios de prueba..."
    mkdir -p "$TEST_DIR"
    mkdir -p "$MANY_FILES_DIR"
    print_success "Directorios creados"
}

# Prueba de escritura secuencial
test_sequential_write() {
    print_msg "Iniciando prueba de ESCRITURA SECUENCIAL..."
    fio --name=sequential-write \
        --ioengine=libaio \
        --rw=write \
        --bs=$BLOCKSIZE \
        --size=$TEST_FILE_SIZE \
        --numjobs=$JOBS \
        --iodepth=$IODEPTH \
        --runtime=$RUNTIME \
        --time_based \
        --direct=1 \
        --group_reporting \
        --output="$TEST_DIR/sequential_write_results.txt" \
        --output-format=normal
    
    print_success "Prueba de escritura secuencial completada"
    echo ""
}

# Prueba de lectura secuencial
test_sequential_read() {
    print_msg "Iniciando prueba de LECTURA SECUENCIAL..."
    fio --name=sequential-read \
        --ioengine=libaio \
        --rw=read \
        --bs=$BLOCKSIZE \
        --size=$TEST_FILE_SIZE \
        --numjobs=$JOBS \
        --iodepth=$IODEPTH \
        --runtime=$RUNTIME \
        --time_based \
        --direct=1 \
        --group_reporting \
        --output="$TEST_DIR/sequential_read_results.txt" \
        --output-format=normal
    
    print_success "Prueba de lectura secuencial completada"
    echo ""
}

# Prueba de escritura aleatoria
test_random_write() {
    print_msg "Iniciando prueba de ESCRITURA ALEATORIA..."
    fio --name=random-write \
        --ioengine=libaio \
        --rw=randwrite \
        --bs=$BLOCKSIZE \
        --size=$TEST_FILE_SIZE \
        --numjobs=$JOBS \
        --iodepth=$IODEPTH \
        --runtime=$RUNTIME \
        --time_based \
        --direct=1 \
        --group_reporting \
        --output="$TEST_DIR/random_write_results.txt" \
        --output-format=normal
    
    print_success "Prueba de escritura aleatoria completada"
    echo ""
}

# Prueba de lectura aleatoria
test_random_read() {
    print_msg "Iniciando prueba de LECTURA ALEATORIA..."
    fio --name=random-read \
        --ioengine=libaio \
        --rw=randread \
        --bs=$BLOCKSIZE \
        --size=$TEST_FILE_SIZE \
        --numjobs=$JOBS \
        --iodepth=$IODEPTH \
        --runtime=$RUNTIME \
        --time_based \
        --direct=1 \
        --group_reporting \
        --output="$TEST_DIR/random_read_results.txt" \
        --output-format=normal
    
    print_success "Prueba de lectura aleatoria completada"
    echo ""
}

# Prueba mixta de lectura/escritura
test_mixed_rw() {
    print_msg "Iniciando prueba MIXTA (70% lectura, 30% escritura)..."
    fio --name=mixed-rw \
        --ioengine=libaio \
        --rw=randrw \
        --rwmixread=70 \
        --bs=$BLOCKSIZE \
        --size=$TEST_FILE_SIZE \
        --numjobs=$JOBS \
        --iodepth=$IODEPTH \
        --runtime=$RUNTIME \
        --time_based \
        --direct=1 \
        --group_reporting \
        --output="$TEST_DIR/mixed_rw_results.txt" \
        --output-format=normal
    
    print_success "Prueba mixta completada"
    echo ""
}

# Crear muchos archivos para prueba de listado
create_many_files() {
    print_msg "Creando $NUM_FILES archivos en $MANY_FILES_DIR..."
    
    # Limpiar directorio si existe
    rm -rf "$MANY_FILES_DIR"/*
    
    # Crear archivos usando diferentes métodos para comparar rendimiento
    print_msg "Método 1: Creando archivos con touch en lotes..."
    start_time=$(date +%s.%N)
    
    # Crear archivos en lotes para mejor rendimiento
    for ((i=1; i<=NUM_FILES; i+=100)); do
        end=$((i+99))
        if [ $end -gt $NUM_FILES ]; then
            end=$NUM_FILES
        fi
        touch "$MANY_FILES_DIR"/file_{$i..$end}.txt
        printf "\rCreando archivos: %d/%d" $end $NUM_FILES
    done
    
    end_time=$(date +%s.%N)
    creation_time=$(echo "$end_time - $start_time" | bc)
    echo ""
    print_success "Archivos creados en ${creation_time} segundos"
}

# Medir tiempo de listado
test_directory_listing() {
    print_msg "Midiendo tiempo de listado de directorio con $NUM_FILES archivos..."
    
    # Limpiar caché del sistema
    sync
    echo 3 | sudo tee /proc/sys/vm/drop_caches > /dev/null 2>&1 || print_warning "No se pudo limpiar caché (requiere sudo)"
    
    # Prueba 1: ls -lA (primera vez, sin caché)
    print_msg "Prueba 1: ls -lA (sin caché)..."
    start_time=$(date +%s.%N)
    ls -lA "$MANY_FILES_DIR" > /dev/null
    end_time=$(date +%s.%N)
    ls_time_nocache=$(echo "$end_time - $start_time" | bc)
    print_success "Tiempo sin caché: ${ls_time_nocache} segundos"
    
    # Prueba 2: ls -lA (con caché)
    print_msg "Prueba 2: ls -lA (con caché)..."
    start_time=$(date +%s.%N)
    ls -lA "$MANY_FILES_DIR" > /dev/null
    end_time=$(date +%s.%N)
    ls_time_cache=$(echo "$end_time - $start_time" | bc)
    print_success "Tiempo con caché: ${ls_time_cache} segundos"
    
    # Prueba 3: find
    print_msg "Prueba 3: find..."
    start_time=$(date +%s.%N)
    find "$MANY_FILES_DIR" -maxdepth 1 -type f > /dev/null
    end_time=$(date +%s.%N)
    find_time=$(echo "$end_time - $start_time" | bc)
    print_success "Tiempo con find: ${find_time} segundos"
    
    # Prueba 4: simple ls
    print_msg "Prueba 4: ls simple..."
    start_time=$(date +%s.%N)
    ls "$MANY_FILES_DIR" > /dev/null
    end_time=$(date +%s.%N)
    simple_ls_time=$(echo "$end_time - $start_time" | bc)
    print_success "Tiempo ls simple: ${simple_ls_time} segundos"
    
    # Guardar resultados
    cat > "$TEST_DIR/directory_listing_results.txt" << EOF
Resultados de prueba de listado de directorio
=============================================
Número de archivos: $NUM_FILES
Directorio: $MANY_FILES_DIR

Tiempos de listado:
- ls -lA (sin caché): ${ls_time_nocache} segundos
- ls -lA (con caché): ${ls_time_cache} segundos
- find (maxdepth 1): ${find_time} segundos
- ls simple: ${simple_ls_time} segundos
EOF
    
    echo ""
}

# Mostrar resumen de resultados
show_summary() {
    print_msg "RESUMEN DE RESULTADOS"
    echo "===================="
    
    # Extraer y mostrar resultados de FIO
    for test in sequential_write sequential_read random_write random_read mixed_rw; do
        if [ -f "$TEST_DIR/${test}_results.txt" ]; then
            echo ""
            echo ">>> ${test^^}:"
            grep -E "bw=|iops=|lat \(usec\):|lat \(msec\):" "$TEST_DIR/${test}_results.txt" | head -5
        fi
    done
    
    # Mostrar resultados de listado
    if [ -f "$TEST_DIR/directory_listing_results.txt" ]; then
        echo ""
        echo ">>> LISTADO DE DIRECTORIO:"
        cat "$TEST_DIR/directory_listing_results.txt"
    fi
    
    print_success "Todos los resultados guardados en: $TEST_DIR/"
}

# Limpiar archivos de prueba
cleanup() {
    print_msg "¿Deseas limpiar los archivos de prueba? (s/n)"
    read -r response
    if [[ "$response" =~ ^[Ss]$ ]]; then
        print_msg "Limpiando archivos de prueba..."
        rm -rf "$MANY_FILES_DIR"
        rm -f ./*.0
        print_success "Archivos de prueba eliminados"
    fi
}

# Función principal
main() {
    echo "================================================"
    echo "   Script de Pruebas de Rendimiento con FIO"
    echo "================================================"
    echo ""
    
    # Verificar requisitos
    check_fio
    
    # Configurar entorno
    setup_directories
    
    # Ejecutar pruebas FIO
    print_msg "Iniciando pruebas FIO..."
    print_warning "Configuración: Size=$TEST_FILE_SIZE, Runtime=${RUNTIME}s, Jobs=$JOBS, IODepth=$IODEPTH, BS=$BLOCKSIZE"
    echo ""
    
    test_sequential_write
    test_sequential_read
    test_random_write
    test_random_read
    test_mixed_rw
    
    # Pruebas de listado de directorio
    #create_many_files
    #test_directory_listing
    
    # Mostrar resumen
    show_summary
    
    # Limpiar
    cleanup
    
    echo ""
    print_success "¡Todas las pruebas completadas!"
}

# Ejecutar script
main