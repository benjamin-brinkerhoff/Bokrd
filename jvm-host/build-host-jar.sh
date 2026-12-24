#!/usr/bin/env bash
set -euo pipefail

# Compiles the Bokrd+ Java host runner into build/bokrd-jvm-host.jar
# targeting Java 17 bytecode for maximum compatibility with OpenJDK Mobile Zero.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="$SCRIPT_DIR/src/main/java"
OUT_DIR="${1:-$SCRIPT_DIR/build}"
CLASSES_DIR="$OUT_DIR/classes"

rm -rf "$CLASSES_DIR" "$OUT_DIR/bokrd-jvm-host.jar"
mkdir -p "$CLASSES_DIR"

find "$SRC_DIR" -name '*.java' > "$OUT_DIR/sources.list"
javac --release 17 -d "$CLASSES_DIR" @"$OUT_DIR/sources.list"
jar --create --file "$OUT_DIR/bokrd-jvm-host.jar" -C "$CLASSES_DIR" .

echo "Built $OUT_DIR/bokrd-jvm-host.jar"
ls -lh "$OUT_DIR/bokrd-jvm-host.jar"
