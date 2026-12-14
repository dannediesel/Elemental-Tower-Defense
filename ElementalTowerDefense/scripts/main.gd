extends Node2D
## Owns scene composition, input and settings. GameModel owns all game rules.
## Screens: title -> map select -> board, with pause and result overlays.

const Data = preload("res://scripts/game_data.gd")
const Model = preload("res://scripts/game_model.gd")
const Board = preload("res://scripts/board_view.gd")
const Sounds = preload("res://scripts/sound_bank.gd")
const CREAM = Color("e7eed5")
const MUTED = Color("a0b39e")
const PANEL = Color("172b25")
const GOLD = Color("ebcf8b")
const PREVIEW_BOARD = Rect2(20, 105, 1096, 704)
const PLAY_AREA = Rect2(20, 105, 1148, 775)
const SIDEBAR = Rect2(1188, 105, 232, 775)
const AUTOSTART_DELAY = 3.0
const SHORT_INFO = {
	"fire": "Strong hits. Sets enemies on fire.",
	"ice": "Slows enemies. Freezes wet ones.",
	"lightning": "Zaps several enemies at once.",
	"water": "Makes enemies wet for combos.",
	"air": "Blows enemies back down the road.",
	"earth": "Hits every enemy where you aim."
}
# The title screen sits over night-time key art, so it uses the game's own
# palette cooled toward the art's sky and moonlight: the same family, colder.
# GOLD is deliberately shared with the rest of the game and ties to the
# torches and firelight in the artwork.
const MOONLIT = Color("e3ecf6")
const MIST = Color("9db4c6")
const NIGHT_PANEL = Color(0.05, 0.09, 0.16, 0.80)
const NIGHT_EDGE = Color("456980")
const NIGHT_ACTION = Color("1c3347")
const NIGHT_PRIMARY = Color("2c5560")
const MENU_ART_PATH = "res://assets/images/menu_background.webp"

var model = Model.new()
var board = Board.new()
var sounds = Sounds.new()
var ui = Control.new()
var overlay = Control.new()
var labels: Dictionary = {}
var cards: Dictionary = {}
var map_cards: Dictionary = {}
var chosen_map = Data.MAP_ORDER[0]
## The first map card shown in the chooser's carousel.
var map_scroll = 0
var support_buttons: Dictionary = {}
var support_cost_labels: Dictionary = {}
var support_emblems: Dictionary = {}
## The rail's two pages: the six element cards, or the specials (snare,
## beacon and the Heartstone). rail_focus remembers what kind of thing was
## last selected, so the page only flips when the selection changes kind.
var rail_tab = "elements"
var rail_focus = ""
var rail_pages: Dictionary = {}
var tab_buttons: Dictionary = {}
var heart_card: Button
var heart_cost_label: Label
var heart_emblem: TextureRect
var path_buttons: Dictionary = {}
var path_glyphs: Dictionary = {}
var path_glyph_art: Dictionary = {}
var selected_support_kind = ""
var selected_support_id = -1
var enemy_intro_panel: Panel
var enemy_intro_name: Label
var enemy_intro_text: Label
var enemy_intro_button: Button
var enemy_portrait
var enemy_intro_header: Label
var coach_panel: Panel
var coach_step_label: Label
var coach_title: Label
var coach_text: Label
var coach_button: Button
var tutorial_step = 0
var guide_button: Button
var guide_open = false
var guide_from_title = false
var guide_paused_before = false
## What the player has met, kept across runs: the field guide shows "???" for
## anything not in here. Towers join when they unlock, enemies when they are
## first briefed, reactions the first time one actually happens.
var seen: Dictionary = {"towers": {}, "enemies": {}, "reactions": {}, "fusions": {}}
## Briefings the player asked not to see again, as "tower:fire" / "enemy:husk".
## Kept across runs; Reset progress clears them.
var muted_briefings: Dictionary = {}
var enemy_intro_mute: Button
var intro_queue: Array = []
var introduced_enemies: Dictionary = {}
var intro_wave = -1
var resetting_run = false
var start_button: Button
var upgrade_button: Button
var sell_button: Button
var aim_button: Button
var aiming_earth = false
## True while the player is picking a partner for the selected tower to fuse
## with; the towers that qualify glow on the board.
var fusing = false
var pause_button: Button
var settings_button: Button
var pause_icon: Texture2D
var play_icon: Texture2D
var settings_open = false
var controls_open = false
var paused_before_settings = false
## Settings opens from the title, the map chooser or a run, and goes back to
## wherever it came from. menu_screen remembers which menu was showing.
var settings_from = "game"
var menu_screen = "title"
## The small pause card over the board.
var pause_open = false
var speed_button: Button
var autostart_button: Button
var auto_start = false
var autostart_remaining = -1.0
var emblem_views: Dictionary = {}
var cost_labels: Dictionary = {}
var selected_element = ""
var selected_pad = -1
var selected_heart = false
var speed = 1.0
var accumulator = 0.0
var records: Dictionary = {}
var settings_path = "user://elemental_settings.cfg"
var sound_on = true
var music_on = true
var bars_on = true
## Off hides every tower and enemy briefing and the in-game hint notices. The
## field guide still fills in, and the tutorial keeps its coach.
var hints_on = true
## Unlocks every tower, map and field guide entry, for testing. Saved with the
## other settings but never touches the records or what the guide has seen.
var dev_mode = false
## The Developer mode switch in Settings is hidden for now. Set this to true
## to bring it back; everything behind it is still in place. While it is
## hidden, developer mode stays off even if an old save had it on.
const SHOW_DEV_MODE = false
var notice = ""
var notice_timer = 0.0
var menu_art: Texture2D = null
var ink = CREAM
var edge = Color("395244")
var action = Color("233e32")


## The in-game buttons never keep keyboard focus. A clicked button that kept
## it would be pressed again by Space, so starting a wave right after picking a
## tower would also pick that tower again.
func _drop_focus(node: Node) -> void:
	for child in node.get_children():
		if child is Button:
			child.focus_mode = Control.FOCUS_NONE
		_drop_focus(child)


func _ready() -> void:
	_load_settings()
	# Key art is optional: a missing or not-yet-imported file just falls back
	# to the plain shaded menu rather than breaking the game.
	if ResourceLoader.exists(MENU_ART_PATH):
		menu_art = load(MENU_ART_PATH) as Texture2D
	add_child(board)
	board.model = model
	board.health_bars = bars_on
	board.configure()
	add_child(sounds)
	sounds.set_preferences(sound_on, music_on)
	var layer = CanvasLayer.new()
	add_child(layer)
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	_drop_focus(ui)
	layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	model.changed.connect(_refresh)
	model.feedback.connect(_on_feedback)
	_refresh()
	_show_title()


## Behind the chooser the board is the backdrop, so it is scaled to cover the
## whole viewport instead of sitting in its play-area rectangle. The small
## overscan pushes the board's own border lines off-screen.
func _cover_with_board(cover: bool) -> void:
	if not cover:
		board.scale = PLAY_AREA.size / PREVIEW_BOARD.size
		board.position = PLAY_AREA.position - PREVIEW_BOARD.position * board.scale
		return
	var view = Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width", 1440)),
		float(ProjectSettings.get_setting("display/window/size/viewport_height", 900))
	)
	var factor = maxf(view.x / PREVIEW_BOARD.size.x, view.y / PREVIEW_BOARD.size.y) * 1.06
	board.scale = Vector2(factor, factor)
	board.position = view * 0.5 - (PREVIEW_BOARD.position + PREVIEW_BOARD.size * 0.5) * factor


func _forest_palette() -> void:
	ink = CREAM
	edge = Color("395244")
	action = Color("233e32")


func _night_palette() -> void:
	ink = MOONLIT
	edge = NIGHT_EDGE
	action = NIGHT_ACTION


func _record(id: String) -> Dictionary:
	if not records.has(id):
		records[id] = {"score": 0, "wins": 0, "endless_score": 0, "endless_wave": 0}
	return records[id]


## `margin` is the horizontal padding inside a button. The default is generous,
## but Godot grows a button past the rect it was given when its text plus
## padding does not fit, so tight controls pass a smaller value.
func _style(color: Color, border: Color = Color(0, 0, 0, 0), radius: int = 10, margin: int = 16) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = color
	# A fully transparent border means "use the current screen's palette".
	style.border_color = edge if border.a == 0.0 else border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin
	style.content_margin_right = margin
	return style


func _panel(parent: Node, rect: Rect2, color: Color = PANEL) -> Panel:
	var panel = Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.add_theme_stylebox_override("panel", _style(color))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	return panel


func _label(
	parent: Node,
	text: String,
	rect: Rect2,
	font_size: int = 20,
	color: Color = CREAM,
	wrap: bool = false
) -> Label:
	var label = Label.new()
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.position = rect.position
	label.size = rect.size
	label.text = text
	parent.add_child(label)
	return label


