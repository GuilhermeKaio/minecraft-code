class_name MiniScriptInterpreter
extends RefCounted

signal output_printed(message: String)
signal line_executed(line_number: int)
signal active_lines_changed(context_lines: Array[int], action_line: int)
signal action_completed(action_name: String, success: bool)
signal runtime_error(message: String, line_number: int)

const MAX_OPS_WITHOUT_ACTION: int = 2500

var miner: MinerAgent
var code_language: int = MiniScriptLanguage.CodeLanguage.PT
var stop_requested: bool = false
var _ops_without_action: int = 0
var _globals: Dictionary = {}
var _functions: Dictionary = {} # func_name -> Dictionary {params, body, line}
var _metrics: Dictionary = {}
var _batch_lines: Array[int] = []


class ControlSignal:
	var kind: String = "" # "return", "break", "continue"
	var value: Variant = null

	func _init(p_kind: String, p_value: Variant = null) -> void:
		kind = p_kind
		value = p_value


func stop() -> void:
	stop_requested = true


func get_last_metrics() -> Dictionary:
	return _metrics.duplicate(true)


func _reset_metrics(source_code: String) -> void:
	_metrics = {
		"effective_lines": _count_effective_lines(source_code),
		"action_count": 0,
		"inspect_count": 0,
		"blocks_mined": 0,
		"blocks_placed": 0,
		"steps_executed": 0,
		"ast_counts": {
			"if": 0,
			"while": 0,
			"for": 0,
			"func_def": 0,
			"call": 0,
		},
		"constructs_used": [],
		"commands_used": [],
	}


func execute(source_code: String, target_miner: MinerAgent) -> Dictionary:
	miner = target_miner
	stop_requested = false
	_ops_without_action = 0
	_globals = {
		"miner": "MINER_OBJECT",
		"minerador": "MINER_OBJECT",
	}
	_functions = {}
	_batch_lines.clear()
	_reset_metrics(source_code)

	var tokenize_res: Dictionary = _tokenize(source_code)
	if not tokenize_res["ok"]:
		var err_msg: String = tokenize_res["error"]
		var err_line: int = tokenize_res["line"]
		runtime_error.emit(err_msg, err_line)
		return {"ok": false, "error": err_msg, "line": err_line, "metrics": get_last_metrics()}

	var tokens: Array = tokenize_res["tokens"]
	var parser := _Parser.new(tokens)
	var parse_res: Dictionary = parser.parse_program()
	if not parse_res["ok"]:
		var err_msg: String = parse_res["error"]
		var err_line: int = parse_res["line"]
		runtime_error.emit(err_msg, err_line)
		return {"ok": false, "error": err_msg, "line": err_line, "metrics": get_last_metrics()}

	var ast_body: Array = parse_res["body"]
	_collect_ast_stats(ast_body)

	var exec_res: Dictionary = await _exec_block(ast_body, _globals)
	if not exec_res["ok"]:
		runtime_error.emit(exec_res["error"], exec_res["line"])
		exec_res["metrics"] = get_last_metrics()
		return exec_res

	return {"ok": true, "error": "", "line": -1, "metrics": get_last_metrics()}


# ============================================================================
# LEXER (Indentation-aware Python/GDScript style + semicolon support)
# ============================================================================
func _tokenize(source: String) -> Dictionary:
	var tokens: Array = []
	var lines: PackedStringArray = source.replace("\r\n", "\n").replace("\r", "\n").split("\n")
	var indent_stack: Array[int] = [0]

	for line_idx in range(lines.size()):
		var line_num: int = line_idx + 1
		var raw_line: String = lines[line_idx]

		# Calculate leading indentation (1 tab = 4 spaces)
		var i: int = 0
		var indent: int = 0
		while i < raw_line.length():
			var ch: String = raw_line[i]
			if ch == " ":
				indent += 1
				i += 1
			elif ch == "\t":
				indent += 4
				i += 1
			else:
				break

		# Check if rest of line is blank or comment
		var trimmed: String = raw_line.substr(i).strip_edges()
		if trimmed == "" or trimmed.begins_with("#") or trimmed.begins_with("//"):
			continue

		# Handle indentation changes
		var current_indent: int = indent_stack.back()
		if indent > current_indent:
			indent_stack.append(indent)
			tokens.append({"type": "INDENT", "value": indent, "line": line_num})
		elif indent < current_indent:
			while indent_stack.size() > 1 and indent < indent_stack.back():
				indent_stack.pop_back()
				tokens.append({"type": "DEDENT", "value": indent, "line": line_num})
			if indent != indent_stack.back():
				return {
					"ok": false,
					"error": "Erro de indentacao na linha %d." % line_num,
					"line": line_num
				}

		# Tokenize the line contents
		var n: int = raw_line.length()
		while i < n:
			var c: String = raw_line[i]
			if c == " " or c == "\t":
				i += 1
				continue
			if c == "#" or (c == "/" and i + 1 < n and raw_line[i + 1] == "/"):
				break

			# Strings
			if c == "\"" or c == "'":
				var quote: String = c
				i += 1
				var s: String = ""
				var closed: bool = false
				while i < n:
					if raw_line[i] == "\\" and i + 1 < n:
						var next_c: String = raw_line[i + 1]
						if next_c == "n":
							s += "\n"
						elif next_c == "t":
							s += "\t"
						else:
							s += next_c
						i += 2
						continue
					if raw_line[i] == quote:
						closed = true
						i += 1
						break
					s += raw_line[i]
					i += 1
				if not closed:
					return {
						"ok": false,
						"error": "Texto (string) nao fechado na linha %d." % line_num,
						"line": line_num
					}
				tokens.append({"type": "STRING", "value": s, "line": line_num})
				continue

			# Numbers
			if _is_digit(c):
				var num_str: String = ""
				var has_dot: bool = false
				while i < n and (_is_digit(raw_line[i]) or (raw_line[i] == "." and not has_dot)):
					if raw_line[i] == ".":
						has_dot = true
					num_str += raw_line[i]
					i += 1
				var val: Variant
				if has_dot:
					val = float(num_str)
				else:
					val = int(num_str)
				tokens.append({"type": "NUMBER", "value": val, "line": line_num})
				continue

			# Identifiers / Keywords
			if _is_alpha(c):
				var ident: String = ""
				while i < n and (_is_alpha(raw_line[i]) or _is_digit(raw_line[i])):
					ident += raw_line[i]
					i += 1
				tokens.append({"type": "IDENT", "value": ident, "line": line_num})
				continue

			# Two-character operators
			if i + 1 < n:
				var two: String = raw_line.substr(i, 2)
				if two in ["==", "!=", "<=", ">=", "+=", "-=", "*=", "/=", "&&", "||"]:
					tokens.append({"type": "OP", "value": two, "line": line_num})
					i += 2
					continue

			# Single-character punctuation / operators
			if c in ["+", "-", "*", "/", "%", "=", "<", ">", "!", "(", ")", "[", "]", ":", ",", ".", ";"]:
				if c == ";":
					tokens.append({"type": "NEWLINE", "value": ";", "line": line_num})
				else:
					tokens.append({"type": "OP", "value": c, "line": line_num})
				i += 1
				continue

			return {
				"ok": false,
				"error": "Caractere inesperado '%s' na linha %d." % [c, line_num],
				"line": line_num
			}

		tokens.append({"type": "NEWLINE", "value": "\n", "line": line_num})

	while indent_stack.size() > 1:
		indent_stack.pop_back()
		tokens.append({"type": "DEDENT", "value": 0, "line": lines.size()})

	tokens.append({"type": "EOF", "value": "", "line": lines.size()})
	return {"ok": true, "tokens": tokens}


