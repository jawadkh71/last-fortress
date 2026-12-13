extends SceneTree

const Worlds = preload("res://game/progression/worlds.gd")
const Campaign = preload("res://game/progression/campaign.gd")
const Combat = preload("res://game/combat/session.gd")
const Runner = preload("res://game/qa/stage_four_verify.gd")
const Data = preload("res://game/combat/catalog.gd")

func _initialize() -> void:
	var cohorts := 6
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cohorts="): cohorts=int(arg.get_slice("=",1))
	var reports: Array = []
	var completed := 0
	for i in range(cohorts):
		var c := Campaign.empty()
		var state := {"campaign":c,"active_id":"","checkpoint":{},"best":0}
		var count := 0
		for id in Worlds.ORDER:
			var wins := false
			for attempt in range(4):
				var s := Combat.new()
				var style: String = ["artillery","control","artillery","control"][attempt]
				s.start(7418+i*351+attempt*17,true,Campaign.world_options(c,id))
				Runner.play(s,style,func():return s.cleared>=30)
				state.active_id = "%s/%s" % [id,attempt]
				Campaign.finalize(state,state.active_id,s.run_report(s.phase!="dead"))
				var row := {"world":id,"profile":i,"attempt":attempt+1,"clear":s.cleared,"hp":s.hp,"bosses":s.metrics.boss_kills,
					"first_boss_seconds":snappedf(float(s.metrics.boss1)/Data.HZ,.1),"minutes":snappedf(float(s.tick)/(60*Data.HZ),.01),"royal_seals":c.last_receipt.total}
				print("RUN ",JSON.stringify(row))
				reports.append(row)
				for node in ["health","damage","tempo","capital","repair","armor","area","recruit","stagger","ward","rebate","logistics"]:
					Campaign.research(c,node,int(c.research.get(node,0)))
				if Campaign.owns_fortress(c,"iron"): c.fortress = "iron"
				if s.cleared>=30:
					wins = true
					count += 1
					break
			if not wins: break
		completed += int(count==5)
	var dailies := []
	for d in range(22000,22014):
		var result := {}
		for style in ["artillery","control"]:
			var offer := Worlds.daily(d)
			var s := Combat.new()
			s.start(offer.seed,true,Campaign.world_options(Campaign.empty(),"frontier","daily",offer))
			Runner.play(s,style,func():return false)
			result[style]={"stage":s.cleared,"completed":s.phase=="complete"}
		print("DAILY ",Worlds.daily(d).id," ",JSON.stringify(result))
		dailies.append(result)
	var file := FileAccess.open("res://work/stage4-balance.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"campaign":reports,"dailies":dailies,"complete_profiles":completed,"profiles":cohorts},"  "))
	print("STAGE FOUR BALANCE ",completed,"/",cohorts," complete campaigns; ",reports.size()," campaign battles and ",dailies.size()*2," daily battles.")
	quit(int(completed==0))
