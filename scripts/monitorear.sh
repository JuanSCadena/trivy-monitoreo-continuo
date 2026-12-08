#!/usr/bin/env bash
# Escanea con Trivy la imagen de cada contenedor EN EJECUCIÓN y genera reportes.
# Uso: ./scripts/monitorear.sh [directorio_reportes]
set -euo pipefail

REPORTES="${1:-reportes}"
SEVERIDAD="${SEVERIDAD:-HIGH,CRITICAL}"
FILTRO="${FILTRO:-name=tienda-}"   # solo los contenedores del proyecto
mkdir -p "$REPORTES"

# Lista "nombre|imagen" de los contenedores en ejecución (compatible con bash 3 de macOS)
CONTENEDORES=()
while IFS= read -r linea; do CONTENEDORES+=("$linea"); done < <(docker ps --filter "$FILTRO" --format '{{.Names}}|{{.Image}}')
if [ "${#CONTENEDORES[@]}" -lt 2 ]; then
  echo "Se necesitan al menos 2 contenedores en ejecución (hay ${#CONTENEDORES[@]})." >&2
  exit 1
fi

RESUMEN="$REPORTES/resumen.md"
{
  echo "## Monitoreo continuo con Trivy - $(date -u '+%Y-%m-%d %H:%M UTC')"
  echo
  echo "| Contenedor | Imagen | CRITICAL | HIGH |"
  echo "|---|---|---|---|"
} > "$RESUMEN"

TOTAL_CRITICAL=0
for entrada in "${CONTENEDORES[@]}"; do
  nombre="${entrada%%|*}"
  imagen="${entrada##*|}"
  echo ">> Escaneando $nombre ($imagen)"

  trivy image --quiet --severity "$SEVERIDAD" --format json \
    --output "$REPORTES/$nombre.json" "$imagen"
  trivy image --quiet --severity "$SEVERIDAD" --format table \
    --output "$REPORTES/$nombre.txt" "$imagen"
  trivy image --quiet --severity "$SEVERIDAD" --format sarif \
    --output "$REPORTES/$nombre.sarif" "$imagen"

  critical=$(jq '[.Results[]?.Vulnerabilities[]? | select(.Severity=="CRITICAL")] | length' "$REPORTES/$nombre.json")
  high=$(jq '[.Results[]?.Vulnerabilities[]? | select(.Severity=="HIGH")] | length' "$REPORTES/$nombre.json")
  TOTAL_CRITICAL=$((TOTAL_CRITICAL + critical))
  echo "| \`$nombre\` | \`$imagen\` | $critical | $high |" >> "$RESUMEN"
done

{
  echo
  if [ "$TOTAL_CRITICAL" -gt 0 ]; then
    echo "**Estado:** se encontraron $TOTAL_CRITICAL vulnerabilidades CRITICAL."
  else
    echo "**Estado:** sin vulnerabilidades CRITICAL."
  fi
} >> "$RESUMEN"

echo "TOTAL_CRITICAL=$TOTAL_CRITICAL" > "$REPORTES/estado.env"
cat "$RESUMEN"
