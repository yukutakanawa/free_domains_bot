# Установка на сервер

Перед запуском на сервере должны быть готовы `.env` в корне проекта и зависимости окружения (Python 3.10+).

```bash
cd /path/to/Free_Drop_Dropopt_Domains_Bot
chmod +x deploy/install.sh
sudo bash deploy/install.sh
```

Скрипт!:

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

## Перезапуск после обновления кода

```bash
cd /path/to/Free_Drop_Dropopt_Domains_Bot
sudo -u <ваш_пользователь> .venv/bin/pip install -r requirements.txt
sudo systemctl restart free-domains-bot
```

## Автодеплой (GitHub Actions)

После пуша в `main` workflow `Deploy` запускает CI (`ci.yml`: синтаксис, импорты, shellcheck), а при успехе по SSH выполняет на сервере `deploy/deploy.sh <sha>`. Скрипт делает `git merge --ff-only` на этот коммит, проверяет синтаксис, при изменении `requirements.txt` ставит зависимости и перезапускает бота. Если бот не поднялся, происходит откат на предыдущий коммит. Pull request проходят только CI.

### Настройка (один раз)

1. На сервере создайте отдельный ключ и разрешите ему только запуск деплоя (в `~/.ssh/authorized_keys` пользователя сервиса):

   ```bash
   ssh-keygen -t ed25519 -N '' -C gh-actions-deploy -f deploy_key
   echo "command=\"/path/to/free_domains_bot/deploy/deploy.sh\",restrict $(cat deploy_key.pub)" >> ~/.ssh/authorized_keys
   ```

2. `sudo bash deploy/install.sh` ставит правило sudoers: пользователю сервиса разрешён только `systemctl restart free-domains-bot.service`.
3. В GitHub: Settings → Secrets and variables → Actions → создайте секреты:

   | Секрет | Значение |
   | --- | --- |
   | `DEPLOY_SSH_KEY` | приватный ключ `deploy_key` |
   | `DEPLOY_HOST` | адрес сервера |
   | `DEPLOY_USER` | пользователь сервиса |
   | `DEPLOY_KNOWN_HOSTS` | строка из `ssh-keyscan -t ed25519 <host>` (сверьте отпечаток) |

4. Рекомендуется включить защиту ветки `main`: merge только через PR с успешным `CI`.

Деплой вручную: `deploy/deploy.sh` (текущий `origin/main`) или `deploy/deploy.sh <sha>`. Правки unit-файлов и sudoers при деплое не применяются автоматически: скрипт предупредит, тогда выполните `sudo bash deploy/install.sh`. Код на сервере руками не правьте, иначе `ff-only` откажет.

## Остановка

```bash
sudo systemctl stop free-domains-bot
sudo systemctl disable free-domains-bot-report.timer
```