func _is_digit(c: String) -> bool:
	var code: int = c.unicode_at(0)
	return code >= 48 and code <= 57


func _is_alpha(c: String) -> bool:
	return MiniScriptLanguage.is_ident_start_char(c)


# ============================================================================
# PARSER (Recursive Descent)
# ============================================================================
class _Parser:
	var tokens: Array
	var pos: int = 0
	var error: String = ""
	var error_line: int = 1

	func _init(p_tokens: Array) -> void:
		tokens = p_tokens

	func _peek(offset: int = 0) -> Dictionary:
		var idx: int = clampi(pos + offset, 0, tokens.size() - 1)
		return tokens[idx]

	func _advance() -> Dictionary:
		var tok: Dictionary = _peek()
		if pos < tokens.size() - 1:
			pos += 1
		return tok

	func _match(type: String, value: Variant = null) -> bool:
		var tok: Dictionary = _peek()
		if tok["type"] != type:
			return false
		if value != null and tok["value"] != value:
			return false
		pos += 1
		return true

	func _kw(tok: Dictionary) -> String:
		if tok.get("type") != "IDENT":
			return ""
		return MiniScriptLanguage.normalize_keyword(String(tok["value"]))

	func _match_kw(canonical: String) -> bool:
		if _kw(_peek()) != canonical:
			return false
		pos += 1
		return true

	func _skip_newlines() -> void:
		while _peek()["type"] == "NEWLINE":
			pos += 1

	func _fail(msg: String, line: int) -> void:
		if error == "":
			error = msg
			error_line = line

	func parse_program() -> Dictionary:
		var body: Array = []
		_skip_newlines()
		while _peek()["type"] != "EOF" and error == "":
			var stmt: Dictionary = _parse_stmt()
			if error != "":
				break
			if not stmt.is_empty():
				body.append(stmt)
			_skip_newlines()
		if error != "":
			return {"ok": false, "error": error, "line": error_line}
		return {"ok": true, "body": body}

	func _parse_suite() -> Array:
		var stmts: Array = []
		if _match("NEWLINE"):
			_skip_newlines()
			if not _match("INDENT"):
				var tok: Dictionary = _peek()
				_fail("Esperava bloco indentado na linha %d." % tok["line"], tok["line"])
				return stmts
			_skip_newlines()
			while _peek()["type"] != "DEDENT" and _peek()["type"] != "EOF" and error == "":
				var s: Dictionary = _parse_stmt()
				if error != "":
					return stmts
				if not s.is_empty():
					stmts.append(s)
				_skip_newlines()
			if not _match("DEDENT") and _peek()["type"] != "EOF":
				var tok: Dictionary = _peek()
				_fail("Fim de bloco indentado invalido na linha %d." % tok["line"], tok["line"])
		else:
			# Single-line suite after ':' (e.g., if cond: move_right(); mine_down())
			while _peek()["type"] != "NEWLINE" and _peek()["type"] != "DEDENT" and _peek()["type"] != "EOF" and error == "":
				var s: Dictionary = _parse_simple_stmt()
				if error != "":
					return stmts
				if not s.is_empty():
					stmts.append(s)
				if _peek()["type"] == "NEWLINE" and _peek()["value"] == ";":
					pos += 1
				else:
					break
			_match("NEWLINE")
		return stmts

	func _parse_stmt() -> Dictionary:
		var kw: String = _kw(_peek())
		if kw == "if":
			return _parse_if()
		if kw == "while":
			return _parse_while()
		if kw == "for":
			return _parse_for()
		if kw == "func" or kw == "def":
			return _parse_func()
		var simple: Dictionary = _parse_simple_stmt()
		_match("NEWLINE")
		return simple

	func _parse_if() -> Dictionary:
		var line: int = _advance()["line"] # consume 'if' / 'se'
		var cond: Dictionary = _parse_expr()
		if not _match("OP", ":"):
			_fail("Esperava ':' apos condicao do 'if' na linha %d." % line, line)
			return {}
		var then_body: Array = _parse_suite()
		var elif_branches: Array = []
		var else_body: Array = []

		_skip_newlines()
		while error == "" and (_kw(_peek()) == "elif" or (_kw(_peek()) == "else" and _kw(_peek(1)) == "if")):
			var elif_line: int = _advance()["line"]
			if _kw(tokens[pos - 1]) == "else":
				_advance() # consume 'se' / 'if'
			var elif_cond: Dictionary = _parse_expr()
			if not _match("OP", ":"):
				_fail("Esperava ':' apos 'elif' na linha %d." % elif_line, elif_line)
				return {}
			var elif_suite: Array = _parse_suite()
			elif_branches.append({"cond": elif_cond, "body": elif_suite, "line": elif_line})
			_skip_newlines()

		if _kw(_peek()) == "else" and error == "":
			var else_line: int = _advance()["line"]
			if not _match("OP", ":"):
				_fail("Esperava ':' apos 'else' na linha %d." % else_line, else_line)
				return {}
			else_body = _parse_suite()

		return {
			"kind": "if",
			"cond": cond,
			"then": then_body,
			"elifs": elif_branches,
			"else": else_body,
			"line": line
		}

	func _parse_while() -> Dictionary:
		var line: int = _advance()["line"] # consume 'while' / 'enquanto'
		var cond: Dictionary = _parse_expr()
		if not _match("OP", ":"):
			_fail("Esperava ':' apos condicao do 'while' na linha %d." % line, line)
			return {}
		var body: Array = _parse_suite()
		return {"kind": "while", "cond": cond, "body": body, "line": line}

	func _parse_for() -> Dictionary:
		var line: int = _advance()["line"] # consume 'for' / 'para'
		var var_tok: Dictionary = _peek()
		if var_tok["type"] != "IDENT":
			_fail("Esperava nome de variavel apos 'for' na linha %d." % line, line)
			return {}
		pos += 1
		if not _match_kw("in"):
			_fail("Esperava 'in' / 'em' no loop 'for' na linha %d." % line, line)
			return {}
		var iter_expr: Dictionary = _parse_expr()
		if not _match("OP", ":"):
			_fail("Esperava ':' apos cabecalho do 'for' na linha %d." % line, line)
			return {}
		var body: Array = _parse_suite()
		return {
			"kind": "for",
			"var": var_tok["value"],
			"iter": iter_expr,
			"body": body,
			"line": line
		}

	func _parse_func() -> Dictionary:
		var line: int = _advance()["line"] # consume 'func', 'def' or 'funcao'
		var name_tok: Dictionary = _peek()
		if name_tok["type"] != "IDENT":
			_fail("Esperava nome da funcao na linha %d." % line, line)
			return {}
		pos += 1
		if not _match("OP", "("):
			_fail("Esperava '(' apos nome da funcao na linha %d." % line, line)
			return {}
		var params: Array[String] = []
		if not _match("OP", ")"):
			while true:
				var p_tok: Dictionary = _peek()
				if p_tok["type"] != "IDENT":
					_fail("Esperava nome de parametro na linha %d." % line, line)
					return {}
				pos += 1
				params.append(String(p_tok["value"]))
				if _match("OP", ","):
					continue
				elif _match("OP", ")"):
					break
				else:
					_fail("Esperava ')' na lista de parametros na linha %d." % line, line)
					return {}
		if not _match("OP", ":"):
			_fail("Esperava ':' apos declaracao da funcao na linha %d." % line, line)
			return {}
		var body: Array = _parse_suite()
		return {
			"kind": "func_def",
			"name": name_tok["value"],
			"params": params,
			"body": body,
			"line": line
		}

	func _parse_simple_stmt() -> Dictionary:
		var tok: Dictionary = _peek()
		var line: int = tok["line"]
		if tok["type"] == "IDENT":
			var raw_ident: String = tok["value"]
			var kw: String = _kw(tok)
			if kw == "pass":
				pos += 1
				return {"kind": "pass", "line": line}
			if kw == "break":
				pos += 1
				return {"kind": "break", "line": line}
			if kw == "continue":
				pos += 1
				return {"kind": "continue", "line": line}
			if kw == "return":
				pos += 1
				if _peek()["type"] in ["NEWLINE", "DEDENT", "EOF"]:
					return {"kind": "return", "expr": null, "line": line}
				return {"kind": "return", "expr": _parse_expr(), "line": line}
			if kw == "var":
				pos += 1
				var vtok: Dictionary = _peek()
				if vtok["type"] != "IDENT":
					_fail("Esperava nome de variavel apos 'var' na linha %d." % line, line)
					return {}
				pos += 1
				var init_expr: Variant = null
				if _match("OP", "="):
					init_expr = _parse_expr()
				return {"kind": "assign", "name": vtok["value"], "op": "=", "expr": init_expr, "line": line}

			# Check assignment: ident = expr, ident += expr, etc.
			var next_tok: Dictionary = _peek(1)
			if next_tok["type"] == "OP" and next_tok["value"] in ["=", "+=", "-=", "*=", "/="]:
				pos += 2
				var rhs: Dictionary = _parse_expr()
				return {
					"kind": "assign",
					"name": raw_ident,
					"op": next_tok["value"],
					"expr": rhs,
					"line": line
				}

		var expr: Dictionary = _parse_expr()
		return {"kind": "expr", "expr": expr, "line": line}

	func _parse_expr() -> Dictionary:
		return _parse_or()

	func _parse_or() -> Dictionary:
		var left: Dictionary = _parse_and()
		while _kw(_peek()) == "or" or (_peek()["type"] == "OP" and _peek()["value"] == "||"):
			var line: int = _advance()["line"]
			var right: Dictionary = _parse_and()
			left = {"kind": "binary", "op": "or", "left": left, "right": right, "line": line}
		return left

	func _parse_and() -> Dictionary:
		var left: Dictionary = _parse_not()
		while _kw(_peek()) == "and" or (_peek()["type"] == "OP" and _peek()["value"] == "&&"):
			var line: int = _advance()["line"]
			var right: Dictionary = _parse_not()
			left = {"kind": "binary", "op": "and", "left": left, "right": right, "line": line}
		return left

	func _parse_not() -> Dictionary:
		if _kw(_peek()) == "not" or (_peek()["type"] == "OP" and _peek()["value"] == "!"):
			var line: int = _advance()["line"]
			return {"kind": "unary", "op": "not", "expr": _parse_not(), "line": line}
		return _parse_comparison()

	func _parse_comparison() -> Dictionary:
		var left: Dictionary = _parse_additive()
		while true:
			var tok: Dictionary = _peek()
			var kw: String = _kw(tok)
			if tok["type"] == "OP" and tok["value"] in ["==", "!=", "<", "<=", ">", ">="]:
				pos += 1
				var right: Dictionary = _parse_additive()
				left = {"kind": "binary", "op": tok["value"], "left": left, "right": right, "line": tok["line"]}
			elif kw == "in":
				pos += 1
				var right: Dictionary = _parse_additive()
				left = {"kind": "binary", "op": "in", "left": left, "right": right, "line": tok["line"]}
			elif kw == "not" and _kw(_peek(1)) == "in":
				pos += 2
				var right: Dictionary = _parse_additive()
				left = {"kind": "binary", "op": "not_in", "left": left, "right": right, "line": tok["line"]}
			else:
				break
		return left

	func _parse_additive() -> Dictionary:
		var left: Dictionary = _parse_multiplicative()
		while _peek()["type"] == "OP" and _peek()["value"] in ["+", "-"]:
			var tok: Dictionary = _advance()
			var right: Dictionary = _parse_multiplicative()
			left = {"kind": "binary", "op": tok["value"], "left": left, "right": right, "line": tok["line"]}
		return left

	func _parse_multiplicative() -> Dictionary:
		var left: Dictionary = _parse_unary()
		while _peek()["type"] == "OP" and _peek()["value"] in ["*", "/", "%"]:
			var tok: Dictionary = _advance()
			var right: Dictionary = _parse_unary()
			left = {"kind": "binary", "op": tok["value"], "left": left, "right": right, "line": tok["line"]}
		return left

	func _parse_unary() -> Dictionary:
		if _peek()["type"] == "OP" and _peek()["value"] in ["-", "+"]:
			var tok: Dictionary = _advance()
			return {"kind": "unary", "op": tok["value"], "expr": _parse_unary(), "line": tok["line"]}
		return _parse_postfix()

	func _parse_postfix() -> Dictionary:
		var node: Dictionary = _parse_primary()
		while error == "":
			if _match("OP", "("):
				var args: Array = []
				if not _match("OP", ")"):
					while true:
						args.append(_parse_expr())
						if _match("OP", ","):
							continue
						elif _match("OP", ")"):
							break
						else:
							var tok: Dictionary = _peek()
							_fail("Esperava ')' na chamada de funcao na linha %d." % tok["line"], tok["line"])
							break
				node = {"kind": "call", "callee": node, "args": args, "line": node.get("line", 1)}
			elif _match("OP", "["):
				var idx_expr: Dictionary = _parse_expr()
				if not _match("OP", "]"):
					var tok: Dictionary = _peek()
					_fail("Esperava ']' na linha %d." % tok["line"], tok["line"])
				node = {"kind": "index", "target": node, "index": idx_expr, "line": node.get("line", 1)}
			elif _match("OP", "."):
				var prop_tok: Dictionary = _peek()
				if prop_tok["type"] != "IDENT":
					_fail("Esperava identificador apos '.' na linha %d." % prop_tok["line"], prop_tok["line"])
					break
				pos += 1
				node = {"kind": "member", "target": node, "member": prop_tok["value"], "line": prop_tok["line"]}
			else:
				break
		return node

	func _parse_primary() -> Dictionary:
		var tok: Dictionary = _peek()
		var line: int = tok["line"]
		if tok["type"] == "NUMBER":
			pos += 1
			return {"kind": "literal", "value": tok["value"], "line": line}
		if tok["type"] == "STRING":
			pos += 1
			return {"kind": "literal", "value": tok["value"], "line": line}
		if tok["type"] == "IDENT":
			pos += 1
			var v: String = tok["value"]
			var kw_lit: String = MiniScriptLanguage.normalize_keyword(v)
			if kw_lit == "true" or v == "True":
				return {"kind": "literal", "value": true, "line": line}
			if kw_lit == "false" or v == "False":
				return {"kind": "literal", "value": false, "line": line}
			if kw_lit == "null" or v == "None":
				return {"kind": "literal", "value": null, "line": line}
			return {"kind": "ident", "name": v, "line": line}
		if _match("OP", "("):
			var inner: Dictionary = _parse_expr()
			if not _match("OP", ")"):
				_fail("Esperava ')' na linha %d." % line, line)
			return inner
		if _match("OP", "["):
			var items: Array = []
			if not _match("OP", "]"):
				while true:
					items.append(_parse_expr())
					if _match("OP", ","):
						continue
					elif _match("OP", "]"):
						break
					else:
						_fail("Esperava ']' na lista na linha %d." % line, line)
						break
			return {"kind": "list", "items": items, "line": line}

		_fail("Expressao inesperada ('%s') na linha %d." % [str(tok["value"]), line], line)
		pos += 1
		return {"kind": "literal", "value": null, "line": line}


