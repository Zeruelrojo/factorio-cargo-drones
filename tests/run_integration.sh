#!/usr/bin/env bash
# Pruebas de integración en Factorio headless real (imagen Docker factoriotools/factorio).
# Uso: tests/run_integration.sh [ruta_del_mod_cargo-drone] [version_factorio]
# Por defecto prueba la carpeta cargo-drone de este repo con Factorio 2.1.26.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
MOD_DIR="${1:-$REPO/cargo-drone}"
FACTORIO_VERSION="${2:-2.1.26}"
IMAGE="factoriotools/factorio:${FACTORIO_VERSION}"
TICKS="${TICKS:-15000}"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/mods" "$WORK/saves"

VERSION="$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["version"])' "$MOD_DIR/info.json")"
cp -r "$MOD_DIR" "$WORK/mods/cargo-drone_${VERSION}"
cp -r "$REPO/cargo-drone-integration-test" "$WORK/mods/cargo-drone-integration-test_1.0.0"
cat > "$WORK/mods/mod-list.json" <<'JSON'
{ "mods": [
  { "name": "base", "enabled": true },
  { "name": "elevated-rails", "enabled": false },
  { "name": "quality", "enabled": false },
  { "name": "space-age", "enabled": false },
  { "name": "cargo-drone", "enabled": true },
  { "name": "cargo-drone-integration-test", "enabled": true }
] }
JSON
chmod -R a+rwX "$WORK"

run() {
  docker run --rm --entrypoint /opt/factorio/bin/x64/factorio \
    -v "$WORK/mods:/opt/factorio/mods" -v "$WORK/saves:/opt/factorio/saves" \
    "$IMAGE" --mod-directory /opt/factorio/mods "$@"
}

echo "== Factorio ${FACTORIO_VERSION}, cargo-drone ${VERSION}"
run --create /opt/factorio/saves/test.zip > "$WORK/create.log" 2>&1 || { cat "$WORK/create.log"; exit 1; }
run --benchmark /opt/factorio/saves/test.zip --benchmark-ticks "$TICKS" --benchmark-runs 1 > "$WORK/bench.log" 2>&1 || true

grep -E "CDTEST|Error|error" "$WORK/bench.log" || { echo "Sin resultados CDTEST"; tail -40 "$WORK/bench.log"; exit 1; }
grep -q "CDTEST RESUMEN" "$WORK/bench.log" || exit 1
! grep -q "CDTEST FALLA\|CDTEST ERROR" "$WORK/bench.log"
