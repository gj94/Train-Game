extends CanvasLayer
## Compact driver information and modal menus. Simulation stays in main/sim.
signal action_requested(action: String)
const Clock := preload("res://sim/world_clock.gd")
const PortedStock := preload("res://sim/stock/ported_stock.gd")
const MenuSkin := preload("res://game/menu_theme.gd")
const ControllerMenus := preload("res://game/controller_menus.gd")
const HELP := """[b]DRIVING[/b]
W / ↑ more power · S / ↓ less power / more brake · X coast
Space emergency brake (again at a stand to release)
C next signal's route desk · R change ends when stopped · H horn · L headlights off / dim / bright
Tab cab / exterior · A selected train AI / manual

[b]CAMERA & PASSENGERS[/b]
4 pilot seat · Q left head-out / return · Shift+E right head-out / return
E stand up / sit down near a seat. On foot: WASD walk, Shift run, C crouch, L headlamp.
Right-drag looks all around; left click uses a seat or doorway prompt. Keep walking through connected passenger gangways.
WAP-7 has no coach gangway. At a platform stop: cab side door → platform → coach door.
9 opens dispatch while walking. Getting up hands driving to AI; sitting does not take it back.
F follow train · 1 / 2 / 3 visit a station
Outside: right-drag orbit, left-drag pan, wheel zoom
Cab / passenger: right-drag look (stays on release), wheel zoom, middle-click recenter.
Detailed WAP-7: Home cycles driver / assistant / cab overview / machinery aisle.
Passenger trains: V passenger / cab. In passenger view: 1 first / 2 middle / 3 last coach.
Alt+1 / Alt+2 / Alt+3 enter those views directly. PgUp/PgDn coach, ←/→ position,
Home aisle / seat. Original LHB rake: B fold / lower middle berths.

[b]DISPATCHING[/b]
F5 service designer: edit stock, stops and times; import/export JSON; play any service.
D (9 on foot) open / close dispatch · M timetable / map
Select an entrance and exit, then SET ROUTE. PUT TO RED cancels safely.
Select a service to inspect it. View train changes only your viewpoint; Take control asks first.
AUTO DISPATCH requests booked routes. HOLD MRT queues trains at Maruthur.
AI needs routes and waits for its departure time and station dwell.

[b]DISPLAY & SESSION[/b]
Esc pause menu / back · F1 controls · F4 clean view / restore
Ctrl+S quick save · Ctrl+L load journey · pause menu for five manual save slots
F6 track labels · F8 event history · F10 performance · F11 / Alt+Enter fullscreen / window
F12 journey progress: stops completed/left, next stop and estimated time
T fast forward ×1 / ×2 / ×4 / ×8 / ×16 / ×32 · Shift+T normal time
Fast forward advances the whole world; train speeds and braking distances stay unchanged.
P train protection on / off
F2 detailed WAP-7 + ICF · F3 detailed WAP-7 + LHB
F9 new random traffic service / solo imported fleet
F5 imports/exports service definitions. Changing scenario or restarting asks first.
Recovery saves rotate automatically. Service definition files start a fresh timetable.

[b]SOUND & DIAGNOSTICS[/b]
[ / ] current train's track-group boost (rolling + joints + squeal, 2 dB)
Pause → Audio settings: independent hiss, clacks, squeal, wind, motors and interior mix
, / . clang quieter / louder · J rail-joint markers
Electric engine hum/traction and horn are active alongside the approved track sounds."""
var scenario_brief := ""
var controller_active := false
var controller_help := ""
var controller_options := {}
var _pad_hint: Label
var _button_scroll: ScrollContainer
var clean_view := false
var history_open := false
var modal := ""
var graphics_options
var save_menu: Dictionary = {}
var desk_open := false

func set_desk_open(value: bool) -> void:
	desk_open=value
	_refresh_visibility()
