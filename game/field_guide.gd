extends RefCounted

const Data = preload("res://game/combat/catalog.gd")
const Worlds = preload("res://game/progression/worlds.gd")

const TOPICS := {
	"start":["start","Tap Start Run","Defend the keep and spend the gold you earn.","play"],
	"opening":["","Watch your weapons fire","They aim for you. Defeat enemies to earn gold.","bow"],
	"upgrade":["rank_power","Tap Damage","Spend your first gold to hit harder.","bolt"],
	"mount":["mount_1","Tap Mount II","Open the empty slot to see weapon choices.","keep"],
	"repair":["repair","Tap Repair","Spend gold to restore the keep's health.","repair"],
	"draft":["","Tap one power to continue","","burst"],
	"rush":["","Prepare for a rush","Cannon hits groups. Frost Crystal slows them.","target"],
	"boss":["","Watch the marked lane","Hits during the warning can stagger the boss.","target"],
	"speed":["speed","Tap 1× for faster combat","Tap it again whenever you want to slow down.","clock"],
	"evolution":["evolution_view","Tap Evolve","Choose a permanent path for this weapon.","bolt"],
	"research":["receipt_research","Open Research","Spend Royal Seals on upgrades for future runs.","book"],
	"research_buy":["","Buy a permanent upgrade","","shield"],
	"armory":["nav_armory","Tap Armory","Pick a weapon to try at the training range.","bow"],
	"fortresses":["nav_fortress","Tap Fortresses","Compare keeps and equip one for the next run.","keep"],
	"worlds":["worlds","Tap World Map","See what each region needs to unlock.","map"],
	"daily":["daily","Tap Daily Challenge","Try today's rule and earn a one-time reward.","clock"]
}

static func migrate(profile: Dictionary) -> void:
	var previous = profile.get("guide",{})
	if previous is Dictionary and previous.get("seen") is Dictionary and previous.get("enabled") is bool:
		return
	profile.guide = {"enabled":true,"seen":{}}
	var c: Dictionary = profile.campaign
	var checkpoint: Dictionary = profile.get("checkpoint",{})
	var experienced: bool = int(c.get("runs",0))>0 or int(c.best)>0 or not checkpoint.is_empty()
	if experienced:
		finish(profile,"start")
		finish(profile,"opening")
	if int(c.best)>=3 or checkpoint.get("mounts",[]).size()>1:
		finish(profile,"upgrade")
		finish(profile,"mount")
	if int(c.best)>=5 or not checkpoint.get("history",[]).is_empty(): finish(profile,"draft")
	if int(c.best)>=10 or profile.speed_unlocked: finish(profile,"boss")
	if int(profile.get("battle_speed",1))==2: finish(profile,"speed")
	if int(checkpoint.get("repairs",0))>0: finish(profile,"repair")
	if not c.research.is_empty():
		finish(profile,"research")
		finish(profile,"research_buy")
	for mount in checkpoint.get("mounts",[]):
		if not str(mount.get("evolution","")).is_empty(): finish(profile,"evolution")

static func active(profile: Dictionary, id: String) -> bool:
	return profile.guide.enabled and not profile.guide.seen.has(id)

static func finish(profile: Dictionary, id: String) -> bool:
	if not TOPICS.has(id) or profile.guide.seen.has(id):
		return false
	profile.guide.seen[id] = true
	return true

static func infer_battle_actions(profile: Dictionary, simulation) -> void:
	if simulation.tick>=Data.HZ*11 or simulation.metrics.upgrade>=0: finish(profile,"opening")
	if simulation.metrics.upgrade>=0 or simulation.mounts[0].power>0 or simulation.mounts[0].tempo>0: finish(profile,"upgrade")
	if simulation.mounts.size()>1: finish(profile,"mount")
	if simulation.repairs>0: finish(profile,"repair")
	if not simulation.history.is_empty(): finish(profile,"draft")
	if simulation.cleared>=6: finish(profile,"rush")
	if simulation.metrics.boss_kills>0: finish(profile,"boss")
	for mount in simulation.mounts:
		if not str(mount.get("evolution","")).is_empty(): finish(profile,"evolution")

static func battle(profile: Dictionary, s, overlay: String) -> String:
	if not profile.guide.enabled or s.run_mode!="campaign":
		return ""
	if s.phase=="draft":
		return "draft" if active(profile,"draft") else ""
	if s.phase!="battle" or not overlay.is_empty():
		return ""
	if active(profile,"boss") and s.enemies.any(func(e): return e.boss):
		return "boss"
	if active(profile,"repair") and s.hp<=s.max_hp*.8 and s.repairs<s.repair_limit() and s.gold>=s.repair_price():
		return "repair"
	if active(profile,"upgrade") and s.gold>=s.rank_price(0,"power") and s.mounts[0].power==0 and s.mounts[0].tempo==0:
		return "upgrade"
	if active(profile,"mount") and s.mounts.size()==1 and s.available_slots()>1 and s.gold>=s.recruit_cost():
		return "mount"
	if active(profile,"evolution") and s.cleared>=10:
		for i in range(s.mounts.size()):
			if s.evolution_reason(i).is_empty(): return "evolution"
	if profile.speed_unlocked and active(profile,"speed") and not s.enemies.any(func(e): return e.boss):
		return "speed"
	if s.wave==6 and active(profile,"rush") and int(s.campaign_rules.get("balance_rules",4))>=Worlds.RUSH_BALANCE:
		return "rush"
	if active(profile,"opening") and s.tick<Data.HZ*11:
		return "opening"
	return ""

static func headquarters(profile: Dictionary, page: String) -> String:
	var c: Dictionary = profile.campaign
	match page:
		"receipt":
			if not c.last_receipt.is_empty() and int(c.last_receipt.total)>0 and active(profile,"research"): return "research"
		"research":
			if int(c.seals)>=8 and active(profile,"research_buy"): return "research_buy"
		"home":
			if profile.get("active_id","")!="" : return ""
			if active(profile,"start"): return "start"
			if int(c.seals)>=8 and c.research.is_empty() and active(profile,"research"): return "research"
			if int(c.runs)>0 and active(profile,"armory"): return "armory"
			if int(c.best)>=5 and active(profile,"fortresses"): return "fortresses"
			if int(c.best)>=10 and active(profile,"worlds"): return "worlds"
			if int(c.best)>=5 and active(profile,"daily"): return "daily"
	return ""
