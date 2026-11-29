class_name SheetMillPage
extends Page
## One mill inside one month's salary sheet. Starts with no workers; add the
## people who worked here this month. The list stays in the order added.

var sheet_id := ""
var mill_id := ""
var query := ""
var _list: VBoxContainer


func _init() -> void:
	super._init()


func back_label() -> String:
	return Lang.month_ym(DB.sheet(sheet_id).get("ym", ""))


func nav_right() -> Control:
	return UI.icon_button("more", _menu)


func build(b: VBoxContainer) -> void:
	var m := DB.mill(mill_id)
	var sh := DB.sheet(sheet_id)
	if m.is_empty() or sh.is_empty() or not mill_id in DB.sheet_mill_ids(sheet_id):
		return
	title = m.name
	var day := Dates.last_of_month(sh.ym + "-01")
	var rates := UI.hbox(8)
	rates.add_child(UI.label(Lang.month_ym(sh.ym), UI.S_SUB, UI.TEXT2, 600))
	rates.add_child(UI.flex())
	rates.add_child(UI.badge("F"))
	rates.add_child(UI.label("₹" + Money.group(DB.mill_rate(mill_id, "F", day)), UI.S_SUB, UI.TEXT, 600, true))
	rates.add_child(UI.spacer(0, 6))
	rates.add_child(UI.badge("H"))
	rates.add_child(UI.label("₹" + Money.group(DB.mill_rate(mill_id, "H", day)), UI.S_SUB, UI.TEXT, 600, true))
	b.add_child(UI.margin(rates, 16, 0, 16, 4))
	if DB.sheet_workers(sheet_id, mill_id).size() > 12:
		b.add_child(UI.margin(UI.search_field(Lang.t("search_name"), query, func(t): query = t; _fill()), 16, 10, 16, 0))
	_list = UI.vbox(0)
	b.add_child(_list)
	_fill()


func _fill() -> void:
	if _list == null or not is_instance_valid(_list):
		return
	UI.clear(_list)
	var workers: Array = DB.sheet_workers(sheet_id, mill_id)
	var q := query.strip_edges().to_lower()
	_list.add_child(UI.section_title(Lang.t("workers_n", [workers.size()]), UI.small_button(Lang.t("add_workers"), "tinted", func(): add_worker(sheet_id, mill_id), "plus")))
	var c := UI.card()
	var body := UI.card_body(c)
	var n := 0
	var shown := 0
	for w in workers:
		n += 1
		var p := DB.person(w.person_id)
		if q != "" and not q in String(p.name).to_lower():
			continue
		if shown > 0:
			body.add_child(UI.line(16))
		shown += 1
		body.add_child(_worker_block(w, p, n))
	if shown == 0:
		body.add_child(UI.margin(UI.wrapped(UI.label(Lang.t("no_match") if q != "" else Lang.t("no_workers"), UI.S_SUB, UI.TEXT2)), 16, 14, 16, 14))
	_list.add_child(UI.margin(c, 16, 0, 16, 0))
	if workers.is_empty() and DB.has_copyable_mill(mill_id, sheet_id):
		_list.add_child(UI.margin(_copy_card(), 16, 12, 16, 0))
	if not workers.is_empty():
		_list.add_child(UI.footnote(Lang.t("sheet_att_help")))


func _copy_card() -> Control:
	var t := Tap.new()
	t.set_styles(UI.pad(UI.box(UI.CARD, 12), 16, 12), UI.pad(UI.box(UI.FILL_PRESSED, 12), 16, 12))
	var h := UI.hbox(12)
	h.add_child(Icons.make("people", UI.ACCENT, 22))
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UI.label(Lang.t("copy_from_mill"), UI.S_BODY, UI.ACCENT, 600))
	v.add_child(UI.wrapped(UI.label(Lang.t("copy_from_mill_sub"), UI.S_SUB, UI.TEXT2)))
	h.add_child(v)
	h.add_child(Icons.make("chevron", UI.TEXT3, 14))
	t.add_child_ignoring(h)
	t.tapped.connect(func(): CopyWorkersSheet.open_from(mill_id, sheet_id))
	return t


