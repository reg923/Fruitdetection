"""
SQLite-backed Operational Data Store for Farm Watchman, Farm Manager, and Admin Portal.
Persists real detection telemetry plus sector management, watchman gate logs, and staff roster.
"""

import copy
import json
import os
import sqlite3
import uuid
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional


BASE_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = BASE_DIR / "data"
DB_PATH = DATA_DIR / "fruitscan_ops.db"

VALID_SCAN_STATUSES = {"Pending", "Verified", "Flagged"}
VALID_SECTOR_STATUSES = {"Active", "Harvesting", "Watch", "Locked"}
VALID_LOG_TYPES = {"Gate Check", "Harvest Dispatch", "Perimeter Alert", "Equipment Check"}
VALID_SEVERITIES = {"Normal", "Attention", "Urgent"}
VALID_STAFF_ROLES = {"Watchman", "Farm Manager", "Admin", "Farmer"}
VALID_STAFF_STATUSES = {"On Duty", "Off Duty", "Standby"}

DEFAULT_SYSTEM_CONFIG: Dict[str, Any] = {
    "default_threshold": 0.50,
    "default_speed_mode": "balanced",
    "auto_flag_below_conf": 0.55,
    "maintenance_mode": False,
    "system_notice": "",
    "enabled_models": {
        "mobilenet_v3": True,
        "efficientnet_b0": True,
        "resnet50": True,
    },
    "calibration": {
        "mobilenet_v3": {"temperature": 3.0, "bias": -0.35},
        "efficientnet_b0": {"temperature": 2.8, "bias": -0.15},
        "resnet50": {"temperature": 2.6, "bias": 0.05},
    },
    "updated_by": "System Default",
    "updated_at": "",
}

DEFAULT_HARVEST_TARGETS: Dict[str, Any] = {
    "configured": False,
    "Watermelon": 0,
    "Dragon Fruit": 0,
    "Kiwi": 0,
    "Orange": 0,
    "min_conf_alert_pct": None,
    "updated_by": "",
    "updated_at": "",
}


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


@contextmanager
def _db_conn():
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(DB_PATH), timeout=10.0, check_same_thread=False)
    conn.row_factory = sqlite3.Row
    try:
        yield conn
        conn.commit()
    finally:
        conn.close()


