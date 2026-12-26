extends RefCounted
## Only the CPU uses these knobs. Distances are in arena units. Each fighter has
## a preferred spacing, approach/air/feint frequency and relative move weights.
const STYLES := {
	"tanjiro": {"space": 76, "run": 16, "jump": 14, "bait": 28,
		"weights": {"5A": 155, "6C": 170, "214B": 120}},
	"zenitsu": {"space": 94, "run": 32, "jump": 10, "bait": 36,
		"weights": {"236A": 155, "3C": 130, "214B": 155, "6C": 160}},
	"nezuko": {"space": 38, "run": 34, "jump": 28, "bait": 9,
		"weights": {"5B": 310, "6D": 190, "3D": 150, "214B": 135}},
	"akaza": {"space": 84, "run": 16, "jump": 11, "bait": 24,
		"weights": {"5A": 160, "6B": 125, "214B": 170, "623A": 140, "236A": 135}},
	"inosuke": {"space": 50, "run": 38, "jump": 18, "bait": 15,
		"weights": {"6B": 210, "3C": 165, "2B": 135, "214B": 150}},
	"yor": {"space": 116, "run": 12, "jump": 26, "bait": 34,
		"weights": {"236C": 155, "3C": 140, "214B": 120}},
	"lucy": {"space": 132, "run": 10, "jump": 10, "bait": 37,
		"weights": {"236C": 170, "3C": 175, "214B": 165}},
	"claude": {"space": 206, "run": 5, "jump": 7, "bait": 34,
		"weights": {"236A": 210, "236C": 400, "3C": 150, "6B": 80}},
}

## Integer percentages, except for tick counts. Fractional levels interpolate
## the same anchors for longer ladders, without changing combat or the roster.
const CURVE := {
	"reaction": [12, 10, 8],
	"think": [8, 6, 4],
	"gap": [24, 17, 11],
	"guard": [53, 74, 88],
	"anti_air": [27, 54, 78],
	"counter": [30, 65, 91],
	"wary": [33, 33, 33],
	# Awakening over a fallen opponent, rather than meeting the wake-up.
	"ascend": [50, 50, 50],
	"escape": [0, 9, 30],
	"confirm": [63, 88, 98],
	"spend": [32, 57, 79],
	"adapt": [0, 40, 100],
}

static func tuning(level: float) -> Dictionary:
	var points := clampi(roundi(level * 100), 100, 300) - 100
	var index := mini(1, points / 100)
	var fraction := points - index * 100
	var result := {}
	for key: String in CURVE:
		var values: Array = CURVE[key]
		result[key] = (int(values[index]) * (100 - fraction) + int(values[index + 1]) * fraction + 50) / 100
	return result