func _centered(
	parent: Node, text: String, rect: Rect2, font_size: int = 20, color: Color = CREAM
) -> Label:
	var label = _label(parent, text, rect, font_size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _button(
	parent: Node,
	text: String,
	rect: Rect2,
	callback: Callable,
	color: Color = Color(0, 0, 0, 0),
	margin: int = 16
) -> Button:
	var fill = action if color.a == 0.0 else color
	var button = Button.new()
	button.text = text
	button.position = rect.position
	button.size = rect.size
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", ink)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color("697e6d"))
	button.add_theme_stylebox_override("normal", _style(fill, Color(0, 0, 0, 0), 10, margin))
	button.add_theme_stylebox_override(
		"hover", _style(fill.lightened(0.12), edge.lightened(0.28), 10, margin)
	)
	button.add_theme_stylebox_override("pressed", _style(fill.lightened(0.04), GOLD, 10, margin))
	button.add_theme_stylebox_override("focus", _style(Color(0, 0, 0, 0), GOLD, 10, margin))
	button.add_theme_stylebox_override(
		"disabled", _style(Color("172720"), Color("2a3b31"), 10, margin)
	)
	# Only the tight controls clip; the roomy ones keep their natural sizing.
	button.clip_text = margin < 16
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _hud_icon(kind: String) -> Texture2D:
	var shapes = {
		"pause": '<rect x="6" y="4" width="4" height="16" rx="1"/><rect x="14" y="4" width="4" height="16" rx="1"/>',
		"play": '<path d="M7 4 L20 12 L7 20 Z"/>',
		"lock": '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3" fill="none" stroke="#e7eed5" stroke-width="2.2"/>',
		"guide": '<path fill="none" stroke="#e7eed5" stroke-width="1.8" stroke-linejoin="round" d="M3 5.5C6 4 9 4 12 6C15 4 18 4 21 5.5V19C18 17.5 15 17.5 12 19.5C9 17.5 6 17.5 3 19Z"/><path d="M12 6V19.5" stroke="#e7eed5" stroke-width="1.6"/>',
		"settings": '<path fill="none" stroke="#e7eed5" stroke-width="1.8" stroke-linejoin="round" d="M9 2H15L15.6 5L18 6.4L20.9 5.5L23 9.1L20.7 11.2V12.8L23 14.9L20.9 18.5L18 17.6L15.6 19L15 22H9L8.4 19L6 17.6L3.1 18.5L1 14.9L3.3 12.8V11.2L1 9.1L3.1 5.5L6 6.4L8.4 5Z"/><circle cx="12" cy="12" r="3.5" fill="none" stroke="#e7eed5" stroke-width="1.8"/>'
	}
	var svg = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="#e7eed5">%s</svg>' % shapes[kind]
	var image = Image.new()
	if image.load_svg_from_string(svg) != OK:
		push_error("Could not draw the " + kind + " icon.")
		return null
	return ImageTexture.create_from_image(image)


func _element_symbols() -> Dictionary:
	var symbols = {
		"fire": '<path d="M36 21 C39 34 49 37 48 47 C47 59 24 61 23 47 C22 41 27 34 31 31 C29 39 33 41 34 36 Z" fill="#ff9862"/><path d="M36 37 C39 44 42 45 41 50 C40 56 31 55 30 50 C29 46 34 43 36 37Z" fill="#fff0bd"/>',
		"ice": '<path d="M36 21 L49 40 L36 59 L23 40Z" fill="#76dcec"/><path d="M36 21 L36 59 L23 40Z" fill="#e1fcff"/><path d="M19 26 L23 30 M49 26 L53 30 M19 53 L23 49 M49 53 L53 49" stroke="#b3f2ff" stroke-width="2"/>',
		"lightning": '<path d="M40 21 L23 43 L34 42 L30 60 L49 35 L38 37Z" fill="#d4baff"/><path d="M39 26 L29 41 L39 39 L33 52" fill="none" stroke="#fff4ff" stroke-width="1.4"/>',
		"water": '<path d="M36 22 C33 28 28 32 28 37 A8 8 0 0 0 44 37 C44 32 39 28 36 22Z" fill="#85e9dd"/><path d="M21 49 Q28 43 36 49 T51 49 M21 56 Q28 50 36 56 T51 56" fill="none" stroke="#baffed" stroke-width="2.6" stroke-linecap="round"/>'
	}
	symbols["air"] = '<path d="M18 33H43 Q55 33 51 24 Q47 17 41 24 M18 42H51 Q62 42 57 32 M21 51H40 Q52 51 46 60 Q42 65 37 59" fill="none" stroke="#c4f3ef" stroke-width="3" stroke-linecap="round"/>'
	symbols["earth"] = '<path d="M22 48L26 29L42 22L52 39L46 53L29 57Z" fill="#bd874d" stroke="#f3d3a0" stroke-width="2"/><path d="M26 29L37 40L42 22 M37 40L46 53 M37 40L22 48" fill="none" stroke="#f3d3a0" stroke-width="2"/>'
	return symbols


func _element_emblem(element: String, muted: bool = false) -> Texture2D:
	return _banner(Data.ELEMENT_COLORS[element], str(_element_symbols()[element]), element, muted)


## The Heartstone gets a banner in the same style as the elements: its teal
## crystal on the cloth, so the health counter reads as part of the same set.
const HEART_COLOR = Color("65ffd6")
const HEART_SYMBOL = '<path d="M36 17 L49 37 L36 63 L23 37Z" fill="#65ffd6"/><path d="M36 17 L36 63 L23 37Z" fill="#cffff1"/><path d="M23 37H49" stroke="#0d3b33" stroke-width="1.3"/><circle cx="20" cy="24" r="1.6" fill="#e1fff6"/><circle cx="52" cy="50" r="1.3" fill="#e1fff6"/>'


## Banners for the specials page, in the same style as the elements.
const SUPPORT_SYMBOLS = {
	"beacon": '<path d="M36 19 C40 28 47 30 46 38 C45 46 27 46 26 38 C25 32 31 29 33 26 C33 32 36 33 36 29Z" fill="#f3cb78"/><path d="M36 31 C38 36 40 37 39 40 C38 44 34 44 33 40 C32 38 35 36 36 31Z" fill="#fff0bd"/><path d="M25 45H47L43 51H29Z" fill="#c9a25e"/><rect x="33" y="51" width="6" height="8" fill="#9c7c46"/><path d="M27 60H45" stroke="#f3cb78" stroke-width="2.6" stroke-linecap="round"/>',
	"snare": '<circle cx="36" cy="40" r="14" fill="none" stroke="#91dbf4" stroke-width="2.6"/><path d="M36 22V58 M18 40H54 M23.5 27.5L48.5 52.5 M48.5 27.5L23.5 52.5" stroke="#d8f4ff" stroke-width="2.2" stroke-linecap="round"/><circle cx="36" cy="40" r="4.5" fill="#91dbf4"/>',
	"quake": '<path d="M20 44L26 30L40 25L52 34L50 50L34 56L22 52Z" fill="#8a6a45" stroke="#d49a5c" stroke-width="2"/><path d="M27 36L34 40L31 47L38 52 M34 40L43 35L46 43" fill="none" stroke="#ffd59a" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M16 60L22 57 M30 62L34 58 M42 61L46 57 M52 60L57 56" stroke="#d49a5c" stroke-width="2" stroke-linecap="round"/>'
}


func _banner(color: Color, symbol: String, label: String, muted: bool = false) -> Texture2D:
	var svg = ('<svg xmlns="http://www.w3.org/2000/svg" width="72" height="80" viewBox="0 0 72 80">'
		+ '<defs><linearGradient id="cloth" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#%s"/><stop offset="1" stop-color="#0c191e"/></linearGradient></defs>'
		+ '<path d="M10 11H62V60L36 77L10 60Z" fill="#060f12"/>'
		+ '<path d="M11 9H61V58L36 74L11 58Z" fill="url(#cloth)" stroke="#%s" stroke-width="1.5"/>'
		+ '<path d="M16 14H56V55L36 68L16 55Z" fill="none" stroke="#%s" stroke-opacity="0.3"/>'
		+ '<path d="M36 14V68" stroke="#dffff3" stroke-opacity="0.06"/>'
		+ '<rect x="7" y="7" width="58" height="4" rx="2" fill="#b4aa85"/>'
		+ '<circle cx="11" cy="9" r="2" fill="#f0dfae"/><circle cx="61" cy="9" r="2" fill="#f0dfae"/>'
		+ symbol + '</svg>') % [color.darkened(0.72).to_html(false), color.to_html(false), color.to_html(false)]
	var image = Image.new()
	# Keep the source texture at the same size as the emblem control. A larger
	# SVG scale becomes a minimum TextureRect size and can spill out of the card.
	if image.load_svg_from_string(svg, 1.0) != OK:
		push_error("Could not draw the " + label + " emblem.")
		return null
	if muted:
		_drain_colour(image)
	return ImageTexture.create_from_image(image)


## Image has no desaturate, so walk the pixels. A beacon path the player
## cannot afford shows its banner in grey instead of the element's colours.
func _drain_colour(image: Image) -> void:
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a == 0.0:
				continue
			var grey: float = pixel.get_luminance() * 0.62
			image.set_pixel(x, y, Color(grey, grey, grey, pixel.a * 0.85))


func _build_ui() -> void:
	labels.title = _label(ui, "", Rect2(28, 14, 370, 42), 35)
	labels.subtitle = _label(ui, "", Rect2(31, 55, 700, 42), 13, MUTED, true)
	for key in ["health", "gold", "wave"]:
		var x = {"health": 612, "gold": 775, "wave": 965}[key]
		var title = {"health": "HEARTSTONE", "gold": "GOLD", "wave": "WAVE"}[key]
		_label(ui, title, Rect2(x, 16, 150, 20), 13, MUTED)
		labels[key] = _label(ui, "", Rect2(x, 37, 150 if key == "health" else 220, 40), 29, GOLD if key == "gold" else CREAM)
	# The Heartstone's banner beside its health, like the element cards.
	var heart_badge = TextureRect.new()
	heart_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	heart_badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	heart_badge.texture = _banner(HEART_COLOR, HEART_SYMBOL, "Heartstone")
	heart_badge.position = Vector2(558, 16)
	heart_badge.size = Vector2(46, 56)
	heart_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heart_badge.tooltip_text = "Heartstone health"
	ui.add_child(heart_badge)
	pause_icon = _hud_icon("pause")
	play_icon = _hud_icon("play")
	pause_button = _button(ui, "", Rect2(1362, 25, 58, 48), _toggle_pause)
	pause_button.icon = pause_icon
	pause_button.toggle_mode = true
	guide_button = _button(ui, "", Rect2(1222, 25, 58, 48), _open_guide)
	guide_button.icon = _hud_icon("guide")
	guide_button.tooltip_text = "Field guide (G)"
	settings_button = _button(ui, "", Rect2(1292, 25, 58, 48), _open_settings)
	settings_button.icon = _hud_icon("settings")
	settings_button.tooltip_text = "Settings"
	var rail = _panel(ui, SIDEBAR, Color("10211d"))
	rail.mouse_filter = Control.MOUSE_FILTER_STOP
	# Two pages share the top of the rail: Elements and Specials.
	for i in range(2):
		var tab: String = ["elements", "specials"][i]
		var tab_button = _button(rail, tab.capitalize(), Rect2(14 + i * 104, 8, 100, 30),
			func(): _show_rail_tab(tab), Color(0, 0, 0, 0), 6)
		tab_button.add_theme_font_size_override("font_size", 14)
		tab_buttons[tab] = tab_button
		var page = Control.new()
		page.position = Vector2.ZERO
		page.size = SIDEBAR.size
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rail.add_child(page)
		rail_pages[tab] = page
	for i in range(Data.ELEMENTS.size()):
		var element: String = Data.ELEMENTS[i]
		var btn = _button(rail_pages.elements, "", Rect2(16 + (i % 2) * 106, 44 + (i / 2) * 86, 94, 80),
			func(): _select_element(element))
		btn.add_theme_stylebox_override("disabled", _style(Color(0, 0, 0, 0), Color("10211d")))
		var emblem = TextureRect.new()
		emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		emblem.texture = _element_emblem(element)
		emblem.position = Vector2(15, 0)
		emblem.size = Vector2(64, 58)
		emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(emblem)
		emblem_views[element] = emblem
		cost_labels[element] = _centered(btn, "", Rect2(0, 57, 94, 22), 14, GOLD)
		cards[element] = btn
	# The specials page: Snare, Beacon and the Heartstone, as cards like the
	# elements, in the same grid.
	var specials = ["snare", "beacon", "quake", "heart"]
	for i in range(specials.size()):
		var kind: String = specials[i]
		var rect = Rect2(16 + (i % 2) * 106, 44 + (i / 2) * 86, 94, 80)
		var btn: Button
		var art: Texture2D
		if kind == "heart":
			btn = _button(rail_pages.specials, "", rect, _select_heart)
			art = _banner(HEART_COLOR, HEART_SYMBOL, "Heartstone")
		else:
			btn = _button(rail_pages.specials, "", rect, func(): _select_support(kind))
			art = _banner(Data.SUPPORTS[kind].color, str(SUPPORT_SYMBOLS[kind]), kind)
		btn.add_theme_stylebox_override("disabled", _style(Color(0, 0, 0, 0), Color("10211d")))
		var emblem = TextureRect.new()
		emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		emblem.texture = art
		emblem.position = Vector2(15, 0)
		emblem.size = Vector2(64, 58)
		emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(emblem)
		var cost = _centered(btn, "", Rect2(0, 57, 94, 22), 14, GOLD)
		if kind == "heart":
			heart_card = btn
			heart_cost_label = cost
			heart_emblem = emblem
		else:
			support_buttons[kind] = btn
			support_cost_labels[kind] = cost
			support_emblems[kind] = emblem
	var rule = ColorRect.new()
	rule.position = Vector2(18, 303)
	rule.size = Vector2(196, 1)
	rule.color = Color("304b40")
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail.add_child(rule)
	# The info panel sits right under the card grid, which ends at 296. Its
	# lowest row (the Target / beacon path buttons) ends at 214, so 240 leaves
	# the same margin below as above without a hollow gap.
	var detail = _panel(rail, Rect2(12, 312, 208, 240), Color("162b24"))
	detail.mouse_filter = Control.MOUSE_FILTER_STOP
	labels.tower_title = _label(detail, "", Rect2(14, 4, 180, 28), 22)
	labels.tower_meta = _label(detail, "", Rect2(14, 32, 180, 18), 13, GOLD)
	# A beacon's help never fitted on the meta line beside "LEVEL 3 / 3", so it
	# gets its own row and the description below slides down to make room.
	labels.tower_boost = _label(detail, "", Rect2(14, 50, 180, 18), 12, GOLD)
	labels.tower_info = _label(detail, "", Rect2(14, 52, 180, 54), 13, MUTED, true)
	for key in ["tower_title", "tower_meta", "tower_boost"]:
		labels[key].clip_text = true
	labels.tower_meta.mouse_filter = Control.MOUSE_FILTER_PASS
	upgrade_button = _button(detail, "Upgrade", Rect2(12, 128, 96, 42), _upgrade, Color("2b503a"), 8)
	sell_button = _button(detail, "Sell", Rect2(116, 128, 80, 42), _sell, Color("352e24"), 8)
	upgrade_button.add_theme_font_size_override("font_size", 13)
	sell_button.add_theme_font_size_override("font_size", 13)
	# One slot, two jobs: Earth aims by hand here, every other tower steps
	# through its targeting modes with the same button and the same key.
	aim_button = _button(detail, "Set target (T)", Rect2(12, 176, 184, 38), _aim_or_target, Color(0, 0, 0, 0), 8)
	# A beacon is specialised down one element path. Each button wears the
	# same banner as that element's card above, shrunk to fit: six of them sit
	# on one row inside the panel, and an icon gives Godot no text to size the
	# button around, which is what used to push Lightning out of the box.
	for i in range(Data.ELEMENTS.size()):
		var element: String = Data.ELEMENTS[i]
		var path = _button(
			detail,
			"",
			Rect2(10 + i * 32, 176, 30, 34),
			func(): _upgrade_beacon(element),
			Color("233e32"),
			3
		)
		path.custom_minimum_size = Vector2.ZERO
		var glyph = TextureRect.new()
		# Order matters: the expand mode has to drop the minimum size before
		# the size is set, or the control keeps the texture's own dimensions.
		glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		glyph.texture = _element_emblem(element)
		glyph.position = Vector2(2, 3)
		glyph.size = Vector2(26, 28)
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		path.add_child(glyph)
		path_glyphs[element] = glyph
		path_glyph_art[element] = {
			"bright": glyph.texture, "muted": _element_emblem(element, true)
		}
		path.tooltip_text = "%s — %d G: boosts %s towers in the aura alone, nothing for the rest. Scales with the beacon's tier." % [Data.TOWERS[element].name, Data.BEACON_UPGRADE.cost, Data.TOWERS[element].name]
		path.visible = false
		path_buttons[element] = path
	aim_button.add_theme_font_size_override("font_size", 14)
	# Sits in its own band between the info panel and Start, overlapping neither.
	labels.notice = _label(rail, "", Rect2(16, 566, 200, 72), 13, GOLD, true)
	start_button = _button(rail, "Start wave 1", Rect2(14, 655, 204, 50), _start_wave, Color("385742"))
	start_button.add_theme_font_size_override("font_size", 17)
	start_button.tooltip_text = "Start the next wave now (Space)"
	speed_button = _button(rail, "Speed 1x", Rect2(14, 717, 94, 40), _toggle_speed, Color(0, 0, 0, 0), 6)
	speed_button.add_theme_font_size_override("font_size", 14)
	autostart_button = _button(rail, "Autostart", Rect2(116, 717, 102, 40), _toggle_autostart)
	autostart_button.add_theme_font_size_override("font_size", 13)
	autostart_button.toggle_mode = true
	autostart_button.add_theme_stylebox_override("pressed", _style(Color("375e43"), Color("a7d998")))
	autostart_button.tooltip_text = "Automatically start each wave after 3 seconds. Pause stops the countdown."
	_create_enemy_intro()
	_create_coach()


## The tutorial plays Verdant's first five waves, with a coach walking the
## player through them. A step with a "button" is read and dismissed; every
## other step finishes by itself the moment the player does what it asks, and
## can be skipped. "done" names the check in _coach_done().
const TUTORIAL_STEPS = [
	{"done": "", "button": "Got it", "title": "Protect the Heartstone",
		"text": "Enemies walk the road from BRAMBLE GATE to the Heartstone on the right. Each one that gets through costs hearts, and when they run out the run is over."},
	{"done": "briefed", "title": "Read the briefing",
		"text": "Before each wave, the panel on the right introduces new towers and enemies. Press its button until it closes."},
	{"done": "picked_fire", "title": "Choose a tower",
		"text": "Click the Fire banner at the top of the right-hand panel, or press (1)."},
	{"done": "built_one", "title": "Build beside the road",
		"text": "Place the tower on open ground next to the road. A bend is best since the enemies then passes the tower multiple times. You cannot build on the road itself."},
	{"done": "started_1", "title": "Start the wave",
		"text": "Press Start wave, or Space. You earn gold for every enemy your towers kill."},
	{"done": "cleared_1", "title": "Watch it work",
		"text": "Gold is shown at the top. The Speed button (F) runs the game faster once you are comfortable. Clearing a wave pays a bonus too."},
	{"done": "built_ice", "title": "Slow them down",
		"text": "Ice has unlocked. It does little damage but slows enemies, so your other towers get more shots. Runners are coming: build an Ice tower (2) near your Fire."},
	{"done": "retargeted", "title": "Inspect a tower",
		"text": "Click one of your towers: the panel shows its level, its kills and its upgrade. Its Target button (T) picks what it shoots: First, Last, Strongest or Weakest. Try it once."},
	{"done": "cleared_2", "title": "Wave two",
		"text": "Start the next wave when you are ready. Keep an eye on the Runners: they are twice as fast as Wisps."},
	{"done": "upgraded", "title": "Upgrade",
		"text": "Upgrading makes a tower far stronger for its price than building another next to it. Select a tower and press Upgrade (U). Selling returns half of what you paid."},
	{"done": "snared", "title": "Frost snares",
		"text": "Snares go on the road itself and slow everything that walks over them, three times. Open Specials at the top of the right panel, choose Snare, then click the road."},
	{"done": "cleared_3", "title": "Wave three",
		"text": "Start the wave. Try to cover each stretch of road with more than one tower."},
	{"done": "built_lightning", "title": "Lightning and reactions",
		"text": "Lightning chains between enemies, ideal for the coming swarm. Elements react too: Lightning on a burning enemy detonates the burn. Build a Lightning tower (3)."},
	{"done": "cleared_4", "title": "The swarm",
		"text": "Start the wave and watch the bolts jump. A chain gets stronger when enemies are close together."},
	{"done": "beaconed", "title": "Ember beacons",
		"text": "A beacon boosts every tower inside its ring. Choose Beacon under Specials and place it where several towers stand close together."},
	{"done": "beacon_path", "button": "Got it", "title": "Beacon paths",
		"text": "Click your beacon to see its element paths. Pick one, like Fire, and the beacon boosts that element much more. Later you can also raise its tier for a wider ring and higher buff."},
	{"done": "started_5", "title": "The last wave",
		"text": "Golems cannot be pushed and cost 4 hearts each if they get through. The Field guide (G) explains every tower, enemy and reaction. Start when ready."},
	{"done": "", "button": "Got it", "title": "Upgrade the Heartstone",
		"text": "In the full maps you can later upgrade the Heartstone itself. Click it, or its card under Specials, and buy Last Stand to make it strike nearby enemies. It unlocks near the end of each map."},
	{"done": "never", "title": "Hold the line",
		"text": "Everything you have learned is in play now. Survive this wave and the tutorial is complete."}
]


func _create_coach() -> void:
	# The empty corner above the entry road: clear of the road, the build
	# rail and the briefing panel.
	coach_panel = _panel(ui, Rect2(30, 110, 540, 122), Color("172d32"))
	coach_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	coach_step_label = _label(coach_panel, "", Rect2(16, 8, 300, 18), 12, GOLD)
	coach_title = _label(coach_panel, "", Rect2(16, 26, 400, 26), 19)
	coach_text = _label(coach_panel, "", Rect2(16, 54, 508, 62), 14, CREAM, true)
	coach_button = _button(coach_panel, "Skip", Rect2(430, 10, 96, 30), _coach_next, Color(0, 0, 0, 0), 6)
	coach_button.add_theme_font_size_override("font_size", 13)
	coach_panel.visible = false


func _coach_next() -> void:
	tutorial_step += 1
	sounds.play("select")
	_refresh()


## Whether the player has done what a tutorial step asks.
func _coach_done(check: String) -> bool:
	var kinds: Array = model.towers.map(func(t): return t.element)
	match check:
		"briefed":
			return intro_queue.is_empty()
		"picked_fire":
			return selected_element == "fire" or "fire" in kinds
		"built_one":
			return not model.towers.is_empty()
		"built_ice":
			return "ice" in kinds
		"built_lightning":
			return "lightning" in kinds
		"retargeted":
			return model.towers.any(func(t): return t.get("target", "first") != "first")
		"upgraded":
			return model.towers.any(func(t): return t.level >= 2)
		"snared":
			return model.supports.any(func(item): return item.kind == "snare")
		"beaconed":
			return model.supports.any(func(item): return item.kind == "beacon")
		"beacon_path":
			return model.supports.any(func(item): return item.kind == "beacon" and not item.get("path", "").is_empty())
	if check.begins_with("started_"):
		return model.wave >= int(check.trim_prefix("started_"))
	if check.begins_with("cleared_"):
		var n: int = int(check.trim_prefix("cleared_"))
		return model.wave > n or (model.wave == n and model.state != "wave")
	return false


func _refresh_coach() -> void:
	var active: bool = model.tutorial and model.state in ["build", "wave"]
	coach_panel.visible = active and tutorial_step < TUTORIAL_STEPS.size()
	if not coach_panel.visible:
		return
	# Steps the player has already done, perhaps before being asked, pass by.
	while tutorial_step < TUTORIAL_STEPS.size() - 1:
		var check: String = TUTORIAL_STEPS[tutorial_step].done
		if check.is_empty() or not _coach_done(check):
			break
		tutorial_step += 1
	var step: Dictionary = TUTORIAL_STEPS[tutorial_step]
	coach_step_label.text = "TUTORIAL  ·  STEP %d OF %d" % [tutorial_step + 1, TUTORIAL_STEPS.size()]
	coach_title.text = step.title
	coach_text.text = step.text
	coach_button.visible = step.done != "never"
	coach_button.text = step.get("button", "Skip")


func _create_enemy_intro() -> void:
	enemy_intro_panel = _panel(ui, Rect2(804, 122, 352, 430), Color("172d32"))
	enemy_intro_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	enemy_intro_header = _label(enemy_intro_panel, "PREPARE FOR A NEW ENEMY", Rect2(18, 16, 316, 22), 13, GOLD)
	enemy_intro_name = _label(enemy_intro_panel, "", Rect2(18, 46, 316, 34), 25)
	enemy_intro_text = _label(enemy_intro_panel, "", Rect2(18, 87, 316, 172), 16, CREAM, true)
	# A picture of the enemy under its briefing. It is a second, tiny copy of the
	# board view in portrait mode, so it is drawn by exactly the same code as the
	# enemy on the road, ward rings included.
	var frame = _panel(enemy_intro_panel, Rect2(18, 262, 316, 100), Color("10211d"))
	frame.clip_contents = true
	enemy_portrait = Board.new()
	enemy_portrait.health_bars = false
	enemy_portrait.position = Vector2(158, 50)
	frame.add_child(enemy_portrait)
	# Two choices under the picture, with the same margin below as at the sides.
	enemy_intro_button = _button(enemy_intro_panel, "Ready", Rect2(18, 374, 156, 38), _dismiss_enemy_intro, Color(0, 0, 0, 0), 8)
	enemy_intro_button.add_theme_font_size_override("font_size", 14)
	enemy_intro_mute = _button(enemy_intro_panel, "Don't show again", Rect2(182, 374, 152, 38), _mute_enemy_intro, Color("24363a"), 8)
	enemy_intro_mute.add_theme_font_size_override("font_size", 13)
	enemy_intro_mute.tooltip_text = "Skip this briefing from now on. Reset progress brings it back."
	enemy_intro_panel.visible = false


## The briefing panel introduces two things before a wave: towers that have
## just unlocked, then enemies that have not been seen this run. Towers come
## first, so the player learns what they have before what is coming for them.
func _refresh_enemy_intro() -> void:
	if resetting_run:
		return
	if model.state == "wave":
		intro_queue.clear()
	if model.state == "build" and intro_wave != model.wave + 1:
		intro_wave = model.wave + 1
		intro_queue.clear()
		for element in model.map.elements:
			var tag: String = "tower:" + element
			if model.unlock_wave(element) <= intro_wave and not introduced_enemies.has(tag):
				introduced_enemies[tag] = true
				_discover("towers", element)
				# Everything opens at once in developer mode, so the unlock
				# briefings would only be a queue of popups.
				if not muted_briefings.has(tag) and not dev_mode and hints_on:
					intro_queue.append({"type": "tower", "key": element})
		# Fusion announces itself once, on the wave it opens (or when a run
		# goes endless on a map that never had it).
		if model.fusion_unlocked() and not introduced_enemies.has("fusion"):
			introduced_enemies["fusion"] = true
			if not muted_briefings.has("fusion:fusion") and not dev_mode and hints_on:
				intro_queue.append({"type": "fusion", "key": "fusion"})
		# Specials get the same unlock popup as the towers.
		for kind in model.support_kinds():
			var tag: String = "support:" + kind
			if model.unlock_wave(kind) <= intro_wave and not introduced_enemies.has(tag):
				introduced_enemies[tag] = true
				if not muted_briefings.has(tag) and not dev_mode and hints_on:
					intro_queue.append({"type": "support", "key": kind})
		for group in model.wave_data(intro_wave).groups:
			if not introduced_enemies.has(group[0]):
				introduced_enemies[group[0]] = true
				_discover("enemies", group[0])
				if not muted_briefings.has("enemy:" + group[0]) and hints_on:
					intro_queue.append({"type": "enemy", "key": group[0]})
	enemy_intro_panel.visible = model.state == "build" and not model.paused and not intro_queue.is_empty()
	_refresh_coach()
	if intro_queue.is_empty():
		return
	var entry: Dictionary = intro_queue[0]
	if entry.type == "tower":
		_brief_tower(entry.key)
	elif entry.type == "support":
		_brief_support(entry.key)
	elif entry.type == "fusion":
		_brief_fusion()
	else:
		_brief_enemy(entry.key)
	var left: int = intro_queue.size() - 1
	enemy_intro_button.text = "Next (%d left)" % left if left > 0 else "Ready"


func _brief_fusion() -> void:
	enemy_intro_header.text = "NEW UPGRADE UNLOCKED"
	enemy_intro_name.text = "Fusion"
	# Show a fusion this map can actually make.
	var sample: String = ""
	for key in Data.FUSIONS:
		if Data.FUSIONS[key].order.all(func(e): return e in model.elements()):
			sample = key
			break
	enemy_intro_name.add_theme_color_override("font_color", _fusion_color(sample) if not sample.is_empty() else GOLD)
	enemy_portrait.portrait_kind = ""
	enemy_portrait.portrait_tower = ""
	enemy_portrait.portrait_support = ""
	enemy_portrait.portrait_fusion = sample
	enemy_portrait.scale = Vector2.ONE * 1.25
	enemy_intro_text.text = "%d G — Merge two level 3 towers of different elements that stand close together. The fused tower does their combo on its own.\n\nSelect a level 3 tower and press Fuse." % Data.FUSION.cost


func _brief_support(kind: String) -> void:
	var spec: Dictionary = Data.SUPPORTS[kind]
	enemy_intro_header.text = "NEW SPECIAL UNLOCKED"
	enemy_intro_name.text = spec.name
	enemy_intro_name.add_theme_color_override("font_color", spec.color)
	enemy_portrait.portrait_kind = ""
	enemy_portrait.portrait_tower = ""
	enemy_portrait.portrait_support = kind
	enemy_portrait.portrait_fusion = ""
	enemy_portrait.scale = Vector2.ONE * 1.7
	var text: String = "%d G — %s" % [spec.cost, spec.detail]
	if kind in REPEAT_SUPPORTS:
		text += " You can place several in a row."
	text += "\n\nFind it under Specials, or press %s." % {"beacon": "7", "snare": "8", "quake": "9"}[kind]
	enemy_intro_text.text = text


func _brief_enemy(kind: String) -> void:
	enemy_intro_header.text = "PREPARE FOR A NEW ENEMY"
	enemy_intro_name.text = Data.ENEMIES[kind].name
	enemy_intro_name.add_theme_color_override("font_color", CREAM)
	# Small enemies are drawn up and bosses down, so each fills the frame.
	enemy_portrait.portrait_tower = ""
	enemy_portrait.portrait_support = ""
	enemy_portrait.portrait_fusion = ""
	enemy_portrait.portrait_kind = kind
	enemy_portrait.scale = Vector2.ONE * clampf(34.0 / Board.enemy_radius(kind), 0.9, 1.8)
	var advice: String = Data.ENEMY_HINTS[kind]
	if kind in model.map.get("shielded", []):
		advice += "\n\nSHIELDED: takes little damage until a combo breaks the shield."
	var wards: String = Data.ward_summary(kind)
	if not wards.is_empty():
		advice += "\n\nIMMUNE: %s" % wards
	enemy_intro_text.text = "Wave %d — %s" % [intro_wave, advice]


func _brief_tower(element: String) -> void:
	var data: Dictionary = Data.TOWERS[element]
	enemy_intro_header.text = "NEW TOWER UNLOCKED"
	enemy_intro_name.text = data.name
	enemy_intro_name.add_theme_color_override("font_color", Data.ELEMENT_COLORS[element])
	enemy_portrait.portrait_kind = ""
	enemy_portrait.portrait_support = ""
	enemy_portrait.portrait_fusion = ""
	enemy_portrait.portrait_tower = element
	enemy_portrait.scale = Vector2.ONE
	var text: String = "%d G — %s" % [data.cost, data.detail]
	if data.terrain == "water":
		text += " Builds only on water."
	# Only the combos this map can actually make, and only by name: the field
	# guide has the full rules.
	var combos: Array = []
	for key in Data.reactions_for(element):
		var reaction: Dictionary = Data.reaction(key)
		if reaction.elements.all(func(e): return e in model.elements()):
			combos.append(reaction.name)
	if not combos.is_empty():
		text += "\n\nREACTIONS: " + ", ".join(combos)
	var ignored: Array = []
	for kind in seen.enemies:
		if element in Data.ENEMIES[kind].get("immune", []):
			ignored.append(Data.ENEMIES[kind].name)
	if not ignored.is_empty():
		text += "\nIGNORED BY: " + ", ".join(ignored)
	enemy_intro_text.text = text


## Hide this briefing for good, then move on as Next would.
func _mute_enemy_intro() -> void:
	if intro_queue.is_empty():
		return
	var entry: Dictionary = intro_queue[0]
	muted_briefings["%s:%s" % [entry.type, entry.key]] = true
	_save_settings()
	_dismiss_enemy_intro()


func _dismiss_enemy_intro() -> void:
	if not intro_queue.is_empty():
		intro_queue.pop_front()
	autostart_remaining = -1.0
	_refresh()



func _refresh() -> void:
	var map: Dictionary = model.map
	# Top left title shows the current map name instead of the game name.
	labels.title.text = str(map.name).to_upper()
	# The wave hint no longer sits under the map name: the briefings, the field
	# guide and the tutorial coach explain the game now. The label is kept but
	# left empty, so nothing else that refers to it has to change.
	labels.subtitle.text = ""
	labels.health.text = "%d / %d" % [model.health, map.health]
	# Turns red once a third of the hearts or fewer are left.
	labels.health.add_theme_color_override("font_color",
		Color("ff8a7a") if model.health * 3 <= map.health else CREAM)
	labels.gold.text = "∞" if model.unlocked_all() else str(model.gold)
	labels.wave.text = "%02d / ∞" % model.wave if model.unlimited else "%02d / %02d" % [model.wave, model.wave_limit]
	var active = model.state in ["build", "wave"]
	ui.visible = active
	_refresh_enemy_intro()
	if selected_support_id >= 0 and model.support_at(selected_support_id).is_empty():
		selected_support_id = -1
	_refresh_rail_tabs()
	_refresh_special_cards()
	board.selected_support_kind = selected_support_kind
	board.selected_support_id = selected_support_id
	pause_button.disabled = not active or settings_open
	pause_button.icon = play_icon if model.paused else pause_icon
	pause_button.set_pressed_no_signal(model.paused)
	pause_button.tooltip_text = "Resume (P / Escape)" if model.paused else "Pause (P / Escape)"
	settings_button.disabled = not active or settings_open
	guide_button.disabled = not active or settings_open or guide_open
	speed_button.disabled = not model.can_act()
	speed_button.text = "Speed " + _speed_label(speed)
	autostart_button.disabled = not model.can_act()
	autostart_button.set_pressed_no_signal(auto_start)
	_update_wave_button()
	var tower: Dictionary = model.tower_at(selected_pad)
	var is_earth: bool = not tower.is_empty() and tower.element == "earth"
	if not is_earth:
		aiming_earth = false
	board.aiming_earth = aiming_earth and model.can_act()
	aim_button.visible = not tower.is_empty()
	aim_button.disabled = not model.can_act()
	if is_earth:
		aim_button.text = "Cancel aim (T)" if aiming_earth else "Set target (T)"
		aim_button.tooltip_text = "Choose the point Earth strikes."
	elif not tower.is_empty():
		aim_button.text = "Target: %s (T)" % Data.TARGET_NAMES[tower.get("target", "first")]
		aim_button.tooltip_text = "First: furthest along the road.  Last: newest arrival.\nStrongest / Weakest: by the enemy's full health."
	var shown: String = tower.element if not tower.is_empty() else selected_element
	var choosing_site: bool = selected_pad >= 0 and tower.is_empty() and not selected_heart
	_refresh_element_cards(shown, choosing_site)
	labels.notice.text = notice if notice_timer > 0 else ""
	# The boost row is the exception, not the rule: hide it and pull the
	# description back up unless the branch below has something to put there.
	labels.tower_boost.visible = false
	labels.tower_info.position.y = 52
	labels.tower_meta.tooltip_text = ""
	if not selected_support_kind.is_empty() or selected_support_id >= 0:
		var item: Dictionary = model.support_at(selected_support_id)
		var kind: String = item.kind if not item.is_empty() else selected_support_kind
		var spec: Dictionary = Data.SUPPORTS[kind]
		labels.tower_title.text = spec.name
		labels.tower_title.add_theme_color_override("font_color", spec.color)
		var path: String = item.get("path", "")
		var placed: bool = not item.is_empty()
		labels.tower_meta.add_theme_color_override("font_color", GOLD)
		var tier: Dictionary = Data.beacon_tier(item.get("level", 1)) if kind == "beacon" else {}
		if not placed:
			labels.tower_meta.text = "%d G / CLICK TO PLACE" % spec.cost
		elif kind == "snare":
			labels.tower_meta.text = "%d BURSTS LEFT" % item.charges
		elif kind == "quake":
			labels.tower_meta.text = "SHAKING" if item.get("active", 0.0) > 0.0 else "WAITING"
		elif path.is_empty():
			labels.tower_meta.text = "TIER %s / AURA" % tier.name
		else:
			labels.tower_meta.text = "TIER %s / %s PATH" % [tier.name, Data.TOWERS[path].name.to_upper()]
			labels.tower_title.add_theme_color_override("font_color", Data.ELEMENT_COLORS[path])
		if kind == "quake":
			labels.tower_info.text = "Shakes for %ds when stepped on.\n%d damage every %.1fs, ignores armor." % [
				roundi(spec.duration), roundi(spec.damage), spec.pulse]
		elif kind != "beacon":
			labels.tower_info.text = "60% slow for 3s.\nThree bursts, 5s reload."
		elif path.is_empty():
			labels.tower_info.text = "All towers in aura: +%d%%.\nPick a path — %d G." % [
				roundi((tier.base - 1.0) * 100), Data.BEACON_UPGRADE.cost
			]
		else:
			labels.tower_info.text = "%s in aura: +%d%%.\nOther elements: nothing." % [
				Data.TOWERS[path].name, roundi((tier.path - 1.0) * 100)
			]
		var choosing_path: bool = placed and kind == "beacon" and path.is_empty()
		var affordable: bool = model.can_act() and model.gold >= Data.BEACON_UPGRADE.cost
		for element in path_buttons:
			var button: Button = path_buttons[element]
			button.visible = choosing_path and element in model.beacon_paths()
			button.disabled = not affordable
			var art: Dictionary = path_glyph_art[element]
			path_glyphs[element].texture = art.bright if affordable else art.muted
		# Raising the tier is the beacon's own upgrade, separate from its path:
		# it widens the aura and deepens whichever boost the beacon is giving.
		var tier_cost: int = model.beacon_level_cost(selected_support_id) if placed else -1
		var locked_at: int = model.beacon_next_unlock(selected_support_id) if placed else 0
		upgrade_button.visible = placed and kind == "beacon"
		if upgrade_button.visible:
			if locked_at == 0:
				upgrade_button.text = "Max tier"
				upgrade_button.tooltip_text = "This beacon is at tier %s, the highest there is." % tier.name
				upgrade_button.disabled = true
			else:
				var ahead: Dictionary = Data.BEACON_TIERS[item.get("level", 1)]
				if tier_cost < 0:
					upgrade_button.text = "Tier %s\nwave %d" % [ahead.name, locked_at]
					upgrade_button.tooltip_text = "The beacon reaches tier %s from wave %d." % [ahead.name, locked_at]
				else:
					upgrade_button.text = "Tier %s\n%d G" % [ahead.name, tier_cost]
					upgrade_button.tooltip_text = (
						"%d G — tier %s: aura %d units, +%d%% to everything in it, +%d%% down a path."
						% [tier_cost, ahead.name, roundi(ahead.radius),
							roundi((ahead.base - 1.0) * 100), roundi((ahead.path - 1.0) * 100)]
					)
				upgrade_button.disabled = not model.can_act() or tier_cost < 0 or model.gold < tier_cost
		aim_button.visible = false
		sell_button.visible = not item.is_empty()
		sell_button.disabled = not model.can_act()
		sell_button.text = "Sell\n+%d G" % model.support_sell_value(selected_support_id)
		board.selected_element = ""
		board.selected_pad = -1
		board.selected_heart = false
		return
	# If the heartstone was clicked, populate the right-hand info panel with
	# the heartstone's stats instead of tower information.
	if selected_heart:
		for element in path_buttons:
			path_buttons[element].visible = false
		labels.tower_title.text = "Heartstone"
		labels.tower_title.add_theme_color_override("font_color", CREAM)
		labels.tower_meta.text = "%d / %d HEALTH" % [model.health, map.health]
		if model.last_stand:
			labels.tower_info.text = "Last Stand active — it strikes nearby enemies."
		elif model.last_stand_available():
			labels.tower_info.text = "Defend it — every leak costs health.\nLast Stand ready."
		else:
			labels.tower_info.text = "Defend it — every leak costs health.\nLast Stand: wave %d." % model.unlock_wave("last_stand")
		upgrade_button.visible = not model.last_stand
		upgrade_button.disabled = not model.can_act() or not model.last_stand_available() or model.gold < Data.LAST_STAND.cost
		upgrade_button.text = "Last Stand\n%d G" % Data.LAST_STAND.cost
		upgrade_button.tooltip_text = Data.LAST_STAND.detail
		sell_button.visible = false
		aim_button.visible = false
		board.selected_element = selected_element
		board.selected_pad = -1
		board.selected_heart = true
		return
	for element in path_buttons:
		path_buttons[element].visible = false
	upgrade_button.visible = not tower.is_empty()
	sell_button.visible = not tower.is_empty()
	if not shown.is_empty():
		labels.tower_title.text = Data.TOWERS[shown].name
		labels.tower_title.add_theme_color_override("font_color", Data.ELEMENT_COLORS[shown])
		labels.tower_info.text = SHORT_INFO[shown]
		if not tower.is_empty():
			var slain: int = int(tower.get("kills", 0))
			labels.tower_meta.text = "LEVEL %d/3  ·  %d KILL%s" % [tower.level, slain, "" if slain == 1 else "S"]
			labels.tower_meta.tooltip_text = "%d enemies finished off\n%s damage dealt" % [slain, _big_number(tower.get("dealt", 0.0))]
			labels.tower_meta.add_theme_color_override("font_color", GOLD)
			var bonus: Dictionary = model.beacon_bonus(tower)
			if bonus.boost > 1.0:
				var source: String = "%s beacon" % Data.TOWERS[bonus.path].name if not bonus.path.is_empty() else "Beacon"
				labels.tower_boost.text = "%s  +%d%%" % [source, roundi((bonus.boost - 1.0) * 100)]
				labels.tower_boost.add_theme_color_override(
					"font_color",
					Data.ELEMENT_COLORS[bonus.path] if not bonus.path.is_empty() else Data.SUPPORTS.beacon.color
				)
				labels.tower_boost.visible = true
				labels.tower_info.position.y = 70
			if is_earth:
				labels.tower_info.text = ("Click inside the range ring to aim. Right-click cancels." if aiming_earth
					else ("No target! Press T to choose the shockwave area." if tower.aim == null
					else "Fires into the marked area. Press T to move the target."))
			var cost: int = model.upgrade_cost(selected_pad)
			upgrade_button.text = "Max level" if cost < 0 else "Upgrade\n%d G" % cost
			upgrade_button.disabled = cost < 0 or model.gold < cost or not model.can_act()
			upgrade_button.tooltip_text = "Fully upgraded" if cost < 0 else "Upgrade to level %d for %d gold (U)" % [tower.level + 1, cost]
			if tower.has("fusion"):
				# A fused tower: its own name, in the blend of its two colours,
				# and one upgrade left.
				var fusion: Dictionary = Data.FUSIONS[tower.fusion]
				var risen: bool = tower.get("ascended", false)
				labels.tower_title.text = fusion.name
				labels.tower_title.add_theme_color_override("font_color", _fusion_color(tower.fusion))
				labels.tower_meta.text = "%s  ·  %d KILL%s" % ["ASCENDED" if risen else "FUSED", slain, "" if slain == 1 else "S"]
				if not is_earth:
					labels.tower_info.text = fusion.detail
				upgrade_button.text = "Ascended" if risen else "Ascend\n%d G" % cost
				upgrade_button.tooltip_text = ("Ascended: its hits ignore immunities." if risen
					else "Ascend for %d gold: a little stronger, and its hits ignore immunities (U)" % cost)
			elif tower.level >= 3 and model.fusion_unlocked():
				# A maxed tower's upgrade button becomes Fuse once fusion opens.
				var partners: Array = model.fusion_partners(selected_pad)
				var price: int = Data.FUSION.cost
				upgrade_button.text = "Cancel" if fusing else "Fuse\n%d G" % price
				upgrade_button.disabled = not model.can_act() or (not fusing and (partners.is_empty() or model.gold < price))
				upgrade_button.tooltip_text = ("Merge with a nearby level 3 tower of another element for %d gold (U)" % price
					if not partners.is_empty()
					else "Fusion needs another level 3 tower of a different element standing close by.")
				if fusing:
					labels.tower_info.text = "Click a glowing tower to fuse with it. Right-click cancels."
			sell_button.text = "Sell\n+%d G" % model.sell_value(selected_pad)
			sell_button.disabled = not model.can_act()
			sell_button.tooltip_text = "Sell this tower for %d gold" % model.sell_value(selected_pad)
		else:
			labels.tower_meta.text = "%d G  /  %s" % [Data.TOWERS[shown].cost,
				"WATER" if Data.TOWERS[shown].terrain == "water" else "GROUND"]
	elif choosing_site:
		labels.tower_title.text = "Choose element"
		labels.tower_title.add_theme_color_override("font_color", CREAM)
		labels.tower_meta.text = "%s SITE" % str(model.pads[selected_pad].terrain).to_upper()
		labels.tower_info.text = "Click a glowing element above to build here.\nRight-click to cancel."
	else:
		labels.tower_title.text = "Select element"
		labels.tower_title.add_theme_color_override("font_color", CREAM)
		labels.tower_meta.text = ""
		labels.tower_info.text = "Pick an element, then click any clear ground. Click a tower twice to deselect."
	board.selected_element = selected_element
	board.selected_pad = selected_pad
	board.selected_heart = selected_heart
	# Choosing a fusion partner ends as soon as it stops making sense.
	if fusing and (selected_pad < 0 or not model.can_act() or model.fusion_partners(selected_pad).is_empty()):
		fusing = false
	board.fusing_pad = selected_pad if fusing else -1
	board.fuse_candidates = model.fusion_partners(selected_pad) if fusing else []


func _refresh_element_cards(shown: String, choosing_site: bool) -> void:
	for element in Data.ELEMENTS:
		var data: Dictionary = Data.TOWERS[element]
		var card: Button = cards[element]
		card.visible = element in model.elements()
		if not card.visible:
			continue
		var unlocked: bool = model.available(element)
		var fits: bool = not choosing_site or model.buildable(selected_pad, element)
		var affordable: bool = model.gold >= data.cost
		card.disabled = not model.can_act() or not unlocked or (choosing_site and (not fits or not affordable))
		var highlighted: bool = shown == element or (choosing_site and not card.disabled)
		var color: Color = Data.ELEMENT_COLORS[element]
		var style = _style(Color(color, 0.18) if highlighted else Color(0, 0, 0, 0),
			color if highlighted else Color("10211d"))
		if choosing_site and not card.disabled:
			style.set_border_width_all(2)
			style.shadow_color = Color(color, 0.3)
			style.shadow_size = 7
		card.add_theme_stylebox_override("normal", style)
		emblem_views[element].modulate = Color(1, 1, 1, 0.25 if card.disabled else 1.0)
		cost_labels[element].text = "%d G" % data.cost if unlocked else "Wave %d" % model.unlock_wave(element)
		cost_labels[element].add_theme_color_override("font_color",
			MUTED if not unlocked or not fits else (GOLD if affordable else Color("cc8878")))
		card.tooltip_text = "%s (%s)\n%s" % [data.name, str(cost_labels[element].text), SHORT_INFO[element]]
		for line in Data.REACTION_TEXT.get(element, []):
			card.tooltip_text += "\n• " + line
		if not fits:
			card.tooltip_text += "\nNeeds %s." % ("open water" if data.terrain == "water" else "dry ground")
		elif unlocked and not affordable:
			card.tooltip_text += "\nNeed %d more gold." % (data.cost - model.gold)
		elif choosing_site and not card.disabled:
			card.tooltip_text += "\nClick anywhere clear on the map to build."


func _update_wave_button() -> void:
	start_button.disabled = model.state != "build" or model.towers.is_empty() or model.paused
	if model.state == "wave":
		start_button.text = "Wave in progress"
	elif model.state == "build" and model.towers.is_empty():
		# A wave cannot start with nothing on the board; say so on the button
		# rather than leaving it greyed out without a reason.
		start_button.text = "Build a tower first"
	elif auto_start and autostart_remaining >= 0 and not model.towers.is_empty():
		start_button.text = "Next wave in %ds" % ceili(autostart_remaining)
	else:
		start_button.text = "Start wave %d" % (model.wave + 1 if model.unlimited else mini(model.wave_limit, model.wave + 1))


func _toggle_autostart() -> void:
	if not model.can_act():
		autostart_button.set_pressed_no_signal(auto_start)
		return
	auto_start = not auto_start
	autostart_remaining = -1.0
	_refresh()


func _update_autostart(delta: float) -> void:
	if not auto_start or model.state != "build" or model.towers.is_empty() or (not model.unlimited and model.wave >= model.wave_limit):
		if autostart_remaining >= 0:
			autostart_remaining = -1.0
			_update_wave_button()
		return
	if model.paused or not intro_queue.is_empty():
		return
	var before := ceili(autostart_remaining)
	if autostart_remaining < 0:
		autostart_remaining = AUTOSTART_DELAY
	else:
		autostart_remaining = maxf(0, autostart_remaining - delta)
	if autostart_remaining <= 0:
		_start_wave()
	elif before != ceili(autostart_remaining):
		_update_wave_button()


func _process(delta: float) -> void:
	if model.state == "wave" and not model.paused:
		accumulator += minf(delta, 0.2) * speed
		while accumulator >= 1.0 / 60.0:
			model.tick(1.0 / 60.0)
			accumulator -= 1.0 / 60.0
			if model.state != "wave":
				accumulator = 0.0
				break
	_update_autostart(delta)
	if notice_timer > 0 and not model.paused:
		notice_timer -= delta
		if notice_timer <= 0:
			_refresh()
	board.hover_pad = board.pad_near(board.to_local(get_global_mouse_position())) if model.can_act() else -1


## The map chooser scrolls with the left and right keys. Caught here, before
## the GUI, because a focused button would otherwise use them to move focus.
func _input(event: InputEvent) -> void:
	if not (model.state == "menu" and menu_screen == "maps" and overlay.visible
			and not settings_open and not guide_open):
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_LEFT, KEY_RIGHT]:
		_step_map(-1 if event.keycode == KEY_LEFT else 1)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		# A mouse wheel, or a touchpad that reports itself as one.
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT]:
			_scroll_maps(-1)
		elif event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT]:
			_scroll_maps(1)
	elif event is InputEventPanGesture:
		# Two-finger swipes on a touchpad: sideways or up and down both work.
		# The swipe builds up until it is worth one card, so a single gesture
		# moves one step rather than racing to the end.
		map_swipe += event.delta.x if absf(event.delta.x) > absf(event.delta.y) else event.delta.y
		if absf(map_swipe) >= 4.0:
			_scroll_maps(1 if map_swipe > 0.0 else -1)
			map_swipe = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if guide_open:
					_close_guide()
				elif controls_open:
					_show_settings()
				elif settings_open:
					_close_settings()
				elif fusing and not model.paused:
					fusing = false
					_refresh()
				elif aiming_earth and not model.paused:
					aiming_earth = false
					_refresh()
				elif (not selected_element.is_empty() or selected_pad >= 0 or selected_heart or not selected_support_kind.is_empty() or selected_support_id >= 0) and not model.paused:
					_deselect()
				else:
					_toggle_pause()
			KEY_P:
				_toggle_pause()
			KEY_SPACE:
				_start_wave()
			KEY_1:
				_select_element("fire")
			KEY_2:
				_select_element("ice")
			KEY_3:
				_select_element("lightning")
			KEY_4:
				_select_element("water")
			KEY_5:
				_select_element("air")
			KEY_6:
				_select_element("earth")
			KEY_7:
				_select_support("beacon")
			KEY_8:
				_select_support("snare")
			KEY_9:
				_select_support("quake")
			KEY_T:
				_aim_or_target()
			KEY_G:
				# G only opens the guide; Escape or the Close button shut it.
				if not guide_open:
					_open_guide()
			KEY_U:
				_upgrade()
			KEY_F:
				_toggle_speed()
			KEY_M:
				_toggle_sound()
		return
	if event is InputEventMouseButton and event.pressed and model.can_act():
		if SIDEBAR.has_point(event.position) or (enemy_intro_panel.visible and enemy_intro_panel.get_global_rect().has_point(event.position)):
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if fusing:
				fusing = false
				_refresh()
			elif aiming_earth:
				aiming_earth = false
				_refresh()
			else:
				_deselect()
			return
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
		var local_position: Vector2 = board.get_global_transform_with_canvas().affine_inverse() * event.position
		if not Board.BOARD.has_point(local_position):
			return
		var pad: int = board.pad_near(local_position)
		if fusing:
			# The next click picks the partner; anything else calls it off.
			fusing = false
			if pad in model.fusion_partners(selected_pad):
				var key: String = model.fusion_between(selected_pad, pad)
				var kept: int = model.fuse(selected_pad, pad)
				if kept >= 0:
					selected_pad = kept
					_discover("fusions", key)
					var merged: Dictionary = model.tower_at(kept)
					aiming_earth = merged.element == "earth" and merged.aim == null
					_say("%s forged." % Data.FUSIONS[key].name)
				else:
					_say("Not enough gold to fuse.")
			_refresh()
			return
		if pad >= 0 and pad == selected_pad and not model.tower_at(pad).is_empty():
			_deselect()
			return
		if aiming_earth:
			if model.set_earth_target(selected_pad, local_position):
				aiming_earth = false
				sounds.play("select")
				if hints_on:
					_say("Shockwave target set. Press T to move it.")
			elif hints_on:
				_say("Choose a point on the map inside the range ring.")
			# Always redraw: with hints off no notice refreshes the board, and
			# the aiming crosshair would linger until the next click.
			_refresh()
			return
		if not selected_support_kind.is_empty():
			var kind: String = selected_support_kind
			var id: int = model.place_support(local_position, kind)
			if id >= 0:
				# Snares and quake runes are laid in rows: stay in placement mode
				# until right-click, Escape, the card again, or the gold runs out.
				if not (kind in REPEAT_SUPPORTS and model.gold >= Data.SUPPORTS[kind].cost):
					selected_support_kind = ""
					selected_support_id = id
				_refresh()
			else:
				var reason: String = model.support_placement_error(local_position)
				_say(reason if not reason.is_empty() else "Not enough gold for this support.")
			return
		var support_id: int = board.support_near(local_position)
		if support_id >= 0 and selected_element.is_empty():
			if support_id == selected_support_id:
				_deselect()
			else:
				_deselect()
				selected_support_id = support_id
				_refresh()
			return
		selected_support_id = -1
		# Check for a click on the Heartstone (the path's last point).
		selected_heart = false
		if board.map != null and not board.map.is_empty():
			# Match the visual offset used by the board view.
			# Match the visual core position used by the board view: left -12, up -16 then -56 for the gem base
			# The drawn Heartstone runs from the gem tip down to the plinth, so
			# the hit area is the whole silhouette rather than the gem alone.
			var heart_base: Vector2 = board.map.path[-1] + Vector2(-12, -16)
			var heart_rect := Rect2(heart_base - Vector2(62, 104), Vector2(124, 150))
			if heart_rect.has_point(local_position):
				selected_heart = true
				selected_element = ""
				selected_pad = -1
				_refresh()
				return
		if pad < 0:
			if not selected_element.is_empty():
				var element = selected_element
				var built: int = model.build_at(local_position, element)
				if built >= 0:
					selected_pad = built
					selected_element = ""
					aiming_earth = element == "earth"
					_refresh()
				else:
					var reason: String = model.placement_error(local_position, element)
					_say(reason if not reason.is_empty() else "Not enough gold for that tower.")
			else:
				_deselect()
			return
		# Anything pad_near finds is an existing tower: select it.
		selected_element = ""
		selected_pad = pad
		sounds.play("select")
		_refresh()