var _info: RichTextLabel
var _strip
var _journey: PanelContainer
var _journey_label: Label
var _journey_board: Label
var _journey_detail: Label
var _clock: Label
var _day: Label
var _rate: Label
var _dispatch_key: Label
var _notice_panel: PanelContainer
var _toast_panel: PanelContainer
var _mode: Label
var _dispatch_notice: Label
var _toast: Label
var _log: RichTextLabel
var _toolbar: HBoxContainer
var _shade: ColorRect
var _heading: Label
var _body: RichTextLabel
var _buttons: VBoxContainer
var time_skip_map
var control_guide
var _menu_focus := {}
var pause_menu
var _modal_content: BoxContainer
var _modal_buttons: VBoxContainer
var _menu_context := {}
var _pause_awaits_facts := false   # the pause menu was opened before the first refresh
var _dialog: PanelContainer
var _toast_time := 0.0
var _critical_toast := false
var can_skip_stop := false
var _log_lines: Array[String] = []

func _ready() -> void:
	layer = 5
	# Everything the player reads while driving. Plain text mirrors (`_info`,
	# `_mode`) are kept, unseen, for the playable-check tools that read them.
	_strip = preload("res://game/hud_strip.gd").new()
	add_child(_strip)
	_strip.position = Vector2(16, 16)
	_info = _rich(Vector2(16, 16), Vector2(650, 96), 18)
	_info.modulate.a = 0.0
	_mode = Label.new()
	add_child(_mode)
	_mode.modulate.a = 0.0
	_mode.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toolbar = HBoxContainer.new()
	add_child(_toolbar)
	_toolbar.theme = MenuSkin.theme()
	_toolbar.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_toolbar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toolbar.offset_right = -16
	_toolbar.offset_top = 16
	_toolbar.add_theme_constant_override("separation", 8)
	_tool("Progress", "F12", "progress")
	_dispatch_key = _tool("Dispatch", "D", "dispatch")
	_tool("Help", "F1", "help")
	_tool("Menu", "Esc", "pause")
	_build_journey_card()
	_notice_panel = PanelContainer.new()
	add_child(_notice_panel)
	_notice_panel.position = Vector2(16, 116)
	_notice_panel.custom_minimum_size.x = 596
	_notice_panel.size.x = 596
	var notice_box := MenuSkin.glass(12, .86)
	notice_box.border_color = MenuSkin.GOLD; notice_box.set_border_width_all(0); notice_box.border_width_left = 3
	notice_box.content_margin_left = 16
	_notice_panel.add_theme_stylebox_override("panel", notice_box)
	_notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dispatch_notice = Label.new()
	_notice_panel.add_child(_dispatch_notice)
	_dispatch_notice.custom_minimum_size.x = 560
	_dispatch_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dispatch_notice.add_theme_font_override("font", MenuSkin.font(500))
	_dispatch_notice.add_theme_font_size_override("font_size", 15)
	_dispatch_notice.add_theme_color_override("font_color", MenuSkin.TEXT)
	_dispatch_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel = PanelContainer.new()
	add_child(_toast_panel)
	_toast_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_panel.offset_top = 150
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast = Label.new()
	_toast_panel.add_child(_toast)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_override("font", MenuSkin.font(500))
	_toast.add_theme_font_size_override("font_size", 17)
	_toast.add_theme_color_override("font_color", MenuSkin.TEXT)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.visible = false
	_log = _rich(Vector2(16, 184), Vector2(596, 200), 15)
	_log.theme = MenuSkin.theme()
	_log.add_theme_stylebox_override("normal", _panel_style())
	_log.scroll_active = true
	_log.mouse_filter = Control.MOUSE_FILTER_STOP
	_log.text = "[b]EVENT HISTORY  ·  F8 to close[/b]\nNo events yet."
	_log.visible = false
	_build_modal()
	_pad_hint = Label.new()
	add_child(_pad_hint)
	_pad_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_pad_hint.offset_top = -36
	_pad_hint.clip_text = true
	_pad_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pad_hint.add_theme_font_override("font", MenuSkin.font(500))
	_pad_hint.add_theme_font_size_override("font_size", 14)
	_pad_hint.add_theme_color_override("font_color", MenuSkin.MUTED)
	var hint_box := StyleBoxFlat.new()
	hint_box.bg_color = Color(MenuSkin.INK.r, MenuSkin.INK.g, MenuSkin.INK.b, .72)
	hint_box.content_margin_left = 22; hint_box.content_margin_right = 22
	_pad_hint.add_theme_stylebox_override("normal", hint_box)
	_pad_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad_hint.visible = false
	get_viewport().size_changed.connect(_resize_modal)
	_resize_modal()

