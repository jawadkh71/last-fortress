extends SceneTree

const Data = preload("res://game/combat/catalog.gd")
const Combat = preload("res://game/combat/session.gd")
const Arsenal = preload("res://game/combat/arsenal.gd")
const Foes = preload("res://game/combat/enemy_rules.gd")
const Policy = preload("res://game/qa/stage_two_balance.gd")
const Profile = preload("res://game/profile.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	_catalog()
	_evolutions()
	_powers()
	_reactions()
	_enemies()
	_bosses()
	_checkpoints_and_parity()
	print("STAGE TWO RESULT %s CHECKS / %s FAILURES" % [checks, failures])
	quit(int(failures > 0))

func check(rule: bool, name: String) -> void:
	checks += 1
	if not rule:
		failures += 1
		printerr("FAIL ", name)

func fixture(at_wave: int = 11) -> RefCounted:
	var s := Combat.new()
	s.start(7400)
	s.wave = at_wave
	s.cleared = at_wave - 1
	s.schedule.clear()
	s.wave_length = 30000
	s.gold = 2500
	s.take_events()
	return s

func _catalog() -> void:
	check(Data.WEAPONS.size() == 8 and Data.EVOLUTIONS.size() == 16, "8 weapons, 16 evolution paths")
	check(Data.ENEMIES.size() - Data.BOSS_MOVES.size() - 1 == 20 and Data.BOSS_MOVES.size() + 1 == 10, "20 regular enemies, 10 bosses")
	check(Data.POWERS.size() == 40, "40 draft powers")
	for id in Data.WEAPONS:
		check(ResourceLoader.exists("res://game/assets/figures/%s.png" % id), "base weapon art " + id)
		check(Data.PATHS[id].size() == 2, "two paths " + id)
	for id in Data.EVOLUTIONS:
		check(ResourceLoader.exists("res://game/assets/figures/%s.png" % id), "evolution art " + id)
	for id in Data.ENEMIES:
		for pose in [""] if Data.is_boss(id) else ["0","1"]:
			check(ResourceLoader.exists("res://game/assets/figures/%s%s.png" % [id,pose]), "enemy sprite " + id + pose)
	var early = fixture(3)
	check(early.recruit_offers() == ["cannon","frost"], "opening recruit remains Cannon/Frost")
	check(not early.buy_mount("laser",1), "reject a family outside the shortlist")
	check(early.buy_mount("frost",1), "normal opening recruitment")
	early.wave = 6
	check(early.recruit_offers().size() == 3 and early.available_slots() == 3, "third slot offers one new family")
	early.wave = 11
	check(early.recruit_offers().size() == 4 and early.available_slots() == 4, "fourth slot offers second new family")

func _evolutions() -> void:
	for id in Data.EVOLUTIONS:
		var data: Dictionary = Data.EVOLUTIONS[id]
		var s = fixture()
		s.mounts[0].id = data.family
		s.mounts[0].power = 2
		s.cleared = 9
		check(not s.evolve(0,id), "first-boss prerequisite " + id)
		s.cleared = 10
		check(not s.evolve(0,id), "rank prerequisite " + id)
		s.mounts[0].tempo = 2
		s.gold = 179
		check(not s.evolve(0,id), "price prerequisite " + id)
		s.gold = 200
		check(s.evolve(0,id) and s.gold == 20 and s.mounts[0].evolution == id, "purchase path " + id)
		s.gold = 1000
		var other: String = Data.PATHS[data.family][1 - Data.PATHS[data.family].find(id)]
		check(not s.evolve(0,other) and s.gold == 1000, "exclusive paths " + id)
		for i in range(9):
			s._spawn("heavy", (i / 3) % 2, (i % 3 - 1) * 18, 280 + i * 28)
			if data.family in ["frost","lightning"]:
				s.enemies.back().frozen = 300
		var saw_effect := false
		var saw_attack := false
		for i in range(120):
			s.step()
			for event in s.take_events():
				if event.type in ["impact","beam","cone"] and event.data.get("id","") == data.family:
					saw_effect = true
				if event.type in ["shot","beam","cone"]:
					saw_attack = true
		check(saw_attack and saw_effect and s.power_by_source.get(data.family,0) > 0, "evolved mount fires and deals damage " + id)
	check(Arsenal.cadence({"evolution":"marksman"},18) > 18 and Arsenal.cadence({},18) == 18, "Marksman cadence differs")

func _powers() -> void:
	for id in Data.POWERS:
		var def: Dictionary = Data.POWERS[id]
		var s = fixture(15)
		s.hp = 125
		for family in def.get("needs",[]):
			s.mounts.append({"id":family,"power":0,"tempo":0,"fire":0})
		if not str(def.family).is_empty() and def.family != "archer":
			check(not s.power_eligible(id), "weapon prerequisite " + id)
			s.mounts.append({"id":def.family,"power":0,"tempo":0,"fire":0})
		check(s.power_eligible(id), "reachable power " + id)
		s.phase = "draft"
		s.draft.append(id)
		check(s.choose(id) and s.history.has(id) and s.phase == "battle", "select draft power " + id)
		if def.cap == 0:
			check(s.active_power == id, "temporary power arms " + id)
		else:
			check(s.powers.get(id,0) == 1, "power tracked " + id)
	var tradeoff = fixture(15)
	tradeoff.powers.close_quarters = 1
	check(not tradeoff.power_eligible("long_watch"), "mutually exclusive range powers")
	tradeoff.powers.erase("close_quarters")
	tradeoff.powers.long_watch = 1
	check(not tradeoff.power_eligible("close_quarters"), "range conflict works in both directions")
	tradeoff.powers.reserve_repair = 1
	tradeoff.repairs = 3
	tradeoff.hp = 50
	check(tradeoff.repair(3) and not tradeoff.repair(4), "reserve repair has a true fourth and final charge")
	tradeoff.powers.rebate = 1
	check(tradeoff.rank_price(0,"power") == 19 and tradeoff.buy_rank(0,"power",0) and tradeoff.rank_price(0,"tempo") == 24, "rebate applies to one rank per wave")
	tradeoff.powers.quartermaster = 1
	check(tradeoff.evolution_price() == 150, "quartermaster reduces evolution price")
	tradeoff.powers.bulwark = 1
	var hp: int = tradeoff.hp
	tradeoff._hurt_fortress(8,"scout",0)
	tradeoff._hurt_fortress(8,"scout",0)
	check(hp - tradeoff.hp == 13, "bulwark has a guard cooldown")

func _reactions() -> void:
	var s = fixture()
	s._spawn("heavy",0,0,460)
	s._spawn("heavy",0,8,455)
	s._spawn("heavy",0,12,450)
	s._spawn("heavy",0,18,449)
	s.powers.static_frost = 1
	s.powers.caustic_fire = 1
	var target: Dictionary = s.enemies[0]
	target.frozen = 100
	var before: int = target.hp
	s._damage(target,29,"lightning")
	check(before - target.hp > 29 and s.metrics.get("lightning_shatter",0) == 1 and target.frozen == 0, "lightning shatter consumes freeze")
	var recipients := 0
	for enemy in s.enemies.slice(1):
		recipients += int(enemy.hp < enemy.max)
	check(recipients == 2, "shatter splash limited to two")
	target.frozen = 110
	s._damage(target,18,"lightning")
	check(s.metrics.get("lightning_shatter",0) == 1, "shatter cooldown cannot retrigger")
	s._poison(target,23,"corrosion")
	var raw_enemy: Dictionary = s.enemies[3]
	before = target.hp
	s._damage(target,23,"archer")
	var armor_damage: int = before - target.hp
	before = raw_enemy.hp
	s._damage(raw_enemy,23,"archer")
	check(armor_damage > before - raw_enemy.hp, "corrosion improves a physical hit")
	s._damage(target,12,"flame")
	s._damage(target,12,"flame")
	check(s.metrics.get("combustion",0) == 1, "fire ignites poison once within cooldown")
	var low = fixture()
	low._spawn("heavy",0,0)
	var actor: Dictionary = low.enemies[0]
	low._poison(actor,20,"plague")
	for i in range(3):
		low._spawn("heavy",0,i*7)
	low._damage(actor,999,"archer")
	check(low.metrics.get("plague_spreads",0) == 2, "plague transfer cap")
	check(not low.enemies[1].get("plague",false), "secondary plague cannot cascade")
	var fire = fixture()
	for id in ["fire_resist","frost_resist","lightning_resist","heavy"]:
		fire._spawn(id,0,0)
	for i in range(3):
		var victim: Dictionary = fire.enemies[i]
		var start: int = victim.hp
		fire._damage(victim,30,["flame","frost","lightning"][i])
		check(start - victim.hp > 0 and start - victim.hp < 30, "resists without immunity " + victim.id)

func _enemies() -> void:
	for id in Data.ENEMIES:
		if Data.is_boss(id):
			continue
		var s = fixture(26)
		s._spawn(id,1,0,700)
		var start: Dictionary = s.enemies[0]
		check(start.hp > 0 and start.uid > 0, "spawned regular " + id)
		s._damage(start,9999,"archer")
		s._damage(start,9999,"archer")
		check(s.kills == 1 and s.earned == Data.ENEMIES[id].gold, "regular bounty awarded once " + id)
	var s = fixture()
	s._spawn("ranged",0,0,560)
	var ranged: Dictionary = s.enemies[0]
	check(Foes.regular_step(s,ranged,"ranged") and ranged.state == "aim" and s.hp == s.max_hp, "slinger warns before firing")
	s.tick = ranged.wind
	Foes.regular_step(s,ranged,"ranged")
	check(s.hp < s.max_hp, "slinger telegraph resolves")
	var pack = fixture(26)
	pack._spawn("splitting",0,0,620)
	pack._damage(pack.enemies[0],1000,"archer")
	check(pack.pending_spawns.size() == 2, "split creates two queued spawns")
	pack.step()
	check(pack.enemies.size() == 2 and not pack.enemies[0].reward, "child spawns cannot farm bounty")
	var shield = fixture()
	shield._spawn("shielded",0,0)
	var defended: Dictionary = shield.enemies[0]
	var hp: int = defended.hp
	shield._damage(defended,18,"archer")
	check(defended.hp >= hp - 2 and defended.guard < 22, "wooden shield absorbs physical strike")
	shield._spawn("stealth",1,0,650)
	var hidden: Dictionary = shield.enemies.back()
	check(hidden.veiled, "stalker starts veiled")
	hidden.dist = 624
	Foes.regular_step(shield,hidden,"stealth")
	check(not hidden.veiled, "stalker has a timed reveal")

func _bosses() -> void:
	for id in ["boss"] + Data.BOSS_ROTATION:
		var s = fixture(20)
		s.mounts[0].fire = 99999
		s._spawn(id,0,0,570)
		var actor: Dictionary = s.enemies[0]
		var warnings := 0
		var dangerous := false
		for i in range(250):
			s.step()
			for event in s.take_events():
				if event.type == "warning" and event.data.get("until",0) > s.tick:
					warnings += 1
				if event.type == "fortress_hit" and warnings == 0:
					dangerous = true
		check(warnings >= 1 and not dangerous, "boss warnings precede danger " + id)
		var bank: int = s.earned
		s._damage(actor,9999,"archer")
		s._damage(actor,9999,"archer")
		check(s.metrics.boss_kills == 1 and s.earned - bank == Data.ENEMIES[id].gold, "boss resolves once " + id)
	var order = fixture(20)
	var seen: Dictionary = {}
	for wave in range(20,110,10):
		order.wave = wave
		order._start_wave()
		for row in order.schedule:
			if Data.is_boss(row.id):
				seen[row.id] = true
	check(seen.size() == 9, "normal endless rotation covers each new boss before repeating")

func _checkpoints_and_parity() -> void:
	var sim = fixture(16)
	sim._start_wave()
	sim.gold = 119
	sim.mounts[0].power = 3
	sim.powers.salvage = 1
	var checkpoint: Dictionary = sim.checkpoint()
	checkpoint.version = 1
	checkpoint.erase("expanded")
	checkpoint.erase("damage")
	var stored := Profile.new("stage-two-fixture-"+str(OS.get_process_id()))
	stored.state.checkpoint = checkpoint
	check(stored.commit(), "write v1-format test checkpoint")
	var before := Profile.new("stage-two-fixture-"+str(OS.get_process_id()))
	before.load_latest()
	var migrated := Combat.new()
	check(migrated.restore(before.state.checkpoint) and migrated.expanded and migrated.gold == 119 and migrated.mounts[0].power == 3, "migrate Stage 1 checkpoint without resetting")
	check(migrated.wave == 16 and migrated.schedule.size() == sim.schedule.size() and migrated.powers.has("salvage"), "preserve queued wave and selected power on migration")
	for path in before.paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var seed_id := Policy.matching_seed(7400,"control")
	var slow := Combat.new()
	var fast := Combat.new()
	slow.start(seed_id)
	fast.start(seed_id)
	for host_frame in range(7200):
		for tick in range(2):
			Policy.drive(slow,"control")
			slow.step()
			slow.take_events()
		# A 2x presentation frame advances two identical authored command ticks.
		for tick in range(2):
			Policy.drive(fast,"control")
			fast.step()
			fast.take_events()
	check(slow.tick == fast.tick and slow.gold == fast.gold and slow.hp == fast.hp and slow.kills == fast.kills
		and slow.power_by_source == fast.power_by_source and slow.history == fast.history, "expanded same-tick 1x/2x replay parity")
	check(slow.metrics.boss_kills >= 1 and slow.metrics.get("evolutions",0) >= 1, "normal expanded run reaches boss and evolution")