## 950, 12.4k, 1.3M: short enough for a tooltip line.
func _big_number(value: float) -> String:
	if value >= 1000000.0:
		return "%.1fM" % (value / 1000000.0)
	if value >= 1000.0:
		return "%.1fk" % (value / 1000.0)
	return str(roundi(value))


func _say(message: String) -> void:
	notice = message
	notice_timer = 4.0
	_refresh()


func _deselect() -> void:
	fusing = false
	selected_support_kind = ""
	selected_support_id = -1
	aiming_earth = false
	selected_element = ""
	selected_pad = -1
	selected_heart = false
	_refresh()


func _select_element(element: String) -> void:
	if not model.can_act() or not model.available(element):
		return
	selected_support_kind = ""
	selected_support_id = -1
	selected_element = "" if selected_element == element else element
	selected_heart = false
	selected_pad = -1
	sounds.play("select")
	_refresh()


## Supports the player can place several of in a row without re-picking them.
const REPEAT_SUPPORTS = ["snare", "quake"]


func _show_rail_tab(tab: String) -> void:
	rail_tab = tab
	sounds.play("select")
	_refresh()


## The page follows the selection: picking a tower, or an element to build,
## shows Elements; a snare, a beacon or the Heartstone shows Specials. It only
## flips when that kind changes, so the player can still switch by hand.
func _refresh_rail_tabs() -> void:
	var want := ""
	if selected_heart or selected_support_id >= 0 or not selected_support_kind.is_empty():
		want = "specials"
	elif selected_pad >= 0 or not selected_element.is_empty():
		want = "elements"
	if want != rail_focus:
		rail_focus = want
		if not want.is_empty():
			rail_tab = want
	for tab in rail_pages:
		var open: bool = tab == rail_tab
		rail_pages[tab].visible = open
		tab_buttons[tab].add_theme_stylebox_override("normal",
			_style(Color("2b503a") if open else Color(0, 0, 0, 0), Color("6f9a74") if open else Color("304b40"), 8, 6))
		tab_buttons[tab].add_theme_color_override("font_color", CREAM if open else MUTED)


