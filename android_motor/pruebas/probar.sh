#!/bin/sh
# Ejecuta de verdad el complemento de Android en un PC (ver PruebaMotor.java). Hace falta un JDK y un Stockfish de
# escritorio. Uso: android_motor/pruebas/probar.sh /ruta/a/stockfish
# -XX:ActiveProcessorCount=4 hace que el complemento use dos hilos para el análisis, como en casi todos los móviles.
set -e
SF="${1:?Uso: probar.sh /ruta/a/stockfish}"
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp -d)"
mkdir -p "$TMP/out" "$TMP/lib"
ln -s "$(cd "$(dirname "$SF")" && pwd)/$(basename "$SF")" "$TMP/lib/libstockfish.so"
javac -encoding UTF-8 -d "$TMP/out" $(find "$HERE/stubs" -name "*.java") "$HERE/../MotorStockfish.java" "$HERE/PruebaMotor.java"
java -XX:ActiveProcessorCount=4 -Dacw.libdir="$TMP/lib" -Dfile.encoding=UTF-8 -Dstdout.encoding=UTF-8 -cp "$TMP/out" PruebaMotor
