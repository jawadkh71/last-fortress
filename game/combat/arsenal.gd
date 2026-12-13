extends RefCounted

const Data = preload("res://game/combat/catalog.gd")

static func cadence(mount: Dictionary, interval: int) -> int:
	match mount.get("evolution", ""):
		"marksman": return int(interval * 1.42)
		"siege_cannon": return int(interval * 1.23)
		"bombard": return int(interval * 1.20)
	return interval

static func fire(s, slot: int, mount: Dictionary, picks: Array[Dictionary], damage: int) -> void:
	var id: String = mount.id
	var evolution: String = mount.get("evolution", "")
	var target := picks[0]
	var weapon: Dictionary = Data.WEAPONS[id]
	var origin := Vector2(Data.MOUNT_POSITIONS[slot])
	match id:
		"archer":
			var reach := 3 if evolution == "marksman" else 1
			s._launch(slot, id, target, damage + (damage / 3 if evolution == "marksman" else 0), weapon.flight, true, evolution, reach)
			var arrows := 3 if evolution == "volley" else (2 if s.powers.has("split") else 1)
			if evolution == "volley" and s.powers.has("split"):
				arrows = 4
			for i in range(1, mini(arrows, picks.size())):
				s._launch(slot, id, picks[i], maxi(1, damage / 2), weapon.flight + i * 2, false)
		"cannon", "frost", "poison", "mortar":
			var flight: int = weapon.flight
			if id == "mortar" and s.powers.has("ranging"):
				flight = int(flight * .67)
			if evolution == "bombard":
				flight += 5
			if evolution == "glacier":
				damage = int(damage * .85)
			s._launch(slot, id, target, damage, flight, true, evolution)
		"lightning":
			_lightning(s, origin, target, damage, mount, evolution)
		"flame":
			_flame(s, origin, target, damage, evolution)
		"laser":
			_laser(s, origin, target, damage, mount, evolution)

static func _lightning(s, origin: Vector2, target: Dictionary, damage: int, mount: Dictionary, evolution: String) -> void:
	var hits := 6 if evolution == "storm_rod" else (2 if evolution == "thunder_coil" else 3)
	var range_limit := 134.0 if evolution == "storm_rod" else 104.0
	if s.powers.has("jump"):
		range_limit *= 1.30
	if evolution == "thunder_coil" and mount.sequence % 3 == 0:
		hits = 4
		damage = int(damage * 1.68)
	var seen: Array[int] = []
	var previous := origin
	for jump in range(hits):
		if target.is_empty():
			break
		var point: Vector2 = s.point(target)
		s._event("beam", {"id":"lightning","origin":previous,"pos":point,"variant":evolution,"primary":jump == 0})
		s._damage(target, maxi(1, damage * (100 - jump * 9) / 100), "lightning")
		seen.append(target.uid)
		previous = point
		target = nearest(s, point, range_limit, seen)
	if s.powers.has("grounded") and not target.is_empty():
		s._event("beam", {"id":"lightning","origin":previous,"pos":s.point(target),"variant":"","primary":false})
		s._damage(target, maxi(1, damage / 4), "lightning", false)

static func _flame(s, origin: Vector2, target: Dictionary, damage: int, evolution: String) -> void:
	var point: Vector2 = s.point(target)
	var axis := (point - origin).normalized()
	var radius := 166.0 if evolution == "inferno" else 192.0
	var angle := .43 if evolution == "inferno" else .68
	s._event("cone", {"id":"flame","origin":origin,"pos":origin + axis * radius,"wide":evolution == "inferno"})
	var hit := 0
	for actor in s.enemies:
		var delta: Vector2 = s.point(actor) - origin
		if actor.hp > 0 and delta.length_squared() <= radius * radius and axis.dot(delta.normalized()) >= angle:
			s._damage(actor, damage, "flame")
			if actor.hp > 0:
				s._burn(actor, damage)
			hit += 1
			if hit >= 10:
				break
	if evolution == "ember_jet":
		s.add_hazard("embers", origin + axis * 100, 57, damage, 82)