## Supports open on their own wave, and until then the card says which one
## rather than simply refusing the click. The Heartstone card shows Last Stand.
func _refresh_special_cards() -> void:
	# Only the specials this map offers are shown, packed into the grid in
	# order so a missing one leaves no hole.
	var shown: Array = []
	for kind in ["snare", "beacon", "quake"]:
		support_buttons[kind].visible = kind in model.support_kinds()
		if support_buttons[kind].visible:
			shown.append(support_buttons[kind])
	shown.append(heart_card)
	for i in range(shown.size()):
		shown[i].position = Vector2(16 + (i % 2) * 106, 44 + (i / 2) * 86)
	for kind in support_buttons:
		var spec: Dictionary = Data.SUPPORTS[kind]
		var open_now: bool = model.support_available(kind)
		var affordable: bool = model.gold >= spec.cost
		var button: Button = support_buttons[kind]
		button.disabled = not model.can_act() or not open_now or not affordable
		support_cost_labels[kind].text = "%d G" % spec.cost if open_now else "Wave %d" % model.unlock_wave(kind)
		support_cost_labels[kind].add_theme_color_override("font_color",
			MUTED if not open_now else (GOLD if affordable else Color("cc8878")))
		support_emblems[kind].modulate = Color(1, 1, 1, 0.25 if button.disabled else 1.0)
		var picked: bool = kind == selected_support_kind or model.support_at(selected_support_id).get("kind", "") == kind
		button.add_theme_stylebox_override("normal", _style(Color(spec.color, 0.18) if picked else Color(0, 0, 0, 0),
			spec.color if picked else Color("10211d")))
		button.tooltip_text = "%s (%s)\n%s" % [spec.name, support_cost_labels[kind].text, spec.detail] if open_now \
			else "%s unlocks on wave %d." % [spec.name, model.unlock_wave(kind)]
	var stand: Dictionary = Data.LAST_STAND
	heart_card.disabled = not model.can_act()
	if model.last_stand:
		heart_cost_label.text = "Active"
	elif model.last_stand_available():
		heart_cost_label.text = "%d G" % stand.cost
	else:
		heart_cost_label.text = "Wave %d" % model.unlock_wave("last_stand")
	heart_cost_label.add_theme_color_override("font_color",
		GOLD if model.last_stand or model.last_stand_available() else MUTED)
	heart_emblem.modulate = Color(1, 1, 1, 0.25 if heart_card.disabled else 1.0)
	heart_card.add_theme_stylebox_override("normal", _style(Color(HEART_COLOR, 0.18) if selected_heart else Color(0, 0, 0, 0),
		HEART_COLOR if selected_heart else Color("10211d")))
	heart_card.tooltip_text = "Heartstone\nClick to see its health and buy %s: %s" % [stand.name, stand.detail]


