extends Control

signal start_requested
signal continue_requested
signal settings_requested
signal reconnect_requested
signal return_requested

const INK := Color(0.94, 0.90, 0.82)
const MUTED := Color(0.75, 0.71, 0.64)
const ACCENT := Color(0.80, 0.59, 0.36)
const PANEL := Color(0.105, 0.095, 0.085, 0.97)
const EDGE := Color(0.38, 0.31, 0.24)
const WINE := Color(0.38, 0.16, 0.20)

var _card: PanelContainer
var _padding: MarginContainer
var _stack: VBoxContainer
var _body_scroll: ScrollContainer
var _kicker: Label
var _title: Label
var _body: Label
var _detail: Label
var _status: Label
var _primary: Button
var _secondary: Button
var _settings: Button
var _back: Button
var _reconnect: Button
var _return: Button
var _scenario: Dictionary = {}
var _role: Dictionary = {}
var _page := -1
var _scale := 1.0
var _ready_to_start := false
var _connected := false
var _has_save := false
var _can_return := false
var _busy := false
var _connection := "Forbinder"
var _sizes: Array = []


func _ready() -> void:
    name = "MainMenu"
    mouse_filter = Control.MOUSE_FILTER_STOP
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

    var shade := ColorRect.new()
    shade.color = Color(0.045, 0.035, 0.028, 0.40)
    shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(shade)
    shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

    _card = PanelContainer.new()
    var card_style := StyleBoxFlat.new()
    card_style.bg_color = PANEL
    card_style.border_color = EDGE
    card_style.set_border_width_all(1)
    card_style.border_width_left = 4
    card_style.set_corner_radius_all(3)
    card_style.shadow_color = Color(0, 0, 0, 0.28)
    card_style.shadow_size = 12
    _card.add_theme_stylebox_override("panel", card_style)
    add_child(_card)

    _padding = MarginContainer.new()
    _card.add_child(_padding)
    _stack = VBoxContainer.new()
    _padding.add_child(_stack)
    _kicker = _label(_stack, 15, ACCENT)
    _title = _label(_stack, 38, INK)
    var rule := ColorRect.new()
    rule.color = EDGE
    rule.custom_minimum_size.y = 1
    rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _stack.add_child(rule)

    _body_scroll = ScrollContainer.new()
    _body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    _body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    _stack.add_child(_body_scroll)
    var copy := VBoxContainer.new()
    copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    copy.add_theme_constant_override("separation", 14)
    _body_scroll.add_child(copy)
    _body = _label(copy, 22, INK)
    _detail = _label(copy, 18, MUTED)

    var actions := VBoxContainer.new()
    _stack.add_child(actions)
    _primary = _button(actions, true)
    _primary.pressed.connect(_on_primary)
    _secondary = _button(actions, false)
    _secondary.pressed.connect(_on_secondary)
    var links := HBoxContainer.new()
    _stack.add_child(links)
    _settings = _button(links, false)
    _settings.text = "Indstillinger"
    _settings.pressed.connect(func(): settings_requested.emit())
    _back = _button(links, false)
    _back.text = "Tilbage"
    _back.pressed.connect(_on_back)
    _return = _button(links, false)
    _return.text = "Til spillet"
    _return.pressed.connect(func(): return_requested.emit())
    _status = _label(_stack, 15, MUTED)
    _reconnect = _button(_stack, false)
    _reconnect.text = "Prøv forbindelsen igen"
    _reconnect.pressed.connect(func(): reconnect_requested.emit())
    resized.connect(_place_card)
    _render()
    _place_card()


func _label(parent: Control, font_size: int, color: Color) -> Label:
    var label := Label.new()
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.add_theme_color_override("font_color", color)
    label.add_theme_font_size_override("font_size", font_size)
    label.set_meta("menu_font_size", font_size)
    parent.add_child(label)
    _sizes.append(label)
    return label


func _button(parent: Control, primary: bool) -> Button:
    var button := Button.new()
    button.focus_mode = Control.FOCUS_ALL
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.set_meta("menu_font_size", 19 if primary else 17)
    button.add_theme_font_size_override("font_size", 19 if primary else 17)
    for state in ["normal", "hover", "pressed", "disabled"]:
        var box := StyleBoxFlat.new()
        box.bg_color = WINE if primary else Color(0.16, 0.14, 0.12)
        if state == "hover":
            box.bg_color = box.bg_color.lightened(0.10)
        elif state == "pressed":
            box.bg_color = box.bg_color.darkened(0.12)
        elif state == "disabled":
            box.bg_color = Color(0.15, 0.13, 0.11)
        box.border_color = EDGE if state != "hover" else ACCENT
        box.set_border_width_all(1)
        box.set_corner_radius_all(3)
        box.content_margin_left = 14
        box.content_margin_right = 14
        box.content_margin_top = 9
        box.content_margin_bottom = 9
        button.add_theme_stylebox_override(state, box)
    var focus := StyleBoxFlat.new()
    focus.draw_center = false
    focus.border_color = ACCENT
    focus.set_border_width_all(2)
    button.add_theme_stylebox_override("focus", focus)
    button.add_theme_color_override("font_color", INK)
    button.add_theme_color_override("font_disabled_color", MUTED.darkened(0.25))
    parent.add_child(button)
    _sizes.append(button)
    return button


