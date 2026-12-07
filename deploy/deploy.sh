#!/usr/bin/env bash
# Деплой коммита из origin/main на сервер.
#
# Вызывается GitHub Actions по SSH (ключ в authorized_keys ограничен через command=,
# SHA коммита приходит в SSH_ORIGINAL_COMMAND) или вручную: deploy/deploy.sh [sha].
# Без аргумента деплоится текущий origin/main. Работает от пользователя сервиса, не от root;
# от root нужен только перезапуск бота (правило в /etc/sudoers.d, ставится install.sh).
set -euo pipefail

SERVICE="free-domains-bot.service"

log() { echo "[deploy] $*"; }

main() {
  local script_dir project_dir branch target old new changed
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  project_dir="$(cd "$script_dir/.." && pwd)"
  branch="${BRANCH:-main}"
  target="${1:-${SSH_ORIGINAL_COMMAND:-}}"

  if [[ -n "$target" && ! "$target" =~ ^[0-9a-f]{40}$ ]]; then
    log "ОШИБКА: ожидался полный SHA коммита (40 hex-символов)"
    return 2
  fi

  # Деплои идут строго по очереди
  exec 9>"${TMPDIR:-/tmp}/free-domains-bot-deploy.lock"
  flock -w 300 9 || { log "ОШИБКА: не дождались завершения другого деплоя"; return 1; }

  cd "$project_dir"
  git fetch --quiet origin "$branch"
  new="$(git rev-parse "origin/$branch")"
  target="${target:-$new}"

  if ! git cat-file -e "${target}^{commit}" 2>/dev/null; then
    log "ОШИБКА: коммит ${target:0:7} не найден в origin"
    return 1
  fi
  if ! git merge-base --is-ancestor "$target" "origin/$branch"; then
    log "ОШИБКА: коммит ${target:0:7} не входит в origin/$branch"
    return 1
  fi

  old="$(git rev-parse HEAD)"
  if git merge-base --is-ancestor "$target" "$old"; then
    log "уже на ${old:0:7}, деплой ${target:0:7} не нужен"
    return 0
  fi

  log "${old:0:7} -> ${target:0:7}"
  changed="$(git diff --name-only "$old" "$target")"

  if ! git merge --ff-only --quiet "$target"; then
    log "ОШИБКА: fast-forward невозможен (правки на сервере или расхождение истории)"
    return 1
  fi

  if ! "$project_dir/.venv/bin/python" -m py_compile \
        "$project_dir"/app.py "$project_dir"/formatting.py \
        "$project_dir"/redash.py "$project_dir"/send_report.py; then
    log "ОШИБКА: проверка синтаксиса не прошла"
    rollback "$project_dir" "$old"
    return 1
  fi

  if grep -qx 'requirements.txt' <<<"$changed"; then
    log "requirements.txt изменился, ставлю зависимости"
    if ! install_deps "$project_dir"; then
      log "ОШИБКА: pip install не удался"
      rollback "$project_dir" "$old"
      return 1
    fi
  fi

  if grep -qE '^deploy/(systemd|sudoers)/' <<<"$changed"; then
    log "ВНИМАНИЕ: изменились unit-файлы/sudoers. Примените вручную: sudo bash deploy/install.sh"
  fi

  restart_bot
  sleep "${DEPLOY_SETTLE_SECONDS:-8}"
  if ! bot_healthy; then
    log "ОШИБКА: бот не поднялся после обновления"
    rollback "$project_dir" "$old"
    return 1
  fi

  log "готово, версия ${target:0:7}"
}

install_deps() {
  "$1/.venv/bin/pip" install -q -r "$1/requirements.txt"
}

# DEPLOY_RESTART_CMD, DEPLOY_HEALTH_CMD и DEPLOY_SETTLE_SECONDS нужны только для тестов;
# через SSH переменные окружения не передаются.
restart_bot() {
  if [[ -n "${DEPLOY_RESTART_CMD:-}" ]]; then
    bash -c "$DEPLOY_RESTART_CMD"
  else
    sudo -n /usr/bin/systemctl restart "$SERVICE"
  fi
}

# Бот жив и не ушёл в цикл перезапусков (NRestarts после ручного restart равен 0)
bot_healthy() {
  if [[ -n "${DEPLOY_HEALTH_CMD:-}" ]]; then
    bash -c "$DEPLOY_HEALTH_CMD"
  else
    systemctl is-active --quiet "$SERVICE" &&
      [[ "$(systemctl show -p NRestarts --value "$SERVICE")" == "0" ]]
  fi
}

rollback() {
  local project_dir="$1" old="$2"
  log "ОТКАТ на ${old:0:7}"
  git reset --hard --quiet "$old"
  install_deps "$project_dir" || log "предупреждение: pip install при откате не удался"
  restart_bot || log "предупреждение: перезапуск при откате не удался"
}

main "$@"
exit $?
