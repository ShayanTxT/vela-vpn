package main

import (
	"archive/zip"
	"bytes"
	"os"
	"path/filepath"
	"testing"
)

func TestExtractAttachedZipWithExecutablePrefix(t *testing.T) {
	tmp := t.TempDir()
	sfxPath := filepath.Join(tmp, "stub-sfx.exe")
	targetDir := filepath.Join(tmp, "out")

	var zipBuf bytes.Buffer
	zw := zip.NewWriter(&zipBuf)
	f, err := zw.Create("data/hello.txt")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := f.Write([]byte("vela-payload")); err != nil {
		t.Fatal(err)
	}
	if err := zw.Close(); err != nil {
		t.Fatal(err)
	}

	// Simulate appending ZIP archive to an executable stub prefix.
	prefix := bytes.Repeat([]byte("MZ"), 512)
	combined := append(prefix, zipBuf.Bytes()...)
	if err := os.WriteFile(sfxPath, combined, 0o600); err != nil {
		t.Fatal(err)
	}

	if err := extractAttachedZip(sfxPath, targetDir); err != nil {
		t.Fatalf("extractAttachedZip failed: %v", err)
	}

	got, err := os.ReadFile(filepath.Join(targetDir, "data", "hello.txt"))
	if err != nil {
		t.Fatal(err)
	}
	if string(got) != "vela-payload" {
		t.Fatalf("expected vela-payload, got %q", string(got))
	}
}
