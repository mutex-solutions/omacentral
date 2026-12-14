#!/usr/bin/env python3
"""Tests for scripts/audio-eq's file formats: import, export, share codes,
per-output assignments and validation. Nothing here touches PipeWire: pactl and
systemctl are stubbed, and every path lives in a temporary XDG tree.

Run from the section: python3 tests/test_eq.py   (scripts/validate.sh does).
"""
import json
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "..", "scripts", "audio-eq")

SQUIG = (  # what squig.link's "Export filters" writes (CRLF, LSC/HSC, 6-digit Q)
    "Preamp: -6.2 dB\r\n"
    "Filter 1: ON PK Fc 105 Hz Gain 5.5000 dB Q 0.700000\r\n"
    "Filter 2: ON LSC Fc 80 Hz Gain 3.0000 dB Q 0.707000\r\n"
    "Filter 3: ON HSC Fc 10000 Hz Gain -2.0000 dB Q 0.700000\r\n"
)
AUTOEQ = """Preamp: -5.0 dB
Filter 1: ON LSC Fc 105 Hz Gain 5.5 dB Q 0.70
Filter 2: ON PK Fc 1875 Hz Gain 5.4 dB Q 2.04
Filter 3: ON HSC Fc 10000 Hz Gain -6.6 dB Q 0.70
"""
APO = """# Equalizer APO config.txt
Device: all
Channel: all
Preamp: -3 dB
Filter: ON PK Fc 250 Hz Gain -2.5 dB BW Oct 1.0
Filter 2: OFF PK Fc 400 Hz Gain 9 dB Q 1
Filter 3: ON LS Fc 100 Hz Gain 4 dB
Filter 4: ON HS 12dB Fc 8000 Hz Gain -1 dB
Filter 5: ON LP Fc 18000 Hz
"""


class EqTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = self.tmp.name
        stub = os.path.join(t, "bin")
        os.makedirs(stub)
        for c in ("pactl", "systemctl", "pw-dump", "pw-cli"):
            p = os.path.join(stub, c)
            with open(p, "w") as f:
                f.write("#!/bin/sh\nexit 0\n")
            os.chmod(p, 0o755)
        self.env = dict(os.environ,
                        PATH=stub + ":" + os.environ.get("PATH", ""),
                        XDG_CONFIG_HOME=os.path.join(t, "config"),
                        XDG_STATE_HOME=os.path.join(t, "state"),
                        XDG_CACHE_HOME=os.path.join(t, "cache"),
                        XDG_RUNTIME_DIR=os.path.join(t, "run"))
        os.makedirs(self.env["XDG_RUNTIME_DIR"])

    def tearDown(self):
        self.tmp.cleanup()

    def run_eq(self, *args):
        r = subprocess.run(["bash", SCRIPT, *args], env=self.env,
                           capture_output=True, text=True, timeout=60)
        lines = [l for l in r.stdout.splitlines() if l.strip()]
        self.assertEqual(len(lines), 1, f"expected one JSON line from {args}, got {r.stdout!r} {r.stderr!r}")
        return json.loads(lines[0])

    def file(self, name, text):
        p = os.path.join(self.tmp.name, name)
        with open(p, "w", newline="") as f:
            f.write(text)
        return p

    def bands(self, profile):
        out = self.run_eq("export", profile, "--format", "json")
        self.assertTrue(out["ok"], out)
        return json.loads(out["text"])

    # ---- import formats
    def test_squiglink_export(self):
        r = self.run_eq("import-file", self.file("Arya Filters.txt", SQUIG))
        self.assertEqual(r, {"ok": True, "profile": "Arya", "bands": 3})
        p = self.bands("Arya")
        self.assertEqual(p["preamp"], -6.2)
        self.assertEqual([b["type"] for b in p["bands"]], ["PK", "LS", "HS"])
        self.assertEqual(p["bands"][0], {"type": "PK", "fc": 105, "gain": 5.5, "q": 0.7})

    def test_autoeq_parametric(self):
        r = self.run_eq("import-file", self.file("HD 600 ParametricEQ.txt", AUTOEQ))
        self.assertEqual(r["profile"], "HD 600")
        self.assertEqual(r["bands"], 3)

    def test_apo_config(self):
        r = self.run_eq("import-file", self.file("config.txt", APO), "APO")
        # OFF filter and the LP filter are skipped, and reported.
        self.assertEqual(r, {"ok": True, "profile": "APO", "bands": 3, "skipped": 2})
        p = self.bands("APO")
        self.assertAlmostEqual(p["bands"][0]["q"], 1.4142, places=3)  # BW Oct 1
        self.assertEqual(p["bands"][1], {"type": "LS", "fc": 100, "gain": 4, "q": 0.707})
        self.assertEqual(p["bands"][2]["type"], "HS")  # "HS 12dB" slope ignored

    def test_own_json(self):
        r = self.run_eq("import-file", self.file("x.json", json.dumps(
            {"name": "Mine", "preamp": -1, "bands": [{"type": "PK", "fc": 1000, "gain": 2, "q": 1}]})))
        self.assertEqual(r["profile"], "Mine")

    def test_names_do_not_overwrite(self):
        self.run_eq("import-file", self.file("A.txt", AUTOEQ))
        r = self.run_eq("import-file", self.file("A.txt", AUTOEQ))
        self.assertEqual(r["profile"], "A (2)")

    # ---- refusals
    def test_graphiceq_refused(self):
        r = self.run_eq("import-file", self.file("g.txt", "GraphicEQ: 20 -3.1; 21 -3.0; 22 -2.9\n"))
        self.assertFalse(r["ok"])
        self.assertIn("GraphicEQ", r["error"])

    def test_per_channel_refused(self):
        r = self.run_eq("import-file", self.file("c.txt",
            "Channel: L\nFilter 1: ON PK Fc 100 Hz Gain 1 dB Q 1\nChannel: R\nFilter 1: ON PK Fc 100 Hz Gain 2 dB Q 1\n"))
        self.assertFalse(r["ok"])
        self.assertIn("left and right", r["error"])

    def test_malformed_line(self):
        r = self.run_eq("import-file", self.file("m.txt", "Preamp: -1 dB\nFilter 1: ON PK Fc 100 Hz Q 1\n"))
        self.assertFalse(r["ok"])
        self.assertIn("line 2", r["error"])

    def test_out_of_range(self):
        for line, word in [("Filter 1: ON PK Fc 5 Hz Gain 1 dB Q 1", "Hz"),
                           ("Filter 1: ON PK Fc 100 Hz Gain 40 dB Q 1", "gain"),
                           ("Filter 1: ON PK Fc 100 Hz Gain 1 dB Q 50", "Q")]:
            r = self.run_eq("import-file", self.file("o.txt", line + "\n"))
            self.assertFalse(r["ok"], line)
            self.assertIn(word, r["error"])

    def test_too_many_bands(self):
        text = "".join(f"Filter {i}: ON PK Fc {100 + i} Hz Gain 1 dB Q 1\n" for i in range(1, 22))
        r = self.run_eq("import-file", self.file("t.txt", text))
        self.assertFalse(r["ok"])
        self.assertIn("at most 20", r["error"])

    def test_no_filters(self):
        r = self.run_eq("import-file", self.file("e.txt", "Preamp: -1 dB\n"))
        self.assertFalse(r["ok"])

    # ---- export
    def test_apo_round_trip(self):
        self.run_eq("import-file", self.file("R.txt", AUTOEQ))
        text = self.run_eq("export", "R", "--format", "apo")["text"]
        self.assertIn("Filter 1: ON LSC Fc 105 Hz Gain 5.5 dB Q 0.7", text)
        self.run_eq("import-file", self.file("R2.txt", text))
        self.assertEqual(self.bands("R")["bands"], self.bands("R2")["bands"])
        self.assertEqual(self.bands("R")["preamp"], self.bands("R2")["preamp"])

    def test_graphiceq_export(self):
        self.run_eq("import-file", self.file("G.txt", "Preamp: -2 dB\nFilter 1: ON PK Fc 1000 Hz Gain 6 dB Q 1\n"))
        text = self.run_eq("export", "G", "--format", "graphiceq")["text"]
        self.assertTrue(text.startswith("GraphicEQ: 20 "))
        pts = [p.split() for p in text[len("GraphicEQ: "):].split("; ")]
        self.assertEqual(len(pts), 127)
        self.assertEqual(pts[-1][0], "19871")
        vals = {int(f): float(v) for f, v in pts}
        self.assertAlmostEqual(vals[20], -2.0, delta=0.1)       # preamp alone far below the peak
        self.assertAlmostEqual(max(vals.values()), 4.0, delta=0.15)  # 6 dB peak - 2 dB preamp

    def test_export_to_file(self):
        self.run_eq("import-file", self.file("F.txt", AUTOEQ))
        out = os.path.join(self.tmp.name, "out", "F.txt")
        self.assertEqual(self.run_eq("export", "F", "--format", "apo", "--out", out), {"ok": True, "path": out})
        r = self.run_eq("export", "F", "--format", "apo", "--out", out)
        self.assertFalse(r["ok"])
        self.assertTrue(self.run_eq("export", "F", "--format", "apo", "--out", out, "--force")["ok"])

    # ---- share codes
    def test_code_round_trip(self):
        self.run_eq("import-file", self.file("C.txt", SQUIG), "Coded")
        code = self.run_eq("code", "Coded")["code"]
        self.assertTrue(code.startswith("eq1:"))
        self.assertRegex(code[4:], r"^[A-Za-z0-9_-]+$")
        r = self.run_eq("code-import", code)
        self.assertEqual(r["profile"], "Coded (2)")
        self.assertEqual(self.bands("Coded")["bands"], self.bands("Coded (2)")["bands"])

    def test_code_damaged(self):
        for bad in ["eq1:@@@", "nope", "eq1:AAAA"]:
            self.assertFalse(self.run_eq("code-import", bad)["ok"], bad)

    # ---- assignments
    def test_assignments(self):
        self.run_eq("import-file", self.file("P.txt", AUTOEQ))
        self.run_eq("assign", "alsa_output.dac", "P")
        self.run_eq("assign", "alsa_output.speakers", "off")
        self.assertEqual(self.run_eq("assignments")["assignments"],
                         {"alsa_output.dac": "P", "alsa_output.speakers": "off"})
        self.run_eq("assign", "alsa_output.dac", "none")
        self.assertEqual(self.run_eq("assignments")["assignments"], {"alsa_output.speakers": "off"})
        self.assertFalse(self.run_eq("assign", "alsa_output.dac", "No such")["ok"])
        self.assertFalse(self.run_eq("assign", "deck_eq", "P")["ok"])

    def test_target_needs_eq_on(self):
        r = self.run_eq("target", "alsa_output.dac")
        self.assertEqual(r, {"ok": False, "error": "the equalizer is off"})


if __name__ == "__main__":
    unittest.main(verbosity=1)
