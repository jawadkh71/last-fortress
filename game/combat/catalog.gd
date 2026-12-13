extends RefCounted

const HZ = 30
const MAX_ENEMIES = 144
const MAX_EVENTS = 384
const BASE_HEALTH = 300
const MOUNT_SIEGE_WAVE = 12
const MOUNT_SIEGE_REACH = 625
const MOUNT_SIEGE_HITS = 2
const MOUNT_SIEGE_JAM_TICKS = 5 * HZ
const MOUNT_WAVES = [1, 3, 6, 11]
const REPAIR_COSTS = [34, 54, 79]
const RECRUIT_COSTS = [0, 60, 90, 125]
const EVOLUTION_COST = 180
const EVOLUTION_RANKS = 4
const SPECIALIZED_RANK_COST = [0,0,18,35,55]
const ASSAULT_RANK_COST = [0,0,0,38,82]
const CONTENT_VERSION = 4
const LEGACY_POWERS = ["split","pierce","wide","aftershock","deep_freeze","brittle","masonry","salvage","medic","vanguard","brace","tripwire"]
const NEW_FAMILIES = ["lightning","flame","poison","mortar","laser"]
const ARENA_SIZE = Vector2(720, 788)
const CENTER = Vector2i(360, 405)
const LANES = [Vector2i(0, -381), Vector2i(255, -350), Vector2i(346, -78), Vector2i(315, 207), Vector2i(30, 365), Vector2i(-307, 255), Vector2i(-345, 13), Vector2i(-265, -300)]
const MOUNT_POSITIONS = [Vector2i(320, 389), Vector2i(405, 403), Vector2i(357, 333), Vector2i(363, 461)]

const WEAPONS = {
	"archer": {"name":"Archer", "description":"Quick arrows. Picks off scouts and exposed bosses.", "damage": 23, "interval": 18, "flight": 5, "radius": 0, "icon": "bow"},
	"cannon": {"name":"Cannon", "description":"Heavy shells. Clears groups in one blast.", "damage": 37, "interval": 65, "flight": 17, "radius": 78, "icon": "cannon"},
	"frost": {"name":"Frost Crystal", "description":"Chills groups. Repeated hits lock enemies in ice.", "damage": 11, "interval": 30, "flight": 8, "radius": 71, "icon": "frost"},
	"lightning": {"name":"Lightning Rod", "description":"Jumps between nearby enemies. Shatters frozen targets.", "damage":30,"interval":35,"flight":0,"radius":104,"icon":"bolt","cue":"Chains between enemies"},
	"flame": {"name":"Flamethrower", "description":"Burns a short cone and ignites poison.", "damage":19,"interval":17,"flight":0,"radius":192,"icon":"burst","cue":"Burns at close range"},
	"poison": {"name":"Poison Launcher", "description":"Coats groups in poison that wears them down over time.", "damage":14,"interval":35,"flight":12,"radius":74,"icon":"burst","cue":"Wears down groups"},
	"mortar": {"name":"Mortar", "description":"Lobs delayed, long-range shells into groups farther out.", "damage":62,"interval":76,"flight":29,"radius":96,"icon":"cannon","cue":"Bombards outer lanes"},
	"laser": {"name":"Arcane Laser", "description":"Penetrates targets in a line with a sustained beam.", "damage":31,"interval":28,"flight":0,"radius":32,"icon":"bolt","cue":"Pierces aligned enemies"}
}

const EVOLUTIONS = {
	"volley": {"family":"archer","name":"Volley Archer","description":"Fan arrows across up to three approaching enemies. Extra arrows from Split Shot stay capped."},
	"marksman": {"family":"archer","name":"Marksman","description":"Fire a deliberate piercing shot through lined-up enemies and prioritize exposed bosses."},
	"siege_cannon": {"family":"cannon","name":"Siege Cannon","description":"Fire less often and sweep a wider blast zone with full damage near its center."},
	"cluster": {"family":"cannon","name":"Cluster Cannon","description":"A primary shell sends two weaker bursts into nearby lanes."},
	"glacier": {"family":"frost","name":"Glacier","description":"Wide pulses freeze groups after fewer hits, with reduced damage."},
	"shatter_crystal": {"family":"frost","name":"Shatter Crystal","description":"Follow up against frozen enemies with an ice break, once per target per cooldown."},
	"storm_rod": {"family":"lightning","name":"Storm Rod","description":"Send lightning through up to six enemies with wider gaps between jumps."},
	"thunder_coil": {"family":"lightning","name":"Thunder Coil","description":"Charge every third strike into a powerful fork. Shorter normal chains."},
	"inferno": {"family":"flame","name":"Inferno","description":"Widen the flame cone to catch several lanes at the cost of reach."},
	"ember_jet": {"family":"flame","name":"Ember Jet","description":"Leave a patch of embers that burns enemies crossing it over the next few seconds."},
	"plague": {"family":"poison","name":"Plague","description":"A poisoned enemy's death passes a weaker dose to at most two nearby enemies."},
	"corrosion": {"family":"poison","name":"Corrosion","description":"Reduce armor on poisoned targets, making physical hits stronger."},
	"bombard": {"family":"mortar","name":"Bombard","description":"A heavier, slower shell covers a wider impact zone."},
	"scatter": {"family":"mortar","name":"Scatter Mortar","description":"Split each volley into three smaller shells with separated impact sites."},
	"prism": {"family":"laser","name":"Prism","description":"Split the beam into two short branches with a limited number of extra targets."},
	"sunbeam": {"family":"laser","name":"Sunbeam","description":"Hold a narrow beam on the same enemy and ramp up while it stays in line."}
}

