import logging
import os
import re

from dotenv import load_dotenv
from slack_bolt import App
from slack_bolt.adapter.socket_mode import SocketModeHandler

from formatting import build_counts_message

load_dotenv()

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


def _require_env(name: str) -> str:
    value = (os.getenv(name) or "").strip()
    if not value:
        raise SystemExit(
            f"В .env не задано {name}. "
            "Slack: Basic Information → Signing Secret (SLACK_SIGNING_SECRET), "
            "OAuth → Bot Token, Socket Mode → App-Level Token."
        )
    return value


app = App(
    token=_require_env("SLACK_BOT_TOKEN"),
    signing_secret=_require_env("SLACK_SIGNING_SECRET"),
)


def _post_counts(respond_or_say, *, ephemeral: bool = False):
    try:
        text = build_counts_message()
        respond_or_say(text, ephemeral=ephemeral)
    except Exception:
        logger.exception("domain count query failed")
        respond_or_say(
            "Не удалось получить данные из Redash. Проверьте REDASH_* в .env и логи бота.",
            ephemeral=ephemeral,
        )


@app.command("/free-domains")
def handle_free_domains(ack, respond):
    ack()
    _post_counts(lambda text, **_: respond(response_type="ephemeral", text=text), ephemeral=True)


@app.message(re.compile(r"(?i)(свободн|free).*домен|домен.*(остал|count|колич)"))
def handle_keyword(message, say):
    _post_counts(say)


@app.event("app_mention")
def handle_mention(event, say):
    text = (event.get("text") or "").lower()
    if any(k in text for k in ("домен", "domain", "count", "остал", "free", "свобод")):
        _post_counts(say)


if __name__ == "__main__":
    handler = SocketModeHandler(app, _require_env("SLACK_APP_TOKEN"))
    logger.info("Free Drop/Dropopt Domains Bot started (Socket Mode)")
    handler.start()