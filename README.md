# Установка на сервер

Перед запуском на сервере должны быть готовы `.env` в корне проекта и зависимости окружения (Python 3.10+).

```bash
cd /path/to/Free_Drop_Dropopt_Domains_Bot
chmod +x deploy/install.sh
sudo bash deploy/install.sh
```

Скрипт:

- создаёт `.venv` и ставит пакеты из `requirements.txt`;
- регистрирует `free-domains-bot.service` (бот всегда в фоне);
- включает `free-domains-bot-report.timer` (отчёт в 10:00 МСК).

## Проверка

```bash
sudo systemctl status free-domains-bot
sudo systemctl status free-domains-bot-report.timer
```

Логи бота:

```bash
sudo journalctl -u free-domains-bot -f
```

Отправить отчёт вручную (без ожидания 10:00):

```bash
sudo systemctl start free-domains-bot-report.service
```

## Отчёт по таймеру и данные Redash

Ежедневный отчёт (`send_report.py`) **перезапускает запрос в Redash** перед отправкой.  
Команда `/free-domains` по умолчанию берёт последний сохранённый результат; для актуальных цифр в `.env`:

```env
REDASH_REFRESH_ON_REQUEST=true
```

## Перезапуск после обновления кода

```bash
cd /path/to/Free_Drop_Dropopt_Domains_Bot
sudo -u <ваш_пользователь> .venv/bin/pip install -r requirements.txt
sudo systemctl restart free-domains-bot
```

## Остановка

```bash
sudo systemctl stop free-domains-bot
sudo systemctl disable free-domains-bot-report.timer
```