const PATHS = {
	"archer":["volley","marksman"],"cannon":["siege_cannon","cluster"],"frost":["glacier","shatter_crystal"],
	"lightning":["storm_rod","thunder_coil"],"flame":["inferno","ember_jet"],"poison":["plague","corrosion"],
	"mortar":["bombard","scatter"],"laser":["prism","sunbeam"]
}

# Speed is the change in radial lane distance per tick at full movement speed.
const ENEMIES = {
	"infantry": {"name":"Shield Guard", "health": 43, "speed": 3, "armor": 0, "damage": 8, "gold": 7, "interval": 42},
	"scout": {"name":"Redcap Scout", "health": 33, "speed": 6, "armor": 0, "damage": 7, "gold": 7, "interval": 32},
	"armor": {"name":"Ironclad", "health": 113, "speed": 2, "armor": 8, "damage": 16, "gold": 13, "interval": 52},
	"swarm": {"name":"Brambleling", "health": 18, "speed": 5, "armor": 0, "damage": 4, "gold": 4, "interval": 34},
	"boss": {"name":"Briar Ram", "health": 775, "speed": 4, "armor": 4, "damage": 52, "gold": 78, "interval": 100},
	"shielded":{"name":"Palisade Guard","health":114,"speed":3,"armor":3,"damage":9,"gold":11,"interval":43,"first":12,"cost":3,"trait":"shield"},
	"ranged":{"name":"Thorn Slinger","health":72,"speed":3,"armor":0,"damage":9,"gold":9,"interval":95,"first":11,"cost":2,"trait":"ranged"},
	"regenerating":{"name":"Mossbound","health":139,"speed":2,"armor":1,"damage":11,"gold":12,"interval":49,"first":17,"cost":3,"trait":"regenerate"},
	"healer":{"name":"Briar Mender","health":75,"speed":3,"armor":1,"damage":5,"gold":13,"interval":55,"first":17,"cost":3,"trait":"healer"},
	"splitting":{"name":"Spore Husk","health":90,"speed":2,"armor":1,"damage":9,"gold":10,"interval":44,"first":12,"cost":2,"trait":"split"},
	"summoner":{"name":"Root Caller","health":134,"speed":2,"armor":1,"damage":7,"gold":14,"interval":43,"first":23,"cost":4,"trait":"summoner"},
	"flying":{"name":"Bramblewing","health":56,"speed":5,"armor":0,"damage":6,"gold":9,"interval":39,"first":15,"cost":2,"trait":"flying"},
	"stealth":{"name":"Veil Stalker","health":60,"speed":5,"armor":0,"damage":10,"gold":11,"interval":46,"first":18,"cost":2,"trait":"stealth"},
	"burrower":{"name":"Root Borer","health":94,"speed":4,"armor":1,"damage":12,"gold":12,"interval":46,"first":19,"cost":3,"trait":"burrow"},
	"explosive":{"name":"Powder Runner","health":40,"speed":5,"armor":0,"damage":11,"gold":10,"interval":60,"first":14,"cost":2,"trait":"explosive"},
	"frost_resist":{"name":"Rime Guard","health":128,"speed":3,"armor":4,"damage":12,"gold":12,"interval":48,"first":21,"cost":3,"trait":"frost_resist"},
	"fire_resist":{"name":"Cinder Shell","health":121,"speed":3,"armor":4,"damage":12,"gold":12,"interval":48,"first":22,"cost":3,"trait":"fire_resist"},
	"lightning_resist":{"name":"Storm Grounder","health":122,"speed":3,"armor":4,"damage":12,"gold":12,"interval":48,"first":23,"cost":3,"trait":"lightning_resist"},
	"siege":{"name":"Gatebreaker","health":171,"speed":2,"armor":7,"damage":23,"gold":17,"interval":108,"first":24,"cost":5,"trait":"siege"},
	"captain":{"name":"Briar Captain","health":149,"speed":3,"armor":6,"damage":14,"gold":16,"interval":50,"first":24,"cost":4,"trait":"captain"},
	"heavy":{"name":"Bark Juggernaut","health":213,"speed":2,"armor":6,"damage":19,"gold":17,"interval":56,"first":22,"cost":5,"trait":"heavy"},
	"queen":{"name":"Swarm Queen","health":1540,"speed":3,"armor":2,"damage":25,"gold":136,"interval":54},
	"ice_giant":{"name":"Ice Giant","health":1690,"speed":3,"armor":5,"damage":41,"gold":144,"interval":72},
	"wyrm":{"name":"Storm Wyrm","health":1545,"speed":5,"armor":2,"damage":34,"gold":148,"interval":60},
	"colossus":{"name":"Sand Colossus","health":1770,"speed":3,"armor":6,"damage":41,"gold":155,"interval":72},
	"alchemist":{"name":"Plague Alchemist","health":1515,"speed":3,"armor":3,"damage":27,"gold":149,"interval":61},
	"commander":{"name":"Shield Commander","health":1620,"speed":3,"armor":6,"damage":39,"gold":155,"interval":68},
	"titan":{"name":"Volcanic Titan","health":1900,"speed":3,"armor":6,"damage":42,"gold":166,"interval":70},
	"knight":{"name":"Corrupted Knight","health":1740,"speed":4,"armor":5,"damage":38,"gold":168,"interval":63},
	"guardian":{"name":"Ancient Guardian","health":1960,"speed":3,"armor":6,"damage":40,"gold":176,"interval":67}
}

