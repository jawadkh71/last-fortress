extends Control

const Data = preload("res://game/combat/catalog.gd")
const Combat = preload("res://game/combat/session.gd")
const Fortresses = preload("res://game/progression/catalog.gd").FORTRESSES
const Worlds = preload("res://game/progression/worlds.gd")
const FIELD = preload("res://game/assets/frontier.jpg")
const KEEP = preload("res://game/assets/figures/keep.png")
const FIGURES = {
	"infantry": [preload("res://game/assets/figures/infantry0.png"), preload("res://game/assets/figures/infantry1.png")],
	"scout": [preload("res://game/assets/figures/scout0.png"), preload("res://game/assets/figures/scout1.png")],
	"armor": [preload("res://game/assets/figures/armor0.png"), preload("res://game/assets/figures/armor1.png")],
	"swarm": [preload("res://game/assets/figures/swarm0.png"), preload("res://game/assets/figures/swarm1.png")],
	"boss": [preload("res://game/assets/figures/boss.png")],
	"archer": [preload("res://game/assets/figures/archer.png")],
	"cannon": [preload("res://game/assets/figures/cannon.png")],
	"frost": [preload("res://game/assets/figures/frost.png")]
}
const FONT = preload("res://game/assets/fonts/Manrope.ttf")
const WARM = Color("#f1c37b")
const ICE = Color("#a8e7e3")
const VIOLET = Color("#dad0ff")
const VENOM = Color("#c4eb87")
const EMBER = Color("#ffc480")
const MOUNT_DANGER = Color("#ff9871")
const MOUNT_OUTLINE = Color("#351d21")
const WORLD_BOSS_TONES := {"frontier":"f6e9ba","dunes":"f7c692","frostpeak":"c1ecf1","emberlands":"ffb199","hollow":"d9c6ff"}
const EFFECT_LIMITS := [44,82,110]
const LANDMARKS := {
	"frontier":Rect2(66,481,109,109),"dunes":Rect2(565,577,112,112),
	"frostpeak":Rect2(70,480,115,115),"emberlands":Rect2(578,565,106,106),
	"hollow":Rect2(65,477,114,114)
}
static var atlas: Dictionary = {}

var sim
var reduced := false
var camera_shake := true
var effect_level := 1
var production := false
var effects: Array[Dictionary] = []
var mount_glow := [0.0, 0.0, 0.0, 0.0]
var mount_kick := [0.0, 0.0, 0.0, 0.0]
var gate_hit := 0.0
var ambient_time := 0.0
var shadow: Texture2D
var glimmer: Texture2D
var backdrop: Texture2D = FIELD
var weather := "pollen"
var world_tone := WARM
var landmark: Texture2D
var landmark_rect := Rect2()
var rush_markers := false

static func landscape(id: String) -> Texture2D:
	if id in ["",Worlds.FRONTIER]:
		return FIELD
	if not atlas.has(id):
		atlas[id] = load("res://game/assets/%s.jpg" % id)
	return atlas[id] as Texture2D

func select_world(id: String) -> void:
	backdrop = landscape(id)
	weather = Worlds.WORLDS.get(id,Worlds.WORLDS[Worlds.FRONTIER]).motes
	world_tone = Color(WORLD_BOSS_TONES.get(id,WORLD_BOSS_TONES.frontier))
	if production:
		var landmark_world := id if LANDMARKS.has(id) else Worlds.FRONTIER
		landmark = sprite("landmark_"+landmark_world)
		landmark_rect = LANDMARKS[landmark_world]

static func sprite(id: String, frame: int = 0) -> Texture2D:
	if FIGURES.has(id):
		return FIGURES[id][mini(frame, FIGURES[id].size() - 1)]
	var file := id + str(frame) if Data.ENEMIES.has(id) and not Data.is_boss(id) else id
	if not atlas.has(file):
		atlas[file] = load("res://game/assets/figures/%s.png" % file)
	return atlas[file] as Texture2D

