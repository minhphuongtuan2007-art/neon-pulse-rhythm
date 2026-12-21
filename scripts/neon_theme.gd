class_name NeonTheme
extends RefCounted

# osu! × Neon Futuristic Fusion Palette (WCAG AA verified on #0A0D1A / #11162B)
const COL_BG_VOID: Color = Color("#0A0D1A")
const COL_SURFACE: Color = Color("#11162B")
const COL_SURFACE_ALT: Color = Color("#1A2140")
const COL_BORDER_DIM: Color = Color("#2B355E")
const COL_PINK: Color = Color("#FF66AA")      # osu! signature hot pink
const COL_CYAN: Color = Color("#00F0FF")      # Neon Pulse electric cyan
const COL_AMBER: Color = Color("#FFD60A")     # Volt amber (combo / SS / record)
const COL_VIOLET: Color = Color("#B026FF")    # Cyber violet (settings / B rank)
const COL_EMERALD: Color = Color("#00F5A0")   # Clear / Great / Easy
const COL_MINT: Color = COL_EMERALD           # Alias for backwards compatibility
const COL_MAGENTA: Color = COL_PINK           # Alias aligned to osu! pink
const COL_CRIMSON: Color = Color("#FF2E63")   # Miss / Low HP / Red Shield
const COL_WHITE: Color = Color("#F5F7FF")
const COL_TEXT_MUTED: Color = Color("#A7B4D6")


static func make_panel_style(border_col: Color, border_w: int = 2, bg_alpha: float = 0.93, pad_x: float = 20.0, pad_y: float = 14.0) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(COL_SURFACE.r, COL_SURFACE.g, COL_SURFACE.b, bg_alpha)
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.shadow_color = Color(border_col.r, border_col.g, border_col.b, 0.22)
	sb.shadow_size = 14
	return sb


static func make_card_style(border_col: Color = COL_BORDER_DIM, bg_alpha: float = 0.85, pad_x: float = 14.0, pad_y: float = 10.0) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(COL_SURFACE_ALT.r, COL_SURFACE_ALT.g, COL_SURFACE_ALT.b, bg_alpha)
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func make_osu_banner_style(accent: Color, bg_alpha: float = 0.94, pad_x: float = 16.0, pad_y: float = 12.0) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(COL_SURFACE.r, COL_SURFACE.g, COL_SURFACE.b, bg_alpha)
	sb.border_color = accent
	sb.border_width_left = 5
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(10)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func make_badge_style(accent: Color, bg_alpha: float = 0.22) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(accent.r, accent.g, accent.b, bg_alpha)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.88)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 9.0
	sb.content_margin_right = 9.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	return sb


static func make_button_style(bg: Color, border: Color, border_w: int = 2, radius: int = 10) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	return sb


static func make_osu_pill_style(accent: Color, filled: bool = false, radius: int = 12) -> StyleBoxFlat:
	var bg: Color = Color(accent.r * 0.28, accent.g * 0.28, accent.b * 0.28, 0.96) if filled else Color(COL_SURFACE.r, COL_SURFACE.g, COL_SURFACE.b, 0.92)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = accent
	sb.border_width_left = 5
	sb.border_width_top = 1 if not filled else 2
	sb.border_width_right = 1 if not filled else 2
	sb.border_width_bottom = 1 if not filled else 2
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	return sb


static func make_focus_style(border_col: Color = COL_CYAN) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(border_col.r, border_col.g, border_col.b, 0.14)
	sb.border_color = border_col
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(10)
	sb.expand_margin_left = 2.0
	sb.expand_margin_right = 2.0
	sb.expand_margin_top = 2.0
	sb.expand_margin_bottom = 2.0
	return sb


static func style_accent_button(btn: Button, accent: Color, filled: bool = false, radius: int = 10) -> void:
	btn.add_theme_stylebox_override("normal", make_osu_pill_style(accent, filled, radius))
	var hover_bg: Color = Color(accent.r * 0.40, accent.g * 0.40, accent.b * 0.40, 0.98)
	var press_bg: Color = Color(accent.r * 0.56, accent.g * 0.56, accent.b * 0.56, 1.0)
	btn.add_theme_stylebox_override("hover", make_button_style(hover_bg, COL_WHITE, 2, radius))
	btn.add_theme_stylebox_override("pressed", make_button_style(press_bg, COL_WHITE, 2, radius))
	btn.add_theme_stylebox_override("focus", make_focus_style(COL_CYAN if accent != COL_CYAN else COL_PINK))
	btn.add_theme_color_override("font_color", COL_WHITE)
	btn.add_theme_color_override("font_hover_color", COL_WHITE)
	btn.add_theme_color_override("font_pressed_color", COL_WHITE)
	btn.add_theme_color_override("font_focus_color", COL_WHITE)
	btn.focus_mode = Control.FOCUS_ALL