def init_ops_db() -> None:
    """Create operational SQLite tables if they do not exist."""
    with _db_conn() as conn:
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS scan_logs (
                id TEXT PRIMARY KEY,
                timestamp TEXT NOT NULL,
                source TEXT NOT NULL DEFAULT 'detect',
                model TEXT NOT NULL,
                speed_mode TEXT NOT NULL DEFAULT 'balanced',
                threshold REAL NOT NULL DEFAULT 0.50,
                farmer_name TEXT NOT NULL DEFAULT 'Farmer',
                farm_name TEXT NOT NULL DEFAULT '',
                sector_name TEXT NOT NULL DEFAULT '',
                total_count INTEGER NOT NULL DEFAULT 0,
                overall_confidence REAL NOT NULL DEFAULT 0.0,
                inference_time_ms REAL NOT NULL DEFAULT 0.0,
                watermelon_count INTEGER NOT NULL DEFAULT 0,
                dragon_fruit_count INTEGER NOT NULL DEFAULT 0,
                kiwi_count INTEGER NOT NULL DEFAULT 0,
                orange_count INTEGER NOT NULL DEFAULT 0,
                status TEXT NOT NULL DEFAULT 'Pending',
                review_note TEXT NOT NULL DEFAULT '',
                reviewed_by TEXT NOT NULL DEFAULT '',
                reviewed_at TEXT NOT NULL DEFAULT ''
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS farm_sectors (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                crop_focus TEXT NOT NULL DEFAULT 'Mixed',
                status TEXT NOT NULL DEFAULT 'Active',
                assigned_watchman TEXT NOT NULL DEFAULT '',
                notes TEXT NOT NULL DEFAULT '',
                updated_at TEXT NOT NULL
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS watch_logs (
                id TEXT PRIMARY KEY,
                timestamp TEXT NOT NULL,
                guard_name TEXT NOT NULL,
                sector_name TEXT NOT NULL DEFAULT 'Main Gate',
                event_type TEXT NOT NULL DEFAULT 'Gate Check',
                severity TEXT NOT NULL DEFAULT 'Normal',
                summary TEXT NOT NULL,
                resolved INTEGER NOT NULL DEFAULT 0,
                resolved_by TEXT NOT NULL DEFAULT '',
                resolved_at TEXT NOT NULL DEFAULT ''
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS staff_roster (
                id TEXT PRIMARY KEY,
                full_name TEXT NOT NULL,
                role TEXT NOT NULL DEFAULT 'Watchman',
                assigned_area TEXT NOT NULL DEFAULT '',
                shift TEXT NOT NULL DEFAULT 'Day Shift',
                status TEXT NOT NULL DEFAULT 'On Duty',
                created_at TEXT NOT NULL
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS system_config (
                key TEXT PRIMARY KEY,
                value_json TEXT NOT NULL,
                updated_at TEXT NOT NULL
            )
            """
        )


def _merge_system_config(raw: Optional[Dict[str, Any]]) -> Dict[str, Any]:
    cfg = copy.deepcopy(DEFAULT_SYSTEM_CONFIG)
    if not isinstance(raw, dict):
        return cfg
    if "default_threshold" in raw:
        try:
            t = float(raw["default_threshold"])
            if 0.15 <= t <= 0.95:
                cfg["default_threshold"] = round(t, 2)
        except (TypeError, ValueError):
            pass
    if raw.get("default_speed_mode") in ("fast", "balanced", "high_detail"):
        cfg["default_speed_mode"] = raw["default_speed_mode"]
    if "auto_flag_below_conf" in raw:
        try:
            af = float(raw["auto_flag_below_conf"])
            cfg["auto_flag_below_conf"] = round(max(0.0, min(0.95, af)), 2)
        except (TypeError, ValueError):
            pass
    if "maintenance_mode" in raw:
        cfg["maintenance_mode"] = bool(raw["maintenance_mode"])
    if "system_notice" in raw:
        cfg["system_notice"] = str(raw["system_notice"] or "").strip()[:240]
    if isinstance(raw.get("enabled_models"), dict):
        for arch in ("mobilenet_v3", "efficientnet_b0", "resnet50"):
            if arch in raw["enabled_models"]:
                cfg["enabled_models"][arch] = bool(raw["enabled_models"][arch])
    if isinstance(raw.get("calibration"), dict):
        for arch in ("mobilenet_v3", "efficientnet_b0", "resnet50"):
            spec = raw["calibration"].get(arch)
            if isinstance(spec, dict):
                try:
                    temp = float(spec.get("temperature", cfg["calibration"][arch]["temperature"]))
                    bias = float(spec.get("bias", cfg["calibration"][arch]["bias"]))
                    cfg["calibration"][arch] = {
                        "temperature": round(max(0.5, min(8.0, temp)), 2),
                        "bias": round(max(-3.0, min(3.0, bias)), 2),
                    }
                except (TypeError, ValueError):
                    pass
    if "updated_by" in raw and raw["updated_by"]:
        cfg["updated_by"] = str(raw["updated_by"]).strip()
    if "updated_at" in raw:
        cfg["updated_at"] = str(raw["updated_at"] or "")
    return cfg


def get_system_config() -> Dict[str, Any]:
    with _db_conn() as conn:
        row = conn.execute("SELECT value_json FROM system_config WHERE key = 'active'").fetchone()
    if not row:
        return _merge_system_config(None)
    try:
        return _merge_system_config(json.loads(row["value_json"]))
    except Exception:
        return _merge_system_config(None)


def update_system_config(patch: Dict[str, Any], updated_by: str = "System Admin") -> Dict[str, Any]:
    current = get_system_config()
    if isinstance(patch, dict):
        for k in ("default_threshold", "default_speed_mode", "auto_flag_below_conf", "maintenance_mode", "system_notice"):
            if k in patch:
                current[k] = patch[k]
        if isinstance(patch.get("enabled_models"), dict):
            current["enabled_models"].update(patch["enabled_models"])
        if isinstance(patch.get("calibration"), dict):
            for arch, spec in patch["calibration"].items():
                if arch in current["calibration"] and isinstance(spec, dict):
                    current["calibration"][arch].update(spec)
    now = _utc_now_iso()
    current["updated_by"] = (updated_by or "System Admin").strip()
    current["updated_at"] = now
    merged = _merge_system_config(current)
    with _db_conn() as conn:
        conn.execute(
            """
            INSERT INTO system_config (key, value_json, updated_at)
            VALUES ('active', ?, ?)
            ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json, updated_at = excluded.updated_at
            """,
            (json.dumps(merged), now),
        )
    return merged


def reset_system_config(updated_by: str = "System Admin") -> Dict[str, Any]:
    cfg = copy.deepcopy(DEFAULT_SYSTEM_CONFIG)
    cfg["updated_by"] = (updated_by or "System Admin").strip()
    cfg["updated_at"] = _utc_now_iso()
    with _db_conn() as conn:
        conn.execute("DELETE FROM system_config WHERE key = 'active'")
    return cfg


def get_harvest_targets() -> Dict[str, Any]:
    """Return real Farm Manager harvest quotas from SQLite (unconfigured until saved)."""
    targets = copy.deepcopy(DEFAULT_HARVEST_TARGETS)
    with _db_conn() as conn:
        row = conn.execute("SELECT value_json FROM system_config WHERE key = 'mgr_targets'").fetchone()
    if not row:
        return targets
    try:
        raw = json.loads(row["value_json"])
        if isinstance(raw, dict):
            targets["configured"] = bool(raw.get("configured", True))
            for k in ("Watermelon", "Dragon Fruit", "Kiwi", "Orange"):
                if k in raw:
                    targets[k] = max(0, int(raw[k] or 0))
            if raw.get("min_conf_alert_pct") is not None:
                targets["min_conf_alert_pct"] = max(10, min(95, int(raw["min_conf_alert_pct"])))
            targets["updated_by"] = str(raw.get("updated_by") or "")
            targets["updated_at"] = str(raw.get("updated_at") or "")
    except Exception:
        pass
    return targets


def update_harvest_targets(patch: Dict[str, Any], updated_by: str = "Farm Manager") -> Dict[str, Any]:
    """Persist real Farm Manager daily quotas and quality alert cutoff in SQLite."""
    current = get_harvest_targets()
    if isinstance(patch, dict):
        for k in ("Watermelon", "Dragon Fruit", "Kiwi", "Orange"):
            if k in patch:
                current[k] = max(0, int(patch[k] or 0))
        if patch.get("min_conf_alert_pct") is not None:
            current["min_conf_alert_pct"] = max(10, min(95, int(patch["min_conf_alert_pct"])))
    current["configured"] = any(current[k] > 0 for k in ("Watermelon", "Dragon Fruit", "Kiwi", "Orange")) or (
        current["min_conf_alert_pct"] is not None
    )
    now = _utc_now_iso()
    current["updated_by"] = (updated_by or "Farm Manager").strip()
    current["updated_at"] = now
    with _db_conn() as conn:
        conn.execute(
            """
            INSERT INTO system_config (key, value_json, updated_at)
            VALUES ('mgr_targets', ?, ?)
            ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json, updated_at = excluded.updated_at
            """,
            (json.dumps(current), now),
        )
    return current


def _extract_fruit_counts(categories: Optional[List[Dict[str, Any]]]) -> Dict[str, int]:
    counts = {
        "Watermelon": 0,
        "Dragon Fruit": 0,
        "Kiwi": 0,
        "Orange": 0,
    }
    for cat in categories or []:
        name = str(cat.get("fruit_type") or cat.get("name") or "").strip()
        if name in counts:
            try:
                counts[name] += int(cat.get("count") or 0)
            except (TypeError, ValueError):
                pass
    return counts


def record_scan_result(
    result: Dict[str, Any],
    *,
    source: str = "detect",
    threshold: float = 0.50,
    farmer_name: Optional[str] = None,
    farm_name: Optional[str] = None,
    sector_name: Optional[str] = None,
    scan_id: Optional[str] = None,
    timestamp: Optional[str] = None,
) -> Dict[str, Any]:
    """Persist a completed real detection or comparison-branch result."""
    counts = _extract_fruit_counts(result.get("categories"))
    sid = scan_id or f"ops_{uuid.uuid4().hex[:12]}"
    ts = timestamp or _utc_now_iso()
    f_name = (farmer_name or "").strip() or "Farmer"
    fm_name = (farm_name or "").strip()
    sec_name = (sector_name or "").strip()
    overall_conf = round(float(result.get("overall_confidence") or 0.0), 4)
    total_cnt = int(result.get("total_count") or 0)
    sys_cfg = get_system_config()
    auto_flag_cutoff = float(sys_cfg.get("auto_flag_below_conf") or 0.0)
    status = "Pending"
    review_note = ""
    if total_cnt > 0 and overall_conf > 0 and auto_flag_cutoff > 0 and overall_conf < auto_flag_cutoff:
        status = "Flagged"
        review_note = f"Auto-flagged: confidence {round(overall_conf * 100, 1)}% below {round(auto_flag_cutoff * 100)}% policy"
    elif total_cnt == 0:
        review_note = "No supported fruit detected (non-fruit or unsupported crop)"

    row_data = {
        "id": sid,
        "timestamp": ts,
        "source": source,
        "model": str(result.get("model") or "resnet50"),
        "speed_mode": str(result.get("speed_mode") or "balanced"),
        "threshold": round(float(threshold), 2),
        "farmer_name": f_name,
        "farm_name": fm_name,
        "sector_name": sec_name,
        "total_count": total_cnt,
        "overall_confidence": overall_conf,
        "inference_time_ms": round(float(result.get("inference_time_ms") or 0.0), 2),
        "watermelon_count": counts["Watermelon"],
        "dragon_fruit_count": counts["Dragon Fruit"],
        "kiwi_count": counts["Kiwi"],
        "orange_count": counts["Orange"],
        "status": status,
        "review_note": review_note,
        "reviewed_by": "Auto Policy" if status == "Flagged" else "",
        "reviewed_at": ts if status == "Flagged" else "",
    }
    with _db_conn() as conn:
        conn.execute(
            """
            INSERT OR IGNORE INTO scan_logs (
                id, timestamp, source, model, speed_mode, threshold,
                farmer_name, farm_name, sector_name, total_count,
                overall_confidence, inference_time_ms,
                watermelon_count, dragon_fruit_count, kiwi_count, orange_count,
                status, review_note, reviewed_by, reviewed_at
            ) VALUES (
                :id, :timestamp, :source, :model, :speed_mode, :threshold,
                :farmer_name, :farm_name, :sector_name, :total_count,
                :overall_confidence, :inference_time_ms,
                :watermelon_count, :dragon_fruit_count, :kiwi_count, :orange_count,
                :status, :review_note, :reviewed_by, :reviewed_at
            )
            """,
            row_data,
        )
    return row_data


def list_scan_logs(
    *,
    status: Optional[str] = None,
    model: Optional[str] = None,
    limit: int = 100,
) -> List[Dict[str, Any]]:
    clauses: List[str] = []
    params: List[Any] = []
    if status and status in VALID_SCAN_STATUSES:
        clauses.append("status = ?")
        params.append(status)
    if model and model in {"mobilenet_v3", "efficientnet_b0", "resnet50"}:
        clauses.append("model = ?")
        params.append(model)
    where = f"WHERE {' AND '.join(clauses)}" if clauses else ""
    safe_limit = max(1, min(500, int(limit)))
    with _db_conn() as conn:
        rows = conn.execute(
            f"SELECT * FROM scan_logs {where} ORDER BY timestamp DESC LIMIT ?",
            [*params, safe_limit],
        ).fetchall()
    return [dict(r) for r in rows]


def update_scan_review(
    scan_id: str,
    *,
    status: str,
    review_note: str = "",
    reviewed_by: str = "",
) -> Optional[Dict[str, Any]]:
    if status not in VALID_SCAN_STATUSES:
        raise ValueError(f"Unsupported review status: {status}")
    now = _utc_now_iso()
    with _db_conn() as conn:
        cur = conn.execute(
            """
            UPDATE scan_logs
            SET status = ?, review_note = ?, reviewed_by = ?, reviewed_at = ?
            WHERE id = ?
            """,
            (status, (review_note or "").strip(), (reviewed_by or "").strip(), now, scan_id),
        )
        if cur.rowcount == 0:
            return None
        row = conn.execute("SELECT * FROM scan_logs WHERE id = ?", (scan_id,)).fetchone()
    return dict(row) if row else None


def delete_scan_log(scan_id: str) -> bool:
    with _db_conn() as conn:
        cur = conn.execute("DELETE FROM scan_logs WHERE id = ?", (scan_id,))
    return cur.rowcount > 0


def clear_all_scan_logs() -> int:
    with _db_conn() as conn:
        cur = conn.execute("DELETE FROM scan_logs")
    return cur.rowcount


def bulk_verify_pending_scans(*, min_confidence: float = 0.0, reviewed_by: str = "Farm Manager") -> int:
    """Approve all pending scans whose confidence meets min_confidence."""
    now = _utc_now_iso()
    cutoff = max(0.0, min(1.0, float(min_confidence)))
    with _db_conn() as conn:
        cur = conn.execute(
            """
            UPDATE scan_logs
            SET status = 'Verified',
                review_note = COALESCE(NULLIF(review_note, ''), 'Bulk-approved by Farm Manager'),
                reviewed_by = ?,
                reviewed_at = ?
            WHERE status = 'Pending'
              AND (total_count = 0 OR overall_confidence >= ? OR overall_confidence = 0)
            """,
            ((reviewed_by or "Farm Manager").strip(), now, cutoff),
        )
    return cur.rowcount


def sync_history_scans(entries: List[Dict[str, Any]], *, farmer_name: str = "Farmer", farm_name: str = "") -> int:
    """Import prior localStorage scan entries without duplicating already-recorded SQLite scans."""
    if not entries:
        return 0
    sys_cfg = get_system_config()
    auto_flag_cutoff = float(sys_cfg.get("auto_flag_below_conf") or 0.0)
    inserted = 0
    with _db_conn() as conn:
        existing_rows = conn.execute(
            "SELECT id, timestamp, model, total_count, overall_confidence FROM scan_logs"
        ).fetchall()
        existing_ids = {r["id"] for r in existing_rows}

        def _already_recorded(item_id: str, ts: str, model_key: str, total_cnt: int, conf: float) -> bool:
            if item_id in existing_ids:
                return True
            try:
                t_item = datetime.fromisoformat(ts.replace("Z", "+00:00")).timestamp()
            except Exception:
                return False
            for er in existing_rows:
                if er["model"] == model_key and int(er["total_count"] or 0) == total_cnt and abs(float(er["overall_confidence"] or 0.0) - conf) < 0.001:
                    try:
                        t_er = datetime.fromisoformat(str(er["timestamp"]).replace("Z", "+00:00")).timestamp()
                        if abs(t_er - t_item) <= 3.0:
                            return True
                    except Exception:
                        pass
            return False

        for item in entries:
            if not isinstance(item, dict) or not (item.get("ops_scan_id") or item.get("id")):
                continue
            sid = str(item.get("ops_scan_id") or item["id"]).strip()[:64]
            counts = _extract_fruit_counts(item.get("categories"))
            total_cnt = int(item.get("totalCount") or item.get("total_count") or sum(counts.values()))
            overall_conf = round(float(item.get("confidence") or item.get("overall_confidence") or 0.0), 4)
            ts = str(item.get("timestamp") or _utc_now_iso())
            model_key = str(item.get("model") or "resnet50")
            if _already_recorded(sid, ts, model_key, total_cnt, overall_conf):
                continue

            entry_farmer = (str(item.get("farmer_name") or "").strip()) or (farmer_name or "").strip() or "Farmer"
            entry_farm = (str(item.get("farm_name") or "").strip()) or (farm_name or "").strip()
            status = "Pending"
            review_note = ""
            reviewed_by = ""
            reviewed_at = ""
            if total_cnt > 0 and overall_conf > 0 and auto_flag_cutoff > 0 and overall_conf < auto_flag_cutoff:
                status = "Flagged"
                review_note = f"Auto-flagged: confidence {round(overall_conf * 100, 1)}% below {round(auto_flag_cutoff * 100)}% policy"
                reviewed_by = "Auto Policy"
                reviewed_at = ts
            cur = conn.execute(
                """
                INSERT OR IGNORE INTO scan_logs (
                    id, timestamp, source, model, speed_mode, threshold,
                    farmer_name, farm_name, sector_name, total_count,
                    overall_confidence, inference_time_ms,
                    watermelon_count, dragon_fruit_count, kiwi_count, orange_count,
                    status, review_note, reviewed_by, reviewed_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    sid,
                    ts,
                    str(item.get("source") or "detect"),
                    model_key,
                    str(item.get("speed_mode") or "balanced"),
                    round(float(item.get("threshold") or 0.50), 2),
                    entry_farmer,
                    entry_farm,
                    "",
                    total_cnt,
                    overall_conf,
                    round(float(item.get("latencyMs") or item.get("inference_time_ms") or 0.0), 2),
                    counts["Watermelon"],
                    counts["Dragon Fruit"],
                    counts["Kiwi"],
                    counts["Orange"],
                    status,
                    review_note,
                    reviewed_by,
                    reviewed_at,
                ),
            )
            if cur.rowcount > 0:
                existing_ids.add(sid)
                inserted += cur.rowcount
    return inserted


def list_sectors() -> List[Dict[str, Any]]:
    with _db_conn() as conn:
        rows = conn.execute("SELECT * FROM farm_sectors ORDER BY updated_at DESC").fetchall()
    return [dict(r) for r in rows]


def create_sector(
    *,
    name: str,
    crop_focus: str = "Mixed",
    status: str = "Active",
    assigned_watchman: str = "",
    notes: str = "",
) -> Dict[str, Any]:
    clean_name = (name or "").strip()
    if not clean_name:
        raise ValueError("Sector name is required")
    clean_status = status if status in VALID_SECTOR_STATUSES else "Active"
    entry = {
        "id": f"sec_{uuid.uuid4().hex[:10]}",
        "name": clean_name,
        "crop_focus": (crop_focus or "Mixed").strip(),
        "status": clean_status,
        "assigned_watchman": (assigned_watchman or "").strip(),
        "notes": (notes or "").strip(),
        "updated_at": _utc_now_iso(),
    }
    with _db_conn() as conn:
        conn.execute(
            """
            INSERT INTO farm_sectors (id, name, crop_focus, status, assigned_watchman, notes, updated_at)
            VALUES (:id, :name, :crop_focus, :status, :assigned_watchman, :notes, :updated_at)
            """,
            entry,
        )
    return entry


def update_sector(sector_id: str, updates: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    with _db_conn() as conn:
        existing = conn.execute("SELECT * FROM farm_sectors WHERE id = ?", (sector_id,)).fetchone()
        if not existing:
            return None
        row = dict(existing)
        if "status" in updates and updates["status"] in VALID_SECTOR_STATUSES:
            row["status"] = updates["status"]
        if "assigned_watchman" in updates:
            row["assigned_watchman"] = str(updates["assigned_watchman"] or "").strip()
        if "crop_focus" in updates and updates["crop_focus"]:
            row["crop_focus"] = str(updates["crop_focus"]).strip()
        if "notes" in updates:
            row["notes"] = str(updates["notes"] or "").strip()
        row["updated_at"] = _utc_now_iso()
        conn.execute(
            """
            UPDATE farm_sectors
            SET crop_focus = :crop_focus, status = :status,
                assigned_watchman = :assigned_watchman, notes = :notes, updated_at = :updated_at
            WHERE id = :id
            """,
            row,
        )
    return row


def delete_sector(sector_id: str) -> bool:
    with _db_conn() as conn:
        cur = conn.execute("DELETE FROM farm_sectors WHERE id = ?", (sector_id,))
    return cur.rowcount > 0


def list_watch_logs(limit: int = 100) -> List[Dict[str, Any]]:
    safe_limit = max(1, min(300, int(limit)))
    with _db_conn() as conn:
        rows = conn.execute(
            "SELECT * FROM watch_logs ORDER BY resolved ASC, timestamp DESC LIMIT ?",
            (safe_limit,),
        ).fetchall()
    return [dict(r) for r in rows]


def create_watch_log(
    *,
    guard_name: str,
    sector_name: str = "Main Gate",
    event_type: str = "Gate Check",
    severity: str = "Normal",
    summary: str,
) -> Dict[str, Any]:
    clean_guard = (guard_name or "").strip() or "Watchman"
    clean_summary = (summary or "").strip()
    if not clean_summary:
        raise ValueError("Log summary is required")
    entry = {
        "id": f"wl_{uuid.uuid4().hex[:10]}",
        "timestamp": _utc_now_iso(),
        "guard_name": clean_guard,
        "sector_name": (sector_name or "Main Gate").strip(),
        "event_type": event_type if event_type in VALID_LOG_TYPES else "Gate Check",
        "severity": severity if severity in VALID_SEVERITIES else "Normal",
        "summary": clean_summary,
        "resolved": 0,
        "resolved_by": "",
        "resolved_at": "",
    }
    with _db_conn() as conn:
        conn.execute(
            """
            INSERT INTO watch_logs (id, timestamp, guard_name, sector_name, event_type, severity, summary, resolved, resolved_by, resolved_at)
            VALUES (:id, :timestamp, :guard_name, :sector_name, :event_type, :severity, :summary, :resolved, :resolved_by, :resolved_at)
            """,
            entry,
        )
    return entry


def resolve_watch_log(log_id: str, resolved: bool = True, resolved_by: str = "") -> Optional[Dict[str, Any]]:
    now = _utc_now_iso() if resolved else ""
    by = (resolved_by or "").strip() if resolved else ""
    with _db_conn() as conn:
        cur = conn.execute(
            "UPDATE watch_logs SET resolved = ?, resolved_by = ?, resolved_at = ? WHERE id = ?",
            (1 if resolved else 0, by, now, log_id),
        )
        if cur.rowcount == 0:
            return None
        row = conn.execute("SELECT * FROM watch_logs WHERE id = ?", (log_id,)).fetchone()
    return dict(row) if row else None


def delete_watch_log(log_id: str) -> bool:
    with _db_conn() as conn:
        cur = conn.execute("DELETE FROM watch_logs WHERE id = ?", (log_id,))
    return cur.rowcount > 0


def list_staff() -> List[Dict[str, Any]]:
    with _db_conn() as conn:
        rows = conn.execute("SELECT * FROM staff_roster ORDER BY created_at DESC").fetchall()
    return [dict(r) for r in rows]


def create_staff(
    *,
    full_name: str,
    role: str = "Watchman",
    assigned_area: str = "",
    shift: str = "Day Shift",
    status: str = "On Duty",
) -> Dict[str, Any]:
    clean_name = (full_name or "").strip()
    if not clean_name:
        raise ValueError("Staff name is required")
    entry = {
        "id": f"stf_{uuid.uuid4().hex[:10]}",
        "full_name": clean_name,
        "role": role if role in VALID_STAFF_ROLES else "Watchman",
        "assigned_area": (assigned_area or "").strip(),
        "shift": (shift or "Day Shift").strip(),
        "status": status if status in VALID_STAFF_STATUSES else "On Duty",
        "created_at": _utc_now_iso(),
    }
    with _db_conn() as conn:
        conn.execute(
            """
            INSERT INTO staff_roster (id, full_name, role, assigned_area, shift, status, created_at)
            VALUES (:id, :full_name, :role, :assigned_area, :shift, :status, :created_at)
            """,
            entry,
        )
    return entry


def update_staff(staff_id: str, updates: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    with _db_conn() as conn:
        existing = conn.execute("SELECT * FROM staff_roster WHERE id = ?", (staff_id,)).fetchone()
        if not existing:
            return None
        row = dict(existing)
        if "role" in updates and updates["role"] in VALID_STAFF_ROLES:
            row["role"] = updates["role"]
        if "status" in updates and updates["status"] in VALID_STAFF_STATUSES:
            row["status"] = updates["status"]
        if "assigned_area" in updates:
            row["assigned_area"] = str(updates["assigned_area"] or "").strip()
        if "shift" in updates and updates["shift"]:
            row["shift"] = str(updates["shift"]).strip()
        conn.execute(
            """
            UPDATE staff_roster
            SET role = :role, status = :status, assigned_area = :assigned_area, shift = :shift
            WHERE id = :id
            """,
            row,
        )
    return row


def delete_staff(staff_id: str) -> bool:
    with _db_conn() as conn:
        cur = conn.execute("DELETE FROM staff_roster WHERE id = ?", (staff_id,))
    return cur.rowcount > 0


def build_ops_overview() -> Dict[str, Any]:
    """Compute live aggregated metrics purely from recorded SQLite operational rows."""
    with _db_conn() as conn:
        scan_row = conn.execute(
            """
            SELECT
                COUNT(*) AS total_scans,
                COALESCE(SUM(total_count), 0) AS total_fruits,
                COALESCE(SUM(watermelon_count), 0) AS watermelon,
                COALESCE(SUM(dragon_fruit_count), 0) AS dragon_fruit,
                COALESCE(SUM(kiwi_count), 0) AS kiwi,
                COALESCE(SUM(orange_count), 0) AS orange,
                COALESCE(AVG(NULLIF(overall_confidence, 0)), 0.0) AS avg_confidence,
                COALESCE(AVG(NULLIF(inference_time_ms, 0)), 0.0) AS avg_latency_ms,
                SUM(CASE WHEN status = 'Pending' THEN 1 ELSE 0 END) AS pending_reviews,
                SUM(CASE WHEN status = 'Verified' THEN 1 ELSE 0 END) AS verified_scans,
                SUM(CASE WHEN status = 'Flagged' THEN 1 ELSE 0 END) AS flagged_scans
            FROM scan_logs
            """
        ).fetchone()

        model_rows = conn.execute(
            """
            SELECT
                model,
                COUNT(*) AS runs,
                COALESCE(SUM(total_count), 0) AS fruits_detected,
                COALESCE(AVG(NULLIF(overall_confidence, 0)), 0.0) AS avg_confidence,
                COALESCE(AVG(NULLIF(inference_time_ms, 0)), 0.0) AS avg_latency_ms
            FROM scan_logs
            GROUP BY model
            """
        ).fetchall()

        watch_row = conn.execute(
            """
            SELECT
                COUNT(*) AS total_logs,
                SUM(CASE WHEN resolved = 0 THEN 1 ELSE 0 END) AS open_logs,
                SUM(CASE WHEN resolved = 0 AND severity = 'Urgent' THEN 1 ELSE 0 END) AS urgent_open
            FROM watch_logs
            """
        ).fetchone()

        sec_row = conn.execute(
            """
            SELECT
                COUNT(*) AS total_sectors,
                SUM(CASE WHEN status = 'Watch' OR status = 'Locked' THEN 1 ELSE 0 END) AS attention_sectors
            FROM farm_sectors
            """
        ).fetchone()

        staff_row = conn.execute(
            """
            SELECT
                COUNT(*) AS total_staff,
                SUM(CASE WHEN status = 'On Duty' THEN 1 ELSE 0 END) AS on_duty
            FROM staff_roster
            """
        ).fetchone()

    s = dict(scan_row)
    w = dict(watch_row)
    sec = dict(sec_row)
    st = dict(staff_row)

    return {
        "scans": {
            "total": int(s["total_scans"] or 0),
            "total_fruits": int(s["total_fruits"] or 0),
            "pending": int(s["pending_reviews"] or 0),
            "verified": int(s["verified_scans"] or 0),
            "flagged": int(s["flagged_scans"] or 0),
            "avg_confidence": round(float(s["avg_confidence"] or 0.0), 4),
            "avg_latency_ms": round(float(s["avg_latency_ms"] or 0.0), 1),
            "by_fruit": {
                "Watermelon": int(s["watermelon"] or 0),
                "Dragon Fruit": int(s["dragon_fruit"] or 0),
                "Kiwi": int(s["kiwi"] or 0),
                "Orange": int(s["orange"] or 0),
            },
            "by_model": [dict(r) for r in model_rows],
        },
        "watch_logs": {
            "total": int(w["total_logs"] or 0),
            "open": int(w["open_logs"] or 0),
            "urgent_open": int(w["urgent_open"] or 0),
        },
        "sectors": {
            "total": int(sec["total_sectors"] or 0),
            "attention": int(sec["attention_sectors"] or 0),
        },
        "staff": {
            "total": int(st["total_staff"] or 0),
            "on_duty": int(st["on_duty"] or 0),
        },
        "db_size_kb": round(os.path.getsize(DB_PATH) / 1024.0, 1) if DB_PATH.exists() else 0.0,
        "system_config": get_system_config(),
        "harvest_targets": get_harvest_targets(),
    }
