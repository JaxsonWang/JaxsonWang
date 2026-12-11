import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SERVICE = ROOT / "loopback/scripts/sidestore_loopback_service.sh"
FUNCTIONS = SERVICE.read_text().split('action=${1:-status}', 1)[0]


class FirewallTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.root = Path(self.directory.name)
        self.state_path = self.root / "router.json"
        self.initial = {
            "tables": {
                "raw": {"PREROUTING": [["-j", "MAGIC_RAW"]]},
                "mangle": {"PREROUTING": [["-j", "MERLINCLASH"]]},
                "filter": {"FORWARD": [["-j", "ASUS_FORWARD"]]},
            },
            "rules": {"0": "lookup local", "90": "fwmark 0x100 lookup main", "91": "fwmark 0x1 lookup 100", "10000": "fwmark 0x1 lookup 100", "32766": "lookup main"},
            "routes": {"main": "default via 192.168.50.1", "100": "local default dev lo"},
        }
        self.state_path.write_text(json.dumps(self.initial))
        self.run_shell("allocate_preferences")

    def tearDown(self):
        self.directory.cleanup()

    def state(self):
        return json.loads(self.state_path.read_text())

    def run_shell(self, body, success=True):
        env = os.environ.copy()
        env["SIM_STATE"] = str(self.state_path)
        env["SIM_HELPER"] = str(ROOT / "tests/router_commands.py")
        env["SIM_PYTHON"] = subprocess.check_output(["which", "python3"], text=True).strip()
        env["SIM_RUNTIME"] = str(self.root)
        script = FUNCTIONS + '''
iptables() { "$SIM_PYTHON" "$SIM_HELPER" iptables "$@"; }
ip() { "$SIM_PYTHON" "$SIM_HELPER" ip "$@"; }
STATE=$SIM_RUNTIME
lan_if=br0
lan_cidr=192.168.50.0/24
''' + body
        result = subprocess.run(["sh"], input=script, env=env, text=True, capture_output=True)
        self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
        return result

    def test_firewall_is_scoped_idempotent_and_preserves_proxy(self):
        self.run_shell("ensure_firewall")
        once = self.state()
        self.run_shell("ensure_firewall")
        self.assertEqual(self.state(), once)
        self.assertEqual(once["tables"]["mangle"]["PREROUTING"], [["-j", "SSLOOP_MANGLE"], ["-j", "MERLINCLASH"]])
        self.assertEqual(once["tables"]["raw"]["SSLOOP_RAW"], [
            ["-i", "br0", "-s", "192.168.50.0/24", "-d", "10.7.0.1/32", "-j", "NOTRACK"],
            ["-i", "ssloop0", "-s", "10.7.0.1/32", "-d", "192.168.50.0/24", "-j", "NOTRACK"],
        ])
        self.assertEqual(once["tables"]["filter"]["SSLOOP_FORWARD"][-2:], [["-o", "ssloop0", "-j", "DROP"], ["-i", "ssloop0", "-j", "DROP"]])

    def test_reconcile_repairs_proxy_restart_and_missing_chains(self):
        self.run_shell("ensure_firewall")
        changed = self.state()
        changed["tables"]["mangle"]["PREROUTING"].insert(0, ["-j", "MAGIC_RESTART"])
        changed["tables"]["raw"] = {"PREROUTING": [["-j", "MAGIC_RAW"]]}
        self.state_path.write_text(json.dumps(changed))
        self.run_shell("ensure_firewall")
        restored = self.state()
        self.assertEqual(restored["tables"]["mangle"]["PREROUTING"], [["-j", "SSLOOP_MANGLE"], ["-j", "MAGIC_RESTART"], ["-j", "MERLINCLASH"]])
        self.assertIn("SSLOOP_RAW", restored["tables"]["raw"])

    def test_cleanup_removes_only_plugin_resources(self):
        (self.root / "lan_if").write_text("br0\n")
        (self.root / "lan_cidr").write_text("192.168.50.0/24\n")
        self.run_shell("ensure_firewall && ensure_routes")
        self.run_shell("remove_routes; remove_firewall")
        self.assertEqual(self.state(), self.initial)

    def test_routes_are_idempotent_and_repaired_after_removal(self):
        self.run_shell("ensure_routes")
        once = self.state()
        self.run_shell("ensure_routes")
        self.assertEqual(self.state(), once)
        changed = self.state()
        del changed["rules"]["2"]
        del changed["routes"]["10701"]
        self.state_path.write_text(json.dumps(changed))
        self.run_shell("ensure_routes")
        self.assertEqual(self.state(), once)

    def test_conflicting_policy_rule_is_preserved(self):
        changed = self.state()
        changed["rules"]["1"] = "fwmark 0x99 lookup 999"
        self.state_path.write_text(json.dumps(changed))
        self.run_shell("ensure_routes", success=False)
        self.assertEqual(self.state()["rules"], changed["rules"])

    def test_occupied_90_and_91_do_not_block_starting_routes(self):
        self.run_shell("ensure_routes")
        state = self.state()
        self.assertEqual(state["rules"]["90"], self.initial["rules"]["90"])
        self.assertEqual(state["rules"]["91"], self.initial["rules"]["91"])
        self.assertEqual((self.root / "in_pref").read_text().strip(), "1")
        self.assertEqual((self.root / "out_pref").read_text().strip(), "2")
        self.assertIn("lookup 10701", state["rules"]["1"])

    def test_allocator_skips_all_occupied_early_priorities(self):
        changed = self.state()
        changed["rules"].update({str(priority): "lookup 200" for priority in range(1, 15)})
        self.state_path.write_text(json.dumps(changed))
        self.run_shell("allocate_preferences && ensure_routes")
        self.assertEqual((self.root / "in_pref").read_text().strip(), "15")
        self.assertEqual((self.root / "out_pref").read_text().strip(), "16")
        for priority in range(1, 15):
            self.assertEqual(self.state()["rules"][str(priority)], "lookup 200")

    def test_reused_priority_does_not_remove_foreign_rule_on_cleanup(self):
        (self.root / "lan_if").write_text("br0\n")
        (self.root / "lan_cidr").write_text("192.168.50.0/24\n")
        self.run_shell("ensure_routes")
        state = self.state()
        foreign = "fwmark 0x99 lookup 999"
        state["rules"]["1"] = [state["rules"]["1"], foreign]
        self.state_path.write_text(json.dumps(state))
        self.run_shell("ensure_routes", success=False)
        self.run_shell("remove_routes")
        self.assertEqual(self.state()["rules"]["1"], foreign)

    def test_load_lan_normalizes_network_for_exact_rule_comparison(self):
        self.run_shell('''
nvram() { echo br0; }
ip() { printf '    inet 192.168.50.1/24 brd 192.168.50.255 scope global br0\\n'; }
load_lan && [ "$lan_cidr" = 192.168.50.0/24 ]
''')

    def test_process_identity_resolves_koolshare_symlink(self):
        (self.root / "pid").write_text("4242\n")
        self.run_shell('''
readlink() {
    case "$1" in
        -f) echo /jffs/.koolshare/bin/sidestore_loopback_bin ;;
        /proc/4242/exe) echo /jffs/.koolshare/bin/sidestore_loopback_bin ;;
        *) return 1 ;;
    esac
}
running
''')

    def test_foreign_process_with_reused_pid_is_not_owned(self):
        (self.root / "pid").write_text("4242\n")
        self.run_shell('''
readlink() {
    case "$1" in
        -f) echo /jffs/.koolshare/bin/sidestore_loopback_bin ;;
        /proc/4242/exe) echo /usr/sbin/httpd ;;
        *) return 1 ;;
    esac
}
running
''', success=False)


