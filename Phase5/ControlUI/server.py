#!/usr/bin/env python3
r"""
Phase 5B Unified Mobile + Desktop Remote Control Server
Zero external dependencies (Python 3 stdlib only).
Communicates safely with MT5 Phase 5 EAs via atomic JSON files under MQL5\Files\XAUUSD_Phase5\Control\.
"""

import argparse
import csv
import hashlib
import hmac
import http.cookies
import json
import os
import secrets
import sys
import time
from datetime import datetime, timezone
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any, Dict, Optional, Tuple


EA_MAGICS = {
    "ema50": 410000,
    "vwap": 430000,
}


class ControlBridgeService:
    def __init__(self, config: Dict[str, Any]):
        self.pin: str = str(os.environ.get("XAUUSD_UI_PIN") or config.get("pin", "2026"))
        self.mt5_control_dir = Path(
            os.environ.get("XAUUSD_MT5_CONTROL_DIR")
            or config.get("mt5_files_dir", ".")
        )
        self.audit_csv = Path(config.get("audit_log_csv", "control_audit.csv"))
        self.lot_min = float(config.get("lot_min", 0.01))
        self.lot_max = float(config.get("lot_max", 0.10))
        self.rr_min = float(config.get("rr_min", 0.25))
        self.rr_max = float(config.get("rr_max", 5.00))

        self.session_secret = secrets.token_bytes(32)
        self.valid_tokens: Dict[str, float] = {}
        self.failed_attempts: Dict[str, Tuple[int, float]] = {}

        self.mt5_control_dir.mkdir(parents=True, exist_ok=True)
        self.audit_csv.parent.mkdir(parents=True, exist_ok=True)
        if not self.audit_csv.exists():
            with self.audit_csv.open("w", newline="", encoding="utf-8") as f:
                csv.writer(f).writerow(
                    ["TimestampUTC", "Client", "EA", "Magic", "Seq", "EnableTrading", "Profile", "ExpPreset", "LotSize", "UseCustomRR", "RR", "ActionNote"]
                )

    def verify_pin(self, client_ip: str, candidate_pin: str) -> Tuple[bool, str, Optional[str]]:
        now = time.time()
        fails, locked_until = self.failed_attempts.get(client_ip, (0, 0.0))
        if locked_until > now:
            wait_s = int(locked_until - now) + 1
            return False, f"Too many attempts. Retry in {wait_s}s.", None

        if hmac.compare_digest(str(candidate_pin or ""), self.pin):
            self.failed_attempts.pop(client_ip, None)
            raw_id = secrets.token_hex(24)
            sig = hmac.new(self.session_secret, raw_id.encode("utf-8"), hashlib.sha256).hexdigest()
            token = f"{raw_id}.{sig}"
            self.valid_tokens[token] = now + 12 * 3600
            return True, "Authenticated", token

        fails += 1
        lock_t = now + 30.0 if fails >= 5 else 0.0
        if fails >= 5:
            fails = 0
        self.failed_attempts[client_ip] = (fails, lock_t)
        return False, "Invalid PIN", None

    def is_authenticated(self, token: Optional[str]) -> bool:
        if not token or "." not in token:
            return False
        raw_id, sig = token.split(".", 1)
        expected = hmac.new(self.session_secret, raw_id.encode("utf-8"), hashlib.sha256).hexdigest()
        if not hmac.compare_digest(sig, expected):
            return False
        exp = self.valid_tokens.get(token, 0.0)
        if exp < time.time():
            self.valid_tokens.pop(token, None)
            return False
        return True

    def logout(self, token: Optional[str]) -> None:
        if token:
            self.valid_tokens.pop(token, None)

    def _read_json_file(self, path: Path) -> Tuple[Optional[Dict[str, Any]], float]:
        if not path.exists():
            return None, -1.0
        try:
            age = max(0.0, time.time() - path.stat().st_mtime)
            text = path.read_text(encoding="utf-8", errors="replace").strip()
            if not text:
                return None, age
            return json.loads(text), age
        except Exception:
            return None, -1.0

    def get_state(self) -> Dict[str, Any]:
        eas: Dict[str, Any] = {}
        for key, magic in EA_MAGICS.items():
            status_path = self.mt5_control_dir / f"status_M{magic}.json"
            ctrl_path = self.mt5_control_dir / f"control_M{magic}.json"
            status_data, age = self._read_json_file(status_path)
            ctrl_data, _ = self._read_json_file(ctrl_path)
            connected = status_data is not None and age >= 0.0 and age <= 15.0
            eas[key] = {
                "magic": magic,
                "connected": connected,
                "statusAgeSeconds": round(age, 1) if age >= 0 else None,
                "status": status_data,
                "pendingControl": ctrl_data,
            }

        recent_audit = []
        if self.audit_csv.exists():
            try:
                with self.audit_csv.open("r", encoding="utf-8", errors="replace") as f:
                    rows = list(csv.DictReader(f))
                    recent_audit = rows[-12:][::-1]
            except Exception:
                recent_audit = []

        return {
            "serverTimeUtc": datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC"),
            "safetyBanner": "PHASE 5 DEMO / PAPER LOCKED — REAL MONEY DISABLED",
            "bounds": {
                "lotMin": self.lot_min,
                "lotMax": self.lot_max,
                "rrMin": self.rr_min,
                "rrMax": self.rr_max,
            },
            "eas": eas,
            "audit": recent_audit,
        }

    def apply_command(self, payload: Dict[str, Any], client_label: str = "WebUI") -> Tuple[bool, Dict[str, Any]]:
        ea_key = str(payload.get("ea", "")).lower().strip()
        if ea_key not in EA_MAGICS:
            return False, {"error": f"Unknown EA target '{ea_key}'"}

        # Strict enforcement: NEVER accept real-money overrides from remote UI
        if "executionMode" in payload or "allowRealAccountExecution" in payload or "requireDemoAccountOnly" in payload:
            return False, {"error": "Security Policy: ExecutionMode / RealAccount overrides are strictly forbidden in Phase 5"}

        magic = EA_MAGICS[ea_key]
        status_data, _ = self._read_json_file(self.mt5_control_dir / f"status_M{magic}.json")
        ctrl_path = self.mt5_control_dir / f"control_M{magic}.json"
        prev_ctrl, _ = self._read_json_file(ctrl_path)

        prev_seq = int((prev_ctrl or {}).get("commandSeq", 0))
        app_seq = int((status_data or {}).get("lastAppliedCommandSeq", 0))
        next_seq = max(prev_seq, app_seq) + 1

        try:
            raw_lot = float(payload.get("lotSize", (status_data or {}).get("lotSize", self.lot_min)))
        except (TypeError, ValueError):
            return False, {"error": "Invalid lotSize value"}
        lot = round(max(self.lot_min, min(self.lot_max, raw_lot)), 2)

        try:
            raw_rr = float(payload.get("riskRewardRatio", (status_data or {}).get("effectiveRR", 1.50)))
        except (TypeError, ValueError):
            return False, {"error": "Invalid riskRewardRatio value"}
        rr = round(max(self.rr_min, min(self.rr_max, raw_rr)), 2)

        profile = int(payload.get("profileOrPreset", (status_data or {}).get("activeProfile", 1)))
        profile = max(0, min(5, profile))
        exp_preset = int(payload.get("experimentPreset", (status_data or {}).get("experimentPreset", 1)))
        exp_preset = max(0, min(12, exp_preset))

        enable_trading = bool(payload.get("enableTrading", True))
        use_custom_rr = bool(payload.get("useCustomRR", False))
        reset_loss_stop = bool(payload.get("resetLossStop", False))
        emergency_close = bool(payload.get("emergencyCloseAll", False))

        cmd_obj = {
            "commandSeq": next_seq,
            "enableTrading": enable_trading,
            "profileOrPreset": profile,
            "experimentPreset": exp_preset,
            "lotSize": lot,
            "useCustomRR": use_custom_rr,
            "riskRewardRatio": rr,
            "resetLossStop": reset_loss_stop,
            "emergencyCloseAll": emergency_close,
            "sourceClient": str(payload.get("sourceClient") or client_label)[:24],
            "updatedAtIso": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        }

        tmp_path = ctrl_path.with_suffix(".tmp")
        tmp_path.write_text(json.dumps(cmd_obj, indent=2), encoding="utf-8")
        os.replace(tmp_path, ctrl_path)

        notes = []
        if abs(raw_lot - lot) > 1e-6:
            notes.append(f"Lot clamped {raw_lot}->{lot}")
        if abs(raw_rr - rr) > 1e-6:
            notes.append(f"RR clamped {raw_rr}->{rr}")
        if reset_loss_stop:
            notes.append("LossStopReset")
        if emergency_close:
            notes.append("EMERGENCY_CLOSE")
        action_note = "; ".join(notes) if notes else "SettingsUpdate"

        with self.audit_csv.open("a", newline="", encoding="utf-8") as f:
            csv.writer(f).writerow([
                cmd_obj["updatedAtIso"],
                cmd_obj["sourceClient"],
                ea_key,
                magic,
                next_seq,
                int(enable_trading),
                profile,
                exp_preset,
                f"{lot:.2f}",
                int(use_custom_rr),
                f"{rr:.2f}",
                action_note,
            ])

        return True, {"ok": True, "command": cmd_obj, "note": action_note}