func warm_wave(schedule: Array) -> void:
	rush_markers = production and schedule.any(func(row): return row.has("bounty"))
	var warmed := {}
	for row in schedule:
		if warmed.has(row.id): continue
		warmed[row.id] = true
		if Data.is_boss(row.id):
			sprite(row.id)
		elif not FIGURES.has(row.id):
			sprite(row.id)
			sprite(row.id,1)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Data.ARENA_SIZE
	shadow = _gradient(Color(0.025, 0.09, 0.09, 0.75))
	glimmer = _gradient(Color(1.0, 0.68, 0.27, 0.76))

func _gradient(tone: Color) -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var radius := Vector2(x - 31.5, y - 31.5).length() / 32
			img.set_pixel(x, y, Color(tone, tone.a * pow(maxf(0, 1 - radius), 1.8)))
	return ImageTexture.create_from_image(img)

func clear() -> void:
	effects.clear()
	gate_hit = 0.0
	mount_glow = [0.0, 0.0, 0.0, 0.0]
	mount_kick = [0.0, 0.0, 0.0, 0.0]

func set_effect_level(level: int) -> void:
	effect_level = clampi(level,0,EFFECT_LIMITS.size()-1)
	while effects.size()>EFFECT_LIMITS[effect_level]:
		_discard_effect()

func _discard_effect() -> void:
	var oldest := effects.find_custom(func(item): return item.kind in ["kill","reveal","repair","evolution"])
	if oldest>=0:
		effects.remove_at(oldest)
	else:
		effects.pop_front()

func animate(delta: float, battle_running: bool, speed: int) -> void:
	ambient_time += delta
	if battle_running:
		var active_delta := delta * speed
		gate_hit = maxf(0, gate_hit - active_delta)
		for i in range(4):
			mount_glow[i] = maxf(0, mount_glow[i] - active_delta)
			mount_kick[i] = maxf(0, mount_kick[i] - active_delta)
		for i in range(effects.size() - 1, -1, -1):
			effects[i].age += active_delta
			if effects[i].age >= effects[i].life:
				effects.remove_at(i)
	queue_redraw()

func _effect(type: String, data: Dictionary, life: float) -> void:
	# Keep the impact or projectile of a live attack ahead of decorative effects.
	if production and effect_level==0 and type in ["kill","reveal"] and sim!=null and sim.wave>3:
		return
	var cap: int = EFFECT_LIMITS[effect_level] if production else 110
	if effects.size()>=cap:
		_discard_effect()
	effects.append({"kind":type, "data":data, "life":life, "age":0.0})

func react(events: Array[Dictionary]) -> void:
	for event in events:
		var d: Dictionary = event.data
		match event.type:
			"shot":
				mount_kick[d.slot] = 0.17
				_effect("shot", d, float(d.flight) / Data.HZ)
			"impact":
				_effect("impact", d, 0.32 if d.id == "archer" else 0.64)
			"kill":
				_effect("kill", d, 0.62)
			"freeze":
				_effect("freeze", d, 0.68)
			"beam":
				_effect("beam", d, .28 if d.id == "laser" else .23)
			"cone":
				_effect("cone", d, .34)
			"reaction", "reveal":
				_effect(event.type, d, .50)
			"zone":
				_effect("zone", d, float(d.duration) / Data.HZ)
			"stagger":
				_effect("stagger", d, 0.95)
			"mount_hit":
				_effect("mount_hit", d, .55)
			"purchase":
				if d.has("slot"):
					mount_glow[d.slot] = 0.9
					if production and d.kind=="evolution":
						_effect("evolution",{"pos":Vector2(Data.MOUNT_POSITIONS[d.slot])},.96)
				else:
					_effect("repair", {"pos":Vector2(Data.CENTER)}, 0.9)
			"fortress_hit":
				gate_hit = 0.38
				if Data.is_boss(d.id):
					_effect("charge", {"pos":Vector2(Data.CENTER), "lane":d.lane}, 0.72)

func restore_effects() -> void:
	for zone in sim.hazards:
		var remaining: int = int(zone.until) - sim.tick
		if remaining > 0:
			_effect("zone",zone,float(remaining)/Data.HZ)
	for shot in sim.shots:
		var remaining: int = int(shot.impact) - sim.tick
		if remaining > 0:
			var flight := maxi(remaining,int(Data.WEAPONS[shot.id].flight))
			var data := {"id":shot.id,"origin":shot.origin,"pos":shot.pos,"variant":shot.get("evolution","")}
			_effect("shot",data,float(flight)/Data.HZ)
			effects.back().age = float(flight-remaining)/Data.HZ