class PackageTests(unittest.TestCase):
    def test_release_contains_static_binary_and_install_contract(self):
        metadata = json.loads((ROOT / "config.json.js").read_text())
        module = metadata["module"]
        archive = ROOT / "release" / f'{module}-{metadata["version"]}-ax86u.tar.gz'
        self.assertEqual(list((ROOT / 'release').glob(f'{module}-*-ax86u.tar.gz')), [archive])
        with tarfile.open(archive) as package:
            names = package.getnames()
            self.assertTrue(all(name == module or name.startswith(module + "/") for name in names))
            self.assertFalse(any(".." in Path(name).parts for name in names))
            self.assertEqual(package.extractfile(module + "/.valid").read(), b"hnd\n")
            self.assertEqual(package.extractfile(module + "/version").read().decode().strip(), metadata["version"])
            self.assertTrue(package.getmember(module + "/install.sh").mode & 0o111)
            self.assertTrue(package.getmember(module + "/bin/sidestore-vpn").mode & 0o111)
            self.assertIn(module + "/licenses/dependencies.json", names)
            with tempfile.TemporaryDirectory() as directory:
                binary = Path(directory) / "sidestore-vpn"
                binary.write_bytes(package.extractfile(module + "/bin/sidestore-vpn").read())
                spec = importlib.util.spec_from_file_location("build_plugin", ROOT / "build.py")
                build = importlib.util.module_from_spec(spec)
                spec.loader.exec_module(build)
                build.check_elf(binary)


