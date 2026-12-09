import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


class UninstallTests(unittest.TestCase):
    def run_uninstall(self, arguments=(), answer="y\n"):
        with tempfile.TemporaryDirectory(prefix="cabure-uninstall-test-") as directory:
            root = Path(directory)
            log = root / "calls.jsonl"
            stub = root / "stub"
            stub.write_text("""#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
with open(os.environ['CABURE_TEST_LOG'], 'a') as log:
    log.write(json.dumps([Path(sys.argv[0]).name, *sys.argv[1:]]) + '\\n')
sys.exit(1 if Path(sys.argv[0]).name == 'pgrep' else 0)
""")
            stub.chmod(0o755)
            for name in ("defaults", "pgrep", "rm", "security", "osascript"):
                (root / name).symlink_to(stub)
            env = dict(os.environ, PATH=str(root) + os.pathsep + os.environ["PATH"], CABURE_TEST_LOG=str(log), HOME=str(root))
            script = Path(__file__).resolve().parents[2] / "scripts/uninstall.sh"
            result = subprocess.run(["/bin/bash", str(script), *arguments], input=answer,
                                    capture_output=True, text=True, env=env)
            calls = [json.loads(line) for line in log.read_text().splitlines()] if log.exists() else []
            return result, calls, root

    def test_deletes_app_data_settings_and_legacy_keychain_item(self):
        result, calls, root = self.run_uninstall()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(["rm", "-rf", "/Applications/Caburé.app", f"{root}/Library/Application Support/Cabure Local",
                       f"{root}/Library/Caches/Cabure Local"], calls)
        self.assertIn(["defaults", "delete", "com.edgardmello.local.cabure"], calls)
        self.assertIn(["security", "delete-generic-password", "-s", "com.oiloil.find.trial"], calls)

    def test_decline_and_invalid_arguments_do_not_mutate_anything(self):
        for arguments, answer, status in [((), "n\n", 0), (("--purge",), "y\n", 2)]:
            result, calls, _ = self.run_uninstall(arguments, answer)
            self.assertEqual(result.returncode, status)
            self.assertEqual(calls, [])


if __name__ == "__main__":
    unittest.main()
