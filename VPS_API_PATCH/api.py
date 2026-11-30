import re
import time
from collections import defaultdict, deque
from pathlib import Path
from typing import Optional

from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field

from .db import (
    PATCH_STORAGE_DIR, init_db, setting, activate, license_link,
    list_remote_patches, remote_patch,
)

app = FastAPI(title="VIP License API", version="1.0.0")

_attempts = defaultdict(deque)
_RATE_WINDOW_SECONDS = 60
_RATE_LIMIT = 30


@app.on_event("startup")
def startup():
    init_db()
    PATCH_STORAGE_DIR.mkdir(parents=True, exist_ok=True)


class VerifyRequest(BaseModel):
    license_key: str = Field(min_length=8, max_length=64)
    device_id: str = Field(min_length=8, max_length=128)
    app_version: Optional[str] = Field(default=None, max_length=32)


def version_tuple(value: str):
    match = re.match(r"^(\\d+)\\.(\\d+)\\.(\\d+)", (value or "").strip())
    return tuple(int(part) for part in match.groups()) if match else None


def app_status(app_version: Optional[str] = None):
    maintenance = setting("maintenance", "0") == "1"
    minimum = setting("minimum_version", "")
    latest = setting("latest_version", "")
    update_enabled = setting("force_update_enabled", "0") == "1"
    current_tuple = version_tuple(app_version or "")
    minimum_tuple = version_tuple(minimum)
    update_required = bool(
        update_enabled and current_tuple is not None and minimum_tuple is not None
        and current_tuple < minimum_tuple
    )
    return {
        "maintenance": maintenance,
        "maintenance_message": setting(
            "maintenance_message", "Vexora Pro is under maintenance."
        ),
        "maintenance_telegram_link": (
            setting("maintenance_telegram_link", "")
            or setting("telegram_link", "")
        ),
        "force_update_enabled": update_enabled,
        "update_required": update_required,
        "current_version": app_version or "",
        "minimum_version": minimum,
        "latest_version": latest,
        "update_url": setting("update_url", ""),
        "update_message": setting("update_message", "A new version is required."),
    }


def enforce_rate_limit(request: Request):
    client_ip = request.headers.get("x-real-ip") or (
        request.client.host if request.client else "unknown"
    )
    now = time.monotonic()
    bucket = _attempts[client_ip]
    while bucket and now - bucket[0] > _RATE_WINDOW_SECONDS:
        bucket.popleft()
    if len(bucket) >= _RATE_LIMIT:
        raise HTTPException(status_code=429, detail="too_many_attempts")
    bucket.append(now)


@app.get("/health")
def health():
    return {"ok": True, "service": "vip-license-api"}


@app.get("/v1/app-config")
def app_config(app_version: Optional[str] = None):
    return app_status(app_version)


@app.post("/v1/verify")
def verify(body: VerifyRequest, request: Request):
    enforce_rate_limit(request)
    status = app_status(body.app_version)
    if status["maintenance"]:
        return {"ok": False, "reason": "maintenance", **status}
    if status["update_required"]:
        return {"ok": False, "reason": "update_required", **status}

    result = activate(body.license_key, body.device_id)
    if result.get("ok"):
        result["telegram_link"] = license_link(body.license_key)
    result.update(status)
    return result


@app.get("/v1/patches")
def patches_catalog():
    enabled = setting("patch_add_enabled", "1") == "1"
    items = []
    if enabled:
        for row in list_remote_patches(enabled_only=True):
            items.append({
                "slot": int(row["slot"]),
                "name": row["name"],
                "download_url": f"/v1/patches/{int(row['slot'])}/download",
            })
    return {"add_enabled": enabled, "patches": items}


@app.get("/v1/patches/{slot}/download")
def download_patch(slot: int):
    if not 1 <= slot <= 5:
        raise HTTPException(status_code=404, detail="patch_not_found")
    if setting("patch_add_enabled", "1") != "1":
        raise HTTPException(status_code=404, detail="patches_disabled")
    row = remote_patch(slot)
    if not row or not row["enabled"]:
        raise HTTPException(status_code=404, detail="patch_not_found")
    filename = Path(row["filename"]).name
    path = (PATCH_STORAGE_DIR / filename).resolve()
    if path.parent != PATCH_STORAGE_DIR or not path.is_file():
        raise HTTPException(status_code=404, detail="patch_file_missing")
    return FileResponse(
        path,
        media_type="application/octet-stream",
        filename=f"{row['name']}.3106",
        headers={"Cache-Control": "no-store"},
    )