# ============================================================================
# AST EVALUATOR (Async with Miner API & Infinite Loop Guard)
# ============================================================================
func _exec_block(stmts: Array, env: Dictionary) -> Dictionary:
	for stmt: Dictionary in stmts:
		if stop_requested:
			return {"ok": true, "signal": ControlSignal.new("return", null), "line": -1}
		var res: Dictionary = await _exec_stmt(stmt, env)
		if not res["ok"]:
			return res
		if res.get("signal") != null:
			return res
	return {"ok": true, "signal": null, "line": -1}


func _count_effective_lines(source: String) -> int:
	var count: int = 0
	var lines: PackedStringArray = source.replace("\r\n", "\n").replace("\r", "\n").split("\n")
	for raw_line: String in lines:
		var trimmed: String = raw_line.strip_edges()
		if trimmed == "" or trimmed.begins_with("#") or trimmed.begins_with("//"):
			continue
		count += 1
	return count


func _collect_ast_stats(stmts: Array) -> void:
	_walk_block_stats(stmts)
	var counts: Dictionary = _metrics["ast_counts"]
	var used: Array[String] = []
	for key: String in ["if", "while", "for", "func_def"]:
		if int(counts.get(key, 0)) > 0:
			used.append(key)
	_metrics["constructs_used"] = used


