import re
import pathlib
import struct
import tempfile
import unittest
import zipfile
from make_icon import verify_app_icon_png
from make_source import build_source


class SourceTests(unittest.TestCase):
    def test_real_size_and_versioned_url(self):
        with tempfile.TemporaryDirectory() as d:
            ipa = pathlib.Path(d) / "RedditMediaPocket.ipa"
            with zipfile.ZipFile(ipa, "w") as z:
                z.writestr("Payload/RedditMediaPocket.app/Info.plist", "fixture")
            source = build_source("Leboxis/RedditMediaPocket", "0.1.3", ipa)
            version = source["apps"][0]["versions"][0]
            self.assertEqual(version["size"], ipa.stat().st_size)
            self.assertEqual(version["downloadURL"], "https://github.com/Leboxis/RedditMediaPocket/releases/download/v0.1.3/RedditMediaPocket.ipa")
            self.assertRegex(version["date"], r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")
            self.assertEqual(source["apps"][0]["bundleIdentifier"], "com.leboxis.RedditMediaPocket")

    def test_invalid_inputs(self):
        for repo, version in [("bad", "0.1.0"), ("../..", "0.1.0"), ("a/..", "0.1.0"), ("a/b", "v0.1.0")]:
            with self.assertRaises(ValueError):
                build_source(repo, version, "absent.ipa")

    def test_invalid_archive(self):
        with tempfile.TemporaryDirectory() as d:
            ipa = pathlib.Path(d) / "invalid.ipa"
            with zipfile.ZipFile(ipa, "w") as z:
                z.writestr("wrong.txt", "")
            with self.assertRaises(ValueError):
                build_source("a/b", "0.1.0", ipa)

    def test_verify_app_icon_rejects_alpha_and_accepts_rgb(self):
        def png_header(color_type):
            return b"\x89PNG\r\n\x1a\n" + struct.pack(">I", 13) + b"IHDR" + struct.pack(">IIBB", 1024, 1024, 8, color_type)

        verify_app_icon_png(png_header(2))
        with self.assertRaises(ValueError):
            verify_app_icon_png(png_header(6))


if __name__ == "__main__":
    unittest.main()
