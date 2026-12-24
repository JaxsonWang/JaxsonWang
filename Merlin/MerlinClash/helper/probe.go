package main

import (
	"context"
	"crypto/sha256"
	"crypto/x509"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/http/httptrace"
	"net/url"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"gopkg.in/yaml.v3"
)

// 仅从测速字段取地址，订阅下载、规则源和面板地址都不能用作探测目标
type probeCatalog struct {
	Rules  []string `yaml:"rules"`
	Groups []struct {
		Name string
		URL  string
	} `yaml:"proxy-groups"`
	Providers map[string]struct {
		Health struct {
			URL string
		} `yaml:"health-check"`
	} `yaml:"proxy-providers"`
	nodes    mapping
	urls     map[string]string
	fallback string
}

func testURL(raw string) string {
	u, err := url.Parse(strings.TrimSpace(raw))
	if err != nil || u.Hostname() == "" || u.User != nil || (u.Scheme != "http" && u.Scheme != "https") {
		return ""
	}
	host := strings.TrimSuffix(strings.ToLower(u.Hostname()), ".")
	ip := net.ParseIP(host)
	if host == "localhost" || strings.HasSuffix(host, ".localhost") || strings.HasSuffix(host, ".local") ||
		(ip != nil && (!ip.IsGlobalUnicast() || ip.IsPrivate())) || (ip == nil && !strings.Contains(host, ".")) {
		return ""
	}
	u.Fragment = ""
	return u.String()
}

func (g gateway) probeCatalog(config []byte) (*probeCatalog, error) {
	c := &probeCatalog{urls: map[string]string{}}
	if err := yaml.Unmarshal(config, c); err != nil {
		return nil, errors.New("无法读取测速配置")
	}
	data, err := g.call("GET", "/proxies", nil)
	if err != nil {
		return nil, err
	}
	c.nodes, _ = data["proxies"].(mapping)
	if len(c.nodes) == 0 {
		return nil, errors.New("控制器未返回节点列表")
	}
	for _, group := range c.Groups {
		c.urls[group.Name] = testURL(group.URL)
		if c.urls[group.Name] == "" {
			c.urls[group.Name] = testURL(field(c.node(group.Name), "testUrl"))
		}
		if c.fallback == "" {
			c.fallback = c.urls[group.Name]
		}
	}
	keys := make([]string, 0, len(c.Providers))
	for key := range c.Providers {
		keys = append(keys, key)
	}
	sort.Strings(keys)
	for _, key := range keys {
		if c.fallback == "" {
			c.fallback = testURL(c.Providers[key].Health.URL)
		}
	}
	return c, nil
}

func (c *probeCatalog) node(name string) mapping {
	n, _ := c.nodes[name].(mapping)
	return n
}

// 不用组名猜出口，也不替用户切换节点，无法确定最终节点时跳过该组
func (c *probeCatalog) chain(name string) []string {
	var path []string
	seen := map[string]bool{}
	for name != "" && !seen[name] && name != "." && name != ".." {
		n := c.node(name)
		seen[name] = true
		path = append(path, name)
		if next := field(n, "now"); next != "" {
			name = next
			continue
		}
		if n["all"] != nil {
			return nil
		}
		switch strings.ToLower(field(n, "type")) {
		case "", "reject", "rejectdrop", "reject-drop", "pass", "compatible", "selector", "urltest", "fallback", "loadbalance", "relay":
			return nil
		}
		return path
	}
	return nil
}

func (c *probeCatalog) direct(path []string) bool {
	return len(path) != 0 && strings.EqualFold(field(c.node(path[len(path)-1]), "type"), "Direct")
}

func (c *probeCatalog) target(path []string) string {
	for _, name := range path {
		if c.urls[name] != "" {
			return c.urls[name]
		}
	}
	if len(path) > 0 {
		provider := field(c.node(path[len(path)-1]), "provider-name")
		if raw := testURL(c.Providers[provider].Health.URL); raw != "" {
			return raw
		}
	}
	if c.direct(path) {
		for _, group := range c.Groups {
			if c.urls[group.Name] != "" && c.direct(c.chain(group.Name)) {
				return c.urls[group.Name]
			}
		}
	}
	return c.fallback
}

