class_name UiKit
extends RefCounted
## Shared look for menus and HUD: graphite panels, muted off-white type, one warm accent.

const INK := Color("#0d0f12")
const PANEL := Color("#15181d")
const LINE := Color("#2b3037")
const TEXT := Color("#d9d6cd")
const DIM := Color("#8c8f92")
const ACCENT := Color("#e0a04a")
const ALERT := Color("#d2563c")
static var _theme: Theme
static func font(w := "Medium") -> Font: return load("res://assets/fonts/BarlowCondensed-%s.ttf" % w)

static func box(bg: Color, border := Color.TRANSPARENT, pad := 14, left := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = bg; s.border_color = border; s.set_border_width_all(1 if border.a > 0.0 else 0); s.set_corner_radius_all(2); s.content_margin_left = pad; s.content_margin_right = pad; s.content_margin_top = pad * 0.55; s.content_margin_bottom = pad * 0.55
	if left: s.border_width_left = left
	return s

static func theme() -> Theme:
	if _theme: return _theme
	var t := Theme.new(); t.default_font = font(); t.default_font_size = 22
	for c in ["Button", "OptionButton"]:
		t.set_stylebox("normal", c, box(Color(PANEL, 0.88), LINE)); t.set_stylebox("hover", c, box(Color("#1f242b"), Color("#4a525c"))); t.set_stylebox("pressed", c, box(Color("#252b33"), ACCENT)); t.set_stylebox("focus", c, box(Color.TRANSPARENT, ACCENT)); t.set_stylebox("disabled", c, box(Color(PANEL, 0.5), Color(LINE, 0.5)))
		t.set_color("font_color", c, TEXT); t.set_color("font_hover_color", c, Color.WHITE); t.set_color("font_focus_color", c, Color.WHITE); t.set_color("font_pressed_color", c, ACCENT); t.set_color("font_disabled_color", c, Color("#5b5f64"))
	t.set_color("font_color", "Label", TEXT); t.set_color("font_color", "CheckButton", TEXT)
	t.set_stylebox("panel", "PanelContainer", box(Color(INK, 0.93), LINE, 26)); t.set_stylebox("panel", "PopupMenu", box(PANEL, LINE))
	t.set_constant("separation", "VBoxContainer", 10); t.set_constant("separation", "HBoxContainer", 12)
	_theme = t; return t

static func label(txt: String, size := 22, col := TEXT, weight := "Medium") -> Label:
	var l := Label.new(); l.text = txt; l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col); l.add_theme_font_override("font", font(weight)); return l

static func button(txt: String, fn: Callable, min_w := 0.0) -> Button:
	var b := Button.new(); b.text = txt; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size = Vector2(min_w, 44); b.pressed.connect(fn); return b

static func clock(s: float) -> String:
	if s < 0.0 or s == INF: return "--:--.--"
	return "%d:%05.2f" % [int(s / 60.0), fmod(s, 60.0)]