# Each move lists its own tell, interrupt window, hit pattern and escalation.
const BOSS_MOVES = {
	"queen":[{"tell":"BROOD CALL","shape":"ring","wind":88,"hit":0,"action":"brood","add":"swarm","count":5,"stagger":14}, {"tell":"VENOM FAN","shape":"fan","wind":78,"hit":35,"action":"venom","stagger":17}],
	"ice_giant":[{"tell":"FROST SWEEP","shape":"fan","wind":94,"hit":42,"action":"frost","stagger":17}, {"tell":"ICE WALLS","shape":"ring","wind":86,"hit":0,"action":"brood","add":"frost_resist","count":2,"stagger":14}],
	"wyrm":[{"tell":"THUNDER DIVE","shape":"line","wind":73,"hit":45,"action":"flank","stagger":15}, {"tell":"FORKED STRIKE","shape":"fork","wind":87,"hit":50,"action":"shock","stagger":20}],
	"colossus":[{"tell":"EMERGENCE","shape":"ring","wind":93,"hit":43,"action":"flank","stagger":17}, {"tell":"SAND BREAK","shape":"fan","wind":86,"hit":49,"action":"shock","stagger":19}],
	"alchemist":[{"tell":"PLAGUE FLASK","shape":"ring","wind":82,"hit":24,"action":"venom","stagger":13}, {"tell":"SPORE RELEASE","shape":"fork","wind":87,"hit":0,"action":"brood","add":"splitting","count":3,"stagger":16}],
	"commander":[{"tell":"SHIELD WALL","shape":"fork","wind":92,"hit":0,"action":"brood","add":"shielded","count":3,"stagger":19}, {"tell":"BANNER CHARGE","shape":"line","wind":83,"hit":51,"action":"flank","stagger":22}],
	"titan":[{"tell":"LAVA VENTS","shape":"fork","wind":102,"hit":47,"action":"venom","stagger":18}, {"tell":"FURNACE SWEEP","shape":"fan","wind":87,"hit":57,"action":"shock","stagger":22}],
	"knight":[{"tell":"SHADOW DASH","shape":"line","wind":76,"hit":43,"action":"flank","stagger":16}, {"tell":"CROSS SLASH","shape":"fork","wind":80,"hit":55,"action":"flank","stagger":19}, {"tell":"LAST LUNGE","shape":"line","wind":74,"hit":50,"action":"shock","stagger":18}],
	"guardian":[{"tell":"WARD BEAM","shape":"line","wind":101,"hit":54,"action":"frost","stagger":21}, {"tell":"SEAL BREAK","shape":"ring","wind":104,"hit":47,"action":"shock","stagger":18}, {"tell":"SENTINEL CALL","shape":"fork","wind":91,"hit":0,"action":"brood","add":"armor","count":4,"stagger":19}]
}
const BOSS_ROTATION = ["queen","commander","ice_giant","wyrm","alchemist","colossus","titan","knight","guardian"]