static func _laser(s, origin: Vector2, target: Dictionary, damage: int, mount: Dictionary, evolution: String) -> void:
	var point: Vector2 = s.point(target)
	var axis := (point - origin).normalized()
	var line_half := 19.0 if evolution == "sunbeam" else 28.0
	if s.powers.has("wide_lens"):
		line_half += 13
	if evolution == "sunbeam":
		mount.focus_count = mini(5, int(mount.get("focus_count", 0)) + 1) if mount.get("focus_id") == target.uid else 1
		mount.focus_id = target.uid
		damage = damage * (76 + int(mount.focus_count) * 17) / 100
	var reach := maxf(265.0, (point - origin).length() + 39.0)
	var seen: Array[int] = [target.uid]
	s._event("beam", {"id":"laser","origin":origin,"pos":origin + axis * reach,"variant":evolution,"primary":true})
	s._damage(target, damage, "laser")
	for actor in s.enemies:
		if actor.uid == target.uid or actor.hp <= 0:
			continue
		var delta: Vector2 = s.point(actor) - origin
		var along := axis.dot(delta)
		if along > 0 and along <= reach and absf(axis.cross(delta)) <= line_half:
			seen.append(actor.uid)
			s._damage(actor, maxi(1, damage * (70 if evolution == "sunbeam" else 64) / 100), "laser")
		if seen.size() >= 4:
			break
	var branches := 2 if evolution == "prism" else (1 if s.powers.has("pulse") and mount.sequence % 3 == 0 else 0)
	for i in range(branches):
		var next := nearest(s, point, 120, seen)
		if next.is_empty():
			break
		seen.append(next.uid)
		s._event("beam", {"id":"laser","origin":point,"pos":s.point(next),"variant":evolution,"primary":false})
		s._damage(next, maxi(1, damage / 2), "laser", false)

static func radius_for(s, shot: Dictionary) -> int:
	var radius: int = Data.WEAPONS[shot.id].radius
	if shot.id == "cannon" and s.powers.has("wide"):
		radius = int(radius * 1.30)
	match shot.get("evolution", ""):
		"siege_cannon", "bombard": radius = int(radius * 1.38)
		"glacier": radius = int(radius * 1.37)
		"scatter": radius = int(radius * .78)
	if shot.echo:
		radius = int(radius * .62)
	return s.area_radius(radius)

static func splash(s, shot: Dictionary, deferred: Array[Dictionary]) -> void:
	var id: String = shot.id
	var evolution: String = shot.get("evolution", "")
	var radius := radius_for(s, shot)
	var hit: Array[int] = []
	s._event("impact", {"id":id,"pos":shot.pos,"radius":radius,"echo":shot.echo,"variant":evolution})
	for enemy in s.enemies:
		if enemy.hp <= 0:
			continue
		var distance: float = s.point(enemy).distance_squared_to(shot.pos)
		if distance > radius * radius:
			continue
		hit.append(enemy.uid)
		var amount: int = shot.damage
		if id in ["cannon", "mortar"] and distance > radius * radius * (.69 if evolution == "siege_cannon" else .49):
			amount = maxi(1, int(amount * .68))
		if evolution == "shatter_crystal" and enemy.frozen > s.tick and enemy.get("ice_break_at", 0) <= s.tick:
			enemy.ice_break_at = s.tick + 65
			amount += maxi(10, shot.damage * 2)
			s._event("reaction", {"id":"lightning_shatter","pos":s.point(enemy),"radius":34})
		s._damage(enemy, amount, id)
		if enemy.hp > 0 and id == "frost":
			s._chill(enemy, evolution == "glacier")
		elif enemy.hp > 0 and id == "poison":
			s._poison(enemy, shot.damage, evolution)
	if id == "mortar" and s.powers.has("shrapnel") and not shot.echo:
		var side := nearest(s, shot.pos, radius * 1.3, hit)
		if not side.is_empty():
			s._damage(side, maxi(1, shot.damage / 3), "mortar", false)
	if shot.echo:
		return
	if id == "cannon" and s.powers.has("aftershock"):
		_followup(shot, deferred, s.tick + 12, Vector2.ZERO, .33)
	if evolution in ["cluster", "scatter"]:
		var axis: Vector2 = (shot.pos - shot.origin).normalized().orthogonal()
		var spread := 52.0 if evolution == "cluster" else 73.0
		for direction in [-1, 1]:
			_followup(shot, deferred, s.tick + (9 if direction < 0 else 15), axis * spread * direction, .44 if evolution == "cluster" else .68)

static func _followup(shot: Dictionary, deferred: Array[Dictionary], tick: int, offset: Vector2, scale: float) -> void:
	var echo := shot.duplicate()
	echo.impact = tick
	echo.pos += offset
	echo.damage = maxi(1, int(shot.damage * scale))
	echo.echo = true
	deferred.append(echo)

static func nearest(s, at: Vector2, radius: float, excluded: Array[int]) -> Dictionary:
	var best: Dictionary = {}
	var shortest := radius * radius
	for actor in s.enemies:
		if actor.hp <= 0 or actor.uid in excluded:
			continue
		var distance: float = s.point(actor).distance_squared_to(at)
		if distance < shortest:
			shortest = distance
			best = actor
	return best
