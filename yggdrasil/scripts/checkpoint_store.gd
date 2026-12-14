extends RefCounted
## Crash-safe checkpoint writer for M3.
##
## The on-disk shell is unchanged: JSON.stringify({"format":1,"state":<snapshot>})
## written to <save>.tmp and then atomically renamed over <save>. Two properties
## matter:
##   * An unfinished *.tmp file is never a checkpoint. It is only ever used as
##     the staging file for a write and is truncated before every new write, so
##     a crashed or partial temp can never be loaded as a save.
##   * Every write is self-verifying: after flushing we read the temp back and
##     compare byte-for-byte before renaming, so a short/failed write leaves the
##     previous canonical save untouched.
##
## write_sync() is the blocking path (tests, app pause, explicit reset).
## request()/take_result() run the same write on a background worker thread so
## the gameplay loop never blocks on disk I/O; stop() must be called before the
## owner leaves the tree so the worker joins cleanly.

const RESULT_NONE := 0
const RESULT_OK := 1
const RESULT_FAIL := 2

var _mutex := Mutex.new()
var _sem := Semaphore.new()
var _thread: Thread = null
var _stop := false
var _running := false
var _result := RESULT_NONE
var _path := ""
var _payload := ""

static func temp_path(path: String) -> String:
	return path + ".tmp"

## Remove a stale temp left behind by a crash. Never touches the canonical save.
static func discard_temp(path: String) -> void:
	if path.is_empty():
		return
	var temp := temp_path(path)
	if FileAccess.file_exists(temp):
		DirAccess.remove_absolute(temp)

## Single blocking atomic write: temp -> flush -> read-back verify -> rename.
static func write_sync(path: String, payload: String) -> bool:
	if path.is_empty() or payload.is_empty():
		return false
	var temp := temp_path(path)
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(payload)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		_drop(temp)
		return false
	if FileAccess.get_file_as_string(temp) != payload:
		_drop(temp)
		return false
	if DirAccess.rename_absolute(temp, path) != OK:
		_drop(temp)
		return false
	return true

## Queue a background write. Only one job runs at a time.
func request(path: String, payload: String) -> void:
	if path.is_empty() or payload.is_empty():
		return
	_ensure_thread()
	_mutex.lock()
	_path = path
	_payload = payload
	_running = true
	_result = RESULT_NONE
	_mutex.unlock()
	_sem.post()

func busy() -> bool:
	_mutex.lock()
	var running := _running
	_mutex.unlock()
	return running

## Consume a completion result once: RESULT_OK / RESULT_FAIL, else RESULT_NONE.
func take_result() -> int:
	_mutex.lock()
	var result := _result
	_result = RESULT_NONE
	_mutex.unlock()
	return result

## Block until any in-flight background write finishes; returns its result.
func wait_idle() -> int:
	while busy():
		OS.delay_msec(1)
	return take_result()

## Join the worker thread. Safe to call more than once.
func stop() -> void:
	if _thread == null:
		return
	_mutex.lock()
	_stop = true
	_mutex.unlock()
	_sem.post()
	_thread.wait_to_finish()
	_thread = null

func _ensure_thread() -> void:
	if _thread != null:
		return
	_stop = false
	_thread = Thread.new()
	_thread.start(_worker)

func _worker() -> void:
	while true:
		_sem.wait()
		_mutex.lock()
		var stop := _stop
		var path := _path
		var payload := _payload
		_mutex.unlock()
		if stop:
			return
		var ok := write_sync(path, payload)
		_mutex.lock()
		_running = false
		_result = RESULT_OK if ok else RESULT_FAIL
		_mutex.unlock()

static func _drop(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
