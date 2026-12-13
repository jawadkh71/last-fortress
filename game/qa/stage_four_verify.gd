extends SceneTree

const Worlds = preload("res://game/progression/worlds.gd")
const Collection = preload("res://game/progression/collection.gd")
const Campaign = preload("res://game/progression/campaign.gd")
const Combat = preload("res://game/combat/session.gd")
const Data = preload("res://game/combat/catalog.gd")
const Profile = preload("res://game/profile.gd")
const Policy = preload("res://game/qa/stage_two_balance.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	if "--endurance" in OS.get_cmdline_user_args():
		_endurance()
		quit(int(failures>0))
		return
	_validate()
	_persistence()
	_transactions()
	print("STAGE FOUR RESULT %s CHECKS / %s FAILURES" % [checks,failures])
	quit(int(failures>0))

func _endurance() -> void:
	var c := Campaign.empty()
	c.world_bests={"frontier":30,"dunes":30,"frostpeak":30,"emberlands":30,"hollow":30}
	c.best=30
	c.fortress="iron"
	c.research={"damage":3,"tempo":3,"health":4,"recruit":3,"repair":2,"area":2}
	for id in ["frontier","hollow"]:
		var s := Combat.new()
		s.start(46195,true,Campaign.world_options(c,id,"endless"))
		play(s,"artillery",func():return false,74000)
		_check(s.cleared>=31 and s.phase=="dead",id+" endless continues and ends under sustained pressure")
		print("ENDLESS ",JSON.stringify({"world":id,"last_wave":s.wave,"cleared":s.cleared,"alive":s.hp>0,
			"minutes":snappedf(s.tick/(60.0*Data.HZ),.01),"peak":s.metrics.peak}))

func _check(condition: bool, label: String) -> void:
	checks+=1
	if not condition:
		failures+=1
		printerr("FAIL ",label)

func _validate() -> void:
	var seen := {}
	var bosses := {}
	var known_arts := {}
	var achievements := {}
	var totals := {"battles":500,"wave":90,"kills":10000,"bosses":100,"worlds":5,"arms":8,"paths":16,"keeps":6,"daily":14,"endless":90,"seen":30}
	var coverage := {}
	for id in Worlds.ORDER:
		var field := "res://game/assets/%s.jpg" % id
		var ambience := "res://game/assets/audio/%s.wav" % ("frontier_theme" if id=="frontier" else id+"_ambience")
		_check(ResourceLoader.exists(field) and ResourceLoader.exists(ambience) and not known_arts.has(field),id+" original art and audio")
		known_arts[field]=true
		_check(Worlds.WAVES[id].size()==30 and Worlds.WORLDS[id].bosses.size()==3,id+" authored ladder and three boss slots")
		_check(not str(Worlds.WORLDS[id].name).is_empty() and not str(Worlds.WORLDS[id].strap).is_empty(),id+" labels present")
		var foes := {}
		var battle := Combat.new()
		battle.start(771,true,{"world":id})
		for wave in range(1,91):
			battle.wave=wave
			battle._start_wave()
			battle.take_events()
			var wave_bosses := 0
			for item in battle.schedule:
				var actor: String = item.id
				seen[actor]=true
				foes[actor]=true
				if Data.is_boss(actor):
					bosses[actor]=true
					wave_bosses+=1
				_check(Data.ENEMIES.has(actor) and int(item.lane) in range(8) and item.at>0,"valid wave actor "+id+"/"+str(wave)+"/"+actor)
			_check(wave_bosses==int(wave%10==0) and battle.schedule.size()<=45,id+" boss pacing and cap "+str(wave))
		coverage[id]=foes.keys()
	for id in Data.ENEMIES:
		_check(seen.has(id) and Collection.FIELD_NOTES.has(id) and Collection.FIELD_NOTES[id].size()==2 and not Data.ENEMIES[id].name.is_empty(),id+" reachable and documented")
		var image: String = id if Data.is_boss(id) else id+"0"
		_check(ResourceLoader.exists("res://game/assets/figures/"+image+".png"),id+" silhouette present")
	_check(bosses.size()==10,"ten reachable boss archetypes")
	var endgame := Campaign.empty()
	endgame.best=30
	for family in Data.WEAPONS:
		endgame.mastery[family]=true
		_check(Campaign.owns_weapon(endgame,family) and ResourceLoader.exists("res://game/assets/figures/"+family+".png"),family+" reachable with art")
		for path in Data.PATHS[family]:
			_check(Campaign.owns_path(endgame,path) and ResourceLoader.exists("res://game/assets/figures/"+path+".png"),path+" reachable with art")
	var daily_ids := {}
	for day in range(22000,22014):
		var offer := Worlds.daily(day)
		_check(offer.goal in range(5,11) and offer.get("slots",4)>=2 and offer.get("repairs",3)>=0 and offer.get("bounty",100)>0,"valid daily modifiers "+offer.id)
		_check(Data.WEAPONS.has(offer.get("starter","archer")) and not str(offer.copy).is_empty() and offer.reward<=7,"daily starter, text and capped reward")
		_check(not daily_ids.has(offer.id) and Worlds.daily(day)==offer,"distinct daily and deterministic seed")
		daily_ids[offer.id]=true
	_check(Worlds.daily(22014).id==Worlds.daily(22000).id and Worlds.daily(22014).seed!=Worlds.daily(22000).seed,"daily rotation repeats with a new seed")
	for def in Collection.TROPHIES:
		_check(not achievements.has(def[0]) and int(def[4])<=int(totals.get(def[3],0)) and not str(def[2]).is_empty(),"attainable achievement "+def[0])
		achievements[def[0]]=true
	_check(achievements.size()>=25,"minimum achievement count")
	var file := FileAccess.open("res://work/stage4-coverage.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"world_enemies":coverage,"weapons":Data.WEAPONS.keys(),"evolutions":Data.EVOLUTIONS.keys(),"bosses":bosses.keys()},"  "))

func _persistence() -> void:
	var state := {"campaign":{"best":30,"seals":44,"research":{"health":1}}}
	Campaign.migrate(state)
	_check(Worlds.best(state.campaign,"frontier")==30 and Worlds.unlocked(state.campaign,"dunes") and not Worlds.unlocked(state.campaign,"frostpeak"),"migrate only verified Frontier clear")
	_check(state.campaign.seals==44 and state.campaign.research.health==1,"migrate stage three currencies and research")
	var options := Campaign.world_options(state.campaign,"dunes")
	var old := Combat.new()
	old.start(388,true,Campaign.options(state.campaign))
	for i in range(310): old.step()
	var v3 := old.checkpoint()
	v3.version = 3
	v3.erase("seen")
	v3.erase("defeated")
	var adopted := Combat.new()
	_check(adopted.restore(JSON.parse_string(JSON.stringify(v3))) and adopted.tick==old.tick and adopted.world_id=="","mid-battle v3 restores before new world rules apply")
	var s := Combat.new()
	s.start(148,true,options)
	for i in range(425): s.step()
	var live := Combat.new()
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(s.checkpoint(),"",true,true))
	_check(live.restore(snapshot) and live.world_id=="dunes" and s.seen_enemies==live.seen_enemies,"v4 preserves world and encounter records")
	for i in range(400):
		s.step()
		live.step()
	_check(JSON.parse_string(JSON.stringify(s.checkpoint()))==JSON.parse_string(JSON.stringify(live.checkpoint())),"world and live combat determinism")

func _transactions() -> void:
	var c := Campaign.empty()
	var state := {"campaign":c,"active_id":"","checkpoint":{},"best":0}
	_check(Campaign.world_options(c,"dunes").is_empty() and Campaign.world_options(c,"frontier","endless").is_empty(),"locked worlds and endless rejected at simulation entry")
	for i in range(Worlds.ORDER.size()):
		var id: String = Worlds.ORDER[i]
		_check(Worlds.unlocked(c,id),"campaign sequential access "+id)
		_record(state,id+"early",{"world":id,"cleared":29,"bosses":2})
		if i+1<Worlds.ORDER.size(): _check(not Worlds.unlocked(c,Worlds.ORDER[i+1]),"wave 29 does not unlock next")
		_record(state,id+"clear",{"world":id,"cleared":30,"bosses":3})
		_check(Worlds.best(c,id)==30 and not Campaign.world_options(c,id,"endless").is_empty(),"personal best and Endless after clear")
		_check(int(c.last_receipt.milestone_seals)==12,"previous world milestones never duplicate")
		if i+1<Worlds.ORDER.size(): _check(Worlds.unlocked(c,Worlds.ORDER[i+1]),"wave 30 unlocks next")
	_check(Collection.progress(c,"worlds")==5 and c.achievements.has("hollow"),"five clear achievements awarded")
	var daily := Worlds.daily(22001)
	var run := {"mode":"daily","world":"frontier","daily_day":daily.day,"daily_id":daily.id,"complete":true,"cleared":daily.goal,"bosses":1}
	_record(state,"daily-1",run)
	_check(c.last_receipt.daily_seals==daily.reward and c.last_receipt.wave_seals==0 and c.best==30,"daily payout does not award standard battle progress")
	_check(not Campaign.finalize(state,"daily-1",run),"cannot refinalize cleared run ID")
	_record(state,"daily-practice",run)
	_check(c.last_receipt.total==0 and c.career.daily==1,"seeded practice never pays the same daily reward twice")
	run.daily_day=22002
	run.daily_id=Worlds.daily(22002).id
	run.cleared=0
	_record(state,"daily-failed",run)
	_check(c.last_receipt.total==0,"daily completion stamp cannot reward an incomplete objective")
	c.daily_day=22002
	_check(Worlds.offered_day(c,22001*86400)==22002 and Worlds.offered_day(c,22003*86400)==22003,"backward clock and UTC day rollover")
	var endurance := Combat.new()
	endurance.start(807,true,Campaign.world_options(c,"hollow","endless"))
	_check(endurance.wave==31 and endurance.mounts.size()==4 and endurance.hp>300,"endless is playable from a prepared loadout")
	_record(state,"endless-clear",{"mode":"endless","world":"hollow","cleared":36,"bosses":0,"seen":{"siege":true},"defeated":{"stealth":true}})
	_check(c.last_receipt.wave_seals==6 and c.last_receipt.milestone_seals==0,"endless only credits real waves beyond thirty")
	_check(c.discovered.siege==1 and c.discovered.stealth==2 and c.achievements.has("endless"),"discovery levels and endless trophy recorded")

func _record(state: Dictionary,id: String,data: Dictionary) -> void:
	state.active_id=id
	_check(Campaign.finalize(state,id,data),"commit "+id)

static func play(sim, style: String, stop: Callable, budget_ticks: int = 45000) -> void:
	while sim.phase not in ["dead","complete"] and sim.tick<budget_ticks and not stop.call():
		drive(sim,style)
		sim.step()
		sim.take_events()

static func drive(sim,style: String) -> void:
	if sim.phase!="draft" and sim.tick%15!=0:
		return
	var action := Policy.decide(sim,style)
	if not action.is_empty() and action[0]=="evolve" and not sim.evolution_unlocked(action[2]):
		action[2] = Data.PATHS[sim.mounts[action[1]].id][0]
	Policy.apply(sim,action)
