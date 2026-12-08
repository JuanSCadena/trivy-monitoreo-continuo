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

---

## Evidencias de la ejecución

Trivy **0.77.0** en local y la última versión en GitHub Actions (`aquasecurity/setup-trivy`).
Todas las capturas están en [`docs/capturas/`](docs/capturas/) y son la salida real de
los comandos o de las páginas públicas del repositorio en GitHub.

### 1. Ejecución local

| Paso | Resultado | Captura |
|---|---|---|
| `docker compose up -d` | Se crean y arrancan `tienda-db`, `tienda-cache` y `tienda-web` | [01](docs/capturas/01-compose-up.png) |
| Contenedores en ejecución | 3 contenedores `Up`; la web responde en el puerto 8080 | [02](docs/capturas/02-contenedores-en-ejecucion.png) |
| `./scripts/monitorear.sh` | Escanea los 3 contenedores en ejecución y arma la tabla de resultados | [03](docs/capturas/03-monitorear-script.png) |
| Reportes | JSON, tabla y SARIF por contenedor; detalle de cada CVE con la versión que lo corrige | [04](docs/capturas/04-detalle-vulnerabilidades.png) |

| Contenedor | Imagen | CRITICAL | HIGH |
|---|---|---|---|
| `tienda-web` | `nginx:1.30.8-alpine` | 0 | 13 |
| `tienda-db` | `postgres:18.7-alpine` | 1 | 25 |
| `tienda-cache` | `redis:8.4.9-alpine` | 0 | 3 |

La vulnerabilidad CRITICAL es **CVE-2025-68121** en la biblioteca estándar de Go
(`stdlib` 1.24.6) que trae la imagen de PostgreSQL: validación incorrecta de
certificados al reanudar sesiones TLS. Se corrige con Go 1.24.13 o 1.25.7, así que
hay que esperar una imagen de PostgreSQL reconstruida y actualizar la etiqueta.

![Script de monitoreo](docs/capturas/03-monitorear-script.png)

### 2. Pipeline en GitHub Actions

| Paso | Resultado | Captura |
|---|---|---|
| Ejecución por `push` | Workflow `Success` en 1 min 20 s con el artefacto `reportes-trivy-1` | [05](docs/capturas/05-actions-ejecucion.png), [07](docs/capturas/07-actions-lista.png) |
| Pasos del job | Levantar contenedores, instalar Trivy, escanear, subir 3 SARIF, guardar artefacto, abrir alerta y apagar | [08](docs/capturas/08-gh-run-pasos.png) |
| Log del escaneo | Los mismos 3 contenedores y resultados que en local | [09](docs/capturas/09-gh-run-log-escaneo.png) |
| GitHub Security | 13 alertas de `trivy-tienda-web`, 26 de `trivy-tienda-db` y 3 de `trivy-tienda-cache` | [10](docs/capturas/10-security-code-scanning.png) |
| Alerta automática | Issue #1 *Trivy: 1 vulnerabilidades CRITICAL (2026-12-08)* abierto por `github-actions` | [06](docs/capturas/06-issue-alerta.png) |

| Ejecución del workflow | Issue de alerta |
|---|---|
| ![](docs/capturas/05-actions-ejecucion.png) | ![](docs/capturas/06-issue-alerta.png) |

## Conclusiones

- El pipeline escanea los contenedores que están **en ejecución** (no una lista fija de imágenes): si se agrega al `docker-compose.yml` un servicio con nombre `tienda-*`, entra solo al monitoreo.
- Es **continuo**: corre en cada cambio y todos los días, porque la base de CVE de Trivy cambia aunque el código no cambie.
- Los hallazgos llegan a tres lugares: el resumen del workflow, la pestaña **Security** y un **issue** cuando hay CRITICAL.
