# home_usage_exporter

Prometheus exporter for home directory disk usage on Linux systems.

## Overview

Exposes per-user home directory size as Prometheus metrics on port `9106`.

A shell script (`home_usage_exporter.sh`) scans `/home/*`, runs `du` in parallel, and caches results to `/tmp/home_usage_metrics.txt`. A Python HTTP server (`home_usage_exporter.py`) serves those cached metrics on the `/metrics` endpoint.

The shell script uses change detection to avoid re-scanning unchanged directories, and file locking to prevent concurrent runs.

## Metrics

| Metric | Type | Description |
| --- | --- | --- |
| `home_folder_usage_bytes{user="..."}` | gauge | Home folder disk usage in bytes |
| `home_usage_last_update_seconds` | gauge | Unix timestamp of last successful metrics update |

## Deployment

This project is structured as an Ansible role.

```yaml
roles:
  - home_usage_exporter
```

The role will:
- Copy `home_usage_exporter.py` and `home_usage_exporter.sh` to `/usr/local/bin/`
- Create a cron job running the shell script every 20 minutes
- Install and enable a systemd service for the HTTP server

## Testing

```bash
curl -s http://127.0.0.1:9106/metrics
```

## License

MIT
