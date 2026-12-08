class_name MiniScriptLanguage
extends RefCounted
## Central dialect mapping and localization helper for MiniScript (Portuguese and English).

enum CodeLanguage {
	PT = 0,
	EN = 1,
}

const ACCENT_MAP: Dictionary = {
	"á": "a", "à": "a", "â": "a", "ã": "a", "ä": "a",
	"Á": "A", "À": "A", "Â": "A", "Ã": "A", "Ä": "A",
	"é": "e", "è": "e", "ê": "e", "ë": "e",
	"É": "E", "È": "E", "Ê": "E", "Ë": "E",
	"í": "i", "ì": "i", "î": "i", "ï": "i",
	"Í": "I", "Ì": "I", "Î": "I", "Ï": "I",
	"ó": "o", "ò": "o", "ô": "o", "õ": "o", "ö": "o",
	"Ó": "O", "Ò": "O", "Ô": "O", "Õ": "O", "Ö": "O",
	"ú": "u", "ù": "u", "û": "u", "ü": "u",
	"Ú": "U", "Ù": "U", "Û": "U", "Ü": "U",
	"ç": "c", "Ç": "C",
}

const PT_KEYWORDS_TO_CANONICAL: Dictionary = {
	"se": "if",
	"senao_se": "elif",
	"senaose": "elif",
	"senao": "else",
	"para": "for",
	"em": "in",
	"enquanto": "while",
	"funcao": "func",
	"retornar": "return",
	"parar": "break",
	"continuar": "continue",
	"passar": "pass",
	"e": "and",
	"ou": "or",
	"nao": "not",
	"verdadeiro": "true",
	"falso": "false",
	"nulo": "null",
}

const PT_BUILTINS_TO_CANONICAL: Dictionary = {
	"mover_direita": "move_right",
	"mover_esquerda": "move_left",
	"pular": "jump",
	"minerar_direita": "mine_right",
	"minerar_esquerda": "mine_left",
	"minerar_cima": "mine_up",
	"minerar_baixo": "mine_down",
	"colocar_direita": "place_right",
	"colocar_esquerda": "place_left",
	"colocar_cima": "place_up",
	"colocar_baixo": "place_down",
	"inspecionar_direita": "inspect_right",
	"inspecionar_esquerda": "inspect_left",
	"inspecionar_cima": "inspect_up",
	"inspecionar_baixo": "inspect_down",
	"inspecionar_aqui": "inspect_here",
	"obter_pos": "get_pos",
	"obter_inventario": "get_inventory",
	"imprimir": "print",
	"intervalo": "range",
	"tamanho": "len",
	"texto": "str",
	"inteiro": "int",
	"abs": "abs",
}

const CANONICAL_TO_PT_BUILTINS: Dictionary = {
	"move_right": "mover_direita",
	"move_left": "mover_esquerda",
	"jump": "pular",
	"mine_right": "minerar_direita",
	"mine_left": "minerar_esquerda",
	"mine_up": "minerar_cima",
	"mine_down": "minerar_baixo",
	"place_right": "colocar_direita",
	"place_left": "colocar_esquerda",
	"place_up": "colocar_cima",
	"place_down": "colocar_baixo",
	"inspect_right": "inspecionar_direita",
	"inspect_left": "inspecionar_esquerda",
	"inspect_up": "inspecionar_cima",
	"inspect_down": "inspecionar_baixo",
	"inspect_here": "inspecionar_aqui",
	"get_pos": "obter_pos",
	"get_inventory": "obter_inventario",
	"print": "imprimir",
	"range": "intervalo",
	"len": "tamanho",
	"str": "texto",
	"int": "inteiro",
	"abs": "abs",
}

const EN_TO_PT_BLOCKS: Dictionary = {
	"air": "ar",
	"grass": "grama",
	"dirt": "terra",
	"stone": "pedra",
	"cobblestone": "pedregulho",
	"obsidian": "obsidiana",
	"wood": "madeira",
	"leaves": "folhas",
	"iron": "ferro",
	"gold": "ouro",
	"diamond": "diamante",
	"water": "agua",
	"lava": "lava",
	"bedrock": "bedrock",
	"any": "qualquer",
}

