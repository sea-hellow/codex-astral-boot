"""No real desktop, GUI, network, account, ffmpeg or mpv needed."""
import contextlib
import hashlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch, Mock
import sys
from types import SimpleNamespace
from subprocess import TimeoutExpired

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "skills/codex-astral-boot/scripts"))
import portable as app
import runner
import media


def info(name, content):
    return dict(name=name, bytes=len(content), sha256=hashlib.sha256(content).hexdigest())


class Response(io.BytesIO):
    def geturl(self):
        return "https://release-assets.githubusercontent.com/fixture"


class TestAstral(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="Astral test $ á ")
        self.addCleanup(temp.cleanup)
        self.sandbox = Path(temp.name)
        self.home = self.sandbox / "Test profile"
        self.home.mkdir()
        self.root = self.home / ".codex-astral-boot"
        self.fake = Path(sys.executable)
        self.one = self.sandbox / "high.mp4"
        self.two = self.sandbox / "low.mp4"
        self.one.write_bytes(b"high-quality")
        self.two.write_bytes(b"small")
        self.pieces = [b"high-", b"quality"]
        big = info("astral-vi-1440p120.mp4", self.one.read_bytes())
        self.names = [big["name"] + ".001", big["name"] + ".002"]
        big["parts"] = [info(n, d) for n, d in zip(self.names, self.pieces)]
        small = info("astral-vi-720p60.mp4", self.two.read_bytes())
        stack = contextlib.ExitStack()
        self.addCleanup(stack.close)
        stack.enter_context(patch.dict(media.EDITIONS, {"1440p120":big, "720p60":small}, clear=True))
        stack.enter_context(patch.multiple(app, ROOT=self.root, HOME=self.home, MAC=False))
        stack.enter_context(patch.object(app, "player_path", return_value=str(self.fake)))
        stack.enter_context(patch.object(media, "urlopen", side_effect=AssertionError("Unexpected HTTP")))
        self.params = SimpleNamespace(target=str(self.fake), video=self.one, edition="1440p120")

    def call(self, *args):
        # main() only uses sys.platform for the platform gate. Operate on the host path type.
        with patch.object(sys, "platform","linux"), patch.object(sys, "argv",["portable.py", *args]):
            return app.main()

    def test_linux_lifecycle(self):
        link=app.link_path()
        self.assertFalse(link.exists())
        app.install(self.params, None)
        self.assertEqual(self.call("check"), 0)
        self.assertEqual(app.current()["edition"],"1440p120")
        self.assertTrue(link.read_text(encoding="utf8").startswith("[Desktop Entry]"))
        content=link.read_bytes()
        self.params.edition="720p60"
        with self.assertRaises(ValueError):
            app.install(self.params,app.current())
        self.assertEqual((self.root/"startup.mp4").read_bytes(),self.one.read_bytes())
        self.params.video=self.two
        app.install(self.params,app.current())
        self.assertEqual(app.current()["edition"],"720p60")
        link.write_bytes(b"another shortcut")
        with self.assertRaises(ValueError):
            self.call("uninstall")
        self.assertEqual(link.read_bytes(), b"another shortcut")
        link.write_bytes(content)
        extra=self.root/"unrelated"
        extra.write_bytes(b"keep")
        with self.assertRaises(ValueError):
            self.call("uninstall")
        self.assertEqual(extra.read_bytes(),b"keep")
        extra.unlink()
        self.assertEqual(self.call("uninstall"),0)
        self.assertFalse(self.root.exists())
        self.assertFalse(link.exists())
        self.assertEqual(self.call("uninstall"),0)

    def test_mac_bundle(self):
        bundle=self.sandbox / "Codex.app"
        (bundle / "Contents").mkdir(parents=True)
        (bundle / "Contents/Info.plist").write_bytes(b"test fixture")
        with patch.object(app,"MAC",True):
            self.params.target=str(bundle)
            app.install(self.params, None)
            link=app.link_path()
            self.assertEqual(app.current()["target"],str(bundle.resolve()))
            text=(link/"Contents/MacOS/Astral").read_text(encoding="utf-8")
            self.assertIn("-I -B",text)
            self.assertIn("runner.py",text)
            self.assertTrue((link/"Contents/Info.plist").is_file())
            self.call("uninstall")
            self.assertFalse(link.exists())
            self.assertTrue((bundle/"Contents/Info.plist").exists())

    def test_missing_film(self):
        app.install(self.params, None)
        film = self.root / "startup.mp4"
        film.unlink()
        with self.assertRaisesRegex(ValueError, "Film missing"):
            self.call("check")
        app.install(self.params, app.current())
        self.assertEqual(film.read_bytes(), self.one.read_bytes())
        film.write_bytes(b"user replacement")
        with self.assertRaises(ValueError):
            self.call("uninstall")
        self.assertEqual(film.read_bytes(), b"user replacement")
        film.unlink()
        self.call("uninstall")
        self.assertFalse(self.root.exists())

    def test_bad_link_no_overwrite(self):
        link=app.link_path()
        link.parent.mkdir(parents=True)
        link.write_text("existing")
        with self.assertRaises(ValueError):
            app.current()
        self.assertEqual(link.read_text(),"existing")

    def test_rollback(self):
        with patch.object(app,"write_entry",side_effect=PermissionError):
            with self.assertRaises(PermissionError):
                app.install(self.params,None)
        self.assertFalse(self.root.exists())
        app.install(self.params,None)
        app.link_path().unlink()
        self.params.edition="720p60"
        self.params.video=self.two
        with patch.object(app,"write_entry",side_effect=PermissionError):
            with self.assertRaises(PermissionError):
                app.install(self.params,app.current())
        self.assertEqual(app.current()["edition"],"1440p120")

    def test_network_split_and_retry(self):
        replies=[Response(self.pieces[0]),Response(b"broken"),Response(self.pieces[1])]
        dest=self.sandbox/"result.mp4"
        with patch.object(media,"urlopen",side_effect=replies) as request, patch.object(media.time,"sleep"):
            media.fetch(dest,"1440p120")
        self.assertEqual(dest.read_bytes(),self.one.read_bytes())
        self.assertEqual(request.call_count,3)
        self.assertTrue(all(str(x.args[0].full_url).startswith(media.BASE) for x in request.call_args_list))
        self.assertEqual(media.fetch(dest,"1440p120"),dest)

    def test_bad_transfer_and_offline_assembly(self):
        dest=self.sandbox/"result.mp4"
        with patch.object(media,"urlopen",side_effect=lambda *a,**k:Response(b"bad")), patch.object(media.time,"sleep"):
            with self.assertRaises(RuntimeError):
                media.fetch(dest,"1440p120")
        self.assertFalse(dest.exists())
        for name,part in zip(self.names,self.pieces):
            (self.sandbox/name).write_bytes(part)
        media.fetch(dest,"1440p120",self.sandbox)
        self.assertEqual(dest.read_bytes(),self.one.read_bytes())
        dest.write_bytes(b"user")
        with self.assertRaises(ValueError):
            media.fetch(dest,"1440p120",self.sandbox)
        self.assertEqual(dest.read_bytes(),b"user")

    def test_preview_no_install(self):
        with patch.object(app,"start_movie",return_value=Mock()) as preview, patch.object(app,"wait_for_movie",return_value=0):
            self.assertEqual(self.call("preview","--edition","720p60","--video",str(self.two)),0)
            preview.assert_called_once()
            self.assertFalse(self.root.exists())
            self.assertFalse(app.link_path().exists())

    def test_runtime(self):
        config={"target":"/Applications/Codex.app","mpv":"/tools/mpv"}
        with patch.object(runner.subprocess,"Popen") as spawn:
            runner.launch(config,self.sandbox,True)
            self.assertEqual(spawn.call_count,1)
            self.assertEqual(spawn.call_args.args[0],["/usr/bin/open",config["target"]])
        (self.sandbox/"startup.mp4").write_bytes(b"videodata")
        with patch.object(runner.subprocess,"Popen") as spawn:
            runner.launch(config,self.sandbox,False)
            self.assertEqual(spawn.call_count,2)
            self.assertIn("--no-audio",spawn.call_args_list[0].args[0])
            self.assertEqual(spawn.call_args_list[1].args[0],[config["target"]])
        with patch.object(runner.subprocess,"Popen") as spawn:
            runner.launch(config,self.sandbox,True)
            self.assertEqual(spawn.call_args_list[1].args[0],["/usr/bin/open","-g",config["target"]])
            self.assertEqual(spawn.call_args_list[2].args[0],["/usr/bin/open",config["target"]])
        stuck=Mock()
        stuck.wait.side_effect=[TimeoutExpired("mpv",85),1]
        self.assertEqual(runner.wait_for_movie(stuck),1)
        stuck.terminate.assert_called_once()


if __name__=="__main__":
    unittest.main(verbosity=2)
