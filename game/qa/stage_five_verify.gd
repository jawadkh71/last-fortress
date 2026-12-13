extends "res://game/qa/stage_four_verify.gd"

const Guide = preload("res://game/field_guide.gd")
const Meta = preload("res://game/progression/catalog.gd")
const Soundtrack = preload("res://game/soundtrack.gd")

func _initialize() -> void:
	for world in Worlds.ORDER:
		var music: AudioStreamWAV = load(Soundtrack.path_for(world))
		var landmark: Texture2D = load("res://game/assets/figures/landmark_%s.png" % world)
		_check(music!=null and absf(music.get_length()-12.0)<0.2,world+" bundled twelve-second synthesized loop is present")
		_check(landmark!=null and landmark.get_size()==Vector2(168,168),world+" landmark at export dimensions")
		for wave in [1,3,5,10,14,20,24,30]:
			var proposed := _schedule(world,wave,5)
			_check(proposed==_schedule(world,wave,5) and proposed.size()<=45,world+" reproducible capped wave "+str(wave))
			if wave<=5 or (wave==10 and world==Worlds.FRONTIER):
				_check(proposed==_schedule(world,wave,4),world+" established opening pacing "+str(wave))
			if wave>=14:
				_check(proposed!=_schedule(world,wave,4),world+" authored pressure affects wave "+str(wave))
			_check(_schedule(world,wave,5,"endless")==_schedule(world,wave,4,"endless"),world+" endless balance isolated "+str(wave))
			if world==Worlds.FRONTIER:
				_check(_schedule(world,wave,5,"daily")==_schedule(world,wave,4,"daily"),"Daily balance isolated "+str(wave))
	for cue in ["rank","wave","reward"]:
		_check(ResourceLoader.exists("res://game/assets/audio/stage5/%s.wav" % cue),cue+" is bundled")
	for id in Meta.FORTRESSES:
		_check(ResourceLoader.exists("res://game/assets/figures/%s.png" % Meta.FORTRESSES[id].art),id+" fortress has its original art")
	for id in Data.ENEMIES:
		if not Data.is_boss(id):
			_check(ResourceLoader.exists("res://game/assets/figures/%s1.png" % id),id+" has its second walk pose")
	_guidance()
	_rush_formations()
	_assault_formations()
	print("STAGE FIVE VERIFY %s CHECKS / %s FAILURES" % [checks,failures])
	quit(int(failures>0))

func _schedule(world: String, wave: int, version: int, mode: String = "campaign") -> Array:
	var profile := Campaign.empty()
	for region in Worlds.ORDER: profile.world_bests[region] = 30
	profile.best = 30
	var options := Campaign.world_options(profile,world,mode,Worlds.daily(22000) if mode=="daily" else {})
	options.balance_rules = version
	var sim := Combat.new()
	sim.start(34567,true,options)
	sim.wave = wave
	sim._start_wave()
	return sim.schedule

func _guidance() -> void:
	var fresh := {"campaign":Campaign.empty(),"speed_unlocked":false}
	Guide.migrate(fresh)
	_check(Guide.active(fresh,"start"),"fresh migration offers an introduction")
	var sim := Combat.new()
	sim.start(5180,true,Campaign.world_options(fresh.campaign,Worlds.FRONTIER))
	_check(Guide.battle(fresh,sim,"")=="opening" and Guide.battle(fresh,sim,"pause")=="","opening hint appears only during play")
	sim.gold = 102
	sim.wave = 3
	_check(sim.buy_rank(0,"power",0) and sim.buy_mount("frost",1),"early actions succeed before being taught")
	Guide.infer_battle_actions(fresh,sim)
	_check(not Guide.active(fresh,"upgrade") and not Guide.active(fresh,"mount"),"early actions are recognized without replaying steps")
	Guide.finish(fresh,"boss")
	Guide.migrate(fresh)
	_check(not Guide.active(fresh,"boss"),"dismissal survives migration")
	fresh.guide.enabled = false
	_check(Guide.battle(fresh,sim,"").is_empty() and Guide.headquarters(fresh,"home").is_empty(),"settings suppress guidance in both contexts")
	var legacy := {"campaign":Campaign.empty(),"speed_unlocked":true,"checkpoint":sim.checkpoint(),"battle_speed":2}
	var saved := JSON.stringify(legacy.checkpoint)
	legacy.campaign.research.health = 1
	Guide.migrate(legacy)
	_check(not Guide.active(legacy,"start") and not Guide.active(legacy,"speed") and not Guide.active(legacy,"research_buy"),"upgrading infers familiar controls")
	_check(JSON.stringify(legacy.checkpoint)==saved and not legacy.checkpoint.campaign.has("balance_rules"),"migrating guide leaves existing battle and balance rules intact")

