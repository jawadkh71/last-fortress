extends RefCounted

const Data = preload("res://game/combat/catalog.gd")
const Arsenal = preload("res://game/combat/arsenal.gd")
const Effects = preload("res://game/combat/effects.gd")
const Foes = preload("res://game/combat/enemy_rules.gd")
const Meta = preload("res://game/progression/catalog.gd")
const Worlds = preload("res://game/progression/worlds.gd")
const RNG_MOD = 2147483647
const GATE_DISTANCE = 215
const MAX_SHOTS = 192

var seed_value: int
var expanded := true
var wave_rng: int
var draft_rng: int
var wave := 1
var tick := 0
var wave_tick := 0
var cleared := 0
var gold := 0
var earned := 0
var kills := 0
var hp := Data.BASE_HEALTH
var max_hp := Data.BASE_HEALTH
var repairs := 0
var next_enemy := 1
var phase := "battle"
var recruit := ""
var active_power := ""
var queued_power := ""
var brace_charges := 0
var wire_charges := 0
var salvage_charges := 0
var rebate_used := false
var brace_at := 0
var jam_until := 0
var ember_feed_until := 0
var hazards: Array[Dictionary] = []
var pending_spawns: Array[Dictionary] = []
var power_by_source: Dictionary = {}
var recruits: Array[String] = []
var spatial: Dictionary = {}
var spatial_ready := false
var mounts: Array[Dictionary] = []
var powers: Dictionary = {}
var draft: Array[String] = []
var history: Array[String] = []
var enemies: Array[Dictionary] = []
var shots: Array[Dictionary] = []
var schedule: Array[Dictionary] = []
var events: Array[Dictionary] = []
var metrics: Dictionary = {"upgrade":-1, "recruit":-1, "draft":-1, "boss1":-1, "boss2":-1, "boss_kills":0, "stagger":0, "peak":0, "cause":""}
var spawn_index := 0
var wave_length := 0
var campaign_rules: Dictionary = {}
var fortress_id := "wooden"
var research: Dictionary = {}
var boss_families: Dictionary = {}
var first_rank_used := false
var opening_ward := 0
var passive_charges := 0
var passive_at := 0
var mount_attacks := 0
var rerolls := 0
var free_rerolls := 0
var world_id := ""
var run_mode := "campaign"
var daily_rules: Dictionary = {}
var seen_enemies: Dictionary = {}
var defeated_enemies: Dictionary = {}

func start(run_seed: int, use_expanded: bool = true, options: Dictionary = {}) -> void:
	expanded = use_expanded
	campaign_rules = options.duplicate(true)
	world_id = options.get("world","")
	run_mode = options.get("mode","campaign")
	daily_rules = options.get("daily",{}).duplicate()
	fortress_id = options.get("fortress","wooden")
	research = options.get("research",{}).duplicate()
	if not options.is_empty():
		max_hp = int(Meta.FORTRESSES[fortress_id].hp) + research_effect("health")
		hp = max_hp
		gold = research_effect("capital")
		rerolls = int(research_effect("reroll") > 0)
		free_rerolls = int(fortress_id == "arcane")
	seed_value = posmod(run_seed, RNG_MOD - 1) + 1
	wave_rng = seed_value
	draft_rng = posmod(seed_value * 131 + 17, RNG_MOD - 1) + 1
	_select_recruits()
	mounts.append({"id":options.get("starter","archer"), "power":0, "tempo":0, "fire":0,"sequence":0})
	if run_mode == "daily":
		max_hp += int(daily_rules.get("hp",0))
		hp = max_hp
		gold += int(daily_rules.get("gold",0))
	elif run_mode == "endless":
		_endless_loadout()
	_start_wave()

func _endless_loadout() -> void:
	wave = 31
	cleared = 30
	gold += 710
	recruit = "cannon"
	var loadout: Array[String] = [mounts[0].id,"cannon","frost","archer"]
	mounts.clear()
	for id in loadout:
		mounts.append({"id":id,"power":3,"tempo":3,"fire":0,"sequence":0,"evolution":Data.PATHS[id][0]})
	max_hp += 72
	hp = max_hp

func research_effect(id: String) -> int:
	return Meta.effect(id,int(research.get(id,0)))

func area_radius(raw: int) -> int:
	return raw * (100 + research_effect("area")) / 100

func _roll(count: int, use_draft: bool = false) -> int:
	if use_draft:
		draft_rng = (draft_rng * 48271) % RNG_MOD
		return draft_rng % count
	wave_rng = (wave_rng * 48271) % RNG_MOD
	return wave_rng % count

func _event(type: String, data: Dictionary = {}) -> void:
	if events.size() < Data.MAX_EVENTS:
		events.append({"type":type, "data":data})

func take_events() -> Array[Dictionary]:
	var current := events
	events = []
	return current

func _start_wave() -> void:
	wave_tick = 0
	spawn_index = 0
	schedule.clear()
	shots.clear()
	hazards.clear()
	pending_spawns.clear()
	rebate_used = false
	jam_until = 0
	ember_feed_until = 0
	brace_at = 0
	opening_ward = research_effect("ward")
	passive_charges = 3 if fortress_id == "iron" else (6 if fortress_id == "frost_keep" else 0)
	active_power = queued_power
	queued_power = ""
	brace_charges = 3 if active_power == "brace" else 0
	wire_charges = 6 if active_power == "tripwire" else 0
	salvage_charges = 6 if powers.has("salvage") else 0
	wave_length = Data.wave_seconds(wave) * Data.HZ
	if not world_id.is_empty() and (world_id != Worlds.FRONTIER or wave > Data.OPENING_PACKS.size() or run_mode == "daily"):
		Worlds.schedule(self)
	elif wave <= Data.OPENING_PACKS.size():
		_opening_schedule()
	elif expanded and wave > 10:
		_expanded_schedule()
	else:
		_mixed_schedule()
	schedule.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at or (a.at == b.at and a.order < b.order))
	for mount in mounts:
		mount.fire = 0
		mount.focus_count = 0
		mount.focus_id = 0
		mount.erase("siege_hits")
		if mount.get("siege_jam_until",0)<=tick:
			mount.erase("siege_jam_until")
	_event("wave", {"wave":wave, "boss":wave % 10 == 0})

func _schedule_enemy(id: String, at: int, lane: int, spread: int = 0, bounty: int = -1) -> void:
	var row := {"id":id,"at":at,"lane":lane,"spread":spread,"order":schedule.size()}
	if bounty>=0: row.bounty = bounty
	schedule.append(row)

