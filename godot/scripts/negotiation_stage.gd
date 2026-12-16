extends Control
## Separate reading surfaces for the room, delegates, notes and player.
## All text comes from the current scenario and committed turns.

const PAPER := Color(0.96, 0.94, 0.89, 0.97)
const INK := Color(0.16, 0.14, 0.13)
const MUTED := Color(0.34, 0.31, 0.28)
const ACCENT := Color(0.39, 0.17, 0.20)
const RULE := Color(0.75, 0.70, 0.63)
var notes_open := false
var _notes: PanelContainer
var _notes_button: Button
var _notes_body: ScrollContainer
var _notes_text: Label
var _note_preview: Label
var _left: PanelContainer
var _right: PanelContainer
var _left_title: Label
var _right_title: Label
var _left_text: Label
var _right_text: Label
var _left_flag: HBoxContainer
var _right_flag: HBoxContainer
var _view_size := Vector2.ZERO
var _bottom_top := 0.0
var _header_bottom := 0.0
var _scale := 1.0
var _left_id := ""
var _right_id := ""
var _focused_actor_id := ""
var _focused_text := ""


func set_dialogue_focus(actor_id: String, text: String) -> void:
    _focused_actor_id = actor_id
    _focused_text = text

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    _notes = _panel("NotesWindow")
    add_child(_notes)
    var notes_column := _column(_notes)
    var row := HBoxContainer.new()
    notes_column.add_child(row)
    _notes_button = Button.new()
    _notes_button.text = "Noter ▾"
    _notes_button.focus_mode = Control.FOCUS_ALL
    _notes_button.pressed.connect(_toggle_notes)
    row.add_child(_notes_button)
    _note_preview = _label("", 17, MUTED)
    _note_preview.autowrap_mode = TextServer.AUTOWRAP_OFF
    _note_preview.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    _note_preview.clip_text = true
    row.add_child(_note_preview)
    _notes_body = ScrollContainer.new()
    _notes_body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    _notes_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
    _notes_body.visible = false
    notes_column.add_child(_notes_body)
    _notes_text = _label("", 18, INK)
    _notes_body.add_child(_notes_text)
    _left = _panel("LeftDelegate")
    _right = _panel("RightDelegate")
    add_child(_left)
    add_child(_right)
    var left_column := _column(_left)
    var right_column := _column(_right)
    _left_flag = HBoxContainer.new()
    _right_flag = HBoxContainer.new()
    left_column.add_child(_left_flag)
    right_column.add_child(_right_flag)
    _left_title = _label("", 21, ACCENT)
    _right_title = _label("", 21, ACCENT)
    left_column.add_child(_left_title)
    right_column.add_child(_right_title)
    _left_text = _dialogue_scroll(left_column)
    _right_text = _dialogue_scroll(right_column)
    _left.visible = false
    _right.visible = false

func _panel(node_name: String) -> PanelContainer:
    var panel := PanelContainer.new()
    panel.name = node_name
    var style := StyleBoxFlat.new()
    style.bg_color = PAPER
    style.border_color = RULE
    style.set_border_width_all(1)
    style.set_corner_radius_all(5)
    panel.add_theme_stylebox_override("panel", style)
    return panel

func _column(panel: PanelContainer) -> VBoxContainer:
    var margin := MarginContainer.new()
    for side in ["left", "right", "top", "bottom"]:
        margin.add_theme_constant_override("margin_" + side, 12 if side in ["left", "right"] else 8)
    panel.add_child(margin)
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 5)
    margin.add_child(column)
    return column

func _label(value: String, size: int, color: Color) -> Label:
    var label := Label.new()
    label.text = value
    label.set_meta("stage_font", size)
    label.add_theme_font_size_override("font_size", roundi(size * _scale))
    label.add_theme_color_override("font_color", color)
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    return label

func _dialogue_scroll(column: VBoxContainer) -> Label:
    var scroll := ScrollContainer.new()
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    column.add_child(scroll)
    var label := _label("", 19, INK)
    scroll.add_child(label)
    return label

func _toggle_notes() -> void:
    notes_open = not notes_open
    _notes_body.visible = notes_open
    _note_preview.visible = not notes_open
    _notes_button.text = "Noter ▴" if notes_open else "Noter ▾"
    _place()

func _value(value: Variant) -> String:
    if value == null:
        return ""
    return str(value).strip_edges()