## The Heartstone card does what clicking the Heartstone on the board does.
func _select_heart() -> void:
	if not model.can_act():
		return
	var was_selected: bool = selected_heart
	_deselect()
	if not was_selected:
		selected_heart = true
		sounds.play("select")
	_refresh()


func _select_support(kind: String) -> void:
	if not model.can_act() or not Data.SUPPORTS.has(kind) or not model.support_available(kind):
		return
	var was_selected = selected_support_kind == kind
	_deselect()
	selected_support_kind = "" if was_selected else kind
	_refresh()


func _aim_or_target() -> void:
	var tower: Dictionary = model.tower_at(selected_pad)
	if tower.is_empty():
		return
	if tower.element == "earth":
		_toggle_earth_aim()
	elif model.cycle_target(selected_pad):
		sounds.play("select")
		_refresh()


func _toggle_earth_aim() -> void:
	var tower: Dictionary = model.tower_at(selected_pad)
	if model.can_act() and not tower.is_empty() and tower.element == "earth":
		aiming_earth = not aiming_earth
		_refresh()


func _upgrade_beacon(element: String) -> void:
	if selected_support_id >= 0 and model.upgrade_beacon(selected_support_id, element):
		sounds.play("upgrade")
		_refresh()


func _upgrade() -> void:
	if selected_support_id >= 0:
		if model.raise_beacon(selected_support_id):
			sounds.play("upgrade")
			_say("The beacon burns brighter.")
		_refresh()
		return
	if selected_heart:
		if model.buy_last_stand():
			sounds.play("upgrade")
			_say("Last Stand awakened.")
		_refresh()
		return
	# A plain level 3 tower has no upgrade left; once fusion is open, the
	# same button starts (or calls off) choosing a tower to fuse it with.
	var tower: Dictionary = model.tower_at(selected_pad)
	if not tower.is_empty() and not tower.has("fusion") and tower.level >= 3 and model.fusion_unlocked():
		fusing = not fusing and not model.fusion_partners(selected_pad).is_empty() and model.can_act()
		aiming_earth = false
		sounds.play("select")
		_refresh()
		return
	if selected_pad >= 0 and model.upgrade(selected_pad):
		_refresh()


