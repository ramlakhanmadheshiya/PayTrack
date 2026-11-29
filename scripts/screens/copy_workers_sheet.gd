class_name CopyWorkersSheet
extends Sheet
## Copy workers (and their posts) between mills:
##   mode "from" – pull workers from another mill into mill_id.
##   mode "to"   – push mill_id's workers into one or more other mills.

var mode := "from"          # "from" | "to"
var mill_id := ""
var sheet_id := ""
var source_mill_id := ""
var selected: Array = []    # person_ids (when "from")
var target_mills: Array = [] # mill_ids (when "to")
var on_done: Callable


static func open_from(dst_mid: String, sid := "", cb: Callable = Callable()) -> void:
	var s := CopyWorkersSheet.new(Lang.t("copy_from_mill"))
	s.mode = "from"
	s.mill_id = dst_mid
	s.sheet_id = sid
	s.on_done = cb
	UI.app.present(s)


static func open_to(src_mid: String, sid := "", cb: Callable = Callable()) -> void:
	var s := CopyWorkersSheet.new(Lang.t("copy_to_mills"))
	s.mode = "to"
	s.mill_id = src_mid
	s.sheet_id = sid
	s.on_done = cb
	UI.app.present(s)


func build() -> void:
	UI.clear(body)
	UI.clear(footer)
	body.add_theme_constant_override("separation", 10)
	if mode == "to":
		_build_to()
	else:
		_build_from()


func _existing_ids(mid: String) -> Dictionary:
	var out := {}
	if sheet_id != "":
		for w in DB.sheet_workers(sheet_id, mid):
			out[w.person_id] = true
	else:
		for p in DB.mill_workers(mid):
			out[p.id] = true
	return out


func _source_subtitle(src: Dictionary) -> String:
	var n: int = src.workers.size()
	if String(src.get("ym", "")) != "":
		return Lang.t("from_sheet_short", [n, Lang.month_ym(src.ym)])
	return Lang.t("n_workers", [n])


func _posts_badges(posts: Array) -> Control:
	var h := UI.hbox(4)
	for post in posts:
		h.add_child(UI.badge(post))
	return h


# ---------------------------------------------------------------------------
# Copy FROM another mill
# ---------------------------------------------------------------------------

func _build_from() -> void:
	if source_mill_id == "":
		body.add_child(UI.wrapped(UI.label(Lang.t("pick_source_mill"), UI.S_SUB, UI.TEXT2)))
		var rows := []
		for m in DB.mills_list():
			if m.id == mill_id:
				continue
			var src := DB.mill_copy_source(m.id, sheet_id)
			if src.workers.is_empty():
				continue
			var smid: String = m.id
			rows.append(UI.row(m.name, _source_subtitle(src), null, func():
				_pick_source(smid), true, Icons.make("mill", UI.ACCENT, 22)))
		var c := UI.card()
		if rows.is_empty():
			UI.card_body(c).add_child(UI.margin(UI.wrapped(UI.label(Lang.t("no_other_mill_workers"), UI.S_SUB, UI.TEXT2)), 16, 14, 16, 14))
		else:
			UI.add_rows(c, rows)
		body.add_child(c)
		return

	var src_mill := DB.mill(source_mill_id)
	var src := DB.mill_copy_source(source_mill_id, sheet_id)
	var hc := UI.card()
	UI.add_rows(hc, [UI.row(src_mill.name, _source_subtitle(src), Lang.t("change"), func():
		source_mill_id = ""
		selected.clear()
		build(), false, Icons.make("mill", UI.ACCENT, 22))])
	body.add_child(hc)

	var have := _existing_ids(mill_id)
	var copyable := []
	var already := []
	for w in src.workers:
		if have.has(w.person_id):
			already.append(w)
		else:
			copyable.append(w)

	if copyable.is_empty():
		var ec := UI.card()
		UI.card_body(ec).add_child(UI.margin(UI.wrapped(UI.label(Lang.t("nothing_new_to_copy", [src_mill.name]), UI.S_SUB, UI.TEXT2)), 16, 14, 16, 14))
		body.add_child(ec)
		return

	var head := UI.hbox(8)
	head.add_child(UI.label(Lang.t("selected_n", [selected.size()]), UI.S_CAP, UI.TEXT2, 600))
	head.add_child(UI.flex())
	var all_on := selected.size() == copyable.size()
	head.add_child(UI.link(Lang.t("select_none") if all_on else Lang.t("select_all"), func():
		selected.clear()
		if not all_on:
			for w in copyable:
				selected.append(w.person_id)
		build(), UI.ACCENT, UI.S_CAP))
	body.add_child(head)

	var c := UI.card()
	var rows := []
	for w in copyable:
		var pid: String = w.person_id
		var p := DB.person(pid)
		var on: bool = pid in selected
		var mark := Icons.make("check_circle" if on else "circle", UI.ACCENT if on else UI.TEXT3, 24)
		rows.append(UI.row(p.name, "", _posts_badges(w.posts), func():
			if pid in selected:
				selected.erase(pid)
			else:
				selected.append(pid)
			build(), false, mark))
	for w in already:
		var p := DB.person(w.person_id)
		rows.append(UI.row(p.name, Lang.t("already_here"), _posts_badges(w.posts), Callable(), false, Icons.make("check", UI.TEXT3, 20)))
	UI.add_rows(c, rows)
	body.add_child(c)

	var n := selected.size()
	var lbl := Lang.t("copy_1_worker") if n == 1 else Lang.t("copy_n_workers", [n])
	var btn := UI.button(lbl, "primary", _save_from, "check")
	btn.enabled = n > 0
	footer.add_child(UI.margin(btn, 16, 10, 16, 10))


