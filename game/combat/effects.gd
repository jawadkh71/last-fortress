extends RefCounted

const Data = preload("res://game/combat/catalog.gd")
const Arsenal = preload("res://game/combat/arsenal.gd")

static func tick_status(s, actor: Dictionary) -> void:
	if actor.hp <= 0:
		return
	if actor.get("poison_until", 0) > s.tick and s.tick >= actor.get("poison_tick", 0):
		actor.poison_tick = s.tick + 15
		var amount: int = actor.poison_damage
		if s.powers.has("toxicity") and Data.ENEMIES[actor.id].armor > 0:
			amount = amount * 135 / 100
		s._damage(actor, amount, "poison", false)
		s.metric_add("poison_ticks",1)
	if actor.get("burn_until", 0) > s.tick and s.tick >= actor.get("burn_tick", 0):
		actor.burn_tick = s.tick + 15
		s._damage(actor, actor.burn_damage, "flame", false)
		s.metric_add("burn_ticks",1)
	if actor.frozen == s.tick and s.powers.has("quick_thaw"):
		s._damage(actor, 12, "frost", false)

static func apply_burn(s, actor: Dictionary, power: int) -> void:
	var resist: bool = Data.ENEMIES[actor.id].get("trait", "") == "fire_resist"
	actor.burn_damage = maxi(actor.get("burn_damage", 0) if actor.get("burn_until", 0) > s.tick else 0, maxi(2, power / (6 if resist else 3)))
	if actor.get("burn_until", 0) <= s.tick:
		actor.burn_tick = s.tick + 12
	actor.burn_until = s.tick + (35 if resist else 60) + (30 if s.powers.has("kindling") else 0)

static func apply_poison(s, actor: Dictionary, power: int, evolution: String) -> void:
	actor.poison_damage = maxi(actor.get("poison_damage", 0) if actor.get("poison_until", 0) > s.tick else 0, maxi(2, power / 2))
	if actor.get("poison_until", 0) <= s.tick:
		actor.poison_tick = s.tick + 12
	actor.poison_until = s.tick + 100 + (60 if s.powers.has("linger") else 0)
	if evolution == "plague":
		actor.plague = true
	var reduction := (30 if evolution == "corrosion" else 0) + (16 if s.powers.has("cracked_plate") else 0)
	if reduction > 0:
		actor.armor_break = mini(Data.REACTIONS.armor_reduction.percent_cap, reduction)
		actor.armor_until = s.tick + Data.REACTIONS.armor_reduction.duration

static func hit_modifier(s, actor: Dictionary, amount: int, source: String, direct: bool) -> int:
	if not direct:
		return amount
	var boost := 100
	if actor.get("first_hit", true):
		boost += 20 if s.powers.has("first_strike") else 0
		actor.first_hit = false
	boost += 18 if s.powers.has("close_quarters") and actor.dist <= 435 else 0
	boost += 16 if s.powers.has("long_watch") and actor.dist >= 620 else 0
	boost += 12 if s.powers.has("slow_strike") and actor.slow > s.tick else 0
	boost += 22 if source == "flame" and s.powers.has("flare") and actor.get("burn_until", 0) > s.tick else 0
	return maxi(1, amount * boost / 100)

static func react(s, actor: Dictionary, amount: int, source: String) -> int:
	var id := ""
	var splash := 0
	if source == "lightning" and actor.frozen > s.tick and actor.get("next_shatter", 0) <= s.tick:
		id = "lightning_shatter"
		splash = Data.REACTIONS[id].splash_cap if s.powers.has("static_frost") else 0
		actor.next_shatter = s.tick + Data.REACTIONS[id].cooldown
		actor.frozen = 0
	elif source == "flame" and actor.get("poison_until", 0) > s.tick and actor.get("next_combustion", 0) <= s.tick:
		id = "combustion"
		splash = Data.REACTIONS[id].splash_cap if s.powers.has("caustic_fire") else 0
		actor.next_combustion = s.tick + Data.REACTIONS[id].cooldown
		actor.poison_until = maxi(s.tick, int(actor.poison_until) - 30)
	if id.is_empty():
		return 0
	var position: Vector2 = s.point(actor)
	s.metric_add(id, 1)
	s._event("reaction", {"id":id,"pos":position,"radius":55})
	var seen: Array[int] = [actor.uid]
	for i in range(splash):
		var other := Arsenal.nearest(s, position, 87, seen)
		if other.is_empty():
			break
		seen.append(other.uid)
		s._damage(other, maxi(3, amount / 4), source, false)
	return maxi(1, amount * int(Data.REACTIONS[id].primary_percent) / 100)

static func on_death(s, actor: Dictionary) -> void:
	if actor.get("burn_until", 0) > s.tick and s.powers.has("ember_feed"):
		s.ember_feed_until = s.tick + 45
	if actor.get("plague", false) and actor.get("poison_until", 0) > s.tick:
		var seen: Array[int] = [actor.uid]
		for i in range(2):
			var other := Arsenal.nearest(s, s.point(actor), 92, seen)
			if other.is_empty():
				break
			seen.append(other.uid)
			apply_poison(s, other, maxi(2, actor.poison_damage), "")
			s.metric_add("plague_spreads", 1)

static func tick_hazards(s) -> void:
	var active: Array[Dictionary] = []
	for hazard in s.hazards:
		if hazard.until <= s.tick:
			continue
		active.append(hazard)
		if hazard.next > s.tick:
			continue
		hazard.next = s.tick + 15
		if hazard.id == "embers":
			var hits := 0
			for actor in s.enemies:
				if actor.hp > 0 and s.point(actor).distance_squared_to(hazard.pos) <= hazard.radius * hazard.radius:
					apply_burn(s, actor, hazard.damage)
					hits += 1
				if hits >= 7:
					break
		else:
			s._hurt_fortress(hazard.damage, hazard.id, hazard.lane)
			if s.phase != "battle":
				break
	s.hazards = active
