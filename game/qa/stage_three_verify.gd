extends SceneTree

const Campaign = preload("res://game/progression/campaign.gd")
const Meta = preload("res://game/progression/catalog.gd")
const Data = preload("res://game/combat/catalog.gd")
const Combat = preload("res://game/combat/session.gd")
const Profile = preload("res://game/profile.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	_economy()
	_offline()
	_fortresses()
	_research()
	_checkpoints()
	_saves()
	print("STAGE THREE RESULT %s CHECKS / %s FAILURES" % [checks,failures])
	quit(int(failures>0))

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)

func _state() -> Dictionary:
	return {"campaign":Campaign.empty(),"active_id":"run-01","checkpoint":{},"best":0}

func _record(state: Dictionary, wave: int, bosses: int = 0, retired: bool = false, families: Dictionary = {}) -> bool:
	return Campaign.finalize(state,state.active_id,{"cleared":wave,"bosses":bosses,"retired":retired,"boss_families":families})

func _economy() -> void:
	var state := _state()
	var c: Dictionary = state.campaign
	_check(Campaign.options(c).weapons.size()==3 and Campaign.options(c).paths.size()==3,"new armory shows basic weapons and three paths")
	_check(not Campaign.finalize(state,"stale",{"cleared":5,"bosses":1}),"reject unrelated receipt")
	_check(_record(state,0,0,true) and c.seals==0 and not c.first_granted,"retiring cannot collect or consume first defeat bonus")
	state.active_id = "ruin-02"
	_check(_record(state,0) and c.seals==8 and c.last_receipt.starter_seals==8,"first defeat funds first research even at zero waves")
	_check(not Campaign.finalize(state,"ruin-02",c.last_receipt) and c.seals==8,"duplicate run receipt rejected")
	_check(Campaign.research(c,"capital",0) and c.seals==0 and c.research.capital==1,"first purchase balanced")
	_check(not Campaign.research(c,"capital",0) and not Campaign.research(c,"health",0) and c.seals==0,"stale and unaffordable rank rejected")
	state.active_id = "run-03"
	_check(_record(state,5) and c.seals==8 and c.last_receipt.total==8 and c.last_receipt.starter_seals==0,"wave five grants milestone once")
	_check(Campaign.owns_fortress(c,"iron") and Campaign.owns_weapon(c,"lightning") and not Campaign.owns_weapon(c,"mortar"),"wave five unlocks only expected changes")
	state.active_id = "run-04"
	_check(_record(state,5) and c.last_receipt.milestone_seals==0 and c.last_receipt.total==5,"replayed wave five pays recurring part once")
	state.active_id = "run-05"
	_check(_record(state,10,1,false,{"archer":true,"frost":true}) and c.last_receipt.wave_seals==15 and c.last_receipt.boss_seals==5 and c.last_receipt.milestone_seals==6,
		"wave and boss amounts and second milestone accounted")
	_check(Campaign.owns_path(c,"marksman") and Campaign.owns_path(c,"shatter_crystal") and not Campaign.owns_path(c,"cluster"),"boss equips mastery on mounted families only")
	for id in Meta.WEAPON_WAVES:
		var threshold: int = Meta.WEAPON_WAVES[id]
		c.best = threshold-1
		_check(not Campaign.owns_weapon(c,id),id+" locked below threshold")
		c.best = threshold
		_check(Campaign.owns_weapon(c,id) and Campaign.owns_path(c,Data.PATHS[id][0]),id+" unlocks at threshold with first path")
		if not c.mastery.has(id):
			_check(not Campaign.owns_path(c,Data.PATHS[id][1]),id+" second path mastery gate")
	_check(Campaign.wave_reward(30)==70 and Campaign.wave_reward(31)==72,"endless currency tapers")