func _opening_schedule() -> void:
	var pack: Array = Data.OPENING_PACKS[wave - 1]
	var jitter := _roll(8)
	for i in range(pack.size()):
		var at := 15 + int(i * (84 if wave == 1 else 27))
		var lane: int
		if wave == 1:
			lane = [0, 7, 1, 0, 6][i]
		elif pack[i] == "swarm":
			lane = (jitter + 1) % 8
		else:
			lane = (jitter + i * 3) % 8
		_schedule_enemy(pack[i], at, lane, (i % 3 - 1) * 15)

func _mixed_schedule() -> void:
	var anchor := _roll(8)
	var is_boss := wave % 10 == 0
	var pressure := mini(wave, 45)
	var count := 11 + int(pressure * 0.78) + mini(28, maxi(0, wave - 26))
	var spawn_window := maxi(120, wave_length - 230)
	if is_boss:
		count = int(count * 0.72)
		_schedule_enemy("boss", 35, anchor)
	for i in range(count):
		var group := int(i / 4.0)
		var pattern := wave % 4
		var lane := (anchor + group * (3 if pattern == 1 else 2) + (i % 2 if pattern == 3 else 0)) % 8
		if pattern == 2:
			lane = (anchor + group % 2 * 4) % 8
		var roll := _roll(100)
		var id := "infantry"
		if roll < 27:
			id = "swarm"
		elif roll < 52:
			id = "scout"
		elif roll < 70 + mini(11, wave / 4):
			id = "armor"
		var at := 24 + int(float(group * 4) / float(count) * spawn_window) + i % 4 * (7 if pattern == 0 else 11)
		_schedule_enemy(id, at, lane, (_roll(7) - 3) * 9)
	if wave >= 22 and not is_boss:
		var tail := mini(96, 14 + (wave - 22) * 17)
		for i in range(tail):
			var id := ["armor", "swarm", "scout", "armor", "infantry"][i % 5] as String
			var flank := (anchor + (i / 5) % 4 * 2) % 8
			_schedule_enemy(id, wave_length - 435 + i / 8 * 11, flank, (i % 5 - 2) * 14)

func _expanded_schedule() -> void:
	var lane := _roll(8)
	var is_boss := wave % 10 == 0
	if is_boss:
		var offset := posmod(seed_value - 1, Data.BOSS_ROTATION.size())
		var boss: String = Data.BOSS_ROTATION[(offset + wave / 10 - 2) % Data.BOSS_ROTATION.size()]
		_schedule_enemy(boss, 35, lane)
	var pool: Array[Dictionary] = []
	for id in Data.ENEMIES:
		if Data.is_boss(id):
			continue
		var row: Dictionary = Data.ENEMIES[id]
		if int(row.get("first", 0)) <= wave:
			pool.append({"id":id,"cost":row.get("cost",2),"weight":4 if row.has("trait") else 6})
	var budget := mini(230, 25 + wave * 3 + (wave - 17) * 4 if wave > 17 else 25 + wave * 3)
	if is_boss:
		budget = int(budget * .61)
	var used := 0
	var order := 0
	var group_counts: Dictionary = {}
	var window := maxi(180, wave_length - 170)
	while used < budget and order < 110:
		var eligible: Array[Dictionary] = []
		var weight := 0
		for row in pool:
			if used + int(row.cost) <= budget and int(group_counts.get(row.id, 0)) < _schedule_cap(row.id):
				eligible.append(row)
				weight += int(row.weight)
		if weight == 0:
			break
		var draw := _roll(weight)
		var chosen: Dictionary = eligible[0]
		for row in eligible:
			draw -= int(row.weight)
			if draw < 0:
				chosen = row
				break
		var progress := float(used) / float(budget)
		var section := int(order / 4)
		var angle := (lane + section * (2 if wave % 3 == 0 else 3) + (order % 2 if wave % 4 == 0 else 0)) % 8
		var at := 26 + int(progress * window * (.48 if wave >= 23 else .82))
		if wave >= 23 and order % 4 == 3:
			angle = (angle + 4) % 8
			at += int(window * .39)
		_schedule_enemy(chosen.id, at, angle, (_roll(9) - 4) * 12)
		used += int(chosen.cost)
		group_counts[chosen.id] = int(group_counts.get(chosen.id, 0)) + 1
		order += 1

func _schedule_cap(id: String) -> int:
	if id in ["healer","summoner","captain","siege"]:
		return mini(5, 2 + wave / 14)
	return 9 if Data.ENEMIES[id].has("trait") else 40

func _select_recruits() -> void:
	recruits.clear()
	var first := posmod(seed_value - 1, Data.NEW_FAMILIES.size())
	var second := (first + 1 + posmod((seed_value - 1) / 7, Data.NEW_FAMILIES.size() - 1)) % Data.NEW_FAMILIES.size()
	recruits.append(Data.NEW_FAMILIES[first])
	recruits.append(Data.NEW_FAMILIES[second])

func recruit_offers() -> Array[String]:
	if recruit.is_empty():
		if campaign_rules.is_empty():
			return ["cannon", "frost"]
		var opening: Array[String] = ["cannon","frost"]
		if mounts[0].id in opening:
			opening.erase(mounts[0].id)
			opening.push_front("archer")
		return opening
	if not expanded:
		return ["archer", recruit]
	var offers: Array[String] = ["archer", recruit]
	if wave >= 6:
		offers.append(recruits[0])
	if wave >= 11:
		offers.append(recruits[1])
	if not campaign_rules.is_empty():
		var allowed: Array = campaign_rules.get("weapons",[])
		offers = ["archer","cannon","frost"]
		var list: Array[String] = []
		for i in range(Data.NEW_FAMILIES.size()):
			var id: String = Data.NEW_FAMILIES[(i + seed_value - 1) % Data.NEW_FAMILIES.size()]
			if id in allowed and id not in offers:
				list.append(id)
		var slots := int(wave >= 6) + int(wave >= 11)
		if research_effect("logistics") > 0 and wave >= [14,11,9,6][research_effect("logistics") - 1]:
			slots += 1
		while offers.size() < 3 + slots and not list.is_empty():
			offers.append(list.pop_front())
	return offers

func available_slots() -> int:
	var available := 0
	for threshold in Data.MOUNT_WAVES:
		if wave >= threshold:
			available += 1
	return mini(available,int(daily_rules.get("slots",4)))

func recruit_cost() -> int:
	return maxi(0,int(Data.RECRUIT_COSTS[mini(mounts.size(), Data.RECRUIT_COSTS.size() - 1)]) - research_effect("recruit"))

func buy_mount(id: String, expected_slot: int) -> bool:
	if phase != "battle" or not Data.WEAPONS.has(id) or mounts.size() != expected_slot or mounts.size() >= available_slots():
		return false
	if gold < recruit_cost() or not recruit_offers().has(id):
		return false
	gold -= recruit_cost()
	if recruit.is_empty():
		recruit = id
		metrics.recruit = tick
	mounts.append({"id":id, "power":0, "tempo":0, "fire":tick,"sequence":0})
	_event("purchase", {"id":id, "slot":mounts.size() - 1, "kind":"mount"})
	return true