func _draw() -> void:
	draw_texture_rect(backdrop, Rect2(Vector2.ZERO, Data.ARENA_SIZE), false)
	if sim == null:
		_keep()
		return
	if landmark!=null:
		var footing := Rect2(landmark_rect.position+Vector2(-3,54),Vector2(landmark_rect.size.x+8,65))
		draw_texture_rect(shadow,footing,false,Color(1,1,1,.62))
		draw_texture_rect(landmark,landmark_rect,false,Color(.95,.96,.94,.89))
	if not reduced and (not production or effect_level>0):
		_draw_motes()
	if rush_markers:
		_draw_rush_lanes()
	var ordered: Array[Dictionary] = []
	var targeted := {}
	for enemy in sim.enemies:
		ordered.append({"enemy":enemy,"pos":Combat.point(enemy)})
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.y < b.pos.y)
	for actor in ordered:
		if actor.enemy.state in ["brace","aim"]:
			_warning_lane(actor.enemy,actor.pos)
			if actor.enemy.has("siege_target"):
				targeted[int(actor.enemy.siege_target)] = true
	for actor in ordered:
		if actor.pos.y < Data.CENTER.y + 14:
			_enemy(actor.enemy,actor.pos)
	_keep()
	for actor in ordered:
		if actor.pos.y >= Data.CENTER.y + 14:
			_enemy(actor.enemy,actor.pos)
	for slot in targeted:
		_mount_reticle(Vector2(Data.MOUNT_POSITIONS[slot])-Vector2(0,21),MOUNT_DANGER)
	for effect in effects:
		_draw_effect(effect)
	_draw_edge()

func _draw_rush_lanes() -> void:
	var shown := 0
	var center := Vector2(Data.CENTER)
	for i in range(sim.spawn_index,sim.schedule.size()):
		var row: Dictionary = sim.schedule[i]
		if row.at-sim.wave_tick>22: break
		var bit := 1 << int(row.lane)
		if shown & bit: continue
		shown |= bit
		var lane := Vector2(Data.LANES[row.lane])
		var along := lane.normalized()
		var across := along.orthogonal()*9
		var at := center+lane*.86
		for j in range(2):
			var pin := at-along*j*13
			var arrow := PackedVector2Array([pin+across,pin-along*10,pin-across])
			draw_polyline(arrow,Color("#482b27"),6,true)
			draw_polyline(arrow,Color("#ffc480"),3,true)

func _draw_motes() -> void:
	if weather != "pollen":
		_weather()
		return
	for i in range(19 if production and effect_level==2 else 14):
		var anchor := Vector2(47 + posmod(i * 107, 631), 77 + posmod(i * 191, 650))
		var motion := Vector2(sin(ambient_time * 0.38 + i) * 12, cos(ambient_time * 0.43 + i * 2) * 9)
		var alpha := 0.16 + (sin(ambient_time * 1.13 + i * 2) + 1.0) * 0.19
		draw_circle(anchor + motion, 1.6 if i % 3 else 2.3, Color(0.98, 0.85, 0.44, alpha))

func _weather() -> void:
	for i in range(33 if production and effect_level==2 else 25):
		var seed := i*97
		var x := fposmod(seed + ambient_time*(22 if weather=="sand" else 8),720)
		var y := fposmod(i*179+ambient_time*(-21 if weather=="embers" else 14),788)
		var at := Vector2(x+sin(ambient_time*.8+i)*12,y)
		if at.distance_to(Vector2(Data.CENTER))<112:
			continue
		match weather:
			"sand": draw_line(at,at+Vector2(13,-4),Color(.99,.78,.54,.19),1.8,true)
			"snow": draw_circle(at,1.15+(i%3)*.65,Color(.88,.97,.97,.45))
			"embers": draw_circle(at,1.2+(i%4)*.39,Color(1,.59,.22,.52))
			"wisps": draw_circle(at,1.5+(i%3)*.48,Color(.74,.65,1,.26+.14*sin(ambient_time+i)))

