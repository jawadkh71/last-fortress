extends Control

const Data = preload("res://game/combat/catalog.gd")
const View = preload("res://game/battle_view.gd")
const Worlds = preload("res://game/progression/worlds.gd")
const Guide = preload("res://game/field_guide.gd")
const BODY = preload("res://game/assets/fonts/body.tres")
const GUIDE_HEADING = preload("res://game/assets/fonts/guide_heading.tres")
const DISPLAY = preload("res://game/assets/fonts/Cinzel.ttf")

const BACK = Color("#0b1824")
const PANEL = Color("#132a3a")
const TILE = Color("#192f3e")
const EDGE = Color("#304956")
const BRASS = Color("#dca65c")
const LIGHT = Color("#f5dfb8")
const TEXT = Color("#edf1e9")
const MUTE = Color("#a7bec0")
const TEAL = Color("#9cdbcd")
const PARCHMENT = Color("#ead1a0")
const DARK_INK = Color("#2b2723")
const DANGER = Color("#ffaf8f")
const GUIDE_PAPER = Color("#f7dfaa")
const GUIDE_EDGE = Color("#ffcb73")

var game
var arena := Rect2()
var region := Rect2()
var safe := Rect2()
var hits: Dictionary = {}
var styles: Dictionary = {}
var pressed_id := ""
var touch_index := -1
var pointer := Vector2(-200, -200)
var dock_y := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = FOCUS_NONE

func reflow() -> void:
	if size.x < 30 or size.y < 30:
		return
	safe = Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var display_safe := DisplayServer.get_display_safe_area()
		var native := Vector2(get_window().size)
		if display_safe.size.x > 0 and display_safe.size.y > 0 and native.x > 0 and native.y > 0:
			var ratio := size / native
			var local_safe := Rect2(Vector2(display_safe.position) * ratio, Vector2(display_safe.size) * ratio)
			var intersection := safe.intersection(local_safe)
			if intersection.size.x > size.x * .7 and intersection.size.y > size.y * .7:
				safe = intersection
	var width := minf(safe.size.x - 32, 778)
	region = Rect2(safe.get_center().x - width * .5, safe.position.y + 12, width, safe.size.y - 24)
	var field_top := region.position.y + 152
	dock_y = region.end.y - 412
	var board_gap := 100 if game!=null and game.production_enabled else 55
	var board_height := minf(width * 1.29, dock_y - board_gap - field_top)
	arena = Rect2(region.position.x, field_top, width, maxf(225, board_height))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		pointer = event.position
		queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and touch_index < 0:
		pointer = event.position
		_pointer_event(event.position, event.pressed)
		accept_event()
	elif event is InputEventScreenTouch:
		if event.pressed and touch_index < 0:
			touch_index = event.index
			_pointer_event(event.position, true)
			accept_event()
		elif event.index == touch_index:
			touch_index = -1
			_pointer_event(event.position if not event.canceled else Vector2(-100, -100), false)
			accept_event()

func _pointer_event(position: Vector2, down: bool) -> void:
	var id := ""
	for key in hits:
		if hits[key].rect.has_point(position):
			id = key
			break
	if down:
		pressed_id = id
		queue_redraw()
		return
	if not id.is_empty() and id == pressed_id:
		game._action(hits[id].action)
	pressed_id = ""
	queue_redraw()

func hit_center(id: String) -> Vector2:
	return hits[id].rect.get_center() if hits.has(id) else Vector2(-1, -1)

func _draw() -> void:
	if game == null or game.sim == null or arena.size.x < 1:
		return
	hits.clear()
	_header()
	_arena_frame()
	_dock()
	if game.training_finished:
		hits.clear()
		var w := minf(region.size.x-26,570)
		var box := _modal(w,361,"Training Complete",game.training_name.to_upper())
		_center("Royal Seals and campaign progress stay unchanged.",Rect2(box.position+Vector2(20,154),Vector2(w-40,48)),18,MUTE)
		_action_button("exit_training",["hq_return"],Rect2(box.position+Vector2(25,245),Vector2(w-50,68)),"Back to Armory","gold")
	elif game.sim.phase == "dead":
		hits.clear()
		_results()
	elif game.sim.phase == "draft":
		hits.clear()
		_draft()
	elif not game.overlay.is_empty():
		hits.clear()
		_menu()
	else:
		var topic: String = game.battle_tip()
		if not topic.is_empty():
			_battle_guide(topic)

func _panel(rect: Rect2, fill: Color, outline: Color = Color.TRANSPARENT, radius: int = 15, weight: int = 1) -> void:
	var key := "%s:%s:%s:%s" % [fill.to_html(), outline.to_html(), radius, weight]
	var style: StyleBoxFlat
	if styles.has(key):
		style = styles[key]
	else:
		style = StyleBoxFlat.new()
		style.bg_color = fill
		style.set_corner_radius_all(radius)
		style.set_border_width_all(weight if outline.a > 0 else 0)
		style.border_color = outline
		style.anti_aliasing_size = 1
		styles[key] = style
	draw_style_box(style, rect)

func _text(value: String, at: Vector2, px: int, color: Color = TEXT, face: Font = BODY, width: float = -1) -> void:
	draw_string(face, at, value, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)

func _center(value: String, rect: Rect2, px: int, color: Color = TEXT, face: Font = BODY) -> void:
	draw_string(face, Vector2(rect.position.x, rect.get_center().y + px * .36), value, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, px, color)

func _wrap(value: String, at: Vector2, width: float, px: int, tone: Color, max_lines: int = 2) -> void:
	var rows: Array[String] = []
	var line := ""
	for word in value.split(" ", false):
		var candidate := word if line.is_empty() else line + " " + word
		if BODY.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width and not line.is_empty():
			rows.append(line)
			line = word
		else:
			line = candidate
	if not line.is_empty():
		rows.append(line)
	for i in range(mini(rows.size(), max_lines)):
		_text(rows[i], at + Vector2(0, i * (px + 4)), px, tone)

