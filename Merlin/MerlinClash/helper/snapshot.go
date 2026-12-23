package main

import (
	"bytes"
	"compress/gzip"
	"context"
	"crypto/rand"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"os"
	"strings"
	"time"
)

// 软件中心一次只能返回 1792 个 Base64 字符，分片必须取自同一次控制器响应
func (t *trafficController) snapshot(compress bool) (mapping, error) {
	rows, result, err := t.connections(trafficRequest{})
	if err != nil {
		return nil, err
	}
	active, err := t.currentRule()
	if err != nil {
		return nil, err
	}
	result["active"], result["items"] = active, rows
	b, err := json.Marshal(result)
	if err != nil || len(b) <= 1344 {
		return result, err
	}
	if compress {
		var tmp bytes.Buffer
		w, _ := gzip.NewWriterLevel(&tmp, gzip.BestSpeed)
		if _, err := w.Write(b); err != nil {
			return nil, err
		}
		if err := w.Close(); err != nil {
			return nil, err
		}
		b = tmp.Bytes()
	}
	var nonce [16]byte
	if _, err := rand.Read(nonce[:]); err != nil {
		return nil, err
	}
	key := fmt.Sprintf("%x", nonce)
	file := t.state + "." + key
	f, err := os.OpenFile(file, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0600)
	if err != nil {
		return nil, err
	}
	_, writeErr := f.Write(b)
	if err := errors.Join(writeErr, f.Close()); err != nil {
		os.Remove(file)
		return nil, err
	}
	return mapping{"snapshot": key, "parts": (len(b) + 1343) / 1344, "gzip": compress}, nil
}

func anomaly(c mapping, row liveRow) string {
	if field(c, "error") != "" || strings.EqualFold(field(c, "status"), "failed") {
		return "连接失败"
	}
	chains, _ := c["chains"].([]any)
	for _, name := range chains {
		switch strings.ToUpper(fmt.Sprint(name)) {
		case "REJECT", "REJECT-DROP":
			return "已拒绝"
		}
	}
	if strings.EqualFold(row.Network, "tcp") && row.Up > 0 && row.Down == 0 {
		start, err := time.Parse(time.RFC3339Nano, field(c, "start"))
		if err == nil && time.Since(start) >= 30*time.Second {
			return "疑似无响应"
		}
	}
	return ""
}

// 只对明确勾选的 ID 逐项操作，绝不调用全量删除接口
func (t *trafficController) closeSelected(ids []string) (mapping, error) {
	if len(ids) == 0 || len(ids) > 20 {
		return nil, errors.New("连接数量无效")
	}
	seen := map[string]bool{}
	for _, id := range ids {
		if !connectionID.MatchString(id) || seen[id] {
			return nil, errors.New("连接编号无效")
		}
		seen[id] = true
	}
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	closed := 0
	for _, id := range ids {
		if _, err := t.callContext(ctx, http.MethodDelete, "/connections/"+id, nil); err == nil {
			closed++
		}
	}
	return mapping{"closed": closed, "failed": len(ids) - closed}, nil
}