func configure(scenario: Dictionary, role: Dictionary, has_save: bool, ready: bool,
        can_return: bool, busy: bool, connection: String, ui_scale: float, connected: bool) -> void:
    _scenario = scenario
    _role = role
    _connected = connected
    _has_save = has_save
    _ready_to_start = ready
    _can_return = can_return
    _busy = busy
    _connection = connection
    if not is_equal_approx(_scale, ui_scale):
        _scale = ui_scale
        for control in _sizes:
            control.add_theme_font_size_override("font_size", roundi(control.get_meta("menu_font_size") * _scale))
    if _card != null:
        _render()
        _place_card()


func show_home() -> void:
    _page = -1
    show()
    _render()
    if _primary != null:
        _primary.grab_focus.call_deferred()


func _place_card() -> void:
    if _card == null:
        return
    var view := size
    var margin := minf(38.0 * _scale, minf(view.x, view.y) * 0.035)
    var width := minf(580.0 * _scale, view.x - 2.0 * margin)
    var height := minf(650.0 * _scale, view.y - 2.0 * margin)
    var x := margin if view.x >= 950.0 * _scale else (view.x - width) * 0.5
    _card.position = Vector2(x, (view.y - height) * 0.5)
    _card.size = Vector2(maxf(width, 1), maxf(height, 1))
    var inset := roundi(26.0 * _scale)
    for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
        _padding.add_theme_constant_override(side, inset)
    _stack.add_theme_constant_override("separation", roundi(12.0 * _scale))


func _render() -> void:
    if _primary == null:
        return
    var metadata: Dictionary = _scenario.get("metadata", {})
    var title := str(metadata.get("title", "Fredskonferencen i Paris"))
    _back.visible = _page >= 0
    _return.visible = _page < 0 and _can_return
    _settings.visible = _page < 0
    _secondary.visible = _page < 0
    _secondary.text = "Fortsæt spil"
    _secondary.disabled = not _has_save or _busy or not _connected
    _primary.disabled = _busy if _page < 2 else not _ready_to_start or _busy
    _status.text = _connection
    _reconnect.visible = not _ready_to_start and not _busy
    match _page:
        -1:
            _kicker.text = "CASES     /     HISTORISK FORHANDLING"
            _title.text = "Paris, 1919"
            _body.text = "Fredskonferencen i Paris"
            _detail.text = "Tag plads ved forhandlingsbordet. Læs situationen, afprøv forslag og se, hvordan delegationerne reagerer."
            _primary.text = "Start spil"
        0:
            _kicker.text = "SPILPRÆSENTATION     /     1 AF 3"
            _title.text = "Paris, 1919"
            _body.text = "Freden efter verdenskrigen skal forhandles. Hvordan skal Frankrig sikres, hvem skal betale for skaderne, og hvem får indflydelse på Shandong?"
            _detail.text = "Scenarie  ·  " + title + "\nDu kan afprøve forslag og følge delegationernes modkrav. Dialogen er simuleret."
            _primary.text = "Næste · Din rolle"
        1:
            _kicker.text = "SPILPRÆSENTATION     /     2 AF 3"
            _title.text = "Din rolle"
            _body.text = str(_role.get("title", "Britisk rådgiver"))
            _detail.text = str(_role.get("introduction", "Du rådgiver den britiske delegation ved fredsforhandlingerne."))
            _primary.text = "Næste · Ved bordet"
        2:
            _kicker.text = "SPILPRÆSENTATION     /     3 AF 3"
            _title.text = "Ved bordet"
            _body.text = "Vælg et forhandlingspunkt, og fremsæt et forslag med dine egne ord. Følg hver delegations svar og de noter, der bliver gemt."
            var names := PackedStringArray()
            for actor in _scenario.get("actors", []):
                if actor is Dictionary:
                    names.append(str(actor.get("name", actor.get("title", actor.get("id", "")))))
            _detail.text = "Delegationer  ·  " + (", ".join(names) if not names.is_empty() else "Hentes fra scenariet")
            _primary.text = "Åbn forhandlingen"


func _on_primary() -> void:
    if _page == 2:
        if _ready_to_start and not _busy:
            start_requested.emit()
        return
    _page += 1
    _render()
    _body_scroll.scroll_vertical = 0


func _on_secondary() -> void:
    if _has_save and _connected and not _busy:
        continue_requested.emit()


func _on_back() -> void:
    _page = maxi(-1, _page - 1)
    _render()
    _body_scroll.scroll_vertical = 0
