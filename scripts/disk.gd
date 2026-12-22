class_name Disk
## Saves small files on a background thread, so a slow memory card never holds up the ball.

static var last := -1


static func save(cf: ConfigFile, path: String) -> void:
	wait()                        # keep saves in order; in practice the one before is long done
	last = WorkerThreadPool.add_task(func(): cf.save(path))


static func wait() -> void:
	if last >= 0:
		WorkerThreadPool.wait_for_task_completion(last)
		last = -1
