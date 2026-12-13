extends SceneTree

const Data = preload("res://game/combat/catalog.gd")
const Combat = preload("res://game/combat/session.gd")
const Profile = preload("res://game/profile.gd")
const Balance = preload("res://game/qa/balance.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	_economy()
	_combat()
	_waves()
	_power_rules()
	_persistence()
	_replays()
	_stress()
	print("RESULT %s CHECKS / %s FAILURES" % [checks, failures])
	quit(int(failures > 0))

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL ", message)

func make(seed_id: int = 7400) -> RefCounted:
	var sim := Combat.new()
	sim.start(seed_id, false)
	return sim

func _economy() -> void:
	var sim = make()
	check(sim.available_slots() == 1 and sim.mounts.size() == 1 and sim.mounts[0].id == "archer", "fresh run opens with Archer")
	check(sim.buy_rank(0, "power", 0) == false and sim.gold == 0, "cannot spend unaffordable rank")
	sim.gold = 300
	check(not sim.buy_rank(0, "bad", 0), "unknown stat")
	check(not sim.buy_rank(-1, "power", 0), "invalid mount index")
	check(sim.buy_rank(0, "power", 0) and sim.gold == 276, "validated cost and rank")
	check(not sim.buy_rank(0, "power", 0) and sim.gold == 276, "stale rank ignored")
	check(not sim.buy_mount("frost", 1), "locked socket")
	sim.wave = 3
	check(sim.available_slots() == 2 and not sim.buy_mount("archer", 1), "first recruit requires family")
	check(sim.buy_mount("frost", 1) and sim.gold == 216, "recruit consumes one slot and fee")
	check(not sim.buy_mount("frost", 1) and not sim.buy_mount("cannon", 2), "duplicate and locked recruit")
	sim.wave = 11
	check(sim.available_slots() == 4 and not sim.buy_mount("cannon", 2), "family choice persists")
	check(sim.buy_mount("frost", 2) and sim.buy_mount("archer", 3), "four mounts can be acquired")
	check(not sim.buy_mount("frost", 4), "full mount list remains bounded")
	check(sim.mounts[0].power == 1 and sim.mounts[1].power == 0, "weapon ranks independent")
	check(not sim.repair(0), "repair disabled at full HP")
	sim.hp = 110
	sim.gold = 300
	check(sim.repair(0) and sim.hp == 170 and sim.gold == 266, "first repair clamps and charges")
	check(not sim.repair(0), "duplicated repair command rejected")
	check(sim.repair(1) and sim.repair(2) and not sim.repair(3), "three repair charges")
	check(sim.hp == sim.max_hp - 10 and sim.gold == 133, "repair totals match")

func _combat() -> void:
	var s = make()
	s._spawn("armor", 0, 0)
	var armored: Dictionary = s.enemies[0]
	s._damage(armored, 20, "archer")
	check(armored.hp == 101, "armor correctly reduces physical damage")
	s._damage(armored, 20, "frost")
	check(armored.hp == 81, "Frost bypasses physical armor")
	s._damage(armored, 2, "archer")
	check(armored.hp == 80, "armor floor")
	s._damage(armored, 900, "cannon")
	s._damage(armored, 900, "cannon")
	check(s.gold == 13 and s.kills == 1 and s.earned == 13, "single reward after overlapping projectiles")
	var q = make()
	q._spawn("infantry", 1, 0)
	q._spawn("infantry", 1, 0)
	q._spawn("scout", 1, 0)
	for enemy in q.enemies:
		enemy.dist = 600
	var archer: Array = q._targets("archer")
	check(archer[0].id == "scout" and archer[1].uid == 1, "scout priority and stable target ties")
	for i in range(3):
		q._chill(q.enemies[0])
	check(q.enemies[0].frozen > q.tick and q.enemies[0].frost == 0, "three hits cause bounded freeze")
	var old: int = q.enemies[0].frozen
	q._chill(q.enemies[0])
	check(q.enemies[0].frozen == old, "freeze does not infinitely refresh")
	q.wave = 10
	q._spawn("boss", 1, 0)
	var boss: Dictionary = q.enemies.back()
	boss.dist = 570
	var summons: Array[int] = []
	check(q._boss_step(boss, summons) and boss.state == "brace", "boss enters telegraph before damage")
	check(q.hp == q.max_hp and boss.wind - q.tick == 84, "boss telegraph lasts 2.8 simulation seconds")
	q._damage(boss, 200, "archer")
	check(q._boss_step(boss, summons) and boss.state == "recover" and q.metrics.stagger == 1, "boss stagger prevents charge")
	boss.state = "brace"
	boss.stagger = 0
	boss.wind = q.tick
	check(q._boss_step(boss, summons) and q.hp == q.max_hp - 52, "uninterrupted charge is survivable")

func _waves() -> void:
	var s = make()
	while s.wave < 5 or s.phase == "battle" and s.tick < 3000:
		Balance.drive(s, "cannon")
		s.step()
		s.take_events()
	check(s.wave == 5 and s.phase == "draft" and s.cleared == 5, "first draft at fifth cleared wave")
	check(s.draft.size() == 3 and s.draft[0] != s.draft[1] and s.draft[1] != s.draft[2] and s.draft[0] != s.draft[2], "three unique power choices")
	var time: int = s.tick
	s.step()
	check(s.tick == time, "draft pauses tick clock")
	check(not s.choose("deep_freeze"), "cannot draft a power from another family")
	var id: String = s.draft[0]
	check(s.choose(id) and s.wave == 6 and s.history.size() == 1, "draft commits once and advances")
	check(not s.choose(id), "stale draft ignored")
	var capped = make()
	for key in Data.POWERS:
		if Data.POWERS[key].cap > 0:
			capped.powers[key] = Data.POWERS[key].cap
	capped._draft_power()
	check(capped.draft.size() == 3 and Data.TEMPORARY.all(func(key: String) -> bool: return key in capped.draft), "repeatable temporary choices cover cap exhaustion")

func _power_rules() -> void:
	var s = make()
	s.powers.split = 1
	s.powers.pierce = 1
	s._spawn("infantry", 0, 0)
	s._spawn("infantry", 0, 0)
	s.enemies[0].dist = 600
	s.enemies[1].dist = 730
	s._fire_weapons()
	check(s.shots.size() == 2 and s.shots[0].target != s.shots[1].target, "Split Shot hits a second target")
	s.tick = s.shots[0].impact
	s._impact_shots()
	check(s.enemies[0].hp < Data.ENEMIES.infantry.health and s.enemies[1].hp < Data.ENEMIES.infantry.health, "Piercing Arrows follows the primary arrow")
	var blast = make()
	blast.powers.wide = 1
	blast.powers.aftershock = 1
	blast._spawn("armor", 0, 0)
	blast.enemies[0].dist = 700
	var at := Combat.point(blast.enemies[0]) + Vector2(85, 0)
	blast.shots.append({"id":"cannon","pos":at,"damage":37,"echo":false,"impact":0})
	blast._impact_shots()
	check(blast.enemies[0].hp < Data.ENEMIES.armor.health, "Wide Blast reaches beyond default radius")
	check(blast.shots.size() == 1 and blast.shots[0].echo and blast.shots[0].impact == 12, "Aftershock schedules one weaker burst")
	blast.tick = 12
	blast._impact_shots()
	check(blast.shots.is_empty(), "Aftershock never recursively spawns")
	var ice = make()
	ice._spawn("infantry", 0, 0)
	ice.powers.deep_freeze = 1
	ice.powers.brittle = 1
	var target: Dictionary = ice.enemies[0]
	for i in range(3):
		ice._chill(target)
	check(target.frozen >= 50, "Deep Freeze lengthens the freeze duration")
	ice._damage(target, 20, "frost")
	check(target.hp == 19, "Brittle Ice increases damage against frozen enemies")
	var fort = make()
	fort.phase = "draft"
	fort.draft.append("masonry")
	fort.choose("masonry")
	check(fort.hp == 336 and fort.max_hp == 336, "Iron Masonry increases cap and current health")
	fort.hp = 150
	fort.phase = "draft"
	fort.draft.append("medic")
	fort.choose("medic")
	check(fort.hp == 223, "Field Medic restores capped health")
	fort.powers.salvage = 1
	fort._start_wave()
	for i in range(7):
		fort._spawn("swarm", 0, 0)
		fort._damage(fort.enemies.back(), 1000, "cannon")
	check(fort.gold == 40 and fort.salvage_charges == 0, "Salvage applies to the first six kills")
	fort.queued_power = "vanguard"
	fort._start_wave()
	check(fort._interval(fort.mounts[0]) < Data.WEAPONS.archer.interval, "Vanguard Volley accelerates opening fire")
	fort.wave_tick = 241
	check(fort._interval(fort.mounts[0]) == Data.WEAPONS.archer.interval, "Vanguard Volley expires")
	fort.queued_power = "brace"
	fort._start_wave()
	var prior: int = fort.hp
	for i in range(4):
		fort._hurt_fortress(10, "scout", 0)
	check(prior - fort.hp == 28 and fort.brace_charges == 0, "Gate Brace covers three hits")
	fort.queued_power = "tripwire"
	fort._start_wave()
	for i in range(7):
		fort._spawn("scout", 0, 0)
	check(fort.enemies[fort.enemies.size() - 2].slow > fort.tick and fort.enemies.back().slow == 0, "Tripwire covers six entrants")

func _persistence() -> void:
	var store := Profile.new("last-fortress-verification-%s" % OS.get_process_id())
	store.state.best = 3
	check(store.commit(), "first atomic save")
	store.state.best = 10
	check(store.commit(), "backup rotation")
	var recovered := Profile.new("last-fortress-verification-%s" % OS.get_process_id())
	recovered.load_latest()
	check(recovered.state.best == 10, "latest profile load")
	var broken := FileAccess.open(store.paths[0], FileAccess.WRITE)
	broken.store_string("{broken}")
	broken.close()
	var fallback := Profile.new("last-fortress-verification-%s" % OS.get_process_id())
	fallback.load_latest()
	check(fallback.recovered and fallback.state.best == 3, "corrupt primary restores backup")
	var save = make()
	save.wave = 8
	save.gold = 110
	save._start_wave()
	save.metrics.recruit = 899
	var active = Combat.new()
	var decoded = JSON.parse_string(JSON.stringify(save.checkpoint()))
	check(active.restore(decoded), "restore valid boundary checkpoint")
	check(active.wave == 8 and active.gold == 110 and active.metrics.recruit == 899, "checkpoint preserves values")
	for i in range(390):
		save.step()
		active.step()
		save.take_events()
		active.take_events()
	check(active.gold == save.gold and active.hp == save.hp and active.kills == save.kills, "checkpoint reproduces wave")
	var malformed := Combat.new()
	check(not malformed.restore({"version":1,"mounts":[{"id":"unknown"}],"schedule":[],"wave":3,"hp":100}), "reject unreadable checkpoint")
	for path in store.paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _replays() -> void:
	for family in ["cannon", "frost"]:
		for seed_id in [7400, 7731, 8062]:
			var a = make(seed_id)
			var b = make(seed_id)
			for frame in range(6500):
				Balance.drive(a, family)
				a.step()
				a.take_events()
				Balance.drive(a, family)
				a.step()
				a.take_events()
				for i in range(2):
					Balance.drive(b, family)
					b.step()
					b.take_events()
			check(a.tick == b.tick and a.gold == b.gold and a.hp == b.hp and a.kills == b.kills and a.history == b.history, "1×/2× seed parity %s %s" % [family, seed_id])
			check(a.metrics.boss2 > 0 and a.metrics.boss_kills >= 2, "both boss encounters through normal rules %s %s" % [family, seed_id])
	var run := Balance.play(7400, "cannon")
	check(run.time >= 540 and run.time <= 660 and run.boss_kills == 2 and not run.cause.is_empty(), "representative full-length run")
	check(run.upgrade >= 10 and run.upgrade <= 25 and run.recruit >= 25 and run.recruit <= 50, "first upgrade and recruit timing")
	check(run.draft >= 50 and run.draft <= 90 and run.boss1 >= 120 and run.boss1 <= 180, "first draft and boss timing")

func _stress() -> void:
	var s = make()
	s.wave = 110
	s._start_wave()
	check(s.schedule.size() < 225, "late schedule remains bounded")
	for i in range(Data.MAX_ENEMIES + 40):
		s._spawn("swarm", i % 8, 0)
	check(s.enemies.size() == Data.MAX_ENEMIES, "live cap")
	for i in range(1600):
		s.step()
		s.take_events()
	check(s.enemies.size() <= Data.MAX_ENEMIES and s.shots.size() <= Combat.MAX_SHOTS, "stress maintains actor caps")
	check(s.phase == "dead", "overflow pressure resolves through defeat")
