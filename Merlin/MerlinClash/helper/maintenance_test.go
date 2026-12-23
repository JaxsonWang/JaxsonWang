package main

import (
	"archive/tar"
	"compress/gzip"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestSectionBoundaries(t *testing.T) {
	prefix := "\ufeff# 初始设置\r\nproxy-providers: &base {}\r\n"
	suffix := "\r\n# 下一段说明\r\nrules: ['MATCH,DIRECT']\r\n..."
	dns := "dns:\r\n  enable: false\r\n  upstream: *base\r\n"
	input := []byte(prefix + dns + suffix)
	edit := strings.Replace(dns, "false", "true", 1)
	got, err := mergeSection(input, []byte(strings.TrimSuffix(edit, "\r\n")), "dns")
	if err != nil || string(got) != prefix+edit+suffix {
		t.Fatalf("cross-section edit: %q %v", got, err)
	}
	for _, bad := range []string{"", "other: 5", "dns: {", "dns: {}\nother: 5", "dns: *missing", "dns: {}\n---\ndns: {}"} {
		if _, err := mergeSection(input, []byte(bad), "dns"); err == nil {
			t.Errorf("unexpected save: %s", bad)
		}
	}
	for _, doc := range []string{"{dns: {},rules: []}", "dns: 1\ndns: 2", "- dns: {}", "---\ndns: {}\n---\nrules: []"} {
		if _, err := sections([]byte(doc)); err == nil {
			t.Errorf("unsafe input %s", doc)
		}
	}
	got, err = mergeSection([]byte("dns: {}\nproxies: &list []\ngroups: *list"), []byte("proxies: []"), "proxies")
	if err == nil {
		t.Fatal("broken reference to edited section was accepted")
	}
}

func TestSanitizedBundle(t *testing.T) {
	dir := t.TempDir()
	write := func(name, body string) string {
		p := filepath.Join(dir, name)
		if err := os.WriteFile(p, []byte(body), 0600); err != nil {
			t.Fatal(err)
		}
		return p
	}
	report := write("report", "[通过] 运行配置 private.yaml\n当前配置 private\n192.168.1.9 2001:db8:aaa::1 00:11:22:33:44:55\nhttps://user:passwd@example.net/path?token=secret\n-A PREROUTING -p udp --dport 53 -j REDIRECT\n")
	log := write("log", "[启动耗时] 网络就绪 1200 ms\n用户 private 的令牌 secret\n")
	core := write("core", "level=warning msg=\"[TCP] private.example.net:443 password=secret i/o timeout\"\n")
	cfg := write("cfg", "secret: private\nproxies: [{name: private, password: secret}]\ndns: {enable: true}\n")
	dst := filepath.Join(dir, "report.tgz")
	if err := bundle(dst, report, log, core, cfg, "1.4.17"); err != nil {
		t.Fatal(err)
	}
	f, err := os.Open(dst)
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	r, err := gzip.NewReader(f)
	if err != nil {
		t.Fatal(err)
	}
	defer r.Close()
	tr := tar.NewReader(r)
	var content strings.Builder
	count := 0
	for {
		h, err := tr.Next()
		if err == io.EOF {
			break
		}
		if err != nil {
			t.Fatal(err)
		}
		if h.Mode != 0600 || filepath.Base(h.Name) != h.Name {
			t.Fatal("invalid metadata")
		}
		if _, err := io.Copy(&content, tr); err != nil {
			t.Fatal(err)
		}
		count++
	}
	if count != 5 {
		t.Fatalf("got %d files", count)
	}
	for _, s := range []string{"example.net", "private", "secret", "192.168", "2001:db8", "00:11:22", "passwd"} {
		if strings.Contains(content.String(), s) {
			t.Errorf("unredacted %s", s)
		}
	}
	for _, s := range []string{"proxies: 1", "--dport 53", "网络就绪 1200 ms", "i/o timeout"} {
		if !strings.Contains(content.String(), s) {
			t.Errorf("missing %s", s)
		}
	}
}
