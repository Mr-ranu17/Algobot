#!/usr/bin/env python3
"""
Phase 5B Automated HTTP API + Auth + Security + Bridge Tests
Tests server.py endpoints end-to-end over real localhost HTTP.
"""

import io
import json
import socket
import struct
import sys
import tempfile
import threading
import time
import unittest
import urllib.error
import urllib.request
from contextlib import redirect_stderr
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "ControlUI"))
from server import ControlBridgeService, QuietThreadingHTTPServer, make_handler_class


class Phase5BControlUITests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        tmp_path = Path(cls.tmp.name)
        cls.mt5_dir = tmp_path / "mt5_control"
        cls.audit_csv = tmp_path / "control_audit.csv"
        cls.static_dir = Path(__file__).resolve().parent.parent / "ControlUI" / "static"

        cls.service = ControlBridgeService({
            "pin": "9421",
            "mt5_files_dir": str(cls.mt5_dir),
            "audit_log_csv": str(cls.audit_csv),
            "lot_min": 0.01,
            "lot_max": 0.10,
            "rr_min": 0.25,
            "rr_max": 5.00,
        })
        handler = make_handler_class(cls.service, cls.static_dir)
        cls.httpd = QuietThreadingHTTPServer(("127.0.0.1", 0), handler)
        cls.port = cls.httpd.server_address[1]
        cls.thread = threading.Thread(target=cls.httpd.serve_forever, daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()
        cls.httpd.server_close()
        cls.tmp.cleanup()

    def _req(self, path, method="GET", body=None, cookie=None):
        url = f"http://127.0.0.1:{self.port}{path}"
        headers = {}
        data = None
        if body is not None:
            data = json.dumps(body).encode("utf-8")
            headers["Content-Type"] = "application/json"
        if cookie:
            headers["Cookie"] = cookie
        req = urllib.request.Request(url, data=data, headers=headers, method=method)
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        try:
            with opener.open(req, timeout=5) as resp:
                return resp.status, dict(resp.headers), resp.read().decode("utf-8")
        except urllib.error.HTTPError as e:
            return e.code, dict(e.headers), e.read().decode("utf-8")

    def test_1_health_and_html_served(self):
        code, _, body = self._req("/api/health")
        self.assertEqual(code, 200)
        self.assertTrue(json.loads(body)["ok"])

        code_ui, _, html = self._req("/")
        self.assertEqual(code_ui, 200)
        self.assertIn("XAUUSD AutoBot App", html)
        self.assertIn("London Liquidity Only", html)
        self.assertIn("focusedPanel", html)

    def test_2_unauthenticated_blocked(self):
        code, _, _ = self._req("/api/state")
        self.assertEqual(code, 401)
        code2, _, _ = self._req("/api/command", method="POST", body={"ea": "ema50"})
        self.assertEqual(code2, 401)

    def test_3_login_command_bounds_and_security_policy(self):
        # Bad PIN rejected
        c_bad, _, _ = self._req("/api/login", method="POST", body={"pin": "0000"})
        self.assertEqual(c_bad, 401)

        # Good PIN sets cookie
        c_ok, hdrs, body = self._req("/api/login", method="POST", body={"pin": "9421"})
        self.assertEqual(c_ok, 200)
        cookie_hdr = hdrs.get("Set-Cookie", "")
        session_cookie = cookie_hdr.split(";", 1)[0]
        self.assertTrue(session_cookie.startswith("p5_session="))

        # Reject real-money / executionMode override attempt
        c_sec, _, b_sec = self._req(
            "/api/command",
            method="POST",
            cookie=session_cookie,
            body={"ea": "ema50", "allowRealAccountExecution": True},
        )
        self.assertEqual(c_sec, 400)
        self.assertIn("forbidden", b_sec)

        # Valid command clamps oversized lot & writes atomic JSON for MT5
        c_cmd, _, b_cmd = self._req(
            "/api/command",
            method="POST",
            cookie=session_cookie,
            body={
                "ea": "ema50",
                "enableTrading": False,
                "profileOrPreset": 5,
                "experimentPreset": 1,
                "lotSize": 2.50,
                "useCustomRR": True,
                "riskRewardRatio": 1.50,
                "sourceClient": "Mobile",
            },
        )
        self.assertEqual(c_cmd, 200)
        parsed = json.loads(b_cmd)
        self.assertEqual(parsed["command"]["lotSize"], 0.10)
        self.assertEqual(parsed["command"]["profileOrPreset"], 5)
        self.assertFalse(parsed["command"]["enableTrading"])

        # Simulate MT5 writing status_M410000.json & verify /api/state reflects live connection
        status_file = self.mt5_dir / "status_M410000.json"
        status_file.write_text(json.dumps({
            "eaName": "EMA50 Primary",
            "magicNumber": 410000,
            "executionMode": "BROKER_ORDERS",
            "demoOnlyLocked": True,
            "enableTrading": False,
            "eaStatusText": "OFF (New Entries Paused)",
            "activeProfile": 3,
            "lotSize": 0.10,
            "effectiveRR": 1.50,
            "accountBalance": 3043.59,
            "accountEquity": 3043.59,
            "freeMargin": 3040.00,
            "realizedNetPL": 43.59,
            "floatingPL": 0.0,
            "openPositions": 0,
            "pendingGroups": 0,
            "winningOpps": 2,
            "losingOpps": 1,
            "lossStreak": 0,
            "maxLossStreak": 3,
            "currentBid": 3600.00,
            "spreadPoints": 23.0,
            "lastAppliedCommandSeq": 1,
            "lastCommandResult": "Applied #1",
        }), encoding="utf-8")

        c_st, _, b_st = self._req("/api/state", cookie=session_cookie)
        self.assertEqual(c_st, 200)
        st = json.loads(b_st)
        self.assertTrue(st["eas"]["ema50"]["connected"])
        self.assertEqual(st["eas"]["ema50"]["status"]["realizedNetPL"], 43.59)

    def test_4_abrupt_client_disconnect_suppressed_cleanly(self):
        err_buf = io.StringIO()
        with redirect_stderr(err_buf):
            s = socket.create_connection(("127.0.0.1", self.port), timeout=2)
            s.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
            s.close()
            time.sleep(0.08)
        self.assertEqual(err_buf.getvalue(), "")
        code, _, _ = self._req("/api/health")
        self.assertEqual(code, 200)


if __name__ == "__main__":
    unittest.main(verbosity=2)
