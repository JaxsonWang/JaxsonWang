package main

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"time"

	"gopkg.in/yaml.v3"
)

// 仅供软件中心按需调用，不新增监听端口，也不开放通用控制器转发
type trafficRequest struct {
	IDs                     []string
	Gzip                    bool
	ID, Host, Group, Filter string
	Offset                  int
}

type trafficController struct {
	gateway
	path, state string
	config      []byte
}

func openTraffic(path, lan, state string) (*trafficController, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var cfg struct {
		Endpoint string `yaml:"external-controller"`
		Secret   string `yaml:"secret"`
	}
	if err = yaml.Unmarshal(b, &cfg); err != nil {
		return nil, err
	}
	host, port, err := net.SplitHostPort(cfg.Endpoint)
	if err != nil || net.ParseIP(host) == nil || (host != "127.0.0.1" && host != lan) {
		return nil, errors.New("控制器地址不属于本机")
	}
	if _, err := number(port, 0); err != nil {
		return nil, err
	}
	return &trafficController{gateway{controller: cfg.Endpoint, secret: cfg.Secret}, path, state, b}, nil
}

type liveRow struct {
	Issue                                        string `json:"Issue,omitempty"`
	ID, Source, Host, Dest, Network, Rule, Chain string
	Up, Down                                     float64
	CanRoute                                     bool
}

func field(m mapping, key string) string {
	s, _ := m[key].(string)
	return s
}

var connectionID = regexp.MustCompile(`^[a-zA-Z0-9_-]{1,80}$`)
var exactHost = regexp.MustCompile(`^[a-zA-Z0-9_-]+(\.[a-zA-Z0-9_-]+)+$`)

func shortField(s string, limit int) string {
	if len(s) <= limit {
		return s
	}
	return strings.ToValidUTF8(s[:limit], "") + "…"
}

type connectionMetadata struct {
	Host, Network, SourceIP, SourcePort, DestinationIP, DestinationPort string
}

type connection struct {
	ID, Rule, RulePayload, Start, Error, Status string
	Metadata                                    connectionMetadata
	Upload, Download                            float64
	Chains                                      []string
}

func connectionRow(c connection) liveRow {
	m := c.Metadata
	host := strings.ToLower(strings.TrimSuffix(m.Host, "."))
	row := liveRow{ID: c.ID, Host: host, Source: m.SourceIP, Network: m.Network, Rule: c.Rule, Up: c.Upload, Down: c.Download}
	row.CanRoute = len(host) <= 253 && exactHost.MatchString(host) && net.ParseIP(host) == nil
	if m.SourcePort != "" {
		row.Source = net.JoinHostPort(row.Source, m.SourcePort)
	}
	row.Dest = net.JoinHostPort(m.DestinationIP, m.DestinationPort)
	if c.RulePayload != "" {
		row.Rule += " " + c.RulePayload
	}
	var chain strings.Builder
	for i := len(c.Chains) - 1; i >= 0; i-- {
		if chain.Len() != 0 {
			chain.WriteString(" → ")
		}
		chain.WriteString(c.Chains[i])
	}
	row.Chain = chain.String()
	// 单条特别长的规则或代理链不能阻塞整页，截断的域名不允许设为临时出口
	if len(row.Host) > 253 {
		row.Host = shortField(row.Host, 120)
		row.CanRoute = false
	}
	row.Issue = anomaly(c, row)
	return row
}

// 逐条读取控制器数组，只保留汇总字段和调用方需要的内容
// 即使只核对第一条规则，也必须验证后面的 JSON，不能把截断的响应当作成功
func (g gateway) readCollection(ctx context.Context, name string, visit func(*json.Decoder, int) error) (mapping, error) {
	resp, err := g.request(ctx, "GET", "/"+name, nil)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return nil, controllerError(resp)
	}
	d := json.NewDecoder(io.LimitReader(resp.Body, 8<<20))
	if token, err := d.Token(); err != nil || token != json.Delim('{') {
		return nil, errors.New("控制器响应格式无效")
	}
	meta := mapping{}
	total := 0
	var discard json.RawMessage
	for d.More() {
		key, err := d.Token()
		if err != nil {
			return nil, err
		}
		switch key {
		case name:
			token, err := d.Token()
			if err != nil {
				return nil, err
			}
			if token == nil {
				continue
			}
			if token != json.Delim('[') {
				return nil, errors.New("控制器列表格式无效")
			}
			for d.More() {
				if visit != nil {
					err = visit(d, total)
				} else {
					err = d.Decode(&discard)
				}
				if err != nil {
					return nil, err
				}
				total++
			}
			if _, err := d.Token(); err != nil {
				return nil, err
			}
		case "uploadTotal", "downloadTotal", "memory":
			var value any
			if err := d.Decode(&value); err != nil {
				return nil, err
			}
			meta[key.(string)] = value
		default:
			if err := d.Decode(&discard); err != nil {
				return nil, err
			}
		}
	}
	if _, err := d.Token(); err != nil {
		return nil, err
	}
	meta["total"] = total
	return meta, nil
}

