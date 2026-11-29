class_name AddWorkersSheet
extends Sheet
## Add several workers at once to a mill (on a salary sheet or directly on the mill).
## Supports multi-selecting existing people, quick-adding new people, and setting posts.

var mill_id := ""
var sheet_id := ""
var query := ""
var default_posts: Array = ["H"]
var selected_order: Array = []     # person_ids (and temp_ids for new people) in pick order
var selected_posts: Dictionary = {} # id -> [post, ...]
var new_people: Dictionary = {}     # temp_id -> name
var salaries: Dictionary = {}       # id -> float
var on_done: Callable

var _next_temp := 1
var _search: TextField
var _copy_holder: VBoxContainer
var _default_bar: HBoxContainer
var _new_box: VBoxContainer
var _list: VBoxContainer
var _salaries_box: VBoxContainer
var _err: Label
var _save_btn: Tap


static func open(mid: String, sid := "", cb: Callable = Callable()) -> void:
	var s := AddWorkersSheet.new(Lang.t("add_workers"))
	s.mill_id = mid
	s.sheet_id = sid
	s.on_done = cb
	UI.app.present(s)


func build() -> void:
	UI.clear(body)
	UI.clear(footer)
	body.add_theme_constant_override("separation", 10)
	var mname: String = DB.mill(mill_id).get("name", "")
	body.add_child(UI.wrapped(UI.label(Lang.t("add_workers_help", [mname]), UI.S_SUB, UI.TEXT2)))
	_copy_holder = UI.vbox(0)
	body.add_child(_copy_holder)

	var def_row := UI.hbox(8)
	def_row.add_child(UI.label(Lang.t("default_posts"), UI.S_CAP, UI.TEXT2, 600))
	def_row.add_child(UI.flex())
	_default_bar = UI.hbox(6)
	def_row.add_child(_default_bar)
	body.add_child(def_row)

	_search = UI.search_field(Lang.t("search_or_new"), query, func(t):
		query = t
		_rebuild_list()
		_rebuild_copy_card())
	_search.capitalize_words = true
	body.add_child(_search)

	_new_box = UI.vbox(6)
	body.add_child(_new_box)

	_list = UI.vbox(6)
	body.add_child(_list)

	_salaries_box = UI.vbox(6)
	body.add_child(_salaries_box)

	_err = UI.wrapped(UI.label("", UI.S_SUB, UI.RED, 500))
	body.add_child(_err)

	_save_btn = UI.button("", "primary", _save, "plus")
	footer.add_child(UI.margin(_save_btn, 16, 10, 16, 10))

	_rebuild_all()


func _rebuild_all() -> void:
	_rebuild_copy_card()
	_rebuild_default_bar()
	_rebuild_new_box()
	_rebuild_list()
	_rebuild_salaries()
	_update_footer()


func _rebuild_copy_card() -> void:
	if _copy_holder == null:
		return
	UI.clear(_copy_holder)
	if query.strip_edges() != "" or not selected_order.is_empty():
		return
	if not DB.has_copyable_mill(mill_id, sheet_id):
		return
	var t := Tap.new()
	t.set_styles(UI.pad(UI.box(UI.CARD, 12), 14, 10), UI.pad(UI.box(UI.FILL_PRESSED, 12), 14, 10))
	var h := UI.hbox(10)
	h.add_child(Icons.make("people", UI.ACCENT, 20))
	var v := UI.vbox(1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UI.label(Lang.t("copy_from_mill"), UI.S_SUB, UI.ACCENT, 600))
	v.add_child(UI.wrapped(UI.label(Lang.t("copy_from_mill_sub"), UI.S_CAP, UI.TEXT2)))
	h.add_child(v)
	h.add_child(Icons.make("chevron", UI.TEXT3, 14))
	t.add_child_ignoring(h)
	var mid := mill_id
	var sid := sheet_id
	var cb := on_done
	t.tapped.connect(func():
		close()
		CopyWorkersSheet.open_from(mid, sid, cb))
	_copy_holder.add_child(t)