class SoftwareCenterTests(unittest.TestCase):
    def test_status_response_round_trips_through_firmware_json_wrapper(self):
        source = (ROOT / "loopback/scripts/sidestore_loopback_api.sh").read_text()
        functions = source.split('case "$2" in', 1)[0].replace('. /koolshare/scripts/base.sh', '')
        messages = [
            "进程：已停止\n开机启动：0",
            '日志包含 "引号"、反斜线 \\ 和字面量 \\n\n第二行',
            "制表符\t回车\r控制字符\x01\x1b",
        ]
        for message in messages:
            with self.subTest(message=repr(message)):
                env = dict(os.environ, SIM_RESPONSE=message)
                result = subprocess.run(["sh"], input=functions + '\nprintf \'%s\' "$SIM_RESPONSE" | escape_response\n', text=True, capture_output=True, env=env, check=True)
                # 实机捕获的 httpdb 行为，直接把脚本响应放进带引号的 result
                wire = '{"result": "' + result.stdout + '"}'
                self.assertEqual(json.loads(wire)["result"], message)

    def test_service_actions_write_timestamped_results_to_shared_log(self):
        source = (ROOT / "loopback/scripts/sidestore_loopback_api.sh").read_text()
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            log = root / "service.log"
            service = root / "service.sh"
            service.write_text('''#!/bin/sh
if [ "$1" = status ]; then
    printf '进程：运行中\\n开机启动：1\\n'
elif [ "$SIM_FAIL" = 1 ]; then
    printf '测试失败 "保留引号"\\n'
    exit 1
fi
''')
            service.chmod(0o755)
            api = root / "api.sh"
            source = source.replace('. /koolshare/scripts/base.sh', '''http_response() { printf '%s' "$1"; }''')
            source = source.replace('SERVICE=/koolshare/scripts/sidestore_loopback_service.sh', f'SERVICE="{service}"')
            source = source.replace('LOG=/tmp/sidestore_loopback.log', f'LOG="{log}"')
            api.write_text(source)

            def request(action, fail=False):
                result = subprocess.run(["sh", str(api), "12345678", action], env=dict(os.environ, SIM_FAIL=str(int(fail))), text=True, capture_output=True, check=True)
                return json.loads('{"result":"' + result.stdout + '"}')["result"]

            for action, message in (("start", "已启用回环服务"), ("stop", "已停用回环服务"), ("restart", "回环服务已重启")):
                self.assertIn("进程：运行中", request(action))
                self.assertRegex(log.read_text().splitlines()[-1], r"^\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\] " + message + "$")
            self.assertEqual(request("restart", fail=True), '操作失败：测试失败 "保留引号"')
            self.assertIn('操作失败：测试失败 "保留引号"', log.read_text())
            saved = log.read_text()
            request("status")
            self.assertEqual(request("logs"), saved.rstrip("\n"))
            self.assertEqual(log.read_text(), saved)

    def test_upgrade_registers_visible_module_and_removes_legacy_entry(self):
        metadata = json.loads((ROOT / "config.json.js").read_text())
        module = metadata["module"]
        self.assertRegex(module, r"^[a-z][a-z0-9]*$")
        archive = ROOT / "release" / f'{module}-{metadata["version"]}-ax86u.tar.gz'
        for legacy_module, enabled in (("sidestore_loopback", "0"), ("sidestore", "0"), ("sidestore", "1")):
            with self.subTest(legacy_module=legacy_module, enabled=enabled), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                koolshare = root / "koolshare"
                for name in ("scripts", "webs", "res"):
                    (koolshare / name).mkdir(parents=True, exist_ok=True)
                (koolshare / "scripts/base.sh").touch()
                old_service = koolshare / "scripts/sidestore_loopback_service.sh"
                old_service.write_text(f'#!/bin/sh\necho "$1" >> "{root / "service-actions"}"\ndbus set sidestore_loopback_enable=0\n')
                old_service.chmod(0o755)
                legacy = [koolshare / f"webs/Module_{legacy_module}.asp", koolshare / f"res/icon-{legacy_module}.png", koolshare / f"scripts/uninstall_{legacy_module}.sh"]
                for path in legacy:
                    path.write_text("legacy")
                proxy = koolshare / "webs/Module_merlinclash.asp"
                proxy.write_text("existing proxy")
                state_path = root / "state.json"
                state_path.write_text(json.dumps({"dbus": {
                    "sidestore_loopback_enable": enabled,
                    f"softcenter_module_{legacy_module}_install": "1",
                    f"softcenter_module_{legacy_module}_title": "回环助手",
                    "softcenter_module_merlinclash_install": "1",
                }}))
                with tarfile.open(archive) as package:
                    package.extractall(root / "package", filter="data")
                payload = root / "package" / module
                # 新服务替身只记录启动调用，实际安装器负责保存和恢复开关
                (payload / "scripts/sidestore_loopback_service.sh").write_text(f'#!/bin/sh\necho "$1" >> "{root / "service-actions"}"\n')
                tools = root / "commands"
                tools.mkdir()
                dbus = tools / "dbus"
                dbus.write_text(f'#!/bin/sh\nexec "{sys.executable}" "{ROOT / "tests/router_commands.py"}" dbus "$@"\n')
                (tools / "nvram").write_text('#!/bin/sh\necho RT-AX86U\n')
                (tools / "uname").write_text('#!/bin/sh\necho aarch64\n')
                for executable in tools.iterdir():
                    executable.chmod(0o755)
                # 在临时文件树里运行实际安装脚本，所有路由器绝对路径均映射到沙箱
                installer = payload / "install.sh"
                source = installer.read_text().replace("/koolshare", str(koolshare))
                lines = source.splitlines()
                lines[2] = f'PATH="{tools}:/usr/bin:/bin:/usr/sbin:/sbin"'
                installer.write_text("\n".join(lines) + "\n")
                subprocess.run(["sh", str(installer)], env=dict(os.environ, SIM_STATE=str(state_path)), text=True, capture_output=True, check=True)
                values = json.loads(state_path.read_text())["dbus"]
                # 重现已安装列表的真实消费者：第三个下划线字段为模块名
                modules = {}
                for key, value in values.items():
                    parts = key.split("_")
                    if len(parts) > 3 and parts[:2] == ["softcenter", "module"]:
                        modules.setdefault(parts[2], {})["_".join(parts[3:])] = value
                self.assertEqual(modules[module]["install"], "1")
                for field in ("title", "description", "author", "tags"):
                    self.assertEqual(modules[module][field], metadata[field])
                self.assertEqual(modules[module]["version"], metadata["version"])
                self.assertTrue((koolshare / f"webs/Module_{module}.asp").is_file())
                self.assertTrue((koolshare / f"res/icon-{module}.png").is_file())
                self.assertTrue((koolshare / f"scripts/uninstall_{module}.sh").is_file())
                self.assertFalse(any(path.exists() for path in legacy))
                self.assertFalse(any(key.startswith("softcenter_module_sidestore_") for key in values))
                self.assertEqual(values["sidestore_loopback_enable"], enabled)
                self.assertEqual((root / "service-actions").read_text().splitlines(), ["stop", "start"] if enabled == "1" else ["stop"])
                self.assertEqual(values["softcenter_module_merlinclash_install"], "1")
                self.assertEqual(proxy.read_text(), "existing proxy")
                uninstaller = koolshare / f"scripts/uninstall_{module}.sh"
                source = uninstaller.read_text().replace("/koolshare", str(koolshare)).replace("/tmp/sidestore_loopback", str(root / "runtime"))
                lines = source.splitlines()
                lines[2] = f'PATH="{tools}:/usr/bin:/bin:/usr/sbin:/sbin"'
                uninstaller.write_text("\n".join(lines) + "\n")
                subprocess.run(["sh", str(uninstaller)], env=dict(os.environ, SIM_STATE=str(state_path)), text=True, capture_output=True, check=True)
                values = json.loads(state_path.read_text())["dbus"]
                self.assertFalse(any(key.startswith((f"softcenter_module_{module}_", "sidestore_loopback_")) for key in values))
                self.assertFalse((koolshare / f"webs/Module_{module}.asp").exists())
                self.assertFalse((koolshare / f"res/icon-{module}.png").exists())
                self.assertFalse(uninstaller.exists())
                self.assertEqual(values["softcenter_module_merlinclash_install"], "1")
                self.assertEqual(proxy.read_text(), "existing proxy")


if __name__ == "__main__":
    unittest.main()
