extends RefCounted
## The parts a mech is built from, and what each does.

## How it gets about.
const LEGS := {
	"skate": {"name": "SKATE LEGS", "speed": 13.0, "accel": 22.0, "armour": 120, "mass": 1.0, "dash": true, "fly": 1.0,
		"about": "SLIM LEGS ON THRUSTERS. FAST, FLIES, DODGES"},
	"tread": {"name": "TANK TREADS", "speed": 6.5, "accel": 10.0, "armour": 260, "mass": 1.6, "dash": false, "fly": 0.0,
		"about": "SLOW AND HEAVY. TAKES A BEATING. CAN'T FLY"},
	"hover": {"name": "HOVER BASE", "speed": 10.0, "accel": 14.0, "armour": 160, "mass": 1.1, "dash": true, "fly": 0.8,
		"about": "FLOATS ON THRUSTERS. SLIDES SIDEWAYS"},
}
## The body: how much it takes.
const CORES := {
	"light": {"name": "LIGHT CORE", "hp": 300, "mass": 0.8, "w": 1.4, "h": 1.1},
	"medium": {"name": "MEDIUM CORE", "hp": 420, "mass": 1.0, "w": 1.7, "h": 1.25},
	"heavy": {"name": "HEAVY CORE", "hp": 560, "mass": 1.3, "w": 2.1, "h": 1.4},
}
## The pilot chip: its personality - how it fights. range: how far it likes
## to be (x its guns' liking); strafe: how often it switches; dash: how often
## it dodges; fly: how keen to take to the air; cautious: backs off when hurt.
const CHIPS := {
	"skirmish": {"name": "SKIRMISH CHIP", "about": "HIT AND RUN: IN TO FIRE, BACK OUT", "range": 1.0, "strafe": 1.0, "dash": 1.4, "fly": 0.0, "swing": true, "cover": 0.6},
	"brawler": {"name": "BRAWLER CHIP", "about": "WANTS IT CLOSE. CHARGES IN", "range": 0.45, "strafe": 1.3, "dash": 1.5, "fly": -0.5, "cover": 0.0},
	"marksman": {"name": "MARKSMAN CHIP", "about": "HANGS BACK AT LONG RANGE. PATIENT", "range": 1.35, "strafe": 0.55, "dash": 0.8, "fly": 0.0, "cover": 1.0},
	"bulwark": {"name": "BULWARK CHIP", "about": "CAUTIOUS. BACKS OFF WHEN HURT", "range": 1.05, "strafe": 0.8, "dash": 0.9, "fly": -0.3, "cautious": true, "cover": 0.8},
	"ace": {"name": "SKY ACE CHIP", "about": "LOVES THE AIR. FLIES WHENEVER IT CAN", "range": 0.9, "strafe": 1.1, "dash": 1.2, "fly": 1.0, "cover": 0.3},
}
## The plating over the core's frame: how much it covers (its armour).
const PLATING := {
	"bare": {"name": "BARE FRAME", "armour": 0.8},
	"block": {"name": "BLOCK PLATING", "armour": 1.0},
	"faceted": {"name": "FACETED PLATING", "armour": 1.15},
}
## The head: its sensors (how well it aims).
const HEADS := {
	"visor": {"name": "VISOR HEAD", "aim": 1.0},
	"crest": {"name": "CREST HEAD", "aim": 1.15},
	"dome": {"name": "DOME HEAD", "aim": 0.9},
	"wedge": {"name": "WEDGE HEAD", "aim": 1.05},
}
## The eyes (any head can have any): a visor bar across, one eye, two
## under angled brows, a cluster (a big one and three small), odd ones.
const EYES := {
	"bar": {"name": "VISOR BAR"},
	"mono": {"name": "MONO-EYE"},
	"twin": {"name": "TWIN EYES"},
	"cluster": {"name": "CLUSTER EYES"},
	"odd": {"name": "ODD EYES"},
}
## The arms' frame: the shoulders' shape and how the arms hang.
const ARMS := {
	"swept": {"name": "SWEPT ARMS"},
	"block": {"name": "BLOCK ARMS"},
	"layered": {"name": "LAYERED ARMS"},
}
## Held in a hand.
const HAND := {
	"rifle": {"name": "RIFLE", "kind": "shell", "damage": 55, "cool": 0.9, "speed": 70.0, "spread": 0.02, "range": 26.0},
	"mg": {"name": "MACHINE GUN", "kind": "shell", "damage": 11, "cool": 0.11, "speed": 80.0, "spread": 0.05, "range": 18.0, "burst": 10, "reload": 1.6},
	"laser": {"name": "LASER", "kind": "beam", "damage": 85, "cool": 2.4, "spread": 0.012, "range": 34.0},
	"sword": {"name": "SWORD", "kind": "melee", "damage": 95, "cool": 1.3, "range": 3.6, "reach": 3.6},
	"lance": {"name": "LANCE", "kind": "melee", "damage": 125, "cool": 2.6, "range": 6.2, "reach": 6.2, "charge": true},
	"halberd": {"name": "HALBERD (2 HANDS)", "kind": "melee", "damage": 150, "cool": 2.0, "range": 4.8, "reach": 4.8, "two": true},
}
## The halberd's throw: a slash of energy flung off its blade.
const WAVE := {"name": "HALBERD WAVE", "kind": "wave", "damage": 45, "cool": 3.2, "speed": 34.0, "spread": 0.02, "range": 24.0}
## On the shoulder.
const SHOULDER := {
	"missiles": {"name": "MISSILE POD", "kind": "missile", "damage": 32, "cool": 4.2, "speed": 22.0, "salvo": 4, "range": 30.0},
	"cannon": {"name": "CANNON", "kind": "cannon", "damage": 130, "cool": 3.6, "speed": 48.0, "spread": 0.015, "range": 28.0, "splash": 3.0},
	"none": {"name": "NOTHING", "kind": "none"},
}
## Paint: main, second, the glow of its eyes and thrusters.
## Energy (the fuel cells): flying, dashes, jumps and lasers all draw on it;
## it charges back when they ease off.
const ENERGY := {"light": 120.0, "medium": 100.0, "heavy": 85.0}
const COST := {"fly": 20.0, "dash": 28.0, "jump": 18.0, "laser": 30.0}
const RECHARGE := 16.0

