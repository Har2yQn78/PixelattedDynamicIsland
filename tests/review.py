"""Marketplace regression tests. No external network or real agent data."""
import json
import os
from pathlib import Path
import runpy
import shutil
import socket
import subprocess
import tempfile
import time
import select
import unittest
from unittest.mock import Mock, patch

art = runpy.run_path("bin/pixel-island-art")
events = runpy.run_path("bin/pixel-island-events")


class Artwork(unittest.TestCase):
    def test_default_and_invalid_urls(self):
        with patch("socket.getaddrinfo") as resolve:
            for url, enabled in [("https://example.org/a", False), ("http://example.org/a", True),
                                 ("https://user@example.org/a", True), ("https://example.org:8080/a", True)]:
                with self.assertRaises(ValueError):
                    art["source"](url, enabled)
            resolve.assert_not_called()

    def test_dns_and_pinning(self):
        def answer(address):
            return (socket.AF_INET, socket.SOCK_STREAM, 6, "", (address, 443))

        public = answer("93.184.216.34")
        with patch("socket.getaddrinfo", return_value=[public, answer("127.0.0.1")]):
            with self.assertRaises(ValueError):
                art["public_endpoint"]("example.org")
        conn = art["CoverConnection"]("example.org")
        with patch("socket.getaddrinfo", return_value=[public]) as dns, \
                patch("socket.socket") as tcp, patch("ssl.create_default_context") as tls:
            conn.connect()
            dns.assert_called_once()
            raw = tcp.return_value.__enter__.return_value
            raw.connect.assert_called_once_with(public[-1])
            tls.return_value.wrap_socket.assert_called_once_with(raw, server_hostname="example.org")

    def test_no_redirects(self):
        with patch.object(art["CoverConnection"], "request") as request, \
                patch.object(art["CoverConnection"], "getresponse") as response:
            response.return_value.__enter__.return_value.status = 302
            with self.assertRaises(ValueError):
                art["download"]("https://example.org/art")
            request.assert_called_once()

    def test_decoder_selected_first(self):
        with patch("subprocess.run") as decode:
            with self.assertRaises(ValueError):
                art["thumbnail"](b"<svg/>")
            decode.assert_not_called()
            art["thumbnail"](Path("assets/knight.png").read_bytes())
            self.assertIn("PNG:-[0]", decode.call_args.args[0])

    @unittest.skipUnless(shutil.which("magick"), "requires ImageMagick 7")
    def test_local_thumbnail(self):
        with tempfile.TemporaryDirectory() as runtime:
            path = Path("assets/knight.png").resolve().as_uri()
            result = subprocess.check_output(["bin/pixel-island-art"], input=path.encode(),
                                             env={**os.environ, "XDG_RUNTIME_DIR": runtime})
            self.assertTrue(result.startswith(b"file://"))
            self.assertEqual(len(list(Path(runtime).glob("pixel-island/art/*.png"))), 1)


class Events(unittest.TestCase):
    def test_live_socket(self):
        try:
            client = socket.socket(socket.AF_UNIX)
        except PermissionError:
            self.skipTest("Unix sockets unavailable in this sandbox")
        with client, tempfile.TemporaryDirectory() as runtime:
            path = Path(runtime) / "pixel-island/agents.sock"
            proc = subprocess.Popen(["bin/pixel-island-events"], stdout=subprocess.PIPE,
                                    env={**os.environ, "XDG_RUNTIME_DIR": runtime})
            try:
                for _ in range(100):
                    if path.exists() or proc.poll() is not None:
                        break
                    time.sleep(0.02)
                self.assertTrue(path.is_socket())
                client.settimeout(4)
                client.connect(str(path))
                client.sendall(b"{")
                with socket.socket(socket.AF_UNIX) as other:
                    other.settimeout(1)
                    other.connect(str(path))
                    other.sendall(b'{"agent":"codex","session":"abc","event":"Stop"}\n')
                    self.assertEqual(other.recv(16), b"ok\n")
                self.assertTrue(select.select([proc.stdout], [], [], 1)[0])
                self.assertEqual(json.loads(proc.stdout.readline())["event"], "Stop")
                self.assertEqual(client.recv(16), b"")
            finally:
                proc.terminate()
                proc.wait(timeout=3)
                proc.stdout.close()

    def test_byte_limit(self):
        client, sock, output = events["Client"](), Mock(), bytearray()
        sock.recv.side_effect = lambda size: b"x" * size
        for _ in range(events["MAX_BYTES"] // 8192):
            self.assertTrue(client.read(sock, output))
        self.assertFalse(client.read(sock, output))
        self.assertLessEqual(len(client.buffer), events["MAX_BYTES"])
        self.assertFalse(output)

    def test_absolute_deadline(self):
        sock = Mock()
        sock.recv.return_value = b"{"
        with patch("time.monotonic", side_effect=[10, 11.9, 12]):
            client = events["Client"]()
            self.assertTrue(client.read(sock, bytearray()))
            self.assertFalse(client.read(sock, bytearray()))
            sock.recv.assert_called_once()

    def test_one_event_and_no_decision(self):
        client, sock, output = events["Client"](), Mock(), bytearray()
        sock.recv.side_effect = [b'{"agent":"claude",', b'"session":"abc","event":"PermissionRequest"}\nextra']
        self.assertTrue(client.read(sock, output))
        self.assertFalse(client.read(sock, output))
        self.assertEqual(json.loads(output)["session"], "abc")
        self.assertEqual(json.loads(sock.sendall.call_args.args[0]), {"behavior": "pass"})
        self.assertIsNone(events["record"](b"not json"))


class Transcripts(unittest.TestCase):
    def test_watch_and_preview(self):
        with tempfile.TemporaryDirectory() as home:
            env = {**os.environ, "HOME": home}
            root = Path(home) / ".claude/projects"
            root.mkdir(parents=True)
            valid = root / "session.jsonl"
            valid.write_text('{"type":"user","message":{"content":"sample"}}\n')
            outside = Path(home) / "elsewhere.jsonl"
            outside.write_bytes(valid.read_bytes())
            (root / "link.jsonl").symlink_to(outside)
            (root / "directory").symlink_to(home)
            def read(path, agent="claude"):
                cmd = ["bin/pixel-island-transcript"]
                preview = subprocess.check_output(cmd + [agent, path], env=env)
                watch = subprocess.check_output(cmd + ["--watch", agent, "session", path], env=env)
                return bool(json.loads(preview)), bool(watch.strip())
            self.assertEqual(read(valid), (True, True))
            for path in [outside, root / "link.jsonl", root / "directory/elsewhere.jsonl",
                         root / "../../elsewhere.jsonl", root / "missing.jsonl"]:
                self.assertEqual(read(path), (False, False))
            self.assertEqual(read(valid, "codex"), (False, False))
            root.rename(root.with_name("real"))
            root.symlink_to(root.with_name("real"))
            self.assertEqual(read(valid), (False, False))


if __name__ == "__main__":
    unittest.main()