const POWERS = {
	"split": {"name":"Split Shot", "description":"Every arrow sends a weaker shot at a second enemy.", "family":"archer", "cap":1, "icon":"bow"},
	"pierce": {"name":"Piercing Arrows", "description":"Arrows can punch through one enemy into the next.", "family":"archer", "cap":1, "icon":"bolt"},
	"wide": {"name":"Wide Blast", "description":"Cannon blasts reach 30% farther.", "family":"cannon", "cap":1, "icon":"cannon"},
	"aftershock": {"name":"Aftershock", "description":"Each shell leaves a smaller, delayed blast.", "family":"cannon", "cap":1, "icon":"burst"},
	"deep_freeze": {"name":"Deep Freeze", "description":"A full freeze holds 45% longer.", "family":"frost", "cap":1, "icon":"frost"},
	"brittle": {"name":"Brittle Ice", "description":"Frozen enemies take 20% more weapon damage.", "family":"frost", "cap":1, "icon":"frost"},
	"masonry": {"name":"Iron Masonry", "description":"Add 36 maximum health and repair that amount now.", "family":"", "cap":2, "icon":"shield"},
	"salvage": {"name":"Salvage", "description":"The first six kills per wave give 2 bonus gold.", "family":"", "cap":1, "icon":"gold"},
	"medic": {"name":"Field Medic", "description":"Restore up to 22% of maximum health now.", "family":"", "cap":2, "icon":"repair"},
	"vanguard": {"name":"Vanguard Volley", "description":"Fire 30% faster for the next wave’s first 8 seconds.", "family":"", "cap":0, "icon":"bolt"},
	"brace": {"name":"Gate Brace", "description":"Cut the next wave’s first three fortress hits by 40%.", "family":"", "cap":0, "icon":"shield"},
	"tripwire": {"name":"Tripwire", "description":"Slow the first six arrivals of the next wave by 30%.", "family":"", "cap":0, "icon":"frost"},
	"jump":{"name":"Long Conductor","description":"Lightning can jump across 30% wider gaps.","family":"lightning","cap":1,"icon":"bolt","weight":3},
	"grounded":{"name":"Ground Loop","description":"The final lightning jump sparks into a nearby enemy.","family":"lightning","cap":1,"icon":"bolt","weight":2},
	"kindling":{"name":"Dry Kindling","description":"Burns last an extra second.","family":"flame","cap":1,"icon":"burst","weight":3},
	"flare":{"name":"Flash Heat","description":"Flame hits deal extra damage against enemies already burning.","family":"flame","cap":1,"icon":"burst","weight":2},
	"toxicity":{"name":"Thick Venom","description":"Poison ticks hit harder against armored enemies.","family":"poison","cap":1,"icon":"burst","weight":2},
	"linger":{"name":"Lingering Dose","description":"Poison lasts an extra two seconds.","family":"poison","cap":1,"icon":"burst","weight":3},
	"ranging":{"name":"Ranging Crew","description":"Mortar shells land about a third sooner.","family":"mortar","cap":1,"icon":"cannon","weight":3},
	"shrapnel":{"name":"Loose Shrapnel","description":"Bombs throw one fragment into a nearby enemy beyond the impact.","family":"mortar","cap":1,"icon":"burst","weight":2},
	"wide_lens":{"name":"Wide Lens","description":"The laser's line catches enemies farther from its center.","family":"laser","cap":1,"icon":"bolt","weight":3},
	"pulse":{"name":"Prismatic Pulse","description":"Every third beam sends a weaker spark to a nearby enemy.","family":"laser","cap":1,"icon":"bolt","weight":2},
	"permafrost":{"name":"Permafrost","description":"Lingering frost slows enemies a little longer after each hit.","family":"frost","cap":1,"icon":"frost","weight":2},
	"static_frost":{"name":"Static Frost","description":"A lightning shatter can chip two nearby targets.","family":"","needs":["frost","lightning"],"cap":1,"icon":"frost","weight":2},
	"caustic_fire":{"name":"Caustic Fire","description":"Igniting poison also singes one nearby enemy.","family":"","needs":["flame","poison"],"cap":1,"icon":"burst","weight":2},
	"cracked_plate":{"name":"Cracked Plate","description":"Poison slightly weakens armor even without an evolution.","family":"poison","cap":1,"icon":"shield","weight":2},
	"quick_thaw":{"name":"Quick Thaw","description":"Enemies take a shard hit when they thaw from a freeze.","family":"frost","cap":1,"icon":"frost","weight":2},
	"ember_feed":{"name":"Ember Feed","description":"Kills on burning targets briefly accelerate all mounts.","family":"flame","cap":1,"icon":"bolt","weight":2},
	"slow_strike":{"name":"Slow Strike","description":"Hits against slowed enemies deal 12% more damage.","family":"frost","cap":1,"icon":"bolt","weight":2},
	"first_strike":{"name":"First Strike","description":"The first hit against each enemy deals 20% more damage.","family":"","cap":1,"icon":"bow","weight":2},
	"close_quarters":{"name":"Close Quarters","description":"Deal 18% more damage close to the keep. Exclusive with Long Watch.","family":"","cap":1,"icon":"shield","weight":2,"excludes":"long_watch"},
	"long_watch":{"name":"Long Watch","description":"Deal 16% more damage in the outer lanes. Exclusive with Close Quarters.","family":"","cap":1,"icon":"bow","weight":2,"excludes":"close_quarters"},
	"last_stand":{"name":"Last Stand","description":"Fire 18% faster below 40% keep health.","family":"","cap":1,"icon":"bolt","weight":2},
	"duelist":{"name":"Duelist","description":"Fire 14% faster while at most three threats remain.","family":"","cap":1,"icon":"bow","weight":2},
	"bulwark":{"name":"Oak Bulwark","description":"Take 3 less damage on each minor hit after a short guard cooldown.","family":"","cap":1,"icon":"shield","weight":2},
	"reserve_repair":{"name":"Reserve Repair","description":"Unlock a fourth repair charge for 104 gold.","family":"","cap":1,"icon":"repair","weight":2,"minimum":10},
	"bounty":{"name":"Captain's Bounty","description":"Elite, siege, and boss kills give extra gold.","family":"","cap":1,"icon":"gold","weight":2},
	"rebate":{"name":"Workshop Rebate","description":"The first rank purchase each wave costs 20% less.","family":"","cap":1,"icon":"gold","weight":3},
	"savings":{"name":"Treasury Interest","description":"Earn 10 gold on a wave clear if you end it with at least 60.","family":"","cap":1,"icon":"gold","weight":2},
	"quartermaster":{"name":"Quartermaster","description":"Evolutions cost 30 less gold per mount.","family":"","cap":1,"icon":"gold","weight":2,"minimum":10}
}

