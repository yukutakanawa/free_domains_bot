import os
from collections import Counter
from typing import Any
from urllib.parse import urljoin

import requests

REQUIRED_TYPES = ("drop", "dropopt")


def _base_url() -> str:
    url = os.environ["REDASH_URL"].rstrip("/")
    if not url.startswith("http"):
        url = f"https://{url}"
    return url


def _headers() -> dict[str, str]:
    return {"Authorization": f"Key {os.environ['REDASH_API_KEY']}"}


def _query_id() -> int:
    return int(os.environ["REDASH_QUERY_ID"])


def _refresh_query(session: requests.Session, query_id: int) -> None:
    url = urljoin(_base_url() + "/", f"api/queries/{query_id}/refresh")
    timeout = int(os.getenv("REDASH_HTTP_TIMEOUT", "60"))
    resp = session.post(url, headers=_headers(), json={}, timeout=timeout)
    resp.raise_for_status()
    job = resp.json().get("job") or {}
    job_id = job.get("id")
    if not job_id:
        return
    status_url = urljoin(_base_url() + "/", f"api/jobs/{job_id}")
    for _ in range(int(os.getenv("REDASH_REFRESH_MAX_POLLS", "30"))):
        st = session.get(status_url, headers=_headers(), timeout=timeout)
        st.raise_for_status()
        payload = st.json().get("job") or {}
        if payload.get("status") in (3, 4):
            if payload.get("error"):
                raise RuntimeError(f"Redash refresh failed: {payload['error']}")
            return
    raise TimeoutError("Redash query refresh timed out")


def _fetch_results_json(
    session: requests.Session,
    query_id: int,
    *,
    max_age_override: int | None = None,
) -> dict[str, Any]:
    url = urljoin(_base_url() + "/", f"api/queries/{query_id}/results.json")
    params: dict[str, Any] = {}
    if max_age_override is not None:
        params["max_age"] = max_age_override
    else:
        max_age = os.getenv("REDASH_MAX_AGE")
        if max_age is not None and max_age != "":
            params["max_age"] = int(max_age)
    timeout = int(os.getenv("REDASH_HTTP_TIMEOUT", "60"))
    resp = session.get(url, headers=_headers(), params=params, timeout=timeout)
    resp.raise_for_status()
    return resp.json()


def _rows_from_payload(payload: dict[str, Any]) -> list[dict[str, Any]]:
    if "query_result" in payload:
        data = (payload.get("query_result") or {}).get("data") or {}
        return list(data.get("rows") or [])
    if "data" in payload:
        return list((payload.get("data") or {}).get("rows") or [])
    return []


def _normalize_key(name: str) -> str:
    return (name or "").strip().lower().replace(" ", "_")


def _counts_from_rows(rows: list[dict[str, Any]]) -> dict[str, int]:
    result = {t: 0 for t in REQUIRED_TYPES}
    if not rows:
        return result

    sample = rows[0]
    keys = {_normalize_key(k): k for k in sample.keys()}

    if "remaining" in keys and "domain_type" in keys:
        dt_key = keys["domain_type"]
        rem_key = keys["remaining"]
        for row in rows:
            dtype = _normalize_key(str(row.get(dt_key, "")))
            if dtype in result:
                result[dtype] = int(row.get(rem_key) or 0)
        return result

    type_key = keys.get("domain_type")
    if not type_key:
        raise ValueError(
            "В ответе Redash нет колонки domain_type "
            "(или domain_type + remaining для агрегированного запроса)."
        )
    counter: Counter[str] = Counter()
    for row in rows:
        dtype = _normalize_key(str(row.get(type_key, "")))
        if dtype in REQUIRED_TYPES:
            counter[dtype] += 1
    for t in REQUIRED_TYPES:
        result[t] = counter[t]
    return result


def _use_redash_cache() -> bool:
    return os.getenv("REDASH_USE_CACHE", "false").lower() in ("1", "true", "yes")


def fetch_remaining_by_type() -> dict[str, int]:
    """Как /free-domains: по умолчанию новый запуск запроса в Redash, не старый кэш."""
    query_id = _query_id()
    with requests.Session() as session:
        if not _use_redash_cache():
            _refresh_query(session, query_id)
            payload = _fetch_results_json(session, query_id, max_age_override=0)
        else:
            payload = _fetch_results_json(session, query_id)
    return _counts_from_rows(_rows_from_payload(payload))