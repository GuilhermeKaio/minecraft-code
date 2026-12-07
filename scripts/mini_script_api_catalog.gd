class_name MiniScriptApiCatalog
extends Resource
## Central documentation and code-completion catalog for MiniScript built-in functions and keywords.

const DEFAULT_CATALOG_PATH: String = "res://resources/code/miniscript_api_catalog.tres"

@export var symbols: Array[CodeSymbolDoc] = []

static var _default_instance: MiniScriptApiCatalog = null
var _by_name: Dictionary = {}
var _cache_size: int = -1
var _token_regex: RegEx = null
var _word_regex: RegEx = null


## Returns the cached default MiniScriptApiCatalog resource instance.
static func get_default() -> MiniScriptApiCatalog:
	if _default_instance != null:
		return _default_instance
	if ResourceLoader.exists(DEFAULT_CATALOG_PATH):
		_default_instance = load(DEFAULT_CATALOG_PATH) as MiniScriptApiCatalog
	if _default_instance == null:
		_default_instance = MiniScriptApiCatalog.new()
	return _default_instance


## Looks up a CodeSymbolDoc by symbol identifier (optionally stripping trailing parentheses).
func get_doc(symbol_name: String) -> CodeSymbolDoc:
	_ensure_cache()
	var clean: String = symbol_name.strip_edges()
	if clean.ends_with("()"):
		clean = clean.substr(0, clean.length() - 2)
	return _by_name.get(clean, null) as CodeSymbolDoc


## Extracts the primary documented symbol from a tutorial command snippet (e.g., "place_down(\"stone\")", "for i in range(n):").
func extract_symbol_from_snippet(snippet: String) -> CodeSymbolDoc:
	_ensure_cache()
	var trimmed: String = snippet.strip_edges()
	if trimmed.is_empty():
		return null

	if _word_regex == null:
		_word_regex = RegEx.new()
		_word_regex.compile("[A-Za-z_][A-Za-z0-9_]*")

	var matches: Array[RegExMatch] = _word_regex.search_all(trimmed)
	if matches.is_empty():
		return null

	var first_word: String = matches[0].get_string()
	var first_doc: CodeSymbolDoc = get_doc(first_word)
	if first_doc != null:
		return first_doc

	for m: RegExMatch in matches:
		var doc: CodeSymbolDoc = get_doc(m.get_string())
		if doc != null:
			return doc
	return null


## Returns documented symbols matching a prefix (and optionally restricted to `miner.` members).
func get_completion_matches(prefix: String, after_dot: bool = false) -> Array[CodeSymbolDoc]:
	_ensure_cache()
	var lower: String = prefix.to_lower()
	var prefix_funcs: Array[CodeSymbolDoc] = []
	var prefix_kws: Array[CodeSymbolDoc] = []
	var sub_funcs: Array[CodeSymbolDoc] = []
	var sub_kws: Array[CodeSymbolDoc] = []

	for doc: CodeSymbolDoc in symbols:
		if doc == null or doc.symbol_name.is_empty():
			continue
		if after_dot and not doc.is_miner_member:
			continue
		var sym_lower: String = doc.symbol_name.to_lower()
		var is_func: bool = (doc.kind == "function")
		if lower.is_empty():
			if is_func:
				prefix_funcs.append(doc)
			else:
				prefix_kws.append(doc)
		elif sym_lower.begins_with(lower):
			if is_func:
				prefix_funcs.append(doc)
			else:
				prefix_kws.append(doc)
		elif lower in sym_lower:
			if is_func:
				sub_funcs.append(doc)
			else:
				sub_kws.append(doc)

	var result: Array[CodeSymbolDoc] = []
	result.append_array(prefix_funcs)
	result.append_array(sub_funcs)
	result.append_array(prefix_kws)
	result.append_array(sub_kws)
	return result


## Returns all documented built-in function names for syntax highlighting.
func get_function_names() -> PackedStringArray:
	_ensure_cache()
	var names := PackedStringArray()
	for doc: CodeSymbolDoc in symbols:
		if doc != null and doc.kind == "function" and not doc.symbol_name.is_empty():
			names.append(doc.symbol_name)
	return names


## Returns all documented language keyword names for syntax highlighting.
func get_keyword_names() -> PackedStringArray:
	_ensure_cache()
	var names := PackedStringArray()
	for doc: CodeSymbolDoc in symbols:
		if doc != null and doc.kind == "keyword" and not doc.symbol_name.is_empty():
			names.append(doc.symbol_name)
	return names


## Escapes literal BBCode brackets and turns native function references into interactive tooltip links.
func format_bbcode_with_tooltips(raw_text: String, accent_hex: String) -> String:
	_ensure_cache()
	var escaped: String = raw_text.replace("[", "[lb]")
	if _token_regex == null:
		_token_regex = RegEx.new()
		_token_regex.compile("\\b([A-Za-z_][A-Za-z0-9_]*)(\\(\\))?")

	var matches: Array[RegExMatch] = _token_regex.search_all(escaped)
	if matches.is_empty():
		return escaped

	var out: String = ""
	var cursor: int = 0
	for m: RegExMatch in matches:
		var start_idx: int = m.get_start(0)
		var end_idx: int = m.get_end(0)
		var base_name: String = m.get_string(1)
		var doc: CodeSymbolDoc = get_doc(base_name)
		if doc != null and doc.kind == "function":
			out += escaped.substr(cursor, start_idx - cursor)
			var matched_text: String = m.get_string(0)
			out += "[url=%s][color=#%s]%s[/color][/url]" % [base_name, accent_hex, matched_text]
			cursor = end_idx

	out += escaped.substr(cursor)
	return out


func _ensure_cache() -> void:
	if _cache_size == symbols.size() and not _by_name.is_empty():
		return
	_by_name.clear()
	for doc: CodeSymbolDoc in symbols:
		if doc != null and not doc.symbol_name.is_empty():
			_by_name[doc.symbol_name] = doc
	_cache_size = symbols.size()
