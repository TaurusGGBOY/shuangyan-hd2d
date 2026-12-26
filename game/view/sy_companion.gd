extends RefCounted
## Source slots refer to party members, not their costumes. The lower
## episode reuses the yh_* stats and the first walk clip for Li Ji.
const TEAM := ["yh", "lj", "hh", "wj", "yx"]
const NAMES := {"yh":"摇红", "lj":"李吉", "hh":"慧慧", "wj":"猎户姑娘", "yx":"摇红"}

static func actor(stage: Variant) -> String:
	if stage.part == "part1":
		return "yh"
	return TEAM[clampi(int(stage.root.fields.get("jiaose2", 1)), 0, 4)]

static func source_role(key: String) -> String:
	return "yh" if key == "lj" else key

static func voice(key: String) -> String:
	return "yh" if key == "yx" else key