func rank_price(slot: int, stat: String) -> int:
	var fee := Data.upgrade_cost(mounts[slot], stat)
	var rank: int = mounts[slot][stat]
	if expanded and rank < Data.SPECIALIZED_RANK_COST.size():
		fee += int(Data.SPECIALIZED_RANK_COST[rank])
		if Worlds.has_assault_balance(self): fee += int(Data.ASSAULT_RANK_COST[rank])
	if powers.has("rebate") and not rebate_used:
		fee = fee * 80 / 100
	return maxi(1,fee - (research_effect("rebate") if not first_rank_used else 0))

func evolution_price() -> int:
	return Data.EVOLUTION_COST - (30 if powers.has("quartermaster") else 0)

func evolution_reason(slot: int) -> String:
	if not expanded or slot < 0 or slot >= mounts.size():
		return "Choose a mounted weapon"
	var mount := mounts[slot]
	if not str(mount.get("evolution", "")).is_empty():
		return "Evolution already selected"
	if cleared < 10:
		return "Clear the first boss wave"
	if mount.power + mount.tempo < Data.EVOLUTION_RANKS:
		return "Reach %s total ranks" % Data.EVOLUTION_RANKS
	if gold < evolution_price():
		return "Requires %s gold" % evolution_price()
	return ""

func evolve(slot: int, id: String) -> bool:
	if phase != "battle" or not Data.EVOLUTIONS.has(id) or not evolution_reason(slot).is_empty() or not evolution_unlocked(id):
		return false
	var mount := mounts[slot]
	if Data.EVOLUTIONS[id].family != mount.id:
		return false
	gold -= evolution_price()
	mount.evolution = id
	mount.sequence = 0
	metric_add("evolutions", 1)
	if not metrics.has("first_evolution"):
		metrics.first_evolution = tick
	_event("purchase", {"id":id,"slot":slot,"kind":"evolution"})
	return true

func evolution_unlocked(id: String) -> bool:
	return campaign_rules.is_empty() or id in campaign_rules.get("paths",[])

func buy_rank(slot: int, stat: String, expected_rank: int) -> bool:
	if phase != "battle" or slot < 0 or slot >= mounts.size() or not ["power", "tempo"].has(stat):
		return false
	var mount := mounts[slot]
	if mount[stat] != expected_rank or expected_rank >= Data.rank_cap():
		return false
	var cost := rank_price(slot, stat)
	if gold < cost:
		return false
	gold -= cost
	first_rank_used = true
	if powers.has("rebate"):
		rebate_used = true
	mount[stat] += 1
	if stat == "tempo":
		mount.fire = mini(mount.fire, tick + _interval(mount))
	if metrics.upgrade < 0:
		metrics.upgrade = tick
	_event("purchase", {"id":mount.id, "slot":slot, "kind":stat})
	return true

func repair(expected_use: int) -> bool:
	if phase != "battle" or expected_use != repairs or repairs >= repair_limit() or hp == max_hp:
		return false
	var cost := repair_price()
	if gold < cost:
		return false
	gold -= cost
	repairs += 1
	hp = mini(max_hp, hp + max_hp * (20 + research_effect("repair")) / 100)
	_event("purchase", {"id":"repair", "kind":"repair"})
	return true

func repair_limit() -> int:
	return mini(int(daily_rules.get("repairs",4)),Data.REPAIR_COSTS.size() + int(powers.has("reserve_repair")))

func repair_price() -> int:
	var base: int = Data.REPAIR_COSTS[repairs] if repairs < Data.REPAIR_COSTS.size() else 104
	return base - (5 if repairs == 0 and fortress_id == "wooden" and not campaign_rules.is_empty() else 0)

func reroll_price() -> int:
	return 0 if free_rerolls > 0 else (4 - research_effect("reroll"))*6

func reroll_draft(expected_stamp: int) -> bool:
	if phase != "draft" or draft_rng != expected_stamp or (rerolls + free_rerolls == 0) or gold < reroll_price():
		return false
	gold -= reroll_price()
	if free_rerolls > 0: free_rerolls -= 1
	else: rerolls -= 1
	var previous := draft.duplicate()
	draft.clear()
	_draft_power()
	if draft == previous:
		var new_id := ""
		for id in Data.POWERS:
			if id not in previous and (wave > 5 or id in Data.LEGACY_POWERS) and power_eligible(id):
				new_id = id
				break
		if not new_id.is_empty():
			draft[-1] = new_id
	return true

func choose(id: String) -> bool:
	if phase != "draft" or not draft.has(id):
		return false
	var definition: Dictionary = Data.POWERS[id]
	history.append(id)
	if definition.cap == 0:
		queued_power = id
	else:
		powers[id] = int(powers.get(id, 0)) + 1
	match id:
		"masonry":
			max_hp += 36
			hp += 36
		"medic":
			hp = mini(max_hp, hp + int(max_hp * 0.22))
	draft.clear()
	_event("power", {"id":id})
	_advance_wave()
	return true

func _draft_power() -> void:
	var eligible: Array[String] = []
	var reserve: Array[String] = []
	for id in Data.POWERS:
		if (not expanded or wave <= 5) and id not in Data.LEGACY_POWERS:
			continue
		var p: Dictionary = Data.POWERS[id]
		if p.cap == 0:
			reserve.append(id)
		elif power_eligible(id):
			eligible.append(id)
	for i in range(3):
		var pool := eligible if not eligible.is_empty() and (i < 2 or _roll(3, true) > 0) else reserve
		var j := _power_pick(pool) if expanded and wave > 5 and pool == eligible else _roll(pool.size(), true)
		draft.append(pool.pop_at(j))
	phase = "draft"
	if metrics.draft < 0:
		metrics.draft = tick
	_event("draft")

func power_eligible(id: String) -> bool:
	if not Data.POWERS.has(id):
		return false
	var p: Dictionary = Data.POWERS[id]
	var owned: Array[String] = []
	for mount in mounts:
		if mount.id not in owned:
			owned.append(mount.id)
	if not str(p.family).is_empty() and p.family not in owned:
		return false
	for required in p.get("needs", []):
		if required not in owned:
			return false
	return (p.cap == 0 or powers.get(id, 0) < p.cap) and wave >= p.get("minimum", 0) and not powers.has(p.get("excludes", "")) and (id != "medic" or hp <= max_hp * .8)

