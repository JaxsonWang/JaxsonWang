package main

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"os"
	"slices"
	"strings"

	"gopkg.in/yaml.v3"
)

type section struct {
	name       string
	start, end int
}

var errSection = errors.New("分区边界变化，请改用完整 YAML 编辑")

// 只用语法树确定顶层键的位置，避免重新编码时丢失注释、锚点、引号和换行
func sections(data []byte) ([]section, error) {
	var doc yaml.Node
	d := yaml.NewDecoder(bytes.NewReader(data))
	if d.Decode(&doc) != nil || len(doc.Content) != 1 || d.Decode(new(yaml.Node)) != io.EOF {
		return nil, errSection
	}
	root := doc.Content[0]
	if root.Kind != yaml.MappingNode || root.Style&yaml.FlowStyle != 0 {
		return nil, errSection
	}
	lines := []int{0}
	for i, c := range data {
		if c == '\n' {
			lines = append(lines, i+1)
		}
	}
	var parts []section
	seen := map[string]bool{}
	for i := 0; i < len(root.Content); i += 2 {
		k := root.Content[i]
		if k.Kind != yaml.ScalarNode || k.Column != 1 || k.Line < 1 || k.Line > len(lines) || seen[k.Value] {
			return nil, errSection
		}
		seen[k.Value] = true
		start := lines[k.Line-1]
		if start == 0 && bytes.HasPrefix(data, []byte{0xef, 0xbb, 0xbf}) {
			start = 3
		}
		if start >= len(data) || data[start] == '?' {
			return nil, errSection
		}
		if len(parts) > 0 {
			parts[len(parts)-1].end = start
		}
		parts = append(parts, section{k.Value, start, len(data)})
	}
	// 下一段开头的注释及文档结束标记保留在原文件中
	for i, p := range parts {
		end := p.end
		for end > p.start {
			j := end
			if data[j-1] == '\n' {
				j--
			}
			line := bytes.LastIndexByte(data[p.start:j], '\n') + 1 + p.start
			b := data[line:j]
			if len(bytes.TrimSpace(b)) != 0 && b[0] != '#' && !bytes.Equal(bytes.TrimSpace(b), []byte("...")) {
				break
			}
			end = line
		}
		if end <= p.start {
			return nil, errSection
		}
		parts[i].end = end
	}
	return parts, nil
}

func sectionIndex(path string) error {
	data, err := os.ReadFile(path)
	if err != nil {
		return err
	}
	parts, err := sections(data)
	if err != nil {
		return err
	}
	var out strings.Builder
	for _, p := range parts {
		switch p.name {
		case "dns", "proxies", "proxy-groups", "proxy-providers", "rules", "rule-providers", "sub-rules", "sniffer", "hosts", "tun", "listeners", "profile", "ntp", "fallback-filter", "tunnels":
			fmt.Fprintf(&out, "|%s:%d:%d", p.name, p.start, p.end)
		}
	}
	fmt.Print("sections" + out.String())
	return nil
}

func mergeSection(data, edit []byte, key string) ([]byte, error) {
	parts, err := sections(data)
	if err != nil {
		return nil, err
	}
	idx := slices.IndexFunc(parts, func(p section) bool { return p.name == key })
	if idx < 0 || len(bytes.TrimSpace(edit)) == 0 {
		return nil, errSection
	}
	p := parts[idx]
	if p.end < len(data) && !bytes.HasSuffix(edit, []byte("\n")) {
		if bytes.HasSuffix(data[:p.end], []byte("\r\n")) {
			edit = append(edit, '\r')
		}
		edit = append(edit, '\n')
	}
	result := bytes.Join([][]byte{data[:p.start], edit, data[p.end:]}, nil)
	if len(result) > 4<<20 {
		return nil, errors.New("文件超过 4 MB")
	}
	after, err := sections(result)
	if err != nil || len(after) != len(parts) {
		return nil, errSection
	}
	for i, original := range parts {
		if after[i].name != original.name {
			return nil, errSection
		}
	}
	return result, nil
}

func replaceSection(path, edit, key, dest string) error {
	original, err := os.ReadFile(path)
	if err != nil {
		return err
	}
	change, err := os.ReadFile(edit)
	if err != nil {
		return err
	}
	result, err := mergeSection(original, change, key)
	if err != nil {
		return err
	}
	return os.WriteFile(dest, result, 0600)
}
