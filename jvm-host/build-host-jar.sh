#!/usr/bin/env bash
set -euo pipefail

# Compiles the Bokrd+ Java host runner + compat APIs into build/bokrd-jvm-host.jar
# targeting Java 17 bytecode for maximum compatibility with OpenJDK Mobile Zero.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="$SCRIPT_DIR/src/main/java"
OUT_DIR="${1:-$SCRIPT_DIR/build}"
LIBS_DIR="${2:-$OUT_DIR/lib}"
CLASSES_DIR="$OUT_DIR/classes"

rm -rf "$CLASSES_DIR" "$OUT_DIR/bokrd-jvm-host.jar"
mkdir -p "$CLASSES_DIR"

CP_ARGS=()
if [ -d "$LIBS_DIR" ]; then
  CP="$(find "$LIBS_DIR" -maxdepth 1 -name '*.jar' | sort | paste -sd: -)"
  if [ -n "$CP" ]; then
    CP_ARGS=(-cp "$CP")
  fi
fi

find "$SRC_DIR" -name '*.java' > "$OUT_DIR/sources.list"
javac --release 17 "${CP_ARGS[@]}" -d "$CLASSES_DIR" @"$OUT_DIR/sources.list"
jar --create --file "$OUT_DIR/bokrd-jvm-host.jar" -C "$CLASSES_DIR" .

echo "Built $OUT_DIR/bokrd-jvm-host.jar"
ls -lh "$OUT_DIR/bokrd-jvm-host.jar"
