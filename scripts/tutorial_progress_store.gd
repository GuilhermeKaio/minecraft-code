class_name TutorialProgressStore
extends RefCounted
## Persists sequential Tutorial chapter/task completion and unlocks locally using Godot ConfigFile.

const DEFAULT_SAVE_PATH: String = "user://tutorial_progress.cfg"

var _save_path: String = DEFAULT_SAVE_PATH
var completed_tasks: Dictionary = {}    # task_id -> true
var completed_chapters: Dictionary = {} # chapter_id -> true
var last_chapter_id: String = ""
var last_task_index: int = 0


func _init(save_path: String = DEFAULT_SAVE_PATH) -> void:
	_save_path = save_path if not save_path.is_empty() else DEFAULT_SAVE_PATH
	load_progress()


## Loads saved completion flags from disk if present.
func load_progress() -> void:
	completed_tasks.clear()
	completed_chapters.clear()
	last_chapter_id = ""
	last_task_index = 0

	var cfg := ConfigFile.new()
	var err: Error = cfg.load(_save_path)
	if err != OK:
		return

	var saved_tasks: Variant = cfg.get_value("progress", "completed_tasks", {})
	if typeof(saved_tasks) == TYPE_DICTIONARY:
		completed_tasks = (saved_tasks as Dictionary).duplicate(true)

	var saved_chapters: Variant = cfg.get_value("progress", "completed_chapters", {})
	if typeof(saved_chapters) == TYPE_DICTIONARY:
		completed_chapters = (saved_chapters as Dictionary).duplicate(true)

	last_chapter_id = String(cfg.get_value("session", "last_chapter_id", ""))
	last_task_index = int(cfg.get_value("session", "last_task_index", 0))


## Writes current completion flags and resume state to disk.
func save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "completed_tasks", completed_tasks)
	cfg.set_value("progress", "completed_chapters", completed_chapters)
	cfg.set_value("session", "last_chapter_id", last_chapter_id)
	cfg.set_value("session", "last_task_index", last_task_index)
	cfg.save(_save_path)


## Clears all saved tutorial progress and updates the file on disk.
func reset_progress() -> void:
	completed_tasks.clear()
	completed_chapters.clear()
	last_chapter_id = ""
	last_task_index = 0
	save_progress()


## Records task completion and marks the parent chapter complete once all its tasks are done.
## Returns true if the entire chapter is now completed.
func mark_task_completed(chapter: TutorialChapter, task: TutorialTask) -> bool:
	if task != null and not task.task_id.is_empty():
		completed_tasks[task.task_id] = true

	var chapter_done: bool = false
	if chapter != null and not chapter.tasks.is_empty():
		chapter_done = true
		for t: TutorialTask in chapter.tasks:
			if t == null or not is_task_completed(t.task_id):
				chapter_done = false
				break
		if chapter_done and not chapter.chapter_id.is_empty():
			completed_chapters[chapter.chapter_id] = true

	if chapter != null:
		last_chapter_id = chapter.chapter_id
	save_progress()
	return chapter_done


## Saves the last active chapter and task index for convenient resume.
func set_last_location(chapter_id: String, task_idx: int) -> void:
	last_chapter_id = chapter_id
	last_task_index = maxi(0, task_idx)
	save_progress()


## Returns true if task_id has been completed.
func is_task_completed(task_id: String) -> bool:
	return not task_id.is_empty() and bool(completed_tasks.get(task_id, false))


## Returns true if chapter_id has been completed.
func is_chapter_completed(chapter_id: String) -> bool:
	return not chapter_id.is_empty() and bool(completed_chapters.get(chapter_id, false))


## Chapter 0 is always unlocked; subsequent chapters unlock sequentially once the previous chapter is complete.
func is_chapter_unlocked(sequence: TutorialSequence, chapter_idx: int) -> bool:
	if sequence == null or chapter_idx < 0 or chapter_idx >= sequence.get_chapter_count():
		return false
	if chapter_idx == 0:
		return true
	var prev_chapter: TutorialChapter = sequence.get_chapter(chapter_idx - 1)
	return prev_chapter != null and is_chapter_completed(prev_chapter.chapter_id)


## Task 0 within an unlocked chapter is always unlocked; subsequent tasks unlock sequentially.
func is_task_unlocked(chapter: TutorialChapter, task_idx: int) -> bool:
	if chapter == null or task_idx < 0 or task_idx >= chapter.get_task_count():
		return false
	if task_idx == 0:
		return true
	var prev_task: TutorialTask = chapter.get_task(task_idx - 1)
	return prev_task != null and is_task_completed(prev_task.task_id)


## Returns the count of completed tasks inside chapter.
func get_completed_task_count(chapter: TutorialChapter) -> int:
	if chapter == null:
		return 0
	var count: int = 0
	for t: TutorialTask in chapter.tasks:
		if t != null and is_task_completed(t.task_id):
			count += 1
	return count


## Returns the total number of completed tasks across the entire TutorialSequence.
func get_total_completed_tasks(sequence: TutorialSequence) -> int:
	if sequence == null:
		return 0
	var total: int = 0
	for ch: TutorialChapter in sequence.chapters:
		total += get_completed_task_count(ch)
	return total


## Resolves the best unlocked { "chapter_idx": int, "task_idx": int } to resume from.
func get_resume_location(sequence: TutorialSequence) -> Dictionary:
	if sequence == null or sequence.get_chapter_count() == 0:
		return {"chapter_idx": 0, "task_idx": 0}

	for c_idx in range(sequence.get_chapter_count()):
		if not is_chapter_unlocked(sequence, c_idx):
			break
		var ch: TutorialChapter = sequence.get_chapter(c_idx)
		if ch == null:
			continue
		for t_idx in range(ch.get_task_count()):
			var t: TutorialTask = ch.get_task(t_idx)
			if t != null and not is_task_completed(t.task_id):
				return {"chapter_idx": c_idx, "task_idx": t_idx}

	# All chapters completed: resume last chapter from task 0
	var last_idx: int = sequence.find_chapter_index(last_chapter_id)
	if last_idx >= 0 and is_chapter_unlocked(sequence, last_idx):
		var ch: TutorialChapter = sequence.get_chapter(last_idx)
		var safe_t: int = clampi(last_task_index, 0, maxi(0, ch.get_task_count() - 1)) if ch else 0
		if ch != null and not is_task_unlocked(ch, safe_t):
			safe_t = 0
		return {"chapter_idx": last_idx, "task_idx": safe_t}

	return {"chapter_idx": 0, "task_idx": 0}
