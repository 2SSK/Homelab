# Provisioned Grafana dashboards

## `node-exporter-full.json`

- Source: <https://grafana.com/grafana/dashboards/1860-node-exporter-full/>
- grafana.com dashboard ID (`gnetId`): `1860`
- Dashboard UID: `rYdddlPWk`
- JSON `version`: `105` (`schemaVersion`: `41`)
- Local modification: `templating.list[ds_prometheus].current` is set to
  `{"selected": true, "text": "Prometheus", "value": "prometheus"}` so the
  dashboard is pinned to the provisioned `prometheus` datasource UID rather
  than relying on the default datasource.
