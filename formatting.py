from redash import fetch_remaining_by_type


def build_counts_message(*, force_refresh: bool = False) -> str:
    counts = fetch_remaining_by_type(force_refresh=force_refresh)
    total = counts["drop"] + counts["dropopt"]
    lines = [
        "*Свободные домены (без байера, GEO и Google Campaign)*",
        "_Источник: Redash_",
        "",
        f"• *drop* (registered): `{counts['drop']}`",
        f"• *dropopt* (hosted): `{counts['dropopt']}`",
        "",
        f"*Итого:* `{total}`",
    ]
    return "\n".join(lines)