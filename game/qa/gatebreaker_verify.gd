extends "res://game/qa/stage_five_verify.gd"

static func encounter(wave: int = Data.MOUNT_SIEGE_WAVE):
	var options := Campaign.world_options(Campaign.empty(),Worlds.FRONTIER)
	options.balance_rules = Worlds.MOUNT_SIEGE_BALANCE
	var sim := Combat.new()
	sim.start(4812,true,options)
	sim.wave = wave
	sim.cleared = wave-1
	sim._start_wave()
	sim.schedule.clear()
	sim.wave_length = 900
	sim.gold = 500
	assert(sim.buy_mount("cannon",1))
	assert(sim.buy_mount("frost",2))
	assert(sim.buy_mount("archer",3))
	for mount in sim.mounts:
		mount.fire = sim.tick+900
	sim.take_events()
	return sim

func _initialize() -> void:
	_formations()
	_siege()
	_interrupted()
	print("GATEBREAKER VERIFY %s CHECKS / %s FAILURES" % [checks,failures])
	quit(int(failures>0))

func _formations() -> void:
	for world in Worlds.ORDER:
		for wave in [1,7,10,11]:
			_check(_schedule(world,wave,7)==_schedule(world,wave,8),world+" early waves remain identical")
		var debut := _schedule(world,12,8)
		var previous := _schedule(world,12,7)
		var siege_rows := debut.filter(func(row): return row.id=="siege")
		_check(debut.size()==previous.size() and not siege_rows.is_empty(),world+" wave 12 deploys Gatebreakers within the same enemy budget")
		var guarded := false
		for siege in siege_rows:
			var guards := debut.filter(func(row): return row.id=="shielded" and row.lane==siege.lane and siege.at-row.at in range(1,20))
			guarded = guarded or guards.size()>=2
		_check(guarded,world+" wave 12 Gatebreaker has two guards in its lane")
	_check(_schedule(Worlds.FRONTIER,12,7,"daily")==_schedule(Worlds.FRONTIER,12,8,"daily"),"Daily retains its authored schedule")
	var earlier = encounter(11)
	earlier._spawn("siege",2,0,385)
	earlier.step()
	var hp: int = earlier.hp
	_ticks(earlier,65)
	_check(earlier.hp<hp and earlier.metrics.get("mount_hits",0)==0,"wave 11 Gatebreaker attacks the gate")
	earlier.campaign_rules.mode = "daily"
	earlier.run_mode = "daily"
	earlier.wave = 15
	_check(not Worlds.has_mount_siege(earlier),"Daily Gatebreakers keep gate attacks")
	var legacy = encounter(15)
	legacy.world_id = ""
	legacy.campaign_rules = {"mount_siege_from":16}
	_check(not Worlds.has_mount_siege(legacy),"older resumed wave keeps its combat")
	legacy._advance_wave()
	_check(Worlds.has_mount_siege(legacy) and legacy.world_id.is_empty() and not legacy.campaign_rules.has("balance_rules"),
		"pre-world campaign adopts jams at boundary and keeps its encounter and economy rules")

func _siege() -> void:
	var sim = encounter()
	sim._spawn("siege",2,0,Data.MOUNT_SIEGE_REACH)
	sim.step()
	var marked: Dictionary = sim.enemies[0]
	var end: int = marked.wind
	_check(marked.siege_target==1,"Gatebreaker marks the nearest occupied mount")
	_check(sim.take_events().any(func(e): return e.type=="mount_targeted" and e.data.slot==1),"aim produces a warning event")
	var restored := Combat.new()
	_check(restored.restore(JSON.parse_string(JSON.stringify(sim.checkpoint()))),"checkpoint loads during aim")
	_check(restored.enemies[0].siege_target==1 and restored.enemies[0].wind==end,"target and strike time survive reload")
	_ticks(sim,64)
	_check(sim.mounts[1].get("siege_hits",0)==0,"warning does not apply damage before impact")
	sim.step()
	_check(sim.mounts[1].siege_hits==1 and sim.mount_jam_ticks(1)==0,"first hit damages a mount and allows normal fire")
	_ticks(sim,108+65)
	_check(sim.mount_jam_ticks(1)==Data.MOUNT_SIEGE_JAM_TICKS,"second hit starts five-second jam")
	_check(sim.hp==sim.max_hp and sim.metrics.mount_jams==1,"aimed shots hit the mount")
	sim._hit_mount(0)
	sim._hit_mount(0)
	var remaining: int = sim.mount_jam_ticks(1)
	sim._hit_mount(1)
	_check(sim.mount_jam_ticks(0)==0 and sim.mount_jam_ticks(1)==remaining,"only one jam at a time and repeat hits cannot extend it")
	sim.mounts[0].fire = 0
	sim.mounts[1].fire = 0
	sim.take_events()
	sim.step()
	var shots: Array[Dictionary] = sim.take_events().filter(func(e): return e.type=="shot")
	_check(shots.any(func(e): return e.data.slot==0) and not shots.any(func(e): return e.data.slot==1),"unaffected mount auto-fires while jammed mount stays idle")
	_check(restored.restore(JSON.parse_string(JSON.stringify(sim.checkpoint()))),"checkpoint loads during jam")
	_check(restored.mount_jam_ticks(1)==remaining-1,"jam restores its remaining active combat time")
	restored._advance_wave()
	_check(restored.mount_jam_ticks(1)==remaining-1 and restored.mounts[0].get("siege_hits",0)==0,"active jam crosses a wave boundary and fresh wave clears partial damage")
	sim.enemies.clear()
	sim.shots.clear()
	sim._spawn("armor",2,0,625)
	for slot in [0,2,3]: sim.mounts[slot].fire = 900
	_ticks(sim,remaining-2)
	_check(sim.mount_jam_ticks(1)==1 and sim.mounts[1].sequence==0,"jam lasts the full active timer")
	sim.take_events()
	sim.step()
	_check(sim.mount_jam_ticks(1)==0 and sim.take_events().any(func(e): return e.type=="shot" and e.data.slot==1),"jam ends and cannon resumes auto-fire on its own")

func _interrupted() -> void:
	var sim = encounter()
	sim._spawn("siege",2,0,Data.MOUNT_SIEGE_REACH)
	sim.step()
	var enemy: Dictionary = sim.enemies[0]
	var wind: int = enemy.wind
	enemy.frozen = sim.tick+15
	_ticks(sim,65)
	_check(enemy.wind==wind+14 and sim.metrics.get("mount_hits",0)==0,"freezing pauses the attack tell")
	sim._damage(enemy,enemy.hp+32,"cannon")
	_ticks(sim,20)
	_check(sim.enemies.is_empty() and sim.metrics.get("mount_hits",0)==0 and sim.mount_jam_ticks(1)==0,"a defeated Gatebreaker drops its warning and cannot land a pending strike")

func _ticks(sim, count: int) -> void:
	for i in range(count):
		sim.step()
