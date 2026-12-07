class_name TutorialSequence
extends Resource
## Ordered curriculum sequence of TutorialChapter resources for the guided Tutorial mode.

@export var sequence_id: String = "main_tutorial"
@export var title: String = "Trilha MineCode"
@export var chapters: Array[TutorialChapter] = []


## Returns total number of chapters in the sequence.
func get_chapter_count() -> int:
	return chapters.size()


## Returns the chapter at index, or null if out of bounds.
func get_chapter(index: int) -> TutorialChapter:
	if index < 0 or index >= chapters.size():
		return null
	return chapters[index]


## Finds the index of a chapter matching chapter_id, or -1 if not found.
func find_chapter_index(chapter_id: String) -> int:
	for i in range(chapters.size()):
		var ch: TutorialChapter = chapters[i]
		if ch != null and ch.chapter_id == chapter_id:
			return i
	return -1


## Returns the total number of tasks across all chapters in the sequence.
func get_total_task_count() -> int:
	var total: int = 0
	for ch: TutorialChapter in chapters:
		if ch != null:
			total += ch.get_task_count()
	return total
