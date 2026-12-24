"""用临时目录和本机 Mihomo 测试改动，不调用路由器的真实服务"""
import base64
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time
import unittest
from urllib.parse import quote
from urllib.request import Request, build_opener, ProxyHandler

PACKAGE = Path(__file__).resolve().parents[1] / "merlinclash"
SOURCE = "proxies: []\nrules:\n  - MATCH,DIRECT\n"
SECRET = 'local-test"quoted'


class Profiles(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        folder = tempfile.TemporaryDirectory()
        cls.addClassCleanup(folder.cleanup)
        cls.helper = Path(folder.name) / "mc-helper"
        subprocess.run(["go", "build", "-o", str(cls.helper), "."], cwd=PACKAGE.parent / "helper", check=True)

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.home = self.root / "merlinclash"
        self.scripts = self.root / "scripts"
        self.upload = self.root / "upload"
        for directory in [self.scripts, self.upload, self.root / "bin",
                          self.home / "yaml_bak", self.home / "dashboard/zashboard"]:
            directory.mkdir(parents=True)
        for name in ["yaml_basic", "yaml_dns"]:
            shutil.copytree(PACKAGE / name, self.home / name)
        for file in (PACKAGE / "scripts").glob("*.sh"):
            text = file.read_text().replace("/tmp/", "@TMP@/").replace("/koolshare", str(self.root))
            text = text.replace("/lib/modules/", str(self.root / "modules") + "/")
            text = text.replace("/proc/net/ip_tables_matches", str(self.root / "ip_tables_matches"))
            (self.scripts / file.name).write_text(text.replace("@TMP@", str(self.root)))
        (self.root / "ip_tables_matches").write_text("comment\n")
        (self.home / "bin").mkdir()
        (self.home / "bin/mc-helper").symlink_to(self.helper)
        (self.home / "conf").mkdir()
        self.core = shutil.which(os.environ.get("MIHOMO", "mihomo"))
        self.assertTrue(self.core and shutil.which("yq") and shutil.which("jq"), "需要 MIHOMO、yq v4 和 jq")
        (self.root / "bin/clash").symlink_to(self.core)
        (self.home / "dashboard/zashboard/index.html").write_text("test")
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            self.port = sock.getsockname()[1]
        (self.home / "yaml_basic/head.yaml").write_text(
            f"external-controller: 127.0.0.1:{self.port}\nbind-address: 127.0.0.1\n"
            "redir-port: 0\nmode: rule\nexternal-ui-name: zashboard\n")
        (self.home / "yaml_dns/redirhost.yaml").write_text(
            "dns:\n  enable: false\n  enhanced-mode: redir-host\n  nameserver: [127.0.0.1]\n")
        self.env = dict(os.environ, ROOT=str(self.root), PATH=str(self.root / "bin") + ":" + os.environ["PATH"], BASH_ENV=str(self.scripts / "base.sh"),
                        merlinclash_set_yamlsel_start="demo", merlinclash_enable="1",
                        merlinclash_set_dashboard_password=SECRET, merlinclash_dns_type="rh",
                        merlinclash_dns_coverage_sw="1", merlinclash_dns_sniffer_sw="1")
        (self.scripts / "base.sh").write_text("""
shopt -s expand_aliases
nvram() { case "$2" in lan_ipaddr) echo 127.0.0.1 ;; ipsec_profile_1) echo "$POOL1" ;; ipsec_profile_2) echo "$POOL2" ;; esac; }
dbus() { case "$1" in get) printf '%s' "${!2}" ;; list) env | grep "^$2" ;; esac; }
pidof() { test -f "$ROOT/running"; }
http_response() { echo "result=$1"; }
iptables() { echo "$*" >> "$ROOT/firewall"; }
md5sum() { python3 -c 'import hashlib,sys; print(hashlib.md5(sys.stdin.buffer.read()).hexdigest())'; }
""")
        for tool, flag in [("base64_decode", "-d"), ("base64_encode", "")]:
            binary = self.root / "bin" / tool
            binary.write_text(f"#!/bin/sh\nbase64 {flag}\n")
            binary.chmod(0o755)
        busybox = self.root / "bin/busybox"
        busybox.write_text('#!/bin/sh\nexec "$@"\n')
        busybox.chmod(0o755)
        self.source = self.home / "yaml_bak/demo.yaml"
        self.runtime = self.home / "yaml_use/demo.yaml"
        self.source.write_text(SOURCE)
        self.rules = self.home / "rule_custom/demo_custom_rule.yaml"
        self.api = build_opener(ProxyHandler({}))

    def script(self, script, *args, **env):
        result = subprocess.run(["bash", str(self.scripts / script), "123", *args], env=self.env | env,
                                text=True, capture_output=True, timeout=40)
        return result.stdout.strip(), result.returncode

    def edit(self, tag, value):
        encoded = base64.b64encode(quote(value).encode()).decode() or " "
        return self.script("clash_yamlfilechange.sh", merlinclash_yamledit_tag=tag,
                           merlinclash_yamledit_content_count="1", merlinclash_yamledit_content_0=encoded)[0]

    def get_rules(self):
        request = Request(f"http://127.0.0.1:{self.port}/rules",
                          headers={"Authorization": f"Bearer {SECRET}"})
        with self.api.open(request, timeout=2) as response:
            return json.load(response)["rules"]

    def start(self):
        self.assertEqual(self.script("clash_config.sh", "reload")[0], "result=saved")
        proc = subprocess.Popen([self.core, "-d", str(self.home), "-f", str(self.runtime)],
                                stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
        self.addCleanup(proc.wait, 5)
        self.addCleanup(proc.terminate)
        for _ in range(100):
            try:
                self.get_rules()
                break
            except OSError:
                time.sleep(.05)
        else:
            self.fail("本机测试核心未就绪")
        (self.root / "running").touch()
        return proc

    def smart_fixture(self, mode="closed"):
        self.env.update(merlinclash_ipt_tproxy_type=mode, merlinclash_nokpacl_method="2",
                        merlinclash_nokpacl_default_mode="1", merlinclash_nokpacl_default_port="all",
                        merlinclash_dns_fakeip_server="192.0.2.53", merlinclash_dns_dnshijack_sw="0")
        self.proc = self.start()
        (self.root / "merlinclash.active").write_text("demo")
        (self.root / "dnsmasq.d").mkdir()
        (self.root / "nat").write_text(
            "-N merlinclash\n-A PREROUTING -j FIRMWARE\n"
            "-A merlinclash -m set --match-set direct_list dst -j RETURN\n"
            "-A merlinclash -m comment --comment merlinclash_acl -p tcp -j merlinclash_NOR\n")
        (self.root / "mangle").write_text("-A QOSO0 -m comment --comment merlinclash_owned -j RETURN\n")
        if mode in ("tcp", "tcpudp"):
            with (self.root / "mangle").open("a") as rules:
                for proto in ("tcp", "udp") if mode == "tcpudp" else ("tcp",):
                    rules.write(f"-A merlinclash_PREROUTING -m comment --comment merlinclash_acl -p {proto} -j merlinclash\n")
        hot = self.scripts / "clash_hot.sh"
        hot.write_text(hot.read_text().replace("/jffs/configs/dnsmasq.d", str(self.root/"dnsmasq.d")))
        config = self.scripts / "clash_config.sh"
        config.write_text(config.read_text().replace("# 固件的 init.d 入口", """
mc_core_ready() { return 0; }
ipv6_mode() { echo false; }
get_ports() { mc_dns_port=1053; dnsplan=rh; dnshijacksel=$merlinclash_dns_dnshijack_sw; }
lsmod() { echo ip_set_hash_mac; }
iptables() { cat "$ROOT/$2"; }
iptables-restore() {
    test "$1" = -n || return 1
    cat > "$ROOT/batch"
    table=$(head -n 1 "$ROOT/batch" | cut -c2-)
    cat "$ROOT/batch" >> "$ROOT/commits"
    test "$FAIL_TABLE" != "$table" || return 1
    # 模拟成功提交后的规则回读，允许单独注入空链故障
    awk 'NR==FNR {if($1=="-D") {$1="-A"; removed[$0]++}; next}
        removed[$0]>0 {removed[$0]--; next} {print}' "$ROOT/batch" "$ROOT/$table" > "$ROOT/rest"
    mv "$ROOT/rest" "$ROOT/$table"
    if [ "$DROP_TABLE" = "$table" ] && [ ! -e "$ROOT/dropped" ]; then
        touch "$ROOT/dropped"
    else
        awk '/^-A / {print}
            /^-I / {
                sub(/^-I /,"-A ")
                if ($3 ~ /^[0-9]+$/) {sub(/^(-A [^ ]+) [0-9]+ /,"-A " $2 " "); print}
                else inserted[++n]=$0
            }
            END {for (i=n;i>0;i--) print inserted[i]}' "$ROOT/batch" >> "$ROOT/$table"
    fi
}
if [ "$2" = snapshot ]; then mc_snapshot "$MC_LIVE"; exit $?; fi
# 固件的 init.d 入口"""))
        # 文件编辑脚本也调用 ipset 和 dnsmasq，均定向到测试目录
        with (self.scripts/"base.sh").open("a") as base:
            base.write("""
ipset() {
    echo "$*" >> "$ROOT/ipset"
    if [ "$2" = restore ]; then cat >> "$ROOT/ipset"; fi
}
service() {
    echo "$*" >> "$ROOT/service"
    if [ -f "$ROOT/reject" ]; then rm "$ROOT/reject"; return 1; fi
}
""")
        self.assertEqual(self.script("clash_config.sh", "snapshot")[1], 0)

    def test_smart_reloads_saved_yaml_and_rejects_invalid_edits(self):
        self.source.with_suffix(".local").write_text("local")
        self.source.write_text(f"external-controller: 127.0.0.1:{self.port}\n" + SOURCE)
        self.smart_fixture()
        original = self.source.read_bytes()
        # 只更改内存中的规则，验证磁盘内容未变化时仍真正重新加载
        payload = self.runtime.read_text().replace("MATCH,DIRECT", "MATCH,REJECT")
        request = Request(f"http://127.0.0.1:{self.port}/configs?force=true", method="PUT",
                          data=json.dumps({"payload": payload}).encode(),
                          headers={"Authorization": f"Bearer {SECRET}", "Content-Type": "application/json"})
        with self.api.open(request, timeout=3) as response:
            self.assertEqual(response.status, 204)
        self.assertEqual(self.get_rules()[0]["proxy"], "REJECT")
        self.assertEqual(self.script("clash_config.sh", "smart")[0], "result=reloaded")
        self.assertEqual(self.get_rules()[0]["proxy"], "DIRECT")
        self.assertEqual(self.source.read_bytes(), original)
        self.source.write_bytes(original.replace(b"MATCH,DIRECT", b"MATCH,REJECT"))
        self.assertEqual(self.script("clash_config.sh", "smart")[0], "result=reloaded")
        self.assertEqual(self.get_rules()[0]["proxy"], "REJECT")
        previous = self.runtime.read_bytes()
        self.source.write_bytes(original.replace(b"MATCH,DIRECT", b"MATCH,missing-group"))
        self.assertEqual(self.script("clash_config.sh", "smart")[0], "result=failed")
        self.assertEqual(self.get_rules()[0]["proxy"], "REJECT")
        self.assertEqual(self.runtime.read_bytes(), previous)
        self.assertIsNone(self.proc.poll())
        self.assertFalse((self.root / "commits").exists())

    def test_smart_validates_stopped_profile_without_starting(self):
        self.env["merlinclash_enable"] = "0"
        self.assertEqual(self.script("clash_config.sh", "smart")[0], "result=saved")
        previous = self.runtime.read_bytes()
        self.source.write_text("rules: [")
        self.assertEqual(self.script("clash_config.sh", "smart")[0], "result=failed")
        self.assertEqual(self.runtime.read_bytes(), previous)
        self.assertFalse((self.root / "running").exists())
        self.assertFalse((self.root / "firewall").exists())

    def test_smart_dns_and_acl(self):
        self.smart_fixture()
        self.assertEqual(self.script("clash_config.sh", "smart")[0], "result=reloaded")
        self.assertFalse((self.root / "commits").exists())
        self.env.update(merlinclash_nokpacl_ip_1="192.0.2.11", merlinclash_nokpacl_mode_1="1",
                        merlinclash_nokpacl_port_1="80,443,6000:6100", merlinclash_dns_dnshijack_sw="1")
        self.assertEqual(self.script("clash_config.sh", "smart")[0], "result=network_applied")
        batch = (self.root / "commits").read_text()
        self.assertIn("-D merlinclash -m comment --comment merlinclash_acl", batch)
        self.assertIn("192.0.2.11/32", batch)
        self.assertIn("80,443,6000:6100", batch)
        self.assertIn("--dport 53 -m comment --comment merlinclash_owned -j REDIRECT", batch)
        self.assertNotIn("FIRMWARE", batch)
        self.assertNotIn("direct_list", batch)
        self.assertNotIn("lan_mac", batch)
        self.assertNotIn("-F ", batch)
        self.assertIsNone(self.proc.poll())
        self.assertEqual(self.script("clash_config.sh", "smart")[0], "result=reloaded")
        self.assertEqual(self.script("clash_config.sh", "smart", merlinclash_ipt_ipv6_sw="1")[0], "result=restart")
        self.assertEqual(self.script("clash_config.sh", "smart", merlinclash_nokpacl_port_1="99999")[0], "result=invalid_acl")
        self.assertEqual((self.root / "commits").read_text(), batch)

    def test_legacy_acl_never_appends_hot_rules(self):
        self.smart_fixture("tcpudp")
        live = self.root / "merlinclash.live"
        lines = live.read_text().splitlines()
        lines[4] = "1"
        live.write_text("\n".join(lines) + "\n")
        self.assertEqual(self.script("clash_config.sh", "smart")[0], "result=reloaded")
        self.assertEqual(self.script("clash_config.sh", "smart", merlinclash_dns_dnshijack_sw="1")[0], "result=restart")
        self.assertFalse((self.root / "commits").exists())
        self.assertIsNone(self.proc.poll())

    def test_hot_readback_rejects_empty_forwarding_chain(self):
        self.smart_fixture("tcpudp")
        previous_rules = (self.root / "mangle").read_text()
        before = (self.root / "merlinclash.live").read_bytes()
        result = self.script("clash_config.sh", "smart", merlinclash_dns_dnshijack_sw="1", DROP_TABLE="mangle")
        self.assertEqual(result[0], "result=apply_failed")
        self.assertEqual((self.root / "merlinclash.live").read_bytes(), before)
        self.assertEqual((self.root / "mangle").read_text(), previous_rules)
        self.assertIsNone(self.proc.poll())

    def test_hot_dns_round_trip_and_missing_nat_rollback(self):
        self.smart_fixture("tcpudp")
        before = (self.root / "merlinclash.live").read_bytes()
        nat = self.root / "nat"
        original = nat.read_text()
        result = self.script("clash_config.sh", "smart", merlinclash_dns_dnshijack_sw="1", DROP_TABLE="nat")
        self.assertEqual(result[0], "result=apply_failed")
        self.assertEqual(before, (self.root / "merlinclash.live").read_bytes())
        self.assertEqual(nat.read_text(), original)
        self.assertIsNone(self.proc.poll())
        for enable in ("1", "0", "1"):
            result = self.script("clash_config.sh", "smart", merlinclash_dns_dnshijack_sw=enable)
            self.assertEqual(result[0], "result=network_applied")
            self.assertEqual(nat.read_text().count("merlinclash_owned"), 4 * int(enable))
            self.assertIn("-A PREROUTING -j FIRMWARE", nat.read_text())
            self.assertIsNone(self.proc.poll())

    def test_missing_comment_preserves_live_before_start(self):
        self.smart_fixture("tcpudp")
        current = self.runtime.read_bytes()
        live = (self.root / "merlinclash.live").read_bytes()
        (self.root / "ip_tables_matches").write_text("udp\n")
        config = self.scripts / "clash_config.sh"
        config.write_text(config.read_text().replace("# 固件的 init.d 入口", """
clean_ipset() { touch "$ROOT/mutated"; exit 55; }
kill_process() { touch "$ROOT/mutated"; exit 55; }
restart_dnsmasq() { touch "$ROOT/mutated"; exit 55; }
# 固件的 init.d 入口"""))
        result = self.script("clash_config.sh", "restart", merlinclash_dns_dnshijack_sw="1")
        self.assertEqual(result[1], 1)
        self.assertIn("固件未注册 comment", (self.upload / "merlinclash_log.txt").read_text())
        self.assertFalse((self.root / "mutated").exists())
        self.assertEqual(self.runtime.read_bytes(), current)
        self.assertEqual((self.root / "merlinclash.live").read_bytes(), live)
        self.assertIsNone(self.proc.poll())

    def test_smart_combined_rollback(self):
        self.smart_fixture("tcpudp")
        previous = self.runtime.read_bytes()
        self.source.write_text("proxies: []\nrules: ['DOMAIN,example.org,REJECT','MATCH,DIRECT']\n")
        self.env.update(merlinclash_nokpacl_ip_2="192.0.2.8", merlinclash_nokpacl_mode_2="0",
                        merlinclash_nokpacl_port_2="all")
        self.assertEqual(self.script("clash_config.sh", "smart", FAIL_TABLE="mangle")[0], "result=apply_failed")
        self.assertEqual(self.runtime.read_bytes(), previous)
        self.assertEqual(self.get_rules()[0]["type"], "Match")
        self.assertIn("-I merlinclash 2 ", (self.root / "commits").read_text())
        self.assertEqual((self.root / "ipset").read_text().count("swap mch_lan_ip_blacklist "), 2)
        self.assertEqual(self.script("clash_config.sh", "smart")[0], "result=combined")
        self.assertEqual(self.get_rules()[0]["payload"], "example.org")
        self.assertIsNone(self.proc.poll())

    def test_hot_forced_lists(self):
        self.smart_fixture()
        self.assertEqual(self.edit("iptblack", "192.0.2.4\n2001:db8::1"), "result=sets_applied")
        self.assertFalse((self.root / "service").exists())
        self.assertIn("add mch_ipset_proxyarround6 2001:db8::1", (self.root / "ipset").read_text())
        self.assertEqual(self.edit("iptwhite", "test.example"), "result=sets_applied")
        link = self.root / "dnsmasq.d/ipsetproxy.conf"
        previous = link.read_text()
        self.assertIn("ipset=/.test.example/ipset_proxy,ipset_proxy6", previous)
        self.assertEqual(self.edit("iptwhite", "test.example\n192.0.2.1"), "result=sets_applied")
        self.assertEqual((self.root / "service").read_text().count("restart_dnsmasq"), 1)
        (self.root / "reject").touch()
        self.assertEqual(self.edit("iptwhite", "changed.example"), "result=failed")
        self.assertEqual(link.read_text(), previous)
        self.assertEqual((self.home / "yaml_basic/ipsetproxy.yaml").read_text(), "test.example\n192.0.2.1")
        self.assertEqual(self.edit("iptwhite", ""), "result=sets_applied")
        self.assertEqual(link.read_text(), "")
        self.assertIsNone(self.proc.poll())

    def traffic(self, action, **fields):
        data = base64.urlsafe_b64encode(json.dumps(fields).encode()).decode().rstrip("=")
        output, code = self.script("clash_traffic.sh", action, data)
        self.assertEqual(code, 0, output)
        encoded = output.removeprefix("result=")
        self.assertLessEqual(len(encoded), 1792)
        return json.loads(base64.b64decode(encoded))

    def start_traffic(self, count=2):
        with socket.socket() as port:
            port.bind(("127.0.0.1", 0))
            mixed = port.getsockname()[1]
        self.source.with_suffix(".local").write_text("local")
        self.source.write_text(f"""external-controller: 127.0.0.1:{self.port}
mixed-port: {mixed}
mode: rule
hosts:
  demo.test: 127.0.0.1
proxy-groups:
  - name: 测试策略
    type: select
    proxies: [DIRECT]
rules:
  - MATCH,DIRECT
""")
        proc = self.start()
        (self.root / "merlinclash.active").write_text("demo")
        server = socket.socket()
        self.addCleanup(server.close)
        server.bind(("127.0.0.1", 0))
        server.listen()
        server.settimeout(3)
        for _ in range(count):
            client = socket.create_connection(("127.0.0.1", mixed), timeout=3)
            self.addCleanup(client.close)
            host = "demo.test:" + str(server.getsockname()[1])
            client.sendall(f"CONNECT {host} HTTP/1.1\r\nHost: {host}\r\n\r\n".encode())
            self.assertIn(b"200", client.recv(1024))
            client.sendall(b"hello")
            peer, _ = server.accept()
            self.addCleanup(peer.close)
        return proc

    def test_connectivity_uses_real_rules(self):
        from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
        import threading

        hits = []

        class Handler(BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"

            def log_message(self, *args):
                pass

            def do_HEAD(self):
                hits.append(self.path)
                time.sleep(.025)
                self.send_response(204)
                self.end_headers()

            do_GET = do_HEAD

        http = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.addCleanup(http.server_close)
        self.addCleanup(http.shutdown)
        threading.Thread(target=http.serve_forever, daemon=True).start()
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            mixed = sock.getsockname()[1]
        self.source.with_suffix(".local").write_text("local")
        self.source.write_text(f"""external-controller: 127.0.0.1:{self.port}
mixed-port: {mixed}
mode: rule
hosts:
  probe.test: 127.0.0.1
proxy-groups:
  - name: 示例出口
    type: select
    proxies: [DIRECT]
    url: http://probe.test:{http.server_port}/ping?key=private
rules:
  - DOMAIN,probe.test,示例出口
  - MATCH,REJECT
""")
        proc = self.start()
        (self.root / "merlinclash.active").write_text("demo")
        def rule_targets():
            return [(r["type"], r["payload"], r["proxy"]) for r in self.get_rules()]

        original = self.source.read_bytes(), self.runtime.read_bytes(), rule_targets()
        plan = self.traffic("probe_plan")
        self.assertNotIn("private", str(plan))
        self.assertIn("skip", plan["rows"][1])
        self.assertIn("error", self.traffic("probe", ID="old"))
        self.assertFalse(hits)
        rows = self.traffic("probe", ID=plan["id"])["rows"]
        self.assertGreater(rows[0].get("delay", 0), 0, rows)
        self.assertGreater(rows[2].get("delay", 0), 0, rows)
        self.assertIn("示例出口", rows[2].get("path", ""), rows)
        self.assertEqual(hits, ["/ping?key=private"] * 2)
        self.assertEqual(original, (self.source.read_bytes(), self.runtime.read_bytes(), rule_targets()))
        self.assertIsNone(proc.poll())

    def test_status_poll_and_log_retention(self):
        with (self.scripts / "base.sh").open("a") as base:
            base.write('perpls() { :; }\nyq() { touch "$ROOT/yq-called"; command yq "$@"; }\n')
        self.runtime.parent.mkdir()
        self.runtime.write_text('external-controller: "127.0.0.1:9090"\nsecret: "a@b"\n')
        out, rc = self.script("clash_status.sh", "running")
        self.assertEqual((rc, len(out.split("@"))), (0, 3))
        self.assertFalse((self.root / "yq-called").exists())
        out, rc = self.script("clash_status.sh", "init")
        self.assertEqual(out.split("@")[2:5], ["127.0.0.1:9090", "9090", "a%40b"])
        log = self.upload / "merlinclash_log.txt"
        lines = [f"event {i}\n" for i in range(550)]
        log.write_text("".join(lines))
        lock = self.root / "merlinclash.apply"
        lock.mkdir()
        self.script("clash_logautodel.sh")
        self.assertEqual(log.read_text(), "".join(lines))
        lock.rmdir()
        self.script("clash_logautodel.sh")
        self.assertEqual(log.read_text(), "".join(lines[-500:]))

    def test_export_cleanup_and_upload_isolation(self):
        import tarfile
        with (self.scripts / "base.sh").open("a") as base:
            base.write('sleep() { command sleep 1; }\n')
        upload = self.upload / "mc_backup.tar.gz"
        upload.write_bytes(b"restore")
        self.runtime.parent.mkdir()
        self.runtime.write_text(SOURCE)
        (self.root / "clash_run.log").write_text("event\n")
        files = []
        for script, action, name in [
            ("clash_backup.sh", "backup", "mc_backup.tar.gz"),
            ("clash_outputlog.sh", "export", "clash_run.log"),
            ("clash_downyamlsel.sh", "downyaml", "demo.yaml"),
        ]:
            out, rc = self.script(script, action, merlinclash_bak_yaml="1", merlinclash_set_yamlsel_edit="demo")
            self.assertEqual(rc, 0, out)
            self.assertRegex(out, "^result=mc-[0-9a-f]{32}-")
            file = self.upload / out.removeprefix("result=")
            self.assertTrue(file.name.endswith("-" + name))
            files.append(file)
            if action == "backup":
                with tarfile.open(file) as archive:
                    self.assertEqual(archive.extractfile("clash_backup/version").read(), b"1.0\n")
                    for folder in ("yaml_bak", "yaml_use"):
                        self.assertEqual(archive.extractfile(f"clash_backup/yaml/{folder}/demo.yaml").read(), SOURCE.encode())
            else:
                self.assertEqual(file.read_text(), SOURCE if action == "downyaml" else "event\n")
        self.assertFalse(list(self.root.glob("mc-backup.*")))
        for _ in range(40):
            if not any(f.exists() for f in files):
                break
            time.sleep(.05)
        self.assertFalse(any(f.exists() for f in files))
        self.assertEqual(upload.read_bytes(), b"restore")
        self.assertEqual(self.runtime.read_text(), SOURCE)
        self.assertEqual((self.root / "clash_run.log").read_text(), "event\n")

    def test_bypass_ipsets_follow_forwarding_mode(self):
        config = (self.scripts / "clash_config.sh").read_text()
        functions = config[config.index("mc_load_china_set()"):config.index("clean_ipset()")]
        (self.root / "res").mkdir()
        script = self.scripts / "ipsets.sh"
        script.write_text(functions + """
MC="$ROOT/merlinclash"
LOG_FILE="$ROOT/log"
echo_date() { :; }
mc_try_module() { :; }
get_wan0_cidr() { :; }
ipv6_mode() { echo true; }
ip() { :; }
ipset() {
    if [ "$2" = restore ]; then
        awk 'NR == 1 { print $2 } END {print NR-1}'
        [ "$FAIL" != 1 ]
    fi
}
creat_ipset
""")
        def expected(name, source):
            count = sum(line.strip().startswith("- ") for line in (self.home / "yaml_basic" / source).read_text().splitlines())
            return f"{name}\n{count}"

        v4 = expected("china_ip_route", "ChinaIP.yaml")
        v6 = expected("china_ip_route6", "ChinaIPv6.yaml")
        for enabled, ipv6, mode, output in [
            ("0", "1", "tcpudp", ""), ("1", "1", "closed", v4), ("1", "1", "udp", v4),
            ("1", "0", "tcp", v4), ("1", "1", "tcpudp", v4 + "\n" + v6),
        ]:
            self.assertEqual(self.script("ipsets.sh", cirswitch=enabled, ipv6switch=ipv6, tproxymode=mode), (output, 0))
        self.assertNotEqual(self.script("ipsets.sh", cirswitch="1", FAIL="1")[1], 0)

    def test_live_traffic(self):
        proc = self.start_traffic()
        original = self.source.read_bytes(), self.runtime.read_bytes()
        data = self.traffic("list", Filter="demo.test")
        self.assertEqual(data["count"], 2, data)
        item = data["items"][0]
        self.assertIn("DIRECT", item["Chain"])
        self.assertTrue(item["CanRoute"])
        self.assertEqual(self.traffic("list", Filter="missing.test")["count"], 0)
        self.assertEqual(self.traffic("groups")["items"], ["DIRECT", "测试策略"])
        args = dict(ID=item["ID"], Host="demo.test", Group="测试策略")
        self.assertIn("error", self.traffic("route", **(args | {"Group": "unknown"})))
        self.assertIn("error", self.traffic("route", **(args | {"Host": "other.test"})))
        self.assertEqual(self.traffic("route", **args), {"ok": True})
        self.assertEqual(self.get_rules()[0]["proxy"], "测试策略")
        active = self.traffic("list")["active"]
        self.assertEqual(active, {"Host": "demo.test", "Group": "测试策略"})
        self.assertEqual(self.traffic("restore", **active), {"ok": True})
        self.assertIsNone(self.traffic("list")["active"])
        self.assertEqual(self.get_rules()[0]["proxy"], "DIRECT")
        self.assertEqual(original, (self.source.read_bytes(), self.runtime.read_bytes()))
        self.assertIsNone(proc.poll())

    def test_full_snapshot_and_selected_disconnect(self):
        import gzip

        self.start_traffic(69)

        def snapshot():
            data = base64.urlsafe_b64encode(b'{"Gzip":true}').decode().rstrip("=")
            out, code = self.script("clash_traffic.sh", "snapshot", data)
            self.assertEqual(code, 0, out)
            kind, key, count, compressed = out.removeprefix("result=").split("|")
            self.assertEqual((kind, compressed), ("snapshot", "true"))
            path = self.root / ("merlinclash.active.traffic." + key)
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            parts = []
            for i in range(int(count)):
                result, code = self.script("clash_traffic.sh", "part", key, str(i))
                self.assertEqual(code, 0, result)
                parts.append(base64.b64decode(result.removeprefix("result="), validate=True))
            self.assertEqual(self.script("clash_traffic.sh", "release", key)[0], "result=ok")
            self.assertFalse(path.exists())
            return json.loads(gzip.decompress(b"".join(parts)))["items"]

        rows = snapshot()
        ids = {r["ID"] for r in rows}
        self.assertEqual(len(ids), 69)
        chosen = [r["ID"] for r in rows[:12]]
        self.assertEqual(self.traffic("close_selected", IDs=chosen), {"closed": 12, "failed": 0})
        self.assertEqual({r["ID"] for r in snapshot()}, ids - set(chosen))
        self.assertEqual(self.script("clash_traffic.sh", "part", "../active", "0")[0], "result=invalid")

    def test_disconnect_only_one(self):
        self.start_traffic()
        self.assertEqual(self.script("clash_traffic.sh", "close", "e30")[0], "result=failed")
        rows = self.traffic("list")["items"]
        self.assertEqual(len(rows), 2)
        self.assertTrue(self.traffic("close", ID=rows[0]["ID"])["ok"])
        for _ in range(20):
            current = self.traffic("list")["items"]
            if len(current) == 1:
                break
            time.sleep(.05)
        self.assertEqual([r["ID"] for r in current], [rows[1]["ID"]])

    def test_reload_and_reject(self):
        proc = self.start()
        rule = "DOMAIN,example.org,REJECT\nIP-CIDR,192.0.2.0/24,DIRECT\n"
        self.assertIn("result=reloaded", self.edit("acl", rule))
        self.assertEqual(self.get_rules()[0]["payload"], "example.org")
        self.assertIn("192.0.2.0/24,DIRECT,no-resolve", self.runtime.read_text())
        old = self.runtime.read_bytes()
        self.assertIn("result=failed", self.edit("acl", "DOMAIN,invalid.test,missing-policy\n"))
        self.assertEqual(self.rules.read_text(), rule)
        self.assertEqual(self.runtime.read_bytes(), old)
        self.assertEqual(self.get_rules()[0]["payload"], "example.org")
        self.assertIsNone(proc.poll())
        self.assertIn("result=reloaded", self.edit("acl", ""))
        self.assertEqual(self.get_rules()[0]["type"], "Match")

    def test_upload_and_rollback(self):
        self.env["merlinclash_ipt_closeproxy_sw"] = "1"
        (self.home / "yaml_bak/demo.local").write_text("local")
        prefix = f"external-controller: 127.0.0.1:{self.port}\n"
        self.source.write_text(prefix + SOURCE)
        self.start()
        def upload(text, name="demo.yaml"):
            text = prefix + text
            (self.upload / name).write_text(text)
            return self.script("clash_subscribe.sh", "upload", merlinclash_sub_upload_filename=name)[1]
        self.assertEqual(upload(SOURCE.replace("DIRECT", "REJECT")), 0)
        self.assertEqual(self.get_rules()[-1]["proxy"], "REJECT")
        old = self.source.read_bytes(), self.runtime.read_bytes()
        self.assertEqual(upload(SOURCE.replace("DIRECT", "Missing")), 1)
        self.assertEqual(upload("bad: ["), 1)
        self.assertEqual(upload(SOURCE, "other.yaml"), 0)
        self.assertEqual(old, (self.source.read_bytes(), self.runtime.read_bytes()))
        self.assertEqual(self.get_rules()[-1]["proxy"], "REJECT")

    def test_template_and_ports(self):
        self.start()
        header = self.home / "yaml_basic/head.yaml"
        old = header.read_text()
        self.assertIn("result=failed", self.edit("head", "key: ["))
        self.assertEqual(header.read_text(), old)
        self.assertIn("result=restart", self.edit("head", old.replace("redir-port: 0", "redir-port: 22131")))
        self.assertIn("redir-port: 0", self.runtime.read_text())
        self.assertIn("22131", header.read_text())

    def test_lock_and_ipsec(self):
        (self.root / "merlinclash.apply").mkdir()
        self.assertIn("result=busy", self.script("clash_config.sh", "reload")[0])
        self.assertTrue((self.root / "merlinclash.apply").exists())
        subprocess.run(["bash", "-c", """
. "$ROOT/scripts/clash_ipsec.sh"
ipsec_subnets=$(mc_ipsec_subnets)
dnshijacksel=1; lan_ipaddr=192.168.1.1; proxy_port=23457; tproxymode=udp
mc_ipsec_install && mc_ipsec_remove
"""], env=self.env | {"POOL1": "203.0.113.1>192.168.1.1>10.12.34>999.1.2", "POOL2": "172.20.0.0/24"}, check=True)
        log = (self.root / "firewall").read_text()
        self.assertIn("10.12.34.0/24", log)
        self.assertIn("172.20.0.0/24", log)
        self.assertNotIn("203.0.113", log)
        self.assertNotIn("999.1.2", log)
        self.assertIn("-m policy --dir in --pol ipsec", log)
        self.assertIn("-X MC_IPSEC_DNS", log)
        self.assertIn("--to-destination 192.168.1.1:53", log)

    def test_subscription_and_cron(self):
        from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
        from threading import Thread

        raw = (f"# 原始订阅\r\nexternal-controller: 127.0.0.1:{self.port}\r\n"
               "dns: {enable: false}\r\nproxies: []\r\n"
               "proxy-groups: [{name: Original, type: select, proxies: [DIRECT]}]\r\n"
               "rules:\r\n  - DOMAIN,original.test,Original\r\n  - MATCH,DIRECT\r\n")

        class Feed(BaseHTTPRequestHandler):
            body = raw

            def log_message(self, *args):
                pass

            def do_GET(self):
                self.send_response(200)
                self.end_headers()
                self.wfile.write(self.body.encode())

        server = ThreadingHTTPServer(("127.0.0.1", 0), Feed)
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        Thread(target=server.serve_forever, daemon=True).start()
        url = f"http://127.0.0.1:{server.server_port}/demo?key=(raw),a&value=b"
        self.env.update(merlinclash_sub_links=base64.b64encode(url.encode()).decode(),
                        merlinclash_sub_type="MCrule_Media", merlinclash_sub_rename="demo",
                        merlinclash_sub_updatecycle="86400")
        script = "clash_subscribe.sh"
        self.assertEqual(self.script(script, "subscribe")[1], 0)
        self.env.update(merlinclash_set_yamlsel_start="AP_demo", merlinclash_set_yamlsel_edit="AP_demo")
        self.runtime = self.home / "yaml_use/AP_demo.yaml"
        base = self.home / "yaml_bak/AP_demo"
        self.assertEqual(base.with_suffix(".yaml").read_bytes(), raw.encode())
        self.assertEqual(base.with_suffix(".local").read_text(), "original")
        self.assertEqual(base.with_suffix(".dlinks").read_text().strip(), "86400,AP_demo," + url)
        self.assertFalse((self.home / "yaml_bak/MM_demo.yaml").exists())
        self.start()
        self.assertEqual(self.get_rules()[0]["payload"], "original.test")
        self.assertEqual(self.get_rules()[0]["proxy"], "Original")
        self.assertEqual(self.edit("acl", "DOMAIN,local.test,REJECT"), "result=local_only")
        Feed.body = raw.replace("MATCH,DIRECT", "MATCH,REJECT")
        # 已有 AP 配置更新后也应迁移至原始模式
        base.with_suffix(".local").unlink()
        self.assertEqual(self.script(script, "cron")[1], 0)
        self.assertEqual(self.get_rules()[-1]["proxy"], "REJECT")
        self.assertEqual(self.get_rules()[0]["payload"], "original.test")
        self.assertEqual(base.with_suffix(".local").read_text(), "original")
        self.assertEqual(base.with_suffix(".yaml").read_bytes(), Feed.body.encode())
        Feed.body = raw.replace("original.test", "updated.test").replace("MATCH,DIRECT", "MATCH,REJECT")
        self.assertEqual(self.script(script, "update")[1], 0)
        self.assertEqual(self.get_rules()[0]["payload"], "updated.test")
        previous = base.with_suffix(".yaml").read_bytes()
        Feed.body = raw.replace("MATCH,DIRECT", "MATCH,Missing")
        self.assertEqual(self.script(script, "update")[1], 1)
        self.assertEqual(self.get_rules()[-1]["proxy"], "REJECT")
        self.assertEqual(base.with_suffix(".yaml").read_bytes(), previous)
        Feed.body = "proxies: []"
        self.assertEqual(self.script(script, "update")[1], 1)
        self.assertEqual(base.with_suffix(".yaml").read_bytes(), previous)
        self.assertNotIn(url, (self.upload / "merlinclash_log.txt").read_text())

    def test_simple_rule_and_unreachable_controller(self):
        self.start()
        args = {"merlinclash_acl_" + key + "_1": base64.b64encode(quote(value).encode()).decode()
                for key, value in [("type", "DOMAIN"), ("content", "example.org"), ("lianjie", "REJECT")]}
        self.assertIn("result=reloaded", self.script("clash_saveacls.sh", "save", **args)[0])
        self.assertEqual(self.get_rules()[0]["payload"], "example.org")
        old = self.runtime.read_bytes()
        curl = self.root / "bin/curl"
        curl.write_text("#!/bin/sh\nprintf 000\nexit 28\n")
        curl.chmod(0o755)
        self.assertIn("result=uncertain", self.edit("acl", "DOMAIN,another.test,DIRECT\n"))
        self.assertEqual(old, self.runtime.read_bytes())
        self.assertIn("example.org", self.rules.read_text())
        self.assertTrue(list(self.home.glob(".apply.*")))

    def test_disabled_and_invalid_subscription(self):
        self.assertIn("result=saved", self.edit("hosts", "hosts:\n  example.org: 192.0.2.2\n"))
        self.assertIn("192.0.2.2", self.runtime.read_text())
        old = self.runtime.read_bytes()
        self.assertIn("result=failed", self.edit("acl", "DOMAIN,error.test,Missing\n"))
        self.assertFalse(self.rules.exists())
        self.assertEqual(old, self.runtime.read_bytes())
        self.assertEqual(self.script("clash_subscribe.sh", "subscribe", merlinclash_sub_type="APrule",
                                     merlinclash_sub_links="")[1], 1)

    def test_subscription_rejects_merged_links_without_overwriting(self):
        original = self.home / "yaml_bak/MC_merged.yaml"
        original.write_text(SOURCE)
        for links in ("https://example.org/a|https://example.org/b", "vmess://example", "https://a\nhttps://b"):
            _, status = self.script("clash_subscribe.sh", "subscribe",
                                    merlinclash_sub_type="MCrule", merlinclash_sub_rename="merged",
                                    merlinclash_sub_links=base64.b64encode(links.encode()).decode())
            self.assertEqual(status, 1)
            self.assertFalse((self.home / "yaml_bak/AP_merged.yaml").exists())
            self.assertEqual(original.read_text(), SOURCE)

    def test_dns_sniffer_and_inactive_template(self):
        self.start()
        original = self.runtime.read_bytes()
        self.assertIn("result=template", self.edit("fakeip", "dns:\n  enhanced-mode: fake-ip\n"))
        self.assertEqual(original, self.runtime.read_bytes())
        self.assertIn("result=reloaded", self.edit("sniffer", "sniffer:\n  enable: false\n"))
        dns = "dns:\n  enable: false\n  enhanced-mode: redir-host\n  nameserver: [192.0.2.1]\n"
        self.assertIn("result=reloaded", self.edit("redirhost", dns))
        self.assertIn("192.0.2.1", self.runtime.read_text())

    def test_diagnostic_redaction(self):
        self.script("clash_proc_status.sh", POOL1="private-key>10.23.45>vpn-user",
                    merlinclash_enable="0", merlinclash_sub_links="secret-link")
        report = (self.upload / "clash_proc_status.txt").read_text()
        for field in ["10.23.45.0/24", "[DNS 与端口监听]", "[策略路由]", "[计划任务]"]:
            self.assertIn(field, report)
        for value in ["private-key", "vpn-user", "secret-link", SECRET]:
            self.assertNotIn(value, report)

    def test_one_pass_startup_ports(self):
        self.source.write_text("""external-controller: 127.0.0.1:9990
mixed-port: 7890
routing-mark: 0x200
listeners:
  - {type: redir, name: merlinclash-redir, port: 12345}
tproxy-port: 23458
base: &d {enable: true, listen: '[::]:1053', enhanced-mode: fake-ip}
dns: {<<: *d, fake-ip-range6: 'fc00::/18'}
""")
        def ports():
            return subprocess.check_output([self.helper, "ports", self.source], text=True).split()

        self.assertEqual(ports(), ["null", "null", "7890", "12345", "23458", "9990",
                                   "512", "fi", "[::]:1053", "fc00::/18"])
        self.source.write_text("external-controller: 127.0.0.1:9991\ndns: {enable: false, listen: ':1053'}\n")
        self.assertEqual(ports()[-5:], ["9991", "256", "rh", "-", "-"])

    def test_startup_failures_preserve_or_release_network(self):
        # 使用真实配置组装和 Mihomo 预检，固件操作只写入临时事件记录
        config = self.scripts / "clash_config.sh"
        body = r"""
event() { echo "$1" >> "$ROOT/events"; }
kill_process() { event kill; }
flush_nat() { event flush; }
kill_cron_job() { :; }
clean_ipset() { :; }
set_sys() { :; }
creat_ipset() { :; }
check_core() { :; }
write_update_yaml_cron() { :; }
write_clash_restart_cron_job() { :; }
start_clash() { clash_process_started=1; event core; }
restart_dnsmasq() {
    event dns-$clash_process_started
    [ "$FAIL_AT" != "dns-$clash_process_started" ]
}
iptables() { echo ready; }
apply_nat_rules() { event firewall; }
mc_forwarding_ready() { event verify; [ "$FAIL_AT" != firewall ]; }
mc_core_ready() {
    ready_count=$((ready_count+1))
    event check-$ready_count
    [ "$FAIL_AT" != check-$ready_count ]
}
"""
        config.write_text(config.read_text().replace("# 固件的 init.d 入口", body + "\n# 固件的 init.d 入口"))
        (self.scripts / "clash_saveacls.sh").write_text("exit 0\n")
        (self.scripts / "clash_mcp.sh").write_text('echo mcp >> "$ROOT/events"\nexit 1\n')
        self.source.with_suffix(".local").write_text("local")
        self.source.write_text(f"external-controller: 127.0.0.1:{self.port}\n" + SOURCE)
        self.runtime.parent.mkdir(exist_ok=True)
        events = self.root / "events"
        for fail_at in ("dns-0", "firewall", "check-1", "dns-1", "check-2", "check-3", "none"):
            with self.subTest(fail_at=fail_at):
                self.runtime.write_text("previous")
                events.write_text("")
                log = self.upload / "merlinclash_log.txt"
                log.write_text("")
                _, rc = self.script("clash_config.sh", "restart", FAIL_AT=fail_at,
                                    merlinclash_ipt_tproxy_type="tcpudp", merlinclash_mcp_mode="read")
                trace = events.read_text().splitlines()
                report = log.read_text()
                self.assertIn("Mihomo 完整预检", report)
                if fail_at == "none":
                    self.assertEqual(rc, 0, report)
                    self.assertLess(trace.index("verify"), trace.index("dns-1"))
                    self.assertLess(trace.index("dns-1"), trace.index("mcp"))
                    self.assertIn("MCP 网关启动失败", report)
                    self.assertRegex(report, r"网络就绪 \d+ ms，启动总计 \d+ ms")
                    self.assertIn("开启MerlinClash成功", report)
                    continue
                self.assertNotEqual(rc, 0, report)
                self.assertNotIn("开启MerlinClash成功", report)
                self.assertEqual(self.runtime.read_text(), "previous")
                if fail_at == "dns-0":
                    self.assertNotIn("kill", trace)
                    self.assertNotIn("flush", trace)
                else:
                    self.assertEqual(trace[-3:], ["dns-0", "kill", "flush"])
                if fail_at in ("firewall", "check-1"):
                    self.assertNotIn("dns-1", trace)

    def test_all_listeners_belong_to_one_core(self):
        for pid, socket_id in [("100", "3400"), ("101", "3401")]:
            proc = self.root / "proc" / pid
            (proc / "net").mkdir(parents=True)
            (proc / "fd").mkdir()
            (proc / "fd/5").symlink_to(f"socket:[{socket_id}]")
            (proc / "net/tcp").write_text("0: 00000000:2706 00000000:0000 0A 0 0 0 0 0 3400\n")
            (proc / "net/tcp6").write_text("1: 00000000:1ED4 00000000:0000 0A 0 0 0 0 0 3400\n")
            (proc / "net/udp").write_text("0: 00000000:1ED4 00000000:0000 07 0 0 0 0 0 3401\n")
        network = self.scripts / "clash_network.sh"
        network.write_text(network.read_text().replace("/proc/", str(self.root) + "/proc/"))
        subprocess.run(["bash", "-c", """
. "$ROOT/scripts/clash_network.sh"
pidof() { echo 100 101; }
ecport=9990
tproxy_port=7892
tproxymode=tcpudp
if mc_core_ready; then exit 1; fi
ln -s 'socket:[3401]' "$ROOT/proc/100/fd/6"
mc_core_ready || exit 2
mc_dns_port=1053
! mc_core_ready
"""], env=self.env, check=True)

    def test_preflight_failure_preserves_running_profile(self):
        self.start()
        previous = self.runtime.read_bytes()
        self.source.write_text("invalid: [")
        (self.root / "merlinclash.active").write_text("demo")
        config = self.scripts / "clash_config.sh"
        body = config.read_text().split("# 固件的 init.d 入口")[0]
        config.write_text(body + """
clean_ipset() { echo touched; exit 2; }
kill_process() { echo touched; exit 2; }
mc_begin || exit 3
apply_mc
""")
        output, code = self.script("clash_config.sh")
        self.assertEqual(code, 1)
        self.assertNotIn("touched", output)
        self.assertEqual(previous, self.runtime.read_bytes())
        self.assertEqual(self.get_rules()[0]["type"], "Match")

    def test_local_source_preserved_and_editor_conflict(self):
        raw = (f"# 个人配置\nexternal-controller: 127.0.0.1:{self.port}\n"
               "allow-lan: false\nlog-level: info\nipv6: true\nport: 7888\n"
               "redir-port: 7891\nsniffer: {enable: false}\n"
               "dns: {enable: true, listen: '127.0.0.1:1053', enhanced-mode: fake-ip, nameserver: [127.0.0.1]}\n"
               "tun: {enable: true, auto-route: true}\n"
               "hosts: {test.example: 192.0.2.1}\n"
               "base: &pick {type: select, proxies: [DIRECT]}\n"
               "proxy-groups: [{name: Choice, <<: *pick}]\n"
               "proxies: []\nrules: [\"MATCH,Choice\"]\n").replace("\n","\r\n").encode()
        (self.upload / "demo.yml").write_bytes(raw)
        _,code = self.script("clash_subscribe.sh", "upload", merlinclash_sub_upload_filename="demo.yml")
        self.assertEqual(code,0)
        self.assertEqual(self.source.read_bytes(),raw)
        runtime = json.loads(subprocess.check_output(["yq","-o=json",".",self.runtime]))
        self.assertFalse(runtime["allow-lan"])
        self.assertEqual(runtime["port"],7888)
        self.assertEqual(runtime["listeners"][0]["port"],7891)
        self.assertEqual(runtime["dns"]["listen"],"127.0.0.1:1053")
        self.assertEqual(runtime["log-level"],"info")
        self.assertFalse(runtime["tun"]["enable"])
        self.assertFalse(runtime["sniffer"]["enable"])
        self.assertEqual(runtime["hosts"],{"test.example":"192.0.2.1"})
        self.assertEqual(runtime["proxy-groups"][0]["proxies"],["DIRECT"])
        self.assertEqual(self.edit("acl","DOMAIN,x.test,REJECT"),"result=local_only")
        self.assertNotIn("x.test",self.runtime.read_text())
        editor = "clash_editor.sh"
        status = self.script(editor,"info","demo","source")[0]
        revision = status.split("|")[1]
        part = self.script(editor,"read","demo","source","0")[0].split("|")[1]
        self.assertEqual(base64.b64decode(part),raw)
        tmp = self.upload / "mcedit-abcd.txt"
        tmp.write_bytes(raw)
        result = self.script(editor,"save","demo","source","abcd",revision,"rules")[0]
        self.assertEqual(result,"result=saved")
        self.assertIn("x.test",self.runtime.read_text())
        tmp.write_text("bad")
        self.assertEqual(self.script(editor,"save","demo","source","abcd",revision,"local")[0],"result=stale")
        self.assertEqual(self.source.read_bytes(),raw)
        self.assertFalse(tmp.exists())

    def test_section_edit_validates_whole_config_and_rejects_stale(self):
        prefix = b"# preserved\r\nproxies: []\r\n"
        suffix = "# 其他设置\r\nhosts: {}\r\n".encode()
        self.source.write_bytes(prefix + b"rules:\r\n  - MATCH,DIRECT\r\n" + suffix)
        self.source.with_suffix(".local").write_text("local")
        editor = "clash_editor.sh"
        revision = self.script(editor, "info", "demo", "source")[0].split("|")[1]
        index = self.script(editor, "sections", "demo", "source")[0]
        self.assertIn(f"|rules:{len(prefix)}:", index)
        upload = self.upload / "mcedit-cafe.txt"
        args = (editor, "section", "demo", "source", "cafe", revision, "local", "rules")
        original = self.source.read_bytes()
        upload.write_bytes(b"rules: []\nport: 12345\n")
        self.assertEqual(self.script(*args)[0], "result=invalid_section")
        self.assertEqual(self.source.read_bytes(), original)
        upload.write_bytes(b"rules: ['MATCH,MissingGroup']\r\n")
        self.assertNotEqual(self.script(*args)[0], "result=saved")
        self.assertEqual(self.source.read_bytes(), original)
        upload.write_bytes(b"rules: ['MATCH,REJECT']")
        self.assertEqual(self.script(*args)[0], "result=saved")
        changed = prefix + b"rules: ['MATCH,REJECT']\r\n" + suffix
        self.assertEqual(self.source.read_bytes(), changed)
        upload.write_bytes(b"rules: ['MATCH,DIRECT']")
        self.assertEqual(self.script(*args)[0], "result=stale")
        self.assertEqual(self.source.read_bytes(), changed)
        self.assertFalse(upload.exists())

    def test_manual_release_check_only_uses_official_stable(self):
        with (self.scripts / "base.sh").open("a") as f:
            f.write("""
curl() {
    echo "$*" >> "$ROOT/requests"
    [ -n "$RELEASE" ] || return 1
    printf '%s' "$RELEASE"
}
""")
        self.assertFalse((self.root / "requests").exists())
        for payload in ("", "not json", '{"draft":false,"prerelease":true,"tag_name":"v9.0.0"}'):
            self.assertEqual(self.script("clash_maintenance.sh", "release", RELEASE=payload)[0], "result=unavailable")
        reply = self.script("clash_maintenance.sh", "release",
                            RELEASE='{"draft":false,"prerelease":false,"tag_name":"v1.20.10"}')[0]
        self.assertRegex(reply, r"^result=version\|\d+\.\d+\.\d+\|1\.20\.10$")
        for request in (self.root / "requests").read_text().splitlines():
            self.assertTrue(request.endswith("https://api.github.com/repos/MetaCubeX/mihomo/releases/latest"))
            self.assertNotIn(SECRET, request)
        self.assertFalse((self.root / "firewall").exists())

    def test_editor_multibyte_chunks(self):
        # 让汉字跨过分片边界，并覆盖原先 12 KB 分片的边界
        data = b"#" + b"x" * 1342 + "中文\r\n".encode() + b"# sample\r\n" * 1540
        self.runtime.parent.mkdir(exist_ok=True)
        for kind, path in [("source", self.source), ("runtime", self.runtime)]:
            path.write_bytes(data)
            result = bytearray()
            for index in range((len(data) + 1343) // 1344):
                response, code = self.script("clash_editor.sh", "read", "demo", kind, str(index))
                self.assertEqual(code, 0)
                self.assertLess(len(response), 2048)
                self.assertTrue(response.startswith("result=data|"))
                result.extend(base64.b64decode(response.split("|")[1], validate=True))
            self.assertEqual(result, data)
            self.assertEqual(self.script("clash_editor.sh", "read", "demo", kind, "999")[0], "result=failed")

    def test_nodes_are_independent(self):
        text = "proxies: []\nproxy-groups: [{name: Main, type: select, proxies: [DIRECT]}]\nrules: ['MATCH,Main']\n"
        self.source.write_text(text)
        self.start()
        editor = "clash_editor.sh"
        def save(content):
            rev = self.script(editor,"info","demo","nodes")[0].split("|")[1]
            (self.upload / "mcedit-cafe.txt").write_text(content)
            return self.script(editor,"save","demo","nodes","cafe",rev,"managed")[0]
        nodes = "proxies: [{name: office, type: socks5, server: 192.0.2.10, port: 1080}]\ngroups: [Main]\n"
        self.assertEqual(save(nodes),"result=reloaded")
        self.assertIn("office",self.runtime.read_text())
        self.assertEqual(save(nodes.replace("Main","missing")),"result=failed")
        self.assertEqual((self.home / "yaml_bak/demo.nodes").read_text(),nodes)
        self.assertEqual(save(""),"result=reloaded")
        self.assertNotIn("office",self.runtime.read_text())
        self.assertEqual(self.source.read_text(),text)

    def test_stock_templates_without_geo(self):
        shutil.copyfile(PACKAGE / "yaml_basic/head.yaml", self.home / "yaml_basic/head.yaml")
        shutil.copyfile(PACKAGE / "yaml_dns/redirhost.yaml", self.home / "yaml_dns/redirhost.yaml")
        for mode in ("rh", "fi"):
            with self.subTest(mode=mode):
                result, _ = self.script("clash_config.sh", "reload", merlinclash_dns_type=mode)
                self.assertEqual(result, "result=saved")
                self.assertNotRegex(self.runtime.read_text().lower(), r"geosite:|geox-url|geodata-mode")
                self.assertFalse(list(self.home.glob("*.dat")))
                self.assertFalse(list(self.home.glob("*.mmdb")))

    def test_optional_geo_is_not_managed(self):
        geo = self.home / "GeoSite.dat"
        geo.write_bytes(b"not used")
        self.env.update(merlinclash_set_geoip_type="full", merlinclash_set_geosite_type="full")
        self.assertEqual(self.script("clash_config.sh", "reload")[0], "result=saved")
        self.assertNotIn("geox-url", self.runtime.read_text())
        self.assertNotIn("geodata-mode", self.runtime.read_text())
        self.assertEqual(geo.read_bytes(), b"not used")
        self.assertFalse((self.home / "GeoIP.dat").exists())
        self.source.with_suffix(".local").write_text("local")
        self.source.write_text("geodata-mode: true\ngeox-url:\n  geoip: https://example.invalid/custom.dat\n" + SOURCE)
        original = self.source.read_bytes()
        self.assertEqual(self.script("clash_config.sh", "reload")[0], "result=saved")
        self.assertIn("https://example.invalid/custom.dat", self.runtime.read_text())
        self.assertEqual(original, self.source.read_bytes())
        self.source.write_text("bad: [")
        self.assertEqual(self.script("clash_config.sh", "reload")[0], "result=failed")
        self.assertEqual(geo.read_bytes(), b"not used")

    def test_diagnose_process_without_marker(self):
        self.start_traffic()
        marker = self.root / "merlinclash.active"
        marker.unlink()
        proc = self.root / "proc/42"
        proc.mkdir(parents=True)
        (proc / "cmdline").write_bytes(b"clash\0-d\0fixture\0-f\0" + os.fsencode(self.runtime) + b"\0")
        profile = self.scripts / "clash_profile.sh"
        profile.write_text(profile.read_text().replace("/proc/", str(self.root / "proc") + "/"))
        with (self.scripts / "base.sh").open("a") as f:
            f.write('pidof() { echo 42; }\n')
        for stale in (False, True):
            if stale:
                marker.write_text("old")
            self.script("clash_proc_status.sh", merlinclash_ipt_tproxy_type="tcpudp")
            report = (self.upload / "clash_proc_status.txt").read_text()
            self.assertIn("[通过] 运行配置 demo.yaml", report)
            self.assertIn("当前配置  demo ", report)
            self.assertIn("[通过] 控制器响应正常", report)
            self.assertNotIn("Geo", report)
            self.assertEqual(self.traffic("list")["count"], 2)
        (proc / "cmdline").write_bytes(b"clash\0-f\0/other/wrong.yaml\0")
        self.assertEqual(self.script("clash_traffic.sh", "list", "e30")[0], "result=unknown")

    def test_missing_runtime_keeps_independent_checks(self):
        self.env.update(merlinclash_ipt_tproxy_type="tcpudp")
        for status, expected in [("stopped", "[异常] 核心未运行"), ("unknown", "[提示] 无法确认运行配置"),
                                 ("missing", "[异常] 运行副本 demo.yaml 不存在或为空")]:
            if status == "unknown":
                (self.root / "running").touch()
            elif status == "missing":
                (self.root / "merlinclash.active").write_text("demo")
            self.script("clash_proc_status.sh")
            report = (self.upload / "clash_proc_status.txt").read_text()
            self.assertIn(expected, report)
            self.assertIn("dnsmasq 进程", report)
            self.assertIn("IPv4 tcp 转发入口", report)
            self.assertIn("IPv4 策略路由表 233", report)
            self.assertNotIn("控制器监听", report)
            self.assertNotIn("TProxy tcp 监听", report)
            self.assertNotIn("[异常] 运行配置", report)

    def test_firewall_cleanup_is_scoped(self):
        subprocess.run(["bash","-c", """
. "$ROOT/scripts/clash_network.sh"
fakefw(){
  if [ "$3" = -S ]; then
    echo '-A OUTPUT -j unrelated'
    echo '-A OUTPUT -j merlinclash_OUTPUT'
    echo '-A OUTPUT -j merlinclash_other'
    echo '-A OUTPUT -j merlinclash_EXT'
    echo '-A PREROUTING -p udp --dport 53 -j REDIRECT'
    echo '-A PREROUTING -m comment --comment "merlinclash_owned" -j RETURN'
  else
    echo "$*" >> "$ROOT/log"
  fi
}
mc_clean_table fakefw nat
ip() {
  echo "$*" >> "$ROOT/ip"
  if [ "$3" = del ]; then
    count=$((count+1))
    [ "$count" -lt 3 ]
  fi
}
count=0
mc_route -4 0x2333
"""], env=self.env,check=True)
        entries = (self.root/"log").read_text().splitlines()
        self.assertEqual([line for line in entries if " -D " in line],
                         ["-t nat -D PREROUTING 2","-t nat -D OUTPUT 4","-t nat -D OUTPUT 2"])
        self.assertFalse(any("-F OUTPUT" in e or "-F PREROUTING" in e for e in entries))
        lines = (self.root/"ip").read_text().splitlines()
        self.assertEqual(sum("rule del" in x for x in lines),3)
        self.assertIn("route replace",lines[0])
        self.assertIn("rule add",lines[-1])

    def test_dns_hook_roundtrip(self):
        source = (PACKAGE/"conf/dnsmasq.postconf").read_text()
        script = self.root/"hook"
        config = self.root/"dnsmasq.conf"
        source = source.replace("/tmp/merlinclash.active",str(self.root/"active"))
        source = source.replace("/koolshare",str(self.root)).replace("/etc/dnsmasq.conf",str(config))
        source = source.replace('config=$1', 'mc_listens() { test "$READY" = 1; }\nconfig=$1')
        script.write_text(source)
        (self.root/"active").write_text("demo")
        self.runtime.parent.mkdir(exist_ok=True)
        self.runtime.write_text("dns: {enable: true, listen: '127.0.0.1:1053'}")
        before = "resolv-file=/tmp/old\nserver=/example.org/192.0.2.5\ndhcp-script=/usr/bin/keep\nserver=192.0.2.2\n"
        config.write_text(before)
        for ready in ("1","1","0"):
            subprocess.run(["bash",script,config],check=True,env=self.env | {"READY":ready})
            text=config.read_text()
            if ready=="1":
                self.assertEqual(text.count("server=127.0.0.1#1053"),1)
                self.assertIn("\nserver=/example.org/",text)
                self.assertIn("\ndhcp-script=",text)
            else:
                self.assertEqual(text,before)

    def test_installer_missing_environment_reports_reason(self):
        fixture = self.root / "base.sh"
        script = self.root / "install.sh"
        script.write_text((PACKAGE / "install.sh").read_text().replace("/koolshare/scripts/base.sh", str(fixture)))
        env = {"PATH": "/bin:/usr/bin"}
        for missing, setup in [("base.sh", ""), ("dbus", "dbus() { return 1; }"),
                               ("nvram", "dbus() { :; }; nvram() { return 1; }")]:
            with self.subTest(missing=missing):
                if setup:
                    fixture.write_text(setup + "\nfalse\n")
                proc = subprocess.run(["sh", script], capture_output=True, text=True, env=env)
                self.assertNotEqual(proc.returncode, 0)
                self.assertIn(missing, proc.stdout)
                self.assertNotIn("安装成功", proc.stdout)

    def test_upgrade_rollback_and_space_check(self):
        # 模拟软件中心，只替换测试目录中的文件，失败点位于注册阶段
        package = self.root/"package"
        package.mkdir()
        for folder in ("bin64","clash","conf","scripts","res","webs","dashboard","yaml_basic","yaml_dns"):
            (package/folder).mkdir()
        for filename in ("clash","yq","jq"):
            tool = package/"bin64"/filename
            tool.write_text("#!/bin/sh\necho test-core\n")
            tool.chmod(0o755)
        shutil.copyfile(self.helper,package/"bin64/mc-helper")
        (package/"bin64/mc-helper").chmod(0o755)
        (package / "clash/Shanghai").write_bytes(b"test timezone data")
        updater = self.scripts / "clash_update_ipdb.sh"
        updater.write_text("legacy updater")
        (self.home / "conf/scripts.list").write_text("clash_update_ipdb.sh\n")
        existing_geo = self.home / "GeoSite.dat"
        existing_geo.write_bytes(b"existing")
        for filename in ("scripts/clash_config.sh","webs/Module_merlinclash.asp","version","install.sh","uninstall.sh","yaml_basic/head.yaml"):
            dest=package/filename
            dest.write_text("new")
            dest.chmod(0o755)
        for name in ("base", "profile", "local", "network", "ipsec", "hot", "mcp"):
            shutil.copy2(PACKAGE / f"scripts/clash_{name}.sh", package / "scripts")
        old = self.scripts/"clash_config.sh"
        old.write_text("old")
        header = (self.home/"yaml_basic/head.yaml").read_bytes()
        install = (PACKAGE/"install.sh").read_text()
        # 从实际入口运行，替换固件根目录，避免绕过兼容性检查和最终调用
        script = package / "install.sh"
        script.write_text(install.replace("/koolshare", "$ROOT")
                         .replace("/usr/bin/skipd", "$ROOT/bin/skipd")
                         .replace("/tmp/mc-install", "$ROOT/mc-install")
                         .replace("/tmp/merlinclash.apply", "$ROOT/merlinclash.apply"))
        for tool in ("httpdb", "skipd"):
            (self.root / "bin" / tool).symlink_to(self.helper)
        with (self.scripts / "base.sh").open("a") as base:
            base.write("""
uname() {
    case "$1" in -r) echo 4.1.52 ;; -m) echo aarch64 ;; -v) echo 'SMP 2026' ;; esac
}
nvram() { if [ "$2" = productid ]; then echo RT-AX86U; fi; }
df() { echo "/dev/test 100000 100 $SPACE 0 /fixture"; }
dbus() {
    case "$1" in
        list) echo "merlinclash_version=1.3.2" ;;
        get) case "$2" in
            merlinclash_version) echo 1.3.2 ;;
            softcenter_module_merlinclash_install) echo 1 ;;
            softcenter_module_merlinclash_title) echo "${TITLE:-Magic Catling2}" ;;
            merlinclash_set_dashboard_password) echo "$EXISTING" ;;
            esac ;;
        set) echo "$2" >> "$ROOT/dbchanges"; [ "$2" != "softcenter_module_merlinclash_install=1" ] || [ "$FAIL" = no ] ;;
        remove) : ;;
    esac
}
""")
        # 在 dbus 正常、命令探测不可用且 base.sh 最后一项返回假的环境中运行完整安装入口
        with (self.scripts / "base.sh").open("a") as base:
            base.write('command() { return 127; }\n[ -n "${ACTION:-}" ]\n')
        self.env["ACTION"] = ""
        rejected = subprocess.run(["bash", script], env=self.env | {"TITLE": "legacy", "SPACE": "100000"},
                                  capture_output=True, text=True)
        self.assertEqual(rejected.returncode, 2, rejected.stdout + rejected.stderr)
        self.assertIn("不兼容", rejected.stdout)
        self.assertFalse((self.root / "dbchanges").exists())
        for free,fail in [("1","no"),("100000","yes"),("100000","no")]:
            proc=subprocess.run(["bash",script],env=self.env|{"SPACE":free,"FAIL":fail},capture_output=True,text=True)
            self.assertIn("安装脚本已启动", proc.stdout)
            self.assertIn("RT-AX86U", proc.stdout)
            self.assertNotIn("not found", proc.stderr)
            self.assertEqual((self.home/"yaml_basic/head.yaml").read_bytes(),header)
            self.assertEqual(self.source.read_text(),SOURCE)
            self.assertEqual(existing_geo.read_bytes(), b"existing")
            self.assertFalse((self.home / "GeoIP.dat").exists())
            if free=="1" or fail=="yes":
                self.assertEqual(updater.read_text(), "legacy updater")
                self.assertNotEqual(proc.returncode,0)
                self.assertEqual(old.read_text(),"old")
                self.assertFalse((self.root/"webs/Module_merlinclash.asp").exists())
                if fail=="yes":
                    self.assertIn("merlinclash_version=1.3.2",(self.root/"dbchanges").read_text())
            else:
                self.assertEqual(proc.returncode,0,proc.stdout+proc.stderr)
                self.assertEqual(old.read_text(),"new")
                self.assertFalse(updater.exists())
                self.assertRegex((self.root / "dbchanges").read_text(),
                                 r"merlinclash_set_dashboard_password=[0-9a-f]{32}\n")
        (self.root / "dbchanges").write_text("")
        subprocess.run(["bash", script], env=self.env | {"EXISTING": "keep", "SPACE": "100000", "FAIL": "no"},
                       capture_output=True, text=True, check=True)
        self.assertNotIn("merlinclash_set_dashboard_password=", (self.root / "dbchanges").read_text())

    def test_local_controller_key_without_od(self):
        self.source.with_suffix(".local").write_text("local")
        self.source.write_text(f"external-controller: 127.0.0.1:{self.port}\n" + SOURCE)
        self.env["merlinclash_set_dashboard_password"] = ""
        self.assertEqual(self.script("clash_config.sh", "reload")[0], "result=saved")
        key = self.home / "controller.key"
        first = key.read_text()
        self.assertRegex(first, r"^[0-9a-f]{48}$")
        self.assertEqual(key.stat().st_mode & 0o777, 0o600)
        self.assertEqual(self.script("clash_config.sh", "reload")[0], "result=saved")
        self.assertEqual(first, key.read_text())
        self.assertNotIn(first, self.source.read_text())

    def test_socket_ownership(self):
        proc = self.root/"proc"/"100"
        (proc/"net").mkdir(parents=True)
        (proc/"fd").mkdir()
        (proc/"fd/5").symlink_to("socket:[3400]")
        (proc/"net/tcp").write_text("0: 00000000:2706 00000000:0000 0A 0 0 0 0 0 3400\n"
                                    "1: 00000000:2707 00000000:0000 0A 0 0 0 0 0 9999\n")
        network=self.scripts/"clash_network.sh"
        network.write_text(network.read_text().replace("/proc/",str(self.root)+"/proc/"))
        subprocess.run(["bash","-c",'''
. "$ROOT/scripts/clash_network.sh"
pidof() { echo 100; }
mc_listens 9990 tcp && ! mc_listens 9991 tcp
'''], env=self.env,check=True)

    def test_legacy_dns_and_hosts_anchors_survive_template_merge(self):
        for mode, tag, enhanced in (("fi", "fakeip", "fake-ip"), ("rh", "redirhost", "redir-host")):
            with self.subTest(mode=mode):
                self.env["merlinclash_dns_type"] = mode
                template = self.home / "yaml_dns" / (tag + ".yaml")
                dns = (
                    "direct-dns: &direct-dns [192.0.2.53, 192.0.2.54]\n"
                    "proxy-dns: &proxy-dns [198.51.100.53]\n"
                    "dns:\n  enable: true\n  listen: 127.0.0.1:1053\n"
                    f"  enhanced-mode: {enhanced}\n"
                    "  nameserver: *direct-dns\n"
                    "  nameserver-policy:\n    '+.example.org': *proxy-dns\n"
                    "    '+.example.com': *direct-dns\n"
                )
                template.write_text(dns)
                (self.home / "yaml_basic/hosts.yaml").write_text(
                    "host-ip: &ip 192.0.2.1\nhosts:\n  example.test: *ip\n")
                self.assertEqual(self.script("clash_config.sh", "reload")[0], "result=saved")
                parsed = json.loads(subprocess.check_output(["yq", "-o=json", "explode(.)", self.runtime]))
                self.assertEqual(parsed["dns"]["nameserver"], ["192.0.2.53", "192.0.2.54"])
                self.assertEqual(parsed["dns"]["nameserver-policy"]["+.example.org"], ["198.51.100.53"])
                self.assertEqual(parsed["dns"]["nameserver-policy"]["+.example.com"], parsed["dns"]["nameserver"])
                self.assertEqual(parsed["hosts"]["example.test"], "192.0.2.1")
                self.assertEqual(template.read_text(), dns)
                self.assertEqual(self.source.read_text(), SOURCE)

    def test_dns_merge_failure_reports_stage_and_keeps_previous_runtime(self):
        self.assertEqual(self.script("clash_config.sh", "reload")[0], "result=saved")
        previous = self.runtime.read_bytes()
        (self.home / "yaml_dns/redirhost.yaml").write_text("dns: {nameserver: *missing}\n")
        self.assertEqual(self.script("clash_config.sh", "reload")[0], "result=dns_invalid")
        self.assertEqual(previous, self.runtime.read_bytes())
