#!/usr/bin/env bash
# Dump de la base y, en el respaldo diario, copia de los PDF. Uso: respaldo.sh [motivo] (diario por defecto).
set -euo pipefail
# shellcheck source=/dev/null
. "$BIN_DIR/lib/postgres.sh"

motivo="${1:-diario}"
archivo="$(respaldo_postgres postgres_cartones_db "$motivo" "pg_dump -U \"\$(cat /run/secrets/db_user)\" -d \"\$POSTGRES_DB\" -Fc")"
if [ "$motivo" = diario ]; then
  tar -C "$APP_DIR" -czf "$BACKUPS_DIR/$(date -u +%Y-%m-%dT%H%M%S)-storage.tar.gz" storage
fi
conservar_ultimos diario.dump 7
conservar_ultimos predeploy.dump 3
conservar_ultimos storage.tar.gz 7
echo "$archivo"
