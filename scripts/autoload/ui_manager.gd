extends Node
var phone_open := false
func show_banner(_t, _c = Color.WHITE): pass
func show_report(_t, _l): pass
func add_blip(_id, _t, _icon = "", _c = Color.WHITE, _life = 0.0): pass
func remove_blip(_id): pass
func fade(cb: Callable): cb.call()
func confirm(_t, cb: Callable): cb.call()
func open_shop(_k): pass
func open_bank(): pass
func open_wardrobe(_s): pass
func open_property(_id): pass
func open_stash(_id): pass
func open_planning(): pass
func open_contact(_f): pass
func open_business(_b): pass
func open_customs(_v): pass
func open_respray(_v): pass
func open_dealer(_s): pass
func open_impound(_s): pass
func open_jobs(_s): pass
func open_garage(_p, _s): pass
func open_boot(_v): pass
