class_name BelchTable
extends Resource

@export var entries: Array[BelchEntry] = [] ## Everything the belch can shoot.

## Picks one entry at random, favoring higher weights.
## [param rng] The random source to use, so a seeded boss stays reproducible.
## [return] The chosen entry.
func pick(rng: RandomNumberGenerator) -> BelchEntry:
	assert(not entries.is_empty(), "BelchTable has no entries")
	var total: float = 0.0
	for entry: BelchEntry in entries:
		total += entry.weight
	var roll: float = rng.randf() * total
	for entry: BelchEntry in entries:
		roll -= entry.weight
		if roll <= 0.0:
			return entry
	return entries.back()
