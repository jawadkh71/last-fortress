extends RefCounted

const Data = preload("res://game/combat/catalog.gd")
const FRONTIER := "frontier"
const RUSH_BALANCE := 6
const ASSAULT_BALANCE := 7
const MOUNT_SIEGE_BALANCE := 8
const ASSAULTS := [
	{"notice":"Siege Column · Gatebreakers fire from range.","point":"shielded","support":"siege","flank":"ranged"},
	{"notice":"Captain's Raid · Captains speed up nearby raiders.","point":"captain","support":"healer","flank":"scout"},
	{"notice":"Burrow Assault · Watch the lanes near your keep.","point":"armor","support":"ranged","flank":"burrower"},
]
const ORDER := ["frontier","dunes","frostpeak","emberlands","hollow"]
const WORLDS := {
	"frontier":{"name":"Emerald Frontier","accent":"9cdb9b","icon":"tree","motes":"pollen",
		"bosses":["boss","queen","commander"],"strap":"Forest trails · regroup between flanks"},
	"dunes":{"name":"Sunscar Dunes","accent":"f2bc83","icon":"sun","motes":"sand",
		"bosses":["colossus","commander","wyrm"],"strap":"Open ridges · watch quick attacks from opposite sides"},
	"frostpeak":{"name":"Frostpeak","accent":"afe6ee","icon":"frost","motes":"snow",
		"bosses":["ice_giant","guardian","ice_giant"],"strap":"Glacial passes · bring damage against Rime Guards"},
	"emberlands":{"name":"Emberlands","accent":"ffac85","icon":"ember","motes":"embers",
		"bosses":["alchemist","titan","titan"],"strap":"Basalt crossings · spread damage across crowded lanes"},
	"hollow":{"name":"Hollow Kingdom","accent":"d6b5ef","icon":"moon","motes":"wisps",
		"bosses":["knight","queen","guardian"],"strap":"Ruined avenues · track cloaked attacks and support units"}
}