func _offline() -> void:
	var c := Campaign.empty()
	Campaign.heartbeat(c,9000)
	_check(Campaign.accrue(c,16200)==7200 and Campaign.offline_available(c)==0,"fresh profile does not earn offline")
	c.runs = 1
	c.first_granted = true
	Campaign.heartbeat(c,16200)
	_check(Campaign.accrue(c,16200)==0 and not Campaign.claim_offline(c,0,0),"zero interval and zero claim")
	_check(Campaign.accrue(c,16190)==0 and c.anchor==16200,"clock reversal keeps prior high anchor")
	_check(Campaign.accrue(c,23400)==7200 and Campaign.offline_available(c)==1,"ordinary two-hour accrual")
	var stamp: int = c.offline_revision
	_check(Campaign.claim_offline(c,1,stamp) and c.seals==1,"first offline claim pays once")
	_check(not Campaign.claim_offline(c,1,stamp) and c.seals==1,"duplicate offline claim rejected")
	Campaign.accrue(c,30600)
	_check(Campaign.offline_available(c)==1 and not Campaign.claim_offline(c,1,stamp),"old claim cannot spend a later batch with same amount")
	_check(Campaign.accrue(c,101000)==Meta.OFFLINE_CAP and Campaign.offline_available(c)==4,"baseline pending balance caps at four seals")
	var strong := Campaign.empty()
	strong.best = 20
	Campaign.heartbeat(strong,12300)
	Campaign.accrue(strong,100000)
	_check(Campaign.offline_available(strong)==12 and strong.offline_seconds==28800,"verified wave twenty caps at twelve seals")
	Campaign.heartbeat(strong,100500)
	Campaign.accrue(strong,100499)
	_check(Campaign.offline_available(strong)==12,"heartbeat and backward time preserve pending rewards")
	_check(Campaign.claim_offline(strong,12,strong.offline_revision) and strong.offline_units==0 and strong.claimed_offline==1,"capped receipt saved exactly once")
	var frozen := Campaign.empty()
	frozen.first_granted = true
	Campaign.heartbeat(frozen,1000)
	frozen.best = 25
	Campaign.accrue(frozen,8200)
	_check(Campaign.offline_available(frozen)==1 and frozen.rate==3,"new rate applies prospectively")

func _new_battle(keep: String = "wooden", ranks: Dictionary = {}, best: int = 30) -> RefCounted:
	var c := Campaign.empty()
	c.best = best
	c.fortress = keep
	c.research = ranks
	var s := Combat.new()
	s.start(384,true,Campaign.options(c))
	return s

func _fortresses() -> void:
	var forts: Array[String] = []
	for id in Meta.FORTRESSES:
		var f: Dictionary = Meta.FORTRESSES[id]
		var c := Campaign.empty()
		c.best = f.wave-1
		_check(not Campaign.owns_fortress(c,id),id+" locked before verified threshold")
		c.best = f.wave
		_check(Campaign.owns_fortress(c,id),id+" usable at verified threshold")
		var battle = _new_battle(id)
		_check(battle.max_hp==f.hp and battle.hp==f.hp and battle.fortress_id==id,id+" uses correct starting HP")
		_check(not forts.has(f.art) and ResourceLoader.exists("res://game/assets/figures/"+f.art+".png"),id+" has its own original art")
		forts.append(f.art)
	var wood = _new_battle()
	var iron = _new_battle("iron")
	var frost = _new_battle("frost_keep")
	var storm = _new_battle("storm")
	var ember = _new_battle("ember")
	var arcane = _new_battle("arcane")
	_check(wood.repair_price()==29 and iron.repair_price()==34,"Wooden repair discount exists only on Wooden")
	wood.gold=300
	wood.hp-=100
	_check(wood.repair(0) and wood.gold==271 and wood.repair_price()==54,"Wooden first repair capped")
	for i in range(4):
		iron._hurt_fortress(12,"infantry",1)
		var due := 335-(i+1)*12+mini(i+1,3)*3
		_check(iron.hp==due,"Iron blocks light hit "+str(i+1))
	iron._start_wave()
	iron._hurt_fortress(24,"armor",0)
	_check(iron.passive_charges==3,"Iron heavy hits do not spend charges")
	for i in range(7):
		frost._spawn("infantry",1,0)
		_check((frost.enemies[-1].slow>0)==(i<6),"Frost limits arrival slow "+str(i+1))
	for lane in [0,1,2]:
		storm._spawn("armor",lane,0,220)
	storm.mount_attacks = 15
	storm._storm_strike()
	var affected: Array = storm.enemies.filter(func(e):return e.hp<e.max)
	_check(affected.size()==2 and storm.passive_at==109,"Storm strike hits two and sets cooldown")
	storm.mount_attacks = 15
	storm._storm_strike()
	_check(storm.passive_at==109 and storm.mount_attacks==16,"Storm short cooldown enforced")
	ember._hurt_fortress(12,"infantry",1)
	ember._hurt_fortress(12,"infantry",1)
	_check(ember.hazards.size()==1 and ember.passive_at==240,"Ember banked ground fire limited to one every eight seconds")
	arcane.wave = 5
	arcane._draft_power()
	var first: Array = arcane.draft.duplicate()
	_check(arcane.reroll_draft(arcane.draft_rng) and arcane.draft!=first and arcane.gold==0 and arcane.free_rerolls==0,"Arcane grants a free, changed draft once")
	_check(not arcane.reroll_draft(arcane.draft_rng),"Arcane reroll cap")

