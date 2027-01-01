extends RefCounted

# One instance per Ridge. No separate scene nodes or per-frame dispatch.
var ctx

func _init(session):
 ctx=session
