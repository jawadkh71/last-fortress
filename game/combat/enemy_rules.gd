extends RefCounted

const Data = preload("res://game/combat/catalog.gd")
const Worlds = preload("res://game/progression/worlds.gd")

static func boss_step(s, enemy: Dictionary) -> bool:
	var moves: Array = Data.BOSS_MOVES[enemy.id]
	var index: int = enemy.charges
	if enemy.state == "brace":
		var move: Dictionary = moves[index - 1]
		if enemy.stagger >= int(enemy.max * int(move.stagger) / 100):
			s.metrics.stagger += 1
			enemy.state = "recover"
			enemy.next = s.tick + 69
			s._event("stagger", {"pos":s.point(enemy)})
		elif s.tick >= enemy.wind:
			_resolve(s, enemy, move)
			enemy.state = "recover"
			enemy.next = s.tick + 45
		return true
	if enemy.state == "recover":
		if s.tick >= enemy.next:
			enemy.state = "walk"
			if index < moves.size():
				enemy.siege_at = s.tick + 86
		return true
	if index >= moves.size() or (enemy.dist > 575 and s.tick < enemy.siege_at):
		return false
	var move: Dictionary = moves[index]
	if enemy.id == "colossus" and enemy.get("veiled",false):
		enemy.veiled = false
		s._event("reveal",{"id":enemy.id,"pos":s.point(enemy),"radius":77})
	enemy.charges += 1
	enemy.stagger = 0
	enemy.state = "brace"
	enemy.wind = s.tick + int(move.wind)
	enemy.wind_total = int(move.wind)
	enemy.tell = move.tell
	enemy.shape = move.shape
	s._event("warning", {"id":enemy.id,"pos":s.point(enemy),"lane":enemy.lane,"until":enemy.wind,"shape":move.shape})
	return true

static func _resolve(s, enemy: Dictionary, move: Dictionary) -> void:
	if move.hit > 0:
		s._hurt_fortress(int(move.hit) + mini(13, maxi(0, s.wave - 20) / 4), enemy.id, enemy.lane)
	if s.phase != "battle":
		return
	match move.action:
		"brood":
			for i in range(int(move.count)):
				s.queue_spawn(move.add, (enemy.lane + i % 3 - 1 + 8) % 8, (i % 3 - 1) * 17, 840, false)
		"flank":
			enemy.lane = (enemy.lane + (3 if enemy.id == "wyrm" else 2)) % 8
			enemy.dist = 690
		"venom":
			s.add_hazard(enemy.id, Vector2(Data.CENTER), 73, 4 if enemy.id == "alchemist" else 3, 47, enemy.lane)
		"frost":
			s.jam_until = s.tick + 100
			s._event("notice", {"text":"Frost on the mounts · slower fire"})
		"shock":
			s.jam_until = maxi(s.jam_until, s.tick + 52)

static func regular_step(s, enemy: Dictionary, behavior: String) -> bool:
	match behavior:
		"ranged", "siege":
			var can_sabotage := behavior=="siege" and Worlds.has_mount_siege(s)
			var reach := Data.MOUNT_SIEGE_REACH if can_sabotage else 585 if behavior=="ranged" else 385
			if enemy.dist > reach:
				return false
			if can_sabotage and enemy.frozen>s.tick:
				if enemy.state=="aim": enemy.wind += 1
				return true
			if enemy.state == "aim":
				if s.tick >= enemy.wind:
					var slot: int = enemy.get("siege_target",-1)
					if can_sabotage and slot>=0 and slot<s.mounts.size():
						s._hit_mount(slot)
					else:
						var damage: int = Data.ENEMIES[enemy.id].damage
						s._hurt_fortress(damage, enemy.id, enemy.lane)
					enemy.erase("siege_target")
					enemy.next = s.tick + int(Data.ENEMIES[enemy.id].interval)
					enemy.state = "walk"
			elif s.tick >= enemy.next:
				enemy.state = "aim"
				enemy.wind_total = 39 if behavior == "ranged" else 65
				enemy.wind = s.tick + int(enemy.wind_total)
				s._event("enemy_tell", {"id":enemy.id,"pos":s.point(enemy),"origin":s.point(enemy),"lane":enemy.lane,"until":enemy.wind})
				if can_sabotage:
					var target: int = s._siege_target(s.point(enemy))
					if target>=0:
						enemy.siege_target = target
						s.metric_add("mount_targeted",1)
						s._event("mount_targeted",{"slot":target})
			return true
		"stealth", "burrow":
			if enemy.get("veiled", false) and (enemy.dist <= 625 or s.tick >= enemy.siege_at):
				enemy.veiled = false
				s._event("reveal", {"id":enemy.id,"pos":s.point(enemy),"radius":31})
		"regenerate":
			if s.tick % 28 == enemy.uid % 28 and s.tick - int(enemy.get("last_hit", 0)) >= 60:
				enemy.hp = mini(enemy.max, enemy.hp + maxi(2, enemy.max / 20))
		"healer":
			if s.tick % 64 == enemy.uid % 64:
				_aid(s, enemy)
		"summoner":
			if enemy.dist < 810 and s.tick >= enemy.siege_at and enemy.charges < 2:
				enemy.charges += 1
				enemy.siege_at = s.tick + 93
				s._event("reveal", {"id":enemy.id,"pos":s.point(enemy),"radius":35})
				s.queue_spawn("swarm", enemy.lane, -14, int(enemy.dist), false)
				s.queue_spawn("swarm", enemy.lane, 14, int(enemy.dist), false)
	return false

static func _aid(s, healer: Dictionary) -> void:
	var closest: Dictionary = {}
	var largest := 0
	var at: Vector2 = s.point(healer)
	for enemy in s.enemies:
		var missing: int = enemy.max - enemy.hp
		if enemy.hp > 0 and enemy.uid != healer.uid and not Data.is_boss(enemy.id) and missing > largest and s.point(enemy).distance_squared_to(at) < 95 * 95:
			closest = enemy
			largest = missing
	if not closest.is_empty():
		closest.hp = mini(closest.max, closest.hp + 14)
		s._event("beam", {"id":"heal","origin":at,"pos":s.point(closest),"primary":true})

static func on_death(s, enemy: Dictionary) -> void:
	match Data.ENEMIES[enemy.id].get("trait", ""):
		"split":
			s.queue_spawn("swarm", enemy.lane, enemy.spread - 18, enemy.dist, false)
			s.queue_spawn("swarm", enemy.lane, enemy.spread + 18, enemy.dist, false)
		"explosive":
			s._event("impact", {"id":"mortar","pos":s.point(enemy),"radius":60,"echo":false})
			if enemy.dist <= 285 and s.phase == "battle":
				s._hurt_fortress(13, enemy.id, enemy.lane)
