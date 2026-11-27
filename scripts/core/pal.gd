class_name Pal
extends RefCounted
## The Last Lighthouse palette. The four blueprint tokens are OCEAN, LANTERN,
## MIST and PAPER; everything else is derived from them. Important states
## also carry their own shapes (a flare, a ! ring, a tick), never colour alone.

const OCEAN := Color("10263C")
const LANTERN := Color("F7CE87")
const MIST := Color("99B2C6")
const PAPER := Color("F4F0E7")

const OCEAN_DEEP := Color("091827")
const OCEAN_SOFT := Color("1B3A56")
const OCEAN_PALE := Color("2D5577")
const LANTERN_DEEP := Color("E0A54E")
const LANTERN_PALE := Color("FCE9C2")
const MIST_DEEP := Color("6F8BA2")
const PAPER_DEEP := Color("E3DCCB")
const INK := Color("1F2A36")         # text on paper
const INK_SOFT := Color("5B6875")
const FOAM := Color("DCE8F0")
const ROCK := Color("3A3F47")
const RUST := Color("D9694A")        # danger: a reef warning, a wreck
const SEA_GREEN := Color("5FB39A")   # safe: brought home
const FLARE := Color("FF8A5C")
const WHITE := Color("FFFFFF")


static func ui() -> Dictionary:
	return {
		"bg": OCEAN,
		"surface": PAPER,
		"surface_alt": PAPER_DEEP,
		"primary": LANTERN,
		"on_primary": INK,
		"accent": OCEAN_PALE,
		"on_accent": PAPER,
		"text": INK,
		"text_dim": INK_SOFT,
		"danger": RUST,
		"success": SEA_GREEN,
		"outline": Color(0, 0, 0, 0.12),
	}
