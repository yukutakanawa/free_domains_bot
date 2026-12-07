#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID:-0}" -ne 0 ]]; then
  echo "Запустите с sudo: sudo bash deploy/install.sh"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
INSTALL_USER="${SUDO_USER:?Запускайте через sudo от своего пользователя}"
UNIT_DIR="/etc/systemd/system"

echo "Проект: $PROJECT_DIR"
echo "Пользователь сервиса: $INSTALL_USER"

if [[ ! -f "$PROJECT_DIR/.env" ]]; then
  echo "Ошибка: нет $PROJECT_DIR/.env"
  exit 1
fi

if ! grep -q '^SLACK_REPORT_CHANNEL_ID=' "$PROJECT_DIR/.env"; then
  echo "Добавьте в .env: SLACK_REPORT_CHANNEL_ID=Cxxxxxxxx (ID канала для отчёта в 10:00)"
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "Ошибка: установите python3"
  exit 1
fi

VENV="$PROJECT_DIR/.venv"
if [[ ! -d "$VENV" ]]; then
  sudo -u "$INSTALL_USER" python3 -m venv "$VENV"
fi
sudo -u "$INSTALL_USER" "$VENV/bin/pip" install -q -r "$PROJECT_DIR/requirements.txt"

render_unit() {
  local src="$1"
  local dest="$2"
  sed \
    -e "s|@PROJECT_DIR@|${PROJECT_DIR}|g" \
    -e "s|@INSTALL_USER@|${INSTALL_USER}|g" \
    "$src" > "$dest"
}

for unit in free-domains-bot.service free-domains-bot-report.service free-domains-bot-report.timer; do
  render_unit "$SCRIPT_DIR/systemd/$unit" "$UNIT_DIR/$unit"
done

# Автодеплой: пользователю сервиса разрешён только перезапуск бота
chmod +x "$SCRIPT_DIR/deploy.sh"
SUDOERS_TMP="$(mktemp)"
render_unit "$SCRIPT_DIR/sudoers/free-domains-bot-deploy" "$SUDOERS_TMP"
if visudo -cf "$SUDOERS_TMP" >/dev/null; then
  install -m 0440 -o root -g root "$SUDOERS_TMP" /etc/sudoers.d/free-domains-bot-deploy
else
  rm -f "$SUDOERS_TMP"
  echo "Ошибка: sudoers-правило не прошло проверку visudo"
  exit 1
fi
rm -f "$SUDOERS_TMP"

systemctl daemon-reload
systemctl enable --now free-domains-bot.service
systemctl enable --now free-domains-bot-report.timer

echo ""
echo "Готово."
echo "  Бот:    systemctl status free-domains-bot"
echo "  Таймер: systemctl status free-domains-bot-report.timer"
echo "  Тест отчёта сейчас: sudo systemctl start free-domains-bot-report.service"
echo "  Логи бота: journalctl -u free-domains-bot -f"