func _walk_block_stats(stmts: Array) -> void:
	var counts: Dictionary = _metrics["ast_counts"]
	for stmt: Dictionary in stmts:
		var kind: String = stmt.get("kind", "")
		if counts.has(kind):
			counts[kind] = int(counts[kind]) + 1
		match kind:
			"if":
				_walk_expr_stats(stmt.get("cond"))
				_walk_block_stats(stmt.get("then", []))
				for eb: Dictionary in stmt.get("elifs", []):
					_walk_expr_stats(eb.get("cond"))
					_walk_block_stats(eb.get("body", []))
				_walk_block_stats(stmt.get("else", []))
			"while":
				_walk_expr_stats(stmt.get("cond"))
				_walk_block_stats(stmt.get("body", []))
			"for":
				_walk_expr_stats(stmt.get("iter"))
				_walk_block_stats(stmt.get("body", []))
			"func_def":
				_walk_block_stats(stmt.get("body", []))
			"assign", "return", "expr":
				_walk_expr_stats(stmt.get("expr"))


func _walk_expr_stats(expr: Variant) -> void:
	if typeof(expr) != TYPE_DICTIONARY or expr.is_empty():
		return
	var kind: String = expr.get("kind", "")
	match kind:
		"call":
			var counts: Dictionary = _metrics["ast_counts"]
			counts["call"] = int(counts["call"]) + 1
			_walk_expr_stats(expr.get("callee"))
			for arg: Variant in expr.get("args", []):
				_walk_expr_stats(arg)
		"binary":
			_walk_expr_stats(expr.get("left"))
			_walk_expr_stats(expr.get("right"))
		"unary":
			_walk_expr_stats(expr.get("expr"))
		"index":
			_walk_expr_stats(expr.get("target"))
			_walk_expr_stats(expr.get("index"))
		"member":
			_walk_expr_stats(expr.get("target"))
		"list":
			for item: Variant in expr.get("items", []):
				_walk_expr_stats(item)


