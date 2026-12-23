package main

import (
	"crypto/rand"
	"encoding/base64"
	"errors"
	"fmt"
	"io"
	"os"
	"strconv"
	"time"
)

// 编码后每段最多 1792 字节，给软件中心的 JSON 响应留出空间
func readChunk(path, index string) error {
	const chunkSize = 1344
	n, err := strconv.ParseUint(index, 10, 32)
	if err != nil {
		return err
	}
	f, err := os.Open(path)
	if err != nil {
		return err
	}
	defer f.Close()
	data, err := io.ReadAll(io.NewSectionReader(f, int64(n)*chunkSize, chunkSize))
	if err != nil {
		return err
	}
	if len(data) == 0 {
		return io.EOF
	}
	_, err = fmt.Print(base64.StdEncoding.EncodeToString(data))
	return err
}

func run(args []string) error {
	switch {
	case len(args) == 7 && args[0] == "diagnostics":
		return bundle(args[1], args[2], args[3], args[4], args[5], args[6])
	case len(args) == 2 && args[0] == "sections":
		return sectionIndex(args[1])
	case len(args) == 5 && args[0] == "merge-section":
		return replaceSection(args[1], args[2], args[3], args[4])
	case len(args) == 2 && args[0] == "ports":
		return startupPorts(args[1])
	case len(args) == 2 && args[0] == "wait-us":
		us, err := strconv.Atoi(args[1])
		if err != nil || us < 1 || us > 1000000 {
			return errors.New("等待时间无效")
		}
		time.Sleep(time.Duration(us) * time.Microsecond)
		return nil
	case len(args) == 2 && args[0] == "random":
		size, err := strconv.Atoi(args[1])
		if err != nil || (size != 16 && size != 24) {
			return errors.New("随机值长度无效")
		}
		data := make([]byte, size)
		if _, err = rand.Read(data); err != nil {
			return err
		}
		_, err = fmt.Printf("%x", data)
		return err
	case len(args) == 6 && args[0] == "traffic":
		return traffic(args[1:])
	case len(args) == 5 && args[0] == "render":
		return render(args[1], args[2], args[3], args[4])
	case len(args) == 3 && args[0] == "chunk":
		return readChunk(args[1], args[2])
	case len(args) == 4 && args[0] == "serve":
		return serve(args[1], args[2], args[3])
	case len(args) == 1 && args[0] == "version":
		fmt.Println("MerlinClash helper 1")
		return nil
	}
	return errors.New("参数错误")
}

func main() {
	if err := run(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
