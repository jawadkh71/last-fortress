extends SceneTree

const Combat = preload("res://game/combat/session.gd")
const Data = preload("res://game/combat/catalog.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var amount := 24
	for arg in args:
		if arg.begins_with("count="):
			amount = int(arg.get_slice("=", 1))
	for family in ["cannon", "frost", "idle"]:
		var runs: Array[Dictionary] = []
		for i in range(amount):
			runs.append(play(7400 + i * 331, family))
		print(JSON.stringify(summarize(runs, family)))
		for run in runs:
			if run.time >= 540 and run.time <= 660 and run.boss_kills >= 2:
				print("REFERENCE %s %s" % [family, JSON.stringify(run)])
				break
	quit()

static func pick(sim, family: String) -> String:
	var priority := ["split", "pierce", "wide", "aftershock", "masonry", "brace", "vanguard"] if family == "cannon" else ["deep_freeze", "brittle", "split", "pierce", "masonry", "vanguard", "brace"]
	if sim.hp < sim.max_hp * 0.65 and sim.draft.has("medic"):
		return "medic"
	for candidate in priority:
		if sim.draft.has(candidate):
			return candidate
	return sim.draft[0]

static func spend(sim, family: String) -> void:
	if family == "idle":
		return
	var mounts: Array[Dictionary] = sim.mounts
	if mounts[0].power == 0:
		sim.buy_rank(0, "power", 0)
		return
	if sim.repairs < 3 and sim.hp <= sim.max_hp * 0.57:
		if sim.repair(sim.repairs):
			return
	if mounts.size() < sim.available_slots():
		var recruit := family if mounts.size() in [1, 2] else "archer"
		sim.buy_mount(recruit, mounts.size())
		return
	if mounts.size() == 1:
		return
	var best_slot := 0
	var best_stat := "power"
	var best_score := 0.0
	for slot in range(mounts.size()):
		for stat in ["power", "tempo"]:
			var rank: int = mounts[slot][stat]
			if rank >= Data.rank_cap():
				continue
			var score := (1.21 if stat == "power" else 1.0) * (1.14 if slot == 1 else 1.0) / float(Data.upgrade_cost(mounts[slot], stat))
			if score > best_score:
				best_slot = slot
				best_stat = stat
				best_score = score
	if best_score > 0.0:
		sim.buy_rank(best_slot, best_stat, mounts[best_slot][best_stat])

static func drive(sim, family: String) -> void:
	if sim.phase == "draft":
		sim.choose(pick(sim, family))
	elif sim.phase == "battle" and sim.tick % 15 == 0:
		spend(sim, family)

static func play(seed_id: int, family: String) -> Dictionary:
	var sim := Combat.new()
	sim.start(seed_id, false)
	while sim.phase != "dead" and sim.tick < Data.HZ * 1800:
		drive(sim, family)
		sim.step()
		sim.take_events()
	var report := sim.metrics.duplicate()
	for key in ["upgrade", "recruit", "draft", "boss1", "boss2"]:
		if report[key] >= 0:
			report[key] = snappedf(float(report[key]) / Data.HZ, 0.1)
	report.merge({"ref":seed_id, "wave":sim.wave, "time":snappedf(float(sim.tick) / Data.HZ, 0.1), "kills":sim.kills, "hp":sim.hp, "earned":sim.earned})
	return report

static func summarize(runs: Array[Dictionary], family: String) -> Dictionary:
	var summary := {"family":family, "runs":runs.size(), "boss1_kills":0, "boss2_kills":0}
	for run in runs:
		summary.boss1_kills += int(run.boss_kills >= 1)
		summary.boss2_kills += int(run.boss_kills >= 2)
	for key in ["upgrade", "recruit", "draft", "boss1", "boss2", "time", "wave", "peak"]:
		var values: Array = []
		for run in runs:
			if run[key] >= 0:
				values.append(run[key])
		values.sort()
		if not values.is_empty():
			summary[key] = [values.front(), values[values.size() / 2], values.back()]
	return summary
