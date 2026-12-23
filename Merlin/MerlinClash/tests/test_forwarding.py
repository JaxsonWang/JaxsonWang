"""在隔离目录执行真实的访问控制生成逻辑，不写入主机防火墙"""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPTS = Path(__file__).resolve().parents[1] / "merlinclash/scripts"


def simulate(scripts, mode="tcpudp", reject="comment", default="1", extra=""):
    config = (scripts / "clash_config.sh").read_text()
    functions = config[config.index("get_method_name(){"):config.index("apply_nat_rules() {")]
    hot = scripts / "clash_hot.sh"
    with tempfile.TemporaryDirectory() as folder:
        code = r'''
LOG_FILE="$PWD/log"
MC_LOCK="$PWD"
MC_LIVE="$PWD/live"
MC="$PWD"
merlinclash_nokpacl_default_port=all
merlinclash_nokpacl_method=2
merlinclash_ipt_ipv6_sw=1
merlinclash_ipt_tproxy_type=$tproxymode
ipv6_flag=1
dnsplan=fi
dnshijacksel=1
cirswitch=1
echo_date() { echo "$@"; }
get_list() { :; }
dbus() { if [ "$1" = get ]; then echo 2; fi; return 0; }
lsmod() { echo ip_set_hash_mac; }
ipv6_mode() { echo true; }
ipset() { return 0; }
mock_fw() {
    local family="$1" table="$3" operation="$4" chain="$5"
    shift 5
    local file="$PWD/$family.$table.$chain"
    if [ "$operation" = -S ]; then
        echo "-N $chain"
        cat "$file" 2>/dev/null
        return 0
    fi
    case "$reject:$*" in
        comment:*--comment*|all:*) return 1 ;;
    esac
    echo "-A $chain $*" >> "$file"
}
iptables() { mock_fw v4 "$@"; }
ip6tables() { mock_fw v6 "$@"; }
'''
        if hot.exists():
            code += hot.read_text() + "\n"
        code += (scripts / "clash_network.sh").read_text() + "\n" + functions
        code += '\nlan_bypass\n' + extra
        result = subprocess.run(["bash", "-c", code.replace("/koolshare/res", folder)],
                                cwd=folder, text=True, capture_output=True,
                                env=dict(os.environ, tproxymode=mode, reject=reject,
                                         merlinclash_nokpacl_default_mode=default))
        files = {f.name: f.read_text() for f in Path(folder).iterdir() if f.is_file()}
        return result, files


class Forwarding(unittest.TestCase):
    def test_mode_matrix(self):
        for mode in ("closed", "udp", "tcp", "tcpudp"):
            for reject in ("none", "comment"):
                with self.subTest(mode=mode, reject=reject):
                    result, files = simulate(SCRIPTS, mode, reject, extra="""
mc_forwarding_ready || exit 8
mc_snapshot state
""")
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(files["state"].splitlines()[4], "1" if reject == "comment" else "0")

    def test_direct_default_stays_direct(self):
        result, files = simulate(SCRIPTS, default="0", extra="mc_forwarding_ready")
        self.assertEqual(result.returncode, 0, result.stderr)
        for family in ("v4", "v6"):
            rules = files.get(family + ".mangle.merlinclash_PREROUTING", "")
            self.assertNotIn("merlinclash_PREROUTING -p tcp -j merlinclash", rules)
            self.assertNotIn("merlinclash_PREROUTING -p udp -j merlinclash", rules)

    def test_incomplete_chains_are_not_healthy(self):
        for family in ("v4", "v6"):
            with self.subTest(family=family):
                result, _ = simulate(SCRIPTS, extra=f"""
cat > {family}.mangle.merlinclash_PREROUTING <<'RULES'
-A merlinclash_PREROUTING -p tcp -m set --match-set ipset_proxy dst -j merlinclash
-A merlinclash_PREROUTING -p udp -m set --match-set ipset_proxy dst -j merlinclash
-A merlinclash_PREROUTING -p tcp -m set --match-set china_ip_route dst -j RETURN
-A merlinclash_PREROUTING -p udp -m set --match-set china_ip_route dst -j RETURN
RULES
mc_forwarding_ready
""")
                self.assertEqual(result.returncode, 1, result.stderr)

    def test_rejected_plain_rules_abort_before_dns(self):
        config = (SCRIPTS / "clash_config.sh").read_text()
        load = config[config.index("load_nat() {"):config.index("#设备绕行")]
        result, files = simulate(SCRIPTS, reject="all", extra=load + """
iptables() { if [ "$3" = -L ]; then echo ready; else return 1; fi; }
sleep() { :; }
apply_nat_rules() { lan_bypass; }
stop_config() { echo stopped > stopped; }
load_nat || exit 42
echo started > started
""")
        self.assertEqual(result.returncode, 42, result.stderr)
        self.assertIn("stopped", files)
        self.assertNotIn("started", files)

    def test_tcpudp_without_comment(self):
        result, files = simulate(SCRIPTS, extra="mc_forwarding_ready")
        self.assertEqual(result.returncode, 0, result.stderr)
        for family in ("v4", "v6"):
            rules = files.get(family + ".mangle.merlinclash_PREROUTING", "")
            self.assertIn("-p tcp -j merlinclash", rules, result.stderr)
            self.assertIn("-p udp -j merlinclash", rules)
            self.assertIn("--dport 53 -j RETURN", rules)


