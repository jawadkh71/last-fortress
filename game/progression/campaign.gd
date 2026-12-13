extends RefCounted

const Meta = preload("res://game/progression/catalog.gd")
const Combat = preload("res://game/combat/catalog.gd")
const Worlds = preload("res://game/progression/worlds.gd")
const Collection = preload("res://game/progression/collection.gd")

static func empty() -> Dictionary:
	return {"seals":0,"runs":0,"first_granted":false,"research":{},"milestones":{},"best":0,"mastery":{},"legacy_paths":{},
		"legacy_weapons":{},"fortress":"wooden","starter":"archer","last_receipt":{},"offline_units":0,
		"offline_seconds":0,"anchor":0,"rate":0,"offline_revision":0,"claimed_offline":0,"last_offline":{},
		"world":"frontier","world_bests":{},"world_milestones":{},"daily_day":0,"daily_claimed":{},
		"discovered":{},"achievements":{},"career":Collection.career()}

static func migrate(state: Dictionary) -> void:
	if state.has("campaign"):
		var merged := empty()
		merged.merge(state.campaign,true)
		if not state.campaign.has("world_bests"):
			merged.world_bests[Worlds.FRONTIER] = int(merged.best)
		state.campaign = merged
		return
	var c := empty()
	c.best = maxi(0,int(state.get("best",0)))
	var saved: Dictionary = state.get("checkpoint",{})
	for mount in saved.get("mounts",[]):
		if Combat.WEAPONS.has(mount.get("id","")):
			c.legacy_weapons[mount.id] = true
		var path: String = mount.get("evolution","")
		if Combat.EVOLUTIONS.has(path):
			c.legacy_paths[path] = true
	c.seals = _milestone_reward(c,c.best)
	c.world_bests[Worlds.FRONTIER] = int(c.best)
	state.campaign = c
	if not saved.is_empty() and str(state.get("active_id","")).is_empty():
		state.active_id = new_id()

static func new_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

static func owns_weapon(c: Dictionary, id: String) -> bool:
	return Meta.WEAPON_WAVES.has(id) and (c.best >= int(Meta.WEAPON_WAVES[id]) or c.legacy_weapons.has(id))

static func owns_path(c: Dictionary, id: String) -> bool:
	if not Combat.EVOLUTIONS.has(id):
		return false
	if c.legacy_paths.has(id):
		return true
	var family: String = Combat.EVOLUTIONS[id].family
	return owns_weapon(c,family) and (Combat.PATHS[family][0] == id or c.mastery.has(family))

static func owns_fortress(c: Dictionary, id: String) -> bool:
	return Meta.FORTRESSES.has(id) and int(c.best) >= int(Meta.FORTRESSES[id].wave)

static func starters(c: Dictionary) -> Array[String]:
	var list: Array[String] = ["archer"]
	var rank: int = int(c.research.get("starter",0))
	if rank >= 1: list.append("cannon")
	if rank >= 2: list.append("frost")
	if rank >= 3:
		for id in Meta.WEAPON_WAVES:
			if id not in list and owns_weapon(c,id) and (rank == 4 or id in ["lightning","mortar"]):
				list.append(id)
	return list

static func options(c: Dictionary) -> Dictionary:
	var weapons: Array[String] = []
	var paths: Array[String] = []
	for id in Combat.WEAPONS:
		if owns_weapon(c,id): weapons.append(id)
	for id in Combat.EVOLUTIONS:
		if owns_path(c,id): paths.append(id)
	return {"enabled":true,"fortress":c.fortress if owns_fortress(c,c.fortress) else "wooden",
		"starter":c.starter if c.starter in starters(c) else "archer",
		"research":c.research.duplicate(),"weapons":weapons,"paths":paths}

static func world_options(c: Dictionary, world: String, mode: String = "campaign", offer: Dictionary = {}) -> Dictionary:
	if mode not in ["campaign","daily","endless"] or not Worlds.unlocked(c,world):
		return {}
	if mode=="endless" and Worlds.best(c,world)<30:
		return {}
	var selected := options(c)
	if mode=="daily":
		if offer.is_empty() or world!=Worlds.FRONTIER:
			return {}
		selected = options(empty())
		selected.starter = offer.get("starter","archer")
		selected.daily = offer.duplicate()
	selected.world = world
	selected.mode = mode
	return selected

