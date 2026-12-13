extends SceneTree

const Worlds = preload("res://game/progression/worlds.gd")
const Campaign = preload("res://game/progression/campaign.gd")
const Combat = preload("res://game/combat/session.gd")
const Runner = preload("res://game/qa/stage_four_verify.gd")
const Policy = preload("res://game/qa/stage_two_balance.gd")
const Data = preload("res://game/combat/catalog.gd")

func _initialize() -> void:
	var offset := 0
	var pairs := 500
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--offset="): offset = maxi(0,int(arg.get_slice("=",1)))
		if arg.begins_with("--pairs="): pairs = clampi(int(arg.get_slice("=",1)),1,500)
	var file := FileAccess.open("res://work/stage5-balance-%s.jsonl" % offset,FileAccess.WRITE)
	var totals := [0,0]
	var started := Time.get_ticks_msec()
	for i in range(offset,offset+pairs):
		var world: String = Worlds.FRONTIER if i<350 else Worlds.ORDER[(i-350)%Worlds.ORDER.size()]
		var style: String = ["learner","artillery","control","novice"][i%4] if i<350 else ["artillery","control","learner"][i%3]
		var horizon := 10 if i<350 else 20 if i<460 else 30
		var seed := 17077+i*197
		var result := {"seed":seed,"world":world,"style":style,"goal":horizon}
		for stage in [4,5]:
			var sample := _play(seed,world,style,horizon,stage)
			result["stage%s" % stage] = sample
			totals[stage-4] += int(sample.cleared>=horizon)
		if file!=null: file.store_line(JSON.stringify(result))
	print("STAGE 5 BALANCE offset=%s pairs=%s simulations=%s goal clears=%s elapsed_ms=%s" % [offset,pairs,pairs*2,totals,Time.get_ticks_msec()-started])
	quit(0 if file!=null else 1)

func _play(seed: int, world: String, style: String, horizon: int, stage: int) -> Dictionary:
	var c := Campaign.empty()
	if horizon>10:
		for region in Worlds.ORDER: c.world_bests[region] = 30
		c.best = 30
		c.fortress = "iron"
		c.research = {"health":1,"damage":2,"area":1,"repair":1}
	var sim := Combat.new()
	var settings := Campaign.world_options(c,world)
	settings.balance_rules = stage
	sim.start(seed,true,settings)
	var afford_rank := -1
	var afford_mount := -1
	var hp_at_boss := -1
	var limit := 7200 if horizon==10 else 22200 if horizon==20 else 35000
	while sim.phase not in ["dead","complete"] and sim.tick<limit and sim.cleared<horizon:
		if afford_rank<0 and sim.gold>=sim.rank_price(0,"power"): afford_rank=sim.tick
		if afford_mount<0 and sim.available_slots()>1 and sim.gold>=sim.recruit_cost(): afford_mount=sim.tick
		if hp_at_boss<0 and sim.metrics.boss1>=0: hp_at_boss=sim.hp
		_decide(sim,style)
		sim.step()
		sim.take_events()
	return {"cleared":sim.cleared,"wave":sim.wave,"ticks":sim.tick,"hp":sim.hp,"max_hp":sim.max_hp,
		"bosses":sim.metrics.boss_kills,"peak_enemies":sim.metrics.peak,"gold_earned":sim.earned,"cause":sim.metrics.cause,
		"rank_affordable":afford_rank,"mount_affordable":afford_mount,"boss_spawn":sim.metrics.boss1,"hp_at_boss":hp_at_boss,
		"first_upgrade":sim.metrics.upgrade,"first_recruit":sim.metrics.recruit,"first_draft":sim.metrics.draft}

func _decide(sim, style: String) -> void:
	if style in ["artillery","control"]:
		Runner.drive(sim,style)
		return
	if sim.phase=="draft":
		sim.choose(Policy.pick(sim,"control"))
		return
	if sim.tick%24!=0:
		return
	if sim.mounts[0].power==0:
		sim.buy_rank(0,"power",0)
		return
	if style=="novice":
		if sim.tick%240==0 and sim.mounts[0].power<2:
			sim.buy_rank(0,"power",int(sim.mounts[0].power))
		return
	if sim.mounts.size()<sim.available_slots() and sim.buy_mount("frost" if sim.mounts.size()==1 else "cannon",sim.mounts.size()):
		return
	if sim.hp<sim.max_hp*.59 and sim.repair(sim.repairs):
		return
	if sim.mounts.size()>=2:
		sim.buy_rank(1,"power",int(sim.mounts[1].power))