func _keep() -> void:
	var center := Vector2(Data.CENTER)
	draw_texture_rect(shadow, Rect2(center + Vector2(-163, -85), Vector2(327, 198)), false)
	draw_texture_rect(shadow, Rect2(center + Vector2(-125, -46), Vector2(255, 121)), false)
	var shift := Vector2.ZERO
	var tint := Color.WHITE
	if gate_hit > 0.0:
		if not reduced and camera_shake:
			shift.x = sin(gate_hit * 70) * gate_hit * 7
		tint = Color.WHITE.lerp(Color("#f38e7a"), gate_hit * 0.65)
	var keep_texture := KEEP if sim == null or sim.fortress_id == "wooden" else sprite(Fortresses[sim.fortress_id].art)
	draw_texture_rect(keep_texture, Rect2(center + Vector2(-149, -206) + shift, Vector2(298, 298)), false, tint)
	if sim == null:
		return
	if production:
		_damage_marks(center)
	if sim.hp < sim.max_hp * 0.34 and not reduced and (not production or effect_level>0):
		for i in range(7 if production and effect_level==2 else 5):
			var rise := fposmod(ambient_time * 25 + i * 12, 64)
			var position := center + Vector2(35 + sin(rise * 0.08 + i) * 15, -18 - rise)
			draw_circle(position, 5 + rise * .11, Color(0.14, 0.17, 0.15, 0.26 * (1 - rise / 65)))
	for i in range(sim.mounts.size()):
		var mount: Dictionary = sim.mounts[i]
		var at := Vector2(Data.MOUNT_POSITIONS[i])
		var hue: Color = {"frost":ICE,"lightning":VIOLET,"flame":EMBER,"poison":VENOM,"laser":VIOLET}.get(mount.id,WARM)
		var kick: float = mount_kick[i]
		var radius := 31.0 + float(mount.power + mount.tempo) * 0.95
		var glow: float = mount_glow[i]
		draw_texture_rect(shadow, Rect2(at - Vector2(radius, radius * 0.38), Vector2(radius * 2, radius * 0.87)), false)
		if glow > 0:
			draw_arc(at, radius * (1.0 + (0.9 - glow) * 0.5), 0, TAU, 56, Color(hue, glow * 0.76), 3, true)
		var y := radius * 1.16 + (0.0 if reduced else kick * 19)
		var art: String = str(mount.get("evolution",""))
		var jammed: bool = sim.mount_jam_ticks(i)>0
		var weapon_tint := Color("#8e99a0") if jammed else Color.WHITE
		draw_texture_rect(sprite(mount.id if art.is_empty() else art), Rect2(at - Vector2(radius, y), Vector2(radius * 2, radius * 2)), false,weapon_tint)
		if kick > 0.07:
			draw_texture_rect(glimmer, Rect2(at - Vector2(24, 35), Vector2(48, 48)), false, Color(hue, kick * 4.0))
		for rank in range(mini(5, mount.power)):
			draw_circle(at + Vector2((rank - 2) * 6, 13), 2, Color(hue, 0.82))
		if jammed:
			var badge := at + Vector2(1,-21)
			draw_circle(badge,13,MOUNT_OUTLINE)
			draw_arc(badge,13,0,TAU,24,MOUNT_DANGER,2,true)
			draw_line(badge-Vector2(5,5),badge+Vector2(5,5),MOUNT_DANGER,3,true)
			draw_line(badge-Vector2(5,-5),badge+Vector2(5,-5),MOUNT_DANGER,3,true)

func _mount_reticle(at: Vector2, color: Color) -> void:
	for sign_x in [-1,1]:
		for sign_y in [-1,1]:
			var corner := at+Vector2(32*sign_x,30*sign_y)
			var points := PackedVector2Array([corner-Vector2(12*sign_x,0),corner,corner-Vector2(0,12*sign_y)])
			draw_polyline(points,MOUNT_OUTLINE,7,true)
			draw_polyline(points,color,3,true)