func _power_pick(pool: Array[String]) -> int:
	var total := 0
	for key in pool:
		total += int(Data.POWERS[key].get("weight", 3))
	var roll := _roll(total, true)
	for i in range(pool.size()):
		roll -= int(Data.POWERS[pool[i]].get("weight", 3))
		if roll < 0:
			return i
	return 0

func _advance_wave() -> void:
	if campaign_rules.has("next_balance_rules"):
		campaign_rules.balance_rules = campaign_rules.next_balance_rules
		campaign_rules.erase("next_balance_rules")
	wave += 1
	phase = "battle"
	_start_wave()
	_event("checkpoint")

func step() -> void:
	if phase != "battle":
		return
	tick += 1
	wave_tick += 1
	spatial_ready = false
	while not pending_spawns.is_empty() and enemies.size() < Data.MAX_ENEMIES:
		var summoned: Dictionary = pending_spawns.pop_front()
		_spawn(summoned.id, summoned.lane, summoned.spread, summoned.dist, summoned.reward)
	while spawn_index < schedule.size() and schedule[spawn_index].at <= wave_tick and enemies.size() < Data.MAX_ENEMIES:
		var arrival := schedule[spawn_index]
		_spawn(arrival.id,arrival.lane,arrival.spread,1000,true,int(arrival.get("bounty",-1)))
		spawn_index += 1
	_impact_shots()
	if expanded:
		Effects.tick_hazards(self)
		for enemy in enemies:
			Effects.tick_status(self, enemy)
	_move_enemies()
	if phase != "battle":
		return
	_fire_weapons()
	if enemies.is_empty() and pending_spawns.is_empty() and spawn_index >= schedule.size() and wave_tick >= wave_length:
		cleared = wave
		_event("clear", {"wave":wave})
		if powers.has("savings") and gold >= 60:
			gold += 10
			earned += 10
		if run_mode == "daily" and wave >= int(daily_rules.goal):
			phase = "complete"
			_event("complete",{"wave":wave})
		elif wave % 5 == 0:
			_draft_power()
		else:
			_advance_wave()

func _spawn(id: String, lane: int, spread: int, distance: int = 1000, reward: bool = true, bounty: int = -1) -> void:
	if enemies.size() >= Data.MAX_ENEMIES:
		return
	var d: Dictionary = Data.ENEMIES[id]
	var tier := mini(wave, 47)
	var health: int = d.health
	if id == "boss":
		health += mini(6, (wave - 10) / 10) * 670
	elif Data.is_boss(id):
		health += mini(8, maxi(0, wave - 20) / 10) * 345
	else:
		var bonus := maxi(0, tier - 5) * 4 + maxi(0, tier - 19) * 9 + mini(100, maxi(0, tier - 21) * 19) + maxi(0, tier - 27) * 5
		health += int(health * bonus / 100)
	if not world_id.is_empty():
		if Data.is_boss(id) and id != "boss" and wave <= 10:
			health = health*68/100
		if wave>=11:
			var depth := Worlds.ORDER.find(world_id)
			health = health * (100+depth*(9 if Data.is_boss(id) else 4))/100
		if wave>30:
			health = health * (100+mini(68,(wave-30)*4))/100
	var enemy := {"uid":next_enemy, "id":id, "lane":lane, "spread":spread, "dist":distance, "hp":health, "max":health,
		"frost":0, "slow":0, "frozen":0, "next":0, "state":"walk", "wind":0, "charges":0, "stagger":0, "flash":0,
		"siege_at":tick + (68 if Data.BOSS_MOVES.has(id) else 118),"boss":Data.is_boss(id),"reward":reward,"veiled":id == "colossus" or d.get("trait","") in ["stealth","burrow"],
		"guard":22 if d.get("trait","") == "shield" else 0}
	if bounty>=0: enemy.bounty = bounty
	if wire_charges > 0:
		enemy.slow = tick + 150
		wire_charges -= 1
	if fortress_id == "frost_keep" and passive_charges > 0:
		enemy.slow = maxi(int(enemy.slow),tick+74)
		passive_charges -= 1
	next_enemy += 1
	enemies.append(enemy)
	seen_enemies[id] = true
	metrics.peak = maxi(metrics.peak, enemies.size())
	_event("spawn", {"id":id, "pos":point(enemy)})
	if Data.is_boss(id):
		if wave == 10:
			metrics.boss1 = tick
		elif wave == 20:
			metrics.boss2 = tick
		_event("boss", {"id":id,"lane":lane,"variant":id == "boss" and wave > 10})

func queue_spawn(id: String, lane: int, spread: int, distance: int, reward: bool) -> void:
	if pending_spawns.size() < 48:
		pending_spawns.append({"id":id,"lane":lane,"spread":spread,"dist":distance,"reward":reward})

func add_hazard(id: String, at: Vector2, radius: int, damage: int, duration: int, lane: int = 0) -> void:
	if hazards.size() < 20:
		hazards.append({"id":id,"pos":at,"radius":radius,"damage":damage,"until":tick + duration,"next":tick + 15,"lane":lane})
		_event("zone", {"id":id,"pos":at,"radius":radius,"duration":duration})

func metric_add(id: String, value: int) -> void:
	metrics[id] = int(metrics.get(id, 0)) + value

func _burn(enemy: Dictionary, power: int) -> void:
	Effects.apply_burn(self, enemy, power)

func _poison(enemy: Dictionary, power: int, evolution: String) -> void:
	Effects.apply_poison(self, enemy, power, evolution)

static func point(enemy: Dictionary) -> Vector2:
	var axis: Vector2i = Data.LANES[int(enemy.lane)]
	var radius: int = enemy.dist
	var spread: int = enemy.spread
	var x := int((axis.x * radius - axis.y * spread * 2) / 1000)
	var y := int((axis.y * radius + axis.x * spread * 2) / 1000)
	return Vector2(Data.CENTER + Vector2i(x, y))

func _move_enemies() -> void:
	var summons: Array[int] = []
	for enemy in enemies:
		if hp <= 0:
			break
		if enemy.hp <= 0:
			continue
		var d: Dictionary = Data.ENEMIES[enemy.id]
		if enemy.id == "boss" and _boss_step(enemy, summons):
			continue
		if enemy.id != "boss" and enemy.get("boss", false) and Foes.boss_step(self, enemy):
			continue
		if d.has("trait") and Foes.regular_step(self, enemy, d.trait):
			continue
		var speed: int = d.speed + (1 if wave >= 23 and enemy.id != "boss" else 0)
		if enemy.frozen > tick:
			continue
		if enemy.slow > tick:
			speed = maxi(1, int(speed * 0.62))
		if enemy.get("captain_buff", 0) > tick and not enemy.get("boss",false):
			speed += 1
		if enemy.dist > GATE_DISTANCE:
			enemy.dist = maxi(GATE_DISTANCE, enemy.dist - speed)
		elif tick >= enemy.next:
			enemy.next = tick + d.interval
			var damage: int = d.damage + mini(18, maxi(0, wave - 13) / 2)
			_hurt_fortress(damage, enemy.id, enemy.lane)
	for lane in summons:
		for i in range(3):
			_spawn(["swarm", "scout", "swarm"][i], lane, (i - 1) * 23)
	if expanded:
		_rally_and_sweep()