func _exec_stmt(stmt: Dictionary, env: Dictionary) -> Dictionary:
	if stop_requested:
		return {"ok": true, "signal": ControlSignal.new("return", null), "line": -1}
	if miner != null and miner.is_hazard_triggered:
		return _build_hazard_error(int(stmt.get("line", 1)))

	var line: int = int(stmt.get("line", 1))
	if not (line in _batch_lines):
		_batch_lines.append(line)
	line_executed.emit(line)
	_metrics["steps_executed"] = int(_metrics.get("steps_executed", 0)) + 1

	_ops_without_action += 1
	if _ops_without_action > MAX_OPS_WITHOUT_ACTION:
		return {
			"ok": false,
			"error": "Loop infinito detectado na linha %d (muitas iteracoes sem acao do Miner)." % line,
			"line": line
		}

	var kind: String = stmt.get("kind", "")
	match kind:
		"pass":
			return {"ok": true, "signal": null, "line": line}
		"break":
			return {"ok": true, "signal": ControlSignal.new("break"), "line": line}
		"continue":
			return {"ok": true, "signal": ControlSignal.new("continue"), "line": line}
		"return":
			var ret_val: Variant = null
			if stmt["expr"] != null:
				var er: Dictionary = await _eval_expr(stmt["expr"], env)
				if not er["ok"]:
					return er
				ret_val = er["value"]
			return {"ok": true, "signal": ControlSignal.new("return", ret_val), "line": line}
		"func_def":
			_functions[stmt["name"]] = {
				"params": stmt["params"],
				"body": stmt["body"],
				"line": line
			}
			return {"ok": true, "signal": null, "line": line}
		"assign":
			var name: String = stmt["name"]
			var op: String = stmt["op"]
			var rhs_val: Variant = null
			if stmt["expr"] != null:
				var er: Dictionary = await _eval_expr(stmt["expr"], env)
				if not er["ok"]:
					return er
				rhs_val = er["value"]
			if op == "=":
				env[name] = rhs_val
			else:
				if not env.has(name) and not _globals.has(name):
					return {
						"ok": false,
						"error": "Variavel '%s' nao definida na linha %d." % [name, line],
						"line": line
					}
				var cur: Variant = env.get(name, _globals.get(name))
				var base_op: String = op.substr(0, 1)
				var bin_res: Dictionary = _apply_binary_op(base_op, cur, rhs_val, line)
				if not bin_res["ok"]:
					return bin_res
				env[name] = bin_res["value"]
			return {"ok": true, "signal": null, "line": line}
		"expr":
			var er: Dictionary = await _eval_expr(stmt["expr"], env)
			if not er["ok"]:
				return er
			return {"ok": true, "signal": null, "line": line}
		"if":
			var cond_res: Dictionary = await _eval_expr(stmt["cond"], env)
			if not cond_res["ok"]:
				return cond_res
			if _is_truthy(cond_res["value"]):
				return await _exec_block(stmt["then"], env)
			for eb: Dictionary in stmt["elifs"]:
				var ec_res: Dictionary = await _eval_expr(eb["cond"], env)
				if not ec_res["ok"]:
					return ec_res
				if _is_truthy(ec_res["value"]):
					return await _exec_block(eb["body"], env)
			if not stmt["else"].is_empty():
				return await _exec_block(stmt["else"], env)
			return {"ok": true, "signal": null, "line": line}
		"while":
			while not stop_requested:
				var cond_res: Dictionary = await _eval_expr(stmt["cond"], env)
				if not cond_res["ok"]:
					return cond_res
				if not _is_truthy(cond_res["value"]):
					break
				var body_res: Dictionary = await _exec_block(stmt["body"], env)
				if not body_res["ok"]:
					return body_res
				var sig: ControlSignal = body_res.get("signal")
				if sig != null:
					if sig.kind == "break":
						break
					elif sig.kind == "continue":
						continue
					elif sig.kind == "return":
						return body_res
			return {"ok": true, "signal": null, "line": line}
		"for":
			var iter_res: Dictionary = await _eval_expr(stmt["iter"], env)
			if not iter_res["ok"]:
				return iter_res
			var iter_val: Variant = iter_res["value"]
			var elements: Array = []
			if typeof(iter_val) == TYPE_INT:
				for idx in range(int(iter_val)):
					elements.append(idx)
			elif typeof(iter_val) == TYPE_ARRAY:
				elements = iter_val
			elif typeof(iter_val) == TYPE_DICTIONARY:
				elements = iter_val.keys()
			else:
				return {
					"ok": false,
					"error": "Valor nao iteravel no 'for' na linha %d." % line,
					"line": line
				}
			var var_name: String = stmt["var"]
			for item: Variant in elements:
				if stop_requested:
					break
				env[var_name] = item
				var body_res: Dictionary = await _exec_block(stmt["body"], env)
				if not body_res["ok"]:
					return body_res
				var sig: ControlSignal = body_res.get("signal")
				if sig != null:
					if sig.kind == "break":
						break
					elif sig.kind == "continue":
						continue
					elif sig.kind == "return":
						return body_res
			return {"ok": true, "signal": null, "line": line}

	return {"ok": true, "signal": null, "line": line}