func _damage_marks(center: Vector2) -> void:
	var ratio: float = float(sim.hp)/sim.max_hp
	if ratio>.58:
		return
	var at := center+Vector2(-68,39)
	draw_polyline(PackedVector2Array([at-Vector2(20,4),at+Vector2(-8,1),at+Vector2(0,-7),at+Vector2(13,4),at+Vector2(30,5)]),
		Color("#252f2d"),3,true)
	if ratio<=.32:
		for i in range(3):
			var chip := center+Vector2(69+i*10,40+i*3)
			_diamond(chip,5.2,Color("#63483a"))
			draw_circle(chip-Vector2(1,2),1.8,EMBER)

func _warning_lane(enemy: Dictionary, from: Vector2) -> void:
	var to := Vector2(Data.CENTER)
	if enemy.has("siege_target"):
		to = Vector2(Data.MOUNT_POSITIONS[int(enemy.siege_target)])-Vector2(0,21)
		draw_dashed_line(from,to,MOUNT_OUTLINE,8,16,true)
		draw_dashed_line(from,to,MOUNT_DANGER,4,16,true)
		draw_arc(from,20,0,TAU,20,MOUNT_DANGER,3,true)
		return
	var along := (to - from).normalized()
	var normal := Vector2(-along.y, along.x)
	var intensity := clampf(1.0 - float(enemy.wind - sim.tick) / float(enemy.get("wind_total",84)), 0, 1)
	var shape: String = enemy.get("shape","line")
	var tone: Color = {"queen":VENOM,"ice_giant":ICE,"wyrm":VIOLET,"alchemist":VENOM,"guardian":VIOLET}.get(enemy.id,EMBER)
	if production and Data.is_boss(enemy.id):
		tone = tone.lerp(world_tone,.28)
	if enemy.state == "aim":
		draw_dashed_line(from,to,Color(tone,.60),2,11,true)
		draw_arc(from,17,0,TAU,18,Color(tone,.90),2,true)
		return
	if shape == "ring":
		var area := from if enemy.id in ["queen","ice_giant"] else to
		draw_circle(area,65,Color(tone,.12 + intensity * .12))
		draw_arc(area,65,0,TAU,40,Color(tone,.88),3,true)
		for i in range(8):
			_diamond(area + Vector2.from_angle(i*TAU/8.0)*65,4.2,tone)
	elif shape == "fork":
		for side in [-1,1]:
			var bend: Vector2 = from.lerp(to,.60) + normal * 52 * side
			draw_polyline(PackedVector2Array([from,bend,to]),Color(tone,.86),3,true)
			_diamond(bend,5,tone)
	elif shape == "fan":
		draw_colored_polygon(PackedVector2Array([from,to - normal*68,to + normal*68]),Color(tone,.24))
		draw_polyline(PackedVector2Array([to-normal*68,from,to+normal*68]),Color(tone,.86),3,true)
	if shape != "line":
		if production:
			draw_arc(from,36,0,TAU,32,Color("#152824"),6,true)
		draw_arc(from,36,-PI*.5,-PI*.5+TAU*maxf(.01,intensity),44,tone,4,true)
		return
	draw_colored_polygon(PackedVector2Array([from + normal * 24, from - normal * 24, to - normal * 36, to + normal * 36]), Color(0.62, 0.14, 0.095, 0.25 + intensity * 0.19))
	draw_line(from + normal * 24, to + normal * 36, Color("#efb276"), 2.5, true)
	draw_line(from - normal * 24, to - normal * 36, Color("#efb276"), 2.5, true)
	for i in range(4):
		var at := from.lerp(to, float(i + 1) / 5.0)
		draw_polyline(PackedVector2Array([at - normal * 12 - along * 5, at + along * 8, at + normal * 12 - along * 5]), Color(WARM, .78), 2.5, true)
	draw_arc(from, 35, -PI * 0.5, -PI * 0.5 + TAU * intensity, 44, Color("#ffdeb0"), 4, true)