func (t *trafficController) connections(q trafficRequest) ([]liveRow, mapping, error) {
	var rows []liveRow
	filter := strings.ToLower(q.Filter)
	data, err := t.readCollection(context.Background(), "connections", func(d *json.Decoder, _ int) error {
		var c connection
		if err := d.Decode(&c); err != nil {
			return err
		}
		if q.ID != "" && c.ID != q.ID {
			return nil
		}
		r := connectionRow(c)
		if !connectionID.MatchString(r.ID) {
			return nil
		}
		if filter != "" && !strings.Contains(strings.ToLower(strings.Join([]string{r.Source, r.Host, r.Dest, r.Rule, r.Chain, r.Network}, " ")), filter) {
			return nil
		}
		rows = append(rows, r)
		return nil
	})
	if err != nil {
		return nil, nil, err
	}
	sort.Slice(rows, func(i, j int) bool {
		if rows[i].Source != rows[j].Source {
			return rows[i].Source < rows[j].Source
		}
		return rows[i].ID < rows[j].ID
	})
	return rows, mapping{"total": data["total"], "count": len(rows), "up": data["uploadTotal"], "down": data["downloadTotal"]}, nil
}

// 与配置编辑器使用相同的响应上限，按编码前字节数分页
func livePage(result mapping, items []any, offset int) (mapping, error) {
	result["items"] = []any{}
	for i := offset; i < len(items); i++ {
		result["items"] = items[offset : i+1]
		b, err := json.Marshal(result)
		if err != nil {
			return nil, err
		}
		if len(b) > 1344 {
			if i == offset {
				return nil, errors.New("单条记录过长")
			}
			result["items"] = items[offset:i]
			break
		}
	}
	return result, nil
}

func (t *trafficController) groups() ([]string, error) {
	var cfg struct {
		Groups []struct{ Name string } `yaml:"proxy-groups"`
	}
	if err := yaml.Unmarshal(t.config, &cfg); err != nil {
		return nil, err
	}
	names := []string{"DIRECT"}
	for _, g := range cfg.Groups {
		if g.Name != "" && len(g.Name) <= 200 && !strings.ContainsAny(g.Name, ",\r\n") && strings.TrimSpace(g.Name) == g.Name {
			names = append(names, g.Name)
		}
	}
	return names, nil
}

type temporaryRule struct{ Host, Group string }

// 只在核心首条规则仍与临时记录相符时显示，正常重载或重启会自动失效
func (t *trafficController) currentRule() (*temporaryRule, error) {
	b, err := os.ReadFile(t.state)
	if os.IsNotExist(err) {
		return nil, nil
	}
	var saved temporaryRule
	if err != nil || json.Unmarshal(b, &saved) != nil {
		return nil, errors.New("无法读取临时规则")
	}
	var first struct{ Type, Payload, Proxy string }
	var discard json.RawMessage
	_, err = t.readCollection(context.Background(), "rules", func(d *json.Decoder, index int) error {
		if index == 0 {
			return d.Decode(&first)
		}
		return d.Decode(&discard)
	})
	if err != nil {
		return nil, err
	}
	if strings.EqualFold(first.Type, "Domain") && first.Payload == saved.Host && first.Proxy == saved.Group {
		return &saved, nil
	}
	return nil, nil
}

func (t *trafficController) applyRule(q trafficRequest) (mapping, error) {
	previous, err := t.currentRule()
	if err != nil {
		return nil, err
	}
	if previous != nil {
		return mapping{"error": "已有临时出口，请先恢复原规则"}, nil
	}
	rows, _, err := t.connections(trafficRequest{ID: q.ID})
	if err != nil {
		return nil, err
	}
	if len(rows) != 1 || !rows[0].CanRoute || rows[0].Host != q.Host {
		return mapping{"error": "连接已结束或域名已变化，请刷新"}, nil
	}
	names, err := t.groups()
	if err != nil {
		return nil, err
	}
	valid := false
	for _, name := range names {
		if name == q.Group {
			valid = true
			break
		}
	}
	if !valid {
		return mapping{"error": "策略组已变化，请重新选择"}, nil
	}
	current, err := t.call("GET", "/configs", nil)
	if err != nil {
		return nil, err
	}
	cfg, err := readMap(t.config)
	if err != nil {
		return nil, err
	}
	mode := field(cfg, "mode")
	if !strings.EqualFold(field(current, "mode"), "rule") || (mode != "" && !strings.EqualFold(mode, "rule")) {
		return mapping{"error": "仅规则模式支持临时出口"}, nil
	}
	rules, ok := cfg["rules"].([]any)
	if !ok && cfg["rules"] != nil {
		return nil, errors.New("规则格式无效")
	}
	cfg["rules"] = append([]any{"DOMAIN," + q.Host + "," + q.Group}, rules...)
	payload, err := yaml.Marshal(cfg)
	if err != nil {
		return nil, err
	}
	// 先留下可恢复的标记，即使控制器响应超时也能在下次刷新时核对
	file, err := os.CreateTemp(filepath.Dir(t.state), "mc-route-*")
	if err != nil {
		return nil, err
	}
	defer os.Remove(file.Name())
	err = json.NewEncoder(file).Encode(temporaryRule{q.Host, q.Group})
	if closeErr := file.Close(); err != nil || closeErr != nil {
		return nil, errors.New("记录临时规则失败")
	}
	if err = os.Rename(file.Name(), t.state); err != nil {
		return nil, err
	}
	if _, err = t.call("PUT", "/configs?force=true", mapping{"payload": string(payload)}); err != nil {
		return mapping{"error": "未确认临时出口生效，请刷新核对，必要时点击「保存并应用」"}, nil
	}
	active, err := t.currentRule()
	if err != nil || active == nil {
		return mapping{"error": "未确认临时规则，请点击「保存并应用」恢复原配置"}, nil
	}
	return mapping{"ok": true}, nil
}

