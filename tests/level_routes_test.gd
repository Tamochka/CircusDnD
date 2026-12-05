extends SceneTree

# Verify quest interactions and return routes separately from patrol timing.
# The initial approach to each artist retains live patrols.
var game
var errors := 0
const DIRS = [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
func _initialize(): run.call_deferred()
func check(ok: bool, msg: String):
 if not ok:
  errors += 1
  printerr('FAIL ', game.name, ': ', msg)
func path(targets: Array):
 var queue = [game.player.cell]
 var parents = {game.player.cell: game.player.cell}
 var found = Vector2i(-1,-1)
 while not queue.is_empty():
  var p = queue.pop_front()
  if p in targets:
   found=p
   break
  for d in DIRS:
   var n = p+d
   if not parents.has(n) and game.board.is_walkable(n):
    parents[n]=p
    queue.append(n)
 if found.x < 0: return []
 var result=[]
 while found != game.player.cell:
  result.push_front(found)
  found=parents[found]
 return result
func travel(targets: Array, label: String):
 var p=path(targets)
 if p.is_empty() and game.player.cell not in targets:
  check(false,'unreachable '+label+' from '+str(game.player.cell))
  return false
 for cell in p:
  var d=cell-game.player.cell
  game._try_move(d)
  if game.player.cell != cell:
   check(false,'movement blocked '+label+' at '+str(cell))
   return false
 return true
func approach(cell: Vector2i, label: String):
 var targets=[]
 for d in DIRS:
  if game.board.is_walkable(cell+d): targets.append(cell+d)
 if not travel(targets,label): return false
 game.player.face(cell-game.player.cell)
 return true
func talk():
 if approach(game.board.npc_cell,'npc'):
  game._try_interact()
  game.dialogue.hide()
func press_button(cell: Vector2i):
 if approach(cell,'button '+str(cell)): game._try_interact()
func vent(cell: Vector2i):
 if travel([cell],'vent '+str(cell)):
  var dest=game.board.vent_destination(cell)
  game.player.face(Vector2i.UP)
  game._try_interact()
  check(game.player.cell==dest,'vent destination '+str(cell))
func run():
 for name in ['doll','beppi','magician']:
  change_scene_to_file('res://scenes/levels/'+name+'.tscn')
  await process_frame
  await process_frame
  game=current_scene
  check(game.board.validate_configuration().is_empty(),'board configuration')
  for n in game.board.npc_cells:
   check(absi(n.x-game.player.cell.x)+absi(n.y-game.player.cell.y)>=4,'npc too close to spawn')
  for goblin in game.goblins:
   goblin._random.seed = 42
  talk()
  check(not game.caught,'spawn to NPC with active patrols')
  game.goblins.clear()
  check(game.requested,'quest requested')
  match name:
   'doll':
    var item: Vector2i = game.quest_item_cells[0]
    var cabinet := Vector2i(-1, -1)
    for d in DIRS:
     if item + d in game.board.hideout_cells: cabinet = item + d
    check(cabinet != Vector2i(-1, -1), 'comb has adjacent cabinet')
    if cabinet != Vector2i(-1, -1) and approach(cabinet,'comb cabinet'):
     game._try_interact()
     check(game.active_hideout!=null,'cabinet entered')
     check(game.item_name in game.inventory,'comb collected')
     game._try_interact()
   'beppi':
    press_button(Vector2i(5,5))
    check(game.board.is_walkable(Vector2i(7,8)),'first gate opened')
    press_button(Vector2i(11,7))
    check(game.board.is_walkable(Vector2i(14,8)),'second gate opened')
    travel([Vector2i(18,8)],'key')
    check(game.item_name in game.inventory,'key picked up on entry')
    press_button(Vector2i(11,7))
    check(game.board.is_walkable(Vector2i(7,8)),'return gate opened')
   'magician':
    vent(Vector2i(9,9))
    vent(Vector2i(10,2))
    travel([Vector2i(20,3)],'ace')
    check(game.item_name in game.inventory,'ace picked up on entry')
    vent(Vector2i(15,6))
    vent(Vector2i(3,6))
  check(game.item_name in game.inventory,'quest item in inventory')
  talk()
  check(game.board.exit_open,'exit opened after delivery')
  check(approach(game.board.exit_cell,'exit'),'exit reachable')
  print('CHECK ',name,' errors=',errors,' turns=',game.turns)
 quit(1 if errors else 0)
