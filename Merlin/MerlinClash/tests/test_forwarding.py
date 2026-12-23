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
    if [ "$operation" = -I ]; then
        { echo "-A $chain $*"; cat "$file" 2>/dev/null || :; } > "$file.new"
        mv "$file.new" "$file"
    else
        echo "-A $chain $*" >> "$file"
    fi
}
iptables() { mock_fw v4 "$@"; }
ip6tables() { mock_fw v6 "$@"; }
'''
        if hot.exists():
            code += hot.read_text() + "\n"
        code += (scripts / "clash_network.sh").read_text() + "\n" + functions
        code += '\nlan_bypass\n' + extra
        result = subprocess.run(["bash", "-c", code.replace("/koolshare/res", folder).replace("/proc/net/", "./net/").replace("/lib/modules/", "./modules/")],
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
if [ "$reject" = none ]; then
    mc_verify_dns_rules || exit 9
else
    [ "$mc_acl_error" = 1 ] || exit 10
fi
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


class FirewallCompatibility(unittest.TestCase):
    def run_case(self, code):
        with tempfile.TemporaryDirectory() as folder:
            text = "\n".join((SCRIPTS / f).read_text() for f in
                             ("clash_network.sh", "clash_hot.sh", "clash_selfcheck.sh"))
            text = text.replace("/lib/modules/", "./modules/").replace("/sys/module/", "./loaded/")
            text = text.replace("/proc/net/", "./net/")
            prelude = r"""
LOG_FILE=log
MC_LIVE=live
uname() { echo 4.1.52; }
echo_date() { echo "$@"; }
modprobe() { echo "$*" >> attempts; return 1; }
insmod() { echo "$*" >> attempts; echo comment >> net/ip_tables_matches; }
get_list() { echo "$rows"; }
yq() { echo fake-ip; }
iptables() {
    case "$3" in
        -I)
            [ "$4" = PREROUTING ] || return 1
            shift 4
            { echo "-A PREROUTING $*"; cat nat; } > new && mv new nat ;;
        -S) cat nat ;;
        *) return 1 ;;
    esac
}
mkdir -p net modules/4.1.52/kernel/net/netfilter
echo udp > net/ip_tables_matches
touch modules/4.1.52/kernel/net/netfilter/xt_comment.ko
echo '-A PREROUTING -j FIRMWARE' > nat
printf '1\\n2\\n3\\n4\\n0\\n' > live
dnshijacksel=1
merlinclash_dns_dnshijack_sw=1
mc_dns_port=1053
merlinclash_nokpacl_default_mode=1
mnm=1
dnsplan=fi
dfib=192.0.2.53
"""
            result = subprocess.run(["bash", "-c", text + "\n" + prelude + code], cwd=folder,
                                    text=True, capture_output=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr + (Path(folder) / "nat").read_text())
            return result.stdout

    def test_module_preflight_and_read_only_diagnostics(self):
        report = self.run_case("""
mc_firewall_checks runtime
test ! -f attempts || exit 1
mc_prepare_comment || exit 2
mc_prepare_comment || exit 3
test "$(wc -l < attempts)" -eq 2 || exit 4
grep -q 'xt_comment.ko' attempts || exit 5
mc_install_dns_rules || exit 6
mc_firewall_checks runtime
""")
        self.assertIn("[异常] 固件包含 xt_comment", report)
        self.assertIn("[异常] IPv4 NAT PREROUTING", report)
        self.assertIn("[通过] IPv4 规则标记", report)
        self.assertIn("[通过] 局域网 DNS 劫持", report)

    def test_module_exit_code_alone_cannot_enable_dns(self):
        self.run_case("""
insmod() { return 0; }
if mc_prepare_comment; then exit 1; fi
grep -q '中止切换' log || exit 2
merlinclash_ipt_closeproxy_sw=1
mc_prepare_comment || exit 3
""")

    def test_dns_order_scope_and_firmware_format(self):
        self.run_case("""
for mnm in 1 2 3; do
    for merlinclash_nokpacl_default_mode in 0 1; do
        nokpacl_nu=1
        : > nat
        mc_install_dns_rules || exit 1
        sed 's/-p udp /-p udp -m udp /;s/--to-port /--to-ports /;s/--to /--to-destination /;s/merlinclash_owned/"merlinclash_owned"/' nat > new
        mv new nat
        mc_verify_dns_rules || exit 2
        if [ "$merlinclash_nokpacl_default_mode" = 0 ]; then
            if grep REDIRECT nat | grep -v whitelist_dns; then exit 3; fi
            grep -q whitelist_dns nat || exit 4
        else
            grep -q 'blacklist_dns.*DNAT' nat || exit 5
        fi
        if [ "$mnm" = 2 ] && grep -q 'match-set mac' nat; then exit 6; fi
        if [ "$mnm" = 3 ] && grep -q 'match-set ip' nat; then exit 7; fi
        grep -v 'br2' nat > new && mv new nat
        if mc_verify_dns_rules; then exit 8; fi
    done
done
dnshijacksel=0
if mc_verify_dns_rules; then exit 9; fi
: > nat
mc_install_dns_rules && mc_verify_dns_rules || exit 10
""")

    def test_missing_wrong_or_unowned_redirect_is_not_accepted(self):
        self.run_case("""
mc_install_dns_rules || exit 1
mc_verify_dns_rules || exit 2
for change in 's/--to-port 53/--to-port 54/' 's/PREROUTING/OUTPUT/' 's/merlinclash_owned/OTHER/' '/REDIRECT/d'; do
    sed "$change" nat > wrong
    (iptables() { cat wrong; }; ! mc_verify_dns_rules) || exit 3
done
iptables() { return 1; }
if mc_install_dns_rules; then exit 4; fi
test "$mc_acl_error" = 1
""")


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