func _enemy(enemy: Dictionary, position: Vector2) -> void:
	var id: String = enemy.id
	var speed: int = Data.ENEMIES[id].speed
	var elite := Data.is_boss(id)
	var behavior: String = Data.ENEMIES[id].get("trait","")
	var walk := int(sim.tick / maxi(3, 10 - speed) + enemy.uid * 5) % 2
	var is_frozen: bool = enemy.frozen > sim.tick
	if reduced or is_frozen or enemy.dist <= 215:
		walk = 0
	var side := 72.0
	match id:
		"scout": side = 62
		"armor": side = 86
		"swarm": side = 54
		"boss": side = 161 if sim.wave == 10 else 184
	if elite and id != "boss":
		side = 164 if id in ["queen","wyrm"] else 178
	elif behavior in ["heavy","captain","siege"]:
		side = 87
	elif behavior in ["flying","burrow","split"]:
		side = 64
	side *= lerpf(0.88, 1.05, position.y / 788)
	var shade := ICE.lerp(Color.WHITE, .36) if is_frozen else Color.WHITE
	if enemy.flash > sim.tick:
		shade = shade.lerp(Color("#ffe3bd"), .50)
	if id == "boss" and sim.wave > 10:
		shade = shade.lerp(Color("#ffcdb7"), .30)
	if production and elite:
		shade = shade.lerp(world_tone,.22)
	var motion := 0.0 if reduced or walk == 0 else -2.0
	if enemy.state == "brace" and not reduced:
		motion = sin(sim.tick * 0.35) * 2.2
	draw_texture_rect(shadow, Rect2(position + Vector2(-side * .48, -side * .16), Vector2(side * .96, side * .40)), false)
	if enemy.get("veiled",false):
		shade.a = .46 if behavior == "stealth" else .25
		draw_arc(position,side*.34,0,TAU,23,Color(WARM,.65),1.8,true)
		if behavior == "burrow":
			for j in range(3):
				_diamond(position+Vector2((j-1)*8,0),3.2,Color("#bcad76"))
	if enemy.get("burn_until",0) > sim.tick:
		draw_arc(position,side*.32,0,PI,17,Color(EMBER,.84),2.2,true)
		if production:
			var tip := position+Vector2(-side*.24,3)
			draw_polyline(PackedVector2Array([tip,tip+Vector2(5,-8),tip+Vector2(9,0),tip+Vector2(14,-6)]),EMBER,2,true)
	if enemy.get("poison_until",0) > sim.tick:
		for i in range(3):
			draw_circle(position+Vector2((i-1)*7,4.0 + (i%2)*6),2.8,Color(VENOM,.77))
	if enemy.get("guard",0) > 0:
		draw_arc(position,side*.31,0,PI,18,Color("#f6cc91",.80),2,true)
	if behavior == "explosive" and enemy.dist <= 425:
		var radius := 18.0 if enemy.dist > 285 else 29.0
		draw_arc(position,radius,0,TAU,26,Color(EMBER,.86),2,true)
		_diamond(position + Vector2(0,10),3.2,EMBER)
	if enemy.slow > sim.tick:
		draw_arc(position, side * .25, .12, PI - .12, 13, Color(ICE, .84), 2, true)
	if is_frozen:
		draw_arc(position, side * .34, 0, TAU, 28, Color(ICE, .84), 2, true)
		for i in range(4):
			var offset := Vector2((i - 1.5) * side * .137, i % 2 * 5)
			_diamond(position + offset, 4.6, Color(ICE, .90))
	var figure: Texture2D = sprite(id,0 if elite else walk)
	var flip := -1.0 if position.x < Data.CENTER.x - 10 else 1.0
	draw_set_transform(position + Vector2(0, motion - (12.0 if behavior == "flying" else 0.0)), 0, Vector2(flip, 1))
	draw_texture_rect(figure, Rect2(-side * .5, -side * .77, side, side), false, shade)
	draw_set_transform(Vector2.ZERO)
	if elite and enemy.state == "brace":
		_diamond(position - Vector2(0, side * .50), 10, Color("#ffe3a3"))
		draw_circle(position - Vector2(0, side * .50), 3.0, Color("#8f322b"))
	if not elite and enemy.hp < enemy.max and (id == "armor" or sim.enemies.size() < 22):
		var bar := Rect2(position.x - 14, position.y - side * .64, 28, 3)
		draw_rect(bar, Color(0.04, .10, .10, .84))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(enemy.hp) / enemy.max, 3)), Color("#e4aa74"))

