class_name MiniScriptApiCatalog
extends Resource
## Central documentation and code-completion catalog for MiniScript built-in functions and keywords.

const DEFAULT_CATALOG_PATH: String = "res://resources/code/miniscript_api_catalog.tres"
const PT_CATALOG_PATH: String = "res://resources/code/miniscript_api_catalog_pt.tres"

@export var symbols: Array[CodeSymbolDoc] = []

static var _instances: Dictionary = {}
var _by_name: Dictionary = {}
var _by_folded_name: Dictionary = {}
var _cache_size: int = -1
var _token_regex: RegEx = null
var _word_regex: RegEx = null


## Returns the cached catalog instance for the requested code language (`PT` or `EN`).
static func get_for_language(lang: int) -> MiniScriptApiCatalog:
	var key: int = MiniScriptLanguage.CodeLanguage.PT if lang == MiniScriptLanguage.CodeLanguage.PT else MiniScriptLanguage.CodeLanguage.EN
	if _instances.has(key):
		return _instances[key] as MiniScriptApiCatalog
	var path: String = PT_CATALOG_PATH if key == MiniScriptLanguage.CodeLanguage.PT else DEFAULT_CATALOG_PATH
	var inst: MiniScriptApiCatalog = null
	if ResourceLoader.exists(path):
		inst = load(path) as MiniScriptApiCatalog
	if inst == null:
		inst = MiniScriptApiCatalog.new()
	_instances[key] = inst
	return inst


## Returns the cached default MiniScriptApiCatalog resource instance (English fallback).
static func get_default() -> MiniScriptApiCatalog:
	return get_for_language(MiniScriptLanguage.CodeLanguage.EN)


## Looks up a CodeSymbolDoc by symbol identifier (case/accent tolerant for PT keywords, stripping trailing parentheses).
func get_doc(symbol_name: String) -> CodeSymbolDoc:
	_ensure_cache()
	var clean: String = symbol_name.strip_edges()
	if clean.ends_with("()"):
		clean = clean.substr(0, clean.length() - 2)
	if _by_name.has(clean):
		return _by_name[clean] as CodeSymbolDoc
	var folded: String = MiniScriptLanguage.strip_accents(clean)
	return _by_folded_name.get(folded, null) as CodeSymbolDoc


## Extracts the primary documented symbol from a tutorial command snippet (e.g., "place_down(\"stone\")", "for i in range(n):").
func extract_symbol_from_snippet(snippet: String) -> CodeSymbolDoc:
	_ensure_cache()
	var trimmed: String = snippet.strip_edges()
	if trimmed.is_empty():
		return null

	if _word_regex == null:
		_word_regex = RegEx.new()
		_word_regex.compile("[A-Za-z_À-ÖØ-öø-ÿ][A-Za-z0-9_À-ÖØ-öø-ÿ]*")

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


## Returns single-token keywords (including split multi-word and accented variants) for CodeHighlighter.
func get_highlight_keywords() -> PackedStringArray:
	_ensure_cache()
	var seen: Dictionary = {}
	var names := PackedStringArray()
	for doc: CodeSymbolDoc in symbols:
		if doc == null or doc.kind != "keyword" or doc.symbol_name.is_empty():
			continue
		for part: String in doc.symbol_name.split(" ", false):
			if not part.is_empty() and not seen.has(part):
				seen[part] = true
				names.append(part)
		if doc.symbol_name == "senao se":
			for alias: String in ["senao_se", "senão_se", "senão"]:
				if not seen.has(alias):
					seen[alias] = true
					names.append(alias)
		elif doc.symbol_name == "funcao":
			if not seen.has("função"):
				seen["função"] = true
				names.append("função")
		elif doc.symbol_name == "senao":
			if not seen.has("senão"):
				seen["senão"] = true
				names.append("senão")
		elif doc.symbol_name == "nao":
			if not seen.has("não"):
				seen["não"] = true
				names.append("não")
	return names


## Escapes literal BBCode brackets and turns native function references into interactive tooltip links.
func format_bbcode_with_tooltips(raw_text: String, accent_hex: String) -> String:
	_ensure_cache()
	var escaped: String = raw_text.replace("[", "[lb]")
	if _token_regex == null:
		_token_regex = RegEx.new()
		_token_regex.compile("(?<![A-Za-z0-9_À-ÖØ-öø-ÿ])([A-Za-z_À-ÖØ-öø-ÿ][A-Za-z0-9_À-ÖØ-öø-ÿ]*)(\\(\\))?(?![A-Za-z0-9_À-ÖØ-öø-ÿ])")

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
	_by_folded_name.clear()
	for doc: CodeSymbolDoc in symbols:
		if doc != null and not doc.symbol_name.is_empty():
			_by_name[doc.symbol_name] = doc
			var folded: String = MiniScriptLanguage.strip_accents(doc.symbol_name)
			_by_folded_name[folded] = doc
			if doc.symbol_name == "senao se":
				_by_folded_name["senao_se"] = doc
				_by_folded_name["senaose"] = doc
	_cache_size = symbols.size()