func _button(id: String, action: Array, rect: Rect2, enabled: bool = true, style: String = "navy") -> Color:
	var look := TILE if enabled else BACK.lerp(TILE, .60)
	var stroke := EDGE if enabled else Color("#263e4a")
	var label := TEXT if enabled else MUTE
	if style == "gold":
		look = PARCHMENT if enabled else Color("#453d30")
		stroke = BRASS if enabled else Color("#5a5141")
		label = DARK_INK if enabled else Color("#ded0b4")
	elif style == "selected":
		look = Color("#30453f") if enabled else TILE
		stroke = BRASS
	if enabled:
		hits[id] = {"rect":rect, "action":action}
		if id == pressed_id:
			look = look.darkened(.19) if style == "gold" else look.lerp(BRASS, .24)
			stroke = LIGHT
		elif touch_index < 0 and rect.has_point(pointer):
			look = look.lerp(BRASS, .11)
	var drop := 3 if enabled and id == pressed_id else 0
	if enabled:
		_panel(Rect2(rect.position + Vector2(0,4),rect.size),Color("#09151e"),Color.TRANSPARENT,12)
	rect.position.y += drop
	_panel(rect, look, stroke, 12, 2)
	return label

func _action_button(id: String, action: Array, rect: Rect2, value: String, style: String = "navy", enabled: bool = true) -> void:
	var tone := _button(id, action, rect, enabled, style)
	if enabled and id == pressed_id: rect.position.y += 3
	_center(value, rect, 24, tone)

func _battle_guide(id: String) -> void:
	var box := Rect2(region.position.x+2,dock_y-93,region.size.x-4,94)
	var s = game.sim
	if id=="upgrade" and game.selected!=0:
		_show_tip(id,box,["mount_0"],"Tap Mount I", "Select your starting weapon to upgrade it.")
	elif id=="mount" and game.selected==1:
		var targets: Array[String] = []
		for offer in s.recruit_offers(): targets.append("recruit_"+offer)
		var detail := "Cannon hits groups. Frost Crystal slows them." if s.mounts[0].id=="archer" else "Tap a weapon card to buy and mount it."
		_show_tip(id,box,targets,"Choose your second weapon",detail)
	elif id=="evolution" and not s.evolution_reason(game.selected).is_empty():
		for i in range(s.mounts.size()):
			if s.evolution_reason(i).is_empty():
				_show_tip(id,box,["mount_%s" % i],"Select a weapon to evolve","Tap the marked mount, then tap Evolve.")
				break
	else:
		_show_tip(id,box)

func _show_tip(id: String, box: Rect2, targets: Array[String] = [], heading: String = "", detail: String = "") -> void:
	var tip: Array = Guide.TOPICS[id]
	if targets.is_empty() and not str(tip[0]).is_empty(): targets = [tip[0]]
	for target in targets:
		if hits.has(target): _guide_focus(hits[target].rect)
	var compact := box.size.y<70
	_panel(box.grow(2),Color("#28302d"),Color("#83582d"),13,2)
	_panel(box,GUIDE_PAPER,GUIDE_EDGE,12,3)
	var medallion := box.position + Vector2(32,box.size.y*.5)
	draw_circle(medallion,18 if compact else 21,DARK_INK)
	_icon(tip[3],medallion,10 if compact else 12,GUIDE_PAPER)
	var title: String = tip[1] if heading.is_empty() else heading
	var copy: String = tip[2] if detail.is_empty() else detail
	_text(title,box.position+Vector2(63,box.size.y*.5+9 if compact else 35),26 if compact else 29,DARK_INK,GUIDE_HEADING,box.size.x-174)
	if not compact:
		_wrap(copy,box.position+Vector2(63,60),box.size.x-178,21,Color("#4c3727"),2)
	var dismiss := Rect2(box.end.x-100,box.position.y+5,94,box.size.y-11)
	_action_button("guide_dismiss",["guide_dismiss",id],dismiss,"Skip","navy")

func _guide_focus(rect: Rect2) -> void:
	_panel(rect.grow(5),Color.TRANSPARENT,Color("#574029"),14,4)
	_panel(rect.grow(2),Color.TRANSPARENT,GUIDE_EDGE,12,3)
	var at := Vector2(rect.end.x-16,rect.position.y-7)
	draw_colored_polygon(PackedVector2Array([at+Vector2(-13,-10),at+Vector2(13,-10),at+Vector2(0,8)]),DARK_INK)
	draw_colored_polygon(PackedVector2Array([at+Vector2(-9,-7),at+Vector2(9,-7),at+Vector2(0,5)]),GUIDE_EDGE)

func _icon_button(id: String, action: Array, rect: Rect2, value: String, glyph: String,
		style: String = "navy", enabled: bool = true, px: int = 23) -> void:
	var tone := _button(id,action,rect,enabled,style)
	var ink := tone if style == "gold" or not enabled else BRASS
	var offset := Vector2(0,3) if enabled and id == pressed_id else Vector2.ZERO
	var text_width := BODY.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var left := rect.get_center().x - (text_width+34)*.5
	var center := rect.get_center() + offset
	_icon(glyph,Vector2(left+11,center.y),11,ink)
	_center(value,Rect2(Vector2(left+34,rect.position.y+offset.y),Vector2(text_width,rect.size.y)),px,tone)

