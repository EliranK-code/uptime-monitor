# Uptime Monitor

A self-hosted website uptime monitor, built as a hands-on DevOps project.
It checks a list of websites every minute, stores the results, exposes them through an API,
and covers the full lifecycle: **build → test → deploy → monitor → alert**.

Everything runs locally with Docker Compose. No cloud account needed.

## Architecture

```mermaid
flowchart LR
    subgraph Host["Local machine (Docker Compose)"]
        checker["checker<br/>(Python)"] -->|writes| db[("SQLite<br/>volume")]
        api["api<br/>(FastAPI)"] -->|reads| db
        nginx["nginx<br/>:8080"] -->|reverse proxy| api
        prometheus["prometheus<br/>:9090"] -->|scrapes /metrics| api
        grafana["grafana<br/>:3000"] -->|queries| prometheus
    end
    checker -->|HTTP GET| sites(("Websites"))
    user(("User")) --> nginx
    user --> grafana
```

| Service | Role |
|---|---|
| `checker` | Checks every site in `sites.txt` every 60s and saves status, HTTP code and response time to SQLite |
| `api` | FastAPI service with `/health`, `/status` (latest result per site) and `/metrics` (Prometheus format) |
| `nginx` | Reverse proxy, the single public entry point on port 8080 |
| `prometheus` | Scrapes `/metrics` every 15s and keeps the time-series history |
| `grafana` | Dashboard (response time, UP/DOWN timeline) and alerting |

`checker` and `api` run from the **same Docker image** with different commands, and share a named volume for the database.

## CI/CD pipeline

```mermaid
flowchart LR
    push["git push<br/>to main"] --> test["CI: pytest"]
    test --> build["CI: docker build"]
    build --> ghcr["GHCR<br/>:sha + :latest"]
    ghcr -.->|"pulled every minute"| deploy["deploy.sh<br/>(cron, local)"]
    deploy --> health{"/health OK?"}
    health -->|yes| ok["Deploy OK"]
    health -->|no| rollback["Automatic rollback"]
```

- **CI** (GitHub Actions): runs the tests, and only if they pass, builds the image and pushes it to GitHub Container Registry, tagged with the commit SHA and `latest`.
- **CD** (pull-based): a cron job on the host runs `deploy.sh` every minute. It pulls `latest`, and if the image changed, it redeploys and runs a health check.
- **Automatic rollback**: if the health check fails, the script re-tags the previous image, redeploys it, and remembers the failed image ID so it doesn't retry the same broken version.

## Monitoring and alerting

- `/metrics` exposes two gauges per site: `site_up` (1 or 0) and `site_response_seconds`.
- Grafana shows response times and a State timeline of UP/DOWN per site.
- An alert fires when `site_up < 1` for **2 minutes** in a row. The pending period avoids false alarms from short network blips.

## Tech stack

Python · FastAPI · SQLite · pytest · Docker · Docker Compose · Nginx · GitHub Actions · GHCR · Bash · cron · Prometheus · Grafana

## Running it locally

Requirements: Docker with Docker Compose.

```bash
git clone https://github.com/EliranK-code/uptime-monitor.git
cd uptime-monitor
docker compose up -d
```

| URL | What you get |
|---|---|
| http://localhost:8080/status | Latest result for each site |
| http://localhost:8080/health | Health check |
| http://localhost:8080/metrics | Metrics in Prometheus format |
| http://localhost:9090 | Prometheus |
| http://localhost:3000 | Grafana (first login: `admin` / `admin`) |

To change the monitored sites, edit `sites.txt` (one URL per line).

### Enabling automatic deployment (optional)

```bash
chmod +x deploy.sh
crontab -e
# add:
* * * * * /path/to/uptime-monitor/deploy.sh >> /path/to/uptime-monitor/deploy-cron.log 2>&1
```

Deploy events are written to `deploy.log`.

## Running the tests

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements-dev.txt
pytest
```

## Project structure

```
checker.py            Site checker (one run, or a loop with CHECK_INTERVAL)
api.py                FastAPI app: /health, /status, /metrics
sites.txt             Sites to monitor
test_*.py             Tests
Dockerfile            Image for both checker and api
compose.yaml          All five services
nginx.conf            Reverse proxy config
prometheus.yml        Scrape config
deploy.sh             Pull-based deploy with health check and rollback
check.sh              First version of the checker, in Bash
.github/workflows/    CI pipeline
DECISIONS.md          Design decisions and the reasons behind them
```

## What I learned

The project grew step by step, starting from a Bash script with cron and ending with a containerized, monitored service with CI/CD. The reasons behind each choice, and the bugs along the way, are in [DECISIONS.md](DECISIONS.md).

## Possible next steps

- Run it on Kubernetes (Deployments, Services, probes, rolling updates)
- Store the Grafana dashboard and alert as code (provisioning)
- Send alerts to Slack or Telegram
- Replace SQLite with PostgreSQL to support multiple checkers