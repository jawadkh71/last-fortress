extends "res://game/interface.gd"

const Campaign = preload("res://game/progression/campaign.gd")
const Meta = preload("res://game/progression/catalog.gd")
const Collection = preload("res://game/progression/collection.gd")
const CREST = Color("#f0c47e")
const RESEARCH_ACCENTS = [Color("#efb483"), Color("#96dbe0"), Color("#edce88"), Color("#cfb9ff")]
const RESEARCH_ICONS = ["sword","shield","seal","gear"]
const WEAPON_TABS = ["Archer","Cannon","Frost","Lightning","Flame","Poison","Mortar","Laser"]
const FORTRESS_TABS = ["Wooden", "Iron", "Frost", "Storm", "Ember", "Arcane"]
const PAGES = {"home":"Headquarters","research":"Research","armory":"Armory","fortress":"Fortresses",
	"worlds":"World Map","settings":"Settings","receipt":"After Action","reset":"Reset Progress",
	"repair_save":"Saved Battle"}

var research_tab := 0
var armory_family := "archer"
var fortress_card := "wooden"
var base := Rect2()
var c: Dictionary
var field_art: Texture2D
var hub_art: Texture2D
var backing: GradientTexture2D
var world_card := "frontier"
var collection_page := 0
var collection_index := 0
var enemy_card := "infantry"
var scene_time := 0.0
var focus_art := ""
var focus_remaining := 0.0
var seal_count := -1
var seal_highlight := 0.0

func _ready() -> void:
	super._ready()
	field_art = load("res://game/assets/frontier.jpg")
	hub_art = load("res://game/assets/figures/headquarters.png")
	backing = GradientTexture2D.new()
	backing.gradient = Gradient.new()
	backing.gradient.colors = PackedColorArray([Color("#122c38"),BACK,Color("#111e29")])
	backing.gradient.offsets = PackedFloat32Array([0.0,0.6,1.0])
	backing.fill_to = Vector2(0.2,1)
	world_card = str(game.profile.state.campaign.world)

func animate(delta: float) -> void:
	if game.profile.state.reduced_motion or (game.production_enabled and int(game.profile.state.effects)==0):
		scene_time = 0
		focus_remaining = 0
		seal_highlight = 0
	else:
		scene_time = fposmod(scene_time + delta,120.0)
		focus_remaining = maxf(0,focus_remaining-delta)
		seal_highlight = maxf(0,seal_highlight-delta)
	queue_redraw()

