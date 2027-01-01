extends CanvasLayer
## Minimal, crisp PUBG-style HUD built programmatically (zero fragile UI anchor files)

signal restart_requested

var _lbl_alive: Label
var _lbl_kills: Label
var _lbl_zone: Label
var _lbl_wpn: Label
var _lbl_ammo: Label
var _lbl_hp: Label
var _lbl_prompt: Label
var _lbl_dbg: Label
var _lbl_feed: Label
var _bar_hp: ProgressBar
var _bar_boost: ProgressBar
var _hitmarker: Label
var _end_panel: PanelContainer
var _end_title: Label
var _dbg_on: bool = false
var _feed_lines: Array[String] = []
var _hm_t: float = 0.0

func _ready() -> void:
	# Top-right Alive / Kills / Zone
	var tr := VBoxContainer.new()
	tr.anchor_left = 1.0; tr.anchor_right = 1.0
	tr.offset_left = -210; tr.offset_right = -16; tr.offset_top = 14
	add_child(tr)

	_lbl_alive = _make_label("ALIVE: 24", 20, Color(0.96, 0.96, 0.94))
	_lbl_kills = _make_label("KILLS: 0", 18, Color(0.95, 0.66, 0.0))
	_lbl_zone = _make_label("PHASE 1", 14, Color(0.45, 0.72, 1.0))
	_lbl_feed = _make_label("", 12, Color(0.92, 0.92, 0.88))
	tr.add_child(_lbl_alive); tr.add_child(_lbl_kills); tr.add_child(_lbl_zone); tr.add_child(_lbl_feed)

	# Center Crosshair + Hitmarker
	var ch := _make_label("+", 22, Color(1, 1, 1, 0.88))
	ch.anchor_left = 0.5; ch.anchor_right = 0.5; ch.anchor_top = 0.5; ch.anchor_bottom = 0.5
	ch.offset_left = -8; ch.offset_top = -14
	add_child(ch)

	_hitmarker = _make_label("X", 22, Color(1, 0.25, 0.25, 0.0))
	_hitmarker.anchor_left = 0.5; _hitmarker.anchor_right = 0.5; _hitmarker.anchor_top = 0.5; _hitmarker.anchor_bottom = 0.5
	_hitmarker.offset_left = -8; _hitmarker.offset_top = -14
	add_child(_hitmarker)

	# Interact Prompt
	_lbl_prompt = _make_label("", 16, Color(0.95, 0.66, 0.0))
	_lbl_prompt.anchor_left = 0.5; _lbl_prompt.anchor_right = 0.5; _lbl_prompt.anchor_top = 0.64
	_lbl_prompt.offset_left = -120; _lbl_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_lbl_prompt)

	# Bottom-center Vitals & Weapon
	var bc := VBoxContainer.new()
	bc.anchor_left = 0.5; bc.anchor_right = 0.5; bc.anchor_top = 1.0; bc.anchor_bottom = 1.0
	bc.offset_left = -170; bc.offset_right = 170; bc.offset_top = -98; bc.offset_bottom = -14
	add_child(bc)

	var w_row := HBoxContainer.new()
	_lbl_wpn = _make_label("M416", 18, Color(1, 1, 1))
	_lbl_wpn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_ammo = _make_label("30 / 120", 18, Color(0.95, 0.66, 0.0))
	w_row.add_child(_lbl_wpn); w_row.add_child(_lbl_ammo)
	bc.add_child(w_row)

	_bar_boost = ProgressBar.new()
	_bar_boost.custom_minimum_size = Vector2(0, 6)
	_bar_boost.show_percentage = false
	bc.add_child(_bar_boost)

	_bar_hp = ProgressBar.new()
	_bar_hp.custom_minimum_size = Vector2(0, 20)
	_bar_hp.show_percentage = false
	bc.add_child(_bar_hp)

	_lbl_hp = _make_label("HP 100 | [H] Heal | [V] Cam | [Q/E] Lean | [F3] Stats", 11, Color(0.82, 0.84, 0.8))
	bc.add_child(_lbl_hp)

	# F3 Debug Overlay
	_lbl_dbg = _make_label("", 12, Color(0.75, 0.98, 0.55))
	_lbl_dbg.position = Vector2(14, 14)
	_lbl_dbg.visible = false
	add_child(_lbl_dbg)

	# End screen panel
	_end_panel = PanelContainer.new()
	_end_panel.anchor_left = 0.5; _end_panel.anchor_right = 0.5; _end_panel.anchor_top = 0.5; _end_panel.anchor_bottom = 0.5
	_end_panel.offset_left = -190; _end_panel.offset_right = 190; _end_panel.offset_top = -85; _end_panel.offset_bottom = 85
	_end_panel.visible = false
	var ev := VBoxContainer.new()
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	_end_title = _make_label("WINNER WINNER CHICKEN DINNER!", 20, Color(0.95, 0.66, 0.0))
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(_end_title)
	var btn := Button.new()
	btn.text = "PLAY AGAIN"
	btn.pressed.connect(func(): restart_requested.emit())
	ev.add_child(btn)
	_end_panel.add_child(ev)
	add_child(_end_panel)

func _make_label(txt: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		_dbg_on = not _dbg_on
		_lbl_dbg.visible = _dbg_on

func _process(delta: float) -> void:
	if _hm_t > 0.0:
		_hm_t -= delta
		_hitmarker.modulate.a = clampf(_hm_t / 0.16, 0.0, 1.0)

func flash_hitmarker(is_hs: bool) -> void:
	_hm_t = 0.18
	_hitmarker.add_theme_color_override("font_color", Color(1.0, 0.25, 0.25) if is_hs else Color(1, 1, 1))
	_hitmarker.modulate.a = 1.0

func push_kill(msg: String) -> void:
	_feed_lines.push_front(msg)
	if _feed_lines.size() > 5:
		_feed_lines.resize(5)
	_lbl_feed.text = "\n".join(_feed_lines)

func update_stats(s: Dictionary, alive_count: int, zone_info: Dictionary) -> void:
	_lbl_alive.text = "ALIVE: %d" % alive_count
	_lbl_kills.text = "KILLS: %d" % int(s.get("kills", 0))
	_lbl_zone.text = "PHASE %d  %s" % [int(zone_info.get("phase", 1)), "⚠ OUTSIDE" if s.get("in_zone", false) else "SAFE"]
	_lbl_wpn.text = "%s (%s)" % [s.get("weapon", "M416"), s.get("cam_mode", "TPP")]
	_lbl_ammo.text = "RELOADING..." if s.get("reloading", false) else ("%d / %d" % [int(s.get("mag", 0)), int(s.get("reserve", 0))])
	_bar_hp.value = float(s.get("hp", 100.0))
	_bar_boost.value = float(s.get("boost", 0.0))
	_lbl_prompt.text = str(s.get("prompt", ""))
	if _dbg_on:
		var p: Vector3 = s.get("pos", Vector3.ZERO)
		_lbl_dbg.text = "FPS: %d\nDraw Calls: %d\nObjects: %d\nPos: %.1f, %.1f, %.1f" % [
			Engine.get_frames_per_second(),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
			p.x, p.y, p.z
		]

func show_end(title_txt: String) -> void:
	_end_title.text = title_txt
	_end_panel.visible = true
