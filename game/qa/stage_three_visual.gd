extends SceneTree

const Stage = preload("res://game/main.tscn")
const Data = preload("res://game/combat/catalog.gd")
const Meta = preload("res://game/progression/catalog.gd")
const Campaign = preload("res://game/progression/campaign.gd")
const Policy = preload("res://game/qa/stage_two_balance.gd")
var app
var out := "res://work/stage3-visual"
var checks := 0
var failures := 0
var layout_only := false

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out=arg.get_slice("=",1)
		elif arg=="--layout": layout_only=true
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	app=Stage.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.chosen_seed=7477
	await _frame()
	_check(app.screen=="hq" and app.page=="home" and app.profile.state.campaign.seals==0,"fresh start at Headquarters")
	await _shot("01-headquarters")
	if layout_only:
		await _layout()
	else:
		await _journey()
		await _gallery()
	print("STAGE THREE VISUAL %s CHECKS / %s FAILURES" % [checks,failures])
	quit(int(failures>0))

func _check(ok: bool, message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",message)

func _frame() -> void:
	app.hq.queue_redraw()
	app.ui.queue_redraw()
	app.board.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw

func _shot(id: String) -> void:
	await _frame()
	var img := root.get_texture().get_image()
	_check(img!=null and not img.is_empty() and img.save_png(out.path_join(id+".png"))==OK,"capture "+id)

func _tap(id: String) -> bool:
	var control = app.hq if app.screen=="hq" else app.ui
	var at: Vector2 = control.hit_center(id)
	if at.x<0: return false
	var touch := InputEventScreenTouch.new()
	touch.index=0
	touch.position=at
	touch.pressed=true
	root.push_input(touch,true)
	var release := touch.duplicate() as InputEventScreenTouch
	release.pressed=false
	root.push_input(release,true)
	return true

func _click(id: String) -> void:
	_check(_tap(id),"touch "+id)
	await _frame()

func _seek(done: Callable, improve: bool = false, limit: int = 36000) -> void:
	for i in range(limit):
		if done.call() or app.screen!="battle" or app.training_finished: break
		if app.sim.phase=="draft":
			app.sim.choose(Policy.pick(app.sim,"artillery"))
		elif improve and app.sim.tick%15==0:
			Policy.drive(app.sim,"artillery")
		app.sim.step()
		app._consume()
		if i%8==0: app.board.animate(.26,true,1)
	await _frame()

func _journey() -> void:
	await _click("start")
	_check(app.sim.hp==300 and app.sim.gold==0,"starter run HP and reset gold")
	await _seek(func(): return app.sim.gold>=24, false, 800)
	await _click("rank_power")
	_check(app.sim.mounts[0].power==1,"touch buys first tutorial rank")
	await _seek(func(): return app.sim.wave==3 and app.sim.gold>=60,false,2400)
	await _click("mount_1")
	await _click("recruit_frost")
	_check(app.sim.mounts.size()==2 and app.sim.mounts[1].id=="frost","first recruit is usable")
	await _seek(func():return app.sim.phase=="draft", false, 5000)
	if app.sim.phase=="draft":
		await _click("power_"+Policy.pick(app.sim,"control"))
	await _seek(func():return app.screen=="hq")
	_check(app.page=="receipt" and not app.profile.state.campaign.last_receipt.is_empty(),"a real defeat opens after-action report")
	var receipt: Dictionary = app.profile.state.campaign.last_receipt.duplicate(true)
	_check(receipt.total>=8 and receipt.starter_seals==8,"real first defeat offers research")
	await _shot("02-after-action")
	await _click("receipt_research")
	await _click("research_tab1")
	await _click("research_health")
	_check(app.profile.state.campaign.research.health==1 and app.profile.state.campaign.seals==receipt.total-8,"research debits exactly eight Seals")
	await _shot("03-research")
	await _click("nav_armory")
	await _click("family_laser")
	_check(not app.hq.hits.has("starter") and app.hq.hits.has("preview_sunbeam"),"locked weapon preview stays available")
	await _shot("04-armory")
	var before: Dictionary = app.profile.state.campaign.duplicate(true)
	await _click("preview_sunbeam")
	_check(app.training and app.sim.mounts[0].evolution=="sunbeam","touch loads selected evolution in training")
	await _seek(func(): return app.training_finished,false,1650)
	_check(app.training_finished and app.sim.metrics.get("kills",app.sim.kills)>0,"training fights a real enemy wave")
	await _shot("05-training")
	await _click("exit_training")
	_check(app.page=="armory" and app.profile.state.campaign.seals==before.seals and app.profile.state.campaign.runs==before.runs,
		"training left Royal Seals and run count unchanged")
	await _click("nav_home")
	await _click("worlds")
	await _shot("06-worlds")
	await _click("world_select")
	await _click("start")
	_check(app.sim.hp==310 and app.sim.gold==0,"permanent research increases starting HP while run gold resets")
	await _seek(func():return app.sim.tick>=333,true,600)
	var tick: int = app.sim.tick
	var mid: Dictionary = app.sim.checkpoint()
	await _click("pause")
	await _click("hq_return")
	_check(app.profile.state.checkpoint.tick==tick,"pause saves exact current tick")
	await _click("start")
	_check(app.sim.tick==tick and app.sim.gold==mid.gold and app.sim.enemies.size()==mid.enemies.size(),"Continue restores active enemies and gold")
	app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	app._process(.3)
	_check(app.overlay=="pause" and app.sim.tick==tick,"background pauses combat")
	app._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _frame()
	await _click("resume")
	await _seek(func():return app.screen=="hq",true)
	var later: Dictionary = app.profile.state.campaign.last_receipt
	_check(app.page=="receipt" and later.cleared>receipt.cleared and later.starter_seals==0 and later.total>receipt.total,
		"second run clears farther and pays an independent receipt")
	print("VISUAL CAMPAIGN ",JSON.stringify({"first":{"best":receipt.cleared,"wave":receipt.wave,"time":float(receipt.ticks)/30,"seals":receipt.total},
		"second":{"best":later.cleared,"wave":later.wave,"time":float(later.ticks)/30,"seals":later.total,"bosses":later.bosses,"unlocks":later.unlocked}}))
	await _shot("07-second-report")

func _gallery() -> void:
	# The QA profile may jump to the complete collection to inspect every acquisition screen.
	var next: Dictionary = app.profile.state.duplicate(true)
	next.campaign.best=30
	Campaign.accrue(next.campaign,int(next.campaign.anchor)+28801)
	app.profile.commit(next)
	await _click("nav_home")
	var claim: int = Campaign.offline_available(next.campaign)
	await _shot("08-offline")
	await _click("claim")
	_check(app.profile.state.campaign.seals==next.campaign.seals+claim and not app.hq.hits.has("claim"),"claimed offline through HQ and disabled repeat touch")
	await _click("nav_fortress")
	for id in Meta.FORTRESSES:
		await _click("fortress_"+id)
		await _shot("keep-"+id)
		if app.hq.hits.has("equip_fortress"):
			await _click("equip_fortress")
		_check(app.profile.state.campaign.fortress==id,"kept selection "+id)
	await _click("nav_home")
	await _click("start")
	_check(app.sim.fortress_id=="arcane" and app.sim.free_rerolls==1,"equipped Arcane configured the next real battle")
	await _seek(func():return app.sim.phase=="draft",true,9000)
	if app.sim.phase=="draft":
		var before: Array = app.sim.draft.duplicate()
		await _shot("09-arcane-draft")
		await _click("reroll")
		_check(app.sim.draft!=before and not app.ui.hits.has("reroll"),"Arcane reroll works on touch and disappears")
		await _click("power_"+Policy.pick(app.sim,"artillery"))
	await _click("pause")
	await _click("restart")
	await _click("cancel_restart")
	_check(app.overlay=="pause" and not app.profile.state.active_id.is_empty(),"cancel leaves the current run")
	await _click("restart")
	await _click("end_run")
	_check(app.page=="receipt" and app.profile.state.campaign.last_receipt.retired,"explicit end finalizes verified rewards")
	await _click("nav_home")
	await _click("settings")
	await _click("reset_view")
	await _click("cancel_reset")
	_check(app.profile.state.campaign.best==30,"cancel reset retains progress")
	await _click("settings")
	await _click("reset_view")
	await _click("reset_confirm")
	_check(app.profile.state.campaign.best==0 and app.profile.state.campaign.seals==0,"confirmed reset returns isolated profile to fresh")

func _layout() -> void:
	for page in ["research","armory","fortress","home"]:
		await _click("nav_"+page)
		_check(app.hq.hits.size()>=4,"page has interactive navigation "+page)
		for id in app.hq.hits:
			_check(app.hq.safe.encloses(app.hq.hits[id].rect),"safe touch target "+page+" "+id)
		await _shot("layout-"+page)
