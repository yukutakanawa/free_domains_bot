import os
from datetime import datetime
from zoneinfo import ZoneInfo

from dotenv import load_dotenv
from slack_sdk import WebClient

from formatting import build_counts_message

load_dotenv()


def _require_env(name: str) -> str:
    value = (os.getenv(name) or "").strip()
    if not value:
        raise SystemExit(f"В .env не задано {name}")
    return value


def main() -> None:
    channel = _require_env("SLACK_REPORT_CHANNEL_ID")
    token = _require_env("SLACK_BOT_TOKEN")
    now_msk = datetime.now(ZoneInfo("Europe/Moscow")).strftime("%d.%m.%Y %H:%M")
    body = build_counts_message(force_refresh=True)
    text = f"*Ежедневный отчёт ({now_msk} МСК)*\n\n{body}"
    WebClient(token=token).chat_postMessage(channel=channel, text=text)


if __name__ == "__main__":
    main()