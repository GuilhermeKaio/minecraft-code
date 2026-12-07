class_name CodeSymbolDoc
extends Resource
## Documentation entry for a native MiniScript function or keyword used in tooltips and autocomplete.

@export var symbol_name: String = ""
@export_enum("function", "keyword") var kind: String = "function"
@export var category: String = "Movimento"
## True when the symbol can also be called as a member on `miner.` (e.g., miner.move_right()).
@export var is_miner_member: bool = false
@export var signature: String = ""
@export var insert_text: String = ""
@export_multiline var description: String = ""
@export var return_info: String = ""
@export_multiline var example: String = ""
