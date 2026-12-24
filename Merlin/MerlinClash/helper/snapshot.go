package main

import (
	"bufio"
	"compress/gzip"
	"context"
	"crypto/rand"
	"encoding/json"
	"errors"
	"fmt"
	"io"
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
	result["active"] = active
	// 每行仅固定字段就超过 90 字节，大列表无需整份编码来判断能否直接返回
	if len(rows) <= 1344/90 {
		result["items"] = rows
		b, err := json.Marshal(result)
		if err != nil || len(b) <= 1344 {
			return result, err
		}
		delete(result, "items")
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
	var writeErr error
	if compress {
		w, _ := gzip.NewWriterLevel(f, gzip.BestSpeed)
		writeErr = errors.Join(writeSnapshot(w, result, rows), w.Close())
	} else {
		writeErr = writeSnapshot(f, result, rows)
	}
	info, statErr := f.Stat()
	if err := errors.Join(writeErr, statErr, f.Close()); err != nil {
		os.Remove(file)
		return nil, err
	}
	return mapping{"snapshot": key, "parts": (info.Size() + 1343) / 1344, "gzip": compress}, nil
}

// 排序后逐行写入同一份快照，避免同时持有完整 JSON 和压缩副本
func writeSnapshot(dst io.Writer, meta mapping, rows []liveRow) error {
	header, err := json.Marshal(meta)
	if err != nil {
		return err
	}
	w := bufio.NewWriter(dst)
	w.Write(header[:len(header)-1])
	w.WriteString(`,"items":[`)
	encoder := json.NewEncoder(w)
	for i := range rows {
		if i != 0 {
			w.WriteByte(',')
		}
		if err := encoder.Encode(&rows[i]); err != nil {
			return err
		}
	}
	w.WriteString("]}")
	return w.Flush()
}

func anomaly(c connection, row liveRow) string {
	if c.Error != "" || strings.EqualFold(c.Status, "failed") {
		return "连接失败"
	}
	for _, name := range c.Chains {
		switch strings.ToUpper(name) {
		case "REJECT", "REJECT-DROP":
			return "已拒绝"
		}
	}
	if strings.EqualFold(row.Network, "tcp") && row.Up > 0 && row.Down == 0 {
		start, err := time.Parse(time.RFC3339Nano, c.Start)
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