func _sell() -> void:
	if selected_support_id >= 0 and model.sell_support(selected_support_id):
		_deselect()
		return
	if selected_pad >= 0 and model.sell(selected_pad):
		_deselect()


func _start_wave() -> void:
	if model.start_wave():
		autostart_remaining = -1.0
		selected_element = ""
		accumulator = 0
		_refresh()


## 0.5x for reading a busy wave, 4x for skipping a solved one.
const SPEEDS = [0.5, 1.0, 2.0, 4.0]


func _speed_label(value: float) -> String:
	return ("%.1f" % value).trim_suffix(".0") + "x"


func _toggle_speed() -> void:
	if not model.can_act():
		return
	speed = SPEEDS[(SPEEDS.find(speed) + 1) % SPEEDS.size()]
	_refresh()


func _toggle_sound() -> void:
	sound_on = not sound_on
	sounds.set_preferences(sound_on, music_on)
	_save_settings()
	_refresh()


func _toggle_pause() -> void:
	if not model.state in ["build", "wave"] or settings_open or guide_open:
		return
	model.paused = not model.paused
	accumulator = 0
	if model.paused:
		_show_pause_menu()
	elif pause_open:
		_clear_overlay()
	_refresh()


## A small card in the middle of the board. Unlike Settings it does not shade
## the screen: the board stays in view and the paused sidebar dims on its own.
func _show_pause_menu() -> void:
	var middle: Vector2 = Board.BOARD.get_center()
	var panel = _overlay_panel(Rect2(middle.x - 180, middle.y - 150, 360, 300), false, 0.0)
	pause_open = true
	_centered(panel, "PAUSED", Rect2(0, 26, 360, 36), 26, GOLD)
	var resume = _button(panel, "Back to game", Rect2(30, 88, 300, 54), _toggle_pause, Color("385943"))
	resume.grab_focus()
	_button(panel, "Restart", Rect2(30, 156, 300, 50), _replay)
	_button(panel, "Main menu", Rect2(30, 220, 300, 50), _show_title)


func _open_settings() -> void:
	if settings_open or guide_open:
		return
	if model.state == "menu":
		settings_from = "menu"
		_show_settings()
		return
	if not model.state in ["build", "wave"]:
		return
	settings_from = "game"
	paused_before_settings = model.paused
	model.paused = true
	accumulator = 0
	_show_settings()
	_refresh()


func _close_settings() -> void:
	if not settings_open:
		return
	_clear_overlay()
	if settings_from == "menu":
		if menu_screen == "maps":
			_show_map_select()
		else:
			_show_title()
		return
	model.paused = paused_before_settings
	accumulator = 0
	# Paused before Settings opened means the pause card was up; bring it back.
	if model.paused:
		_show_pause_menu()
	_refresh()


const GUIDE_TABS = ["towers", "enemies", "reactions", "fusions"]


func _discover(group: String, key: String) -> void:
	if seen[group].has(key):
		return
	seen[group][key] = true
	_save_settings()


## The field guide: a reference for every tower, enemy and reaction, filled in
## as the player meets them. Opened from the title screen or mid-run, where it
## pauses the game the way the settings screen does.
func _open_guide() -> void:
	if guide_open or settings_open:
		return
	guide_from_title = model.state == "menu"
	if not guide_from_title:
		if not model.state in ["build", "wave"]:
			return
		guide_paused_before = model.paused
		model.paused = true
		accumulator = 0
	_show_guide("towers", "")


func _close_guide() -> void:
	if not guide_open:
		return
	_clear_overlay()
	if guide_from_title:
		_show_title()
		return
	model.paused = guide_paused_before
	accumulator = 0
	if model.paused:
		_show_pause_menu()
	_refresh()


## Whether the guide may show an entry: met in play, or everything in
## developer mode.
func _known(group: String, key: String) -> bool:
	return dev_mode or seen[group].has(key)


func _known_keys(group: String) -> Array:
	return _guide_entries(group) if dev_mode else seen[group].keys()


func _guide_entries(tab: String) -> Array:
	if tab == "fusions":
		return Data.FUSIONS.keys()
	if tab == "towers":
		return Data.ELEMENTS.duplicate()
	if tab == "enemies":
		return Data.ENEMIES.keys()
	var keys: Array = []
	for entry in Data.REACTION_GUIDE:
		keys.append(entry.key)
	return keys


func _guide_title(tab: String, key: String) -> String:
	if tab == "fusions":
		return Data.FUSIONS[key].name
	if tab == "towers":
		return Data.TOWERS[key].name
	if tab == "enemies":
		return Data.ENEMIES[key].name
	return Data.reaction(key).name


func _restore_briefings(tab: String, key: String) -> void:
	muted_briefings.clear()
	_save_settings()
	sounds.play("select")
	# Rebuilt deferred: the button that asked for this belongs to the page.
	if guide_open:
		call_deferred("_show_guide", tab, key)


func _show_guide(tab: String, key: String) -> void:
	var panel = _overlay_panel(Rect2(150, 90, 1140, 720), guide_from_title)
	guide_open = true
	_label(panel, "FIELD GUIDE", Rect2(32, 22, 400, 36), 26, GOLD)
	_label(panel, "Entries fill in as you meet them.", Rect2(34, 60, 600, 20), 13, MUTED)
	var close = _button(panel, "Close", Rect2(990, 24, 120, 42), _close_guide)
	close.add_theme_font_size_override("font_size", 15)
	# Brings back every briefing hidden with "Don't show again".
	var hidden: int = muted_briefings.size()
	var restore = _button(panel, "Show hidden popups (%d)" % hidden if hidden > 0 else "No hidden popups",
		Rect2(760, 24, 220, 42), func(): _restore_briefings(tab, key))
	restore.add_theme_font_size_override("font_size", 15)
	restore.disabled = hidden == 0
	restore.tooltip_text = "Popups you hid with \"Don't show again\" will appear again."
	for i in range(GUIDE_TABS.size()):
		var tab_id: String = GUIDE_TABS[i]
		var found: int = _known_keys(tab_id).size()
		var label: String = "%s  %d/%d" % [tab_id.capitalize(), found, _guide_entries(tab_id).size()]
		var tab_button = _button(panel, label, Rect2(32 + i * 170, 94, 160, 40),
			func(): _show_guide(tab_id, ""), NIGHT_PRIMARY if tab_id == tab else Color(0, 0, 0, 0), 8)
		tab_button.add_theme_font_size_override("font_size", 15)
	var entries: Array = _guide_entries(tab)
	if key.is_empty():
		for entry in entries:
			if _known(tab, entry):
				key = entry
				break
	var y := 150.0
	for entry in entries:
		var known: bool = _known(tab, entry)
		var item = _button(panel, _guide_title(tab, entry) if known else "???", Rect2(32, y, 250, 30),
			func(): _show_guide(tab, entry), Color("2b503a") if entry == key else Color(0, 0, 0, 0), 8)
		item.add_theme_font_size_override("font_size", 14)
		item.disabled = not known
		y += 34.0
	if key.is_empty():
		_label(panel, "Nothing here yet. Play a map, and what you meet will be written down here.",
			Rect2(320, 160, 780, 60), 17, MUTED, true)
		return
	_guide_page(panel, tab, key)


func _guide_page(panel: Node, tab: String, key: String) -> void:
	var title = _label(panel, _guide_title(tab, key), Rect2(320, 146, 780, 42), 30)
	var frame = _panel(panel, Rect2(320, 196, 260, 170), Color("10211d"))
	frame.clip_contents = true
	if tab == "reactions":
		# A reaction is two elements meeting, so its picture is their two banners.
		var reaction: Dictionary = Data.reaction(key)
		for i in range(reaction.elements.size()):
			var emblem = TextureRect.new()
			emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			emblem.texture = _element_emblem(reaction.elements[i])
			emblem.position = Vector2(28 + i * 124, 40)
			emblem.size = Vector2(80, 90)
			emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
			frame.add_child(emblem)
		_centered(frame, "+", Rect2(108, 62, 44, 40), 30, GOLD)
	else:
		var view = Board.new()
		view.health_bars = false
		view.position = Vector2(130, 95)
		if tab == "towers":
			view.portrait_tower = key
			view.scale = Vector2.ONE * 1.6
			title.add_theme_color_override("font_color", Data.ELEMENT_COLORS[key])
		elif tab == "fusions":
			view.portrait_fusion = key
			view.scale = Vector2.ONE * 1.5
			title.add_theme_color_override("font_color", _fusion_color(key))
		else:
			view.portrait_kind = key
			view.scale = Vector2.ONE * clampf(48.0 / Board.enemy_radius(key), 1.2, 2.6)
		frame.add_child(view)
	_label(panel, _guide_stats(tab, key), Rect2(600, 200, 510, 160), 16, GOLD, true)
	_label(panel, _guide_text(tab, key), Rect2(320, 384, 790, 310), 16, CREAM, true)


## A fused tower's name is written in the blend of its two elements.
func _fusion_color(key: String) -> Color:
	var pair: Array = Data.FUSIONS[key].order
	return Data.ELEMENT_COLORS[pair[0]].lerp(Data.ELEMENT_COLORS[pair[1]], 0.5).lightened(0.25)


func _fusion_guide_stats(key: String) -> String:
	var pair: Array = Data.FUSIONS[key].order
	var first: Dictionary = Data.stats(pair[0], 3)
	var second: Dictionary = Data.stats(pair[1], 3)
	return "%s + %s, both level 3 and close together\nFuse %d G\nRange %d\nDamage +%d%% over the two towers\nAscend %d G: ignores immunities\n%s" % [
		Data.TOWERS[pair[0]].name, Data.TOWERS[pair[1]].name, Data.FUSION.cost,
		int(maxf(first.range, second.range)), roundi((Data.FUSION.damage - 1.0) * 100),
		Data.FUSION.ascend_cost,
		"Stands on the Water tower's spot" if "water" in pair else ("Aimed by hand, like Earth" if "earth" in pair else "Keeps the first tower's spot")]


func _guide_stats(tab: String, key: String) -> String:
	if tab == "fusions":
		return _fusion_guide_stats(key)
	if tab == "towers":
		var data: Dictionary = Data.TOWERS[key]
		var stats: Dictionary = Data.stats(key, 1)
		return "Cost %d G\nDamage %d, every %.2fs\nRange %d\n%s\nUpgrades %d G and %d G\n%s" % [
			data.cost, int(stats.damage), stats.interval, int(stats.range), _effect_numbers(key, stats),
			data.upgrades[0], data.upgrades[1],
			"Builds on water" if data.terrain == "water" else "Builds on dry ground"]
	if tab == "enemies":
		var enemy: Dictionary = Data.ENEMIES[key]
		var leak: int = enemy.leak
		var lines: String = "Health %d (grows every wave)\nSpeed %d\nA leak costs %d heart%s" % [
			int(enemy.hp), int(enemy.speed), leak, "" if leak == 1 else "s"]
		if enemy.get("armor", 0.0) > 0.0:
			lines += "\nArmor blocks %d%%" % roundi(enemy.armor * 100)
		if enemy.get("regen", 0.0) > 0.0:
			lines += "\nHeals itself unless burning"
		var shielded_on: Array = []
		for id in Data.MAP_ORDER:
			if key in Data.map_of(id).get("shielded", []):
				shielded_on.append(Data.map_of(id).name)
		if not shielded_on.is_empty():
			lines += "\nShielded on " + ", ".join(shielded_on)
		return lines
	# A reaction's picture already shows its two elements.
	return ""


## The exact numbers behind a tower's plain description, for the field guide
## only. Read from the level 1 stats so they cannot drift from the game.
func _effect_numbers(element: String, stats: Dictionary) -> String:
	match element:
		"fire":
			return "Burns %d damage/s for 3s" % int(stats.burn_dps)
		"ice":
			return "Slows %d%% for 2s" % roundi((1.0 - stats.slow) * 100)
		"lightning":
			return "Hits up to %d enemies" % int(stats.chains)
		"water":
			return "Wet for %.1fs" % stats.soak_time
		"air":
			return "Pushes back %d" % int(stats.push)
		"earth":
			return "Blast radius %d, ignores armor" % int(stats.blast_radius)
	return ""