func _research() -> void:
	var c := Campaign.empty()
	c.seals = 5000
	c.best = 30
	var ranks := {}
	for id in Meta.RESEARCH:
		for rank in range(4):
			_check(Campaign.research(c,id,rank),"upgrade available "+id+str(rank))
		_check(c.research[id]==4 and not Campaign.research(c,id,4),"rank cap "+id)
		ranks[id] = 4
	_check(c.seals==3110 and ranks.size()==15,"sixty nodes cost 1890 Seals")
	var locked := Campaign.empty()
	locked.seals = 100
	Campaign.research(locked,"damage",0)
	_check(Campaign.research_gate(locked,"damage")=="Clear wave 5","research prerequisites shown before funds")
	var base = _new_battle()
	var up = _new_battle("wooden",ranks)
	_check(up.hp==340 and up.gold==12 and up.area_radius(100)==112,"HP, starting gold and radius work")
	_check(up._interval(up.mounts[0])<base._interval(base.mounts[0]) and up.recruit_cost()==48,"cadence and new mount price differ")
	_check(up.rank_price(0,"power")==8,"first rank discount applied")
	up.gold = 50
	_check(up.buy_rank(0,"power",0) and up.rank_price(0,"tempo")==base.rank_price(0,"tempo"),"rank discount consumed on first purchase")
	up.hp = 100
	up.repair(0)
	_check(up.hp==195,"research repair increases restored health")
	up._hurt_fortress(20,"infantry",1)
	_check(up.hp==194 and up.opening_ward==0,"contact protection and opening ward apply")
	_check(up.rerolls==1 and up.reroll_price()==0 and Campaign.starters(c).size()==8,"council and key open usable options")
	up.recruit = "frost"
	up.wave = 6
	base.recruit = "frost"
	base.wave = 6
	_check(up.recruit_offers().size()==base.recruit_offers().size()+1,"trade routes adds a real recruit")
	var under_test = _new_battle("wooden",ranks)
	under_test._spawn("armor",0,0,200)
	base._spawn("armor",0,0,200)
	under_test._fire_weapons()
	base._fire_weapons()
	_check(under_test.shots[0].damage>base.shots[0].damage,"Tempered Steel changes actual projectile damage")
	base._spawn("boss",1,0,210)
	under_test._spawn("boss",1,0,210)
	for sim in [base,under_test]:
		sim.enemies[-1].state="brace"
		sim._damage(sim.enemies[-1],30,"archer")
	_check(under_test.enemies[-1].stagger>base.enemies[-1].stagger,"research speeds boss stagger")
	var receipt_state := _state()
	Campaign.finalize(receipt_state,"run-01",{"cleared":10,"bosses":2,"tribute":4})
	_check(receipt_state.campaign.last_receipt.bounty_seals==4,"Royal Bounty capped at four")