func (t *trafficController) executeTraffic(action string, q trafficRequest) (mapping, error) {
	if q.Offset < 0 || len(q.Filter) > 256 {
		return nil, errors.New("参数无效")
	}
	switch action {
	case "snapshot":
		return t.snapshot(q.Gzip)
	case "close_selected":
		return t.closeSelected(q.IDs)
	case "list":
		rows, result, err := t.connections(trafficRequest{Filter: q.Filter})
		if err != nil {
			return nil, err
		}
		active, err := t.currentRule()
		if err != nil {
			return nil, err
		}
		result["active"] = active
		items := make([]any, len(rows))
		for i, r := range rows {
			// 仅旧版分页接口受单条长度限制，完整快照保留规则和出口原文
			r.Rule = shortField(r.Rule, 120)
			r.Chain = shortField(r.Chain, 160)
			items[i] = r
		}
		return livePage(result, items, q.Offset)
	case "groups":
		names, err := t.groups()
		if err != nil {
			return nil, err
		}
		items := make([]any, len(names))
		for i, name := range names {
			items[i] = name
		}
		return livePage(mapping{"count": len(items)}, items, q.Offset)
	case "close":
		if !connectionID.MatchString(q.ID) {
			return nil, errors.New("连接编号无效")
		}
		return t.call("DELETE", "/connections/"+q.ID, nil)
	case "route":
		if !connectionID.MatchString(q.ID) {
			return nil, errors.New("连接编号无效")
		}
		return t.applyRule(q)
	case "restore":
		active, err := t.currentRule()
		if err != nil {
			return nil, err
		}
		if active == nil || active.Host != q.Host || active.Group != q.Group {
			return mapping{"error": "临时出口已变化，请刷新"}, nil
		}
		if _, err = t.call("PUT", "/configs?force=true", mapping{"path": t.path}); err != nil {
			return nil, err
		}
		if err = os.Remove(t.state); err != nil {
			return nil, err
		}
		return mapping{"ok": true}, nil
	case "probe_plan", "probe":
		if action == "probe" && q.ID == "" {
			return mapping{"error": "请刷新页面后重新测试"}, nil
		}
		return t.connectivity(t.config, action == "probe", q.ID)
	}
	return nil, errors.New("未知操作")
}

func traffic(args []string) error {
	t, err := openTraffic(args[0], args[1], args[2])
	if err != nil {
		return err
	}
	if args[3] == "version" {
		ctx, cancel := context.WithTimeout(context.Background(), 500*time.Millisecond)
		defer cancel()
		data, err := t.callContext(ctx, "GET", "/version", nil)
		if err != nil {
			return err
		}
		version := field(data, "version")
		if data["meta"] != true || version == "" || len(version) > 100 || strings.ContainsAny(version, "\r\n") {
			return errors.New("未识别内核版本")
		}
		fmt.Print("Mihomo " + version)
		return nil
	}
	if args[3] == "health" {
		cfg, err := t.call("GET", "/configs", nil)
		if err != nil {
			return err
		}
		data, err := t.readCollection(context.Background(), "connections", nil)
		if err != nil {
			return err
		}
		fmt.Printf("[通过] 控制器响应正常，模式 %s，活动连接 %d", field(cfg, "mode"), data["total"])
		if memory, ok := data["memory"].(float64); ok && memory > 0 {
			fmt.Printf("，核心内存 %.1f MiB", memory/(1<<20))
		}
		fmt.Println()
		return nil
	}
	var q trafficRequest
	raw, err := base64.RawURLEncoding.DecodeString(args[4])
	if err != nil || len(raw) > 1024 || json.Unmarshal(raw, &q) != nil {
		return errors.New("请求无效")
	}
	result, err := t.executeTraffic(args[3], q)
	if err != nil {
		return err
	}
	if key, ok := result["snapshot"].(string); ok {
		fmt.Printf("snapshot|%s|%d|%t", key, result["parts"], q.Gzip)
		return nil
	}
	b, err := json.Marshal(result)
	if err != nil || len(b) > 1344 {
		return errors.New("响应过长")
	}
	fmt.Print(base64.StdEncoding.EncodeToString(b))
	return nil
}
