class_name MiniScriptCodeEdit
extends CodeEdit
## CodeEdit subclass providing native Godot 4.7 autocomplete and hover documentation for MiniScript.

signal doc_symbol_hovered(doc: CodeSymbolDoc, global_mouse_pos: Vector2)
signal doc_symbol_hover_ended

var api_catalog: MiniScriptApiCatalog
var code_language: int = MiniScriptLanguage.CodeLanguage.PT
var completion_func_color: Color = Color("#953800")
var completion_keyword_color: Color = Color("#CF222E")
var completion_user_func_color: Color = Color("#0550AE")

var _last_hovered_symbol: String = ""
var _user_func_regex: RegEx = null


func _ready() -> void:
	if api_catalog == null:
		api_catalog = MiniScriptApiCatalog.get_for_language(code_language)

	code_completion_enabled = true
	var prefixes: Array[String] = [".", "_"]
	code_completion_prefixes = prefixes

	_user_func_regex = RegEx.new()
	_user_func_regex.compile("^\\s*(?:func|def|funcao|função)\\s+([A-Za-z_À-ÖØ-öø-ÿ][A-Za-z0-9_À-ÖØ-öø-ÿ]*)\\s*\\(([^)]*)\\)\\s*:")

	code_completion_requested.connect(_on_code_completion_requested)
	text_changed.connect(_on_editor_text_changed)
	mouse_exited.connect(_clear_hover)
	focus_exited.connect(_clear_hover)
	caret_changed.connect(_clear_hover)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_SPACE and ke.is_command_or_control_pressed():
			_clear_hover()
			request_code_completion(true)
			accept_event()
			return
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_update_hover_at_pos(mm.position)
	elif event is InputEventMouseButton:
		_clear_hover()


## Switches the active documentation/completion catalog to `lang`.
func set_code_language(lang: int) -> void:
	code_language = lang
	api_catalog = MiniScriptApiCatalog.get_for_language(lang)
	_clear_hover()
	cancel_code_completion()


## Updates the symbol colors used inside the native code completion popup.
func set_completion_palette(func_col: Color, keyword_col: Color, user_func_col: Color) -> void:
	completion_func_color = func_col
	completion_keyword_color = keyword_col
	completion_user_func_color = user_func_col


## Returns the documented CodeSymbolDoc at a specific 0-based line and column, or null.
func get_symbol_at_line_column(line_idx: int, col_idx: int) -> CodeSymbolDoc:
	if api_catalog == null or line_idx < 0 or line_idx >= get_line_count():
		return null
	var line_text: String = get_line(line_idx)
	if col_idx < 0 or col_idx >= line_text.length():
		return null
	if not _is_ident_char(line_text[col_idx]):
		return null

	var start_col: int = col_idx
	while start_col > 0 and _is_ident_char(line_text[start_col - 1]):
		start_col -= 1
	var end_col: int = col_idx
	while end_col + 1 < line_text.length() and _is_ident_char(line_text[end_col + 1]):
		end_col += 1

	var word: String = line_text.substr(start_col, end_col - start_col + 1)
	var doc: CodeSymbolDoc = api_catalog.get_doc(word)
	if doc == null:
		var alt_lang: int = MiniScriptLanguage.CodeLanguage.EN if code_language == MiniScriptLanguage.CodeLanguage.PT else MiniScriptLanguage.CodeLanguage.PT
		var alt_catalog: MiniScriptApiCatalog = MiniScriptApiCatalog.get_for_language(alt_lang)
		if alt_catalog != null:
			doc = alt_catalog.get_doc(word)
	return doc


func _update_hover_at_pos(local_pos: Vector2) -> void:
	if not get_code_completion_options().is_empty():
		_clear_hover()
		return
	if local_pos.x < float(get_total_gutter_width()):
		_clear_hover()
		return

	var lc: Vector2i = get_line_column_at_pos(Vector2i(local_pos), false, false)
	var doc: CodeSymbolDoc = get_symbol_at_line_column(lc.y, lc.x)
	if doc == null:
		_clear_hover()
		return

	_last_hovered_symbol = doc.symbol_name
	doc_symbol_hovered.emit(doc, get_global_mouse_position())


func _clear_hover() -> void:
	if _last_hovered_symbol != "":
		_last_hovered_symbol = ""
		doc_symbol_hover_ended.emit()