def make_handler_class(service: ControlBridgeService, static_dir: Path):
    class Phase5Handler(BaseHTTPRequestHandler):
        def handle(self) -> None:
            try:
                super().handle()
            except (ConnectionResetError, ConnectionAbortedError, BrokenPipeError, TimeoutError):
                return

        def log_message(self, format: str, *args: Any) -> None:
            return

        def _send_json(self, code: int, data: Any, cookie_header: Optional[str] = None) -> None:
            body = json.dumps(data).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(body)))
            if cookie_header:
                self.send_header("Set-Cookie", cookie_header)
            self.end_headers()
            self.wfile.write(body)

        def _read_body_json(self) -> Optional[Dict[str, Any]]:
            try:
                length = int(self.headers.get("Content-Length", "0"))
                if length <= 0 or length > 65536:
                    return None
                raw = self.rfile.read(length).decode("utf-8")
                return json.loads(raw)
            except Exception:
                return None

        def _get_session_token(self) -> Optional[str]:
            c_hdr = self.headers.get("Cookie", "")
            if not c_hdr:
                return None
            c = http.cookies.SimpleCookie()
            try:
                c.load(c_hdr)
                if "p5_session" in c:
                    return c["p5_session"].value
            except Exception:
                return None
            return None

        def do_GET(self) -> None:
            path = self.path.split("?", 1)[0]
            if path == "/" or path == "/index.html":
                html_path = static_dir / "index.html"
                if not html_path.exists():
                    self.send_error(HTTPStatus.NOT_FOUND, "UI file missing")
                    return
                raw = html_path.read_bytes()
                self.send_response(HTTPStatus.OK)
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Cache-Control", "no-store")
                self.send_header("Content-Length", str(len(raw)))
                self.end_headers()
                self.wfile.write(raw)
                return

            if path == "/manifest.json":
                manifest = {
                    "name": "XAUUSD Phase 5 Bot Controller",
                    "short_name": "XAUUSD Bot",
                    "start_url": "/",
                    "display": "standalone",
                    "background_color": "#0b111c",
                    "theme_color": "#0b111c",
                }
                self._send_json(HTTPStatus.OK, manifest)
                return

            if path == "/api/health":
                self._send_json(HTTPStatus.OK, {"ok": True, "phase": "5B"})
                return

            if path == "/api/state":
                tok = self._get_session_token()
                if not service.is_authenticated(tok):
                    self._send_json(HTTPStatus.UNAUTHORIZED, {"error": "Authentication required"})
                    return
                self._send_json(HTTPStatus.OK, service.get_state())
                return

            self.send_error(HTTPStatus.NOT_FOUND)

        def do_POST(self) -> None:
            path = self.path.split("?", 1)[0]
            if path == "/api/login":
                data = self._read_body_json() or {}
                client_ip = self.client_address[0]
                ok, msg, tok = service.verify_pin(client_ip, str(data.get("pin", "")))
                if not ok or not tok:
                    self._send_json(HTTPStatus.UNAUTHORIZED, {"ok": False, "error": msg})
                    return
                cookie = f"p5_session={tok}; Path=/; HttpOnly; SameSite=Lax; Max-Age=43200"
                self._send_json(HTTPStatus.OK, {"ok": True, "message": msg}, cookie_header=cookie)
                return

            if path == "/api/logout":
                tok = self._get_session_token()
                service.logout(tok)
                cookie = "p5_session=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0"
                self._send_json(HTTPStatus.OK, {"ok": True}, cookie_header=cookie)
                return

            if path == "/api/command":
                tok = self._get_session_token()
                if not service.is_authenticated(tok):
                    self._send_json(HTTPStatus.UNAUTHORIZED, {"error": "Authentication required"})
                    return
                data = self._read_body_json()
                if not isinstance(data, dict):
                    self._send_json(HTTPStatus.BAD_REQUEST, {"error": "Invalid JSON body"})
                    return
                ua = self.headers.get("User-Agent", "").lower()
                client_hint = "Mobile" if ("android" in ua or "iphone" in ua or "mobile" in ua) else "Desktop"
                ok, res = service.apply_command(data, client_label=client_hint)
                self._send_json(HTTPStatus.OK if ok else HTTPStatus.BAD_REQUEST, res)
                return

            self.send_error(HTTPStatus.NOT_FOUND)

    return Phase5Handler


