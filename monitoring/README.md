# ПР № 14

Стек рассчитан на Ubuntu Server 24.04 с Docker Engine и Compose. Prometheus и Grafana используют именованные тома. Сервисы слушают loopback гостя. Доступ с хоста открывается через SSH-туннель.

```bash
sudo docker compose config -q
sudo docker compose run --rm --no-deps --entrypoint /bin/promtool prometheus check config /etc/prometheus/prometheus.yml
sudo docker compose up -d
sudo docker compose ps
```

`dashboard.template.json` — подготовленный шаблон с пятью PromQL-панелями. После реального запуска импортируйте его, смените исходный пароль через Grafana и сохраните экспорт под именем dashboard.json.

## Результат на GitHub-hosted Ubuntu

dashboard.json получен через API Grafana после down/up в [успешном эксперименте](https://github.com/peepiza/devops-course-2026/actions/runs/49869308507). Для повторения запустите Re-run jobs у этого workflow. Он использует loopback временного runner. Доказательства и экспорт доступны в артефакте pr14-monitoring-evidence. Предоставляемая CI среда завершается после работы задания.
