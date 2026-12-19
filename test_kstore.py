#!/usr/bin/env python3
"""Testy jednostkowe dla logiki kstore.py."""
import importlib.util
import json
import os
import tempfile
import unittest

SPEC = importlib.util.spec_from_file_location("kstore", os.path.join(os.path.dirname(__file__), "kstore.py"))
kstore = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(kstore)


class TestKStore(unittest.TestCase):
    def test_aur_helper_flags(self):
        yay = kstore.aur_helper_flags("yay")
        paru = kstore.aur_helper_flags("paru")
        self.assertIn("--answerclean", yay)
        self.assertNotIn("--skipreview", yay)
        self.assertIn("--skipreview", paru)
        self.assertNotIn("--answerclean", paru)
        self.assertIn("--noconfirm", paru)
        self.assertIn("--sudoflags", paru)

    def test_categorize_aur(self):
        self.assertIn("games", kstore.categorize_aur("heroic-games-launcher-bin", "Epic and GOG game launcher"))
        self.assertIn("internet", kstore.categorize_aur("zen-browser-bin", "Firefox based web browser"))
        self.assertIn("development", kstore.categorize_aur("vscodium-bin", "Open source IDE editor"))
        self.assertIn("development", kstore.categorize_aur("antigravity-ide", "Google agentic platform"))
        self.assertEqual(kstore.categorize_aur("misc-thing", "something random"), ["utility"])

    def test_antigravity_in_collections(self):
        cols = {c["id"]: {x["id"] for x in c["items"]} for c in kstore.cmd_collections()}
        for cid in ("dev", "ai"):
            self.assertIn("antigravity", cols[cid])
            self.assertIn("antigravity-cli", cols[cid])
            self.assertIn("antigravity-ide", cols[cid])

    def test_minecraft_launchers_in_collections(self):
        cols = {c["id"]: {x["id"] for x in c["items"]} for c in kstore.cmd_collections()}
        self.assertIn("minecraft", cols)
        for pkg in ("prismlauncher", "modrinth-app", "minecraft-launcher", "atlauncher-bin", "multimc-bin", "gdlauncher-carbon-bin", "xmclauncher-bin"):
            self.assertIn(pkg, cols["minecraft"])

    def test_beammp_mods_and_new_collections(self):
        cols = {c["id"]: {x["id"] for x in c["items"]} for c in kstore.cmd_collections()}
        self.assertGreaterEqual(len(cols), 11)
        for cid in ("mods", "emulators", "streaming_hw", "extras_apps"):
            self.assertIn(cid, cols)
        self.assertIn("beammp-launcher", cols["mods"])
        self.assertIn("r2modman-bin", cols["mods"])
        self.assertIn("nexusmods-app-bin", cols["mods"])
        self.assertIn("pcsx2", cols["emulators"])
        self.assertIn("lact", cols["streaming_hw"])
        self.assertIn("heroic-games-launcher", cols["extras_apps"])

    def test_terminal_command(self):
        cmd = kstore.terminal_command("/usr/bin/htop")
        if cmd is not None:
            self.assertIn("/usr/bin/htop", cmd)

    def test_collections_structure(self):
        cols = kstore.cmd_collections()
        self.assertGreaterEqual(len(cols), 6)
        ids = {c["id"] for c in cols}
        for need in ("gaming", "dev", "creator", "daily", "wayland", "ai"):
            self.assertIn(need, ids)
        for c in cols:
            self.assertGreater(c["totalCount"], 0, c["id"])
            self.assertEqual(len(c["items"]), c["totalCount"])

    def test_backup_export_and_import(self):
        with tempfile.TemporaryDirectory() as td:
            path = os.path.join(td, "backup.json")
            res = kstore.cmd_backup_export(path)
            self.assertTrue(res["ok"])
            self.assertTrue(os.path.isfile(path))
            with open(path) as f:
                data = json.load(f)
            self.assertEqual(data["app"], "KStore")
            # Symuluj brakujący pakiet
            data["arch"].append("definitely-not-installed-kstore-pkg-xyz")
            with open(path, "w") as f:
                json.dump(data, f)
            imp = kstore.cmd_backup_import(path)
            self.assertTrue(imp["ok"])
            self.assertTrue(any(m["id"] == "definitely-not-installed-kstore-pkg-xyz" for m in imp["missing"]))

    def test_elevate_cmd(self):
        cmd = kstore.elevate_cmd(["pacman", "-S", "htop"])
        self.assertIn("pacman", cmd)
        self.assertIn(cmd[0], ("sudo", "pkexec"))

    def test_status(self):
        st = kstore.cmd_status()
        for key in ("flatpak", "yay", "aurHelper", "wine", "fuse2", "pacmanLocked", "flathub"):
            self.assertIn(key, st)

    def test_re_ansi_osc_st(self):
        txt = "\x1b[31merr\x1b[0m \x1b]3008;end=abc\x1b\\ok"
        self.assertEqual(kstore.RE_ANSI.sub("", txt), "err ok")

    def test_version_tuple(self):
        self.assertGreater(kstore.version_tuple("7.0.1"), kstore.version_tuple("7.0.0"))
        self.assertGreater(kstore.version_tuple("7.0.0"), kstore.version_tuple("6.0.1"))
        self.assertEqual(kstore.version_tuple("v7.0"), (7, 0, 0))

    def test_self_check_detects_update(self):
        orig = kstore.http_json
        try:
            kstore.http_json = lambda *a, **kw: {
                "tag_name": "v7.2.0",
                "body": "Nowe funkcje",
                "published_at": "2026-12-20T12:00:00Z",
                "html_url": "https://example.test/release",
                "assets": [
                    {"name": "kstore-7.2.0-1-x86_64.pkg.tar.zst", "browser_download_url": "https://example.test/pkg"},
                    {"name": "kstore-7.2.0-1-x86_64.pkg.tar.zst.sha256", "browser_download_url": "https://example.test/sha"},
                ],
            }
            res = kstore.cmd_self_check("7.0.0")
            self.assertTrue(res["ok"])
            self.assertTrue(res["hasUpdate"])
            self.assertEqual(res["latest"], "7.2.0")
            res_same = kstore.cmd_self_check("7.2.0")
            self.assertFalse(res_same["hasUpdate"])
        finally:
            kstore.http_json = orig


if __name__ == "__main__":
    unittest.main()
