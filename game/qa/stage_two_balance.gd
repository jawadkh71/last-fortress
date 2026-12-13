extends SceneTree

const Combat = preload("res://game/combat/session.gd")
const Data = preload("res://game/combat/catalog.gd")
const POLICIES = {
	"precision":{"opening":"frost","third":"laser","fourth":"archer","priority":["marksman","sunbeam","shatter_crystal"]},
	"artillery":{"opening":"cannon","third":"mortar","fourth":"cannon","priority":["bombard","siege_cannon","cluster"]},
	"control":{"opening":"frost","third":"lightning","fourth":"frost","priority":["storm_rod","glacier","shatter_crystal"]},
	"attrition":{"opening":"cannon","third":"poison","fourth":"flame","priority":["corrosion","ember_jet","cluster"]}
}

func _initialize() -> void:
	var count := 40
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("count="):
			count = int(arg.get_slice("=",1))
	var start := Time.get_ticks_msec()
	var runs: Array[Dictionary] = []
	for profile in POLICIES:
		var cohort: Array[Dictionary] = []
		for i in range(count):
			var seed_id := matching_seed(7400 + i * 131, profile)
			var result := simulate(seed_id,profile)
			cohort.append(result)
			runs.append(result)
		print("COHORT ", JSON.stringify(summarize(profile,cohort)))
		print("REPRESENTATIVE ", JSON.stringify(cohort[0]))
	print("BALANCE ", JSON.stringify({"simulations":runs.size(),"wall_seconds":(Time.get_ticks_msec()-start)/1000.0}))
	quit()

static func matching_seed(base: int, profile: String) -> int:
	var plan: Dictionary = POLICIES[profile]
	for label in range(base, base + 70):
		var sim := Combat.new()
		sim.start(label)
		if sim.recruits[0] == plan.third and (profile != "attrition" or sim.recruits[1] == plan.fourth):
			return label
	return base

static func pick(sim, profile: String) -> String:
	if sim.hp <= sim.max_hp * .70 and "medic" in sim.draft:
		return "medic"
	var favorites: Dictionary = {
		"precision":["pierce","duelist","first_strike","wide_lens","pulse","masonry"],
		"artillery":["wide","aftershock","ranging","shrapnel","salvage","masonry"],
		"control":["static_frost","quick_thaw","jump","slow_strike","brittle","deep_freeze"],
		"attrition":["caustic_fire","linger","kindling","toxicity","cracked_plate","salvage"]
	}
	for id in favorites[profile]:
		if id in sim.draft:
			return id
	return sim.draft[0]

static func decide(sim, profile: String) -> Array:
	if sim.phase == "draft":
		return ["power",pick(sim,profile)]
	var plan: Dictionary = POLICIES[profile]
	if sim.mounts[0].power == 0:
		return ["rank",0,"power",0] if sim.gold >= sim.rank_price(0,"power") else []
	if sim.hp <= sim.max_hp * .60 and sim.repairs < sim.repair_limit() and sim.gold >= sim.repair_price():
		return ["repair",sim.repairs]
	var slot_count: int = sim.mounts.size()
	if slot_count < sim.available_slots():
		if sim.gold >= sim.recruit_cost():
			var favorite: String = [plan.opening,plan.third,plan.fourth][slot_count - 1]
			var offers: Array[String] = sim.recruit_offers()
			return ["mount",favorite if favorite in offers else plan.opening,slot_count]
		return []
	if slot_count <= 1:
		return []
	if sim.cleared >= 10:
		var saving_for_evolution := false
		for evolution in plan.priority:
			for i in range(slot_count):
				var mount: Dictionary = sim.mounts[i]
				if mount.id != Data.EVOLUTIONS[evolution].family or not str(mount.get("evolution","")).is_empty():
					continue
				if sim.evolution_reason(i).is_empty():
					return ["evolve",i,evolution]
				if mount.power + mount.tempo >= Data.EVOLUTION_RANKS:
					saving_for_evolution = true
		if saving_for_evolution:
			return []
	var best_score := 0.0
	var choice: Array = []
	for i in range(slot_count):
		var mount: Dictionary = sim.mounts[i]
		for stat in ["power","tempo"]:
			var rank: int = mount[stat]
			var price: int = sim.rank_price(i,stat)
			if rank >= Data.rank_cap() or sim.gold < price:
				continue
			var score := (1.18 if stat == "power" else 1.0) * (1.12 if i == 2 else 1.0) / float(price)
			if score > best_score:
				best_score = score
				choice = ["rank",i,stat,rank]
	return choice

static func apply(sim, command: Array) -> void:
	if command.is_empty():
		return
	match command[0]:
		"power": sim.choose(command[1])
		"mount": sim.buy_mount(command[1],command[2])
		"rank": sim.buy_rank(command[1],command[2],command[3])
		"repair": sim.repair(command[1])
		"evolve": sim.evolve(command[1],command[2])

static func drive(sim, profile: String) -> void:
	if sim.phase == "draft" or sim.tick % 15 == 0:
		apply(sim,decide(sim,profile))

static func simulate(seed_id: int, profile: String) -> Dictionary:
	var sim := Combat.new()
	sim.start(seed_id)
	while sim.phase != "dead" and sim.tick < 30 * 1250:
		drive(sim,profile)
		sim.step()
		sim.take_events()
	var report := sim.metrics.duplicate()
	for key in ["upgrade","recruit","draft","boss1","boss2","first_evolution"]:
		if report.get(key,-1) >= 0:
			report[key] = snappedf(float(report[key])/30,.1)
	report.merge({"wave":sim.wave,"time":snappedf(float(sim.tick)/30,.1),"seed":seed_id,"kills":sim.kills,"gold":sim.gold,
		"earned":sim.earned,"hp":sim.hp,"weapons":sim.mounts.map(func(m: Dictionary): return m.get("evolution",m.id)),
		"damage_by_source":sim.power_by_source.duplicate()})
	return report

static func summarize(id: String, runs: Array[Dictionary]) -> Dictionary:
	var result := {"policy":id,"runs":runs.size(),"first_boss_wins":0,"second_boss_wins":0,"survived_cap":0,"reaction_count":0}
	for run in runs:
		result.first_boss_wins += int(run.boss_kills >= 1)
		result.second_boss_wins += int(run.boss_kills >= 2)
		result.survived_cap += int(run.hp > 0)
		result.reaction_count += int(run.get("lightning_shatter",0)) + int(run.get("combustion",0))
	for key in ["upgrade","recruit","draft","boss1","boss2","first_evolution","time","wave","peak","earned","kills","evolutions","frost_freezes","poison_ticks","burn_ticks"]:
		var values: Array = []
		for record in runs:
			var value: float = record.get(key,-1)
			if value >= 0:
				values.append(value)
		values.sort()
		if not values.is_empty():
			result[key] = [values.front(),values[values.size()/2],values.back()]
	return result
