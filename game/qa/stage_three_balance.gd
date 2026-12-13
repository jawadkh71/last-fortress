extends SceneTree

const Data = preload("res://game/combat/catalog.gd")
const Combat = preload("res://game/combat/session.gd")
const Campaign = preload("res://game/progression/campaign.gd")
const StageTwo = preload("res://game/qa/stage_two_balance.gd")
const PROFILES := 8
const RUNS_PER_PROFILE := 6
const POLICIES := ["short","learning","strong"]

func _initialize() -> void:
	var matrix := {}
	for policy in POLICIES:
		var cohort: Array[Dictionary] = []
		for slot in range(PROFILES):
			cohort.append(_profile(policy,slot))
		matrix[policy] = _summarize(cohort)
		print("COHORT ",JSON.stringify(matrix[policy]))
	var file := FileAccess.open("res://work/stage3-balance.json",FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(matrix,"  "))
	print("STAGE THREE BALANCE %s COMBAT RUNS" % (POLICIES.size()*PROFILES*RUNS_PER_PROFILE))
	quit()

func _profile(policy: String, slot: int) -> Dictionary:
	var state := {"campaign":Campaign.empty(),"active_id":"","checkpoint":{},"best":0}
	var c: Dictionary = state.campaign
	var row := {"first_defeat_funds_rank":false,"weapon_run":0,"citadel_run":0,"mastery_run":0,"first_purchase":0,
		"rank_count":0,"total":0,"minutes":0.0,"best":0,"late_rate":0.0,"runs":[]}
	for run in range(1,RUNS_PER_PROFILE+1):
		var seed := 7201 + slot*551 + run*37
		var battle := Combat.new()
		battle.start(seed,true,Campaign.options(c))
		while battle.phase != "dead" and battle.tick < 40000:
			if battle.phase=="draft" or battle.tick%15==0:
				_drive(battle,policy,run)
			battle.step()
			battle.take_events()
		state.active_id = str(run)
		Campaign.finalize(state,state.active_id,battle.run_report(battle.phase!="dead"))
		var receipt: Dictionary = c.last_receipt
		var minutes := float(battle.tick)/(Data.HZ*60)
		row.total += receipt.total
		row.minutes += minutes
		if run==RUNS_PER_PROFILE: row.late_rate = receipt.total/maxf(.1,minutes)
		if run==1: row.first_defeat_funds_rank = c.seals>=8
		if row.weapon_run==0 and Campaign.owns_weapon(c,"lightning"): row.weapon_run = run
		if row.citadel_run==0 and Campaign.owns_fortress(c,"frost_keep"): row.citadel_run = run
		if row.mastery_run==0 and Campaign.owns_path(c,"marksman"): row.mastery_run = run
		var ranks: Array[String] = ["health","damage","tempo","capital","repair","area","recruit","ward","armor","stagger","reroll","rebate","starter","tribute","logistics"]
		for id in ranks:
			if Campaign.research(c,id,int(c.research.get(id,0))):
				row.rank_count += 1
				if row.first_purchase==0: row.first_purchase=run
		if Campaign.owns_fortress(c,"iron") and policy!="short": c.fortress="iron"
		if Campaign.owns_fortress(c,"storm") and policy=="strong": c.fortress="storm"
		row.runs.append({"run":run,"best":battle.cleared,"bosses":battle.metrics.boss_kills,"minutes":snappedf(minutes,.01),
			"seals":receipt.total,"unspent":c.seals,"weapon_count":Campaign.options(c).weapons.size()})
	row.best=c.best
	return row

func _drive(battle, policy: String, run: int) -> void:
	if battle.phase=="draft":
		battle.choose(StageTwo.pick(battle,"artillery"))
		return
	if policy=="short":
		if run>=3 and battle.mounts[0].power==0: battle.buy_rank(0,"power",0)
		return
	if policy=="learning" and run==1:
		if battle.mounts[0].power==0: battle.buy_rank(0,"power",0)
		if battle.available_slots()>1: battle.buy_mount("frost",1)
		return
	if policy=="learning" and run<4:
		if battle.mounts[0].power==0: battle.buy_rank(0,"power",0)
		if battle.mounts.size()<battle.available_slots(): battle.buy_mount("cannon",battle.mounts.size())
		if battle.hp<battle.max_hp*.36: battle.repair(battle.repairs)
		if battle.mounts.size()>1: battle.buy_rank(1,"power",battle.mounts[1].power)
		return
	var command := StageTwo.decide(battle,"artillery")
	if not command.is_empty() and command[0]=="evolve" and not battle.evolution_unlocked(command[2]):
		var family: String = battle.mounts[command[1]].id
		var fallback: String = Data.PATHS[family][0]
		command[2] = fallback
	StageTwo.apply(battle,command)

func _summarize(cohort: Array[Dictionary]) -> Dictionary:
	var result := {"profiles":cohort.size(),"runs":cohort.size()*RUNS_PER_PROFILE,"first_defeats_fund_rank":0,
		"weapon_reached":0,"citadel_reached":0,"mastery_reached":0,"aggregate_seals_per_minute":0.0}
	var minutes := 0.0
	var total := 0
	for row in cohort:
		result.first_defeats_fund_rank += int(row.first_defeat_funds_rank)
		result.weapon_reached += int(row.weapon_run>0)
		result.citadel_reached += int(row.citadel_run>0)
		result.mastery_reached += int(row.mastery_run>0)
		minutes += row.minutes
		total += row.total
	result.aggregate_seals_per_minute = snappedf(total/maxf(.1,minutes),.01)
	for key in ["first_purchase","weapon_run","citadel_run","mastery_run","rank_count","late_rate","total","best"]:
		var data: Array = cohort.map(func(row): return row[key]).filter(func(value): return value>0)
		data.sort()
		result[key+"_min_median_max"] = [] if data.is_empty() else [data.front(),data[data.size()/2],data.back()]
	result.representative = cohort[0].runs
	return result
