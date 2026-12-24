package main

import (
	"bytes"
	"context"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"os"
	"strings"
	"syscall"
	"time"
)

type gateway struct {
	address, token, controller, secret string
	write                              bool
	configPath                         string
}

type tool struct {
	Name        string  `json:"name"`
	Description string  `json:"description"`
	Schema      mapping `json:"inputSchema"`
}

func (g gateway) tools() []tool {
	var tools []tool
	add := func(name, desc string, fields ...string) {
		props := mapping{}
		required := []string{}
		for _, f := range fields {
			props[f] = mapping{"type": "string", "minLength": 1, "maxLength": 256}
			required = append(required, f)
		}
		tools = append(tools, tool{name, desc, mapping{"type": "object", "properties": props, "required": required, "additionalProperties": false}})
	}
	add("status", "查看核心版本和运行模式")
	add("list_groups", "查看策略组、当前选择及可选节点")
	add("test_node", "测试指定节点的延迟", "node")
	add("test_group", "测试指定策略组的延迟", "group")
	add("connectivity", "按运行配置检查直连、代理和规则分流")
	if g.write {
		add("switch_node", "切换指定策略组的节点", "group", "node")
		add("unfix_group", "解除策略组的手动固定", "group")
	}
	return tools
}

var localClient = &http.Client{Timeout: 10 * time.Second, Transport: &http.Transport{}, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}

func (g gateway) call(method, path string, body mapping) (mapping, error) {
	return g.callContext(context.Background(), method, path, body)
}

func (g gateway) request(ctx context.Context, method, path string, body mapping) (*http.Response, error) {
	var data []byte
	if body != nil {
		data, _ = json.Marshal(body)
	}
	req, err := http.NewRequestWithContext(ctx, method, "http://"+g.controller+path, bytes.NewReader(data))
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+g.secret)
	return localClient.Do(req)
}

func (g gateway) callContext(ctx context.Context, method, path string, body mapping) (mapping, error) {
	resp, err := g.request(ctx, method, path, body)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode == 204 {
		return mapping{"ok": true}, nil
	}
	if resp.StatusCode != 200 {
		return nil, controllerError(resp)
	}
	var result mapping
	err = json.NewDecoder(io.LimitReader(resp.Body, 8<<20)).Decode(&result)
	return result, err
}

func (g gateway) execute(name string, a map[string]string) (mapping, error) {
	bad := errors.New("工具或参数无效")
	allowed := false
	for _, t := range g.tools() {
		if t.Name != name {
			continue
		}
		fields := t.Schema["required"].([]string)
		if len(fields) != len(a) {
			return nil, bad
		}
		for _, k := range fields {
			v := a[k]
			if v == "" || v == "." || v == ".." || len(v) > 1024 || strings.ContainsAny(v, "\r\n\x00") {
				return nil, bad
			}
		}
		allowed = true
	}
	if !allowed {
		return nil, bad
	}
	target := "/proxies/" + url.PathEscape(a["group"])
	switch name {
	case "status":
		ver, err := g.call("GET", "/version", nil)
		if err != nil {
			return nil, err
		}
		cfg, err := g.call("GET", "/configs", nil)
		return mapping{"version": ver["version"], "mode": cfg["mode"], "ipv6": cfg["ipv6"]}, err
	case "list_groups":
		data, err := g.call("GET", "/proxies", nil)
		if err != nil {
			return nil, err
		}
		all, ok := data["proxies"].(mapping)
		if !ok {
			return nil, bad
		}
		groups := mapping{}
		for k, v := range all {
			if p, ok := v.(mapping); ok && p["all"] != nil {
				groups[k] = mapping{"type": p["type"], "now": p["now"], "all": p["all"]}
			}
		}
		return groups, nil
	case "test_node", "test_group", "connectivity":
		config, err := os.ReadFile(g.configPath)
		if err != nil {
			return nil, err
		}
		if name == "connectivity" {
			return g.connectivity(config, true, "")
		}
		catalog, err := g.probeCatalog(config)
		if err != nil {
			return nil, err
		}
		key, prefix := a["node"], "/proxies/"
		if name == "test_group" {
			key, prefix = a["group"], "/group/"
		}
		return g.measure(prefix, key, catalog.target(catalog.chain(key)))
	case "switch_node":
		return g.call("PUT", target, mapping{"name": a["node"]})
	case "unfix_group":
		return g.call("DELETE", target, nil)
	}
	return nil, bad
}