func (c *probeCatalog) paths() (direct, proxy []string) {
	for _, group := range c.Groups {
		path := c.chain(group.Name)
		if len(path) == 0 {
			continue
		}
		if c.direct(path) {
			if direct == nil || c.urls[group.Name] != "" && c.urls[direct[0]] == "" {
				direct = path
			}
		} else if proxy == nil || len(proxy) == 2 && len(path) > 2 {
			proxy = path
		}
	}
	// 有明确的兜底策略时，优先使用它当前选中的代理
	for _, rule := range c.Rules {
		kind, target, ok := strings.Cut(rule, ",")
		if !ok || !strings.EqualFold(strings.TrimSpace(kind), "MATCH") {
			continue
		}
		path := c.chain(strings.TrimSpace(target))
		if len(path) > 0 && !c.direct(path) {
			proxy = path
		}
		break
	}
	if direct == nil {
		direct = c.chain("DIRECT")
		if !c.direct(direct) {
			direct = nil
		}
	}
	return direct, proxy
}

func (g gateway) measure(prefix, name, raw string) (mapping, error) {
	if raw == "" {
		return nil, errors.New("未配置测速地址")
	}
	query := url.Values{"timeout": {"5000"}, "url": {raw}}
	return g.call("GET", prefix+url.PathEscape(name)+"/delay?"+query.Encode(), nil)
}

// 只提取已知错误类别，不把控制器返回的配置内容、网址参数或凭据传给页面
func controllerError(r *http.Response) error {
	var msg struct{ Message string }
	_ = json.NewDecoder(http.MaxBytesReader(nil, r.Body, 4096)).Decode(&msg)
	s := strings.ToLower(msg.Message)
	switch {
	case r.StatusCode == 401 || r.StatusCode == 403:
		return errors.New("控制器认证失败")
	case strings.Contains(s, "dns") || strings.Contains(s, "lookup "):
		return errors.New("DNS 解析失败")
	case r.StatusCode == 504 || strings.Contains(s, "timeout") || strings.Contains(s, "deadline exceeded"):
		return errors.New("测速超时")
	case strings.Contains(s, "certificate"):
		return errors.New("证书校验失败")
	case r.StatusCode == 503:
		return errors.New("核心测速失败（HTTP 503）")
	}
	return fmt.Errorf("控制器 HTTP %d", r.StatusCode)
}

func probeError(err error) string {
	var dns *net.DNSError
	var op *net.OpError
	var cert x509.UnknownAuthorityError
	switch {
	case errors.As(err, &dns):
		return "DNS 解析失败"
	case errors.Is(err, context.DeadlineExceeded):
		return "请求超时"
	case errors.As(err, &cert):
		return "证书校验失败"
	case errors.As(err, &op):
		return "本机端口连接失败"
	}
	if _, ok := err.(*url.Error); ok {
		return "代理请求失败"
	}
	return err.Error()
}

type probeRow struct {
	Kind         string `json:"kind"`
	Host         string `json:"host,omitempty"`
	Path         string `json:"path,omitempty"`
	Skip         string `json:"skip,omitempty"`
	Failure      string `json:"failure,omitempty"`
	Delay        int64  `json:"delay,omitempty"`
	target, leaf string
}

func (r *probeRow) use(raw string) {
	r.target = raw
	if raw == "" {
		r.Skip = "未配置可用测速地址"
		return
	}
	u, _ := url.Parse(raw)
	r.Host = shortField(u.Host, 80)
}

func routeProxy(cfg mapping, controller string) (*url.URL, string) {
	if !strings.EqualFold(field(cfg, "mode"), "rule") {
		return nil, "当前未启用规则模式"
	}
	host := "127.0.0.1"
	if bind := field(cfg, "bind-address"); cfg["allow-lan"] == true && bind != "" && bind != "*" && bind != "0.0.0.0" && bind != "::" {
		lan, _, _ := net.SplitHostPort(controller)
		if bind != lan && bind != host && bind != "::1" {
			return nil, "无法确认本机监听地址"
		}
		host = bind
	}
	for _, key := range []string{"mixed-port", "port", "socks-port"} {
		port, _ := number(cfg[key], 0)
		if port > 0 {
			scheme := "http"
			if key == "socks-port" {
				scheme = "socks5"
			}
			return &url.URL{Scheme: scheme, Host: net.JoinHostPort(host, strconv.Itoa(port))}, ""
		}
	}
	return nil, "未开启本机代理端口"
}