class NetworkDiagnostics(unittest.TestCase):
    def test_missing_udp_hook_and_tcp_listener(self):
        # 专用链存在不等于接管有效，分别模拟缺失入口和端口未监听
        script = r'''
. ./clash_network.sh
. ./clash_selfcheck.sh
yq() { echo 23458; }
mc_listens() { [ "$1" = 23458 ] && [ "$2" = udp ]; }
mc_route_ready() { return 0; }
iptables() { echo '-A PREROUTING -p tcp -j merlinclash_PREROUTING'; }
ip6tables() { echo '-A PREROUTING -p udp -j merlinclash_PREROUTING'; }
ipv6_flag=1
mc_forwarding_checks tcpudp fixture
'''
        report = subprocess.run(["bash", "-c", script], cwd=SCRIPTS, text=True,
                                check=True, capture_output=True).stdout
        self.assertIn("[异常] TProxy tcp 监听 23458", report)
        self.assertIn("[通过] TProxy udp 监听 23458", report)
        self.assertIn("[通过] IPv4 tcp 转发入口", report)
        self.assertIn("[异常] IPv4 udp 转发入口", report)
        self.assertIn("[异常] IPv6 tcp 转发入口", report)
        self.assertIn("[通过] IPv6 udp 转发入口", report)


class ModuleLoading(unittest.TestCase):
    def test_builtin_missing_and_loadable_modules(self):
        network = (SCRIPTS / "clash_network.sh").read_text()
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            code = network.replace("/lib/modules/", "./modules/").replace("/sys/module/", "./loaded/").replace("/proc/net/", "./net/")
            result = subprocess.run(["bash", "-c", code + """
LOG_FILE=log
echo_date() { echo "$@"; }
uname() { echo 4.1.52; }
modprobe() { echo "modprobe $*" >> attempts; }
insmod() { echo "insmod $*" >> attempts; }
mkdir -p net modules/4.1.52/kernel/net/netfilter
load_tproxy
test ! -f attempts || exit 1
touch modules/4.1.52/kernel/net/netfilter/xt_TPROXY.ko
echo TPROXY > net/ip_tables_targets
load_tproxy
test ! -f attempts || exit 2
: > net/ip_tables_targets
load_tproxy
"""], cwd=root, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((root / "attempts").read_text().splitlines(), ["modprobe xt_TPROXY"])

    def test_rejected_tproxy_aborts_start(self):
        config = (SCRIPTS / "clash_config.sh").read_text()
        load = config[config.index("load_nat() {"):config.index("#设备绕行")]
        result, files = simulate(SCRIPTS, extra=load + """
iptables() { if [ "$3" = -L ]; then echo ready; else return 1; fi; }
sleep() { :; }
apply_nat_rules() { mc_add_tproxy iptables udp; }
stop_config() { echo stopped > stopped; }
load_nat || exit 42
""")
        self.assertEqual(result.returncode, 42, result.stderr)
        self.assertIn("stopped", files)
        self.assertIn("TPROXY", files["log"])