func _guide_text(tab: String, key: String) -> String:
	if tab == "fusions" and Data.FUSIONS[key].has("combo"):
		return "%s\n\nFUSION ONLY: %s — %s\n\nThese two elements have no combo as separate towers. Only the fused tower does this, and it breaks shields like any combo. An enemy immune to one element only takes the other half, until the tower is ascended." % [
			Data.FUSIONS[key].detail, Data.FUSIONS[key].combo, Data.FUSIONS[key].summary]
	if tab == "fusions":
		return "%s\n\nCOMBO: %s — %s\n\nA fused tower strikes with both elements in every shot, so it sets this combo off on its own. An enemy immune to one element only takes the other half, until the tower is ascended." % [
			Data.FUSIONS[key].detail, Data.reaction(key).name, Data.reaction(key).summary]
	if tab == "towers":
		var text: String = Data.TOWERS[key].detail
		var known: Array = []
		var hidden := 0
		for reaction_key in Data.reactions_for(key):
			if _known("reactions", reaction_key):
				var reaction: Dictionary = Data.reaction(reaction_key)
				known.append("%s — %s" % [reaction.name, reaction.trigger])
			else:
				hidden += 1
		if not known.is_empty() or hidden > 0:
			text += "\n\nREACTIONS"
			for line in known:
				text += "\n• " + line
			if hidden > 0:
				text += "\n• %d more to discover" % hidden
		var ignored: Array = []
		for kind in _known_keys("enemies"):
			if key in Data.ENEMIES[kind].get("immune", []):
				ignored.append(Data.ENEMIES[kind].name)
		if not ignored.is_empty():
			text += "\n\nIGNORED BY: " + ", ".join(ignored)
		return text
	if tab == "enemies":
		var text: String = Data.ENEMY_HINTS[key]
		var wards: String = Data.ward_summary(key)
		if not wards.is_empty():
			text += "\n\nIMMUNE: " + wards
		var weak: Dictionary = Data.ENEMIES[key].get("weak", {})
		for element in weak:
			text += "\nWEAK: %s hits %d%% harder" % [Data.TOWERS[element].name, roundi((weak[element] - 1.0) * 100)]
		if Data.MAP_ORDER.any(func(id): return key in Data.map_of(id).get("shielded", [])):
			text += "\nSHIELD: takes %d%% damage until any combo breaks it for %ds." % [
				roundi(Data.SHIELD.take * 100), roundi(Data.SHIELD.time)]
		return text
	var reaction: Dictionary = Data.reaction(key)
	var text: String = reaction.summary
	var blockers: Array = []
	for kind in Data.reaction_blockers(key):
		if _known("enemies", kind):
			blockers.append(Data.ENEMIES[kind].name)
	text += "\n\nBLOCKED BY: " + (", ".join(blockers) if not blockers.is_empty() else "nothing you have met yet")
	return text


func _new_game(id: String = "", tutorial: bool = false, unlimited: bool = false) -> void:
	resetting_run = true
	tutorial_step = 0
	rail_tab = "elements"
	rail_focus = ""
	intro_queue.clear()
	introduced_enemies.clear()
	intro_wave = -1
	selected_support_kind = ""
	selected_support_id = -1
	auto_start = false
	autostart_remaining = -1.0
	_forest_palette()
	_cover_with_board(false)
	_clear_overlay()
	selected_pad = -1
	selected_heart = false
	selected_element = ""
	speed = 1.0
	accumulator = 0
	notice_timer = 0
	model.new_game(id, tutorial, unlimited)
	resetting_run = false
	board.configure()
	sounds.play("build")
	sounds.start_music()
	_refresh()


func _replay() -> void:
	_new_game(model.map_id, model.tutorial, model.unlimited)


func _clear_overlay() -> void:
	settings_open = false
	controls_open = false
	guide_open = false
	pause_open = false
	for child in overlay.get_children():
		overlay.remove_child(child)
		child.queue_free()
	overlay.visible = false


func _overlay_panel(rect: Rect2, art: bool = false, dim: float = 0.85) -> Panel:
	_clear_overlay()
	overlay.visible = true
	var backed = art and menu_art != null
	if backed:
		var picture = TextureRect.new()
		picture.texture = menu_art
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.add_child(picture)
		# A top-light, bottom-dark scrim: the art stays visible above while the
		# title and buttons keep enough contrast to read over it.
		var ramp = Gradient.new()
		ramp.set_color(0, Color(0.03, 0.05, 0.11, 0.28))
		ramp.set_color(1, Color(0.02, 0.03, 0.08, 0.82))
		var shading = GradientTexture2D.new()
		shading.gradient = ramp
		shading.fill_from = Vector2(0, 0)
		shading.fill_to = Vector2(0, 1)
		var scrim = TextureRect.new()
		scrim.texture = shading
		scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		scrim.stretch_mode = TextureRect.STRETCH_SCALE
		scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.add_child(scrim)
	elif dim > 0.0:
		var shade = ColorRect.new()
		shade.color = Color(0.02, 0.06, 0.04, dim)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		overlay.add_child(shade)
	# Over key art the panel is translucent so the scene reads behind it.
	var panel = _panel(overlay, rect, NIGHT_PANEL if backed else Color("13281f"))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	return panel


## Screen one: the game's name and two ways in. Nothing else.
func _show_title() -> void:
	if not _map_unlocked(chosen_map):
		chosen_map = Data.MAP_ORDER[0]
	selected_support_kind = ""
	selected_support_id = -1
	model.state = "menu"
	model.paused = false
	selected_element = ""
	selected_pad = -1
	selected_heart = false
	_cover_with_board(true)
	_refresh()
	_night_palette()
	# Tall enough that the last button has the same breathing room below it
	# as the title has above.
	menu_screen = "title"
	var panel = _overlay_panel(Rect2(430, 172, 580, 556), true)
	_centered(panel, "PROTECT THE HEARTSTONE", Rect2(40, 62, 500, 26), 15, MIST)
	_centered(panel, "ELEMENTAL", Rect2(30, 90, 520, 84), 64, MOONLIT)
	_centered(panel, "T O W E R   D E F E N S E", Rect2(30, 180, 520, 46), 22, GOLD)
	var play = _button(panel, "Play", Rect2(115, 296, 350, 62), _show_map_select, NIGHT_PRIMARY)
	play.grab_focus()
	_button(panel, "Tutorial", Rect2(115, 372, 350, 54), _start_tutorial)
	# Field guide and Settings share a row, with the same icons as the in-game
	# buttons so they read as the same thing.
	var guide = _button(panel, "Field guide", Rect2(115, 440, 170, 54), _open_guide)
	var options = _button(panel, "Settings", Rect2(295, 440, 170, 54), _open_settings)
	for pair in [[guide, "guide"], [options, "settings"]]:
		var half: Button = pair[0]
		half.icon = _hud_icon(pair[1])
		half.expand_icon = false
		half.add_theme_constant_override("h_separation", 8)
		half.add_theme_font_size_override("font_size", 16)


func _start_tutorial() -> void:
	_new_game(Data.TUTORIAL_MAP, true)


## Screen two: pick a map. Clicking a card selects it and shows that map on the
## board behind the chooser; a second button commits to playing it.
## "follow" brings the selected map into view; scrolling and clicking a card
## pass false, so the carousel stays where the player put it.
func _show_map_select(follow: bool = true) -> void:
	selected_support_kind = ""
	selected_support_id = -1
	_forest_palette()
	model.state = "menu"
	model.paused = false
	# A previous run may have left a pad selected; it would draw a stray ring
	# on the map being previewed.
	selected_element = ""
	selected_pad = -1
	selected_heart = false
	# Coming back from a run, the board still holds that run's towers and
	# enemies even when it is the same map; reset it to a clean preview.
	var leftovers: bool = not (model.towers.is_empty() and model.enemies.is_empty() and model.supports.is_empty())
	if model.map_id != chosen_map or leftovers:
		model.set_map(chosen_map)
		board.configure()
	_cover_with_board(true)
	_refresh()
	map_cards.clear()
	menu_screen = "maps"
	var panel = _overlay_panel(Rect2(240, 110, 960, 700), false, 0.58)
	_centered(panel, "CHOOSE YOUR GROUND", Rect2(40, 36, 880, 30), 17, MUTED)
	# A carousel: three cards at a time in the same panel. The left and right
	# keys pick the previous or next map; the wheel or a touchpad scrolls.
	var count: int = Data.MAP_ORDER.size()
	map_scroll = clampi(map_scroll, 0, maxi(0, count - MAP_PAGE))
	# Opening the chooser brings the selected map into view; scrolling by hand
	# is left alone, so the player can look past the selected card.
	var chosen_index: int = Data.MAP_ORDER.find(chosen_map)
	if follow:
		if chosen_index < map_scroll:
			map_scroll = chosen_index
		elif chosen_index >= map_scroll + MAP_PAGE:
			map_scroll = chosen_index - MAP_PAGE + 1
	for slot in range(mini(MAP_PAGE, count)):
		var i: int = map_scroll + slot
		var id: String = Data.MAP_ORDER[i]
		var map: Dictionary = Data.map_of(id)
		var picked: bool = id == chosen_map
		var open_map: bool = _map_unlocked(id)
		var card = _button(
			panel,
			"",
			Rect2(56 + slot * 288, 90, 272, 420),
			func(): _choose_map(id),
			Color("24463a") if picked else Color("1b332a")
		)
		card.add_theme_stylebox_override(
			"normal",
			_style(Color("24463a") if picked else Color("1b332a"), GOLD if picked else edge)
		)
		card.tooltip_text = "%s / %s\nEndless best: wave %d · score %d" % [map.name, map.difficulty, _record(id).get("endless_wave", 0), _record(id).get("endless_score", 0)]
		map_cards[id] = card
		_label(card, str(map.name), Rect2(14, 16, 244, 34), 22, CREAM)
		_label(
			card,
			str(map.difficulty).to_upper() + "  /  %d WAVES" % map.waves.size(),
			Rect2(14, 50, 244, 22),
			14,
			GOLD
		)
		_map_preview(card, map, Rect2(14, 78, 244, 178))
		if not open_map:
			# Shade the preview and lay a padlock across it.
			var shade = ColorRect.new()
			shade.color = Color(0.02, 0.05, 0.04, 0.62)
			shade.position = Vector2(14, 78)
			shade.size = Vector2(244, 178)
			shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(shade)
			var lock = TextureRect.new()
			lock.texture = _hud_icon("lock")
			lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			lock.position = Vector2(106, 137)
			lock.size = Vector2(60, 60)
			lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(lock)
		_label(card, str(map.blurb), Rect2(14, 264, 244, 82), 15, MUTED, true)
		var record = _record(id)
		var status: String = "No runs yet"
		if not open_map:
			status = "LOCKED — win %s" % _unlock_requirement(id)
		elif record.score > 0:
			status = "Best score  %d      Won  %d" % [record.score, record.wins]
		var status_label = _label(card, status, Rect2(14, 349, 244, 24), 15,
			GOLD if record.score > 0 or not open_map else MUTED)
		status_label.clip_text = true
		_label(
			card,
			"SELECTED" if picked else "Click to preview",
			Rect2(14, 382, 244, 24),
			13,
			GOLD if picked else Color("6f8a7b")
		)
	# One dot per map under the cards; only the selected map's is lit.
	var dots_from: float = 480.0 - count * 9.0
	for i in range(count):
		var dot = ColorRect.new()
		dot.size = Vector2(10, 10)
		dot.position = Vector2(dots_from + i * 18, 522)
		dot.color = GOLD if Data.MAP_ORDER[i] == chosen_map else Color("3b5548")
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(dot)
	var playable: bool = _map_unlocked(chosen_map)
	var start = _button(
		panel,
		("Play  %s" % Data.map_of(chosen_map).name) if playable
			else "Locked — win %s first" % _unlock_requirement(chosen_map),
		Rect2(250, 545, 460, 56),
		func(): _new_game(chosen_map, false),
		Color("385943")
	)
	start.disabled = not playable
	start.grab_focus()
	_button(panel, "Back", Rect2(270, 618, 200, 44), _show_title)
	var options = _button(panel, "Settings", Rect2(490, 618, 200, 44), _open_settings)
	options.icon = _hud_icon("settings")
	options.add_theme_constant_override("h_separation", 8)


## Three map cards fit the chooser at once; the rest are a scroll away.
const MAP_PAGE = 3


func _scroll_maps(step: int) -> void:
	var limit: int = maxi(0, Data.MAP_ORDER.size() - MAP_PAGE)
	var target: int = clampi(map_scroll + step, 0, limit)
	if target == map_scroll:
		return
	map_scroll = target
	sounds.play("select")
	# Deferred for the same reason as choosing a card: the arrow that asked
	# for this is freed when the chooser is rebuilt.
	call_deferred("_show_map_select", false)


## The left and right keys move the selection itself, one map at a time, and
## the carousel follows it.
func _step_map(step: int) -> void:
	var index: int = clampi(Data.MAP_ORDER.find(chosen_map) + step, 0, Data.MAP_ORDER.size() - 1)
	var id: String = Data.MAP_ORDER[index]
	if id == chosen_map:
		return
	chosen_map = id
	model.set_map(id)
	board.configure()
	sounds.play("select")
	call_deferred("_show_map_select", true)


## How far a touchpad has swiped since the last scroll step.
var map_swipe = 0.0


## Maps open in order: each one needs a win on the one before it. The first is
## always open. A locked map still shows on the chooser and can be previewed,
## it just cannot be started.
func _map_unlocked(id: String) -> bool:
	var tier: int = Data.DIFFICULTIES.find(Data.map_of(id).difficulty)
	if tier <= 0 or dev_mode:
		return true
	for other in Data.tier_maps(Data.DIFFICULTIES[tier - 1]):
		if int(_record(other).wins) > 0:
			return true
	return false


## What has to be won first: the one map of the tier below, or "a Hard map"
## when the tier below has more than one.
func _unlock_requirement(id: String) -> String:
	var tier: int = Data.DIFFICULTIES.find(Data.map_of(id).difficulty)
	if tier <= 0:
		return ""
	var below: Array = Data.tier_maps(Data.DIFFICULTIES[tier - 1])
	if below.size() == 1:
		return Data.map_of(below[0]).name
	return "a %s map" % Data.DIFFICULTIES[tier - 1]


func _choose_map(id: String) -> void:
	if not Data.MAPS.has(id):
		return
	chosen_map = id
	model.set_map(id)
	board.configure()
	sounds.play("select")
	# The clicked card is already in view; keep the carousel where it is.
	# Deferred: the chooser is rebuilt from inside a card button's own pressed
	# signal, so the button must not be freed while that signal is still running.
	call_deferred("_show_map_select", false)


func _map_preview(parent: Node, map: Dictionary, rect: Rect2) -> void:
	var view = Control.new()
	view.position = rect.position
	view.size = rect.size
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(view)
	view.draw.connect(func(): _draw_preview(view, map))