const REACTIONS = {
	"lightning_shatter":{"cooldown":75,"primary_percent":48,"splash_cap":2},
	"combustion":{"cooldown":90,"primary_percent":36,"splash_cap":1},
	"armor_reduction":{"duration":150,"percent_cap":40}
}

static func is_boss(id: String) -> bool:
	return id == "boss" or BOSS_MOVES.has(id)

static func power_group(id: String) -> String:
	if id in ["masonry","medic","brace","bulwark","reserve_repair"]:
		return "Defense"
	if id in ["salvage","bounty","rebate","savings","quartermaster"]:
		return "Economy"
	if id in ["tripwire","permafrost","static_frost","caustic_fire","cracked_plate","quick_thaw","ember_feed","slow_strike"]:
		return "Status"
	return "General" if POWERS[id].family.is_empty() else "Weapon"

const TEMPORARY = ["vanguard", "brace", "tripwire"]
const WAVE_SECONDS = [14, 14, 15, 16, 16, 17, 17, 18, 18, 20, 23, 24, 24, 24, 24, 25, 25, 26, 26, 28, 26, 27, 27, 27, 28, 29, 29, 30, 30, 30]
const OPENING_PACKS = [
	["infantry", "infantry", "infantry", "infantry", "infantry"],
	["infantry", "scout", "infantry", "infantry", "scout", "scout"],
	["infantry", "infantry", "swarm", "swarm", "swarm", "scout", "infantry", "scout", "scout"],
	["armor", "infantry", "infantry", "scout", "swarm", "swarm", "swarm", "infantry", "swarm", "scout"],
	["infantry", "armor", "swarm", "swarm", "scout", "swarm", "infantry", "scout", "infantry", "infantry", "swarm"]
]

static func wave_seconds(wave: int) -> int:
	return WAVE_SECONDS[mini(wave - 1, WAVE_SECONDS.size() - 1)]

static func upgrade_cost(mount: Dictionary, stat: String) -> int:
	var rank: int = mount[stat]
	return 24 + rank * 15 + maxi(0, rank - 2) * 11 + (7 if stat == "tempo" and rank > 0 else 0)

static func rank_cap() -> int:
	return 5