static func research_gate(c: Dictionary, id: String) -> String:
	if not Meta.RESEARCH.has(id): return "Unknown research"
	var rank: int = int(c.research.get(id,0))
	if rank >= 4: return "Fully researched"
	if rank > 0 and int(c.best) < [0,5,10,18][rank]: return "Clear wave %s" % [0,5,10,18][rank]
	if int(c.seals) < Meta.RANK_COSTS[rank]: return "Requires %s Seals" % Meta.RANK_COSTS[rank]
	return ""

static func research(c: Dictionary, id: String, expected_rank: int) -> bool:
	if int(c.research.get(id,0)) != expected_rank or not research_gate(c,id).is_empty():
		return false
	c.seals -= Meta.RANK_COSTS[expected_rank]
	c.research[id] = expected_rank+1
	return true

static func _milestone_reward(c: Dictionary, cleared: int) -> int:
	var value := 0
	for wave in Meta.MILESTONES:
		if cleared >= wave and not c.milestones.has(str(wave)):
			c.milestones[str(wave)] = true
			value += int(Meta.MILESTONES[wave])
	return value

static func wave_reward(cleared: int) -> int:
	return mini(5,cleared) + maxi(0,mini(15,cleared)-5)*2 + maxi(0,mini(30,cleared)-15)*3 + maxi(0,cleared-30)*2

static func finalize(state: Dictionary, run_id: String, report: Dictionary) -> bool:
	if run_id.is_empty() or run_id != str(state.get("active_id","")):
		return false
	var c: Dictionary = state.campaign
	var previous: int = int(c.best)
	var cleared: int = maxi(0,int(report.cleared))
	var bosses: int = maxi(0,int(report.bosses))
	var before := _unlocks(c)
	var receipt := report.duplicate(true)
	receipt.id = run_id
	receipt.mode = str(report.get("mode","campaign"))
	receipt.world = str(report.get("world",""))
	receipt.daily_seals = 0
	receipt.achievement_seals = 0
	receipt.achievements = []
	receipt.new_world = ""
	receipt.wave_seals = 0
	receipt.boss_seals = 0
	receipt.bounty_seals = 0
	receipt.milestone_seals = 0
	receipt.starter_seals = 0
	if receipt.mode=="daily":
		_settle_daily(c,receipt)
	else:
		receipt.starter_seals = Meta.STARTER_GRANT if not c.first_granted and not report.get("retired",false) else 0
		_settle_world(c,receipt,cleared,bosses)
		c.best = maxi(previous,cleared)
		for family in report.get("boss_families",{}):
			if Combat.WEAPONS.has(family): c.mastery[family] = true
		c.runs += 1
		state.best = maxi(int(state.best),cleared)
	if not receipt.world.is_empty():
		Collection.discover(c,report.get("seen",{}),report.get("defeated",{}))
		if receipt.mode!="daily":
			Collection.register(c,report)
		var earned := Collection.award(c)
		receipt.achievements = earned.new
		receipt.achievement_seals = earned.seals
	c.first_granted = c.first_granted or receipt.starter_seals > 0
	receipt.total = receipt.wave_seals + receipt.boss_seals + receipt.bounty_seals + receipt.milestone_seals + receipt.starter_seals + receipt.daily_seals + receipt.achievement_seals
	c.seals += receipt.total
	receipt.unlocked = _unlocks(c).filter(func(id): return not before.has(id))
	c.last_receipt = receipt
	state.checkpoint = {}
	state.active_id = ""
	return true

static func _settle_daily(c: Dictionary, receipt: Dictionary) -> void:
	var day := int(receipt.get("daily_day",-1))
	var key := str(day)
	var challenge := Worlds.daily(day)
	if day < 0 or receipt.get("daily_id","") != challenge.id or not receipt.get("complete",false) or int(receipt.cleared)<int(challenge.goal):
		return
	if c.daily_claimed.has(key):
		return
	c.daily_claimed[key] = true
	c.career.daily += 1
	receipt.daily_seals = challenge.reward

