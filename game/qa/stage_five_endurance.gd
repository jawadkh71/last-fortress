extends "res://game/qa/stage_five_balance.gd"

func _initialize() -> void:
	var shard := 0
	var pairs := 8
	var versions := PackedStringArray(["6","7"])
	var output := "endurance"
	var fresh_control := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shard="): shard = int(arg.get_slice("=",1))
		if arg.begins_with("--pairs="): pairs = int(arg.get_slice("=",1))
		if arg.begins_with("--versions="): versions = arg.get_slice("=",1).split(",",false)
		if arg.begins_with("--tag="): output = arg.get_slice("=",1)
		if arg=="--fresh-control": fresh_control = true
	var file := FileAccess.open("res://work/stage53-%s-%d.jsonl" % [output,shard],FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	var started := Time.get_ticks_msec()
	for i in range(pairs):
		var index := shard*pairs+i
		var mode := "endless" if index%6>=4 else "campaign"
		var world: String = Worlds.FRONTIER if index%4<2 else Worlds.ORDER[(index/4)%Worlds.ORDER.size()]
		var kind: String = ["rank_first","artillery","rank_first","control","rank_first","control"][index%6]
		var veteran := index%6>=2
		if fresh_control:
			mode = "campaign"
			world = Worlds.FRONTIER
			kind = "mixed_first"
			veteran = false
		var seed := 13081+index*337
		var row := {"seed":seed,"mode":mode,"world":world,"style":kind,"research":veteran}
		for version in versions:
			row[version] = _run(seed,world,mode,kind,veteran,int(version))
		file.store_line(JSON.stringify(row))
	print("ENDURANCE BENCHMARK %s configurations × %s rules, %s ms" % [pairs,versions.size(),Time.get_ticks_msec()-started])
	quit()

func _run(seed: int, world: String, mode: String, style: String, veteran: bool, version: int) -> Dictionary:
	var c := Campaign.empty()
	for id in Worlds.ORDER: c.world_bests[id] = 30 if world!=Worlds.FRONTIER or mode=="endless" or veteran else 0
	if veteran:
		c.best = 30
		c.fortress = "iron"
		c.research = {"health":3,"damage":3,"tempo":3,"capital":2,"repair":2,"area":2,"armor":2,"recruit":1}
	var settings := Campaign.world_options(c,world,mode)
	settings.balance_rules = version
	var sim := Combat.new()
	sim.start(seed,true,settings)
	var empty := 0
	var danger := 0
	var active := 0
	var wave_stats := {}
	var horizon := 75 if mode=="endless" else 40
	while sim.phase not in ["dead","complete"] and sim.cleared<horizon and sim.tick<90000:
		var wave := sim.wave
		if sim.phase=="battle" and (mode=="endless" or wave>=11):
			active += 1
			empty += int(sim.enemies.is_empty())
			danger += int(sim.enemies.any(func(enemy): return enemy.dist<480))
		match style:
			"rank_first": _spend_on_ranks(sim)
			"mixed_first": _spend_on_mixed(sim)
			_: Runner.drive(sim,style)
		sim.step()
		sim.take_events()
		if sim.cleared==wave and wave%5==0 and not wave_stats.has(wave):
			var ranks := 0
			for mount in sim.mounts: ranks += int(mount.power)+int(mount.tempo)
			wave_stats[wave] = {"health":sim.hp,"gold":sim.gold,"ranks":ranks,"repairs":sim.repairs}
	return {"cleared":sim.cleared,"hp":sim.hp,"max_hp":sim.max_hp,"bosses":sim.metrics.boss_kills,
		"empty_pct":roundi(100.0*empty/maxi(1,active)),"danger_pct":roundi(100.0*danger/maxi(1,active)),
		"peak_enemies":sim.metrics.peak,"gold_earned":sim.earned,"samples":wave_stats,
		"mount_targets":sim.metrics.get("mount_targeted",0),"mount_hits":sim.metrics.get("mount_hits",0),"mount_jams":sim.metrics.get("mount_jams",0),
		"minutes":snappedf(sim.tick/1800.0,.01),"cause":sim.metrics.cause}

func _spend_on_ranks(sim) -> void:
	if sim.phase=="draft":
		sim.choose(sim.draft[0])
		return
	if sim.tick%15!=0:
		return
	if sim.hp<=sim.max_hp*.60 and sim.repair(sim.repairs):
		return
	if sim.mounts.size()<sim.available_slots() and sim.buy_mount("cannon",sim.mounts.size()):
		return
	var best: Array = []
	var cost := 1000000
	for slot in range(sim.mounts.size()):
		for stat in ["power","tempo"]:
			var rank: int = sim.mounts[slot][stat]
			var price: int = sim.rank_price(slot,stat)
			if rank<Data.rank_cap() and price<cost:
				cost = price
				best = [slot,stat,rank]
	if not best.is_empty(): sim.buy_rank(best[0],best[1],best[2])

func _spend_on_mixed(sim) -> void:
	if sim.phase=="draft":
		sim.choose(Policy.pick(sim,"control"))
		return
	if sim.tick%15!=0:
		return
	var slots: int = sim.mounts.size()
	if slots<sim.available_slots():
		var weapon: String = ["frost","cannon","archer"][slots-1]
		if sim.buy_mount(weapon,slots): return
	_spend_on_ranks(sim)