# Each row authors a formation, starting count and ordered enemy pack.
# The first five Frontier scenes retain the original tutorial spawn timing.
const WAVES := {
	"frontier":[
		"wedge 5 infantry","fork 6 infantry scout","fork 9 infantry swarm scout","wedge 10 armor infantry swarm","sweep 12 infantry armor swarm scout",
		"sweep 13 scout infantry swarm","fork 14 armor infantry scout","ring 15 swarm swarm infantry","wedge 16 infantry armor shielded","fork 11 infantry swarm scout",
		"fork 19 infantry armor ranged","sweep 20 splitting swarm scout","wedge 20 shielded infantry armor","fork 21 explosive infantry armor","ring 23 flying scout swarm",
		"sweep 23 infantry ranged shielded","fork 24 splitting scout healer","wedge 25 regenerating infantry armor","ring 25 flying explosive ranged","sweep 18 splitting swarm shielded",
		"wedge 28 heavy infantry shielded","fork 28 armor explosive fire_resist","sweep 29 summoner scout armor","ring 29 ranged infantry splitting","fork 30 burrower armor flying",
		"sweep 30 captain swarm infantry","wedge 31 heavy shielded ranged","ring 32 siege scout infantry","fork 32 armor splitting explosive","wedge 23 armor shielded scout"
	],
	"dunes":[
		"fork 7 infantry scout","fork 8 scout scout swarm","wedge 10 infantry armor scout","sweep 11 scout ranged swarm","fork 13 explosive infantry scout",
		"sweep 15 burrower scout infantry","wedge 16 shielded armor scout","fork 17 explosive swarm scout","ring 18 burrower flying infantry","fork 11 scout armor",
		"sweep 20 ranged scout infantry","fork 21 burrower infantry scout","wedge 21 armor shielded ranged","ring 23 flying scout explosive","fork 24 armor scout burrower",
		"wedge 24 siege infantry scout","sweep 25 ranged armor scout","fork 26 explosive scout shielded","ring 27 flying scout burrower","fork 18 shielded scout armor",
		"sweep 28 heavy infantry scout","fork 29 lightning_resist ranged scout","wedge 29 burrower siege infantry","ring 30 explosive flying scout","fork 31 scout shielded burrower",
		"sweep 31 captain scout ranged","wedge 32 heavy armor explosive","fork 33 siege swarm scout","ring 34 ranged flying lightning_resist","fork 23 ranged scout armor"
	],
	"frostpeak":[
		"wedge 7 infantry scout","wedge 9 armor infantry","fork 10 frost_resist infantry swarm","wedge 12 armor frost_resist","sweep 13 ranged infantry frost_resist",
		"fork 14 frost_resist scout armor","wedge 15 shielded armor infantry","sweep 16 healer infantry armor","fork 18 scout frost_resist infantry","wedge 11 scout frost_resist",
		"wedge 20 frost_resist shielded armor","fork 21 explosive scout infantry","wedge 22 armor healer infantry","sweep 23 regenerating frost_resist infantry","fork 24 ranged scout armor",
		"wedge 24 heavy frost_resist infantry","ring 25 flying scout frost_resist","fork 26 frost_resist shielded armor","sweep 27 healer armor infantry","wedge 18 frost_resist armor scout",
		"wedge 29 siege frost_resist infantry","sweep 30 captain scout armor","fork 30 frost_resist heavy scout","ring 31 flying ranged armor","wedge 32 shielded frost_resist infantry",
		"fork 32 frost_resist explosive infantry","sweep 33 regenerating healer armor","wedge 33 frost_resist siege scout","ring 34 frost_resist heavy flying","fork 24 armor frost_resist scout"
	],
	"emberlands":[
		"sweep 7 swarm scout","fork 9 explosive infantry scout","ring 11 swarm fire_resist infantry","sweep 13 splitting infantry swarm","fork 13 explosive swarm armor",
		"ring 15 fire_resist scout swarm","sweep 16 splitting explosive infantry","fork 17 fire_resist armor scout","ring 18 explosive flying infantry","sweep 12 fire_resist swarm infantry",
		"fork 20 explosive ranged infantry","ring 21 splitting swarm armor","sweep 22 fire_resist heavy infantry","fork 23 regenerating scout swarm","ring 24 flying explosive infantry",
		"sweep 25 fire_resist splitting armor","wedge 25 siege fire_resist scout","fork 26 explosive swarm armor","ring 27 splitting flying fire_resist","sweep 19 fire_resist armor explosive",
		"ring 29 splitting lightning_resist swarm","fork 30 fire_resist burrower scout","sweep 31 captain explosive infantry","ring 32 fire_resist swarm armor","fork 32 heavy explosive infantry",
		"sweep 33 siege fire_resist infantry","ring 33 splitting scout flying","fork 34 explosive fire_resist infantry","sweep 35 captain armor fire_resist","ring 25 fire_resist explosive armor"
	],
	"hollow":[
		"fork 7 infantry stealth","sweep 9 burrower scout infantry","ring 11 stealth swarm infantry","fork 12 ranged stealth scout","wedge 13 shielded armor stealth",
		"ring 15 flying scout stealth","sweep 16 healer infantry burrower","fork 17 splitting stealth armor","wedge 19 shielded armor ranged","fork 12 stealth scout infantry",
		"ring 21 lightning_resist stealth flying","sweep 22 summoner scout infantry","wedge 22 heavy shielded armor","fork 23 burrower stealth ranged","ring 24 splitting flying infantry",
		"sweep 25 captain scout armor","fork 26 stealth heavy scout","ring 27 summoner flying scout","wedge 27 siege shielded infantry","fork 19 splitting swarm stealth",
		"sweep 30 healer regenerating infantry","ring 31 stealth flying scout","fork 32 captain explosive scout","wedge 33 heavy siege infantry","sweep 33 lightning_resist healer scout",
		"ring 34 stealth burrower flying","fork 34 shielded armor explosive","sweep 35 summoner splitting scout","wedge 35 siege heavy infantry","ring 25 stealth armor ranged"
	]
}

const DAILY := [
	{"id":"few_masts","name":"Two Towers","copy":"Two mount slots. Start with Archer.","goal":8,"slots":2,"starter":"archer"},
	{"id":"rimelight","name":"Rimelight","copy":"Start with a borrowed Frost Crystal and 25 gold.","goal":7,"starter":"frost","gold":25},
	{"id":"bombard","name":"Heavy Ordnance","copy":"Start with a borrowed Mortar and 18 gold.","goal":8,"starter":"mortar","gold":18},
	{"id":"rush","name":"Bramble Rush","copy":"Extra fast packs enter through flanking lanes.","goal":7,"pressure":4},
	{"id":"no_patch","name":"Hold the Gate","copy":"Repairs are disabled. Start with 45 extra HP.","goal":8,"repairs":0,"hp":45},
	{"id":"sparse","name":"Thin Purses","copy":"Enemy gold bounties are reduced by 20%.","goal":7,"bounty":80},
	{"id":"powder","name":"Gunpowder Dawn","copy":"Start with Cannon. Extra scouts arrive from the far lane.","goal":7,"starter":"cannon","pressure":3},
	{"id":"lightning","name":"Copper Trial","copy":"Start with a borrowed Lightning Rod. Maximum three mounts.","goal":8,"starter":"lightning","slots":3},
	{"id":"first_ram","name":"The Ram at Dawn","copy":"Clear the Briar Ram encounter. Start with 30 gold.","goal":10,"gold":30},
	{"id":"wide_gate","name":"Wide Gate","copy":"Stronger pressure. Start with 65 extra HP.","goal":8,"pressure":3,"hp":65},
	{"id":"acid","name":"Green Smoke","copy":"Start with a borrowed Poison Launcher and 27 gold.","goal":7,"starter":"poison","gold":27},
	{"id":"bright","name":"Prism Watch","copy":"Start with a borrowed Arcane Laser. Maximum two mounts.","goal":8,"starter":"laser","slots":2},
	{"id":"seedfire","name":"Banked Coals","copy":"Start with a borrowed Flamethrower and 65 extra HP.","goal":7,"starter":"flame","hp":65},
	{"id":"triage","name":"Last Repair","copy":"One repair charge and 33 starting gold.","goal":9,"repairs":1,"gold":33}
]