func _header() -> void:
	var x := region.position.x
	var y := region.position.y
	var width := region.size.x
	_badge(Vector2(x + 24, y + 24), 17)
	_text("TRAINING" if game.training else "LAST FORTRESS", Vector2(x + 51, y + 35), 33, LIGHT, DISPLAY)
	var pause := Rect2(region.end.x - 74, y, 74, 61)
	var speed_rect := Rect2(pause.position.x - 92, y, 82, 61)
	var tone := _button("pause", ["pause"], pause)
	_icon("pause", pause.get_center(), 12, tone)
	var open: bool = game.profile.state.speed_unlocked and not game.training
	tone = _button("speed", ["speed"], speed_rect, open)
	_center("%s×" % game.speed, speed_rect, 21, tone if open else MUTE)
	if not open:
		_icon("lock", speed_rect.end - Vector2(11, 12), 4.5, BRASS)
	var row := Rect2(x, y + 71, width, 66)
	_panel(row, PANEL, EDGE, 12, 2)
	var gold_x := row.end.x - 168
	var wave_x := row.position.x + 126
	_text("WAVE", Vector2(x + 16, row.position.y + 23), 17, MUTE)
	_text(str(game.sim.wave), Vector2(x + 16, row.position.y + 53), 29, LIGHT, DISPLAY)
	draw_line(Vector2(wave_x - 12, row.position.y + 14), Vector2(wave_x - 12, row.end.y - 13), Color("#2e4752"), 2)
	var hp: int = game.sim.hp
	var max_hp: int = game.sim.max_hp
	_icon("shield", Vector2(wave_x + 5, row.position.y + 21), 8, TEAL)
	_text("KEEP", Vector2(wave_x + 20, row.position.y + 26), 17, MUTE)
	var health_label := "%s / %s" % [hp, max_hp]
	var values_width := BODY.get_string_size(health_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	_text(health_label, Vector2(gold_x - 13 - values_width, row.position.y + 28), 20, TEXT)
	var health_bar := Rect2(wave_x - 2, row.position.y + 40, gold_x - wave_x - 9, 12)
	_meter(health_bar, float(hp) / max_hp, TEAL if hp > max_hp * .40 else DANGER)
	draw_line(Vector2(gold_x + 2, row.position.y + 14), Vector2(gold_x + 2, row.end.y - 13), Color("#2e4752"), 2)
	_icon("gold", Vector2(gold_x + 32, row.position.y + 33), 13, BRASS)
	_text(_compact(game.sim.gold), Vector2(gold_x + 52, row.position.y + 42), 26, LIGHT)

func _badge(at: Vector2, radius: float) -> void:
	_icon("shield", at, radius, BRASS)
	var points := PackedVector2Array([at + Vector2(-7, 5), at + Vector2(-7, -3), at + Vector2(-3, -3),
		at + Vector2(-3, -7), at + Vector2(3, -7), at + Vector2(3, -3), at + Vector2(7, -3), at + Vector2(7, 5)])
	draw_colored_polygon(points, Color("#2a3f3b"))

func _meter(rect: Rect2, ratio: float, fill: Color) -> void:
	_panel(rect, Color("#0b1b27"), Color.TRANSPARENT, 4)
	var length := rect.size.x * clampf(ratio, 0, 1)
	if length >= 2:
		_panel(Rect2(rect.position, Vector2(length, rect.size.y)), fill, Color.TRANSPARENT, 4)

func _compact(amount: int) -> String:
	if amount < 10000:
		return str(amount)
	if amount < 1000000:
		return "%.1fK" % (amount / 1000.0)
	return "%.1fM" % (amount / 1000000.0)

func _arena_frame() -> void:
	var x := arena.position.x
	var y := arena.position.y
	var width := arena.size.x
	var boss: Dictionary = {}
	for enemy in game.sim.enemies:
		if Data.is_boss(enemy.id):
			boss = enemy
			break
	if not boss.is_empty():
		var width_b := minf(532, width - 38)
		var block := Rect2(arena.get_center().x - width_b / 2, y + 15, width_b, 72)
		_panel(block, Color("#14212bed"), Color("#d08c60"), 10, 2)
		var name: String = "BRIAR RAM · DOUBLE SIEGE" if boss.id == "boss" and game.sim.wave > 10 else Data.ENEMIES[boss.id].name.to_upper()
		_text(name, block.position + Vector2(15, 26), 21, LIGHT, DISPLAY)
		if boss.state == "brace":
			var tell: String = boss.get("tell","CHARGING")
			var tell_width := BODY.get_string_size(tell,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
			_text(tell, Vector2(block.end.x - tell_width - 14, block.position.y + 26), 16, DANGER)
		_meter(Rect2(block.position + Vector2(15, 44), Vector2(block.size.x - 30, 11)), float(boss.hp) / boss.max, DANGER)
	else:
		var caption := Worlds.name_of(game.sim.world_id).to_upper()
		if game.sim.run_mode=="endless": caption += " · ENDLESS"
		if game.sim.run_mode=="daily": caption = "DAILY · WAVE %s GOAL" % int(game.sim.daily_rules.goal)
		var label := Rect2(x + 12, y + 11, clampf(DISPLAY.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+43,222,365), 37)
		_panel(label, Color("#172e2ddd"), Color("#a9aa745f"), 6)
		_icon("diamond", label.position + Vector2(16, 18), 5, BRASS)
		_text(caption, label.position + Vector2(29, 25), 15, LIGHT, DISPLAY)
		var meter := Rect2(arena.end.x - 128, y + 11, 116, 37)
		_panel(meter, Color("#172e2ddd"), Color("#a9aa745f"), 6)
		_meter(Rect2(meter.position + Vector2(10, 15), Vector2(96, 7)),
			float(game.sim.wave_tick) / maxf(1, game.sim.wave_length), Color("#ddbc7e"))
	var info := Rect2(x, arena.end.y + 8, width, maxf(37, dock_y - arena.end.y - 15))
	var copy := _hint()
	if not copy.is_empty() and game.battle_tip().is_empty():
		_center(copy, info, 21, LIGHT if game.note_time > 0 else MUTE)

func _hint() -> String:
	if game.save_fault:
		return "Local save unavailable · this battle can continue."
	if game.note_time > 0:
		return game.note
	if game.production_enabled:
		return ""
	if game.sim.tick < 260:
		return "Your weapons fire automatically. Spend gold on upgrades."
	if game.sim.metrics.upgrade < 0 and game.sim.gold >= 24:
		return "An upgrade is ready. Try increasing Archer damage."
	if game.sim.recruit.is_empty() and game.sim.available_slots() >= 2:
		return "Open mount II to choose Cannon or Frost Crystal."
	if game.sim.phase == "battle" and game.sim.wave >= 22:
		return "Flank assault · watch the lanes behind the keep."
	return ""

func _dock() -> void:
	var x := region.position.x
	var w := region.size.x
	var y := dock_y
	var s = game.sim
	_panel(Rect2(x, y, w, 412), PANEL, EDGE, 17, 2)
	_text("DEFENSE", Vector2(x + 16, y + 35), 27, LIGHT, DISPLAY)
	var fill_text := "%s / %s MOUNTS" % [s.mounts.size(), s.available_slots()]
	var fill_width := BODY.get_string_size(fill_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	_text(fill_text, Vector2(x + w - fill_width - 18, y + 34), 17, MUTE)
	var tile_width := (w - 60) / 4.0
	var names := ["I", "II", "III", "IV"]
	var targeted := {}
	for enemy in s.enemies:
		if enemy.has("siege_target"):
			targeted[int(enemy.siege_target)] = true
	for i in range(4):
		var rect := Rect2(x + 15 + i * (tile_width + 10), y + 51, tile_width, 88)
		var occupied: bool = i < s.mounts.size()
		var open: bool = i < s.available_slots() and i <= s.mounts.size()
		var recruit_ready: bool = open and not occupied and s.gold >= s.recruit_cost()
		var tone := _button("mount_%s" % i, ["select", i], rect, open,
			"selected" if game.selected == i or recruit_ready else "navy")
		var mark := str(names[i])
		_text(mark, rect.position + Vector2(12, 53), 24, BRASS if open else MUTE, DISPLAY)
		if occupied:
			var mount: Dictionary = s.mounts[i]
			var art: String = mount.get("evolution","")
			var icon := View.sprite(mount.id if art.is_empty() else art)
			var remaining: int = s.mount_jam_ticks(i)
			var status := ""
			var caution := DANGER
			if remaining>0:
				status = "JAMMED %ss" % ceili(float(remaining)/Data.HZ)
			elif targeted.has(i):
				status = "TARGETED"
			elif mount.get("siege_hits",0)>0:
				status = "%s / %s HITS" % [mount.siege_hits,Data.MOUNT_SIEGE_HITS]
				caution = LIGHT
			var icon_size := 72.0 if status.is_empty() else 56.0
			draw_texture_rect(icon, Rect2(rect.end.x-icon_size-3,rect.position.y+6,icon_size,icon_size),false,
				Color("#9fadb2") if remaining>0 else Color.WHITE)
			if not status.is_empty():
				var badge := Rect2(rect.position+Vector2(5,56),Vector2(rect.size.x-10,27))
				_panel(badge,Color("#36262b"),caution,6,1)
				_center(status,badge,20,caution)
		elif open:
			_icon("plus", rect.get_center() + Vector2(12, 0), 11, tone)
		else:
			_icon("lock", rect.get_center() + Vector2(13, 0), 9, MUTE)
	var body := Rect2(x + 15, y + 155, w - 30, 149)
	if game.selected < s.mounts.size():
		_weapon_cards(body)
	else:
		_recruit_cards(body)
	var repairs_left: int = s.repair_limit() - s.repairs
	var repair_rect := Rect2(x + 15, y + 315, w - 30, 81)
	var fee: int = s.repair_price() if repairs_left > 0 else 0
	var usable: bool = repairs_left > 0 and s.hp < s.max_hp and s.gold >= fee
	var tone := _button("repair", ["repair", s.repairs], repair_rect, usable)
	_icon("repair", repair_rect.position + Vector2(27, 40), 12, TEAL if usable else MUTE)
	_text("Repair", repair_rect.position + Vector2(49, 48), 25, tone)
	var copy := "%s left · +%s%% health" % [repairs_left,20+s.research_effect("repair")]
	if repairs_left == 0:
		copy = "Repairs used"
	elif s.hp >= s.max_hp:
		copy = "%s left · keep at full health" % repairs_left
	_text(copy, repair_rect.position + Vector2(156, 47), 19, MUTE)
	if repairs_left > 0:
		_cost(repair_rect.end - Vector2(83, 41), fee, usable)

func _weapon_cards(rect: Rect2) -> void:
	var s = game.sim
	var slot: int = game.selected
	var mount: Dictionary = s.mounts[slot]
	var evolution: String = mount.get("evolution","")
	var title: String = Data.WEAPONS[mount.id].name if evolution.is_empty() else Data.EVOLUTIONS[evolution].name
	_text(title, rect.position + Vector2(2, 23), 24, TEXT)
	if s.expanded and s.wave >= 8:
		var open := Rect2(rect.end.x - 160, rect.position.y - 9, 160, 45)
		_action_button("evolution_view",["evolution_view"],open,"Evolve" if evolution.is_empty() else "Evolution","gold" if s.evolution_reason(slot).is_empty() else "navy")
	var width := (rect.size.x - 10) * .5
	for i in range(2):
		var stat := "power" if i == 0 else "tempo"
		var card := Rect2(rect.position + Vector2(i * (width + 10), 37), Vector2(width, 105))
		var rank: int = mount[stat]
		var fee: int = s.rank_price(slot,stat)
		var available: bool = rank < Data.rank_cap() and s.gold >= fee
		var highlight: bool = available and rank == 0 and s.metrics.upgrade < 0 and i == 0
		var tone := _button("rank_" + stat, ["rank", slot, stat, rank], card, available, "gold" if highlight else "navy")
		var sub := DARK_INK if highlight else MUTE
		_icon("bolt" if i == 1 else "burst", card.position + Vector2(24, 52), 12, tone)
		_text("Damage" if i == 0 else "Fire rate", card.position + Vector2(46, 45), 26, tone)
		_text("Rank %s / %s" % [rank, Data.rank_cap()], card.position + Vector2(46, 75), 18, sub)
		if rank >= Data.rank_cap():
			_text("MAX", card.end - Vector2(61, 45), 16, sub)
		else:
			_cost(card.end - Vector2(82, 51), fee, available, DARK_INK if highlight else BRASS)

func _recruit_cards(rect: Rect2) -> void:
	var s = game.sim
	var first: bool = s.recruit.is_empty()
	var choices: Array = s.recruit_offers()
	var price: int = s.recruit_cost()
	if choices.size() > 2:
		_text("Available weapons",rect.position + Vector2(2,22),24,TEXT)
		var browse := Rect2(rect.position + Vector2(0,37),Vector2(rect.size.x,105))
		var ink := _button("recruit_view",["recruit_view"],browse,true,"navy")
		for i in range(choices.size()):
			draw_texture_rect(View.sprite(choices[i]),Rect2(browse.position + Vector2(8 + i * 53,21),Vector2(60,60)),false)
		_text("Choose a weapon",browse.position + Vector2(47 + choices.size()*53,48),24,ink)
		_text("%s offers  ·  %s gold" % [choices.size(),price],browse.position + Vector2(47 + choices.size()*53,77),17,MUTE)
		return
	var width := (rect.size.x - 10) * .5
	_text("Recruit a weapon" if first else "Add another mount", rect.position + Vector2(2, 23), 24, TEXT)
	for i in range(2):
		var id: String = choices[i]
		var card := Rect2(rect.position + Vector2(i * (width + 10), 37), Vector2(width, 105))
		var can_buy: bool = s.gold >= price and s.mounts.size() < s.available_slots()
		var tone := _button("recruit_" + id, ["buy_mount", id, s.mounts.size()], card, can_buy)
		draw_texture_rect(View.sprite(id), Rect2(card.position + Vector2(4, 13), Vector2(80, 80)), false, Color.WHITE if can_buy else Color(.72, .78, .78))
		_text(Data.WEAPONS[id].name, card.position + Vector2(82, 43), 23, tone)
		var subtitle := {"cannon":"Clears groups", "frost":"Slows rushes", "archer":"Fast focus fire"}
		_text(subtitle[id], card.position + Vector2(82, 73), 17, MUTE)
		_cost(card.end - Vector2(64, 52), price, can_buy)

func _recruit_menu() -> void:
	var s = game.sim
	var choices: Array[String] = s.recruit_offers()
	var w := minf(region.size.x - 25, 625)
	var box := _modal(w, 240 + choices.size() * 107, "Choose a Weapon", "NEW MOUNT")
	for i in range(choices.size()):
		var id := choices[i]
		var card := Rect2(box.position + Vector2(26, 139 + i * 107), Vector2(w - 52, 97))
		var tone := _button("recruit_" + id,["buy_mount",id,s.mounts.size()],card,s.gold >= s.recruit_cost())
		draw_texture_rect(View.sprite(id),Rect2(card.position + Vector2(9,7),Vector2(79,79)),false)
		_text(Data.WEAPONS[id].name,card.position + Vector2(92,34),23,tone,DISPLAY)
		_wrap(Data.WEAPONS[id].description,card.position + Vector2(92,64),card.size.x - 177,17,MUTE,2)
		_cost(card.end - Vector2(65,47),s.recruit_cost(),s.gold >= s.recruit_cost())
	_action_button("close_recruit",["resume"],Rect2(box.position.x+26,box.end.y-72,w-52,54),"Back")

func _evolution_menu() -> void:
	var s = game.sim
	var mount: Dictionary = s.mounts[game.selected]
	var choices: Array = Data.PATHS[mount.id]
	var w := minf(region.size.x - 25, 632)
	var box := _modal(w, 552, "Weapon Evolution", Data.WEAPONS[mount.id].name.to_upper())
	var reason: String = s.evolution_reason(game.selected)
	var existing: String = mount.get("evolution","")
	_center("Choose one permanent path for this mount" if reason.is_empty() else reason,
		Rect2(box.position + Vector2(18,126),Vector2(w-36,33)),18,LIGHT if reason.is_empty() else MUTE)
	for i in range(choices.size()):
		var id: String = choices[i]
		var data: Dictionary = Data.EVOLUTIONS[id]
		var card := Rect2(box.position + Vector2(23,178 + i * 133),Vector2(w-46,121))
		var owned: bool = s.evolution_unlocked(id)
		var available := reason.is_empty() and owned
		var tone := _button("evolve_" + id,["evolve",game.selected,id],card,available,
			"gold" if available else "selected" if existing == id else "navy")
		draw_texture_rect(View.sprite(id),Rect2(card.position + Vector2(4,11),Vector2(100,100)),false)
		var sub := DARK_INK if available else MUTE
		_text(data.name,card.position + Vector2(105,32),23,tone,DISPLAY)
		_wrap(data.description,card.position + Vector2(105,60),card.size.x-130,17,sub,2)
		if existing == id:
			_text("EQUIPPED",card.position + Vector2(105,105),17,TEAL)
		elif not owned:
			_text("LOCKED IN ARMORY",card.position+Vector2(105,105),16,BRASS)
		elif existing.is_empty():
			_cost(card.position + Vector2(115,102),s.evolution_price(),available,DARK_INK if available else BRASS)
	_action_button("close_evolution",["resume"],Rect2(box.position.x+23,box.end.y-72,w-46,54),"Back")

func _cost(at: Vector2, amount: int, enabled: bool, highlight: Color = BRASS) -> void:
	_icon("gold", at, 8, highlight if enabled else MUTE)
	_text(str(amount), at + Vector2(15, 8), 20, highlight if enabled else MUTE)

func _modal(width: float, height: float, title: String, strap: String) -> Rect2:
	draw_rect(Rect2(Vector2.ZERO, size), Color(.018, .046, .067, .82))
	var box := Rect2(safe.get_center() - Vector2(width, height) * .5, Vector2(width, height))
	_panel(box.grow(5), Color("#101e27"), Color("#593e29"), 22, 2)
	_panel(box, Color("#142836"), BRASS, 18, 2)
	_center(strap, Rect2(box.position + Vector2(12, 18), Vector2(width - 24, 30)), 17, BRASS)
	_center(title, Rect2(box.position + Vector2(12, 52), Vector2(width - 24, 53)), 37, LIGHT, DISPLAY)
	draw_line(box.position + Vector2(34, 116), Vector2(box.end.x - 34, box.position.y + 116), Color("#52605a"), 1)
	_icon("diamond", Vector2(box.get_center().x, box.position.y + 116), 6, BRASS)
	return box

func _draft() -> void:
	var w := minf(region.size.x - 20, 620)
	var allow_reroll: bool = game.sim.rerolls+game.sim.free_rerolls>0
	var first: bool = game.battle_tip()=="draft"
	var spacing := 19 if first else 0
	var box := _modal(w, (686 if allow_reroll else 610)+spacing, "Choose a Power", "WAVE %s CLEARED" % game.sim.wave)
	if not first:
		_center("Battle paused · choose one", Rect2(box.position + Vector2(18, 128), Vector2(w - 36, 31)), 18, MUTE)
	var targets: Array[String] = []
	for i in range(game.sim.draft.size()):
		var id: String = game.sim.draft[i]
		var p: Dictionary = Data.POWERS[id]
		var rect := Rect2(box.position + Vector2(27, 180 + spacing + i * 128), Vector2(w - 54, 111))
		var tone := _button("power_" + id, ["power", id], rect, true, "gold")
		targets.append("power_"+id)
		_panel(Rect2(rect.position + Vector2(15, 19), Vector2(55, 65)), Color("#baa273"), Color("#9b7943"), 9)
		_icon(p.icon, rect.position + Vector2(43, 50), 15, DARK_INK)
		_text(p.name, rect.position + Vector2(85, 36), 24, tone, DISPLAY)
		if game.sim.expanded:
			var group := Data.power_group(id).to_upper()
			var width := BODY.get_string_size(group,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
			_text(group,rect.position + Vector2(rect.size.x-width-18,24),12,Color("#735736"))
		_wrap(p.description, rect.position + Vector2(85, 67), rect.size.x - 121, 19, DARK_INK)
		_icon("chevron", rect.end - Vector2(23, 55), 7, DARK_INK)
	if allow_reroll:
		var cost: int = game.sim.reroll_price()
		_action_button("reroll",["reroll",game.sim.draft_rng],Rect2(box.position+Vector2(27,563+spacing),Vector2(w-54,68)),
			"Reroll · Free" if cost==0 else "Reroll · %s gold" % cost,"navy",game.sim.gold>=cost)
	if first:
		_show_tip("draft",Rect2(box.position+Vector2(27,127),Vector2(w-54,55)),targets)

func _results() -> void:
	var s = game.sim
	var w := minf(region.size.x - 20, 634)
	var box := _modal(w, 737, "The Keep Has Fallen", "RUN COMPLETE")
	var width := w - 56
	var x := box.position.x + 28
	var y := box.position.y + 143
	var cause: String = Data.ENEMIES.get(s.metrics.cause, {"name":"Enemy assault"}).name
	_center("Final blow · " + cause, Rect2(x, y - 5, width, 37), 20, DANGER)
	var cell := (width - 20) / 3.0
	var numbers := [str(s.wave), _clock(s.tick), _compact(s.kills)]
	var labels := ["WAVE", "TIME", "KILLS"]
	for i in range(3):
		var r := Rect2(x + i * (cell + 10), y + 52, cell, 98)
		_panel(r, TILE, EDGE, 12)
		_center(numbers[i], Rect2(r.position + Vector2(0, 8), Vector2(cell, 51)), 30, LIGHT, DISPLAY)
		_center(labels[i], Rect2(r.position + Vector2(0, 58), Vector2(cell, 26)), 14, MUTE)
	_text("Best cleared wave  %s" % int(game.profile.state.best), Vector2(x + 3, y + 185), 20, LIGHT)
	_text("Weapons", Vector2(x + 3, y + 229), 20, TEAL)
	var weapon_names: Array[String] = []
	for mount in s.mounts:
		var evolution: String = mount.get("evolution","")
		weapon_names.append(Data.WEAPONS[mount.id].name if evolution.is_empty() else Data.EVOLUTIONS[evolution].name)
	_wrap(" · ".join(weapon_names), Vector2(x + 3, y + 257), width - 14, 21, TEXT, 2)
	_text("Powers", Vector2(x + 3, y + 320), 20, TEAL)
	var power_names: Array[String] = []
	for id in s.history:
		if not power_names.has(Data.POWERS[id].name):
			power_names.append(Data.POWERS[id].name)
	var powers_copy := "No powers chosen" if power_names.is_empty() else " · ".join(power_names)
	_wrap(powers_copy, Vector2(x + 3, y + 350), width - 14, 20, TEXT, 3)
	_action_button("retry", ["retry"], Rect2(x, box.end.y - 140, width, 66), "Defend Again", "gold")
	_action_button("same_seed", ["same_seed"], Rect2(x, box.end.y - 63, width, 47), "Replay Same Seed")

func _clock(ticks: int) -> String:
	var seconds := ticks / Data.HZ
	return "%02d:%02d" % [seconds / 60, seconds % 60]

func _menu() -> void:
	var w := minf(region.size.x - 26, 570)
	match game.overlay:
		"pause":
			var height := 519 if game.campaign_enabled and not game.training else 425
			var box := _modal(w, height, "Battle Paused", game.training_name.to_upper() if game.training else "WAVE %s" % game.sim.wave)
			var x := box.position.x + 27
			_action_button("resume", ["resume"], Rect2(x, box.position.y + 147, w - 54, 72), "Resume", "gold")
			_action_button("settings", ["settings"], Rect2(x, box.position.y + 232, w - 54, 66), "Settings")
			if game.training:
				_action_button("exit_training",["hq_return"],Rect2(x,box.position.y+311,w-54,66),"Back to Armory")
			elif game.campaign_enabled:
				_action_button("hq_return",["hq_return"],Rect2(x,box.position.y+311,w-54,66),"Save and Return to HQ")
				_action_button("restart",["confirm"],Rect2(x,box.position.y+390,w-54,66),"End Run")
			else:
				_action_button("restart", ["confirm"], Rect2(x, box.position.y + 311, w - 54, 66), "Restart Run")
		"end_confirm":
			var box := _modal(w,430,"End This Run","WAVE %s" % game.sim.wave)
			var x := box.position.x+27
			_wrap("Collect the Seals you earned from completed waves and boss kills. Your battle will end.",
				Vector2(x,box.position.y+164),w-54,20,MUTE,3)
			_action_button("end_run",["end_run"],Rect2(x,box.position.y+260,w-54,65),"End and Collect","gold")
			_action_button("cancel_restart",["cancel_restart"],Rect2(x,box.position.y+340,w-54,60),"Cancel")
		"continue", "confirm":
			var resume: bool = game.overlay == "continue"
			var box := _modal(w, 399, "Continue Battle" if resume else "Restart Run", "WAVE %s" % game.sim.wave)
			var x := box.position.x + 27
			var info := "Continue from the start of your last saved wave." if resume else "Start over with a fresh keep and zero run gold."
			_wrap(info, Vector2(x, box.position.y + 160), w - 54, 20, MUTE)
			if resume:
				_action_button("resume", ["resume"], Rect2(x, box.position.y + 204, w - 54, 62), "Continue", "gold")
				_action_button("retry", ["retry"], Rect2(x, box.position.y + 282, w - 54, 62), "New Run")
			else:
				_action_button("retry", ["retry"], Rect2(x, box.position.y + 204, w - 54, 62), "Restart", "gold")
				_action_button("cancel_restart", ["cancel_restart"], Rect2(x, box.position.y + 282, w - 54, 62), "Cancel")
		"settings":
			_settings(w)
		"recruit":
			_recruit_menu()
		"evolution":
			_evolution_menu()

func _settings(width: float) -> void:
	var box := _modal(width, 860 if game.production_enabled else 586, "Settings", "BATTLE PAUSED")
	var base := box.position + Vector2(27, 145)
	_preference_rows(base,width-54,76)
	_action_button("pause_menu", ["pause"], Rect2(base.x, box.end.y - 76, width - 54, 59), "Back", "gold")

func _preference_rows(base: Vector2, width: float, step: int) -> void:
	var keys := ["music","sfx","haptics","reduced_motion","camera_shake","effects","frame_rate","guide"]
	var labels := ["Music and ambience","Battle sounds","Haptics","Reduced motion","Camera shake","Effects intensity","Frame limit","In-game hints"]
	var icons := ["clock","cannon","bolt","target","burst","frost","gear","book"]
	for i in range(keys.size() if game.production_enabled else 4):
		var key: String = keys[i]
		var name_string: String = labels[i]
		var row := Rect2(base + Vector2(0,i*step),Vector2(width,step-9))
		_panel(row, TILE, EDGE, 12)
		_icon(icons[i],row.position+Vector2(26,row.size.y*.5),10,TEAL)
		_text(name_string, row.position + Vector2(46, row.size.y*.5+8), 21, TEXT)
		if i < 2:
			var volume: float = game.profile.state[key]
			_action_button(key + "_less", ["setting", key, -1], Rect2(row.end.x - 168, row.position.y + 6, 49, row.size.y-12), "−", "navy", volume > 0)
			_center("%s%%" % roundi(volume * 100), Rect2(row.end.x - 118, row.position.y + 6, 62,row.size.y-12), 17, MUTE)
			_action_button(key + "_more", ["setting", key, 1], Rect2(row.end.x - 55, row.position.y + 6, 49,row.size.y-12), "+", "navy", volume < 1)
		elif key=="guide":
			var enabled: bool = game.profile.state.guide.enabled
			_action_button("guide_replay",["guide_replay"],Rect2(row.end.x-228,row.position.y+6,137,row.size.y-12),"Replay")
			_action_button(key,["setting",key,0],Rect2(row.end.x-83,row.position.y+6,76,row.size.y-12),"On" if enabled else "Off","selected" if enabled else "navy")
		else:
			var on := false
			var value := ""
			match key:
				"effects": value = ["Low","Standard","High"][int(game.profile.state.effects)]
				"frame_rate": value = "%s FPS" % int(game.profile.state.frame_rate)
				_:
					on = bool(game.profile.state[key])
					value = "On" if on else "Off"
			_action_button(key,["setting",key,0],Rect2(row.end.x-152,row.position.y+6,145,row.size.y-12),
				value,"selected" if on else "navy")

func _icon(kind: String, at: Vector2, r: float, color: Color) -> void:
	match kind:
		"gold":
			draw_circle(at, r, color)
			draw_arc(at, r * .67, 0, TAU, 20, Color("#785533"), maxf(1, r * .15), true)
			draw_line(at + Vector2(0, -r * .43), at + Vector2(0, r * .43), Color("#785533"), maxf(1, r * .18), true)
		"pause":
			for side in [-1, 1]:
				draw_rect(Rect2(at + Vector2(side * r * .51 - r * .22, -r), Vector2(r * .44, 2 * r)), color)
		"diamond":
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r * .75, 0), at + Vector2(0, r), at + Vector2(-r * .75, 0)]), color)
		"shield":
			draw_colored_polygon(PackedVector2Array([at + Vector2(-r, -r * .68), at + Vector2(0, -r), at + Vector2(r, -r * .68),
				at + Vector2(r * .84, r * .38), at + Vector2(0, r * 1.12), at + Vector2(-r * .84, r * .38)]), color)
		"lock":
			draw_arc(at + Vector2(0, -r * .25), r * .57, PI, TAU, 14, color, 2, true)
			draw_rect(Rect2(at + Vector2(-r * .74, -r * .12), Vector2(1.48, 1.03) * r), color)
		"plus", "repair":
			draw_line(at + Vector2(-r, 0), at + Vector2(r, 0), color, 3, true)
			draw_line(at + Vector2(0, -r), at + Vector2(0, r), color, 3, true)
		"burst", "frost":
			for i in range(6 if kind == "frost" else 8):
				var axis := Vector2.from_angle(i * TAU / (6 if kind == "frost" else 8))
				draw_line(at + axis * r * .14, at + axis * r, color, 2.3, true)
				if kind == "frost":
					var tip := at + axis * r * .74
					draw_line(tip, at + axis.rotated(.43) * r * .82, color, 1.6, true)
					draw_line(tip, at + axis.rotated(-.43) * r * .82, color, 1.6, true)
		"bolt":
			draw_colored_polygon(PackedVector2Array([at + Vector2(.22, -1.1) * r, at + Vector2(-.77, .09) * r,
				at + Vector2(-.15, .09) * r, at + Vector2(-.26, 1.08) * r, at + Vector2(.77, -.18) * r,
				at + Vector2(.15, -.18) * r]), color)
		"bow":
			draw_arc(at - Vector2(.36, 0) * r, r, -.99, .99, 17, color, 2.5, true)
			draw_line(at + Vector2(.19, -.85) * r, at + Vector2(.19, .85) * r, color, 1.7, true)
			draw_line(at - Vector2(r, 0), at + Vector2(r, 0), color, 2, true)
		"cannon":
			draw_line(at + Vector2(-.79, .23) * r, at + Vector2(.86, -.55) * r, color, 6, true)
			draw_circle(at + Vector2(-.33, .51) * r, r * .39, color)
		"chevron":
			draw_polyline(PackedVector2Array([at + Vector2(-r * .5, -r), at + Vector2(r * .5, 0), at + Vector2(-r * .5, r)]), color, 2.5, true)
		"keep":
			_mark(at,r,[[-1,.83],[-1,-.57],[-.67,-.57],[-.67,-.2],[-.22,-.2],[-.22,-.8],[.22,-.8],[.22,-.2],
				[.67,-.2],[.67,-.57],[1,-.57],[1,.83],[.25,.83],[.25,.18],[-.25,.18],[-.25,.83],[-1,.83]],color)
		"book":
			_mark(at,r,[[-1,.65],[-1,-.63],[-.68,-.78],[0,-.47],[.68,-.78],[1,-.63],[1,.65],[.64,.57],[0,.86],[-.64,.57],[-1,.65]],color)
			draw_line(at+Vector2(0,-.47)*r,at+Vector2(0,.86)*r,color,2,true)
		"map":
			_mark(at,r,[[-.99,.7],[-.99,-.64],[-.36,-.88],[.35,-.45],[.99,-.74],[.99,.61],[.35,.83],[-.36,.47],[-.99,.7]],color)
			draw_circle(at+Vector2(-.28,-.21)*r,r*.14,color)
			draw_circle(at+Vector2(.45,.26)*r,r*.14,color)
			_mark(at,r,[[-.16,-.18],[.05,.24],[.32,.25]],color)
		"gear":
			draw_arc(at,r*.68,0,TAU,24,color,2.0,true)
			draw_circle(at,r*.27,color)
			for i in range(8):
				var axis := Vector2.from_angle(i*TAU/8)
				draw_line(at+axis*r*.68,at+axis*r,color,3,true)
		"target","sun","seal":
			draw_arc(at,r*.81,0,TAU,26,color,2,true)
			if kind=="seal":
				_icon("diamond",at,r*.42,color)
			elif kind=="target":
				draw_arc(at,r*.42,0,TAU,22,color,2,true)
				draw_circle(at,r*.1,color)
			else:
				_icon("burst",at,r*1.25,color)
		"play":
			draw_colored_polygon(PackedVector2Array([at+Vector2(-.57,-.87)*r,at+Vector2(.87,0)*r,at+Vector2(-.57,.87)*r]),color)
		"check":
			_mark(at,r,[[-.84,.03],[-.29,.6],[.84,-.61]],color)
		"clock":
			draw_arc(at,r*.91,0,TAU,25,color,2,true)
			_mark(at,r,[[0,-.47],[0,.05],[.44,.37]],color)
		"trophy":
			_mark(at,r,[[-.59,-.8],[.59,-.8],[.53,-.08],[.27,.29],[0,.36],[-.27,.29],[-.53,-.08],[-.59,-.8]],color)
			_mark(at,r,[[-.59,-.55],[-.92,-.55],[-.85,-.11],[-.47,.1]],color)
			_mark(at,r,[[.59,-.55],[.92,-.55],[.85,-.11],[.47,.1]],color)
			_mark(at,r,[[0,.36],[0,.8],[-.49,.8],[.49,.8]],color)
		"tree":
			_mark(at,r,[[0,-1],[-.65,-.12],[-.42,-.12],[-.9,.54],[.9,.54],[.42,-.12],[.65,-.12],[0,-1]],color)
			draw_line(at+Vector2(0,.55)*r,at+Vector2(0,.99)*r,color,2,true)
		"moon":
			draw_arc(at,r*.9,-1.37,2.67,29,color,2,true)
			draw_arc(at+Vector2(.53,.08)*r,r*.83,1.96,4.08,19,color,2,true)
		"ember":
			_mark(at,r,[[0,-.97],[.57,-.27],[.8,.38],[.47,.83],[-.48,.83],[-.81,.3],[-.46,-.24],[-.19,.11],[0,-.97]],color)
		"sword":
			_mark(at,r,[[-.83,.87],[.77,-.73],[.88,-.94],[.62,-.88],[-.97,.69]],color)
			_mark(at,r,[[-.8,.14],[-.14,.8]],color)

func _mark(at: Vector2, scale_factor: float, coords: Array, color: Color) -> void:
	var points := PackedVector2Array()
	for point in coords:
		points.append(at+Vector2(point[0],point[1])*scale_factor)
	draw_polyline(points,color,2.2,true)