func _rebuild_default_bar() -> void:
	UI.clear(_default_bar)
	for post in DB.POSTS:
		var pp: String = post
		var on: bool = pp in default_posts
		_default_bar.add_child(_post_chip(pp, on, func():
			if on:
				if default_posts.size() > 1:
					default_posts.erase(pp)
			else:
				default_posts.append(pp)
				default_posts = DB.ordered_posts(default_posts)
			_rebuild_default_bar()))


func _exclude_ids() -> Dictionary:
	var out := {}
	if sheet_id != "":
		for w in DB.sheet_workers(sheet_id, mill_id):
			out[w.person_id] = true
	else:
		for p in DB.mill_workers(mill_id):
			out[p.id] = true
	return out


func _available_people(q: String, excl: Dictionary) -> Array:
	var starts := []
	var contains := []
	for p in DB.people_list():
		if excl.has(p.id):
			continue
		var n: String = p.name.to_lower()
		if q == "" or n.begins_with(q):
			starts.append(p)
		elif q in n:
			contains.append(p)
	return starts + contains


func _pending_name_taken(nm: String) -> bool:
	var norm := DB._norm_name(nm)
	for tid in new_people:
		if DB._norm_name(String(new_people[tid])) == norm:
			return true
	return false


func _add_new_name(nm: String) -> void:
	nm = nm.strip_edges()
	if nm == "" or not DB.find_person_by_name(nm).is_empty() or _pending_name_taken(nm):
		return
	var tid := "_new_%d" % _next_temp
	_next_temp += 1
	new_people[tid] = nm
	selected_order.append(tid)
	selected_posts[tid] = default_posts.duplicate()
	query = ""
	if is_instance_valid(_search):
		_search.set_text("", false)
	_err.text = ""
	_rebuild_all()


func _toggle_person(pid: String) -> void:
	_err.text = ""
	if selected_posts.has(pid):
		selected_posts.erase(pid)
		selected_order.erase(pid)
	else:
		var saved := DB.posts_at(pid, mill_id)
		selected_posts[pid] = saved.duplicate() if not saved.is_empty() else default_posts.duplicate()
		selected_order.append(pid)
	_rebuild_all()


func _toggle_worker_post(id: String, post: String) -> void:
	_err.text = ""
	var posts: Array = selected_posts.get(id, []).duplicate()
	if post in posts:
		if posts.size() <= 1:
			return
		posts.erase(post)
	else:
		posts.append(post)
		posts = DB.ordered_posts(posts)
	selected_posts[id] = posts
	_rebuild_new_box()
	_rebuild_list()
	_rebuild_salaries()


func _rebuild_new_box() -> void:
	UI.clear(_new_box)
	var new_ids := []
	for id in selected_order:
		if new_people.has(id):
			new_ids.append(id)
	if new_ids.is_empty():
		return
	_new_box.add_child(UI.label(Lang.t("new_to_add", [new_ids.size()]), UI.S_CAP, UI.TEXT2, 600))
	var c := UI.card()
	var body_v := UI.card_body(c)
	for i in new_ids.size():
		if i > 0:
			body_v.add_child(UI.line())
		var tid: String = new_ids[i]
		var nm: String = new_people[tid]
		var block := UI.vbox(0)
		var rm := UI.icon_button("close", func():
			new_people.erase(tid)
			selected_posts.erase(tid)
			selected_order.erase(tid)
			salaries.erase(tid)
			_rebuild_all(), UI.TEXT3, 18)
		block.add_child(UI.row(nm, Lang.t("new_person"), rm, Callable(), false, UI.avatar(nm, 34, UI.GREEN_SOFT, UI.GREEN)))
		block.add_child(_post_bar(tid, selected_posts[tid], 62))
		body_v.add_child(block)
	_new_box.add_child(c)


