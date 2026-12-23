package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

func TestDynamicProbes(t *testing.T) {
	config := []byte(`
base: &local
  url: "https://local-check.example/check?q=private"
proxy-groups:
  - {name: 家庭, <<: *local}
  - {name: 错误}
  - {name: 选择}
  - {name: 嵌套}
proxy-providers:
  订阅:
    url: https://subscription.example/download
    health-check: {enable: true, url: 'https://remote-check.example/ping?source=one&code=two'}
`)
	var probes atomic.Int32
	controller := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != "GET" {
			t.Error("检测不应改变配置")
		}
		switch r.URL.Path {
		case "/proxies":
			json.NewEncoder(w).Encode(mapping{"proxies": mapping{
				"GLOBAL": mapping{"type": "Selector", "now": "DIRECT"},
				"家庭":     mapping{"type": "Selector", "now": "DIRECT"},
				"错误":     mapping{"type": "Selector", "now": "错误"},
				"DIRECT": mapping{"type": "Direct"},
				"选择":     mapping{"type": "Selector", "now": "嵌套"},
				"嵌套":     mapping{"type": "URLTest", "now": "出口 A"},
				"出口 A":   mapping{"type": "Vmess", "provider-name": "订阅"},
			}})
		case "/configs":
			json.NewEncoder(w).Encode(mapping{"mode": "rule"})
		case "/proxies/DIRECT/delay":
			probes.Add(1)
			if r.URL.Query().Get("url") != "https://local-check.example/check?q=private" {
				t.Error("直连测速地址不匹配")
			}
			w.Write([]byte(`{"delay":23}`))
		case "/proxies/出口 A/delay":
			probes.Add(1)
			if r.URL.Query().Get("url") != "https://remote-check.example/ping?source=one&code=two" {
				t.Error("代理测速地址不匹配")
			}
			w.WriteHeader(504)
			w.Write([]byte(`{"message":"timeout private"}`))
		default:
			t.Error("意外请求", r.URL.Path)
		}
	}))
	defer controller.Close()
	g := gateway{controller: strings.TrimPrefix(controller.URL, "http://")}
	plan, err := g.connectivity(config, false, "")
	if err != nil || plan["id"] == nil || probes.Load() != 0 {
		t.Fatal(plan, err)
	}
	result, err := g.connectivity(config, true, plan["id"].(string))
	if err != nil || probes.Load() != 2 {
		t.Fatal(result, err)
	}
	rows := result["rows"].([]probeRow)
	if rows[0].Delay != 23 || rows[1].Path != "选择 → 嵌套 → 出口 A" || rows[1].Failure != "测速超时" || rows[2].Skip == "" {
		t.Fatal(rows)
	}
	raw, _ := json.Marshal(result)
	if strings.Contains(string(raw), "private") || strings.Contains(string(raw), "download") {
		t.Fatal("不应暴露地址参数或订阅地址")
	}
}

func TestNoAssumedTargetOrProxy(t *testing.T) {
	for _, raw := range []string{"", "file:///test", "https://name:password@test.example/a", "http://127.0.0.1:9090/", "http://[::1]/", "http://192.168.0.1/"} {
		if testURL(raw) != "" {
			t.Fatal("不应使用该地址", raw)
		}
	}
	c := probeCatalog{nodes: mapping{"DIRECT": mapping{"type": "Direct"}, "组": mapping{"type": "Selector", "now": "DIRECT"}, "禁止": mapping{"type": "Reject"}}}
	d, p := c.paths()
	if d == nil || p != nil || c.target(d) != "" || c.chain("禁止") != nil || c.chain("丢失") != nil {
		t.Fatal(d, p)
	}
	for _, mode := range []string{"direct", "global"} {
		if u, _ := routeProxy(mapping{"mode": mode, "port": 1234}, ""); u != nil {
			t.Fatal("模式不符仍发送规则测试")
		}
	}
}

func TestAnomalyAndBatchBoundaries(t *testing.T) {
	item := mapping{"start": time.Now().Add(-time.Minute).Format(time.RFC3339Nano), "upload": float64(30), "metadata": mapping{"network": "tcp"}}
	if connectionRow(item).Issue != "疑似无响应" {
		t.Fatal("未识别疑似无响应")
	}
	item["download"] = float64(12)
	if connectionRow(item).Issue != "" {
		t.Fatal("正常连接被标为异常")
	}
	item["chains"] = []any{"REJECT", "group"}
	if connectionRow(item).Issue != "已拒绝" {
		t.Fatal("拒绝未识别")
	}
	var calls atomic.Int32
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		calls.Add(1)
		if r.Method != "DELETE" || r.URL.Path == "/connections" {
			t.Error("不允许断开全部")
		}
		if r.URL.Path == "/connections/b" {
			w.WriteHeader(503)
			return
		}
		w.WriteHeader(204)
	}))
	defer server.Close()
	tc := trafficController{gateway: gateway{controller: strings.TrimPrefix(server.URL, "http://")}}
	for _, ids := range [][]string{nil, {"a", "a"}, {"a", "../b"}, {"a", ""}} {
		if _, err := tc.closeSelected(ids); err == nil {
			t.Fatal("未校验", ids)
		}
	}
	if calls.Load() != 0 {
		t.Fatal("无效输入不能产生部分执行")
	}
	res, err := tc.closeSelected([]string{"a", "b"})
	if err != nil || res["closed"] != 1 || res["failed"] != 1 {
		t.Fatal(res, err)
	}
}
