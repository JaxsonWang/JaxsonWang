import importlib.util
import json
import os
import ipaddress
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SERVICE = ROOT / "loopback/scripts/loopback_service.sh"
FUNCTIONS = SERVICE.read_text().split('action=${1:-status}', 1)[0]


class FirewallTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.root = Path(self.directory.name)
        self.binary = self.root / "jffs/.koolshare/bin/loopback"
        self.binary.parent.mkdir(parents=True)
        self.binary.touch()
        (self.root / "koolshare").symlink_to(self.root / "jffs/.koolshare", target_is_directory=True)
        (self.root / "proc").mkdir()
        self.state_path = self.root / "router.json"
        self.initial = {
            "dbus": {},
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
dbus() { "$SIM_PYTHON" "$SIM_HELPER" dbus "$@"; }
STATE=$SIM_RUNTIME
PROC=$SIM_RUNTIME/proc
BINARY=$SIM_RUNTIME/koolshare/bin/loopback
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

    def test_remote_firewall_allows_only_selected_client_and_loopback(self):
        body = """
remote_if=wgs1
remote_client=10.6.0.2/32
allocate_preferences && ensure_firewall && ensure_routes
"""
        self.run_shell(body)
        once = self.state()
        self.run_shell("remote_if=wgs1; remote_client=10.6.0.2/32; ensure_firewall && ensure_routes")
        self.assertEqual(self.state(), once)
        rules = once["tables"]["filter"]["SSLOOP_FORWARD"]

        def verdict(incoming, outgoing, source, destination):
            packet = {"-i": incoming, "-o": outgoing, "-s": source, "-d": destination}
            for row in rules:
                fields = dict(zip(row[::2], row[1::2]))
                matches = True
                for key, actual in packet.items():
                    if key not in fields:
                        continue
                    if key in ("-s", "-d"):
                        matches &= ipaddress.ip_address(actual) in ipaddress.ip_network(fields[key])
                    else:
                        matches &= actual == fields[key]
                if matches:
                    return fields["-j"]
            return "RETURN"

        self.assertEqual(verdict("wgs1", "ssloop0", "10.6.0.2", "10.7.0.1"), "ACCEPT")
        self.assertEqual(verdict("ssloop0", "wgs1", "10.7.0.1", "10.6.0.2"), "ACCEPT")
        self.assertEqual(verdict("wgs1", "ssloop0", "10.6.0.3", "10.7.0.1"), "DROP")
        self.assertEqual(verdict("eth0", "ssloop0", "10.6.0.2", "10.7.0.1"), "DROP")
        self.assertEqual(verdict("wgs1", "ssloop0", "10.6.0.2", "10.7.0.2"), "DROP")
        self.assertEqual(verdict("ssloop0", "wgs1", "10.7.0.1", "10.6.0.3"), "DROP")
        self.assertEqual(verdict("br0", "ssloop0", "192.168.50.3", "10.7.0.1"), "ACCEPT")
        self.assertEqual(verdict("br0", "eth0", "192.168.50.3", "1.1.1.1"), "RETURN")
        self.assertEqual(once["rules"]["3"], "to 10.7.0.1 iif wgs1 lookup 10701")
        self.assertEqual(once["rules"]["4"], "to 10.6.0.2 iif ssloop0 lookup main")
        self.assertIn(["-i", "wgs1", "-s", "10.6.0.2/32", "-d", "10.7.0.1/32", "-j", "NOTRACK"], once["tables"]["raw"]["SSLOOP_RAW"])
        changed = self.state()
        del changed["rules"]["3"]
        changed["tables"]["raw"] = {"PREROUTING": [["-j", "MAGIC_RAW"]]}
        self.state_path.write_text(json.dumps(changed))
        self.run_shell("remote_if=wgs1; remote_client=10.6.0.2/32; ensure_firewall && ensure_routes")
        self.assertEqual(self.state(), once)

    def test_remote_cleanup_and_reconfiguration_preserve_other_rules(self):
        for name, value in (("lan_if", "br0"), ("lan_cidr", "192.168.50.0/24"), ("remote_if", "wgs1"), ("remote_client", "10.6.0.2/32")):
            (self.root / name).write_text(value + "\n")
        self.run_shell("remote_if=wgs1; remote_client=10.6.0.2/32; allocate_preferences && ensure_firewall && ensure_routes")
        self.run_shell("remove_routes && remove_firewall")
        self.assertEqual(self.state(), self.initial)
        self.run_shell("remote_if=; remote_client=; allocate_preferences && ensure_firewall && ensure_routes")
        self.assertFalse(any("wgs1" in str(row) or "10.6.0.2" in str(row) for rows in self.state()["tables"].values() for row in rows.values()))

    def test_remote_discovery_requires_an_actual_wireguard_interface(self):
        self.run_shell("""
dbus set loopback_remote_enable=1
dbus set loopback_remote_client=10.6.0.2
ip() { echo '10.6.0.2 dev wgs1 src 10.6.0.1'; }
wg() { [ "$*" = 'show wgs1 allowed-ips' ] && printf 'client-key\t10.6.0.2/32\n'; }
load_remote && [ "$remote_if" = wgs1 ] && [ "$remote_client" = 10.6.0.2/32 ]
""")
        self.run_shell("""
ip() {
    if [ "$1" = -4 ]; then echo '10.6.0.2 via 192.168.50.1 dev br0';
    else "$SIM_PYTHON" "$SIM_HELPER" ip "$@"; fi
}
wg() { return 1; }
load_remote && [ -z "$remote_if" ] && [ -z "$remote_client" ] && [ -n "$(dbus get loopback_remote_error)" ]
ensure_firewall && ensure_routes
""")
        self.assertEqual(len(self.state()["tables"]["filter"]["SSLOOP_FORWARD"]), 4)
        self.run_shell("""
ip() { echo '10.6.0.2 dev wgs1 src 10.6.0.1'; }
wg() { printf 'other-key\t0.0.0.0/0\n'; }
load_remote && [ -z "$remote_if" ] && [ -n "$(dbus get loopback_remote_error)" ]
""")

    def test_invalid_remote_addresses_do_not_reach_route_discovery(self):
        for address in ("10.6.0.0/24", "10.6.0.999", "127.0.0.1", "0.0.0.0", "224.0.0.1", "10.7.0.1", "10.7.0.0", "10.06.0.2", "10.6.0.2\n10.6.0.3", "10.6.0.2; echo bad"):
            with self.subTest(address=address):
                state = self.state()
                state["dbus"] = {"loopback_remote_enable": "1", "loopback_remote_client": address}
                self.state_path.write_text(json.dumps(state))
                result = self.run_shell("""
ip() { echo unexpected-route-discovery >&2; return 1; }
load_remote && [ -z "$remote_if" ] && [ -n "$(dbus get loopback_remote_error)" ]
""")
                self.assertNotIn("unexpected-route-discovery", result.stderr)

    def test_status_distinguishes_requested_client_from_active_rules(self):
        result = self.run_shell("""
dbus set loopback_remote_enable=0
dbus set loopback_remote_client=10.6.0.3
printf 'wgs1\n' > "$STATE/remote_if"
printf '10.6.0.2/32\n' > "$STATE/remote_client"
running() { return 0; }
status
""")
        self.assertIn("远程客户端：10.6.0.3", result.stdout)
        self.assertIn("远程生效客户端：10.6.0.2", result.stdout)
        self.assertIn("远程接口：wgs1", result.stdout)

    def make_process(self, pid, executable=None, tun="ssloop0", deleted=False):
        process = self.root / "proc" / str(pid)
        (process / "fdinfo").mkdir(parents=True)
        target = str(Path(executable).resolve() if executable else self.binary.resolve()) + (" (deleted)" if deleted else "")
        (process / "exe").symlink_to(target)
        if tun:
            (process / "fdinfo/3").write_text(f"pos:\t0\niff:\t{tun}\n")
        return process

    def test_process_identity_resolves_koolshare_symlink(self):
        self.make_process(4242)
        (self.root / "pid").write_text("4242\n")
        self.run_shell('running && [ "$pid" = 4242 ]')

    def test_deleted_executable_is_still_owned_when_holding_plugin_tun(self):
        self.make_process(4242, deleted=True)
        (self.root / "pid").write_text("4242\n")
        self.run_shell('running && [ "$pid" = 4242 ]')

    def test_lost_pid_is_recovered_from_the_actual_tun_holder(self):
        self.make_process(4242, deleted=True)
        self.run_shell('running && [ "$pid" = 4242 ]')
        self.assertEqual((self.root / "pid").read_text(), "4242\n")

    def test_foreign_process_with_reused_pid_is_not_owned(self):
        self.make_process(4242, executable="/usr/sbin/httpd")
        (self.root / "pid").write_text("4242\n")
        self.run_shell('running', success=False)

    def test_same_binary_with_another_tun_is_not_owned(self):
        self.make_process(4242, tun="other0")
        (self.root / "pid").write_text("4242\n")
        self.run_shell('running', success=False)

    def test_process_without_a_tun_is_not_adopted(self):
        self.make_process(4242, tun=None)
        self.run_shell('running', success=False)
        self.assertFalse((self.root / "pid").exists())

    def test_shutdown_recovers_owned_pid_without_signalling_foreign_process(self):
        foreign = self.make_process(4242, executable="/usr/sbin/httpd")
        self.make_process(4243, deleted=True)
        (self.root / "pid").write_text("4242\n")
        self.run_shell("""
kill() {
    printf '%s\n' "$1" >> "$STATE/signals"
    rm -f "$PROC/$1/exe" "$PROC/$1/fdinfo/3"
}
sleep() { :; }
stop_runtime
""")
        self.assertEqual((self.root / "signals").read_text(), "4243\n")
        self.assertTrue((foreign / "exe").is_symlink())
        self.assertFalse((self.root / "pid").exists())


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
            self.assertFalse(any("sidestore" in name.lower() for name in names))
            for member in package.getmembers():
                if member.isfile():
                    with self.subTest(resource=member.name):
                        self.assertNotIn(b"sidestore", package.extractfile(member).read().lower())
            for source in (ROOT / module).rglob("*"):
                if source.is_file():
                    self.assertEqual(package.extractfile(module + "/" + source.relative_to(ROOT / module).as_posix()).read(), source.read_bytes(), source)
            self.assertEqual(package.extractfile(module + "/.valid").read(), b"hnd\n")
            self.assertEqual(package.extractfile(module + "/version").read().decode().strip(), metadata["version"])
            self.assertTrue(package.getmember(module + "/install.sh").mode & 0o111)
            self.assertTrue(package.getmember(module + "/bin/loopback").mode & 0o111)
            self.assertNotIn(module + "/bin/sidestore-vpn", names)
            self.assertFalse(any("licenses" in Path(name).parts for name in names))
            notice = package.extractfile(module + "/NOTICE").read().decode()
            self.assertIn((ROOT / "upstream/LICENSE").read_text(), notice)
            self.assertIn("Dependency inventory", notice)
            self.assertIn("Rust / LICENSE-MIT", notice)
            with tempfile.TemporaryDirectory() as directory:
                binary = Path(directory) / "loopback"
                binary.write_bytes(package.extractfile(module + "/bin/loopback").read())
                spec = importlib.util.spec_from_file_location("build_plugin", ROOT / "build.py")
                build = importlib.util.module_from_spec(spec)
                spec.loader.exec_module(build)
                build.check_elf(binary)


class SoftwareCenterTests(unittest.TestCase):
    def test_status_response_round_trips_through_firmware_json_wrapper(self):
        source = (ROOT / "loopback/scripts/loopback_api.sh").read_text()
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
        source = (ROOT / "loopback/scripts/loopback_api.sh").read_text()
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
            source = source.replace('SERVICE=/koolshare/scripts/loopback_service.sh', f'SERVICE="{service}"')
            source = source.replace('LOG=/tmp/loopback.log', f'LOG="{log}"')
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

    def test_clear_logs_preserves_open_writer_and_reports_failure(self):
        source = (ROOT / "loopback/scripts/loopback_api.sh").read_text()
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            log = root / "service.log"
            service = root / "service.sh"
            marker = root / "service-called"
            service.write_text(f'#!/bin/sh\ntouch "{marker}"\nexit 99\n')
            service.chmod(0o755)
            source = source.replace('. /koolshare/scripts/base.sh', '''http_response() { printf '%s' "$1"; }''')
            source = source.replace('SERVICE=/koolshare/scripts/loopback_service.sh', f'SERVICE="{service}"')
            source = source.replace('LOG=/tmp/loopback.log', f'LOG="{log}"')
            api = root / "api.sh"
            api.write_text(source)

            def request(action):
                result = subprocess.run(["sh", str(api), "12345678", action], text=True, capture_output=True, check=True)
                return json.loads('{"result":"' + result.stdout + '"}')["result"]

            log.write_text("旧日志\n")
            inode = log.stat().st_ino
            with log.open("a") as writer:
                self.assertEqual(request("clear_logs"), "日志已清空")
                self.assertEqual(log.read_text(), "")
                self.assertEqual(log.stat().st_ino, inode)
                writer.write("清空后的新日志\n")
                writer.flush()
                self.assertEqual(request("logs"), "清空后的新日志")

            log.unlink()
            self.assertEqual(request("clear_logs"), "日志已清空")
            self.assertEqual(log.read_text(), "")
            log.unlink()
            log.mkdir()
            self.assertTrue(request("clear_logs").startswith("操作失败：无法清空日志："))
            self.assertTrue(log.is_dir())
            self.assertFalse(marker.exists())

    def test_install_upgrade_and_uninstall_use_only_loopback_resources(self):
        metadata = json.loads((ROOT / "config.json.js").read_text())
        module = metadata["module"]
        self.assertEqual(module, "loopback")
        archive = ROOT / "release" / f'{module}-{metadata["version"]}-ax86u.tar.gz'
        cases = (
            ("sidestore_loopback", "sidestore_loopback", "0"),
            ("sidestore", "sidestore_loopback", "1"),
            ("loopback", "sidestore_loopback", "0"),
            ("loopback", "sidestore_loopback", "1"),
            ("loopback", "loopback", "1"),
            (None, None, "0"),
        )
        for legacy_module, runtime, enabled in cases:
            with self.subTest(legacy_module=legacy_module, runtime=runtime, enabled=enabled), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                koolshare = root / "koolshare"
                for name in ("scripts", "webs", "res", "bin", "init.d"):
                    (koolshare / name).mkdir(parents=True, exist_ok=True)
                (koolshare / "scripts/base.sh").touch()
                (root / "tmp").mkdir()
                foreign = koolshare / "scripts/other_loopback_service.sh"
                foreign.write_text("#!/bin/sh\nTUN=other0\nPEER=10.7.0.1/32\nTABLE=10701\nexit 99\n")
                foreign.chmod(0o755)
                old_files = []
                values = {"softcenter_module_merlinclash_install": "1"}
                if runtime:
                    old_service = koolshare / f"scripts/{runtime}_service.sh"
                    identity = "TUN=ssloop0\nPEER=10.7.0.1/32\nTABLE=10701\n" if runtime == "sidestore_loopback" else ""
                    cron_cleanup = "cru d SideStoreLoopback\n" if runtime == "sidestore_loopback" else ""
                    old_service.write_text(f'#!/bin/sh\n{identity}echo "$1" >> "{root / "service-actions"}"\n{cron_cleanup}dbus set {runtime}_enable=0\n')
                    old_service.chmod(0o755)
                    values[f"{runtime}_enable"] = enabled
                    values[f"softcenter_module_{legacy_module}_install"] = "1"
                    values[f"softcenter_module_{legacy_module}_title"] = "回环助手"
                    for name in (f"webs/Module_{legacy_module}.asp", f"res/icon-{legacy_module}.png", f"scripts/uninstall_{legacy_module}.sh"):
                        path = koolshare / name
                        path.write_text("legacy")
                        if legacy_module != module:
                            old_files.append(path)
                    if runtime == "sidestore_loopback":
                        old_files.append(old_service)
                        for name in ("bin/sidestore_loopback_bin", "scripts/sidestore_loopback_api.sh", "scripts/sidestore_loopback_boot.sh", "scripts/sidestore_loopback_shutdown.sh"):
                            path = koolshare / name
                            path.write_text("legacy")
                            old_files.append(path)
                        for event in "SVNT":
                            path = koolshare / f"init.d/{event}99sidestore_loopback.sh"
                            path.symlink_to(old_service)
                            old_files.append(path)
                        (root / "tmp/sidestore_loopback").mkdir()
                        for name in ("pid", "lan_if", "lan_cidr", "in_pref", "out_pref"):
                            (root / "tmp/sidestore_loopback" / name).write_text("legacy")
                        (root / "tmp/sidestore_loopback.log").write_text("旧版启动日志\n")
                proxy = koolshare / "webs/Module_merlinclash.asp"
                proxy.write_text("existing proxy")
                state_path = root / "state.json"
                state_path.write_text(json.dumps({"dbus": values}))
                with tarfile.open(archive) as package:
                    package.extractall(root / "package", filter="data")
                payload = root / "package" / module
                # 只替换网络服务，安装器、登记和迁移清理均执行归档内的实际脚本
                (payload / "scripts/loopback_service.sh").write_text(f'#!/bin/sh\necho "$1" >> "{root / "service-actions"}"\n')
                tools = root / "commands"
                tools.mkdir()
                (tools / "dbus").write_text(f'#!/bin/sh\nexec "{sys.executable}" "{ROOT / "tests/router_commands.py"}" dbus "$@"\n')
                (tools / "nvram").write_text('#!/bin/sh\necho RT-AX86U\n')
                (tools / "uname").write_text('#!/bin/sh\necho aarch64\n')
                (tools / "cru").write_text(f'#!/bin/sh\necho "$*" >> "{root / "cron-actions"}"\n')
                for executable in tools.iterdir():
                    executable.chmod(0o755)

                def run_router_script(script):
                    source = script.read_text().replace("/koolshare", str(koolshare))
                    source = source.replace("/tmp/", str(root / "tmp") + "/")
                    lines = source.splitlines()
                    lines[2] = f'PATH="{tools}:/usr/bin:/bin:/usr/sbin:/sbin"'
                    script.write_text("\n".join(lines) + "\n")
                    subprocess.run(["sh", str(script)], env=dict(os.environ, SIM_STATE=str(state_path)), text=True, capture_output=True, check=True)

                run_router_script(payload / "install.sh")
                values = json.loads(state_path.read_text())["dbus"]
                modules = {}
                for key, value in values.items():
                    parts = key.split("_")
                    if len(parts) > 3 and parts[:2] == ["softcenter", "module"]:
                        modules.setdefault(parts[2], {})["_".join(parts[3:])] = value
                self.assertEqual(set(modules), {module, "merlinclash"})
                self.assertEqual(modules[module]["install"], "1")
                for field in ("title", "description", "author", "tags", "version"):
                    self.assertEqual(modules[module][field], metadata[field])
                self.assertEqual(values["loopback_enable"], enabled)
                self.assertFalse(any(key.startswith(("softcenter_module_sidestore_", "sidestore_loopback_")) for key in values))
                self.assertFalse(any(path.exists() or path.is_symlink() for path in old_files))
                self.assertFalse(any("sidestore" in str(path.relative_to(koolshare)).lower() for path in koolshare.rglob("*")))
                self.assertTrue((koolshare / "bin/loopback").is_file())
                self.assertTrue((koolshare / "webs/Module_loopback.asp").is_file())
                self.assertTrue((koolshare / "res/icon-loopback.png").is_file())
                cron_actions = root / "cron-actions"
                self.assertEqual(cron_actions.read_text().splitlines() if cron_actions.exists() else [], ["d SideStoreLoopback"] if runtime == "sidestore_loopback" else [])
                self.assertTrue(foreign.exists())
                if runtime == "sidestore_loopback":
                    self.assertEqual((root / "tmp/loopback.log").read_text(), "旧版启动日志\n")
                    self.assertFalse((root / "tmp/sidestore_loopback.log").exists())
                    self.assertFalse((root / "tmp/sidestore_loopback").exists())
                for event in "SVNT":
                    hook = koolshare / f"init.d/{event}99loopback.sh"
                    self.assertTrue(hook.is_symlink())
                    self.assertTrue(hook.resolve().is_file())
                expected = (["shutdown" if runtime == "loopback" else "stop"] if runtime else []) + (["start"] if enabled == "1" else [])
                actions = root / "service-actions"
                self.assertEqual(actions.read_text().splitlines() if actions.exists() else [], expected)
                run_router_script(koolshare / "scripts/uninstall_loopback.sh")
                values = json.loads(state_path.read_text())["dbus"]
                self.assertEqual(values, {"softcenter_module_merlinclash_install": "1"})
                self.assertFalse((koolshare / "bin/loopback").exists())
                self.assertFalse((koolshare / "webs/Module_loopback.asp").exists())
                self.assertFalse((koolshare / "res/icon-loopback.png").exists())
                self.assertFalse((koolshare / "scripts/uninstall_loopback.sh").exists())
                self.assertFalse(any((koolshare / "init.d").iterdir()))
                self.assertEqual(proxy.read_text(), "existing proxy")
                self.assertTrue(foreign.exists())


if __name__ == "__main__":
    unittest.main()