func _rebuild_list() -> void:
	UI.clear(_list)
	var excl := _exclude_ids()
	var q := query.strip_edges().to_lower()
	var nm := query.strip_edges()
	var avail := _available_people(q, excl)

	var head := UI.hbox(8)
	var count_lbl := UI.label(Lang.t("selected_n", [selected_order.size()]) if not selected_order.is_empty() else Lang.t("people"), UI.S_CAP, UI.TEXT2, 600)
	head.add_child(count_lbl)
	head.add_child(UI.flex())
	if not avail.is_empty():
		var all_on := true
		for p in avail:
			if not selected_posts.has(p.id):
				all_on = false
				break
		var link_text := Lang.t("select_none") if all_on else Lang.t("select_all")
		head.add_child(UI.link(link_text, func():
			if all_on:
				for p in avail:
					selected_posts.erase(p.id)
					selected_order.erase(p.id)
			else:
				for p in avail:
					if not selected_posts.has(p.id):
						var saved := DB.posts_at(p.id, mill_id)
						selected_posts[p.id] = saved.duplicate() if not saved.is_empty() else default_posts.duplicate()
						selected_order.append(p.id)
			_rebuild_all(), UI.ACCENT, UI.S_CAP))
	_list.add_child(head)

	var c := UI.card()
	var card_v := UI.card_body(c)
	var count := 0
	var can_add_new := nm != "" and DB.find_person_by_name(nm).is_empty() and not _pending_name_taken(nm)
	if can_add_new:
		var add_row := UI.row(Lang.t("add_new_person", [nm]), Lang.t("new_person"), null, func(): _add_new_name(nm), false, UI.avatar("+", 34, UI.ACCENT, Color.WHITE))
		card_v.add_child(add_row)
		UI._round_row(add_row, true, avail.is_empty())
		count += 1

	var shown := mini(avail.size(), 100)
	for i in shown:
		var p: Dictionary = avail[i]
		var pid: String = p.id
		if count > 0:
			card_v.add_child(UI.line())
		var on: bool = selected_posts.has(pid)
		var sub := Screens.person_work_summary(pid)
		var k := DB.khata_of(pid)
		if DB.is_family(k.id) and k.payee_id != pid:
			sub = Lang.t("in_family_of", [DB.khata_title(k.id)])
		var mark := Icons.make("check_circle" if on else "circle", UI.ACCENT if on else UI.TEXT3, 24)
		var block := UI.vbox(0)
		var r := UI.row(p.name, sub, null, func(): _toggle_person(pid), false, mark)
		block.add_child(r)
		if on:
			block.add_child(_post_bar(pid, selected_posts[pid], 52))
		card_v.add_child(block)
		if r is Tap:
			UI._round_row(r, count == 0, not on and i == shown - 1)
		count += 1

	if count == 0:
		var msg := Lang.t("no_match") if q != "" else (Lang.t("everyone_already_here") if not DB.people_list().is_empty() else Lang.t("no_people_yet"))
		card_v.add_child(UI.margin(UI.wrapped(UI.label(msg, UI.S_SUB, UI.TEXT2)), 16, 14, 16, 14))
	_list.add_child(c)

	if nm != "" and not DB.find_person_by_name(nm).is_empty():
		var existing := DB.find_person_by_name(nm)
		if excl.has(existing.id):
			_list.add_child(UI.footnote("%s · %s" % [existing.name, Lang.t("already_here")]))
		else:
			_list.add_child(UI.footnote(Lang.t("same_name_tip", [existing.name])))


func _post_bar(id: String, posts: Array, indent: int) -> Control:
	var h := UI.hbox(8)
	for post in DB.POSTS:
		var pp: String = post
		h.add_child(_post_chip(pp, pp in posts, func(): _toggle_worker_post(id, pp)))
	h.add_child(UI.flex())
	return UI.margin(h, indent, 0, 16, 10)