## The card under the toolbar: where the train is going next, and the railway's clock.
func _build_journey_card() -> void:
	_journey = PanelContainer.new()
	add_child(_journey)
	_journey.theme = MenuSkin.theme()
	_journey.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_journey.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_journey.offset_right = -16
	_journey.offset_top = 66
	_journey.custom_minimum_size.x = 340
	_journey.add_theme_stylebox_override("panel", MenuSkin.glass(14, .86))
	_journey.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_journey.add_child(column)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 8)
	column.add_child(heading)
	_journey_label = MenuSkin.kicker(heading, "Next stop", MenuSkin.MUTED)
	_journey_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rate = MenuSkin.chip(heading, "×1", MenuSkin.GOLD)
	var board_row := HBoxContainer.new()
	column.add_child(board_row)
	_journey_board = MenuSkin.nameboard(board_row, "", 16)
	_journey_detail = MenuSkin.label(column, "", 15, MenuSkin.TEXT)
	_journey_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_journey_detail.custom_minimum_size.x = 310
	MenuSkin.divider(column)
	var clock_row := HBoxContainer.new()
	clock_row.add_theme_constant_override("separation", 10)
	column.add_child(clock_row)
	_clock = MenuSkin.label(clock_row, "", 22, MenuSkin.TEXT)
	_clock.add_theme_font_override("font", MenuSkin.figures(600))
	_day = MenuSkin.label(clock_row, "", 13, MenuSkin.MUTED)
	_day.size_flags_vertical = Control.SIZE_SHRINK_END

func _panel_style() -> StyleBoxFlat:
	return MenuSkin.glass(14, .88)

func _rich(pos: Vector2, dimensions: Vector2, font: int) -> RichTextLabel:
	var rich := RichTextLabel.new()
	rich.bbcode_enabled = true
	rich.position = pos
	rich.size = dimensions
	rich.fit_content = false
	rich.scroll_active = false
	rich.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rich.add_theme_font_size_override("normal_font_size", font)
	rich.add_theme_font_size_override("bold_font_size", font)
	add_child(rich)
	return rich

## A toolbar button: its name, and the key that does the same.
func _tool(text: String, key: String, action: String) -> Label:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_ALL
	button.set_meta("action", action)
	button.set_meta("label", text)
	var box := MenuSkin.glass(0, .82, 9)
	box.shadow_size = 6
	var hover := MenuSkin.glass(0, .92, 9)
	hover.border_color = Color(MenuSkin.ACCENT.r, MenuSkin.ACCENT.g, MenuSkin.ACCENT.b, .5); hover.shadow_size = 6
	button.add_theme_stylebox_override("normal", box)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", MenuSkin.focus())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(row)
	var name_label := MenuSkin.label(row, text, 14, MenuSkin.TEXT)
	name_label.add_theme_font_override("font", MenuSkin.font(500))
	var key_label := MenuSkin.keycap(row, key)
	key_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	button.custom_minimum_size = Vector2(row.get_combined_minimum_size().x + 30, 38)
	button.pressed.connect(func(): action_requested.emit(action))
	_toolbar.add_child(button)
	return key_label

func _button(parent: Node, text: String, action: String) -> Button:
	var button := Button.new()
	button.text=text;button.focus_mode=Control.FOCUS_ALL
	button.alignment=HORIZONTAL_ALIGNMENT_LEFT
	button.set_meta("action",action);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	MenuSkin.button(button)
	button.theme=MenuSkin.theme()
	button.pressed.connect(func():action_requested.emit(action))
	parent.add_child(button)
	return button

