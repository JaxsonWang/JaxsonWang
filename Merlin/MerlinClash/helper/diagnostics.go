package main

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"errors"
	"fmt"
	"io"
	"os"
	"regexp"
	"strings"
	"time"
)

// 只导出结构和数量，绝不序列化源文件、节点、订阅、控制器密码或用户自定义字段
func configSummary(path string) string {
	data, err := os.ReadFile(path)
	if err != nil {
		return "没有可读取的运行副本\n"
	}
	cfg, err := readMap(data)
	if err != nil {
		return "运行副本解析失败\n"
	}
	var out strings.Builder
	for _, name := range []string{"proxies", "proxy-groups", "proxy-providers", "rule-providers", "rules", "sub-rules", "listeners", "hosts"} {
		n := 0
		switch v := cfg[name].(type) {
		case mapping:
			n = len(v)
		case []any:
			n = len(v)
		}
		fmt.Fprintf(&out, "%s: %d\n", name, n)
	}
	for _, name := range []string{"ipv6", "allow-lan", "tcp-concurrent", "unified-delay", "port", "socks-port", "mixed-port", "redir-port", "tproxy-port"} {
		switch v := cfg[name].(type) {
		case bool, int:
			fmt.Fprintf(&out, "%s: %v\n", name, v)
		}
	}
	for _, name := range []string{"dns", "tun", "sniffer"} {
		if v, ok := cfg[name].(mapping); ok {
			if enabled, ok := v["enable"].(bool); ok {
				fmt.Fprintf(&out, "%s.enable: %t\n", name, enabled)
			}
			if mode := field(v, "enhanced-mode"); name == "dns" && (mode == "fake-ip" || mode == "redir-host") {
				fmt.Fprintf(&out, "dns.enhanced-mode: %s\n", mode)
			}
		}
	}
	return out.String()
}

var (
	privateAddress = regexp.MustCompile(`(?i)(?:[0-9a-f]{0,4}:){2,}[0-9a-f:.]*|(?:[0-9]{1,3}\.){3}[0-9]{1,3}|(?:[0-9a-f]{2}-){5}[0-9a-f]{2}`)
	privateLine    = regexp.MustCompile(`(?i)(://|@|token|cookie|secret|bearer|authorization|password|passwd|api[-_]?key|订阅链接|密码|口令|令牌|[a-z0-9][a-z0-9+/=_-]{39,})`)
	fileName       = regexp.MustCompile(`(?i)[^ /\t]+\.ya?ml\b`)
	domainName     = regexp.MustCompile(`(?i)\b([a-z0-9_-]+\.)+[a-z]{2,}\b`)
	commentText    = regexp.MustCompile(`/\*.*?\*/`)
	labelLine      = regexp.MustCompile(`^(当前配置|.*(?:设备名称|主机别名|设备别名|节点名称|策略组名称|使用【)).*`)
	logTime        = regexp.MustCompile(`(?:[01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]`)
	logClass       = regexp.MustCompile(`(?i)level=(debug|info|warning|warn|error|fatal|panic)\b|\[(debug|info|warning|warn|error|fatal|panic)\]`)
	logEvent       = regexp.MustCompile(`(?i)no chain/target/match by that name|address already in use|network is unreachable|connection refused|no such host|context deadline exceeded|i/o timeout|connection reset by peer|timeout|tls handshake|parse config|initial configuration complete|failed to start|permission denied|no space left on device|provider|dns|tproxy|redir|controller|\btcp\b|\budp\b|启动失败|失败|回滚|重启|成功|异常|错误|警告|更新|热重载`)
)

func redactReport(data []byte) string {
	var out strings.Builder
	for _, line := range strings.Split(string(data), "\n") {
		if strings.HasPrefix(line, "当前配置") {
			line = "当前配置 [隐藏]"
		} else if privateLine.MatchString(line) || labelLine.MatchString(line) {
			line = "[已隐藏敏感行]"
		}
		line = commentText.ReplaceAllStringFunc(line, func(text string) string {
			if text == "/* merlinclash_owned */" || text == "/* merlinclash_acl */" {
				return text
			}
			return ""
		})
		line = fileName.ReplaceAllString(line, "[配置]")
		line = privateAddress.ReplaceAllStringFunc(line, func(text string) string {
			if len(text) == 8 && logTime.MatchString(text) {
				return text
			}
			return "[地址]"
		})
		line = domainName.ReplaceAllString(line, "[主机]")
		fmt.Fprintln(&out, line)
	}
	return out.String()
}

// 日志可能含订阅 URL、请求目标和任意服务响应，保留时间、级别和已知事件
func logSummary(data []byte) string {
	var out strings.Builder
	lines := strings.Split(string(data), "\n")
	if len(lines) > 1500 {
		lines = lines[len(lines)-1500:]
	}
	for _, line := range lines {
		if strings.HasPrefix(line, "[启动耗时]") && !privateLine.MatchString(line) {
			out.WriteString(redactReport([]byte(line)))
			continue
		}
		events := logEvent.FindAllString(line, 4)
		level := logClass.FindString(line)
		if level == "" && len(events) == 0 {
			continue
		}
		fmt.Fprintln(&out, strings.TrimSpace(logTime.FindString(line)+" "+level+" "+strings.Join(events, " ")))
	}
	if out.Len() == 0 {
		return "未发现可导出的事件\n"
	}
	return out.String()
}

func readTail(path string, limit int64) ([]byte, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	stat, err := f.Stat()
	if err != nil || !stat.Mode().IsRegular() {
		return nil, errors.New("无效日志")
	}
	offset := max(int64(0), stat.Size()-limit)
	data, err := io.ReadAll(io.NewSectionReader(f, offset, limit))
	if offset > 0 {
		_, data, _ = bytes.Cut(data, []byte("\n"))
	}
	return data, err
}

func bundle(path, report, service, core, config, version string) error {
	status, err := readTail(report, 512<<10)
	if err != nil || len(status) == 0 {
		return errors.New("诊断报告不可用")
	}
	if !regexp.MustCompile(`^[0-9.]+$`).MatchString(version) {
		return errors.New("版本无效")
	}
	files := map[string]string{
		"network.txt":        redactReport(status),
		"config-summary.txt": configSummary(config),
		"README.txt":         "MerlinClash " + version + "  " + time.Now().Format(time.RFC3339) + "\n网络报告来自最近一次诊断，配置只含运行副本的数量、开关和端口，日志最多取末尾 1500 行及 512 KiB，仅保留阶段耗时、事件、时间和级别，分享前请检查内容\n",
	}
	for name, src := range map[string]string{"startup.log": service, "mihomo.log": core} {
		data, err := readTail(src, 512<<10)
		if err != nil {
			files[name] = "日志不可用\n"
		} else {
			files[name] = logSummary(data)
		}
	}
	f, err := os.OpenFile(path, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
	if err != nil {
		return err
	}
	gz := gzip.NewWriter(f)
	tw := tar.NewWriter(gz)
	for name, s := range files {
		if err = tw.WriteHeader(&tar.Header{Name: name, Mode: 0600, Size: int64(len(s))}); err != nil {
			break
		}
		if _, err = io.WriteString(tw, s); err != nil {
			break
		}
	}
	return errors.Join(err, tw.Close(), gz.Close(), f.Close())
}
