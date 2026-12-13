extends RefCounted

const Worlds = preload("res://game/progression/worlds.gd")
const TROPHIES := [
	["first_battle","First Stand","Complete a battle with at least one wave cleared.","battles",1],
	["five","Hold the Line","Clear wave 5 in a campaign battle.","wave",5],
	["ten","Siege Breaker","Clear wave 10 in a campaign battle.","wave",10],
	["twenty","Second Banner","Clear wave 20 in a campaign battle.","wave",20],
	["thirty","Last Banner","Clear wave 30 in a campaign battle.","wave",30],
	["hundred","Warden","Defeat 100 enemies in completed campaign runs.","kills",100],
	["five_hundred","Veteran","Defeat 500 enemies in completed campaign runs.","kills",500],
	["two_thousand","Defender of the Realm","Defeat 2,000 enemies in completed campaign runs.","kills",2000],
	["first_boss","Over the Ramparts","Defeat a campaign boss.","bosses",1],
	["nine_bosses","Boss Hunter","Defeat nine campaign bosses in total.","bosses",9],
	["frontier","Forester","Clear Emerald Frontier.","worlds",1],
	["dunes","Sand Marshal","Clear Sunscar Dunes.","worlds",2],
	["frostpeak","Peak Warden","Clear Frostpeak.","worlds",3],
	["emberlands","Ash Walker","Clear Emberlands.","worlds",4],
	["hollow","Crown Restored","Clear the Hollow Kingdom.","worlds",5],
	["arms_two","Combined Arms","Use two different weapon families in completed campaign runs.","arms",2],
	["arms_five","Quartermaster","Use five weapon families in completed campaign runs.","arms",5],
	["arms_eight","Full Arsenal","Use all eight weapon families in completed campaign runs.","arms",8],
	["path_one","First Evolution","Complete a campaign run with an evolved mount.","paths",1],
	["path_four","Paths of Power","Complete campaign runs with four different evolutions.","paths",4],
	["path_eight","Weaponsmith","Complete campaign runs with eight different evolutions.","paths",8],
	["keeps_three","Master Builder","Clear a wave with three different fortresses across campaign runs.","keeps",3],
	["keeps_six","Crown Architect","Clear a wave with all six fortresses across campaign runs.","keeps",6],
	["daily_one","Dawn Challenge","Complete one rewarded Daily Challenge.","daily",1],
	["daily_five","Five Dawns","Complete five different rewarded Daily Challenges.","daily",5],
	["endless","Beyond the Ladder","Clear wave 36 in any world.","endless",36],
	["discovery_ten","Field Notes","Discover ten enemies or bosses.","seen",10],
	["discovery_all","Bestiary Complete","Discover all 30 enemies and bosses.","seen",30]
]

# One behavior and one tactical response per enemy. The locked card shows only its silhouette.
const FIELD_NOTES := {
	"infantry":["Steady foot troops cross the nearest route.","Archer fire handles isolated guards."],
	"scout":["Fast runners punish slow volleys.","Use rapid fire or a slowing pulse."],
	"armor":["Thick armor softens physical hits.","Frost, lightning and other magic ignore armor."],
	"swarm":["Small attackers arrive in packs.","Group them with Frost and use splash damage."],
	"shielded":["A guarded front absorbs the first hits.","Fast repeated hits strip the guard."],
	"ranged":["Stops outside contact range to aim.","Long-range or fast weapons interrupt the push."],
	"regenerating":["Recovers health if left alone.","Keep damage on the same target."],
	"healer":["Heals nearby members of its formation.","Splash or chain attacks reach the support line."],
	"splitting":["Breaks into small enemies on defeat.","Hold a second splash attack for the split."],
	"summoner":["Calls a limited escort into its lane.","Damage the group before it approaches the keep."],
	"flying":["Moves quickly and takes shorter routes.","Fast projectiles and wide pulses cover the approach."],
	"stealth":["Stays veiled until it nears the fortress.","Wide blasts reveal targets before contact."],
	"burrower":["Emerges close to the gate.","Keep short-range control across multiple lanes."],
	"explosive":["Deals a heavy blast on contact.","Slow it or destroy it well outside the gate."],
	"frost_resist":["Resists freeze and recovers rapidly.","Combine Frost with direct damage from another family."],
	"fire_resist":["Reduces damage from flame.","Favor artillery, lightning or poison in mixed waves."],
	"lightning_resist":["Reduces lightning damage.","Pair lightning with physical or elemental attacks."],
	"siege":["Stops to prepare a heavy ranged hit.","Use sustained damage before the siege warning expires."],
	"captain":["Supports nearby advancing units.","Attack its group with splash or chain weapons."],
	"heavy":["High health buys time for smaller attackers.","Use armor-piercing weapons and keep a repair ready."],
	"boss":["Braces for a charge on a marked lane.","Focus fire during the brace to stagger the ram."],
	"queen":["Spawns a brood and sweeps a venom fan.","Save splash for the brood and fire during her tell."],
	"ice_giant":["Alternates a frost fan and ice guard summons.","Use a non-Frost damage source and watch the fan."],
	"wyrm":["Dives down a lane and forks lightning.","Keep coverage on opposing lanes and stagger the dive."],
	"colossus":["Emerges under cover then sweeps a fan.","Wide attacks reveal the approach. Fire during the tell."],
	"alchemist":["Spreads venom and releases splitting escorts.","Clear the escorts with area damage."],
	"commander":["Summons a shield wall and charges behind it.","Strip the wall with fast or chaining attacks."],
	"titan":["Marks vents before a heavy furnace sweep.","Use non-Flame damage and time repairs after the hit."],
	"knight":["Dashes between lanes before a cross slash.","Cover more than one lane and stagger the lunge."],
	"guardian":["Alternates beam, shock ring, and sentinels.","Control the sentinels and concentrate on its warning window."]
}

static func career() -> Dictionary:
	return {"battles":0,"bosses":0,"kills":0,"daily":0,"arms":{},"paths":{},"keeps":{}}

static func discover(c: Dictionary, seen: Dictionary, defeated: Dictionary) -> void:
	for key in seen:
		if FIELD_NOTES.has(key) and not c.discovered.has(key):
			c.discovered[key] = 1
	for key in defeated:
		if FIELD_NOTES.has(key):
			c.discovered[key] = 2

static func register(c: Dictionary, report: Dictionary) -> void:
	if int(report.cleared) <= (30 if report.get("mode","") == "endless" else 0):
		return
	var history: Dictionary = c.career
	history.battles += 1
	history.kills += int(report.get("kills",0))
	history.bosses += int(report.get("bosses",0))
	history.keeps[report.get("fortress","wooden")] = true
	for mount in report.get("mounts",[]):
		history.arms[mount.id] = true
		var path: String = mount.get("evolution","")
		if not path.is_empty(): history.paths[path] = true

static func progress(c: Dictionary, key: String) -> int:
	match key:
		"wave","endless": return int(c.best)
		"worlds":
			var count := 0
			for id in Worlds.ORDER:
				count += int(Worlds.best(c,id)>=30)
			return count
		"seen": return c.discovered.size()
		"arms","paths","keeps": return c.career[key].size()
	return int(c.career.get(key,0))

static func award(c: Dictionary) -> Dictionary:
	var new_items: Array[String] = []
	for def in TROPHIES:
		if not c.achievements.has(def[0]) and progress(c,def[3]) >= int(def[4]):
			c.achievements[def[0]] = true
			new_items.append(def[1])
	return {"seals":new_items.size()*2,"new":new_items}