func _build_modal() -> void:
	_shade = ColorRect.new()
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.color = Color(MenuSkin.INK.r, MenuSkin.INK.g, MenuSkin.INK.b, 0.90)
	_shade.theme=MenuSkin.theme()
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	var dialog := PanelContainer.new()
	_dialog=dialog
	_shade.add_child(dialog)
	dialog.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	dialog.offset_left = -400
	dialog.offset_right = 400
	dialog.offset_top = -365
	dialog.offset_bottom = 365
	dialog.add_theme_stylebox_override("panel", MenuSkin.card(MenuSkin.SURFACE,30))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	dialog.add_child(column)
	_heading = Label.new()
	_heading.add_theme_font_size_override("font_size", 26)
	_heading.add_theme_font_override("font", MenuSkin.font(600, 100, false, 1))
	_heading.add_theme_color_override("font_color", MenuSkin.TEXT)
	column.add_child(_heading)
	MenuSkin.divider(column)
	var content:=BoxContainer.new();_modal_content=content;content.size_flags_vertical=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",28);column.add_child(content)
	var reading:=VBoxContainer.new();reading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	reading.size_flags_stretch_ratio=1.15;reading.size_flags_vertical=Control.SIZE_EXPAND_FILL;content.add_child(reading)
	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_font_size_override("normal_font_size", 17)
	_body.add_theme_font_size_override("bold_font_size", 17)
	_body.add_theme_color_override("default_color", Color(MenuSkin.TEXT.r, MenuSkin.TEXT.g, MenuSkin.TEXT.b, .92))
	reading.add_child(_body)
	time_skip_map=preload("res://game/skip_map.gd").new()
	reading.add_child(time_skip_map);time_skip_map.hide()
	_button_scroll = ScrollContainer.new()
	_button_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_button_scroll.follow_focus = true
	_button_scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_child(_button_scroll)
	_buttons = VBoxContainer.new()
	_buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buttons.add_theme_constant_override("separation", 8)
	_button_scroll.add_child(_buttons)
	_modal_buttons=_buttons
	MenuSkin.divider(column)
	var hints:=HBoxContainer.new();hints.add_theme_constant_override("separation",8);column.add_child(hints)
	for hint in [["A","Enter","Select"],["B","Esc","Back"],["RS","Wheel","Scroll"]]:
		MenuSkin.keycap(hints,hint[0]);MenuSkin.keycap(hints,hint[1])
		MenuSkin.label(hints,hint[2]+"      ",14,MenuSkin.MUTED)
	pause_menu=preload("res://game/pause_menu.gd").new();pause_menu.hud=self
	_shade.add_child(pause_menu);pause_menu.hide()
	_shade.visible = false
	control_guide=preload("res://game/controller_guide.gd").new()
	control_guide.go_back=func():action_requested.emit("pad_back")
	_shade.add_child(control_guide);control_guide.hide()