static func _post_chip(post: String, on: bool, cb: Callable) -> Tap:
	var colors := {"BM": [Color("#F1E9FB"), Color("#6B3FA0")], "F": [UI.ORANGE_SOFT, UI.ORANGE], "H": [UI.ACCENT_SOFT, UI.ACCENT]}
	var pair: Array = colors.get(post, [UI.FILL, UI.TEXT2])
	var bg: Color = pair[0] if on else UI.FILL
	var fg: Color = pair[1] if on else UI.TEXT3
	var border: Color = pair[1] if on else UI.LINE
	var t := Tap.new()
	t.set_styles(
		UI.pad(UI.box(bg, 8, border, 1), 10, 4),
		UI.pad(UI.box(bg.darkened(0.08), 8, border, 1), 10, 4))
	t.custom_minimum_size = Vector2(44, 28)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := UI.label(post, UI.S_CAP, fg, 700 if on else 500)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_child_ignoring(l)
	t.tapped.connect(cb)
	return t


func _needs_salary(id: String) -> bool:
	var posts: Array = selected_posts.get(id, [])
	if not "BM" in posts:
		return false
	if new_people.has(id):
		return true
	return DB.person(id).get("salaries", []).is_empty()


func _rebuild_salaries() -> void:
	UI.clear(_salaries_box)
	var rows := []
	for id in selected_order:
		if not _needs_salary(id):
			continue
		var wid: String = id
		var nm: String = new_people[wid] if new_people.has(wid) else String(DB.person(wid).name)
		var val := float(salaries.get(wid, 0.0))
		var sf := NumField.make(val, Lang.t("monthly_salary") + " · " + nm, false, true, 120)
		sf.value_changed.connect(func(v): salaries[wid] = v)
		rows.append(UI.row(nm, Lang.t("master_salary_help"), sf, Callable(), false, UI.badge("BM")))
	if rows.is_empty():
		return
	_salaries_box.add_child(UI.label(Lang.t("monthly_salary"), UI.S_CAP, UI.TEXT2, 600))
	var c := UI.card()
	UI.add_rows(c, rows)
	_salaries_box.add_child(c)


func _update_footer() -> void:
	if _save_btn == null:
		return
	var n := selected_order.size()
	var txt := Lang.t("add_1_worker") if n == 1 else Lang.t("add_n_workers", [n])
	var l: Label = _save_btn.get_child(0).get_child(_save_btn.get_child(0).get_child_count() - 1)
	l.text = Lang.show(txt)
	_save_btn.enabled = n > 0


func _save() -> void:
	UI.app.numpad_close()
	if selected_order.is_empty():
		return
	for id in selected_order:
		if _needs_salary(id) and float(salaries.get(id, 0.0)) <= 0:
			_err.text = Lang.t("err_salary")
			return
	var items := []
	var first_name := ""
	for id in selected_order:
		var posts: Array = selected_posts.get(id, [])
		if posts.is_empty():
			continue
		if new_people.has(id):
			var nm: String = new_people[id]
			var sal := int(salaries.get(id, 0)) if "BM" in posts else 0
			var p := DB.add_person(nm, [], sal, "", false)
			if first_name == "":
				first_name = p.name
			items.append({"person_id": p.id, "posts": posts})
		else:
			var p := DB.person(id)
			if p.is_empty():
				continue
			if "BM" in posts and p.get("salaries", []).is_empty():
				p.salaries.append({"from": "2000-01-01", "amount": int(salaries.get(id, 0))})
			if first_name == "":
				first_name = p.name
			items.append({"person_id": id, "posts": posts})
	var added := DB.sheet_add_workers(sheet_id, mill_id, items) if sheet_id != "" else DB.add_mill_workers(mill_id, items)
	close()
	if added == 1 and first_name != "":
		UI.app.toast(Lang.t("worker_added", [first_name]))
	elif added > 0:
		UI.app.toast(Lang.t("workers_added_n", [added]))
	if on_done.is_valid():
		on_done.call()