func _rally_and_sweep() -> void:
	for i in range(enemies.size() - 1, -1, -1):
		if enemies[i].hp <= 0:
			enemies.remove_at(i)
	if tick % 17 != 0:
		return
	for captain in enemies:
		if captain.id != "captain":
			continue
		var at := point(captain)
		for ally in enemies:
			if ally.uid != captain.uid and at.distance_squared_to(point(ally)) < 93 * 93:
				ally.captain_buff = tick + 25

func _boss_step(enemy: Dictionary, summons: Array[int]) -> bool:
	if enemy.state == "brace":
		if enemy.stagger >= int(enemy.max * (0.20 if wave < 20 else 0.22)):
			metrics.stagger += 1
			enemy.state = "recover"
			enemy.next = tick + 80
			_event("stagger", {"pos":point(enemy)})
		elif tick >= enemy.wind:
			_hurt_fortress(52 + mini(18, (wave - 10) / 2), "boss", enemy.lane)
			enemy.state = "recover"
			enemy.next = tick + 46
		return true
	if enemy.state == "recover":
		if tick >= enemy.next:
			if wave >= 20 and enemy.charges == 1:
				enemy.lane = (enemy.lane + 2) % 8
				enemy.dist = 660
				enemy.siege_at = tick + 100
				summons.append((enemy.lane + 1) % 8)
			enemy.state = "walk"
		return true
	var limit := 1 if wave < 20 else 2
	if enemy.charges < limit and (enemy.dist <= 570 or tick >= enemy.siege_at):
		enemy.charges += 1
		enemy.state = "brace"
		enemy.stagger = 0
		enemy.wind = tick + 84
		_event("warning", {"pos":point(enemy), "lane":enemy.lane, "until":enemy.wind})
		return true
	return false

func _hurt_fortress(damage: int, id: String, lane: int) -> void:
	if hp <= 0:
		return
	if not Data.is_boss(id) and id not in ["ranged","siege"]:
		damage -= damage * research_effect("armor") / 100
	if opening_ward > 0:
		damage = maxi(1,damage - opening_ward)
		opening_ward = 0
	if fortress_id == "iron" and passive_charges > 0 and damage <= 18:
		damage = maxi(1,damage-3)
		passive_charges -= 1
	if brace_charges > 0:
		brace_charges -= 1
		damage = maxi(1, int(damage * 0.6))
	if powers.has("bulwark") and damage <= 18 and brace_at <= tick:
		damage = maxi(1, damage - 3)
		brace_at = tick + 26
	hp = maxi(0, hp - damage)
	if fortress_id == "ember" and hp > 0 and tick >= passive_at:
		passive_at = tick + 240
		add_hazard("embers",Vector2(Data.CENTER),94,24,75)
	_event("fortress_hit", {"damage":damage, "id":id, "lane":lane})
	if hp == 0:
		phase = "dead"
		metrics.cause = id
		_event("dead")

func _interval(mount: Dictionary) -> int:
	var interval: int = Data.WEAPONS[mount.id].interval
	var extra: int = 30 if active_power == "vanguard" and wave_tick <= 240 else 0
	extra += research_effect("tempo")
	extra += 18 if powers.has("last_stand") and hp < max_hp * .4 else 0
	extra += 14 if powers.has("duelist") and enemies.size() <= 3 else 0
	extra += 12 if ember_feed_until > tick else 0
	extra -= 20 if jam_until > tick else 0
	interval = Arsenal.cadence(mount, interval)
	return maxi(6, int(interval * 100.0 / (100 + int(mount.tempo) * 14 + extra)))

func mount_jam_ticks(slot: int) -> int:
	return maxi(0, int(mounts[slot].get("siege_jam_until",0))-tick)

func _siege_target(origin: Vector2) -> int:
	var nearest := -1
	var closest := INF
	for slot in range(mounts.size()):
		var distance := origin.distance_squared_to(Vector2(Data.MOUNT_POSITIONS[slot]))
		if distance < closest:
			nearest = slot
			closest = distance
	return nearest if nearest >= 0 and mount_jam_ticks(nearest) == 0 else -1

func _hit_mount(slot: int) -> void:
	if mount_jam_ticks(slot)>0:
		return
	var mount := mounts[slot]
	var hits := int(mount.get("siege_hits",0)) + 1
	var jammed := hits >= Data.MOUNT_SIEGE_HITS
	if jammed:
		for other in range(mounts.size()):
			if mount_jam_ticks(other)>0:
				jammed = false
				break
	if jammed:
		mount.erase("siege_hits")
		mount.siege_jam_until = tick + Data.MOUNT_SIEGE_JAM_TICKS
		metric_add("mount_jams",1)
	else:
		mount.siege_hits = mini(hits,Data.MOUNT_SIEGE_HITS-1)
	metric_add("mount_hits",1)
	_event("mount_hit",{"slot":slot,"pos":Vector2(Data.MOUNT_POSITIONS[slot])-Vector2(0,21),"jammed":jammed})

func _fire_weapons() -> void:
	if enemies.is_empty():
		return
	for i in range(mounts.size()):
		var mount := mounts[i]
		if mount.fire > tick or int(mount.get("siege_jam_until",0)) > tick:
			continue
		var ids := _targets(mount.id, i)
		if ids.is_empty():
			continue
		var d: Dictionary = Data.WEAPONS[mount.id]
		var damage: int = int(d.damage * (100 + mount.power * 29) / 100)
		damage = damage * (100 + research_effect("damage")) / 100
		mount.fire = tick + _interval(mount)
		mount.sequence = int(mount.get("sequence",0)) + 1
		Arsenal.fire(self, i, mount, ids, damage)
		if fortress_id == "storm":
			_storm_strike()

func _storm_strike() -> void:
	mount_attacks += 1
	if mount_attacks < 16 or tick < passive_at:
		return
	var origin := Vector2(Data.CENTER)
	var seen: Array[int] = []
	for i in range(2):
		var victim := Arsenal.nearest(self,origin,225,seen)
		if victim.is_empty():
			break
		seen.append(victim.uid)
		_event("beam",{"id":"lightning","origin":origin,"pos":point(victim),"variant":"","primary":i == 0})
		_damage(victim,19,"lightning",false)
	if not seen.is_empty():
		mount_attacks = 0
		passive_at = tick+109
	else:
		mount_attacks = 16

