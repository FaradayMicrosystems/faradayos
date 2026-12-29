// FaradayOS: Lithic keeps the tone ladder and lightens the accent for dark mode; CafePlay
// wears the exact FaradayOS orange (#FF7A1A on dark, #E86A12 on light) for selection and
// action, as the FaradayOS style guide sets it.
package look

import (
	"image/color"

	"github.com/ryoku-dev/ryoku/docs/lithic/library/go/palette"
	"github.com/ryoku-dev/ryoku/docs/lithic/library/go/tokens"
)

var (
	faradayOrange      = color.NRGBA{R: 0xFF, G: 0x7A, B: 0x1A, A: 0xFF}
	faradayOrangeLight = color.NRGBA{R: 0xE8, G: 0x6A, B: 0x12, A: 0xFF}
)

func faradayRoles(r palette.Roles) palette.Roles {
	orange := faradayOrange
	if !r.Dark {
		orange = faradayOrangeLight
	}
	r.Gold, r.GoldInk, r.OnGold = orange, orange, palette.InkOn(orange)
	r.Sel, r.OnSel = orange, palette.InkOn(orange)
	r.OnSel2 = palette.Mix(r.OnSel, r.Sel, tokens.AlphaOnSel2)
	return r
}