func _draw() -> void:
	if game == null or region.size.x < 1:
		return
	hits.clear()
	c = game.profile.state.campaign
	draw_texture_rect(backing,Rect2(Vector2.ZERO,size),false)
	base = Rect2(region.position + Vector2(13,128), Vector2(region.size.x-26,region.size.y-251))
	_badge(region.position + Vector2(29,33),22)
	_text("LAST FORTRESS",region.position + Vector2(63,34),29,LIGHT,DISPLAY)
	_text("FRONTIER COMMAND",region.position + Vector2(64,60),14,TEAL)
	var wallet := Rect2(region.end.x-206,region.position.y+9,194,61)
	_panel(wallet,Color("#282c2b"),Color("#765638"),15,2)
	if seal_count != int(c.seals):
		if seal_count>=0 and not game.profile.state.reduced_motion:
			seal_highlight = .48
		seal_count = int(c.seals)
	_icon("seal",wallet.position+Vector2(22,29),11+seal_highlight*8,CREST.lerp(LIGHT,seal_highlight))
	_text(_compact(int(c.seals)),wallet.position+Vector2(40,39),25,LIGHT,DISPLAY)
	var label_width := BODY.get_string_size("Royal Seals",HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
	_text("Royal Seals",Vector2(wallet.end.x-12-label_width,wallet.position.y+36),16,CREST)
	draw_line(region.position + Vector2(14,86),Vector2(region.end.x-14,region.position.y+86),EDGE,2)
	match game.page:
		"home": _home()
		"research": _research()
		"armory": _armory()
		"fortress": _fortresses()
		"worlds": _worlds()
		"daily": _daily()
		"collection": _collection()
		"enemy": _enemy_entry()
		"settings": _options()
		"receipt": _receipt()
		"reset": _confirm(true)
		"repair_save": _confirm(false)
	_footer()
	var topic: String = game.headquarters_tip()
	if not topic.is_empty() and game.pending_report.is_empty() and not game.profile.unreadable:
		_hq_guide(topic)
	elif game.note_time > 0:
		var notice := Rect2(base.position.x, region.end.y-130,base.size.x,42)
		_panel(notice,Color("#253e36"),Color("#5c7e6c"),9,2)
		_center(game.note,notice,17,LIGHT)
	elif game.save_fault and not game.profile.unreadable:
		_center("Save interrupted · try again",Rect2(base.position.x,region.end.y-124,base.size.x,33),17,DANGER)

func _hq_guide(topic: String) -> void:
	if game.page=="home" and hits.has("start"):
		var targets: Array[String] = []
		if topic=="research": targets.append("nav_research")
		_show_tip(topic,Rect2(base.position.x,hits.start.rect.end.y+13,base.size.x,104),targets)
	elif game.page=="receipt":
		var target := "receipt_research" if hits.get("receipt_research",{}).get("action",[])==["page","research"] else "nav_research"
		_show_tip(topic,Rect2(base.position+Vector2(0,52),Vector2(base.size.x,54)),[target])
	elif game.page=="research":
		var box := Rect2(base.position+Vector2(0,52),Vector2(base.size.x,54))
		for id in Meta.RESEARCH:
			if hits.has("research_"+id):
				_show_tip(topic,box,["research_"+id],"Tap a Seal price to upgrade")
				return
		for id in Meta.RESEARCH:
			if Campaign.research_gate(c,id).is_empty():
				var tab: int = Meta.RESEARCH[id].group
				_show_tip(topic,box,["research_tab%d" % tab],"Tap the %s tab" % Meta.GROUPS[tab])
				return

func _footer() -> void:
	var names := ["HQ","Research","Armory","Fortresses"]
	var keys := ["home","research","armory","fortress"]
	var icons := ["keep","book","bow","shield"]
	var width := (base.size.x - 21) / 4
	for i in range(4):
		var rect := Rect2(base.position.x+i*(width+7),region.end.y-87,width,80)
		var active: bool = keys[i]==game.page
		var tone := _button("nav_"+keys[i],["page",keys[i]],rect,game.pending_report.is_empty(),
			"selected" if active else "navy")
		var shift := 3 if pressed_id=="nav_"+keys[i] else 0
		_icon(icons[i],Vector2(rect.get_center().x,rect.position.y+24+shift),13,CREST if active else TEAL)
		_center(names[i],Rect2(rect.position+Vector2(0,43+shift),Vector2(width,30)),21,tone)

func _title(title: String, subtitle: String) -> void:
	_text(title,base.position+Vector2(0,39),42,LIGHT,DISPLAY)
	_wrap(subtitle,base.position+Vector2(2,78),base.size.x-4,22,MUTE,2)

func _art(texture: Texture2D, rect: Rect2, tint: Color = Color.WHITE) -> void:
	if texture == null:
		return
	var dimensions := Vector2(texture.get_size())
	var ratio := minf(rect.size.x/dimensions.x,rect.size.y/dimensions.y)
	var fitted := dimensions * ratio
	draw_texture_rect(texture,Rect2(rect.get_center()-fitted*.5,fitted),false,tint)

func _featured(id: String, texture: Texture2D, rect: Rect2) -> void:
	if id!=focus_art:
		focus_art = id
		focus_remaining = 0 if game.profile.state.reduced_motion else .22
	var inset := 0.0 if game.profile.state.reduced_motion else focus_remaining*37
	_art(texture,rect.grow(-inset),Color(1,1,1,1-inset*.024))

func _home() -> void:
	var x := base.position.x
	var y := base.position.y - 13
	var w := base.size.x
	var hero := Rect2(x,y,w,578 if game.worlds_enabled else 631)
	_panel(hero,Color("#152e36"),Color("#6f6248"),18,2)
	var inner := hero.grow(-3)
	draw_texture_rect_region(field_art,inner,Rect2(45,34,650,520),Color(.30,.43,.42,.38))
	for i in range(8):
		var a := float(i)/8
		draw_rect(Rect2(x+4,y+4+i*15,w-8,15),Color(.055,.116,.146,.46*(1-a)))
		draw_rect(Rect2(x+4,hero.end.y-4-(i+1)*15,w-8,15),Color(.049,.093,.128,.43*(1-a)))
	_art(hub_art,Rect2(x-5,y+40,w+10,hero.size.y-26))
	if not game.profile.state.reduced_motion and (not game.production_enabled or int(game.profile.state.effects)>0):
		for i in range(13):
			var at := hero.position+Vector2(31+fposmod(i*107.0+scene_time*4,w-62),126+fposmod(i*61.0+scene_time*-6,hero.size.y-205))
			draw_circle(at,1.2+(i%3)*.46,Color(1,.83,.51,.28+.20*sin(scene_time+i*2)))
	_text("Headquarters",Vector2(x+22,y+68),47,LIGHT,DISPLAY)
	var current_world: String = c.world if game.worlds_enabled else Worlds.FRONTIER
	_text(Worlds.name_of(current_world).to_upper(),Vector2(x+24,y+103),16,TEAL)
	_text("Best cleared wave  %s" % int(c.best),Vector2(x+24,hero.end.y-25),20,LIGHT)
	if game.worlds_enabled:
		_scene_action(hero,"field_research",["page","research"],"Research","book",.178)
		_scene_action(hero,"field_training",["training",c.starter],"Train","target",.822)
	var active: bool = not game.profile.state.get("active_id","").is_empty()
	var saved: Dictionary = game.profile.state.checkpoint
	var primary := "Continue · Wave %s" % int(saved.get("wave",1)) if active else "Start Run"
	var command: Array = ["start"]
	if game.profile.unreadable:
		primary = "Review Save Recovery"
		command = ["page","reset"]
	elif game.invalid_checkpoint:
		primary = "Review Saved Battle"
		command = ["page","repair_save"]
	_icon_button("start",command,Rect2(x,hero.end.y+15,w,78),primary,"play" if command[0]=="start" else "gear","gold",true,28)
	var objective := Rect2(x,hero.end.y+106,w,104)
	_panel(objective,TILE,EDGE,14)
	_icon("target",objective.position+Vector2(24,31),10,CREST)
	_text("Next objective",objective.position+Vector2(42,37),18,CREST)
	var goal := "Finish your first battle to earn 8 Royal Seals."
	if c.first_granted and c.research.is_empty():
		goal = "Spend 8 Seals on a first research rank."
	elif int(c.best) >= 5 and int(c.best) < 10 and c.last_receipt.get("mounts",[]).size() == 1:
		goal = "Add a second mount at wave 3. Clear wave 10 for Frost Citadel."
	elif not c.research.is_empty():
		goal = ("Beat your record by clearing wave %s." % (int(c.best)+1)) if c.best>=30 else "Clear wave 30 to reach the final Seal milestone."
		for i in [5,8,10,14,15,20,25]:
			if int(c.best) < i:
				var unlocks: Array[String] = []
				for id in Meta.FORTRESSES:
					if Meta.FORTRESSES[id].wave == i: unlocks.append(Meta.FORTRESSES[id].name)
				for id in Meta.WEAPON_WAVES:
					if Meta.WEAPON_WAVES[id] == i: unlocks.append(Data.WEAPONS[id].name)
				goal = "Clear wave %s · %s" % [i," and ".join(unlocks)]
				break
		if game.worlds_enabled and int(c.best)>=25:
			var next_world := Worlds.ORDER.find(current_world)+1
			if Worlds.best(c,current_world)<30 and next_world<Worlds.ORDER.size():
				goal = "Clear wave 30 to unlock "+Worlds.name_of(Worlds.ORDER[next_world])+"."
	_wrap(goal,objective.position+Vector2(22,70),w-44,22,TEXT,2)
	var available := Campaign.offline_available(c)
	var supply := Rect2(x,objective.end.y+14,w,124)
	_panel(supply,Color("#172d37"),EDGE,14)
	_icon("clock",supply.position+Vector2(30,29),11,TEAL)
	_text("Offline supply",supply.position+Vector2(51,36),24,LIGHT,DISPLAY)
	var rate := Campaign.rate(c)
	var time := int(c.offline_seconds)
	var remainder := (int(c.offline_units) % Meta.SEAL_UNITS) / maxi(1,rate)
	var info := "%s Seals / 2h · 8h cap" % rate if rate > 0 else "Available after your first completed run"
	_text(info,supply.position+Vector2(22,70),20,MUTE)
	if rate > 0:
		_text(("%sh %02dm recorded" % [time/3600,time/60%60]) if available>0 else ("%sm toward next Seal" % (remainder/60)),
			supply.position+Vector2(22,99),20,TEAL)
	if rate > 0:
		_icon_button("claim",["claim",available,int(c.offline_revision)],Rect2(supply.end.x-176,supply.position.y+34,158,60),
			"Claim %s" % available if available>0 else "Claim","seal","gold",available>0,21)
		_meter(Rect2(supply.position+Vector2(22,108),Vector2(w-44,5)),float(int(c.offline_seconds))/Meta.OFFLINE_CAP,TEAL)
	var half := (w-12)/2
	_icon_button("worlds",["page","worlds"],Rect2(x,supply.end.y+14,half,64),"World Map","map")
	var more_y := supply.end.y+14
	if game.worlds_enabled:
		_icon_button("daily",["page","daily"],Rect2(x+half+12,more_y,half,64),"Daily Challenge","clock")
		more_y += 76
		_icon_button("collection",["page","collection"],Rect2(x,more_y,half,64),"Collection","trophy")
	_icon_button("settings",["page","settings"],Rect2(x+half+12,more_y,half,64),"Settings","gear")
	if not c.last_receipt.is_empty():
		_icon_button("last_receipt",["page","receipt"],Rect2(x,more_y+77,w,56),"Last Battle Report","book")

func _scene_action(hero: Rect2, id: String, command: Array, label: String, glyph: String, fraction: float) -> void:
	var at := hero.position+hero.size*Vector2(fraction,.713)
	var pulse := 0.0 if game.profile.state.reduced_motion else sin(scene_time*2+fraction*5)*2
	draw_line(at+Vector2(0,pulse+25),at+Vector2(0,53),Color("#b08d5c"),2,true)
	draw_circle(at+Vector2(0,55),4,CREST)
	var pin := Rect2(at-Vector2(67,32),Vector2(134,64))
	_icon_button(id,command,pin,label,glyph,"selected",true,18)

func _research() -> void:
	var guiding: bool = game.headquarters_tip()=="research_buy"
	_title("Research","" if guiding else "Spend Royal Seals on improvements for future runs.")
	var w := base.size.x
	var tw := (w-24)/4
	for i in range(4):
		var tab := Rect2(base.position+Vector2(i*(tw+8),114),Vector2(tw,60))
		_icon_button("research_tab"+str(i),["research_tab",i],tab,Meta.GROUPS[i],RESEARCH_ICONS[i],
			"selected" if i==research_tab else "navy",true,19)
	var y := base.position.y+194
	var hue: Color = RESEARCH_ACCENTS[research_tab]
	for id in Meta.RESEARCH:
		var d: Dictionary = Meta.RESEARCH[id]
		if d.group != research_tab:
			continue
		var rank := int(c.research.get(id,0))
		var reason := Campaign.research_gate(c,id)
		var card := Rect2(base.position.x,y,w,202)
		_panel(card,TILE,EDGE,15)
		_icon(RESEARCH_ICONS[research_tab],card.position+Vector2(31,29),12,hue)
		_text(d.name,card.position+Vector2(53,39),27,LIGHT,DISPLAY)
		_wrap(d.line,card.position+Vector2(21,75),w-42,21,MUTE,2)
		for i in range(4):
			_icon("diamond",card.position+Vector2(27+i*18,102),5,hue if i<rank else EDGE)
		_text("Rank %s / 4" % rank,card.position+Vector2(102,111),20,hue)
		_wrap(Meta.research_copy(id,rank) + ("  →  "+Meta.research_copy(id,rank+1) if rank<4 else ""),
			card.position+Vector2(20,152),w-238,21,TEXT,2)
		var button := Rect2(card.end.x-210,card.end.y-76,191,58)
		var offer := "%s Seals" % Meta.RANK_COSTS[rank] if rank<4 else "Max rank"
		if reason.begins_with("Clear"): offer = reason
		_icon_button("research_"+id,["buy_research",id,rank],button,offer,"seal" if not reason.begins_with("Clear") else "lock","gold",reason.is_empty(),20)
		y+=216

func _armory() -> void:
	_title("Armory","Browse weapons and try their evolutions in training.")
	var keys: Array = Data.WEAPONS.keys()
	var w := base.size.x
	var tw := (w-24)/4
	for i in range(keys.size()):
		var id: String = keys[i]
		var tab := Rect2(base.position+Vector2((i%4)*(tw+8),111+(i/4)*110),Vector2(tw,102))
		var tone := _button("family_"+id,["armory_family",id],tab,true,"selected" if id==armory_family else "navy")
		_art(View.sprite(id),Rect2(tab.position+Vector2(0,3),Vector2(tw,69)))
		_center(WEAPON_TABS[i],Rect2(tab.position+Vector2(0,67),Vector2(tw,29)),19,tone)
		if not Campaign.owns_weapon(c,id): _icon("lock",tab.position+Vector2(tw-17,17),6,CREST)
	var selected_weapon: Dictionary = Data.WEAPONS[armory_family]
	var hero := Rect2(base.position + Vector2(0,336), Vector2(w,235))
	var owned := Campaign.owns_weapon(c,armory_family)
	_panel(hero,TILE,EDGE,15)
	_featured("weapon:"+armory_family,View.sprite(armory_family),Rect2(hero.position+Vector2(6,26),Vector2(147,149)))
	_text(selected_weapon.name,hero.position+Vector2(149,42),28,LIGHT,DISPLAY)
	_text("UNLOCKED" if owned else "CLEAR WAVE %s" % Meta.WEAPON_WAVES[armory_family],
		hero.position+Vector2(149,72),18,TEAL if owned else CREST)
	_wrap(selected_weapon.description,hero.position+Vector2(149,106),w-167,21,MUTE,2)
	var status := "Equipped" if c.starter==armory_family else "Equip Starter"
	var unlocked_starter := armory_family in Campaign.starters(c)
	if not unlocked_starter: status = "Requires Armory Key" if owned else "Weapon Locked"
	_center(status,Rect2(hero.position+Vector2(15,157),Vector2(w*.51-20,61)),17,
		_button("starter",["equip_starter",armory_family],Rect2(hero.position+Vector2(15,157),Vector2(w*.51-20,61)),
		unlocked_starter and c.starter!=armory_family,"selected"))
	_icon_button("preview_base",["training",armory_family],Rect2(hero.position+Vector2(w*.51,157),Vector2(w*.49-15,61)),"Train","target")
	for i in range(2):
		var id: String = Data.PATHS[armory_family][i]
		var evo: Dictionary = Data.EVOLUTIONS[id]
		var card := Rect2(base.position+Vector2(0,586+i*212),Vector2(w,199))
		var unlocked := Campaign.owns_path(c,id)
		_panel(card,TILE,EDGE,15)
		_art(View.sprite(id),Rect2(card.position+Vector2(9,19),Vector2(112,115)))
		_text(evo.name,card.position+Vector2(122,41),26,LIGHT,DISPLAY)
		_wrap(evo.description,card.position+Vector2(122,76),w-142,20,MUTE,3)
		var requirement := "Unlocked · Wave 11 and four mount ranks"
		if not unlocked:
			requirement = ("Clear wave %s" % Meta.WEAPON_WAVES[armory_family]) if not owned else "Defeat a boss with " + selected_weapon.name
		_wrap(requirement,card.position+Vector2(20,163),w-184,19,TEAL if unlocked else CREST,2)
		_icon_button("preview_"+id,["training",id],Rect2(card.end.x-145,card.end.y-68,126,51),"Train","target","navy",true,19)

func _fortresses() -> void:
	_title("Fortresses","Choose a keep and its passive for your next run.")
	var w := base.size.x
	var tw := (w-20)/3
	var keys: Array = Meta.FORTRESSES.keys()
	for i in range(keys.size()):
		var id: String = keys[i]
		var d: Dictionary = Meta.FORTRESSES[id]
		var tab := Rect2(base.position+Vector2((i%3)*(tw+10),112+(i/3)*118),Vector2(tw,108))
		var tone := _button("fortress_"+id,["fortress_card",id],tab,true,"selected" if id==fortress_card else "navy")
		_art(View.sprite(d.art),Rect2(tab.position+Vector2(0,1),Vector2(tw,80)))
		_center(FORTRESS_TABS[i],Rect2(tab.position+Vector2(0,76),Vector2(tw,27)),20,tone)
		if not Campaign.owns_fortress(c,id): _icon("lock",tab.position+Vector2(tw-19,18),6,CREST)
	var f: Dictionary = Meta.FORTRESSES[fortress_card]
	var unlocked := Campaign.owns_fortress(c,fortress_card)
	var hero := Rect2(base.position+Vector2(0,353),Vector2(w,427))
	_panel(hero,Color("#1b303a"),EDGE,17,2)
	var outline := Color(f.tone)
	draw_circle(hero.get_center(),165,Color(outline,.061))
	draw_arc(hero.get_center(),165,0,TAU,84,Color(outline,.19),1,true)
	_featured("keep:"+fortress_card,View.sprite(f.art),hero.grow(-15))
	_text(f.name,hero.position+Vector2(23,51),35,LIGHT,DISPLAY)
	_text(f.mark,hero.position+Vector2(24,80),17,outline)
	var info := Rect2(base.position+Vector2(0,795),Vector2(w,158))
	_panel(info,TILE,EDGE,14)
	_icon("shield",info.position+Vector2(28,33),11,outline)
	_text("%s base HP" % f.hp,info.position+Vector2(48,41),23,LIGHT)
	var health_bonus := Meta.effect("health",int(c.research.get("health",0)))
	if health_bonus>0:
		_text("+%s from research" % health_bonus,info.position+Vector2(218,41),18,TEAL)
	_wrap(f.passive,info.position+Vector2(24,90),w-48,22,TEXT,2)
	var equip := "Equip Fortress" if c.fortress!=fortress_card else "Equipped"
	if not unlocked: equip = "Clear wave %s" % f.wave
	_icon_button("equip_fortress",["equip_fortress",fortress_card],Rect2(info.position.x,info.end.y+14,w,61),
		equip,"check" if unlocked else "lock","gold",unlocked and c.fortress!=fortress_card)

func _worlds() -> void:
	if game.worlds_enabled:
		_campaign_map()
		return
	_title("World Map","Choose where to defend.")
	var x := base.position.x
	var w := base.size.x
	var at := Rect2(base.position+Vector2(0,112),Vector2(w,307))
	_panel(at,Color("#244247"),Color("#7e8d64"),15,2)
	draw_texture_rect_region(field_art,at.grow(-4),Rect2(35,18,660,420),Color(.68,.78,.71))
	_panel(Rect2(at.position.x+9,at.end.y-105,w-18,96),Color("#162f37"),Color("#507070"),10)
	_text("Emerald Frontier",Vector2(x+25,at.end.y-60),32,LIGHT,DISPLAY)
	_text("Current battlefield",Vector2(x+25,at.end.y-27),19,TEAL)
	_action_button("world_select",["page","home"],Rect2(at.end.x-164,at.end.y-83,142,54),"Selected","selected")
	var future := ["Sunscar Dunes","Frostpeak","Emberlands","Hollow Kingdom"]
	# These four destinations open in the campaign expansion.
	for i in range(future.size()):
		var row := Rect2(base.position+Vector2(0,440+i*105),Vector2(w,94))
		_panel(row,TILE,EDGE,13)
		_icon("lock",row.position+Vector2(31,46),9,CREST)
		_text(future[i],row.position+Vector2(58,39),25,LIGHT,DISPLAY)
		_text("Unlocks with the world campaign",row.position+Vector2(59,70),21,MUTE)

func _landscape(id: String, rect: Rect2, tint: Color = Color.WHITE) -> void:
	var scene := View.landscape(id)
	var dimensions := Vector2(scene.get_size())
	var cropped := rect.size / maxf(rect.size.x/dimensions.x,rect.size.y/dimensions.y)
	draw_texture_rect_region(scene,rect,Rect2((dimensions-cropped)*.5,cropped),tint)

func _campaign_map() -> void:
	_title("World Map","Clear wave 30 to open the next world and Endless.")
	var w := base.size.x
	var tw := (w-20)/3
	for i in range(Worlds.ORDER.size()):
		var id: String = Worlds.ORDER[i]
		var world: Dictionary = Worlds.WORLDS[id]
		var tint := Color(world.accent)
		var open := Worlds.unlocked(c,id)
		var tab := Rect2(base.position+Vector2((i%3)*(tw+10),114+(i/3)*135),Vector2(tw,123))
		var tone := _button("world_"+id,["world_card",id],tab,true,"selected" if id==world_card else "navy")
		var sample := Rect2(tab.position+Vector2(5,5),Vector2(tw-10,68))
		_landscape(id,sample,Color.WHITE if open else Color("#86949e"))
		draw_circle(Vector2(sample.position.x+21,sample.get_center().y),16,Color("#18262ae8"))
		_icon(world.icon,Vector2(sample.position.x+21,sample.get_center().y),10,tint)
		if not open:
			_icon("lock",Vector2(sample.end.x-14,sample.position.y+15),7,LIGHT)
		elif Worlds.best(c,id)>=30:
			_icon("trophy",Vector2(sample.end.x-14,sample.position.y+14),9,CREST)
		_center(world.name,Rect2(tab.position+Vector2(0,75),Vector2(tw,40)),18,tone)
	var world: Dictionary = Worlds.WORLDS[world_card]
	var visited := Worlds.best(c,world_card)
	var open := Worlds.unlocked(c,world_card)
	var hero := Rect2(base.position+Vector2(0,388),Vector2(w,329))
	var tint := Color(world.accent)
	_panel(hero,TILE,Color(tint,.48),17,2)
	_landscape(world_card,hero.grow(-4),Color.WHITE if open else Color("#8494a5"))
	var label := Rect2(hero.position.x+12,hero.end.y-103,w-24,91)
	_panel(label,Color("#172b37ee"),EDGE,10)
	_icon(world.icon,label.position+Vector2(29,29),15,tint)
	_text(world.name,label.position+Vector2(55,39),30,LIGHT,DISPLAY)
	_wrap(world.strap,label.position+Vector2(20,71),w-60,19,TEXT,1)
	var status := Rect2(base.position+Vector2(0,732),Vector2(w,107))
	_panel(status,TILE,EDGE,14)
	for i in range(3):
		var x := status.position.x+w*(i+.5)/3
		var cleared := visited >= (i+1)*10
		_icon("trophy",Vector2(x,status.position.y+32),15,[Color("#cb9b76"),Color("#d2dee6"),CREST][i] if cleared else MUTE.darkened(.49))
		_center("Wave %s" % ((i+1)*10),Rect2(x-56,status.position.y+51,112,40),20,LIGHT if cleared else MUTE)
	var active: bool = not game.profile.state.get("active_id","").is_empty()
	var copy := "Best cleared wave  %s" % visited
	if not open:
		copy = "Clear wave 30 in " + Worlds.name_of(Worlds.ORDER[Worlds.ORDER.find(world_card)-1])
	_text(copy,base.position+Vector2(1,879),23,LIGHT if open else CREST)
	var label_text := "Defend" if open else "World Locked"
	if active and open: label_text = "Battle in Progress"
	var half := (w-12)*.5
	_icon_button("world_play",["world_start",world_card,"campaign"],Rect2(base.position+Vector2(0,905),Vector2(half if visited>=30 else w,72)),
		label_text,"play" if open and not active else "lock","gold",open and not active)
	if visited>=30:
		_icon_button("world_endless",["world_start",world_card,"endless"],Rect2(base.position+Vector2(half+12,905),Vector2(half,72)),
			"Endless","sword","navy",open and not active)
		_text("Endless starts at wave 31 with four prepared mounts.",base.position+Vector2(2,1022),19,MUTE)

func _daily() -> void:
	var offer: Dictionary = game.daily_offer()
	_title("Daily Challenge",Time.get_date_string_from_unix_time(int(offer.day)*86400)+" UTC")
	var w := base.size.x
	var area := Rect2(base.position+Vector2(0,116),Vector2(w,460))
	_panel(area,TILE,Color("#75704e"),16,2)
	_landscape(Worlds.FRONTIER,Rect2(area.position+Vector2(4,4),Vector2(w-8,238)),Color("#a8ab8a"))
	var weapon: String = offer.get("starter","archer")
	_art(View.sprite(weapon),Rect2(area.position+Vector2(w*.5-140,-18),Vector2(280,280)))
	_text(offer.name,area.position+Vector2(23,289),33,LIGHT,DISPLAY)
	_wrap(offer.copy,area.position+Vector2(24,332),w-48,22,TEXT,2)
	_icon("target",area.position+Vector2(34,407),12,TEAL)
	_text("Clear wave %s" % offer.goal,area.position+Vector2(56,415),23,LIGHT)
	var rewarded: bool = c.daily_claimed.has(str(int(offer.day)))
	var reward := Rect2(base.position+Vector2(0,595),Vector2(w,81))
	_panel(reward,TILE,EDGE,13)
	_icon("seal",reward.position+Vector2(30,38),13,CREST)
	_text(("%s Royal Seals claimed" if rewarded else "%s Royal Seals on completion") % offer.reward,reward.position+Vector2(54,47),23,CREST)
	var active: bool = not game.profile.state.get("active_id","").is_empty()
	_icon_button("daily_play",["daily_start"],Rect2(base.position+Vector2(0,694),Vector2(w,76)),
		"Battle in Progress" if active else "Replay for Practice" if rewarded else "Start Challenge",
		"lock" if active else "play","gold",not active)

func _collection() -> void:
	var facts := Collection.FIELD_NOTES
	var trophies := Collection.TROPHIES
	_title("Collection","%s/%s encounters  ·  %s/%s achievements" % [c.discovered.size(),facts.size(),c.achievements.size(),trophies.size()])
	var w := base.size.x
	var half := (w-10)*.5
	_icon_button("bestiary",["collection_page",0],Rect2(base.position+Vector2(0,111),Vector2(half,65)),"Bestiary","book",
		"selected" if collection_page==0 else "navy")
	_icon_button("achievements",["collection_page",1],Rect2(base.position+Vector2(half+10,111),Vector2(half,65)),"Achievements","trophy",
		"selected" if collection_page==1 else "navy")
	if collection_page==0:
		_bestiary()
	else:
		_achievements()

func _bestiary() -> void:
	var facts := Collection.FIELD_NOTES
	var keys := facts.keys()
	var w := base.size.x
	var tw := (w-20)/3
	var per_page := 9
	for i in range(per_page):
		var entry := collection_index*per_page+i
		if entry>=keys.size(): break
		var id: String = keys[entry]
		var tab := Rect2(base.position+Vector2((i%3)*(tw+10),199+(i/3)*211),Vector2(tw,197))
		var uncovered: bool = c.discovered.has(id)
		var tone := Color.WHITE if uncovered else Color(.13,.17,.25)
		_button("enemy_"+id,["enemy_card",id],tab,true,"navy")
		draw_circle(tab.position+Vector2(tw*.5,71),49,Color("#223b47"))
		_art(View.sprite(id),Rect2(tab.position+Vector2(0,4),Vector2(tw,130)),tone)
		var name: String = Data.ENEMIES[id].name if uncovered else "Undiscovered"
		_center(name,Rect2(tab.position+Vector2(0,134),Vector2(tw,35)),17,LIGHT)
		_icon("lock" if not uncovered else "check" if c.discovered[id]==2 else "book",tab.position+Vector2(tw*.5,178),8,MUTE if not uncovered else TEAL)
	_pager(ceilf(float(keys.size())/per_page),850)

func _achievements() -> void:
	var list := Collection.TROPHIES
	var w := base.size.x
	var per_page := 7
	for i in range(per_page):
		var entry := collection_index*per_page+i
		if entry>=list.size(): break
		var def: Array = list[entry]
		var current := mini(int(def[4]),Collection.progress(c,def[3]))
		var earned: bool = c.achievements.has(def[0])
		var card := Rect2(base.position+Vector2(0,197+i*110),Vector2(w,101))
		_panel(card,TILE,Color("#665a45") if earned else EDGE,13)
		_icon("trophy",card.position+Vector2(32,31),14,CREST if earned else MUTE)
		_text(def[1],card.position+Vector2(57,35),23,LIGHT,DISPLAY)
		_wrap(def[2],card.position+Vector2(57,59),w-176,17,MUTE,2)
		_center("%s/%s" % [current,def[4]],Rect2(card.end.x-112,card.position.y+15,97,41),19,TEAL if earned else MUTE)
		_meter(Rect2(card.position+Vector2(57,90),Vector2(w-82,4)),float(current)/int(def[4]),CREST)
	_pager(ceilf(float(list.size())/per_page),984)

func _pager(count: int, y: float) -> void:
	var pos := base.position+Vector2(0,y)
	var w := base.size.x
	_action_button("previous_page",["collection_index",collection_index-1],Rect2(pos,Vector2(138,60)),"Previous","navy",collection_index>0)
	_center("%s / %s" % [collection_index+1,count],Rect2(pos+Vector2(138,0),Vector2(w-276,60)),21,MUTE)
	_action_button("next_page",["collection_index",collection_index+1],Rect2(pos+Vector2(w-138,0),Vector2(138,60)),"Next","navy",collection_index+1<count)

func _enemy_entry() -> void:
	var w := base.size.x
	var known := int(c.discovered.get(enemy_card,0))
	var foe: Dictionary = Data.ENEMIES[enemy_card]
	var role := "Boss" if Data.is_boss(enemy_card) else "Enemy"
	_title(foe.name if known>0 else "Undiscovered",("Defeated · " if known==2 else "Encountered · ")+role if known>0 else "Encounter this enemy in battle to reveal its field notes.")
	var art := Rect2(base.position+Vector2(0,129),Vector2(w,393))
	_panel(art,TILE,EDGE,17)
	draw_circle(art.get_center(),139,Color("#29434b"))
	_art(View.sprite(enemy_card),art.grow(-39),Color.WHITE if known>0 else Color(.14,.18,.24))
	if known>0:
		var notes: Array = Collection.FIELD_NOTES[enemy_card]
		for i in range(2):
			var card := Rect2(base.position+Vector2(0,540+i*152),Vector2(w,137))
			_panel(card,TILE,EDGE,13)
			_icon("book" if i==0 else "target",card.position+Vector2(26,32),11,TEAL)
			_text(["Behavior","Counter"][i],card.position+Vector2(49,40),24,LIGHT,DISPLAY)
			_wrap(notes[i],card.position+Vector2(22,82),w-44,22,TEXT,2)
	_icon_button("enemy_back",["page","collection"],Rect2(base.position+Vector2(0,861),Vector2(w,70)),"Back to Bestiary","book")

func _options() -> void:
	_title("Settings","Sound, motion and local save controls.")
	var w := base.size.x
	var count := 8 if game.production_enabled else 4
	_preference_rows(base.position+Vector2(0,118),w,88)
	var y := 118+count*88
	_wrap("Battle checkpoints and permanent progress are stored on this device.",
		base.position+Vector2(2,y+23),w-4,20,MUTE,2)
	_icon_button("reset_view",["page","reset"],Rect2(base.position+Vector2(0,y+53),Vector2(w,67)),"Reset Progress","gear")

func _confirm(reset: bool) -> void:
	var unreadable: bool = game.profile.unreadable
	var title: String = "Recover Save" if unreadable else PAGES[game.page]
	var copy := "Delete your local research, Seals, unlocks and current battle? Your settings are kept."
	if unreadable: copy = "The local save could not be read. Starting fresh archives the damaged files on this device."
	if not reset: copy = "This battle cannot be read. Discarding it keeps your research, Seals and unlocks."
	_title(title,copy)
	var action := "Start Fresh" if unreadable else "Reset Progress" if reset else "Discard Battle"
	_action_button("reset_confirm" if reset else "discard_confirm",["reset" if reset else "discard_checkpoint"],
		Rect2(base.position+Vector2(0,161),Vector2(base.size.x,70)),action,"gold")
	_action_button("cancel_reset",["page","home"],Rect2(base.position+Vector2(0,251),Vector2(base.size.x,65)),"Cancel")

func _receipt() -> void:
	var receipt: Dictionary = c.last_receipt
	var w := base.size.x
	if not game.pending_report.is_empty():
		_title("Saving Results","Your rewards are ready to save. Retry to record the battle.")
		_action_button("save_receipt",["save_receipt"],Rect2(base.position+Vector2(0,140),Vector2(w,68)),"Retry Save","gold")
		return
	if receipt.is_empty():
		_title("After Action","Your next completed run will appear here.")
		return
	var retired: bool = receipt.retired
	var cause: String = Data.ENEMIES.get(receipt.cause,{"name":"Enemy assault"}).name
	var mode: String = receipt.get("mode","campaign")
	var won: bool = mode=="daily" and receipt.get("complete",false)
	var heading := "Challenge Complete" if won else "Run Ended" if retired else "The Keep Has Fallen"
	var details := "Battle ended at your command." if retired else "Final blow · "+cause
	if won:
		details = "Royal Seals awarded for today's challenge." if int(receipt.get("daily_seals",0))>0 else "Practice completed."
	_title(heading,"" if game.headquarters_tip()=="research" else details)
	var stats := Rect2(base.position+Vector2(0,113),Vector2(w,119))
	_panel(stats,TILE,EDGE,14)
	var vals := [str(int(receipt.cleared)),_clock(int(receipt.ticks)),_compact(int(receipt.kills))]
	var labels := ["WAVES CLEARED","TIME","KILLS"]
	for i in range(3):
		var cell := Rect2(stats.position+Vector2(i*w/3,0),Vector2(w/3,119))
		_center(vals[i],Rect2(cell.position+Vector2(0,12),Vector2(w/3,59)),36,LIGHT,DISPLAY)
		_center(labels[i],Rect2(cell.position+Vector2(0,73),Vector2(w/3,33)),15,MUTE)
	var ledger := Rect2(base.position+Vector2(0,250),Vector2(w,361))
	_panel(ledger,Color("#20323a"),Color("#665940"),17)
	_icon("seal",ledger.position+Vector2(32,35),13,CREST)
	_text("Royal Seals Earned",ledger.position+Vector2(57,46),31,LIGHT,DISPLAY)
	var names := ["Completed waves","Boss kills","First-time milestones","First-defeat reward","Research bounty"]
	var keys := ["wave_seals","boss_seals","milestone_seals","starter_seals","bounty_seals"]
	if mode=="daily":
		names = ["Daily Challenge"]
		keys = ["daily_seals"]
	if int(receipt.get("achievement_seals",0))>0:
		names.append("Achievements")
		keys.append("achievement_seals")
	for i in range(names.size()):
		var yy := ledger.position.y+96+i*33
		_text(names[i],Vector2(ledger.position.x+23,yy),23,MUTE)
		_center("+%s" % int(receipt.get(keys[i],0)),Rect2(ledger.end.x-117,yy-26,88,36),21,CREST)
	draw_line(ledger.position+Vector2(22,284),ledger.position+Vector2(w-22,284),EDGE,2)
	_text("Total added",ledger.position+Vector2(23,332),25,LIGHT)
	_center("+%s" % _compact(int(receipt.total)),Rect2(ledger.end.x-124,ledger.end.y-62,95,52),30,CREST,DISPLAY)
	var unlocks: String = " · ".join(receipt.unlocked)
	var new_world: String = receipt.get("new_world","")
	if not new_world.is_empty(): unlocks = new_world if unlocks.is_empty() else new_world+" · "+unlocks
	var progress := "Best cleared wave  %s" % int(c.best)
	if not str(receipt.get("world","")).is_empty() and mode!="daily":
		progress = "%s · Best wave %s" % [Worlds.name_of(receipt.world),receipt.get("world_best",receipt.cleared)]
	_text(progress,base.position+Vector2(4,651),21,LIGHT)
	var y := 688
	if not unlocks.is_empty():
		_wrap("Unlocked · "+unlocks,base.position+Vector2(4,y),w-8,20,TEAL,3)
		y+=72
	var names_equipped: Array[String] = []
	for mount in receipt.mounts:
		var id: String = mount.get("evolution","")
		names_equipped.append(Data.WEAPONS[mount.id].name if id.is_empty() else Data.EVOLUTIONS[id].name)
	_wrap("Weapons · "+" · ".join(names_equipped),base.position+Vector2(4,y),w-8,18,MUTE,2)
	var powers: Array[String] = []
	for id in receipt.powers:
		if Data.POWERS.has(id) and Data.POWERS[id].name not in powers:
			powers.append(Data.POWERS[id].name)
	if not powers.is_empty():
		_wrap("Powers · "+" · ".join(powers),base.position+Vector2(4,y+50),w-8,17,MUTE,2)
	var btn_y := base.position.y+891
	var forward := "research" if new_world.is_empty() else "worlds"
	_icon_button("receipt_research",["page",forward],Rect2(base.position.x,btn_y,w,67),
		"Visit Research" if forward=="research" else "World Map","book" if forward=="research" else "map","gold")
	var half := (w-12)/2
	_icon_button("receipt_home",["page","home"],Rect2(base.position.x,btn_y+79,half,57),"Headquarters","keep")
	var active: bool = not game.profile.state.get("active_id","").is_empty()
	_icon_button("same_seed",["page","daily"] if mode=="daily" else ["same_seed"],Rect2(base.position.x+half+12,btn_y+79,half,57),
		"Battle in Progress" if active else "Daily Challenge" if mode=="daily" else "Replay Same Seed","clock" if mode=="daily" else "play","navy",not active,20)
