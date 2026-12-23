package main

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"strconv"
	"strings"

	"gopkg.in/yaml.v3"
)

type mapping = map[string]any

// 保留源文件字节，只在需要适配路由器或用户明确添加覆盖时生成运行副本
func readMap(data []byte) (mapping, error) {
	d := yaml.NewDecoder(bytes.NewReader(data))
	var config mapping
	if err := d.Decode(&config); err != nil || config == nil {
		return nil, errors.New("YAML 顶层必须是映射")
	}
	var extra any
	if d.Decode(&extra) != io.EOF {
		return nil, errors.New("只支持一个 YAML 文档")
	}
	return config, nil
}

func number(v any, defaultPort int) (int, error) {
	if v == nil || v == 0 {
		return defaultPort, nil
	}
	n, err := strconv.Atoi(fmt.Sprint(v))
	if err != nil || n < 1 || n > 65535 {
		return 0, errors.New("端口无效")
	}
	return n, nil
}

func adapt(c mapping, lan, secret, mode string, router bool) ([]string, error) {
	var changes []string
	set := func(k string, v any) {
		if c[k] != v {
			c[k] = v
			changes = append(changes, k)
		}
	}
	if net.ParseIP(lan).To4() == nil {
		return nil, errors.New("LAN 地址无效")
	}
	host, port := lan, "9990"
	if raw, ok := c["external-controller"]; ok && raw != "" {
		var err error
		host, port, err = net.SplitHostPort(fmt.Sprint(raw))
		if err != nil {
			return nil, errors.New("external-controller 格式无效")
		}
		switch host {
		case "", "0.0.0.0", "::":
			host = lan
		case lan, "127.0.0.1":
		default:
			return nil, errors.New("控制器只支持本机或当前 LAN 地址")
		}
	}
	if _, err := number(port, 0); err != nil {
		return nil, err
	}
	set("external-controller", net.JoinHostPort(host, port))
	if c["secret"] == nil || c["secret"] == "" {
		if secret == "" && host != "127.0.0.1" {
			return nil, errors.New("请配置控制器密码")
		}
		if secret != "" {
			set("secret", secret)
		}
	}
	if c["external-ui"] == nil {
		set("external-ui", "dashboard")
	}
	if c["external-ui"] == "dashboard" && c["external-ui-name"] == nil {
		set("external-ui-name", "zashboard")
	}
	if mode == "off" {
		return changes, nil
	}
	if tun, ok := c["tun"].(mapping); ok && tun["enable"] == true {
		tun["enable"] = false
		changes = append(changes, "tun.enable")
	}
	if dns, ok := c["dns"].(mapping); ok && dns["enable"] == true {
		if dns["listen"] == nil || dns["listen"] == "" {
			dns["listen"] = "127.0.0.1:23453"
			changes = append(changes, "dns.listen")
		}
	}
	if router {
		n, err := strconv.ParseUint(fmt.Sprint(c["routing-mark"]), 0, 32)
		if c["routing-mark"] == nil || n == 0 && err == nil {
			set("routing-mark", 256)
		} else if err != nil || n == 0x2333 || n == 0x1111 {
			return nil, errors.New("routing-mark 无效或与透明代理标记冲突")
		}
	}
	if mode == "closed" || mode == "udp" {
		n, err := number(c["redir-port"], 23457)
		if err != nil {
			return nil, err
		}
		if c["allow-lan"] != true || c["bind-address"] == "127.0.0.1" {
			// 独立的透明入口不改变 HTTP、SOCKS 或 mixed 的监听范围
			listeners, _ := c["listeners"].([]any)
			for _, v := range listeners {
				if m, ok := v.(mapping); ok && m["name"] == "merlinclash-redir" {
					return nil, errors.New("透明监听器名称冲突")
				}
			}
			c["listeners"] = append(listeners, mapping{"name": "merlinclash-redir", "type": "redir", "listen": "0.0.0.0", "port": n})
			delete(c, "redir-port")
			changes = append(changes, "redir-port → listeners.merlinclash-redir")
		} else {
			set("redir-port", n)
		}
	}
	if mode != "closed" {
		n, err := number(c["tproxy-port"], 23458)
		if err != nil {
			return nil, err
		}
		set("tproxy-port", n)
	}
	return changes, nil
}

// 节点仅加入用户指定的组，不重写订阅、默认组或 MATCH
func appendNodes(c mapping, data []byte) error {
	extra, err := readMap(data)
	if err != nil {
		return err
	}
	for k := range extra {
		if k != "proxies" && k != "groups" {
			return errors.New("独立节点仅支持 proxies 和 groups")
		}
	}
	nodes, ok := extra["proxies"].([]any)
	if !ok || len(nodes) == 0 {
		return errors.New("节点列表为空")
	}
	current, _ := c["proxies"].([]any)
	names := map[string]bool{}
	var added []any
	for i, n := range append(current, nodes...) {
		node, _ := n.(mapping)
		name, _ := node["name"].(string)
		if name == "" || names[name] {
			return errors.New("节点名为空或重复")
		}
		names[name] = true
		if i >= len(current) {
			added = append(added, name)
		}
	}
	groups, ok := extra["groups"].([]any)
	if !ok && extra["groups"] != nil {
		return errors.New("groups 应为策略组名称列表")
	}
	available, _ := c["proxy-groups"].([]any)
	for _, v := range groups {
		name, ok := v.(string)
		if !ok || name == "" {
			return errors.New("策略组名称无效")
		}
		found := false
		for _, item := range available {
			g, _ := item.(mapping)
			if g["name"] == name {
				members, _ := g["proxies"].([]any)
				g["proxies"] = append(members, added...)
				found = true
				break
			}
		}
		if !found {
			return errors.New("目标策略组不存在")
		}
	}
	c["proxies"] = append(current, nodes...)
	return nil
}

func render(src, dst, nodes, report string) error {
	raw, err := os.ReadFile(src)
	if err != nil {
		return err
	}
	c, err := readMap(raw)
	if err != nil {
		return err
	}
	changes := []string{}
	if os.Getenv("MC_LOCAL") == "1" {
		changes, err = adapt(c, os.Getenv("MC_LAN"), os.Getenv("MC_SECRET"), os.Getenv("MC_MODE"), os.Getenv("MC_ROUTER") == "1")
		if err != nil {
			return err
		}
	}
	data, err := os.ReadFile(nodes)
	if err != nil && !os.IsNotExist(err) {
		return err
	}
	if len(bytes.TrimSpace(data)) > 0 {
		if err := appendNodes(c, data); err != nil {
			return err
		}
		changes = append(changes, "proxies / proxy-groups")
	}
	if len(changes) > 0 {
		raw, err = yaml.Marshal(c)
		if err != nil {
			return err
		}
	}
	if err = os.WriteFile(report, []byte(strings.Join(changes, " · ")), 0600); err != nil {
		return err
	}
	return os.WriteFile(dst, raw, 0600)
}