const PT_TO_EN_BLOCKS: Dictionary = {
	"ar": "air",
	"grama": "grass",
	"terra": "dirt",
	"pedra": "stone",
	"pedregulho": "cobblestone",
	"obsidiana": "obsidian",
	"madeira": "wood",
	"folhas": "leaves",
	"folha": "leaves",
	"ferro": "iron",
	"ouro": "gold",
	"diamante": "diamond",
	"agua": "water",
	"lava": "lava",
	"bedrock": "bedrock",
	"rocha_matriz": "bedrock",
	"qualquer": "any",
}

const CONSTRUCT_DISPLAY_PT: Dictionary = {
	"for": "loop para",
	"while": "loop enquanto",
	"if": "condicional se",
	"func_def": "função (funcao)",
}

const CONSTRUCT_DISPLAY_EN: Dictionary = {
	"for": "loop for",
	"while": "loop while",
	"if": "condicional if",
	"func_def": "função (func/def)",
}


## Strips Portuguese diacritics into ASCII base characters.
static func strip_accents(text: String) -> String:
	if text.is_empty():
		return text
	var out: String = ""
	for i in range(text.length()):
		var ch: String = text[i]
		out += String(ACCENT_MAP.get(ch, ch))
	return out


## Returns true if `c` is a valid identifier start character (ASCII letters, `_`, or Latin-1 Portuguese letters).
static func is_ident_start_char(c: String) -> bool:
	if c.is_empty():
		return false
	var code: int = c.unicode_at(0)
	if (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 95:
		return true
	return code >= 0xC0 and code <= 0xFF and code != 0xD7 and code != 0xF7


## Returns true if `c` is a valid identifier continuation character.
static func is_ident_char(c: String) -> bool:
	if is_ident_start_char(c):
		return true
	if c.is_empty():
		return false
	var code: int = c.unicode_at(0)
	return code >= 48 and code <= 57


## Maps a Portuguese keyword (accented or unaccented) to its canonical English keyword, or returns `ident` unchanged.
static func normalize_keyword(ident: String) -> String:
	var folded: String = strip_accents(ident)
	if folded == "Verdadeiro":
		return "true"
	if folded == "Falso":
		return "false"
	if folded == "Nulo":
		return "null"
	return String(PT_KEYWORDS_TO_CANONICAL.get(folded, ident))


## Maps a Portuguese built-in function name (accented or unaccented) to its canonical English name.
static func normalize_builtin_function(func_name: String) -> String:
	var folded: String = strip_accents(func_name)
	return String(PT_BUILTINS_TO_CANONICAL.get(folded, func_name))


## Returns the display name of a canonical built-in command in `lang`.
static func get_builtin_display_name(canonical_name: String, lang: int) -> String:
	if lang == CodeLanguage.PT:
		return String(CANONICAL_TO_PT_BUILTINS.get(canonical_name, canonical_name))
	return canonical_name


## Returns the checklist display label of an AST construct in `lang`.
static func get_construct_display_name(construct_key: String, lang: int) -> String:
	if lang == CodeLanguage.PT:
		return String(CONSTRUCT_DISPLAY_PT.get(construct_key, construct_key))
	return String(CONSTRUCT_DISPLAY_EN.get(construct_key, construct_key))


## Normalizes either a Portuguese or English block identifier to its canonical internal English ID.
static func normalize_block_id(raw_block: String) -> String:
	var clean: String = strip_accents(raw_block.strip_edges().to_lower())
	return String(PT_TO_EN_BLOCKS.get(clean, clean))


## Localizes a canonical English block ID for display/return in `lang`.
static func localize_block_id(canonical_block: String, lang: int) -> String:
	var clean: String = canonical_block.strip_edges().to_lower()
	if lang == CodeLanguage.PT:
		return String(EN_TO_PT_BLOCKS.get(clean, clean))
	return clean


## Returns a shallow localized copy of the inventory dictionary with keys formatted for `lang`.
static func localize_inventory_dict(inv: Dictionary, lang: int) -> Dictionary:
	if lang != CodeLanguage.PT:
		return inv.duplicate(true)
	var out: Dictionary = {}
	for k: Variant in inv.keys():
		var key_str: String = localize_block_id(str(k), lang)
		out[key_str] = inv[k]
	return out


## Returns the short toggle badge text (`"PT"` or `"EN"`).
static func get_language_short_label(lang: int) -> String:
	return "PT" if lang == CodeLanguage.PT else "EN"
