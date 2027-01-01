extends Node

# The update button. The newest files sit in a public GitHub folder with a list of
# what belongs to the game. Only what differs is fetched, every file is checked
# against the list before anything is replaced, and the old ones are kept until the
# new ones are all in place.
const REPO="BrianHebert/Ultimate_Hog_Hunter"
const LIST="manifest.json"
const KINDS=["gd","uid","bin","txt","tscn","tres","svg","import","json","cmd","md","godot","png","wav","ogg","gdshader","cfg"]
const LIMIT=80000000
var base="https://raw.githubusercontent.com/%s/"%REPO
var on=REPO!=""
var g
var state="idle"         # idle, looking, ready, fresh, loading, done, failed
var text=""
var news={}
var share=0.             # how much of the download is in
var restart=true         # tests switch this off
var root=ProjectSettings.globalize_path("res://")
var store=ProjectSettings.globalize_path("user://update")

func setup(game):
 g=game
 if on: look.call_deferred(true)

func build():
 var f=FileAccess.open(root.path_join("build.txt"),FileAccess.READ)
 return int(f.get_as_text()) if f else 0

func busy(): return state in ["looking","loading","done"]

func fetch(url,into="",most=LIMIT):
 var r=HTTPRequest.new()
 add_child(r)
 r.use_threads=true
 r.timeout=120. if into!="" else 15.
 r.body_size_limit=most
 if into!="": r.download_file=into
 if r.request(url)!=OK:
  r.queue_free()
  return null
 var back=await r.request_completed
 r.queue_free()
 if back[0]!=HTTPRequest.RESULT_SUCCESS or back[1]!=200: return null
 return back[3]

# A path from the list may only point inside the game folder, at the kind of file
# the game is made of, and never at the engine.
func safe(path):
 if not path is String or path=="" or path.length()>160 or path.begins_with("/") or ":" in path or "\\" in path or path.begins_with("runtime/"): return false
 for bit in path.split("/"): if bit in ["","..","."]: return false
 return path.get_extension().to_lower() in KINDS or path.get_file()=="LICENSE"

func proper(d):
 if not d is Dictionary or not d.get("files") is Dictionary or not d.get("build") is float or not d.get("at") is String or not d.at.is_valid_filename(): return false
 for p in d.files:
  var row=d.files[p]
  if not safe(p) or not row is Array or row.size()!=2 or not row[0] is String or row[0].length()!=64 or not row[1] is float: return false
 for p in d.get("gone",[]): if not safe(p): return false
 return true

func look(quiet=false):
 if not on or busy(): return
 state="looking"
 text="LOOKING FOR UPDATES"
 var raw=await fetch(base+"main/"+LIST+"?t=%d"%Time.get_unix_time_from_system(),"",2000000)
 var d=JSON.parse_string(raw.get_string_from_utf8()) if raw!=null else null
 if not proper(d):
  state="idle" if quiet else "failed"
  text="" if quiet else "COULD NOT REACH THE UPDATES"
  return
 news=d
 if int(d.build)>build():
  state="ready"
  text=String(d.get("note","")).left(120)
 else:
  state="fresh"
  text="YOU HAVE THE NEWEST VERSION"

func press():
 if busy(): return
 if g.party.peer!=null:
  text="LEAVE THE LOBBY FIRST"
  return
 if state=="ready": install()
 else: look()

func same(path,row):
 var at=root.path_join(path)
 return FileAccess.file_exists(at) and FileAccess.get_sha256(at)==row[0]

func fail(why):
 state="failed"
 text=why

func wipe(dir):
 var d=DirAccess.open(dir)
 if d==null: return
 for n in d.get_directories(): wipe(dir.path_join(n))
 for n in d.get_files(): d.remove(n)
 DirAccess.remove_absolute(dir)

func install():
 state="loading"
 share=0.
 text="GETTING THE NEW FILES"
 var list=[]
 var size=1.
 for p in news.files:
  if not same(p,news.files[p]):
   list.append(p)
   size+=news.files[p][1]
 if size>LIMIT: return fail("THE UPDATE IS TOO BIG")
 wipe(store)
 var got=0.
 for p in list:
  var to=store.path_join("new").path_join(p)
  DirAccess.make_dir_recursive_absolute(to.get_base_dir())
  var ok=false
  for tries in 3:
   if await fetch(base+news.at+"/"+p.uri_encode().replace("%2F","/"),to)!=null and FileAccess.file_exists(to) and FileAccess.get_sha256(to)==news.files[p][0]:
    ok=true
    break
  if not ok:
   wipe(store)
   return fail("THE DOWNLOAD FAILED. NOTHING WAS CHANGED")
  got+=news.files[p][1]
  share=got/size
 if g.party.peer!=null or not g.porch.home():
  state="ready"
  text="LEAVE THE LOBBY FIRST"
  return
 # All here and all correct. Swap, and put everything back if one will not go.
 var done=[]
 for p in list:
  var at=root.path_join(p)
  var old=store.path_join("old").path_join(p)
  DirAccess.make_dir_recursive_absolute(old.get_base_dir())
  DirAccess.make_dir_recursive_absolute(at.get_base_dir())
  var had=FileAccess.file_exists(at)
  if (had and DirAccess.copy_absolute(at,old)!=OK) or DirAccess.copy_absolute(store.path_join("new").path_join(p),at)!=OK or FileAccess.get_sha256(at)!=news.files[p][0]:
   done.append([p,had])
   for q in done:
    if q[1]: DirAccess.copy_absolute(store.path_join("old").path_join(q[0]),root.path_join(q[0]))
    else: DirAccess.remove_absolute(root.path_join(q[0]))
   return fail("COULD NOT WRITE THE FILES. NOTHING WAS CHANGED")
  done.append([p,had])
 for p in news.get("gone",[]):
  if not news.files.has(p) and FileAccess.file_exists(root.path_join(p)): DirAccess.remove_absolute(root.path_join(p))
 wipe(store)
 state="done"
 text="%d FILES UPDATED   /   RESTARTING"%list.size()
 g.profile.save()
 if not restart: return
 await get_tree().create_timer(1.2).timeout
 OS.create_process(OS.get_executable_path(),["--path",root])
 get_tree().quit()