func show_modal(kind: String, labels_on: bool = false, description: String = "") -> void:
	if modal=="pause":pause_menu.remember()
	var old_focus:=get_viewport().gui_get_focus_owner()
	if old_focus!=null and _buttons.is_ancestor_of(old_focus):
		_menu_focus[modal]=old_focus.get_meta("action","")
	modal = kind
	_buttons=_modal_buttons
	time_skip_map.visible=kind=="time_skip" and save_menu.get("map_mode",false)
	_modal_content.vertical=kind in ["help","progress","confirm"] or time_skip_map.visible
	_modal_content.move_child(_button_scroll,1 if _modal_content.vertical or time_skip_map.visible else 0)
	_resize_modal()
	_shade.visible = kind != ""
	_dialog.visible=kind not in ["controller_guide","pause"]
	pause_menu.visible=kind=="pause"
	control_guide.visible=kind=="controller_guide"
	if kind=="pause":
		pause_menu.open(labels_on,_menu_context);_refresh_visibility()
		_pause_awaits_facts=not _menu_context.has("train_id")
		if controller_active:call_deferred("focus_first")
		return
	if kind=="controller_guide":
		control_guide.open(control_guide.page);_refresh_visibility();return
	for button in _buttons.get_children():
		_buttons.remove_child(button)
		button.queue_free()
	_body.scroll_to_line(0)
	_body.size_flags_vertical=Control.SIZE_FILL if kind in ["saved_games","time_skip","controller_actions"] else Control.SIZE_EXPAND_FILL
	_body.custom_minimum_size.y=210 if kind=="time_skip" else (125 if kind=="saved_games" else (100 if kind=="controller_actions" else 0))
	_button_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL if kind in ["saved_games","time_skip","controller_actions"] else Control.SIZE_FILL
	if kind.begins_with("graphics"):preload("res://game/graphics_menu.gd").build(self,kind)
	match kind:
		"game_speed":
			_heading.text="TIME SPEED"
			_body.text="Fast-forward the entire railway, including all services. Your train still follows its normal physics and speed limits in simulation time.\n\nReturn to Journey to resume."
			for rate in [1,2,4,8,16,32]:
				var active: bool=rate==int(_menu_context.get("time_scale",1))
				_button(_buttons,("✓  " if active else "")+"×%d  ·  %s" % [rate,"Normal speed" if rate==1 else "Fast forward"],"time:"+str(rate))
			_button(_buttons,"Back","pad_back")
		"saved_games", "time_skip":
			_heading.text=save_menu.get("title","SAVED JOURNEYS")
			_body.text=save_menu.get("body","")
			for entry in save_menu.get("options",[]):
				var button:=_button(_buttons,entry[0],entry[1])
				button.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
				button.custom_minimum_size.y=48
		"controllers", "controller_actions", "train_controls", "view_controls", "sound_controls", "points":
			ControllerMenus.build(self, kind)
		"coaches":
			_heading.text = "GO TO PASSENGER COACH"
			_body.text = "Works while moving, including WAP-7 trains.\nSelect a coach to stand in its aisle with AI driving. Hold D-pad left/right returns to pilot.\nHold R3 + Y returns to your saved passenger seat.\nThis is a viewpoint transfer; WAP-7 has no passenger gangway."
			_passenger_shortcuts()
			for coach in controller_options.get("coaches",[]):
				var button:=_button(_buttons,coach.label,"coach:"+str(coach.index))
				button.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;button.custom_minimum_size.y=62
			_button(_buttons,"Back","pad_back")
		"passengers":
			_heading.text = "PASSENGER COACHES"
			_body.text = "Go to a coach while moving, including WAP-7 trains. AI drives while you walk or sit as a passenger.\nY / E stands; hold D-pad left/right returns to pilot.\n[b]1 / 2 / 3[/b] selects first/middle/last; [b]PgUp/PgDn[/b] visits any coach."
			_passenger_shortcuts()
			_button(_buttons,"Choose coach · class & seat availability…","coaches")
			_button(_buttons, "First passenger coach  ·  Alt+1", "pax:0")
			_button(_buttons, "Middle passenger coach  ·  Alt+2", "pax:1")
			_button(_buttons, "Last passenger coach  ·  Alt+3", "pax:2")
			_button(_buttons, "Back", "pad_back")
		"progress":
			_heading.text = "JOURNEY PROGRESS  /  PAUSED"
			_body.text = description
			if can_skip_stop:_button(_buttons,"Skip missed call and continue","skip_missed_stop")
			_button(_buttons,"Back  ·  Esc / F12","close_progress")
		"help":
			_heading.text = "SCENARIO & CONTROLS  /  PAUSED"
			_body.text = (scenario_brief + "\n" + controller_help + "\n\n[b]KEYBOARD REFERENCE[/b]\n" + HELP).strip_edges()
			_button(_buttons, "Back  ·  Esc / F1", "close_help")
		"fleet":
			_heading.text = "TRAFFIC & INDIAN RAIL FLEET"
			_body.text = "Start a random service in mixed traffic, or choose a solo drive below.\nWAP-7 expresses have 22 coaches of one family: blue ICF or red/grey LHB.\nDetailed Vande Bharat: full-size 192 m / 384 m formations."
			_button(_buttons, "New random traffic service", "traffic")
			for choice in PortedStock.CHOICES:
				_button(_buttons, PortedStock.LABELS[choice], "fleet:" + choice)
			_button(_buttons, "Back  ·  Esc", "fleet_back")
		"confirm":
			_heading.text = "LEAVE THIS RUN?"
			_body.text = description
			_button(_buttons, "Cancel  ·  Esc", "cancel")
			_button(_buttons, "Save recovery & continue", "confirm")
	var choices := _buttons.get_children()
	for i in choices.size():
		choices[i].focus_next = choices[(i+1)%choices.size()].get_path()
		choices[i].focus_previous = choices[posmod(i-1,choices.size())].get_path()
		choices[i].focus_neighbor_bottom = choices[i].focus_next
		choices[i].focus_neighbor_top = choices[i].focus_previous
	_button_scroll.custom_minimum_size.y = clampf(_buttons.get_child_count()*56,0,420)
	if time_skip_map.visible:
		_body.custom_minimum_size.y=130
		_button_scroll.size_flags_vertical=Control.SIZE_FILL
		_button_scroll.custom_minimum_size.y=52
	if controller_active and kind != "": call_deferred("focus_first")
	elif kind == "":
		var focus := get_viewport().gui_get_focus_owner()
		if focus != null: focus.release_focus()
	_refresh_visibility()