func _worker_block(w: Dictionary, p: Dictionary, n: int) -> Control:
	## Name (tap for options) and the month's attendance for each post.
	var pid: String = w.person_id
	var v := UI.vbox(0)
	var kid: String = p.khata_id
	var sub := Lang.t("in_family_of", [DB.khata_title(kid)]) if DB.is_family(kid) else UI.balance_text(DB.balance(kid))
	var num := UI.label(str(n), UI.S_CAP, UI.TEXT3, 600, true)
	num.custom_minimum_size.x = 22
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var lead := UI.hbox(8)
	lead.add_child(num)
	lead.add_child(UI.avatar(p.name, 36))
	v.add_child(UI.row(p.name, sub, Icons.make("more", UI.TEXT2, 20), func(): _worker_menu(pid), false, lead))
	var cap := "%s · %s" % [p.name, DB.mill(mill_id).get("name", "")]
	for post in w.posts:
		var a := DB.sheet_att(sheet_id, mill_id, pid, post)
		var h := UI.hbox(8)
		var badge := UI.badge(post)
		h.add_child(badge)
		h.add_child(_num(a.att, Lang.t("att"), cap + " " + post + " · " + Lang.t("attendance"), pid, post, "att"))
		if post != "BM":
			h.add_child(_num(a.hr, Lang.t("hr"), cap + " " + post + " · " + Lang.t("hours"), pid, post, "hr"))
		h.add_child(UI.flex())
		v.add_child(UI.margin(h, 46, 0, 12, 10))
	return v


func _num(value: float, label: String, caption: String, pid: String, post: String, key: String) -> Control:
	var h := UI.hbox(6)
	h.add_child(UI.label(label, UI.S_CAP, UI.TEXT2, 600))
	var f := NumField.make(value, caption, true, false, 62)
	f.value_changed.connect(func(val): DB.sheet_set_att(sheet_id, mill_id, pid, post, key, val))
	h.add_child(f)
	return h


static func add_worker(sid: String, mid: String) -> void:
	AddWorkersSheet.open(mid, sid)


func _worker_menu(pid: String) -> void:
	var p := DB.person(pid)
	UI.app.menu(p.name, [
		[Lang.t("open_person_page"), "person", func(): Screens.open_khata(p.khata_id)],
		[Lang.t("change_work"), "edit", func(): SheetWorkSheet.open(sheet_id, mill_id, pid)],
		[Lang.t("remove_from_list"), "close", func(): DB.sheet_set_worker(sheet_id, mill_id, pid, []), true],
	])


func _menu() -> void:
	var m := DB.mill(mill_id)
	var sh := DB.sheet(sheet_id)
	var items := [[Lang.t("add_workers"), "plus", func(): add_worker(sheet_id, mill_id)]]
	if DB.has_copyable_mill(mill_id, sheet_id):
		items.append([Lang.t("copy_from_mill"), "import", func(): CopyWorkersSheet.open_from(mill_id, sheet_id)])
	if not DB.sheet_workers(sheet_id, mill_id).is_empty() and DB.mills_list().size() > 1:
		items.append([Lang.t("copy_to_mills"), "export", func(): CopyWorkersSheet.open_to(mill_id, sheet_id)])
	items.append([Lang.t("remove_from_sheet"), "trash", func():
		UI.app.confirm(Lang.t("remove_from_sheet"), Lang.t("remove_mill_sheet_q", [m.name, Lang.month_ym(sh.ym)]), Lang.t("remove"), func():
			DB.sheet_remove_mill(sheet_id, mill_id)
			UI.app.pop(), true), true])
	UI.app.menu(m.name, items)
