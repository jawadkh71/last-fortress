extends "res://game/qa/stage_five_balance.gd"

func _initialize() -> void:
	var shard := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shard="): shard = int(arg.get_slice("=",1))
	var path := "res://work/stage51-rush-%d.jsonl" % shard
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	for i in range(40):
		var style: String = ["learner","artillery","control","archer_only"][i%4]
		var seed := 7421+(shard*40+i)*191
		var world := Worlds.FRONTIER if i<24 else str(Worlds.ORDER[(shard+i/4)%Worlds.ORDER.size()])
		var goal := 10 if i<24 else 20
		var result := {"seed":seed,"style":style,"world":world,"goal":goal}
		for version in [5,Worlds.RUSH_BALANCE]:
			result[str(version)] = _run_case(seed,world,style,goal,version)
		file.store_line(JSON.stringify(result))
	print("RUSH BALANCE 80 runs, paired shard %d" % shard)
	quit()

func _run_case(seed: int, world: String, style: String, goal: int, version: int) -> Dictionary:
	var c := Campaign.empty()
	if goal>10:
		for id in Worlds.ORDER: c.world_bests[id] = 30
		c.best = 30
		c.fortress = "iron"
		c.research = {"health":1,"damage":2,"area":1,"repair":1}
	var options := Campaign.world_options(c,world)
	options.balance_rules = version
	var sim := Combat.new()
	sim.start(seed,true,options)
	var wave_seven := {"peak":0,"inroad":1000,"total":0,"hp_start":0,"hp_end":0,"max_hp":sim.max_hp}
	while sim.phase not in ["dead","complete"] and sim.tick<22800 and sim.cleared<goal:
		if sim.wave == 7:
			if sim.wave_tick==0:
				wave_seven.total = sim.schedule.size()
				wave_seven.hp_start = sim.hp
			wave_seven.peak = maxi(wave_seven.peak,sim.enemies.size())
			for enemy in sim.enemies: wave_seven.inroad = mini(wave_seven.inroad,enemy.dist)
			wave_seven.hp_end = sim.hp
		if style=="archer_only":
			if sim.phase=="draft":
				sim.choose(Policy.pick(sim,"control"))
			elif sim.tick%24==0:
				var rank: String = "power" if sim.mounts[0].power<=sim.mounts[0].tempo or sim.mounts[0].tempo>=Data.rank_cap() else "tempo"
				sim.buy_rank(0,rank,int(sim.mounts[0][rank]))
		else:
			_decide(sim,style)
		sim.step()
		sim.take_events()
	return {"wave7":wave_seven,"cleared":sim.cleared,"hp":sim.hp,"max_hp":sim.max_hp,"gold_earned":sim.earned,"peak":sim.metrics.peak}