func _diamond(position: Vector2, radius: float, color: Color) -> void:
	if radius < 0.8 or color.a < 0.02:
		return
	draw_colored_polygon(PackedVector2Array([position + Vector2(0, -radius), position + Vector2(radius * .72, 0),
		position + Vector2(0, radius), position + Vector2(-radius * .72, 0)]), color)

func _draw_edge() -> void:
	var c := Color(0.05, 0.10, 0.11, 0.54)
	draw_rect(Rect2(Vector2(0, 0), Data.ARENA_SIZE), c, false, 4)
	for p in [Vector2(7, 7), Vector2(713, 7), Vector2(7, 781), Vector2(713, 781)]:
		var dx := 1.0 if p.x < 360 else -1.0
		var dy := 1.0 if p.y < 395 else -1.0
		draw_polyline(PackedVector2Array([p + Vector2(0, dy * 19), p, p + Vector2(dx * 19, 0)]), Color(WARM, .70), 2, true)

func _draw_effect(e: Dictionary) -> void:
	var d: Dictionary = e.data
	var p: float = e.age / e.life
	var at: Vector2 = d.pos
	match e.kind:
		"shot":
			_draw_projectile(d, p)
		"impact":
			_draw_impact(d, p)
		"kill":
			var rise := 0.0 if reduced else p * 31
			var color := Color(WARM, 1 - p)
			if d.gold > 0 and (sim.enemies.size() <= 26 or Data.is_boss(d.id)):
				draw_string(FONT, at + Vector2(-10, -23 - rise), "+%s" % d.gold, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, color)
			if not reduced and (not production or effect_level>0):
				for i in range(6 if production and effect_level==2 else 4):
					_diamond(at + Vector2.from_angle(i * 1.58 + d.gold) * (10 + p * 28), 2.2 + 2 * (1 - p), color)
		"freeze":
			draw_arc(at, 18 + 35 * p, 0, TAU, 28, Color(ICE, 1 - p), 2, true)
			for i in range(3 if production and effect_level==0 else 6):
				_diamond(at + Vector2.from_angle(i * TAU / 6) * (12 + p * 31), 6 * (1 - p), Color(ICE, 1 - p))
		"stagger":
			draw_string(FONT, at + Vector2(-44, -64 - p * 18), "STAGGERED", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(WARM, 1 - p))
			draw_arc(at, 26 + p * 44, 0, TAU, 28, Color(WARM, 1 - p), 2.5, true)
		"charge":
			draw_arc(at, 58 + p * 145, 0, TAU, 50, Color("#e98760", (1 - p) * .78), 4 * (1 - p) + 1, true)
		"mount_hit":
			draw_arc(at,16+p*32,0,TAU,28,Color(MOUNT_DANGER,1-p),4,true)
			if not reduced and effect_level>0:
				for i in range(5):
					_diamond(at+Vector2.from_angle(i*TAU/5+.4)*(10+p*36),4*(1-p),Color(MOUNT_DANGER,1-p))
		"repair":
			draw_arc(at, 62 + p * 66, 0, TAU, 40, Color("#b4e29a", 1 - p), 3, true)
		"evolution":
			var alpha := 1-p
			draw_circle(at,10+45*p,Color(VIOLET,.25*alpha))
			draw_arc(at,23+65*p,0,TAU,40,Color(WARM,alpha),3,true)
			if not reduced and effect_level>0:
				for i in range(7):
					_diamond(at+Vector2.from_angle(i*TAU/7)*(20+p*63),4.5*alpha,Color(WARM,alpha))
		"beam":
			_draw_beam(d,p)
		"cone":
			_draw_cone(d,p)
		"reaction", "reveal":
			var tone := EMBER if d.id == "combustion" else ICE if d.id == "lightning_shatter" else WARM
			draw_arc(at, d.radius * (.34 + p * .66), 0, TAU, 28, Color(tone, (1-p)*.96), 3, true)
			for i in range(7):
				_diamond(at + Vector2.from_angle(i*TAU/7.0)*d.radius*p, 5*(1-p),Color(tone,1-p))
		"zone":
			var tone := EMBER if d.id == "embers" or d.id == "titan" else VENOM
			draw_circle(at,d.radius,Color(tone,(1-p)*.16))
			draw_arc(at,d.radius,0,TAU,36,Color(tone,(1-p)*.70),2,true)

