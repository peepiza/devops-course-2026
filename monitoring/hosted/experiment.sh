#!/usr/bin/env bash
set -euo pipefail
prom=http://127.0.0.1:9090
graf=http://127.0.0.1:3000
docker version
docker compose version
cat /etc/os-release
df -h /
free -h
docker compose config -q
docker compose pull
docker compose run --rm --no-deps --entrypoint /bin/promtool prometheus check config /etc/prometheus/prometheus.yml
docker compose up -d
docker compose ps
ss -ltn | grep -E ':(3000|9090|9100|18080)\b'
npm install --prefix /tmp/pr14-browser --no-audit --no-fund playwright-core
wait_http() {
    curl --retry 18 --retry-all-errors --retry-delay 2 --max-time 5 -fsS "$1" >/dev/null
}
wait_http "$prom/-/ready"
wait_http "$graf/api/health"
GRAFANA_LAB_PASSWORD=$(openssl rand -hex 22)
export GRAFANA_LAB_PASSWORD
printf '::add-mask::%s\n' "$GRAFANA_LAB_PASSWORD"
jq -cn --arg pass "$GRAFANA_LAB_PASSWORD" '{oldPassword:"admin",newPassword:$pass,confirmNew:$pass}' |
  curl -fsS -u admin:admin -X PUT -H 'Content-Type: application/json' --data-binary @- "$graf/api/user/password" >/dev/null
echo 'Grafana default password replaced'
grafana() { curl -fsS --max-time 15 -u "admin:$GRAFANA_LAB_PASSWORD" "$@"; }
jq '{dashboard: .,overwrite:false}' dashboard.template.json |
  grafana -H 'Content-Type: application/json' --data-binary @- "$graf/api/dashboards/db"
grafana "$graf/api/datasources/uid/prometheus-lab" | jq '{uid,type,url}' > evidence/logs/datasource.json
query() { curl -fsSG --max-time 10 "$prom/api/v1/query" --data-urlencode "query=$1"; }
up_is() {
  query up | jq -e --arg node "$1" '.data.result | length == 3 and (map(select(.metric.job == "node" and .value[1] == $node)) | length == 1) and (map(select(.metric.job != "node" and .value[1] == "1")) | length == 2)' >/dev/null
}
wait_up() {
  for _ in {1..18}; do
    if up_is "$1"; then return; fi
    sleep 4
  done
  return 1
}
record_targets() {
  curl -fsS "$prom/api/v1/targets" | jq '[.data.activeTargets[] | {job:.labels.job,health,lastError,scrapeUrl}]' | tee "evidence/logs/targets-$1.json"
}
phase() {
  local name="$1" expr file
  for file in cpu-vm ram-vm cpu-demo ram-demo; do
    case "$file" in
      cpu-vm) expr='100 * (1 - avg(rate(node_cpu_seconds_total{job="node",mode="idle"}[1m])))';;
      ram-vm) expr='100 * (1 - node_memory_MemAvailable_bytes{job="node"} / node_memory_MemTotal_bytes{job="node"})';;
      cpu-demo) expr='100 * sum by (name) (rate(container_cpu_usage_seconds_total{job="cadvisor",name="monitoring-demo"}[1m]))';;
      ram-demo) expr='container_memory_working_set_bytes{job="cadvisor",name="monitoring-demo"} / 1024 / 1024';;
    esac
    query "$expr" | jq -e --arg expr "$expr" '{query:$expr, result:.data.result} | select(.result | length > 0)' > "evidence/logs/$name-$file.json"
  done
  docker stats --no-stream monitoring-demo > "evidence/logs/$name-docker-stats.log"
}
shot() { node hosted/browser.cjs "$1" "$2"; }
wait_up 1
record_targets baseline
shot targets 08-targets-up
shot datasource 09-grafana-datasource
sleep 65
phase before
shot dashboard 10-before-load
docker compose exec -T -d demo python -c 'import time
buf = bytearray(64 * 1024 * 1024)
for i in range(0, len(buf), 4096):
    buf[i] = 1
end = time.monotonic() + 120
while time.monotonic() < end:
    pass'
sleep 70
phase during
shot dashboard 11-during-load
sleep 115
phase after
shot dashboard 12-after-load
docker compose stop node-exporter
docker compose ps -a > evidence/logs/exporter-stopped.log
wait_up 0
record_targets down
shot targets 13-node-down
shot dashboard 14-node-down-dashboard
docker compose start node-exporter
wait_up 1
record_targets restored
shot targets 15-node-restored
shot dashboard 16-recovered-dashboard
before=$(date +%s)
query 'count_over_time(up{job="node"}[10m])' | jq -e '.data.result | length > 0'
docker compose down
docker compose up -d
wait_http "$prom/-/ready"
wait_http "$graf/api/health"
grafana "$graf/api/dashboards/uid/devops-vm-laricheva" | jq -e '.dashboard | select(.panels | length == 5) | del(.id,.version)' > evidence/dashboard.json
curl -fsSG "$prom/api/v1/query" --data-urlencode 'query=count_over_time(up{job="node"}[10m])' --data-urlencode "time=$before" | jq -e '.data.result | select(length > 0)' > evidence/logs/history-after-restart.json
docker volume ls --filter label=com.docker.compose.project=devops-monitoring
wait_up 1
shot dashboard 17-dashboard-after-restart
shot targets 18-targets-after-restart