func _eval_expr(expr: Dictionary, env: Dictionary) -> Dictionary:
	var line: int = int(expr.get("line", 1))
	var kind: String = expr.get("kind", "")

	match kind:
		"literal":
			return {"ok": true, "value": expr["value"], "line": line}
		"ident":
			var name: String = expr["name"]
			if env.has(name):
				return {"ok": true, "value": env[name], "line": line}
			if _globals.has(name):
				return {"ok": true, "value": _globals[name], "line": line}
			return {
				"ok": false,
				"error": "Variavel '%s' nao encontrada na linha %d." % [name, line],
				"line": line
			}
		"list":
			var arr: Array = []
			for item_expr: Dictionary in expr["items"]:
				var ir: Dictionary = await _eval_expr(item_expr, env)
				if not ir["ok"]:
					return ir
				arr.append(ir["value"])
			return {"ok": true, "value": arr, "line": line}
		"unary":
			var sub: Dictionary = await _eval_expr(expr["expr"], env)
			if not sub["ok"]:
				return sub
			var v: Variant = sub["value"]
			var op: String = expr["op"]
			if op == "not":
				return {"ok": true, "value": not _is_truthy(v), "line": line}
			if op == "-":
				if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
					return {"ok": true, "value": -v, "line": line}
				return {"ok": false, "error": "Operador '-' invalido na linha %d." % line, "line": line}
			return {"ok": true, "value": v, "line": line}
		"binary":
			var op: String = expr["op"]
			if op == "and":
				var lr: Dictionary = await _eval_expr(expr["left"], env)
				if not lr["ok"]:
					return lr
				if not _is_truthy(lr["value"]):
					return {"ok": true, "value": false, "line": line}
				var rr: Dictionary = await _eval_expr(expr["right"], env)
				if not rr["ok"]:
					return rr
				return {"ok": true, "value": _is_truthy(rr["value"]), "line": line}
			if op == "or":
				var lr: Dictionary = await _eval_expr(expr["left"], env)
				if not lr["ok"]:
					return lr
				if _is_truthy(lr["value"]):
					return {"ok": true, "value": true, "line": line}
				var rr: Dictionary = await _eval_expr(expr["right"], env)
				if not rr["ok"]:
					return rr
				return {"ok": true, "value": _is_truthy(rr["value"]), "line": line}

			var l_res: Dictionary = await _eval_expr(expr["left"], env)
			if not l_res["ok"]:
				return l_res
			var r_res: Dictionary = await _eval_expr(expr["right"], env)
			if not r_res["ok"]:
				return r_res
			return _apply_binary_op(op, l_res["value"], r_res["value"], line)
		"index":
			var t_res: Dictionary = await _eval_expr(expr["target"], env)
			if not t_res["ok"]:
				return t_res
			var i_res: Dictionary = await _eval_expr(expr["index"], env)
			if not i_res["ok"]:
				return i_res
			var target_val: Variant = t_res["value"]
			var idx_val: Variant = i_res["value"]
			if typeof(target_val) == TYPE_DICTIONARY:
				if target_val.has(idx_val):
					return {"ok": true, "value": target_val[idx_val], "line": line}
				if typeof(idx_val) == TYPE_STRING:
					var canonical_k: String = MiniScriptLanguage.normalize_block_id(String(idx_val))
					var localized_k: String = MiniScriptLanguage.localize_block_id(canonical_k, code_language)
					if target_val.has(localized_k):
						return {"ok": true, "value": target_val[localized_k], "line": line}
					if target_val.has(canonical_k):
						return {"ok": true, "value": target_val[canonical_k], "line": line}
				return {"ok": true, "value": null, "line": line}
			if typeof(target_val) == TYPE_ARRAY and typeof(idx_val) == TYPE_INT:
				var idx_int: int = int(idx_val)
				if idx_int >= 0 and idx_int < target_val.size():
					return {"ok": true, "value": target_val[idx_int], "line": line}
				return {"ok": false, "error": "Indice %d fora dos limites na linha %d." % [idx_int, line], "line": line}
			return {"ok": false, "error": "Indexacao invalida na linha %d." % line, "line": line}
		"member":
			var t_res: Dictionary = await _eval_expr(expr["target"], env)
			if not t_res["ok"]:
				return t_res
			var target_val: Variant = t_res["value"]
			var member: String = expr["member"]
			if typeof(target_val) == TYPE_DICTIONARY and target_val.has(member):
				return {"ok": true, "value": target_val[member], "line": line}
			return {"ok": false, "error": "Propriedade '%s' nao encontrada na linha %d." % [member, line], "line": line}
		"call":
			var args: Array = []
			for arg_expr: Dictionary in expr["args"]:
				var ar: Dictionary = await _eval_expr(arg_expr, env)
				if not ar["ok"]:
					return ar
				args.append(ar["value"])

			var callee: Dictionary = expr["callee"]
			var func_name: String = ""
			if callee.get("kind") == "ident":
				func_name = callee["name"]
			elif callee.get("kind") == "member":
				# Support miner.move_right() as well as move_right()
				func_name = callee["member"]
			else:
				return {"ok": false, "error": "Chamada de funcao invalida na linha %d." % line, "line": line}

			return await _call_function(func_name, args, line)

	return {"ok": false, "error": "Expressao desconhecida na linha %d." % line, "line": line}


