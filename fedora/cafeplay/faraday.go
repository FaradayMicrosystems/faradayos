// FaradayOS: CafePlay wears the FaradayOS palette (navy surfaces, orange accent, see
// design/faradayos-style-guide.md). Lithic reads a host palette from LITHIC_PALETTE_JSON
// when LITHIC_MODE is follow; set both before the window reads the desktop's look,
// unless the person running CafePlay set them already.
package main

import (
	_ "embed"
	"os"
	"path/filepath"
)

//go:embed faraday-palette.json
var faradayPalette []byte

func init() {
	if os.Getenv("LITHIC_MODE") != "" || os.Getenv("LITHIC_PALETTE_JSON") != "" {
		return
	}
	dir, err := os.UserCacheDir()
	if err != nil {
		return
	}
	dir = filepath.Join(dir, "cafeplay")
	if os.MkdirAll(dir, 0o700) != nil {
		return
	}
	path := filepath.Join(dir, "faraday-palette.json")
	if os.WriteFile(path, faradayPalette, 0o600) != nil {
		return
	}
	_ = os.Setenv("LITHIC_MODE", "follow")
	_ = os.Setenv("LITHIC_PALETTE_JSON", path)
}