static func build_theme() -> Theme:
	var t: Theme = Theme.new()
	t.set_color("font_color", "Label", COL_WHITE)
	t.set_font_size("font_size", "Label", 14)

	t.set_stylebox("panel", "PanelContainer", make_panel_style(COL_PINK, 2, 0.93))

	t.set_stylebox("normal", "Button", make_button_style(Color(COL_SURFACE.r, COL_SURFACE.g, COL_SURFACE.b, 0.94), COL_BORDER_DIM, 2))
	t.set_stylebox("hover", "Button", make_button_style(COL_SURFACE_ALT, COL_CYAN, 2))
	t.set_stylebox("pressed", "Button", make_button_style(Color(0.20, 0.28, 0.48, 1.0), COL_WHITE, 2))
	t.set_stylebox("focus", "Button", make_focus_style(COL_CYAN))
	t.set_stylebox("disabled", "Button", make_button_style(Color(0.05, 0.06, 0.11, 0.6), Color("#1C2540"), 1))
	t.set_color("font_color", "Button", COL_WHITE)
	t.set_color("font_hover_color", "Button", COL_WHITE)
	t.set_color("font_focus_color", "Button", COL_WHITE)
	t.set_font_size("font_size", "Button", 14)

	t.set_stylebox("normal", "OptionButton", make_button_style(Color(0.06, 0.09, 0.20, 0.94), COL_CYAN, 1))
	t.set_stylebox("hover", "OptionButton", make_button_style(COL_SURFACE_ALT, COL_WHITE, 1))
	t.set_stylebox("focus", "OptionButton", make_focus_style(COL_CYAN))
	t.set_color("font_color", "OptionButton", COL_WHITE)
	t.set_stylebox("panel", "PopupMenu", make_panel_style(COL_PINK, 1, 0.97, 8.0, 8.0))
	t.set_stylebox("hover", "PopupMenu", make_button_style(Color(COL_PINK.r, COL_PINK.g, COL_PINK.b, 0.35), COL_PINK, 1, 6))
	t.set_color("font_color", "PopupMenu", COL_WHITE)
	t.set_color("font_hover_color", "PopupMenu", COL_WHITE)

	t.set_stylebox("normal", "LineEdit", make_button_style(Color(0.05, 0.07, 0.16, 0.95), COL_BORDER_DIM, 1, 6))
	t.set_stylebox("focus", "LineEdit", make_focus_style(COL_CYAN))
	t.set_color("font_color", "LineEdit", COL_WHITE)

	var pb_bg: StyleBoxFlat = make_button_style(Color(0.06, 0.08, 0.18, 0.90), Color("#243158"), 1, 6)
	pb_bg.content_margin_left = 0.0
	pb_bg.content_margin_right = 0.0
	pb_bg.content_margin_top = 0.0
	pb_bg.content_margin_bottom = 0.0
	var pb_fill: StyleBoxFlat = make_button_style(COL_CYAN, COL_CYAN, 0, 6)
	pb_fill.content_margin_left = 0.0
	pb_fill.content_margin_right = 0.0
	pb_fill.content_margin_top = 0.0
	pb_fill.content_margin_bottom = 0.0
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)

	var sl_bg: StyleBoxFlat = make_button_style(Color(0.08, 0.12, 0.26, 0.95), COL_BORDER_DIM, 1, 4)
	sl_bg.content_margin_top = 3.0
	sl_bg.content_margin_bottom = 3.0
	var sl_fill: StyleBoxFlat = make_button_style(COL_PINK, COL_PINK, 0, 4)
	sl_fill.content_margin_top = 3.0
	sl_fill.content_margin_bottom = 3.0
	t.set_stylebox("slider", "HSlider", sl_bg)
	t.set_stylebox("grabber_area", "HSlider", sl_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", make_button_style(COL_WHITE, COL_PINK, 0, 4))

	var sep_line: StyleBoxLine = StyleBoxLine.new()
	sep_line.color = Color(COL_PINK.r, COL_PINK.g, COL_PINK.b, 0.36)
	sep_line.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep_line)

	return t
