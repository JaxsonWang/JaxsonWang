package main

import (
	"errors"
	"fmt"
	"net"
	"os"
	"strconv"
	"strings"
)

// 一次读取已经组装完成的运行配置，只输出启动脚本需要的字段，不回写 YAML
func startupPorts(path string) error {
	data, err := os.ReadFile(path)
	if err != nil {
		return err
	}
	cfg, err := readMap(data)
	if err != nil {
		return err
	}
	_, controller, err := net.SplitHostPort(field(cfg, "external-controller"))
	if err != nil {
		return errors.New("控制器地址无效")
	}
	port, err := number(controller, 0)
	if err != nil {
		return err
	}
	ports := []string{}
	for _, key := range []string{"port", "socks-port", "mixed-port", "redir-port", "tproxy-port"} {
		v := cfg[key]
		if key == "redir-port" && (v == nil || v == 0 || v == "0") {
			listeners, _ := cfg["listeners"].([]any)
			for _, listener := range listeners {
				m, _ := listener.(mapping)
				if field(m, "name") == "merlinclash-redir" {
					v = m["port"]
					break
				}
			}
		}
		if v == nil || v == "0" || v == 0 {
			ports = append(ports, "null")
			continue
		}
		n, err := number(v, 0)
		if err != nil {
			return fmt.Errorf("%s 无效", key)
		}
		ports = append(ports, strconv.Itoa(n))
	}

	mark := uint64(256)
	if cfg["routing-mark"] != nil {
		mark, err = strconv.ParseUint(fmt.Sprint(cfg["routing-mark"]), 0, 32)
		if err != nil {
			return errors.New("路由标记无效")
		}
	}
	dns, _ := cfg["dns"].(mapping)
	mode, listen, fake6 := "rh", "-", "-"
	if field(dns, "enhanced-mode") == "fake-ip" {
		mode = "fi"
	}
	if dns["enable"] == true && field(dns, "listen") != "" {
		listen = field(dns, "listen")
		if strings.ContainsAny(listen, " \t\n\r") {
			return errors.New("DNS 监听地址无效")
		}
	}
	if value := field(dns, "fake-ip-range6"); value != "" {
		if ip, _, err := net.ParseCIDR(value); err == nil && ip.To4() == nil {
			fake6 = value
		}
	}
	fmt.Printf("%s %d %d %s %s %s\n", strings.Join(ports, " "), port, mark, mode, listen, fake6)
	return nil
}