static func best(c: Dictionary, id: String) -> int:
	return int(c.get("world_bests",{}).get(id,0))

static func unlocked(c: Dictionary, id: String) -> bool:
	var index := ORDER.find(id)
	return index == 0 or (index > 0 and best(c,ORDER[index-1]) >= 30)

static func rule(id: String, wave: int) -> PackedStringArray:
	return WAVES[id][posmod(wave-1,30)].split(" ",false)

static func name_of(id: String) -> String:
	return WORLDS.get(id,WORLDS[FRONTIER]).name

static func daily(day: int) -> Dictionary:
	var index := posmod(day,DAILY.size())
	var definition: Dictionary = DAILY[index].duplicate()
	definition.day = day
	definition.seed = posmod((day+70000)*3571+index*18371,1000000000)
	definition.reward = 5 + int(definition.goal >= 9)*2
	return definition

static func offered_day(c: Dictionary, utc: int) -> int:
	return maxi(int(utc/86400),int(c.get("daily_day",0)))

static func schedule(sim) -> void:
	var wave: int = sim.wave
	var id: String = sim.world_id
	var row := rule(id,wave)
	var anchor: int = sim._roll(8)
	var boss := wave%10==0
	var region_depth := ORDER.find(id)
	var production_balance: bool = sim.run_mode=="campaign" and int(sim.campaign_rules.get("balance_rules",4))>=5
	var reinforcement := clampi(region_depth*2-1,0,8) if wave>=14 else region_depth/2 if wave>=6 else 0
	var late_reserve := 0
	if production_balance and not boss:
		late_reserve = int(wave>=14) + int(wave>=22) + int(wave>=24 and region_depth>=3)
	var count := mini(44,int(row[1]) + reinforcement + clampi((wave-31)/5,0,12) + int(sim.daily_rules.get("pressure",0))+late_reserve)
	var window := maxi(120,int(sim.wave_length)-178)
	if boss:
		var chapter := posmod(wave/10-1,3)
		sim._schedule_enemy(WORLDS[id].bosses[chapter],35,anchor)
	var assault := assault_for(sim)
	if not assault.is_empty():
		_schedule_assault(sim,row,anchor,count,assault)
		return
	if has_rush(sim):
		_schedule_rush(sim,row,anchor,count)
		return
	for i in range(count):
		var pack := i/4
		var lane := anchor
		match row[0]:
			"wedge": lane += (pack%3)-1
			"fork": lane += (pack%2)*4 + int(i%4==3)
			"sweep": lane += pack*2
			"ring": lane += pack*3 + int(i%4==3)*3
		var at := 20 + int(float(pack*4)*window/count) + (i%4)*(8 if wave>9 else 12)
		# Later worlds send reserve packs before the lead wave has fully reached the gate.
		if region_depth>=2 and pack>0 and pack%3==0:
			at = maxi(20,at-region_depth*3)
		var role := row[2+(i+wave/3)%(row.size()-2)]
		# Limit support pressure to a few simultaneous threats per wave.
		if role in ["healer","summoner","siege","captain"] and i%5!=0:
			role = "infantry"
		if production_balance and wave>=6:
			if boss and (wave>10 or region_depth>0) and i in [0,1,4]:
				# Send two guards ahead of the first charge and one runner behind it.
				lane = anchor if i<2 else anchor+4
				at = [76,82,153][0 if i==0 else 1 if i==1 else 2]
				role = "shielded" if i==0 else "armor" if i==1 else "scout"
			elif not boss and pack%3==1:
				# A staggered approach leaves room for players to recover between groups.
				at = maxi(23,at-22-mini(10,region_depth*3))
				if i%4==0 and (wave>10 or region_depth>0):
					role = "scout" if wave%2==0 else "armor"
		sim._schedule_enemy(role,at,posmod(lane,8),(sim._roll(7)-3)*12)

static func has_rush(sim) -> bool:
	return sim.run_mode=="campaign" and sim.wave>=6 and sim.wave%10!=0 and int(sim.campaign_rules.get("balance_rules",4))>=RUSH_BALANCE