func refresh(scenario: Dictionary, turns: Array, opening: Dictionary, player_actor: String, names: Dictionary) -> void:
    if _notes == null:
        return
    var actors: Variant = scenario.get("actors", [])
    var others: Array[String] = []
    if actors is Array:
        for actor in actors:
            if actor is Dictionary:
                var id := _value(actor.get("id"))
                if not id.is_empty() and id != player_actor and not others.has(id):
                    others.append(id)
    var right_id := "france" if others.has("france") else ""
    if right_id.is_empty() and others.size() > 1:
        right_id = others[1]
    var left_id := ""
    for id in others:
        if id != right_id:
            left_id = id
            break
    _left_id = left_id
    _right_id = right_id
    _set_delegate(_left, _left_title, _left_text, _left_flag, left_id, names, turns)
    _set_delegate(_right, _right_title, _right_text, _right_flag, right_id, names, turns)
    var note_lines := PackedStringArray()
    for key in ["scene", "immediate_tension", "player_goal"]:
        var line := _value(opening.get(key))
        if not line.is_empty():
            note_lines.append(line)
    if not turns.is_empty() and turns.back() is Dictionary:
        var latest: Dictionary = turns.back()
        var outcome := _value(latest.get("outcome_summary"))
        if not outcome.is_empty():
            note_lines.append("Udvikling — " + outcome)
        var updates: Variant = latest.get("issue_updates", [])
        if updates is Array:
            for update in updates:
                if update is Dictionary:
                    var recommendation := _value(update.get("recommendation"))
                    if not recommendation.is_empty():
                        note_lines.append(_value(update.get("issue_id")).replace("_", " ").capitalize() + " — " + recommendation)
        var assessment: Variant = latest.get("negotiation_assessment", {})
        if assessment is Dictionary:
            for pair in [["consequence", "Konsekvens"], ["remaining_disagreement", "Uenighed"]]:
                var line := _value(assessment.get(pair[0]))
                if not line.is_empty():
                    note_lines.append(pair[1] + " — " + line)
    if note_lines.is_empty():
        note_lines.append("Noter vises, når forhandlingen er startet.")
    _note_preview.text = note_lines[0].replace("\n", " ")
    _notes_text.text = "\n\n".join(note_lines)

func _set_delegate(panel: PanelContainer, title: Label, body: Label, flag: HBoxContainer, id: String, names: Dictionary, turns: Array) -> void:
    panel.visible = not id.is_empty()
    if id.is_empty():
        return
    title.text = str(names.get(id, id.capitalize()))
    var dialogue := ""
    if not turns.is_empty() and turns.back() is Dictionary:
        var lines: Variant = turns.back().get("dialogue", [])
        if lines is Array:
            var parts := PackedStringArray()
            for line in lines:
                if line is Dictionary and _value(line.get("actor_id")) == id:
                    var text := _value(line.get("text"))
                    if not text.is_empty():
                        parts.append(text)
            dialogue = "\n\n".join(parts)
    if id == _focused_actor_id and not _focused_text.is_empty():
        title.text += " · taler"
        dialogue = _focused_text
    body.text = dialogue if not dialogue.is_empty() else "Afventer svar fra delegationen."
    var scroll := body.get_parent() as ScrollContainer
    if scroll != null:
        scroll.scroll_vertical = 0
    for child in flag.get_children():
        flag.remove_child(child)
        child.queue_free()
    # The five-colour republic flag was used by China in 1919.
    var colors: Array = []
    match id:
        "china":
            colors = [Color8(222,41,16), Color8(255,222,0), Color8(0,62,126), Color.WHITE, Color.BLACK]
        "france":
            colors = [Color8(0,85,164), Color.WHITE, Color8(239,65,53)]
        _:
            pass
    if colors.is_empty():
        flag.visible = false
        return
    flag.visible = true
    flag.add_theme_constant_override("separation", 0)
    if id == "china":
        var stack := VBoxContainer.new()
        stack.add_theme_constant_override("separation", 0)
        flag.add_child(stack)
        for color in colors:
            var stripe := ColorRect.new()
            stripe.color = color
            stripe.custom_minimum_size = Vector2(32, 3)
            stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
            stack.add_child(stripe)
    else:
        for color in colors:
            var stripe := ColorRect.new()
            stripe.color = color
            stripe.custom_minimum_size = Vector2(11, 15)
            stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
            flag.add_child(stripe)

func place(view_size: Vector2, bottom_top: float, header_bottom: float, font_scale: float) -> void:
    _view_size = view_size
    _bottom_top = bottom_top
    _header_bottom = header_bottom
    if not is_equal_approx(_scale, font_scale):
        _scale = font_scale
        for child in find_children("*", "Label", true, false):
            if child.has_meta("stage_font"):
                child.add_theme_font_size_override("font_size", roundi(float(child.get_meta("stage_font")) * _scale))
    _notes_button.add_theme_font_size_override("font_size", roundi(18.0 * _scale))
    _place()

func _rect(control: Control, x: float, y: float, w: float, h: float) -> void:
    control.position = Vector2(x, y)
    control.size = Vector2(maxf(1, w), maxf(1, h))

func _place() -> void:
    if _notes == null or _view_size.x <= 0:
        return
    var m := 14.0 * _scale
    var notes_y := _header_bottom + 8.0
    var notes_h := minf(210.0 * _scale, _view_size.y * 0.30) if notes_open else 52.0 * _scale
    var notes_w := minf(_view_size.x - 2*m, 700.0 * _scale)
    _rect(_notes, (_view_size.x - notes_w) * 0.5, notes_y, notes_w, notes_h)
    var side_top := maxf(_view_size.y * 0.43, notes_y + notes_h + 8.0)
    var side_bottom := _bottom_top - 8.0
    var side_h := minf(240.0 * _scale, side_bottom - side_top)
    var side_w := minf(390.0 * _scale, _view_size.x * (0.32 if _view_size.x >= 850 else 0.47))
    if side_h < 72.0:
        _left.visible = false
        _right.visible = false
        return
    _left.visible = not _left_id.is_empty()
    _right.visible = not _right_id.is_empty()
    _rect(_left, m, side_bottom - side_h, side_w, side_h)
    _rect(_right, _view_size.x - m - side_w, side_bottom - side_h, side_w, side_h)