func _checkpoints() -> void:
	var original = _new_battle("ember",{"damage":2,"recruit":1})
	for i in range(265):
		original.step()
	original._spawn("armor",5,-5,211)
	original._launch(0,"archer",original.enemies[-1],119,25)
	original.add_hazard("embers",Vector2(250.25,406.33),135,22,65)
	original.queue_spawn("scout",2,0,840,true)
	var state: Dictionary = JSON.parse_string(JSON.stringify(original.checkpoint(),"",true,true))
	var restored := Combat.new()
	_check(restored.restore(state),"JSON snapshot restores active combat")
	_check(restored.tick==original.tick and restored.enemies.size()==original.enemies.size() and restored.hazards.size()==1 and restored.shots.size()>0,
		"timeline, actors, hazard and projectile survived")
	for i in range(800):
		original.step()
		restored.step()
		original.take_events()
		restored.take_events()
	_check(JSON.parse_string(JSON.stringify(restored.checkpoint()))==JSON.parse_string(JSON.stringify(original.checkpoint())),
		"800 ticks after JSON resume produce the same combat state")
	var draft = _new_battle("arcane")
	draft.wave = 5
	draft._draft_power()
	var resumed = Combat.new()
	_check(resumed.restore(JSON.parse_string(JSON.stringify(draft.checkpoint()))) and resumed.draft==draft.draft,"draft choices survive restart")
	_check(resumed.reroll_draft(resumed.draft_rng) and resumed.choose(resumed.draft[0]) and resumed.wave==6,"resumed draft accepts decision and advances")
	var state_bad: Dictionary = draft.checkpoint()
	state_bad.erase("wave_tick")
	_check(not Combat.new().restore(state_bad),"truncated v3 checkpoint rejected")

func _saves() -> void:
	var filename := "stage-three-save-test-"+str(OS.get_process_id())
	var profile := Profile.new(filename)
	var legacy := Combat.new()
	legacy.start(99)
	legacy.wave = 15
	legacy.mounts.append({"id":"laser","fire":1840,"power":3,"tempo":2,"evolution":"prism"})
	var snapshot := legacy.checkpoint()
	snapshot.version = 2
	profile.state.checkpoint = snapshot
	profile.state.best = 14
	profile.state.music = .22
	profile.state.speed_unlocked = true
	_write(profile.paths[0],1,profile.state)
	profile.load_latest()
	var old: Dictionary = profile.state
	_check(old.campaign.best==14 and old.campaign.seals==9 and old.music==.22 and old.speed_unlocked,"v1 envelope migration preserves accepted progress and settings")
	_check(Campaign.owns_weapon(old.campaign,"laser") and Campaign.owns_path(old.campaign,"prism") and not old.active_id.is_empty(),
		"old mount/evolution and active runway survive")
	var combat := Combat.new()
	_check(combat.restore(old.checkpoint) and combat.wave==15 and combat.mounts[1].evolution=="prism","legacy wave and build restore visibly")
	_check(profile.commit(),"v2 save writes")
	var older_rev: int = profile.state.revision
	profile.state.music = .44
	_check(profile.commit(),"second v2 save writes")
	var staged := profile.state.duplicate(true)
	staged.revision += 1
	staged.campaign.seals += 17
	_write(profile.paths[1],2,staged)
	var recovered := Profile.new(filename)
	recovered.load_latest()
	_check(recovered.state.revision==staged.revision and recovered.state.campaign.seals==26,"newer validated staged transaction wins after interruption")
	_check(recovered.commit(),"stranded stage safely promoted before subsequent transaction")
	_broken(profile.paths[0])
	var backup := Profile.new(filename)
	backup.load_latest()
	_check(backup.recovered and not backup.unreadable and backup.state.revision>older_rev and backup.state.music==.44,"corrupt primary falls back to last validated backup")
	_broken(profile.paths[2])
	var damaged := Profile.new(filename)
	damaged.load_latest()
	_check(damaged.unreadable and not damaged.commit() and FileAccess.get_file_as_string(profile.paths[0])=="invalid","unreadable saves never silently overwritten")
	_check(damaged.allow_confirmed_recovery() and damaged.commit(),"confirmed reset archives invalid files before starting fresh")
	var directory := DirAccess.open("user://")
	for item in directory.get_files():
		if item.begins_with(filename):
			directory.remove(item)

func _write(path: String, schema: int, state: Dictionary) -> void:
	var payload := JSON.stringify(state)
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema":schema,"payload":payload,"checksum":payload.sha256_text()}))

func _broken(path: String) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string("invalid")