static func has_assault_balance(sim) -> bool:
	return sim.run_mode in ["campaign","endless"] and int(sim.campaign_rules.get("balance_rules",4))>=ASSAULT_BALANCE

static func has_mount_siege(sim) -> bool:
	if not sim.expanded or sim.run_mode not in ["campaign","endless"]:
		return false
	if sim.campaign_rules.has("mount_siege_from"):
		return sim.wave>=int(sim.campaign_rules.mount_siege_from)
	return not sim.world_id.is_empty() and sim.wave>=Data.MOUNT_SIEGE_WAVE and (
		int(sim.campaign_rules.get("balance_rules",4))>=MOUNT_SIEGE_BALANCE)

static func assault_for(sim) -> Dictionary:
	if not has_assault_balance(sim) or sim.wave<12 or sim.world_id.is_empty():
		return {}
	if sim.run_mode=="endless" and sim.wave<35:
		return {}
	return ASSAULTS[posmod(int(sim.wave)+ORDER.find(sim.world_id),ASSAULTS.size())]

static func _schedule_assault(sim, row: PackedStringArray, anchor: int, base_count: int, formation: Dictionary) -> void:
	var wave: int = sim.wave
	var frontier_break: bool = sim.world_id==FRONTIER and sim.run_mode=="campaign" and wave>=23 and wave<30
	var extra := 8 if wave<25 else 7 if wave<30 else 14
	if frontier_break: extra = 4
	if wave%10==0: extra -= 4
	if sim.run_mode=="endless": extra -= 4
	var count := mini(60,base_count+extra)
	extra = count-base_count
	var group_size := ceili(count/4.0)
	var beats := [18,roundi(sim.wave_length*.18),roundi(sim.wave_length*.40),roundi(sim.wave_length*.66)]
	if sim.run_mode=="campaign" and wave in range(25,30):
		beats[1] = roundi(sim.wave_length*.22)
		beats[3] = roundi(sim.wave_length*.71)
	var lanes := [0,0,4,0,4,4,1,5,7,3]
	var siege_debut := wave==Data.MOUNT_SIEGE_WAVE and has_mount_siege(sim)
	for i in range(count):
		var group := i/group_size
		var member := i%group_size
		var reserve := (i+1)*extra/count > i*extra/count
		var role := row[2+(i+wave/3)%(row.size()-2)]
		if role in ["healer","summoner","siege","captain"] and member!=8:
			role = "infantry"
		if reserve:
			role = "armor" if wave>=18 and not frontier_break and member%3==2 else "scout" if member%2==0 else "swarm"
		if member==0 and (group==0 or (group==2 and not frontier_break)):
			role = formation.point
		elif member==3 and (group==1 or (wave>=20 and group==3 and not frontier_break)):
			role = formation.support
		elif member==5 and group!=0:
			role = formation.flank
		if siege_debut and group==1:
			if member in [0,1]:
				role = "shielded"
			elif member==3:
				role = "siege"
		var lane := posmod(anchor+group*2+lanes[member%lanes.size()],8)
		var at: int = beats[group]+member%8*3+member%2*5
		sim._schedule_enemy(role,at,lane,(sim._roll(7)-3)*12,2 if reserve else -1)

static func _schedule_rush(sim, row: PackedStringArray, anchor: int, base_count: int) -> void:
	var wave: int = sim.wave
	var count := mini(54,base_count+(6 if wave==6 else 16 if wave==7 else 12))
	var first := ceili(count*.50)
	var second := first+floori(count*.29)
	var arrival := [20,roundi(sim.wave_length*.38),roundi(sim.wave_length*.68)]
	var lanes := [0,4,0,4,1,5]
	var extra := count-base_count
	for i in range(count):
		var pulse := 0 if i<first else 1 if i<second else 2
		var member := i if pulse==0 else i-first if pulse==1 else i-second
		var role := row[2+(i+wave/3)%(row.size()-2)]
		if role in ["healer","summoner","siege","captain"] and i%5!=0:
			role = "infantry"
		# Runners fill the gaps in a pack. Most gold remains tied to the original roster.
		var reserve := (i+1)*extra/count > i*extra/count
		if reserve:
			role = "swarm" if member%3!=1 else "scout"
		if wave==7 and pulse==0:
			# Guards open the route for the first crossfire before the flankers arrive.
			if member in [0,1]: role = "shielded"
			elif member in [6,7]: role = "ranged"
			elif reserve: role = "scout"
		var lane := posmod(anchor+pulse*2+lanes[member%lanes.size()],8)
		var at: int = arrival[pulse]+member%6*3+member%2*6
		sim._schedule_enemy(role,at,lane,(sim._roll(7)-3)*12,2 if reserve else -1)