def load_config(config_path: Path) -> Dict[str, Any]:
    if config_path.exists():
        return json.loads(config_path.read_text(encoding="utf-8"))
    return {}


class QuietThreadingHTTPServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True

    def handle_error(self, request: Any, client_address: Any) -> None:
        _, exc, _ = sys.exc_info()
        if isinstance(exc, (ConnectionResetError, ConnectionAbortedError, BrokenPipeError, TimeoutError)):
            return
        super().handle_error(request, client_address)


def main() -> None:
    parser = argparse.ArgumentParser(description="XAUUSD Phase 5B Mobile+Desktop Control Server")
    parser.add_argument("--config", default=str(Path(__file__).resolve().parent.parent / "Config" / "control_ui_config.json"))
    args = parser.parse_args()

    cfg_path = Path(args.config)
    if not cfg_path.exists():
        example = cfg_path.with_name("control_ui_config.example.json")
        cfg = load_config(example)
    else:
        cfg = load_config(cfg_path)

    host = str(cfg.get("host", "0.0.0.0"))
    port = int(cfg.get("port", 8500))
    static_dir = Path(__file__).resolve().parent / "static"

    service = ControlBridgeService(cfg)
    handler_cls = make_handler_class(service, static_dir)
    server = QuietThreadingHTTPServer((host, port), handler_cls)
    print(f"[Phase5B UI] Listening on http://{host}:{port} | MT5 Control Dir={service.mt5_control_dir}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\n[Phase5B UI] Shutting down cleanly.")
        server.server_close()


if __name__ == "__main__":
    main()