static func _settle_world(c: Dictionary, receipt: Dictionary, cleared: int, bosses: int) -> void:
	var world: String = receipt.world if Worlds.WORLDS.has(receipt.world) else Worlds.FRONTIER
	var first_clear := Worlds.best(c,world)<30 and cleared>=30
	c.world_bests[world] = maxi(Worlds.best(c,world),cleared)
	if first_clear:
		var index := Worlds.ORDER.find(world)
		if index+1 < Worlds.ORDER.size():
			receipt.new_world = Worlds.name_of(Worlds.ORDER[index+1])
	receipt.world_best = Worlds.best(c,world)
	if receipt.mode=="endless":
		receipt.wave_seals = _endless_reward(cleared-30)
		receipt.boss_seals = mini(6,bosses*2)
		return
	receipt.wave_seals = wave_reward(cleared) if receipt.world.is_empty() else wave_reward(mini(cleared,30)) + _endless_reward(cleared-30)
	receipt.boss_seals = bosses*5 if receipt.world.is_empty() else mini(bosses,3)*5 + mini(6,maxi(0,bosses-3)*2)
	receipt.bounty_seals = mini(4,bosses*int(receipt.get("tribute",0)))
	if world==Worlds.FRONTIER:
		receipt.milestone_seals = _milestone_reward(c,cleared)
		return
	for milestone in Meta.MILESTONES:
		var key := "%s/%s" % [world,milestone]
		if cleared>=milestone and not c.world_milestones.has(key):
			c.world_milestones[key] = true
			receipt.milestone_seals += int(Meta.MILESTONES[milestone])

static func _endless_reward(waves: int) -> int:
	return mini(10,maxi(0,waves)) + mini(10,maxi(0,waves-10)/3)

static func _unlocks(c: Dictionary) -> Array[String]:
	var list: Array[String] = []
	for id in Combat.WEAPONS:
		if owns_weapon(c,id): list.append(Combat.WEAPONS[id].name)
	for id in Meta.FORTRESSES:
		if owns_fortress(c,id): list.append(Meta.FORTRESSES[id].name)
	for id in Combat.EVOLUTIONS:
		if owns_path(c,id): list.append(Combat.EVOLUTIONS[id].name)
	return list

static func rate(c: Dictionary) -> int:
	return 0 if not c.first_granted and c.best <= 0 else 1 + int(c.best >= 10) + int(c.best >= 20)

static func heartbeat(c: Dictionary, utc: int) -> void:
	c.anchor = maxi(int(c.anchor),utc)
	c.rate = rate(c)

static func accrue(c: Dictionary, utc: int) -> int:
	var anchor: int = int(c.anchor)
	var frozen_rate: int = clampi(int(c.rate),0,3)
	var seconds: int = clampi(utc-anchor,0,Meta.OFFLINE_CAP) if anchor > 0 else 0
	if frozen_rate > 0 and seconds > 0:
		var before: int = int(c.offline_units)
		c.offline_units = mini(Meta.OFFLINE_CAP*frozen_rate,int(c.offline_units)+seconds*frozen_rate)
		c.offline_seconds = mini(Meta.OFFLINE_CAP,int(c.offline_seconds)+seconds)
		c.offline_revision += int(c.offline_units != before)
	heartbeat(c,utc)
	return seconds

static func offline_available(c: Dictionary) -> int:
	return int(c.offline_units)/Meta.SEAL_UNITS

static func claim_offline(c: Dictionary, expected: int, revision: int) -> bool:
	var available := offline_available(c)
	if available <= 0 or available != expected or int(c.offline_revision) != revision:
		return false
	c.seals += available
	c.offline_units -= available*Meta.SEAL_UNITS
	c.offline_seconds = 0
	c.offline_revision += 1
	c.claimed_offline += 1
	c.last_offline = {"id":c.claimed_offline,"seals":available}
	return true