type request struct {
	JSONRPC string
	ID      json.RawMessage
	Method  string
	Params  struct {
		Name, ProtocolVersion string
		Arguments             map[string]string
	}
}

// 仅实现无会话的 Streamable HTTP 请求和响应，不暴露通用控制器转发
func (g gateway) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	if r.URL.Path != "/mcp" {
		http.NotFound(w, r)
		return
	}
	if r.Host != g.address || r.Header.Get("Origin") != "" {
		w.WriteHeader(403)
		return
	}
	if subtle.ConstantTimeCompare([]byte(r.Header.Get("Authorization")), []byte("Bearer "+g.token)) != 1 {
		w.Header().Set("WWW-Authenticate", "Bearer")
		w.WriteHeader(401)
		return
	}
	if r.Method != "POST" {
		w.Header().Set("Allow", "POST")
		w.WriteHeader(405)
		return
	}
	var q request
	if json.NewDecoder(http.MaxBytesReader(w, r.Body, 64<<10)).Decode(&q) != nil || q.JSONRPC != "2.0" {
		w.WriteHeader(400)
		return
	}
	if q.ID == nil {
		w.WriteHeader(202)
		return
	}
	response := mapping{"jsonrpc": "2.0", "id": q.ID}
	switch q.Method {
	case "initialize":
		v := q.Params.ProtocolVersion
		switch v {
		case "2025-03-26", "2025-06-18", "2025-11-25":
		default:
			v = "2025-11-25"
		}
		response["result"] = mapping{"protocolVersion": v, "capabilities": mapping{"tools": mapping{}}, "serverInfo": mapping{"name": "MerlinClash", "version": "1.0"}}
	case "ping":
		response["result"] = mapping{}
	case "tools/list":
		response["result"] = mapping{"tools": g.tools()}
	case "tools/call":
		result, err := g.execute(q.Params.Name, q.Params.Arguments)
		text, _ := json.Marshal(result)
		if err != nil {
			text = []byte("请求未完成，请检查工具权限、参数和核心状态")
		}
		response["result"] = mapping{"isError": err != nil, "content": []mapping{{"type": "text", "text": string(text)}}}
	default:
		response["error"] = mapping{"code": -32601, "message": "Method not found"}
	}
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Cache-Control", "no-store")
	json.NewEncoder(w).Encode(response)
}

func serve(address, config, tokenFile string) error {
	host, port, err := net.SplitHostPort(address)
	ip := net.ParseIP(host)
	if err != nil || ip.To4() == nil || !ip.IsPrivate() || port != "9998" {
		return errors.New("address")
	}
	b, err := os.ReadFile(config)
	if err != nil {
		return errors.New("config")
	}
	m, err := readMap(b)
	if err != nil {
		return errors.New("config")
	}
	endpoint, _ := m["external-controller"].(string)
	controller, _, err := net.SplitHostPort(endpoint)
	if err != nil || (controller != "127.0.0.1" && controller != host) || endpoint == address {
		return errors.New("controller")
	}
	secret, _ := m["secret"].(string)
	token, err := os.ReadFile(tokenFile)
	if err != nil || len(bytes.TrimSpace(token)) != 48 {
		return errors.New("token")
	}
	g := gateway{address: address, token: strings.TrimSpace(string(token)), controller: endpoint,
		secret: secret, write: os.Getenv("MC_WRITE") == "1", configPath: config}
	s := http.Server{Addr: address, Handler: g, ReadHeaderTimeout: 5 * time.Second, ReadTimeout: 10 * time.Second, WriteTimeout: 25 * time.Second, IdleTimeout: 30 * time.Second, MaxHeaderBytes: 8192}
	listener, err := net.Listen("tcp4", address)
	switch {
	case errors.Is(err, syscall.EADDRINUSE):
		return errors.New("port")
	case errors.Is(err, syscall.EADDRNOTAVAIL):
		return errors.New("address")
	case err != nil:
		return err
	}
	// 成功绑定后才通知脚本，进程存在并不代表网关已经就绪
	fmt.Println("ready")
	return s.Serve(listener)
}