func _pick_source(smid: String) -> void:
	source_mill_id = smid
	selected.clear()
	var have := _existing_ids(mill_id)
	var src := DB.mill_copy_source(smid, sheet_id)
	for w in src.workers:
		if not have.has(w.person_id):
			selected.append(w.person_id)
	build()


func _save_from() -> void:
	if selected.is_empty():
		return
	var added := DB.sheet_copy_mill_workers(sheet_id, mill_id, source_mill_id, selected) if sheet_id != "" else DB.copy_mill_workers(mill_id, source_mill_id, selected)
	var src_name: String = DB.mill(source_mill_id).get("name", "")
	close()
	UI.app.toast(Lang.t("copied_from_toast", [added, src_name]) if added > 0 else Lang.t("nothing_new_to_copy", [src_name]))
	if on_done.is_valid():
		on_done.call()


# ---------------------------------------------------------------------------
# Copy TO other mills
# ---------------------------------------------------------------------------

func _build_to() -> void:
	var src_mill := DB.mill(mill_id)
	var src := DB.mill_copy_source(mill_id, sheet_id)
	var sc := UI.card()
	UI.add_rows(sc, [UI.row(src_mill.name, Lang.t("copy_to_mills_sub", [src_mill.name, src.workers.size()]), null, Callable(), false, Icons.make("mill", UI.ACCENT, 22))])
	body.add_child(sc)

	var avail := []
	for m in DB.mills_list():
		if m.id != mill_id:
			avail.append(m)
	if avail.is_empty():
		body.add_child(UI.wrapped(UI.label(Lang.t("no_mills_body"), UI.S_SUB, UI.TEXT2)))
		return

	var head := UI.hbox(8)
	head.add_child(UI.label(Lang.t("selected_n", [target_mills.size()]), UI.S_CAP, UI.TEXT2, 600))
	head.add_child(UI.flex())
	var all_on := target_mills.size() == avail.size()
	head.add_child(UI.link(Lang.t("select_none") if all_on else Lang.t("select_all"), func():
		target_mills.clear()
		if not all_on:
			for m in avail:
				target_mills.append(m.id)
		build(), UI.ACCENT, UI.S_CAP))
	body.add_child(head)

	var on_sheet := {}
	var ym := ""
	if sheet_id != "":
		ym = Lang.month_ym(DB.sheet(sheet_id).get("ym", ""))
		for mid in DB.sheet_mill_ids(sheet_id):
			on_sheet[mid] = true

	var c := UI.card()
	var rows := []
	for m in avail:
		var dst_id: String = m.id
		var on: bool = dst_id in target_mills
		var nw := DB.sheet_workers(sheet_id, dst_id).size() if sheet_id != "" else DB.mill_workers(dst_id).size()
		var sub := Lang.t("n_workers", [nw]) if nw > 0 else Lang.t("workers_count_0")
		if sheet_id != "" and not on_sheet.has(dst_id):
			sub += " · " + Lang.t("will_add_to_sheet", [ym])
		var mark := Icons.make("check_circle" if on else "circle", UI.ACCENT if on else UI.TEXT3, 24)
		rows.append(UI.row(m.name, sub, null, func():
			if dst_id in target_mills:
				target_mills.erase(dst_id)
			else:
				target_mills.append(dst_id)
			build(), false, mark))
	UI.add_rows(c, rows)
	body.add_child(c)

	var n := target_mills.size()
	var lbl := Lang.t("copy_to_1_mill") if n == 1 else Lang.t("copy_to_n_mills", [n])
	var btn := UI.button(lbl, "primary", _save_to, "check")
	btn.enabled = n > 0
	footer.add_child(UI.margin(btn, 16, 10, 16, 10))


func _save_to() -> void:
	if target_mills.is_empty():
		return
	var total := 0
	var mills_updated := 0
	for dst_id in target_mills:
		var added := DB.sheet_copy_mill_workers(sheet_id, dst_id, mill_id, [], sheet_id) if sheet_id != "" else DB.copy_mill_workers(dst_id, mill_id)
		if added > 0:
			total += added
			mills_updated += 1
	close()
	if total > 0:
		UI.app.toast(Lang.t("copied_to_toast", [total, mills_updated]))
	else:
		UI.app.toast(Lang.t("nothing_new_to_copy_mills"))
	if on_done.is_valid():
		on_done.call()