func _draw_beam(d: Dictionary, p: float) -> void:
	var a: Vector2 = d.origin
	var b: Vector2 = d.pos
	if a.is_equal_approx(b):
		return
	var tone := VIOLET if d.id in ["lightning","laser"] else VENOM
	if d.id == "laser":
		var width := 10.0 if d.variant == "sunbeam" else 6.0
		draw_line(a,b,Color(tone,(1-p)*.28),width*2.5,true)
		draw_line(a,b,Color(tone,(1-p)*.96),maxf(1,width*(1-p)),true)
		draw_line(a,b,Color.WHITE.lightened(.1).lerp(Color(tone,0.0),p),2,true)
	elif d.id == "heal":
		draw_dashed_line(a,b,Color(tone,(1-p)*.85),3,7,true)
	else:
		var cross := (b-a).normalized().orthogonal()
		var points := PackedVector2Array([a])
		for i in range(1,6):
			points.append(a.lerp(b,i/6.0)+cross * (8*sin(i*4.2+floor(p*5)*2.5)))
		points.append(b)
		draw_polyline(points,Color(tone,(1-p)*.47),7,true)
		draw_polyline(points,Color("#f3efff",1-p),2.45,true)
	_diamond(b,6*(1-p),Color(tone,1-p))

func _draw_cone(d: Dictionary, p: float) -> void:
	var a: Vector2 = d.origin
	var b: Vector2 = d.pos
	var axis := b-a
	var spread := .58 if d.wide else .42
	var tip := axis * (.58 + p * .42)
	draw_colored_polygon(PackedVector2Array([a,a+tip.rotated(-spread),a+tip,a+tip.rotated(spread)]),Color(EMBER,(1-p)*.24))
	for i in range(7):
		var trail := a + tip.rotated((i-3)*spread/3.0) * (.65 + (i%3)*.10)
		_diamond(trail,5*(1-p),Color(EMBER,1-p))

func _draw_projectile(d: Dictionary, p: float) -> void:
	var source: Vector2 = d.origin
	var finish: Vector2 = d.pos
	var trail := (finish - source).normalized()
	var at := source.lerp(finish, p)
	if d.id == "archer":
		draw_line(at - trail * 20, at + trail * 3, Color("#fff1bc", .89), 2.8, true)
		_diamond(at, 3.8, Color("#ffe3a3"))
	elif d.id in ["cannon","mortar","poison"]:
		var arc := sin(p * PI) * (105 if d.id == "mortar" else 45 if d.id == "poison" else 65)
		at.y -= arc
		draw_texture_rect(glimmer, Rect2(at - Vector2(22, 22), Vector2(44, 44)), false)
		draw_circle(at, 7.2, Color("#263b40"))
		draw_circle(at - Vector2(2, 2), 3.6, VENOM if d.id == "poison" else Color("#ffd58c"))
	else:
		draw_line(at - trail * 17, at, Color(ICE, .63), 6, true)
		_diamond(at, 8, ICE)
		_diamond(at + Vector2(-3, 0), 3.3, Color.WHITE)

func _draw_impact(d: Dictionary, p: float) -> void:
	var at: Vector2 = d.pos
	var id: String = d.id
	if id == "archer":
		draw_circle(at, 9 * (1 - p), Color("#ffe29d", .65 * (1 - p)))
		return
	var radius: float = d.radius
	var tone := Color("#ffad62") if id in ["cannon","mortar"] else VENOM if id == "poison" else ICE
	draw_arc(at, radius * (.40 + p * .60), 0, TAU, 48, Color(tone, (1 - p) * .90), 2.8, true)
	if reduced:
		return
	var big := radius * (.31 + p * .28)
	draw_texture_rect(glimmer, Rect2(at - Vector2(big, big), Vector2(big * 2, big * 2)), false, Color(tone, .94 * (1 - p)))
	for i in range(7):
		var spark := at + Vector2.from_angle(i * 0.898 + .27) * radius * (.20 + p * .77)
		_diamond(spark, (1 - p) * 5.2, Color(tone, (1 - p) * .68))
