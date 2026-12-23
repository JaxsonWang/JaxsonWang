package main

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestMCPIsolation(t *testing.T) {
	g := gateway{address: "192.168.1.1:9998", token: "fixture"}
	rpc := func(method, token, origin string) *httptest.ResponseRecorder {
		req := httptest.NewRequest("POST", "http://"+g.address+"/mcp", strings.NewReader(fmt.Sprintf("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":%q}", method)))
		req.Header.Set("Authorization", "Bearer "+token)
		req.Header.Set("Origin", origin)
		out := httptest.NewRecorder()
		g.ServeHTTP(out, req)
		return out
	}
	if rpc("initialize", "invalid", "").Code != 401 || rpc("initialize", g.token, "https://example.org").Code != 403 {
		t.Fatal("访问限制失效")
	}
	if !strings.Contains(rpc("initialize", g.token, "").Body.String(), "protocolVersion") {
		t.Fatal("初始化失败")
	}
	if strings.Contains(rpc("tools/list", g.token, "").Body.String(), "switch_node") {
		t.Fatal("只读网关暴露控制工具")
	}
	args := map[string]string{"group": "Main", "node": "DIRECT"}
	if _, err := g.execute("switch_node", args); err == nil {
		t.Fatal("只读模式允许切换")
	}
	g.write = true
	if len(g.tools()) != 7 {
		t.Fatal("工具不完整")
	}
	backend := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/proxies/Main" || r.Method != "PUT" || r.Header.Get("Authorization") != "Bearer core-token" {
			t.Error("控制器请求不正确")
		}
		var body map[string]string
		if json.NewDecoder(r.Body).Decode(&body) != nil || body["name"] != "DIRECT" {
			t.Error("节点选择不正确")
		}
		w.WriteHeader(204)
	}))
	defer backend.Close()
	g.controller = strings.TrimPrefix(backend.URL, "http://")
	g.secret = "core-token"
	if _, err := g.execute("switch_node", args); err != nil {
		t.Fatal(err)
	}
	if _, err := g.execute("custom", nil); err == nil {
		t.Fatal("只允许已注册的工具")
	}
}

func TestNoOverlay(t *testing.T) {
	t.Setenv("MC_LOCAL", "1")
	t.Setenv("MC_MODE", "off")
	t.Setenv("MC_LAN", "192.168.1.1")
	dir := t.TempDir()
	src := filepath.Join(dir, "source.yaml")
	dst := filepath.Join(dir, "runtime.yaml")
	text := "# preserve layout\nexternal-controller: 127.0.0.1:9090\nexternal-ui: dashboard\nexternal-ui-name: zashboard\ntun: {enable: true}\n"
	if err := os.WriteFile(src, []byte(text), 0600); err != nil {
		t.Fatal(err)
	}
	if err := render(src, dst, src+".nodes", src+".diff"); err != nil {
		t.Fatal(err)
	}
	data, err := os.ReadFile(dst)
	if err != nil || string(data) != text {
		t.Fatal("无需适配时运行副本必须与原文相同")
	}
}

func TestTrafficBoundaries(t *testing.T) {
	for _, id := range []string{"", "../", "a/b", "a?x=1"} {
		if _, err := (&trafficController{}).executeTraffic("close", trafficRequest{ID: id}); err == nil {
			t.Fatalf("unexpected connection ID %s", id)
		}
	}
	items := make([]any, 25)
	for i := range items {
		items[i] = connectionRow(mapping{
			"id": fmt.Sprint(i), "rulePayload": strings.Repeat("测试", 150),
			"metadata": mapping{"sourceIP": "192.0.2.1", "host": "test.example"},
		})
	}
	for offset := 0; offset < len(items); {
		page, err := livePage(mapping{"count": len(items)}, items, offset)
		if err != nil {
			t.Fatal(err)
		}
		rows := page["items"].([]any)
		b, err := json.Marshal(page)
		if err != nil || len(b) > 1344 || len(rows) == 0 || rows[0].(liveRow).ID != fmt.Sprint(offset) {
			t.Fatalf("invalid page at %d", offset)
		}
		offset += len(rows)
	}
}

func TestConnectionRowPreservesLongColumns(t *testing.T) {
	payload := strings.Repeat("(DOMAIN-SUFFIX,example.org),", 10)
	group := strings.Repeat("策略组", 20)
	row := connectionRow(mapping{
		"rule":        "AND",
		"rulePayload": payload,
		"chains":      []any{"DIRECT", group},
	})
	if row.Rule != "AND "+payload || row.Chain != group+" → DIRECT" {
		t.Fatal("实时连接快照必须保留完整规则和出口，供拖动列宽后查看")
	}
}
