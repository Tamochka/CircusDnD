extends SceneTree
## Сценарные диалоги: ветки, выборы, флаги, роли.
var failures := 0

func check(ok: bool, name: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", name)

func _initialize() -> void:
	var s := DialogueScript.load_file("res://dialogue/doll_chamber.json")
	check(s != null, "loads")
	s.use_campaign = false
	s._local = {"role_doll": "victim"}
	var lines := s.start()
	check(lines.size() == 6, "intro lines %d" % lines.size())
	check(lines[-1].get("choices", []) == ["Да", "Нет"], "dance choice")
	lines = s.choose(0)
	check(s.get_flag("rep") == 1, "rep +1")
	check(lines[-1].get("choices", []) == ["Уйти", "Подойти"], "offer choice")
	lines = s.choose(1)
	check(s.get_flag("dollquest") == 1, "quest flag")
	var text := " ".join(lines.map(func(l): return l.text))
	check(text.contains("стерва"), "victim branch")
	check(not text.contains("флюгер"), "no target branch")
	check(not s.is_waiting_choice(), "ended")
	# Повторный визит после квеста — истощение.
	var again := s.start()
	check(again.size() == 1 and again[0].text.contains("Ступай"), "exhausted")
	# Ушёл — обида при возвращении.
	var s2 := DialogueScript.load_file("res://dialogue/doll_chamber.json")
	s2.use_campaign = false
	s2._local = {"role_doll": "target"}
	s2.start(); s2.choose(1); s2.choose(0)
	check(s2.get_flag("ushel") == 1, "left")
	var back := s2.start()
	check(back[0].text.contains("поганец"), "return after leaving")
	check(s2.check("rep < 0 and ushel == 1"), "condition")
	check(s2.check("role == 'target'"), "role")
	print("Dialogue script: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