func _targets(id: String, slot: int = 0) -> Array[Dictionary]:
	var best: Array[Dictionary] = []
	var scores: Array[int] = []
	var mount: Dictionary = mounts[slot]
	var origin := Vector2(Data.MOUNT_POSITIONS[slot])
	var needs_cluster := id in ["cannon","frost","mortar","poison"]
	if needs_cluster and not spatial_ready:
		_prepare_spatial()
	for enemy in enemies:
		if enemy.hp <= 0 or (enemy.dist > 925 and id not in ["mortar","laser"]):
			continue
		if enemy.get("veiled", false) and not needs_cluster:
			continue
		var score: int = 1200 - enemy.dist
		var position := point(enemy)
		if id == "flame":
			var reach := 166 if mount.get("evolution","") == "inferno" else 192
			if position.distance_squared_to(origin) > reach * reach:
				continue
		elif id == "laser" and mount.get("evolution","") == "sunbeam" and mount.get("focus_id",0) == enemy.uid:
			score += 1000
		elif id == "archer":
			score += 170 if enemy.id == "scout" else 0
			score += 900 if enemy.state == "brace" else 0
		elif needs_cluster:
			var radius := area_radius(int(Data.WEAPONS[id].radius))
			score += _cluster_at(position,radius) * 195
			if id == "mortar":
				score += int(enemy.dist * .74)
			if id == "frost":
				score += (120 if enemy.id == "scout" else 0) - (180 if enemy.frozen > tick else 0)
			elif enemy.state == "brace":
				score += 250
		var index := scores.size()
		for i in range(scores.size()):
			if score > scores[i]:
				index = i
				break
		if index < 4:
			best.insert(index, enemy)
			scores.insert(index, score)
		if best.size() > 4:
			best.pop_back()
			scores.pop_back()
	return best

func _prepare_spatial() -> void:
	spatial.clear()
	for enemy in enemies:
		if enemy.hp <= 0:
			continue
		var position := point(enemy)
		var cell := Vector2i(position / 100.0)
		if not spatial.has(cell):
			spatial[cell] = []
		spatial[cell].append(position)
	spatial_ready = true

func _cluster_at(at: Vector2, radius: int) -> int:
	var first := Vector2i((at - Vector2(radius,radius)) / 100.0)
	var last := Vector2i((at + Vector2(radius,radius)) / 100.0)
	var count := -1
	for x in range(first.x,last.x + 1):
		for y in range(first.y,last.y + 1):
			for other in spatial.get(Vector2i(x,y), []):
				if at.distance_squared_to(other) <= radius * radius:
					count += 1
	return maxi(0,count)

func _launch(slot: int, id: String, target: Dictionary, damage: int, flight: int, can_pierce: bool = true, evolution: String = "", reach: int = 1) -> void:
	if shots.size() >= MAX_SHOTS:
		return
	var pos := point(target)
	if id != "archer" and target.dist > GATE_DISTANCE and target.state == "walk":
		var forecast := target.duplicate()
		forecast.dist = maxi(GATE_DISTANCE, int(target.dist) - int(Data.ENEMIES[target.id].speed) * flight)
		pos = point(forecast)
	var start := Vector2(Data.MOUNT_POSITIONS[slot])
	shots.append({"id":id, "target":target.uid, "damage":damage, "impact":tick + flight, "origin":start, "pos":pos, "pierce":can_pierce, "echo":false,"evolution":evolution,"reach":reach})
	_event("shot", {"id":id, "origin":start, "pos":pos, "flight":flight, "slot":slot,"variant":evolution})

func _impact_shots() -> void:
	var remaining: Array[Dictionary] = []
	for shot in shots:
		if shot.impact > tick:
			remaining.append(shot)
			continue
		var id: String = shot.id
		if id == "archer":
			_arrow_impact(shot)
			continue
		Arsenal.splash(self, shot, remaining)
	if remaining.size() > MAX_SHOTS:
		remaining.resize(MAX_SHOTS)
	shots = remaining
	for i in range(enemies.size() - 1, -1, -1):
		if enemies[i].hp <= 0:
			enemies.remove_at(i)

func _arrow_impact(shot: Dictionary) -> void:
	var primary: Dictionary = {}
	for enemy in enemies:
		if enemy.uid == shot.target and enemy.hp > 0:
			primary = enemy
			break
	if primary.is_empty():
		return
	var hit := point(primary)
	_damage(primary, shot.damage, "archer")
	_event("impact", {"id":"archer", "pos":hit, "radius":0})
	var marksman: bool = shot.get("evolution","") == "marksman"
	if not shot.pierce or (not powers.has("pierce") and not marksman):
		return
	var through := hit + (hit - (shot.origin as Vector2)).normalized() * 45.0
	var remaining := mini(3, int(shot.get("reach",1)) + int(powers.has("pierce"))) if marksman else 1
	for enemy in enemies:
		var delta := point(enemy) - hit
		var axis := (hit - (shot.origin as Vector2)).normalized()
		var in_line := axis.dot(delta) > 3 and axis.dot(delta) < 154 and absf(axis.cross(delta)) < 27 if marksman else point(enemy).distance_squared_to(through) <= 43 * 43
		if enemy.uid != primary.uid and enemy.hp > 0 and in_line:
			_damage(enemy, maxi(1, int(shot.damage * 0.55)), "archer")
			remaining -= 1
			if remaining <= 0:
				return

func _chill(enemy: Dictionary, glacier: bool = false) -> void:
	var resistant: bool = Data.ENEMIES[enemy.id].get("trait","") == "frost_resist"
	enemy.slow = maxi(tick + (24 if resistant else 46) + (18 if powers.has("permafrost") else 0), enemy.slow)
	if enemy.frozen > tick:
		return
	enemy.frost += 1
	if enemy.frost >= (4 if Data.is_boss(enemy.id) or resistant else (2 if glacier else 3)):
		enemy.frost = 0
		var time := 15 if Data.is_boss(enemy.id) or resistant else 35
		enemy.frozen = tick + (int(time * 1.45) if powers.has("deep_freeze") else time)
		metric_add("frost_freezes",1)
		_event("freeze", {"pos":point(enemy)})