const SCHEMES := [
	["e4e6ec", "c63a32", "5ef0c8"],
	["3a5ab4", "e8c440", "ff7040"],
	["2e2e36", "d84a2a", "ff3050"],
	["e8e0c8", "3a7a4a", "70d0ff"],
	["7a2a8a", "e8e6ee", "f0e040"],
	["d8a020", "2a2a30", "60a0ff"],
	["a8b0bc", "5a6470", "ff9a30"],
	["c83a6a", "f0d8e0", "80ffe0"],
]
const SLOTS := ["legs", "core", "plating", "head", "eyes", "arms", "right", "left", "shoulder", "scheme", "chip"]

const CODENAMES := ["GRIMHOUND", "VALKYR", "IRONCLAD", "NIGHTJAR", "BRAWLER", "KESTREL", "MAULER", "SPECTRE", "RAMPART", "VORTEX",
	"HALBERD", "CINDER", "TALON", "BASTION", "WRAITH", "ORION"]


static func options(slot: String) -> Array:
	match slot:
		"legs":
			return LEGS.keys()
		"core":
			return CORES.keys()
		"head":
			return HEADS.keys()
		"plating":
			return PLATING.keys()
		"chip":
			return CHIPS.keys()
		"arms":
			return ARMS.keys()
		"eyes":
			return EYES.keys()
		"right", "left":
			return HAND.keys()
		"shoulder":
			return SHOULDER.keys()
	return range(SCHEMES.size())


static func part_name(slot: String, id) -> String:
	match slot:
		"legs":
			return LEGS[id].name
		"core":
			return CORES[id].name
		"head":
			return HEADS[id].name
		"plating":
			return PLATING[id].name
		"chip":
			return CHIPS[id].name
		"arms":
			return ARMS[id].name
		"eyes":
			return EYES[id].name
		"right", "left":
			return HAND[id].name
		"shoulder":
			return SHOULDER[id].name
	return "SCHEME %d" % (int(id) + 1)


static func random_build(rng: RandomNumberGenerator) -> Dictionary:
	var b := {}
	for slot in SLOTS:
		var opts := options(slot)
		b[slot] = opts[rng.randi() % opts.size()]
	if b.right == "halberd" or b.left == "halberd":  # (two hands)
		b.right = "halberd"
		b.left = "halberd"
	b.name = CODENAMES[rng.randi() % CODENAMES.size()]
	return b


static func default_build() -> Dictionary:
	return {"legs": "skate", "core": "medium", "plating": "faceted", "head": "visor", "eyes": "bar", "arms": "swept", "right": "rifle", "left": "mg", "shoulder": "missiles", "scheme": 0, "chip": "skirmish", "name": "ROOKIE"}


## The numbers, for the garage's bars.
static func stats(b: Dictionary) -> Dictionary:
	var hp: int = roundi(CORES[b.core].hp * PLATING[b.get("plating", "block")].armour) + LEGS[b.legs].armour
	var fire := 0.0
	for slot in ["right", "left"]:
		var w: Dictionary = HAND[b[slot]]
		fire += w.damage / w.cool * (0.6 if w.has("burst") else 1.0) * (0.5 if w.get("two", false) else 1.0)
	var sh: Dictionary = SHOULDER[b.shoulder]
	if sh.kind != "none":
		fire += sh.damage * sh.get("salvo", 1) / sh.cool
	return {"armour": hp, "speed": LEGS[b.legs].speed, "firepower": fire, "aim": HEADS[b.head].aim}
