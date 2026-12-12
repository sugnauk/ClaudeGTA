class_name DataDB
extends RefCounted
## Loads every Resource in a res://data/ sub-folder, keyed by its `id`.
## Uses ResourceLoader.list_directory so it also works in exported builds.

static var _cache := {}

static func load_dir(sub: String) -> Dictionary:
	if _cache.has(sub):
		return _cache[sub]
	var out := {}
	var dir := "res://data/" + sub + "/"
	for f in ResourceLoader.list_directory(dir):
		if f.ends_with("/"):
			continue
		var path := dir + f.trim_suffix(".remap")
		if not (path.ends_with(".tres") or path.ends_with(".res")):
			continue
		var r = load(path)
		if r and "id" in r:
			out[r.id] = r
	_cache[sub] = out
	return out