func _damage(enemy: Dictionary, amount: int, source: String, direct: bool = true) -> void:
	if enemy.hp <= 0:
		return
	var definition: Dictionary = Data.ENEMIES[enemy.id]
	var behavior: String = definition.get("trait", "")
	var armor: int = definition.armor
	if source in ["frost","lightning","flame","poison","laser"] or enemy.state == "brace":
		armor = 0
	elif enemy.get("armor_until",0) > tick:
		var reduction: int = enemy.armor_break
		armor -= armor * reduction / 100
		armor = maxi(0,armor)
	if expanded:
		amount = Effects.hit_modifier(self,enemy,amount,source,direct)
	if behavior == "lightning_resist" and source == "lightning" or behavior == "fire_resist" and source == "flame" or behavior == "frost_resist" and source == "frost":
		amount = maxi(1,amount * 63 / 100)
	if enemy.get("veiled",false):
		amount = maxi(1,amount * 56 / 100)
	if behavior == "flying" and source in ["cannon","mortar","flame"]:
		amount = maxi(1,amount * 74 / 100)
	var guard: int = enemy.get("guard",0)
	if guard > 0 and source in ["archer","cannon","mortar"]:
		enemy.guard = maxi(0,guard - amount)
		amount = maxi(1,amount - guard)
	if enemy.id in ["commander","guardian"] and enemy.state == "walk":
		amount = maxi(1,amount * 76 / 100)
	var damage := maxi(maxi(1, amount / 3), amount - armor)
	if powers.has("brittle") and enemy.frozen > tick:
		damage = int(damage * 1.20)
	if expanded and direct:
		damage += Effects.react(self,enemy,damage,source)
	enemy.hp -= damage
	enemy.last_hit = tick
	power_by_source[source] = int(power_by_source.get(source,0)) + damage
	enemy.flash = tick + 4
	if enemy.state == "brace":
		enemy.stagger += damage * (100 + research_effect("stagger")) / 100
	if enemy.hp > 0:
		return
	var bounty: int = int(enemy.get("bounty",definition.gold)) if enemy.get("reward",true) else 0
	bounty = bounty * int(daily_rules.get("bounty",100)) / 100
	if bounty > 0 and salvage_charges > 0:
		salvage_charges -= 1
		bounty += 2
	if bounty > 0 and powers.has("bounty") and (Data.is_boss(enemy.id) or behavior in ["captain","siege"]):
		bounty += 15 if Data.is_boss(enemy.id) else 5
	gold += bounty
	earned += bounty
	kills += 1
	defeated_enemies[enemy.id] = true
	_event("kill", {"id":enemy.id, "pos":point(enemy), "gold":bounty})
	if expanded:
		Foes.on_death(self,enemy)
		Effects.on_death(self,enemy)
	if Data.is_boss(enemy.id):
		metrics.boss_kills += 1
		for mount in mounts:
			boss_families[mount.id] = true
		_event("boss_kill", {"id":enemy.id,"pos":point(enemy), "wave":wave, "gold":bounty})

func run_report(retired: bool = false) -> Dictionary:
	return {"wave":wave,"cleared":cleared,"ticks":tick,"kills":kills,"bosses":metrics.boss_kills,
		"cause":metrics.cause,"seed":seed_value-1,"mounts":mounts.duplicate(true),"powers":history.duplicate(),
		"boss_families":boss_families.duplicate(),"tribute":research_effect("tribute"),"retired":retired,"fortress":fortress_id,
		"world":world_id,"mode":run_mode,"daily_day":daily_rules.get("day",-1),"daily_id":daily_rules.get("id",""),
		"complete":phase=="complete","seen":seen_enemies.duplicate(),"defeated":defeated_enemies.duplicate()}

func checkpoint() -> Dictionary:
	return {"version":Data.CONTENT_VERSION, "expanded":expanded,"seed":seed_value, "wave":wave, "tick":tick, "cleared":cleared, "gold":gold, "earned":earned, "kills":kills,
		"hp":hp, "max_hp":max_hp, "repairs":repairs, "recruit":recruit, "mounts":mounts.duplicate(true), "history":history.duplicate(),
		"powers":powers.duplicate(), "metrics":metrics.duplicate(), "wave_rng":wave_rng, "draft_rng":draft_rng, "next_enemy":next_enemy,
		"active_power":active_power, "schedule":schedule.duplicate(true),"damage":power_by_source.duplicate(),
		"campaign":campaign_rules.duplicate(true),"boss_families":boss_families.duplicate(),"phase":phase,"wave_tick":wave_tick,
		"spawn_index":spawn_index,"wave_length":wave_length,"enemies":enemies.duplicate(true),"shots":_encode_rows(shots),
		"pending_spawns":pending_spawns.duplicate(true),"hazards":_encode_rows(hazards),"draft":draft.duplicate(),
		"queued_power":queued_power,"brace_charges":brace_charges,"wire_charges":wire_charges,"salvage_charges":salvage_charges,
		"rebate_used":rebate_used,"brace_at":brace_at,"jam_until":jam_until,"ember_feed_until":ember_feed_until,
		"first_rank_used":first_rank_used,"opening_ward":opening_ward,"passive_charges":passive_charges,"passive_at":passive_at,
		"mount_attacks":mount_attacks,"rerolls":rerolls,"free_rerolls":free_rerolls,
		"seen":seen_enemies.duplicate(),"defeated":defeated_enemies.duplicate()}

func _encode_rows(rows: Array[Dictionary]) -> Array[Dictionary]:
	var result := rows.duplicate(true)
	for item in result:
		for key in ["origin","pos"]:
			if item.get(key) is Vector2:
				var at: Vector2 = item[key]
				item[key] = [at.x,at.y]
	return result