func (g gateway) connectivity(config []byte, run bool, id string) (mapping, error) {
	c, err := g.probeCatalog(config)
	if err != nil {
		return mapping{"error": probeError(err)}, nil
	}
	direct, proxy := c.paths()
	rows := []probeRow{{Kind: "直连"}, {Kind: "代理"}, {Kind: "规则分流"}}
	for i, path := range [][]string{direct, proxy} {
		if len(path) == 0 {
			rows[i].Skip = "没有可确认的" + rows[i].Kind + "出口"
			continue
		}
		rows[i].leaf = path[len(path)-1]
		rows[i].Path = probePath(path)
		rows[i].use(c.target(path))
	}
	cfg, err := g.call("GET", "/configs", nil)
	local, skip := routeProxy(cfg, g.controller)
	rule := &rows[2]
	switch {
	case err != nil:
		rule.Skip = probeError(err)
	case skip != "":
		rule.Skip = skip
	default:
		target := rows[1].target
		if target == "" {
			target = rows[0].target
		}
		rule.use(target)
	}
	// 用户确认期间配置或出口变化时，不能悄悄改测另一目标
	h := sha256.New()
	for _, row := range rows {
		fmt.Fprintf(h, "%q %q %q %q\n", row.Path, row.leaf, row.target, row.Skip)
	}
	fmt.Fprint(h, local)
	rev := fmt.Sprintf("%x", h.Sum(nil)[:12])
	if id != "" && rev != id {
		return mapping{"error": "出口或测速地址已变化，请重新打开测试"}, nil
	}
	if run {
		var wg sync.WaitGroup
		for i := range rows {
			row := &rows[i]
			if row.Skip != "" {
				continue
			}
			wg.Add(1)
			go func() {
				defer wg.Done()
				if row == rule {
					g.probeRule(local, row)
					return
				}
				data, err := g.measure("/proxies/", row.leaf, row.target)
				if err != nil {
					row.Failure = probeError(err)
				} else if ms, ok := data["delay"].(float64); ok && ms > 0 {
					row.Delay = int64(ms)
				} else {
					row.Failure = "核心未返回有效延迟"
				}
			}()
		}
		wg.Wait()
	}
	return mapping{"rows": rows, "id": rev}, nil
}

func probePath(path []string) string {
	if full := strings.Join(path, " → "); len(full) <= 120 {
		return full
	}
	if len(path) > 1 {
		return shortField(path[0], 55) + " → " + shortField(path[len(path)-1], 65)
	}
	return shortField(path[0], 120)
}

// 从本机代理发出请求，让当前规则决定出口，按本次连接的源地址和端口核对真实链路
func (g gateway) probeRule(local *url.URL, row *probeRow) {
	req, err := http.NewRequest("GET", row.target, nil)
	if err != nil {
		row.Failure = "测速地址无效"
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), 6*time.Second)
	defer cancel()
	// 短连接可能在响应头抵达时已被核心回收，请求发出后就开始匹配
	source := make(chan string, 1)
	trace := &httptrace.ClientTrace{GotConn: func(info httptrace.GotConnInfo) {
		select {
		case source <- info.Conn.LocalAddr().String():
		default:
		}
	}}
	path := make(chan string, 1)
	go func() {
		select {
		case addr := <-source:
			path <- g.observedPath(ctx, addr, req.URL.Hostname())
		case <-ctx.Done():
			path <- ""
		}
	}()
	transport := &http.Transport{Proxy: http.ProxyURL(local)}
	defer transport.CloseIdleConnections()
	client := &http.Client{Transport: transport, CheckRedirect: localClient.CheckRedirect}
	start := time.Now()
	resp, err := client.Do(req.WithContext(httptrace.WithClientTrace(ctx, trace)))
	if err != nil {
		row.Failure = probeError(err)
		return
	}
	defer resp.Body.Close()
	row.Delay = max(1, time.Since(start).Milliseconds())
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		row.Delay = 0
		row.Failure = fmt.Sprintf("HTTP %d", resp.StatusCode)
		if resp.StatusCode == 407 {
			row.Failure = "本机代理需要认证"
		}
		return
	}
	row.Path = <-path
}

func (g gateway) observedPath(ctx context.Context, source, host string) string {
	for _, wait := range []time.Duration{5 * time.Millisecond, 60 * time.Millisecond} {
		select {
		case <-ctx.Done():
			return ""
		case <-time.After(wait):
		}
		var path string
		var matched bool
		_, err := g.readCollection(ctx, "connections", func(d *json.Decoder, _ int) error {
			var conn connection
			if err := d.Decode(&conn); err != nil {
				return err
			}
			m := conn.Metadata
			if !matched && net.JoinHostPort(m.SourceIP, m.SourcePort) == source && strings.EqualFold(m.Host, host) {
				path = shortField(connectionRow(conn).Chain, 128)
				matched = true
			}
			return nil
		})
		if err != nil {
			return ""
		}
		if matched {
			return path
		}
	}
	return ""
}
