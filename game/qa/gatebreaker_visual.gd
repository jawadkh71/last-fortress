extends "res://game/qa/stage_four_visual.gd"

const Gatebreaker = preload("res://game/qa/gatebreaker_verify.gd")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	app = Stage.instantiate()
	root.add_child(app)
	app.set_process(false)
	var sim = Gatebreaker.encounter()
	app.profile.state.guide.enabled = false
	app._show_battle(sim)
	sim._spawn("siege",2,0,Data.MOUNT_SIEGE_REACH)
	await _ticks(33)
	_check(sim.enemies[0].siege_target==1,"real attack is targeting Cannon")
	await _shot("01-targeted")
	_layout()
	await _click("mount_1")
	_check(app.selected==1,"targeted mount remains tappable")
	await _ticks(34)
	_check(sim.mounts[1].siege_hits==1,"first attack registers damage")
	await _shot("02-damaged")
	await _ticks(172)
	_check(sim.mount_jam_ticks(1)==Data.MOUNT_SIEGE_JAM_TICKS,"real second hit jams Cannon")
	await _shot("03-jammed")
	_layout()
	await _ticks(Data.MOUNT_SIEGE_JAM_TICKS)
	_check(sim.mount_jam_ticks(1)==0,"Cannon recovers in the battle interface")
	await _shot("04-recovered")
	print("GATEBREAKER VISUAL %s CHECKS / %s FAILURES" % [checks,failures])
	quit(int(failures>0))

func _ticks(count: int) -> void:
	for i in range(count):
		app.sim.step()
		app._consume()
		app.board.animate(1.0/Data.HZ,true,1)
	await _frame()