func _on_editor_text_changed() -> void:
	_clear_hover()
	var ctx: Dictionary = _get_completion_context()
	if not bool(ctx.get("valid", false)):
		cancel_code_completion()
		return

	var prefix: String = String(ctx.get("prefix", ""))
	var after_dot: bool = bool(ctx.get("after_dot", false))
	var line_text: String = get_line(get_caret_line())
	var col_idx: int = get_caret_column()
	if col_idx < line_text.length() and line_text[col_idx] == "(":
		cancel_code_completion()
		return

	if after_dot or prefix.length() >= 1:
		var has_matches: bool = not api_catalog.get_completion_matches(prefix, after_dot).is_empty()
		if not has_matches and not after_dot:
			has_matches = not _get_matching_user_functions(prefix).is_empty()
		if has_matches:
			request_code_completion(false)
			return

	cancel_code_completion()


func _on_code_completion_requested() -> void:
	var ctx: Dictionary = _get_completion_context()
	if not bool(ctx.get("valid", false)):
		update_code_completion_options(false)
		return

	var prefix: String = String(ctx.get("prefix", ""))
	var after_dot: bool = bool(ctx.get("after_dot", false))
	var added_any: bool = false

	if api_catalog != null:
		var matches: Array[CodeSymbolDoc] = api_catalog.get_completion_matches(prefix, after_dot)
		for doc: CodeSymbolDoc in matches:
			var kind_const: CodeEdit.CodeCompletionKind = CodeEdit.KIND_FUNCTION if doc.kind == "function" else CodeEdit.KIND_PLAIN_TEXT
			var disp: String = doc.signature if (doc.kind == "function" and not doc.signature.is_empty()) else doc.symbol_name
			var ins: String = doc.insert_text if not doc.insert_text.is_empty() else doc.symbol_name
			var col: Color = completion_func_color if doc.kind == "function" else completion_keyword_color
			add_code_completion_option(kind_const, disp, ins, col)
			added_any = true

	if not after_dot:
		for fn_info: Dictionary in _get_matching_user_functions(prefix):
			var fn_name: String = String(fn_info["name"])
			var params: String = String(fn_info["params"])
			var disp: String = "%s(%s)" % [fn_name, params]
			var ins: String = "%s()" % fn_name if params.is_empty() else "%s(" % fn_name
			add_code_completion_option(CodeEdit.KIND_FUNCTION, disp, ins, completion_user_func_color)
			added_any = true

	update_code_completion_options(added_any)


func _get_completion_context() -> Dictionary:
	var line_idx: int = get_caret_line()
	var col_idx: int = get_caret_column()
	if line_idx < 0 or line_idx >= get_line_count():
		return {"valid": false}

	var line_text: String = get_line(line_idx)
	var before: String = line_text.substr(0, mini(col_idx, line_text.length()))

	# Reject completions inside strings or line comments
	var in_single: bool = false
	var in_double: bool = false
	var i: int = 0
	while i < before.length():
		var ch: String = before[i]
		if (in_single or in_double) and ch == "\\":
			i += 2
			continue
		if ch == "'" and not in_double:
			in_single = not in_single
		elif ch == "\"" and not in_single:
			in_double = not in_double
		elif not in_single and not in_double:
			if ch == "#" or (ch == "/" and i + 1 < before.length() and before[i + 1] == "/"):
				return {"valid": false}
		i += 1

	if in_single or in_double:
		return {"valid": false}

	var start_idx: int = before.length()
	while start_idx > 0 and _is_ident_char(before[start_idx - 1]):
		start_idx -= 1
	var prefix: String = before.substr(start_idx)

	var after_dot: bool = false
	if start_idx > 0 and before[start_idx - 1] == ".":
		var obj_end: int = start_idx - 1
		var obj_start: int = obj_end
		while obj_start > 0 and _is_ident_char(before[obj_start - 1]):
			obj_start -= 1
		var obj_name: String = before.substr(obj_start, obj_end - obj_start)
		if obj_name != "miner" and obj_name != "minerador":
			return {"valid": false}
		after_dot = true

	return {
		"valid": true,
		"prefix": prefix,
		"after_dot": after_dot,
	}


func _get_matching_user_functions(prefix: String) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if _user_func_regex == null:
		return results
	var lower_prefix: String = prefix.to_lower()
	var seen: Dictionary = {}

	for ln in range(get_line_count()):
		var m: RegExMatch = _user_func_regex.search(get_line(ln))
		if m == null:
			continue
		var fn_name: String = m.get_string(1)
		if api_catalog != null and api_catalog.get_doc(fn_name) != null:
			continue
		if seen.has(fn_name):
			continue
		if not lower_prefix.is_empty() and not (lower_prefix in fn_name.to_lower()):
			continue
		seen[fn_name] = true
		results.append({
			"name": fn_name,
			"params": m.get_string(2).strip_edges(),
		})
	return results


func _is_ident_char(c: String) -> bool:
	return MiniScriptLanguage.is_ident_char(c)