func _draw_preview(view: Control, map: Dictionary) -> void:
	var factor = minf(
		view.size.x / PREVIEW_BOARD.size.x, view.size.y / PREVIEW_BOARD.size.y
	)
	var offset = (view.size - PREVIEW_BOARD.size * factor) * 0.5
	var place = func(p: Vector2) -> Vector2: return (p - PREVIEW_BOARD.position) * factor + offset
	view.draw_rect(Rect2(Vector2.ZERO, view.size), map.ground)
	var land: Array = Data.islands(map)
	for shape in Data.water_body(map):
		var pool = PackedVector2Array()
		for point in shape:
			pool.append(place.call(point))
		view.draw_colored_polygon(pool, Color("2f6570"))
	for shape in land:
		var pool = PackedVector2Array()
		for point in shape:
			pool.append(place.call(point))
		view.draw_colored_polygon(pool, map.ground)
	for road in Data.lanes(map):
		var route = PackedVector2Array()
		for p in road:
			route.append(place.call(p))
		view.draw_polyline(route, Color("6d674e"), 8.0, true)
		view.draw_polyline(route, Color("b6ab7d"), 4.5, true)
		view.draw_circle(place.call(road[0]), 4.0, Color("c9b98a"))
	view.draw_circle(place.call(map.path[-1]), 5.0, Color("93e9c6"))
	view.draw_rect(Rect2(Vector2.ZERO, view.size), Color("3b5548"), false, 1)


func _check(parent: Node, text: String, y: float, value: bool, callback: Callable) -> void:
	var check = CheckButton.new()
	check.text = text
	check.position = Vector2(65, y)
	check.size = Vector2(420, 40)
	check.button_pressed = value
	check.add_theme_font_size_override("font_size", 19)
	check.add_theme_color_override("font_color", CREAM)
	check.toggled.connect(callback)
	parent.add_child(check)


func _show_settings() -> void:
	_forest_palette()
	var in_game: bool = settings_from == "game"
	# Without the developer switch the panel is one row shorter.
	var lift: float = 0.0 if SHOW_DEV_MODE else 50.0
	var panel = _overlay_panel(Rect2(445, 115 + lift * 0.5, 550, 670 - lift), not in_game)
	settings_open = true
	_label(panel, "Settings", Rect2(55, 37, 440, 57), 39)
	_label(panel, "The game is paused while you adjust settings." if in_game else "Changes are saved straight away.",
		Rect2(58, 99, 440, 31), 18, MUTED)
	_check(
		panel,
		"Sound effects",
		160,
		sound_on,
		func(value):
			sound_on = value
			sounds.set_preferences(sound_on, music_on)
			_save_settings()
			_refresh()
	)
	_check(
		panel,
		"Music",
		210,
		music_on,
		func(value):
			music_on = value
			sounds.set_preferences(sound_on, music_on)
			_save_settings()
	)
	_check(
		panel,
		"Enemy health bars",
		260,
		bars_on,
		func(value):
			bars_on = value
			board.health_bars = value
			_save_settings()
	)
	_check(
		panel,
		"Hints and popups",
		310,
		hints_on,
		func(value): _set_hints(value)
	)
	if SHOW_DEV_MODE:
		_check(
			panel,
			"Developer mode",
			360,
			dev_mode,
			func(value): _set_dev_mode(value)
		)
	var resume = _button(panel, "Back to game" if in_game else "Back", Rect2(55, 440 - lift, 440, 53),
		_close_settings, Color("385943"))
	resume.grab_focus()
	_button(panel, "Controls", Rect2(55, 506 - lift, 440, 48), _show_controls)
	var reset = _button(panel, "Reset progress", Rect2(55, 580 - lift, 440, 44), _confirm_reset, Color("4a2a26"))
	reset.add_theme_font_size_override("font_size", 16)
	reset.tooltip_text = "Wipe best scores, wins and the field guide."


## Turning hints off also drops any briefing already waiting, so none pops up
## when Settings closes.
func _set_hints(value: bool) -> void:
	hints_on = value
	if not value:
		intro_queue.clear()
	_save_settings()
	_refresh()


func _set_dev_mode(value: bool) -> void:
	dev_mode = value
	model.dev_mode = value
	# Runs the gold setter, so a run in progress gets its endless purse now.
	model.gold = model.gold
	_save_settings()
	_refresh()
	_say("Developer mode on: all towers, maps and guide entries unlocked." if value else "Developer mode off.")


## Resetting cannot be undone, so it asks first on a page of its own.
func _confirm_reset() -> void:
	# Same backdrop as the Settings page it came from: the key art in the menus,
	# the shaded board in a run.
	var panel = _overlay_panel(Rect2(445, 230, 550, 420), settings_from != "game")
	settings_open = true
	_label(panel, "Reset progress?", Rect2(55, 37, 440, 57), 36)
	_label(panel, "This wipes the best score, wins and endless records on every map, everything found in the field guide, and brings back any briefings you hid. Sound and display settings are kept.\n\nThis cannot be undone.",
		Rect2(58, 104, 434, 190), 17, MUTED, true)
	var keep = _button(panel, "Cancel", Rect2(55, 310, 212, 50), _show_settings, Color("385943"))
	keep.grab_focus()
	_button(panel, "Reset", Rect2(283, 310, 212, 50), _reset_progress, Color("7a3328"))


func _reset_progress() -> void:
	for id in Data.MAP_ORDER:
		records[id] = {"score": 0, "wins": 0, "endless_score": 0, "endless_wave": 0}
	seen = {"towers": {}, "enemies": {}, "reactions": {}, "fusions": {}}
	muted_briefings = {}
	_save_settings()
	_show_settings()
	_say("Progress reset.")


func _show_controls() -> void:
	if not settings_open:
		return
	var panel = _overlay_panel(Rect2(395, 100, 650, 700), settings_from != "game")
	settings_open = true
	controls_open = true
	_label(panel, "Controls", Rect2(55, 37, 540, 57), 39)
	_label(panel, "Keyboard and mouse shortcuts", Rect2(58, 99, 540, 31), 18, MUTED)
	var shortcuts = [
		["1", "Select / build Fire"],
		["2", "Select / build Ice"],
		["3", "Select / build Lightning"],
		["4", "Select / build Water"],
		["5 / 6", "Select / build Air / Earth"],
		["T, then click", "Aim selected Earth shockwaves"],
		["7 / 8 / 9", "Place Beacon / Frost Snare / Quake Rune"],
		["U", "Upgrade selected tower"],
		["P", "Pause / resume"],
		["Space", "Start next wave"],
		["F", "Switch speed: 0.5x / 1x / 2x / 4x"],
		["M", "Toggle sound effects"],
		["Esc", "Cancel selection / pause or resume"],
		["Right-click", "Cancel selection"]
	]
	for i in range(shortcuts.size()):
		var y = 140 + i * 28
		_label(panel, shortcuts[i][0], Rect2(60, y, 140, 28), 18, GOLD)
		_label(panel, shortcuts[i][1], Rect2(215, y, 380, 28), 18, CREAM)
	_label(panel, "Escape returns to Settings here.", Rect2(60, 549, 540, 26), 15, MUTED)
	var back = _button(panel, "Back to Settings", Rect2(55, 600, 540, 53), _show_settings, Color("385943"))
	back.grab_focus()


func _show_result(won: bool) -> void:
	_forest_palette()
	var unlocked_next: String = ""
	if not model.tutorial:
		var record = _record(model.map_id)
		if model.unlimited:
			record.endless_score = maxi(record.get("endless_score", 0), model.score)
			record.endless_wave = maxi(record.get("endless_wave", 0), model.wave)
		else:
			record.score = maxi(record.score, model.score)
			if won:
				# A first win can open the whole next difficulty at once.
				var locked: Array = Data.MAP_ORDER.filter(func(id): return not _map_unlocked(id))
				record.wins += 1
				var opened: Array = []
				for id in locked:
					if _map_unlocked(id):
						opened.append(Data.map_of(id).name)
				unlocked_next = " and ".join(opened)
		_save_settings()
	var panel = _overlay_panel(Rect2(400, 150, 640, 600))
	_label(panel, "THE FOREST REMEMBERS", Rect2(50, 34, 545, 29), 15, GOLD)
	var heading = "Heartstone protected" if won else "The Heartstone fell"
	if won and model.tutorial:
		heading = "Tutorial complete"
	_label(panel, heading, Rect2(50, 82, 545, 62), 37)
	var summary = "All %d waves defeated." % model.wave_limit
	if not won:
		summary = "Endless run ended at wave %d." % model.wave if model.unlimited else "Rethink your defense and try again."
	elif model.tutorial:
		summary = "You have the basics. Try a full campaign next."
	_label(panel, summary, Rect2(53, 154, 540, 39), 21, MUTED)
	if not unlocked_next.is_empty():
		_label(panel, "%s %s now unlocked." % [unlocked_next, "are" if " and " in unlocked_next else "is"],
			Rect2(53, 190, 540, 24), 16, GOLD)
	_panel(panel, Rect2(50, 216, 540, 108), Color("1d352a"))
	_label(panel, ("WAVE\n%d / ∞" % model.wave if model.unlimited else "WAVE\n%d / %d" % [model.wave, model.wave_limit]), Rect2(75, 229, 155, 76), 23)
	_label(panel, "SCORE\n%d" % model.score, Rect2(245, 229, 190, 76), 23, GOLD)
	_label(
		panel, "HEARTSTONE\n%d / %d" % [model.health, model.map.health], Rect2(415, 229, 180, 76), 20
	)
	if model.tutorial:
		_label(panel, "Tutorial runs are not recorded.", Rect2(53, 336, 540, 24), 15, MUTED)
	var retry: Button
	if won and not model.tutorial:
		# Endless is offered here rather than up front: the choice only makes
		# sense once a campaign has actually been finished.
		retry = _button(panel, "Continue — unlimited rounds", Rect2(50, 370, 540, 50), _continue_endless, Color("385943"))
		_button(panel, "Play again", Rect2(50, 428, 540, 44), _replay)
		_button(panel, "Choose map", Rect2(50, 480, 540, 44), _show_map_select)
		_button(panel, "Main menu", Rect2(50, 532, 540, 44), _show_title)
	else:
		retry = _button(panel, "Play again", Rect2(50, 376, 540, 52), _replay, Color("385943"))
		_button(panel, "Choose map", Rect2(50, 440, 540, 46), _show_map_select)
		_button(panel, "Main menu", Rect2(50, 498, 540, 46), _show_title)
	retry.grab_focus()


func _continue_endless() -> void:
	if model.continue_endless():
		_clear_overlay()
		accumulator = 0
		autostart_remaining = -1.0
		_deselect()


const DISCOVERED_BY = {
	"freeze": "freeze", "conduct": "conduct", "shock": "thermal_shock",
	"overload": "overload", "superconduct": "superconduct", "scald": "scald",
	"shatter": "shatter", "mire": "mire", "wildfire": "wildfire", "spray": "spray",
	"static": "static"
}


func _on_feedback(kind: String, at: Vector2, info: Dictionary) -> void:
	if DISCOVERED_BY.has(kind) and not info.get("snare", false):
		_discover("reactions", DISCOVERED_BY[kind])
	# These three only report for the guide; they have no picture or sound.
	if kind in ["conduct", "superconduct", "static"]:
		return
	board.add_effect(kind, at, info)
	var cue = kind
	if kind == "attack":
		cue = info.get("element", "select")
	elif kind == "shockwave":
		cue = "earth"
	elif kind == "steam":
		cue = "fire"
	elif kind == "freeze":
		cue = "ice"
	elif kind in ["shock", "scald", "wildfire"]:
		cue = "fire"
	elif kind == "overload":
		cue = "lightning"
	elif kind in ["shatter", "mire", "eruption", "sandstorm"]:
		cue = "earth"
	elif kind == "thunderquake":
		cue = "lightning"
	elif kind == "blizzard":
		cue = "ice"
	elif kind == "spray":
		cue = "water"
	elif kind in ["shield_break", "fuse"]:
		cue = "upgrade"
	elif kind == "warded":
		# A blocked hit borrows the element's cue at a lower pitch rather than
		# going silent, so the player hears that something was refused.
		cue = info.get("element", "select")
	sounds.play(cue)
	if kind == "clear":
		_say("Wave cleared. +%d gold." % info.bonus)
	if kind in ["won", "lost"]:
		selected_element = ""
		_show_result(kind == "won")


func _load_settings() -> void:
	records = {}
	for id in Data.MAP_ORDER:
		records[id] = {"score": 0, "wins": 0, "endless_score": 0, "endless_wave": 0}
	seen = {"towers": {}, "enemies": {}, "reactions": {}, "fusions": {}}
	var config = ConfigFile.new()
	if config.load(settings_path) != OK:
		return
	for group in seen:
		for key in config.get_value("guide", group, []):
			seen[group][str(key)] = true
	muted_briefings = {}
	for key in config.get_value("guide", "muted_briefings", []):
		muted_briefings[str(key)] = true
	sound_on = bool(config.get_value("settings", "sound", true))
	music_on = bool(config.get_value("settings", "music", true))
	bars_on = bool(config.get_value("settings", "health_bars", true))
	dev_mode = SHOW_DEV_MODE and bool(config.get_value("settings", "dev_mode", false))
	hints_on = bool(config.get_value("settings", "hints", true))
	model.dev_mode = dev_mode
	# Older saves kept one shared record. Fold it into the first map.
	var legacy_score = int(config.get_value("record", "score", 0))
	var legacy_wins = int(config.get_value("record", "wins", 0))
	records[Data.MAP_ORDER[0]].score = legacy_score
	records[Data.MAP_ORDER[0]].wins = legacy_wins
	for id in Data.MAP_ORDER:
		var section = "record." + id
		records[id].score = maxi(records[id].score, int(config.get_value(section, "score", 0)))
		records[id].wins = maxi(records[id].wins, int(config.get_value(section, "wins", 0)))
		records[id].endless_score = int(config.get_value(section, "endless_score", 0))
		records[id].endless_wave = int(config.get_value(section, "endless_wave", 0))


func _save_settings() -> void:
	var config = ConfigFile.new()
	config.set_value("settings", "sound", sound_on)
	config.set_value("settings", "music", music_on)
	config.set_value("settings", "health_bars", bars_on)
	config.set_value("settings", "dev_mode", dev_mode)
	config.set_value("settings", "hints", hints_on)
	for id in Data.MAP_ORDER:
		config.set_value("record." + id, "score", _record(id).score)
		config.set_value("record." + id, "wins", _record(id).wins)
		config.set_value("record." + id, "endless_score", _record(id).get("endless_score", 0))
		config.set_value("record." + id, "endless_wave", _record(id).get("endless_wave", 0))
	for group in seen:
		config.set_value("guide", group, seen[group].keys())
	config.set_value("guide", "muted_briefings", muted_briefings.keys())
	config.save(settings_path)
