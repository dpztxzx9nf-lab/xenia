"""Offline tests for the public download button version."""
import importlib.util
from pathlib import Path
import unittest
import tempfile
from unittest.mock import patch

spec = importlib.util.spec_from_file_location(
    "publisher", Path(__file__).with_name("publish-windows.py")
)
publisher = importlib.util.module_from_spec(spec)
spec.loader.exec_module(publisher)
OLD = "Xenia-Windows-aabbccdd-11223344.zip"
NEW = "Xenia-Windows-eeff0011-55667788.zip"
PAGE = (f'<a class="btn" href="{publisher.DOWNLOAD_BASE}{OLD}" download>'
        '<svg></svg><span>Download for Windows</span></a><footer>unchanged</footer>')


class DownloadVersionTests(unittest.TestCase):
    def test_release_stamp(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            target = root / "godot" / "scripts" / "release_version.gd"
            target.parent.mkdir(parents=True)
            with patch.object(publisher, "ROOT", root):
                publisher.stamp_release_version("aabbccdd")
                self.assertIn('const ID := "AABBCCDD"', target.read_text())
                with self.assertRaises(ValueError):
                    publisher.stamp_release_version("invalid")
                self.assertIn('const ID := "AABBCCDD"', target.read_text())

    def test_existing_download_preserved(self):
        updated = publisher.render_download_page(PAGE, published_tree="11223344" + "0" * 32)
        self.assertIn(OLD, updated)
        self.assertIn("Version AABBCCDD", updated)
        self.assertIn("<footer>unchanged</footer>", updated)
        self.assertIn("<svg></svg>", updated)

    def test_next_build_updates_link_and_label(self):
        old = publisher.render_download_page(PAGE)
        new = publisher.render_download_page(old, NEW, "55667788" + "0" * 32)
        self.assertIn(NEW, new)
        self.assertIn("Version EEFF0011", new)
        self.assertNotIn(OLD, new)
        self.assertNotIn("Version AABBCCDD", new)
        self.assertEqual(new.count('class="download-version"'), 1)

    def test_auto_updates_metadata(self):
        page = PAGE + '<div class="meta">Free &middot; about 43 MB</div>'
        updated = publisher.render_download_page(page, auto_updates=True)
        self.assertIn("automatic updates", updated)
        self.assertIn("Version AABBCCDD", updated)
        self.assertEqual(publisher.render_download_page(updated, auto_updates=True), updated)

    def test_idempotent(self):
        first = publisher.render_download_page(PAGE)
        self.assertEqual(publisher.render_download_page(first), first)

    def test_reject_mismatched_tree(self):
        with self.assertRaises(ValueError):
            publisher.render_download_page(PAGE, published_tree="99887766" + "0" * 32)

    def test_reject_missing_or_duplicate_button(self):
        for bad in ("<p>missing</p>", PAGE + PAGE, PAGE.replace("Download for Windows", "Other")):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                publisher.render_download_page(bad)

    def test_page_aliases_validated_before_write(self):
        with patch.object(publisher, "s3_versioned", side_effect=[(200, PAGE.encode(), '"1"'), (200, b"missing", '"1"')]) as request:
            with self.assertRaises(ValueError):
                publisher.point_pages(published_tree="11223344" + "0" * 32)
            self.assertTrue(all(call.args[0] == "GET" for call in request.call_args_list))

    def test_immutable_zip_rejects_replacement(self):
        with tempfile.TemporaryDirectory() as directory:
            archive = Path(directory) / OLD
            archive.write_bytes(b"new bytes")
            with patch.object(publisher, "s3", side_effect=[(200, b""), (200, b"old bytes")]) as request:
                with self.assertRaises(SystemExit):
                    publisher.put_immutable(archive)
                self.assertEqual([c.args[0] for c in request.call_args_list], ["HEAD", "GET"])

    def test_current_signed_version_does_not_reexport(self):
        tree = "11223344" + "0" * 32
        with patch.object(publisher, "godot_tree", return_value=tree), patch.object(publisher, "s3", side_effect=[(200, tree.encode()), (200, b"signed")]), patch.object(publisher, "verify_manifest", return_value={"tree": tree[:8], "version": "aabbccdd"}), patch.object(publisher, "point_pages") as pages, patch.object(publisher, "run") as export:
            publisher.main()
            pages.assert_called_once_with(OLD, published_tree=tree, auto_updates=True)
            export.assert_not_called()

    def test_unchanged_pages_not_reuploaded(self):
        page = publisher.render_download_page(PAGE).encode()
        with patch.object(publisher, "s3_versioned", return_value=(200, page, '"1"')) as request:
            publisher.point_pages(published_tree="11223344" + "0" * 32)
            self.assertEqual(request.call_count, len(publisher.PAGE_KEYS))
            self.assertTrue(all(call.args[0] == "GET" for call in request.call_args_list))

    def test_page_changed_meanwhile_is_reread(self):
        # The Mac publisher edits the page between this publisher's read and write.
        pages = {key: [PAGE, 1] for key in publisher.PAGE_KEYS}
        raced = []

        def store(method, key, body=b"", *_, if_match=None):
            page = pages[key]
            if method == "GET":
                return 200, page[0].encode(), str(page[1])
            if key not in raced:
                raced.append(key)
                page[:] = [page[0] + "<p>mac button</p>", page[1] + 1]
            if if_match != str(page[1]):
                return 412, b"", None
            page[:] = [body.decode(), page[1] + 1]
            return 200, b"", None

        with patch.object(publisher, "s3_versioned", side_effect=store):
            publisher.point_pages(NEW, "55667788" + "0" * 32)
        for page, _ in pages.values():
            self.assertIn(NEW, page)
            self.assertIn("<p>mac button</p>", page)


if __name__ == "__main__":
    unittest.main()