func _integer_rows(rows: Array, vector_fields: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row in rows:
		var entry: Dictionary = row.duplicate()
		for key in entry:
			var value = entry[key]
			if vector_fields and key in ["origin","pos"]:
				entry[key] = Vector2(value[0],value[1])
			elif value is float and value == floor(value):
				entry[key] = int(value)
		result.append(entry)
	return result

func restore(saved: Dictionary) -> bool:
	var version: int = int(saved.get("version", 0))
	if version not in [1,2,3,Data.CONTENT_VERSION] or not saved.get("mounts") is Array or not saved.get("schedule") is Array:
		return false
	var saved_mounts: Array = saved.mounts
	if saved_mounts.is_empty() or saved_mounts.size() > 4 or int(saved.get("hp", 0)) <= 0 or int(saved.get("wave", 0)) < 1:
		return false
	for mount in saved_mounts:
		if not mount is Dictionary or not Data.WEAPONS.has(mount.get("id")):
			return false
		var evolution: String = str(mount.get("evolution",""))
		if not evolution.is_empty() and (not Data.EVOLUTIONS.has(evolution) or Data.EVOLUTIONS[evolution].family != mount.id):
			return false
		for key in ["siege_hits","siege_jam_until"]:
			var value: Variant = mount.get(key,0)
			if not (value is int or value is float) or value < 0 or value != int(value):
				return false
		if int(mount.get("siege_hits",0)) >= Data.MOUNT_SIEGE_HITS:
			return false
	for row in saved.schedule:
		if not row is Dictionary or not Data.ENEMIES.has(row.get("id")) or int(row.get("lane", -1)) not in range(8):
			return false
	if version >= 3 and not _valid_live(saved):
		return false
	seed_value = int(saved.get("seed", 1))
	expanded = bool(saved.get("expanded",true))
	_select_recruits()
	wave = int(saved.wave)
	tick = int(saved.get("tick", 0))
	cleared = int(saved.get("cleared", 0))
	gold = maxi(0, int(saved.get("gold", 0)))
	earned = int(saved.get("earned", 0))
	kills = int(saved.get("kills", 0))
	hp = int(saved.hp)
	max_hp = int(saved.get("max_hp", Data.BASE_HEALTH))
	repairs = clampi(int(saved.get("repairs", 0)), 0, 4)
	recruit = str(saved.get("recruit", ""))
	wave_rng = int(saved.get("wave_rng", 1))
	draft_rng = int(saved.get("draft_rng", 1))
	next_enemy = int(saved.get("next_enemy", 1))
	powers = saved.get("powers", {}).duplicate()
	power_by_source = saved.get("damage",{}).duplicate()
	metrics.merge(saved.get("metrics", {}), true)
	history.assign(saved.get("history", []))
	mounts = _integer_rows(saved_mounts)
	schedule = _integer_rows(saved.schedule)
	for mount in mounts:
		mount.power = int(mount.get("power", 0))
		mount.tempo = int(mount.get("tempo", 0))
		mount.fire = int(mount.get("fire", 0))
		mount.sequence = int(mount.get("sequence",0))
	active_power = str(saved.get("active_power", ""))
	brace_charges = 3 if active_power == "brace" else 0
	wire_charges = 6 if active_power == "tripwire" else 0
	salvage_charges = 6 if powers.has("salvage") else 0
	wave_length = Data.wave_seconds(wave) * Data.HZ
	if version >= 3:
		_restore_live(saved)
	return true

func _valid_live(saved: Dictionary) -> bool:
	for key in ["enemies","shots","pending_spawns","hazards","draft"]:
		if not saved.get(key) is Array:
			return false
	for key in ["campaign","boss_families"]:
		if not saved.get(key) is Dictionary:
			return false
	for key in ["wave_tick","wave_length","spawn_index","brace_charges","wire_charges","salvage_charges",
		"brace_at","jam_until","ember_feed_until","opening_ward","passive_charges","passive_at","mount_attacks","rerolls","free_rerolls"]:
		if not (saved.get(key) is int or saved.get(key) is float) or saved[key] < 0:
			return false
	for key in ["rebate_used","first_rank_used"]:
		if not saved.get(key) is bool:
			return false
	if not saved.get("queued_power") is String:
		return false
	if saved.enemies.size() > Data.MAX_ENEMIES or saved.shots.size() > MAX_SHOTS or saved.hazards.size() > 20 or saved.pending_spawns.size() > 48:
		return false
	for key in ["enemies","pending_spawns"]:
		for row in saved[key]:
			if not row is Dictionary or not Data.ENEMIES.has(row.get("id")) or int(row.get("lane",-1)) not in range(8):
				return false
			if row.has("siege_target"):
				var target: Variant = row.siege_target
				if row.id!="siege" or row.get("state")!="aim" or not (target is int or target is float):
					return false
				if target != int(target) or target < 0 or target >= saved.mounts.size():
					return false
	for row in saved.shots:
		if not row is Dictionary or not Data.WEAPONS.has(row.get("id")) or not row.get("pos") is Array or row.pos.size() != 2 or not row.get("origin") is Array or row.origin.size() != 2:
			return false
	for row in saved.hazards:
		if not row is Dictionary or not row.get("pos") is Array or row.pos.size() != 2:
			return false
	for id in saved.draft:
		if not Data.POWERS.has(id): return false
	var selected_fort: String = str(saved.get("campaign",{}).get("fortress","wooden"))
	var phase_name: String = str(saved.get("phase",""))
	var effects: Dictionary = saved.campaign
	if not effects.get("research",{}) is Dictionary or not effects.get("weapons",[]) is Array or not effects.get("paths",[]) is Array:
		return false
	if not effects.get("world","") in (Worlds.ORDER + [""]) or not effects.get("mode","campaign") in ["campaign","daily","endless"]:
		return false
	if not effects.get("daily",{}) is Dictionary or (effects.get("mode","")=="daily" and int(effects.daily.get("goal",0))<1):
		return false
	if not saved.get("seen",{}) is Dictionary or not saved.get("defeated",{}) is Dictionary:
		return false
	return Meta.FORTRESSES.has(selected_fort) and int(saved.spawn_index) <= saved.schedule.size() and saved.wave_length > 0 and (
		(phase_name == "battle" and saved.draft.is_empty()) or (phase_name == "draft" and saved.draft.size() == 3))

func _restore_live(saved: Dictionary) -> void:
	campaign_rules = saved.get("campaign",{}).duplicate(true)
	world_id = campaign_rules.get("world","")
	run_mode = campaign_rules.get("mode","campaign")
	daily_rules = campaign_rules.get("daily",{}).duplicate()
	seen_enemies = saved.get("seen",{}).duplicate()
	defeated_enemies = saved.get("defeated",{}).duplicate()
	fortress_id = campaign_rules.get("fortress","wooden")
	research = campaign_rules.get("research",{}).duplicate()
	boss_families = saved.get("boss_families",{}).duplicate()
	phase = saved.phase
	wave_tick = int(saved.wave_tick)
	wave_length = int(saved.wave_length)
	spawn_index = int(saved.spawn_index)
	enemies = _integer_rows(saved.enemies)
	shots = _integer_rows(saved.shots,true)
	hazards = _integer_rows(saved.hazards,true)
	pending_spawns = _integer_rows(saved.pending_spawns)
	draft.assign(saved.draft)
	queued_power = str(saved.queued_power)
	brace_charges = int(saved.brace_charges)
	wire_charges = int(saved.wire_charges)
	salvage_charges = int(saved.salvage_charges)
	rebate_used = bool(saved.rebate_used)
	brace_at = int(saved.brace_at)
	jam_until = int(saved.jam_until)
	ember_feed_until = int(saved.ember_feed_until)
	first_rank_used = bool(saved.first_rank_used)
	opening_ward = int(saved.opening_ward)
	passive_charges = int(saved.passive_charges)
	passive_at = int(saved.passive_at)
	mount_attacks = int(saved.mount_attacks)
	rerolls = int(saved.rerolls)
	free_rerolls = int(saved.free_rerolls)
