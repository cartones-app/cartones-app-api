#!/usr/bin/env bash
# Pruebas del hook respaldo.sh con las utilidades del repositorio de infraestructura reemplazadas por otras de utilería.
set -uo pipefail

hook="$(cd "$(dirname "$0")/../hooks" && pwd)/respaldo.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin/lib" "$tmp/bk" "$tmp/app/storage"
echo pdf > "$tmp/app/storage/a.pdf"
cat > "$tmp/bin/lib/postgres.sh" <<'FAKE'
respaldo_postgres() {
  echo "respaldo_postgres $1 $2 $3" >> "$LLAMADAS"
  [ "${FALLA_DUMP:-}" != 1 ] || return 1
  echo "$BACKUPS_DIR/2026-12-19T030000-$2.dump"
}
conservar_ultimos() { echo "conservar_ultimos $1 $2" >> "$LLAMADAS"; }
FAKE
export LLAMADAS="$tmp/llamadas" BIN_DIR="$tmp/bin" BACKUPS_DIR="$tmp/bk" APP_DIR="$tmp/app"
fallos=0
codigo=0

fallo() { echo "FALLA: $1"; fallos=$((fallos + 1)); }
correr() { : > "$LLAMADAS"; "$hook" "$@" > "$tmp/salida" 2> "$tmp/errores"; codigo=$?; }
cuantos() { find "$BACKUPS_DIR" -maxdepth 1 -type f -name "$1" | wc -l; }

correr
[ "$codigo" -eq 0 ] || fallo "respaldo diario (salió con $codigo)"
grep -qF "respaldo_postgres postgres_cartones_db diario pg_dump -U \"\$(cat /run/secrets/db_user)\" -d \"\$POSTGRES_DB\" -Fc" "$LLAMADAS" || fallo "contenedor o comando incorrectos: $(cat "$LLAMADAS")"
[ "$(tail -n 1 "$tmp/salida")" = "$BACKUPS_DIR/2026-12-19T030000-diario.dump" ] || fallo "no informó el dump: $(cat "$tmp/salida")"
[ "$(cuantos '*-storage.tar.gz')" -eq 1 ] || fallo "el respaldo diario debe copiar los PDF"
grep -q 'a.pdf' <<< "$(tar -tzf "$BACKUPS_DIR"/*-storage.tar.gz)" || fallo "la copia de PDF no contiene los archivos"
for r in "diario.dump 7" "predeploy.dump 3" "storage.tar.gz 7"; do grep -q "conservar_ultimos $r" "$LLAMADAS" || fallo "no conserva $r"; done

correr predeploy
[ "$codigo" -eq 0 ] || fallo "respaldo previo (salió con $codigo)"
grep -q 'respaldo_postgres postgres_cartones_db predeploy' "$LLAMADAS" || fallo "el motivo predeploy no llegó"
[ "$(cuantos '*-storage.tar.gz')" -eq 1 ] || fallo "el respaldo previo no copia los PDF (sigue habiendo uno solo)"

FALLA_DUMP=1 correr
[ "$codigo" -ne 0 ] || fallo "si el dump falla el hook debe fallar"

[ "$fallos" -eq 0 ] && echo "hooks: todos los casos pasan"
exit "$fallos"