func _call_function(func_name: String, args: Array, line: int) -> Dictionary:
	if stop_requested:
		return {"ok": true, "value": null, "line": line}

	# 1. User-defined functions
	if _functions.has(func_name):
		var fn_def: Dictionary = _functions[func_name]
		var params: Array = fn_def["params"]
		if args.size() != params.size():
			return {
				"ok": false,
				"error": "Funcao '%s' espera %d argumento(s), recebeu %d na linha %d." % [func_name, params.size(), args.size(), line],
				"line": line
			}
		var local_env: Dictionary = _globals.duplicate()
		for idx in range(params.size()):
			local_env[params[idx]] = args[idx]
		var res: Dictionary = await _exec_block(fn_def["body"], local_env)
		if not res["ok"]:
			return res
		var sig: ControlSignal = res.get("signal")
		if sig != null and sig.kind == "return":
			return {"ok": true, "value": sig.value, "line": line}
		return {"ok": true, "value": null, "line": line}

	var canonical_fn: String = MiniScriptLanguage.normalize_builtin_function(func_name)

	# 2. Built-in Miner Action Commands (reset infinite-loop counter because they yield)
	var is_single_action: bool = canonical_fn in ["jump", "mine_left", "mine_right", "mine_up", "mine_down", "place_left", "place_right", "place_up", "place_down"]
	if is_single_action:
		_metrics["action_count"] = int(_metrics.get("action_count", 0)) + 1
		_emit_action_batch(line)
	elif canonical_fn in ["inspect_left", "inspect_right", "inspect_up", "inspect_down", "inspect_here"]:
		_metrics["inspect_count"] = int(_metrics.get("inspect_count", 0)) + 1

	match canonical_fn:
		"move_left":
			_record_command_used("move_left")
			_ops_without_action = 0
			var steps: int = clampi(int(args[0]) if args.size() > 0 else 1, 1, 500)
			var ok_move: bool = true
			for _i in range(steps):
				if stop_requested or miner == null:
					break
				_metrics["action_count"] = int(_metrics.get("action_count", 0)) + 1
				_emit_action_batch(line)
				ok_move = await miner.move_left()
				_batch_lines.clear()
				action_completed.emit("move_left", ok_move)
				if miner.is_hazard_triggered:
					return _build_hazard_error(line)
				if stop_requested or not ok_move:
					break
			return {"ok": true, "value": ok_move, "line": line}

		"move_right":
			_record_command_used("move_right")
			_ops_without_action = 0
			var steps: int = clampi(int(args[0]) if args.size() > 0 else 1, 1, 500)
			var ok_move: bool = true
			for _i in range(steps):
				if stop_requested or miner == null:
					break
				_metrics["action_count"] = int(_metrics.get("action_count", 0)) + 1
				_emit_action_batch(line)
				ok_move = await miner.move_right()
				_batch_lines.clear()
				action_completed.emit("move_right", ok_move)
				if miner.is_hazard_triggered:
					return _build_hazard_error(line)
				if stop_requested or not ok_move:
					break
			return {"ok": true, "value": ok_move, "line": line}

		"jump":
			_record_command_used("jump")
			_ops_without_action = 0
			var res_b: bool = await miner.jump() if miner else false
			_batch_lines.clear()
			action_completed.emit("jump", res_b)
			if miner != null and miner.is_hazard_triggered:
				return _build_hazard_error(line)
			return {"ok": true, "value": res_b, "line": line}

		"mine_left":
			_record_command_used("mine_left")
			_ops_without_action = 0
			var res_b: bool = await miner.mine_left() if miner else false
			_batch_lines.clear()
			if res_b:
				_metrics["blocks_mined"] = int(_metrics.get("blocks_mined", 0)) + 1
			action_completed.emit("mine_left", res_b)
			if miner != null and miner.is_hazard_triggered:
				return _build_hazard_error(line)
			return {"ok": true, "value": res_b, "line": line}

		"mine_right":
			_record_command_used("mine_right")
			_ops_without_action = 0
			var res_b: bool = await miner.mine_right() if miner else false
			_batch_lines.clear()
			if res_b:
				_metrics["blocks_mined"] = int(_metrics.get("blocks_mined", 0)) + 1
			action_completed.emit("mine_right", res_b)
			if miner != null and miner.is_hazard_triggered:
				return _build_hazard_error(line)
			return {"ok": true, "value": res_b, "line": line}

		"mine_up":
			_record_command_used("mine_up")
			_ops_without_action = 0
			var res_b: bool = await miner.mine_up() if miner else false
			_batch_lines.clear()
			if res_b:
				_metrics["blocks_mined"] = int(_metrics.get("blocks_mined", 0)) + 1
			action_completed.emit("mine_up", res_b)
			if miner != null and miner.is_hazard_triggered:
				return _build_hazard_error(line)
			return {"ok": true, "value": res_b, "line": line}

		"mine_down":
			_record_command_used("mine_down")
			_ops_without_action = 0
			var res_b: bool = await miner.mine_down() if miner else false
			_batch_lines.clear()
			if res_b:
				_metrics["blocks_mined"] = int(_metrics.get("blocks_mined", 0)) + 1
			action_completed.emit("mine_down", res_b)
			if miner != null and miner.is_hazard_triggered:
				return _build_hazard_error(line)
			return {"ok": true, "value": res_b, "line": line}

		"place_left":
			_record_command_used("place_left")
			_ops_without_action = 0
			var btype: String = MiniScriptLanguage.normalize_block_id(str(args[0])) if args.size() > 0 else "stone"
			var res_b: bool = await miner.place_left(btype) if miner else false
			_batch_lines.clear()
			if res_b:
				_metrics["blocks_placed"] = int(_metrics.get("blocks_placed", 0)) + 1
			action_completed.emit("place_left", res_b)
			if miner != null and miner.is_hazard_triggered:
				return _build_hazard_error(line)
			return {"ok": true, "value": res_b, "line": line}

		"place_right":
			_record_command_used("place_right")
			_ops_without_action = 0
			var btype: String = MiniScriptLanguage.normalize_block_id(str(args[0])) if args.size() > 0 else "stone"
			var res_b: bool = await miner.place_right(btype) if miner else false
			_batch_lines.clear()
			if res_b:
				_metrics["blocks_placed"] = int(_metrics.get("blocks_placed", 0)) + 1
			action_completed.emit("place_right", res_b)
			if miner != null and miner.is_hazard_triggered:
				return _build_hazard_error(line)
			return {"ok": true, "value": res_b, "line": line}

		"place_up":
			_record_command_used("place_up")
			_ops_without_action = 0
			var btype: String = MiniScriptLanguage.normalize_block_id(str(args[0])) if args.size() > 0 else "stone"
			var res_b: bool = await miner.place_up(btype) if miner else false
			_batch_lines.clear()
			if res_b:
				_metrics["blocks_placed"] = int(_metrics.get("blocks_placed", 0)) + 1
			action_completed.emit("place_up", res_b)
			if miner != null and miner.is_hazard_triggered:
				return _build_hazard_error(line)
			return {"ok": true, "value": res_b, "line": line}

		"place_down":
			_record_command_used("place_down")
			_ops_without_action = 0
			var btype: String = MiniScriptLanguage.normalize_block_id(str(args[0])) if args.size() > 0 else "stone"
			var res_b: bool = await miner.place_down(btype) if miner else false
			_batch_lines.clear()
			if res_b:
				_metrics["blocks_placed"] = int(_metrics.get("blocks_placed", 0)) + 1
			action_completed.emit("place_down", res_b)
			if miner != null and miner.is_hazard_triggered:
				return _build_hazard_error(line)
			return {"ok": true, "value": res_b, "line": line}

		# 3. Built-in Miner Sensors & State Queries
		"inspect_left":
			_record_command_used("inspect_left")
			var raw_block: String = miner.inspect_left() if miner else "air"
			return {"ok": true, "value": MiniScriptLanguage.localize_block_id(raw_block, code_language), "line": line}

		"inspect_right":
			_record_command_used("inspect_right")
			var raw_block: String = miner.inspect_right() if miner else "air"
			return {"ok": true, "value": MiniScriptLanguage.localize_block_id(raw_block, code_language), "line": line}

		"inspect_up":
			_record_command_used("inspect_up")
			var raw_block: String = miner.inspect_up() if miner else "air"
			return {"ok": true, "value": MiniScriptLanguage.localize_block_id(raw_block, code_language), "line": line}

		"inspect_down":
			_record_command_used("inspect_down")
			var raw_block: String = miner.inspect_down() if miner else "air"
			return {"ok": true, "value": MiniScriptLanguage.localize_block_id(raw_block, code_language), "line": line}

		"inspect_here":
			_record_command_used("inspect_here")
			var raw_block: String = miner.inspect_here() if miner else "air"
			return {"ok": true, "value": MiniScriptLanguage.localize_block_id(raw_block, code_language), "line": line}

		"get_pos":
			_record_command_used("get_pos")
			return {"ok": true, "value": miner.get_pos_dict() if miner else {"x": 0, "y": 0}, "line": line}

		"get_inventory":
			_record_command_used("get_inventory")
			var raw_inv: Dictionary = miner.get_inventory_dict() if miner else {}
			return {"ok": true, "value": MiniScriptLanguage.localize_inventory_dict(raw_inv, code_language), "line": line}

		# 4. General Built-in Utilities
		"print":
			_record_command_used("print")
			var parts: PackedStringArray = PackedStringArray()
			for a: Variant in args:
				parts.append(str(a))
			var msg: String = " ".join(parts)
			output_printed.emit(msg)
			return {"ok": true, "value": null, "line": line}

		"range":
			var arr: Array = []
			if args.size() == 1:
				for i in range(int(args[0])):
					arr.append(i)
			elif args.size() == 2:
				for i in range(int(args[0]), int(args[1])):
					arr.append(i)
			elif args.size() >= 3:
				for i in range(int(args[0]), int(args[1]), int(args[2])):
					arr.append(i)
			return {"ok": true, "value": arr, "line": line}

		"len":
			if args.size() >= 1:
				var v: Variant = args[0]
				if typeof(v) in [TYPE_ARRAY, TYPE_DICTIONARY, TYPE_STRING]:
					return {"ok": true, "value": v.size() if typeof(v) != TYPE_STRING else v.length(), "line": line}
			return {"ok": true, "value": 0, "line": line}

		"str":
			return {"ok": true, "value": str(args[0]) if args.size() > 0 else "", "line": line}

		"int":
			return {"ok": true, "value": int(args[0]) if args.size() > 0 else 0, "line": line}

		"abs":
			return {"ok": true, "value": abs(args[0]) if args.size() > 0 else 0, "line": line}

	return {
		"ok": false,
		"error": "Funcao '%s()' desconhecida na linha %d." % [func_name, line],
		"line": line
	}