func _resize_modal() -> void:
	if _dialog==null:return
	var available:=get_viewport().get_visible_rect().size-Vector2(32,32)
	var map_open: bool=time_skip_map!=null and time_skip_map.visible
	var half:=Vector2(minf(1600 if map_open else 1120,available.x),minf(900 if map_open else 730,available.y))*.5
	_dialog.offset_left=-half.x;_dialog.offset_right=half.x
	_dialog.offset_top=-half.y;_dialog.offset_bottom=half.y

func _passenger_shortcuts() -> void:
	var point: Dictionary=controller_options.get("saved_seat",{})
	if not point.is_empty():_button(_buttons,"Return to "+preload("res://game/passenger_bookmark.gd").label(point),"seat:return")
	_button(_buttons,"Find an empty passenger seat","seat:available")

func focus_action(action: String) -> void:
	if modal=="pause" and pause_menu.focus_action(action):return
	for button in _buttons.get_children():
		if button.get_meta("action","")==action:
			button.grab_focus();return

func focus_first() -> void:
	if modal.is_empty(): return
	if modal=="pause":pause_menu.focus_first();return
	if modal=="game_speed":focus_action("time:"+str(int(_menu_context.get("time_scale",1))));return
	if modal=="controller_guide":control_guide.tabs[control_guide.page].grab_focus();return
	# Confirmations always start on Cancel, never a remembered destructive action.
	if modal in ["pause","controller_actions","train_controls","view_controls","sound_controls","points","controllers","passengers","coaches"]:
		for button in _buttons.get_children():
			if button.get_meta("action","")==_menu_focus.get(modal,"") and not button.disabled:
				button.grab_focus();return
	for button in _buttons.get_children():
		if not button.disabled and button.is_visible_in_tree():
			button.grab_focus()
			return

func set_controller_hint(text: String) -> void:
	if modal=="pause":pause_menu.update_input_hint()
	_pad_hint.text = text
	_pad_hint.visible = controller_active and modal!="pause" and (not desk_open or modal != "") and (not clean_view or modal != "")

func set_clean(value: bool) -> void:
	clean_view = value
	_refresh_visibility()

func toggle_history() -> void:
	history_open = not history_open
	_refresh_visibility()

func _refresh_visibility() -> void:
	if _dispatch_notice != null: _show_notice(not clean_view and not desk_open and modal.is_empty() and not _dispatch_notice.text.is_empty())
	if _pad_hint != null: _pad_hint.visible = controller_active and modal!="pause" and (not desk_open or modal != "") and (not clean_view or modal != "")
	_info.visible = not clean_view and not desk_open and modal == ""
	_strip.visible = _info.visible
	_mode.visible = not clean_view and not desk_open and modal == ""
	_journey.visible = _mode.visible
	_toolbar.visible = not clean_view and not desk_open and modal == ""
	_log.visible = history_open and not clean_view and not desk_open and modal == ""
	_toast.visible = _toast_time > 0 and (not clean_view or _critical_toast)
	_toast_panel.visible = _toast.visible

func _show_notice(shown: bool) -> void:
	_dispatch_notice.visible=shown
	_notice_panel.visible=shown
	if shown:
		_notice_panel.position=Vector2(16,_strip.position.y+_strip.size.y+8)
		_notice_panel.reset_size()
	_log.position.y=(_notice_panel.position.y+_notice_panel.size.y+8) if shown else _strip.position.y+_strip.size.y+8

func toast(text: String, critical: bool = false) -> void:
	_toast.text = text
	_toast_time = 6.0 if critical else 4.0
	_critical_toast = critical
	_toast.modulate.a = 1.0
	_toast_panel.modulate.a = 1.0
	var box := MenuSkin.glass(12, .90, 12)
	box.content_margin_left = 22; box.content_margin_right = 22
	if critical:
		box.border_color = MenuSkin.DANGER; box.set_border_width_all(0); box.border_width_left = 3
	_toast_panel.add_theme_stylebox_override("panel", box)
	# Long messages wrap at a comfortable measure; short ones keep a tight pill.
	_toast.custom_minimum_size.x = 820 if text.length() > 90 else 0
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if text.length() > 90 else TextServer.AUTOWRAP_OFF
	_toast_panel.reset_size()
	# Shrinking to fit keeps the left edge where it was: put the panel back in the middle.
	_toast_panel.position.x = (get_viewport().get_visible_rect().size.x - _toast_panel.size.x) * .5
	_refresh_visibility()

