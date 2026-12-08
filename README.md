# Monitoreo continuo de contenedores con Trivy

Pipeline de **GitHub Actions** que levanta los contenedores del proyecto final
y escanea con **Trivy** la imagen de cada contenedor **en ejecución**, todos los
días y en cada cambio del repositorio.

## Contenedores monitoreados

| Contenedor | Imagen | Rol |
|---|---|---|
| `tienda-web` | `nginx:1.30.8-alpine` | Servidor web (puerto 8080) |
| `tienda-cache` | `redis:8.4.9-alpine` | Caché |
| `tienda-db` | `postgres:18.7-alpine` | Base de datos |

## Flujo del pipeline

```
push / pull request / todos los días 06:00 (Ecuador) / ejecución manual
        │
        ▼
docker compose up -d  ──►  3 contenedores en ejecución
        │
        ▼
scripts/monitorear.sh  ──►  trivy image por cada contenedor (HIGH y CRITICAL)
        │
        ├──► Resumen en la página del workflow (tabla por contenedor)
        ├──► SARIF a la pestaña Security › Code scanning
        ├──► Reportes JSON / tabla / SARIF como artefacto (30 días)
        └──► Issue de alerta automático si hay vulnerabilidades CRITICAL
```

## Archivos

| Archivo | Qué hace |
|---|---|
| `docker-compose.yml` | Define los 3 contenedores del proyecto |
| `scripts/monitorear.sh` | Lista los contenedores en ejecución (`docker ps`), los escanea con Trivy y genera `reportes/resumen.md` |
| `.github/workflows/trivy-monitoreo.yml` | Pipeline de monitoreo continuo |

## Ejecución local

```bash
brew install trivy jq          # macOS
docker compose up -d
./scripts/monitorear.sh        # reportes en ./reportes
cat reportes/tienda-web.txt    # detalle de un contenedor
docker compose down
```

Variables opcionales del script:

- `SEVERIDAD` (por defecto `HIGH,CRITICAL`)
- `FILTRO` (por defecto `name=tienda-`; filtro de `docker ps` que elige los contenedores)

## ¿Por qué es "continuo"?

- **schedule (cron):** Trivy actualiza su base de vulnerabilidades a diario. Una
  imagen que hoy está limpia puede tener un CVE nuevo mañana, aunque no cambie
  el código. El escaneo diario lo detecta.
- **push / pull_request:** cada cambio de versión de imagen se revisa antes de
  integrarse.
- **Alertas:** el resultado queda en Security, en un artefacto descargable y,
  si hay CRITICAL, en un issue que notifica al equipo.
