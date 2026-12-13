extends RefCounted

const RANK_COSTS = [8, 18, 36, 64]
const GROUPS = ["Offense", "Defense", "Economy", "Utility"]
const RESEARCH = {
	"damage":{"name":"Tempered Steel","group":0,"line":"Weapon damage","unit":"%","unit_step":3},
	"tempo":{"name":"Drill Master","group":0,"line":"Attack speed","unit":"%","unit_step":3},
	"area":{"name":"Siege Geometry","group":0,"line":"Blast and pulse radius","unit":"%","unit_step":3},
	"stagger":{"name":"Breach Tactics","group":0,"line":"Damage toward boss staggers","unit":"%","unit_step":5},
	"health":{"name":"Stone Foundations","group":1,"line":"Starting fortress health","unit":" HP","unit_step":10},
	"armor":{"name":"Gate Plating","group":1,"line":"Protection from contact hits","unit":"%","unit_step":5},
	"repair":{"name":"Masons' Guild","group":1,"line":"Health restored by each repair","unit":" pp","unit_step":2},
	"ward":{"name":"Opening Ward","group":1,"line":"Reduces damage from the first hit each wave","unit":" absorbed","unit_step":4},
	"capital":{"name":"War Chest","group":2,"line":"Starting run gold","unit":" gold","unit_step":3},
	"recruit":{"name":"Supply Charter","group":2,"line":"Gold saved on each new mount","unit":" gold","unit_step":3},
	"rebate":{"name":"Apprentice Smith","group":2,"line":"Gold saved on the first rank each run","unit":" gold","unit_step":4},
	"tribute":{"name":"Royal Bounty","group":2,"line":"Extra Royal Seals per boss, max 4 per run","unit":" Seals","unit_step":1},
	"reroll":{"name":"Field Council","group":3,"line":"One extra power reroll per run","unit":"","unit_step":1},
	"logistics":{"name":"Trade Routes","group":3,"line":"One extra advanced recruit starting at","unit":"","unit_step":1},
	"starter":{"name":"Armory Key","group":3,"line":"Choose an alternate starting weapon","unit":"","unit_step":1}
}

const FORTRESSES = {
	"wooden":{"name":"Wooden Keep","art":"keep","hp":300,"wave":0,"passive":"First repair costs 5 less gold.","tone":"eac18a","mark":"Oak and limestone"},
	"iron":{"name":"Iron Bastion","art":"fort_iron","hp":335,"wave":5,"passive":"The first three light hits each wave deal 3 less damage.","tone":"bdc9dd","mark":"Reinforced walls"},
	"frost_keep":{"name":"Frost Citadel","art":"fort_frost","hp":285,"wave":10,"passive":"The first six arrivals each wave are chilled.","tone":"9bdedc","mark":"Ice wards"},
	"storm":{"name":"Storm Spire","art":"fort_storm","hp":290,"wave":15,"passive":"Every 16 weapon attacks charge a two-target strike. Short cooldown.","tone":"c8b5fc","mark":"Copper conductors"},
	"ember":{"name":"Ember Stronghold","art":"fort_ember","hp":285,"wave":20,"passive":"Taking a hit ignites nearby ground, at most once every 8 seconds.","tone":"ffb18e","mark":"Banked furnaces"},
	"arcane":{"name":"Arcane Sanctum","art":"fort_arcane","hp":275,"wave":25,"passive":"One free power draft reroll per run.","tone":"dec0ff","mark":"Runic defenses"}
}
const WEAPON_WAVES = {"archer":0,"cannon":0,"frost":0,"lightning":5,"mortar":8,"poison":10,"flame":14,"laser":20}
const MILESTONES = {5:3,10:6,20:9,30:12}
const OFFLINE_CAP := 28800
const SEAL_UNITS := 7200
const STARTER_GRANT := 8

static func effect(id: String, rank: int) -> int:
	return int(RESEARCH[id].unit_step) * clampi(rank,0,4)

static func research_copy(id: String, rank: int) -> String:
	if rank == 0:
		return "Unresearched"
	match id:
		"reroll": return "1 reroll · %s gold" % ((4-rank)*6) if rank < 4 else "1 free reroll"
		"logistics": return "Extra recruit · wave %s" % [14,11,9,6][rank-1]
		"starter":
			return ["Cannon","Cannon and Frost","Basic and early weapons","All unlocked weapons"][rank-1]
	var d: Dictionary = RESEARCH[id]
	return "+%s%s" % [effect(id,rank),d.unit]