func log_event(event: Dictionary) -> void:
	var stamp := Clock.format_time(event.get("clock", event.t))
	_log_lines.append("[color=#ffca72]%s[/color]  %s" % [stamp, event.text])
	if _log_lines.size() > 8:
		_log_lines.pop_front()
	_log.text = "[b]EVENT HISTORY  ·  F8 to close[/b]\n" + "\n".join(_log_lines)
	toast(event.text, true)

func _process(delta: float) -> void:
	if _toast_time > 0:
		_toast_time = maxf(0, _toast_time - delta)
		_toast.modulate.a = clampf(_toast_time, 0, 1)
		_toast_panel.modulate.a = _toast.modulate.a
		if _toast_time == 0:
			_toast.visible = false
			_toast_panel.visible = false

func refresh(s: Dictionary) -> void:
	_menu_context=s.duplicate()
	if _pause_awaits_facts:
		_pause_awaits_facts=false
		if modal=="pause":pause_menu.show_context(_menu_context)
	_dispatch_key.text="9" if s.get("on_foot",false) else "D"
	var kmh := roundi(s.speed * 3.6)
	var lim := roundi(s.limit * 3.6)
	var over: bool = s.speed > s.limit + 3.0 / 3.6
	var handle := "Coast"
	if s.emergency:
		handle = "[color=#ff7868]EMERGENCY BRAKE[/color]"
	elif s.controller > 0.001:
		handle = "Power %d%%" % roundi(s.controller * 100)
	elif s.controller < -0.001:
		handle = "Brake %d%%" % roundi(-s.controller * 100)
	var speed := "[b]%d[/b] km/h  ·  Limit %d" % [kmh, lim]
	if over:
		speed = "[color=#ff7868]" + speed + "  OVERSPEED[/color]"
	var signal_text := preload("res://game/signal_readout.gd").text(s.next_signal,s.next_aspect,s.get("show_signal_aspect",true))
	if s.get("boundary_exit",false) and s.next_signal.is_empty():signal_text="Railway continues beyond the map"
	elif s.buffer < 500.0:
		signal_text += "  ·  Buffer %d m" % roundi(s.buffer)
	_info.text = "%s   ·   %s\n%s   ·   %s / %s%s" % [speed, handle, signal_text, s.train_id, "AI" if s.automatic else "MANUAL", "  [color=#ffca72]PROTECTION OFF[/color]" if not s.protection else ""]
	_strip.show_state(s,str(s.get("route_ahead","")))
	_dispatch_notice.text=s.get("dispatch_expectation","")
	_show_notice(not clean_view and not desk_open and modal.is_empty() and not _dispatch_notice.text.is_empty())
	_info.text+="\n"+s.get("route_ahead","") if not s.get("route_ahead","").is_empty() else ""
	_mode.text = preload("res://game/journey_hud.gd").text(s.get("journey",{}))+"\nD%d  %s  ·  ×%d" % [s.world_day, s.world_clock, s.time_scale]
	var journey: Dictionary=preload("res://game/journey_hud.gd").parts(s.get("journey",{}))
	_journey_label.text=str(journey.get("label","")).to_upper()
	_journey_label.visible=not _journey_label.text.is_empty()
	_journey_board.text=str(journey.station).to_upper()
	_journey_board.get_parent().visible=not str(journey.station).is_empty()
	_journey_detail.text=journey.detail
	_journey_detail.add_theme_color_override("font_color",MenuSkin.GOLD if journey.get("warn",false) else MenuSkin.TEXT)
	_clock.text=str(s.world_clock)
	_day.text="Day %d" % int(s.world_day)
	_rate.text="×%d" % int(s.time_scale)
	_rate.visible=int(s.time_scale)!=1
	# Emergency feedback survives clean view; other diagnostics stay optional.
	if clean_view and s.emergency and modal == "":
		_info.text = "[color=#ff7868][b]EMERGENCY BRAKE[/b][/color]  ·  %d km/h\nSpace to release once stopped" % kmh
		_info.visible = true
	elif clean_view:
		_info.visible = false
	_strip.visible = _info.visible