func _apply_binary_op(op: String, left: Variant, right: Variant, line: int) -> Dictionary:
	match op:
		"+":
			if typeof(left) == TYPE_STRING or typeof(right) == TYPE_STRING:
				return {"ok": true, "value": str(left) + str(right), "line": line}
			if typeof(left) in [TYPE_INT, TYPE_FLOAT] and typeof(right) in [TYPE_INT, TYPE_FLOAT]:
				return {"ok": true, "value": left + right, "line": line}
		"-":
			if typeof(left) in [TYPE_INT, TYPE_FLOAT] and typeof(right) in [TYPE_INT, TYPE_FLOAT]:
				return {"ok": true, "value": left - right, "line": line}
		"*":
			if typeof(left) in [TYPE_INT, TYPE_FLOAT] and typeof(right) in [TYPE_INT, TYPE_FLOAT]:
				return {"ok": true, "value": left * right, "line": line}
		"/":
			if typeof(left) in [TYPE_INT, TYPE_FLOAT] and typeof(right) in [TYPE_INT, TYPE_FLOAT]:
				if right == 0:
					return {"ok": false, "error": "Divisao por zero na linha %d." % line, "line": line}
				return {"ok": true, "value": left / right, "line": line}
		"%":
			if typeof(left) == TYPE_INT and typeof(right) == TYPE_INT:
				if right == 0:
					return {"ok": false, "error": "Modulo por zero na linha %d." % line, "line": line}
				return {"ok": true, "value": left % right, "line": line}
		"==":
			return {"ok": true, "value": left == right, "line": line}
		"!=":
			return {"ok": true, "value": left != right, "line": line}
		"<":
			if typeof(left) in [TYPE_INT, TYPE_FLOAT] and typeof(right) in [TYPE_INT, TYPE_FLOAT]:
				return {"ok": true, "value": left < right, "line": line}
		"<=":
			if typeof(left) in [TYPE_INT, TYPE_FLOAT] and typeof(right) in [TYPE_INT, TYPE_FLOAT]:
				return {"ok": true, "value": left <= right, "line": line}
		">":
			if typeof(left) in [TYPE_INT, TYPE_FLOAT] and typeof(right) in [TYPE_INT, TYPE_FLOAT]:
				return {"ok": true, "value": left > right, "line": line}
		">=":
			if typeof(left) in [TYPE_INT, TYPE_FLOAT] and typeof(right) in [TYPE_INT, TYPE_FLOAT]:
				return {"ok": true, "value": left >= right, "line": line}
		"in":
			if typeof(right) == TYPE_ARRAY or typeof(right) == TYPE_DICTIONARY or typeof(right) == TYPE_STRING:
				return {"ok": true, "value": left in right, "line": line}
		"not_in":
			if typeof(right) == TYPE_ARRAY or typeof(right) == TYPE_DICTIONARY or typeof(right) == TYPE_STRING:
				return {"ok": true, "value": not (left in right), "line": line}

	return {
		"ok": false,
		"error": "Operacao '%s' invalida entre %s e %s na linha %d." % [op, str(left), str(right), line],
		"line": line
	}


func _build_hazard_error(line: int) -> Dictionary:
	var pos: Vector2i = miner.grid_pos if miner != null else Vector2i.ZERO
	var msg: String
	if code_language == MiniScriptLanguage.CodeLanguage.EN:
		msg = "Hazard! The Miner touched lava at (%d, %d). Use inspect_*() or place blocks to stay safe!" % [pos.x, pos.y]
	else:
		msg = "Perigo! O Minerador entrou na lava em (%d, %d). Use inspecionar_*() ou coloque blocos para se proteger!" % [pos.x, pos.y]
	return {
		"ok": false,
		"error": msg,
		"line": line
	}


func _record_command_used(cmd_name: String) -> void:
	var cmds: Array = _metrics.get("commands_used", [])
	if not (cmd_name in cmds):
		cmds.append(cmd_name)


func _emit_action_batch(action_line: int) -> void:
	if not (action_line in _batch_lines):
		_batch_lines.append(action_line)
	active_lines_changed.emit(_batch_lines.duplicate(), action_line)


func _is_truthy(v: Variant) -> bool:
	if v == null:
		return false
	if typeof(v) == TYPE_BOOL:
		return bool(v)
	if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
		return v != 0
	if typeof(v) == TYPE_STRING:
		return v != ""
	if typeof(v) in [TYPE_ARRAY, TYPE_DICTIONARY]:
		return not v.is_empty()
	return true