func _rush_formations() -> void:
	for world in Worlds.ORDER:
		for wave in [1,3,5,10,20,30]:
			_check(_schedule(world,wave,5)==_schedule(world,wave,Worlds.RUSH_BALANCE),world+" opener and boss layout preserved at "+str(wave))
		for wave in [6,7,8,9,12,23,29]:
			var rush := _schedule(world,wave,Worlds.RUSH_BALANCE)
			var old := _schedule(world,wave,5)
			var positions := {}
			var reserve := 0
			for row in rush:
				if row.at<=43: positions[row.lane] = true
				if row.has("bounty") and row.bounty==2: reserve+=1
			_check(positions.size()>=4 and rush.size()<=54 and rush.size()-old.size()==reserve,world+" multilateral rush and bounded rewards at "+str(wave))
			_check(rush==_schedule(world,wave,Worlds.RUSH_BALANCE),world+" seeded rush at "+str(wave))
		_check(_schedule(world,37,5,"endless")==_schedule(world,37,Worlds.RUSH_BALANCE,"endless"),world+" Endless pacing unchanged")
	_check(_schedule(Worlds.FRONTIER,7,5,"daily")==_schedule(Worlds.FRONTIER,7,Worlds.RUSH_BALANCE,"daily"),"Daily pacing unchanged")
	var wave_seven := _schedule(Worlds.FRONTIER,7,Worlds.RUSH_BALANCE)
	_check(wave_seven.size()==30 and wave_seven.filter(func(row): return row.at<=43).size()==15,"Frontier wave seven launches fifteen of thirty enemies in its opening rush")

func _assault_formations() -> void:
	for world in Worlds.ORDER:
		for wave in [1,5,7,10,11]:
			_check(_schedule(world,wave,Worlds.RUSH_BALANCE)==_schedule(world,wave,Worlds.ASSAULT_BALANCE),world+" preserves early wave "+str(wave))
		for wave in [12,18,20,25,30,40]:
			var rows := _schedule(world,wave,Worlds.ASSAULT_BALANCE)
			var previous := _schedule(world,wave,Worlds.RUSH_BALANCE)
			var bosses := rows.filter(func(row): return Data.is_boss(row.id))
			var late_lanes := {}
			for row in rows:
				if row.at>Data.wave_seconds(wave)*Data.HZ*.6: late_lanes[row.lane] = true
			_check(rows==_schedule(world,wave,Worlds.ASSAULT_BALANCE),world+" seeded assault "+str(wave))
			_check(rows!=previous and rows.size()>=previous.size()-8 and rows.size()<=61 and late_lanes.size()>=2,world+" bounded reserve and distinct late lanes "+str(wave))
			_check(bosses.size()==int(wave%10==0),world+" one boss per milestone "+str(wave))
		_check(_schedule(world,31,6,"endless")==_schedule(world,31,7,"endless"),world+" Endless preparation waves retained")
		_check(_schedule(world,36,6,"endless")!=_schedule(world,36,7,"endless"),world+" Endless adds formations after preparation")
	_check(_schedule(Worlds.FRONTIER,15,6,"daily")==_schedule(Worlds.FRONTIER,15,7,"daily"),"Daily formations remain deterministic across versions")
	var old := Combat.new()
	var current := Combat.new()
	var options := Campaign.world_options(Campaign.empty(),Worlds.FRONTIER)
	options.balance_rules = Worlds.RUSH_BALANCE
	old.start(345,true,options)
	options.balance_rules = Worlds.ASSAULT_BALANCE
	current.start(345,true,options)
	for rank in range(Data.rank_cap()):
		old.mounts[0].power = rank
		current.mounts[0].power = rank
		_check(current.rank_price(0,"power")-old.rank_price(0,"power")==Data.ASSAULT_RANK_COST[rank],"rank fee follows the balance version "+str(rank))
	current.gold = current.rank_price(0,"power")
	_check(current.buy_rank(0,"power",4) and current.gold==0,"rank purchase charges the amount shown on the button")
