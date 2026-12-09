## Base class for headless tests. A test file extends this and defines
## methods whose names start with "test_". Each may be a coroutine (use await).
## Runner: tests/run_tests.gd. See tests/README.md.
extends RefCounted

var tree: SceneTree
var failures: Array = []      # messages for the test currently running
var _current := ""
var asserts := 0               # a test that made no assertions probably crashed


func before_each() -> void:
	pass


func after_each() -> void:
	pass


func fail(msg: String) -> void:
	asserts += 1
	failures.append(msg)


func assert_true(cond: bool, msg := "expected true") -> void:
	asserts += 1
	if not cond:
		fail(msg)


func assert_false(cond: bool, msg := "expected false") -> void:
	asserts += 1
	if cond:
		fail(msg)


func assert_eq(got, want, msg := "") -> void:
	asserts += 1
	if typeof(got) != typeof(want) and not (_is_num(got) and _is_num(want)):
		fail("%s: expected %s (%s), got %s (%s)" % [msg, str(want), type_string(typeof(want)), str(got), type_string(typeof(got))])
	elif got != want:
		fail("%s: expected %s, got %s" % [msg, str(want), str(got)])


func assert_ne(got, not_want, msg := "") -> void:
	asserts += 1
	if got == not_want:
		fail("%s: did not expect %s" % [msg, str(got)])


func assert_between(v: float, lo: float, hi: float, msg := "") -> void:
	asserts += 1
	if is_nan(v) or v < lo or v > hi:
		fail("%s: %s not in [%s, %s]" % [msg, str(v), str(lo), str(hi)])


func assert_gte(v, lo, msg := "") -> void:
	asserts += 1
	if not (v >= lo):
		fail("%s: expected >= %s, got %s" % [msg, str(lo), str(v)])


func assert_not_null(v, msg := "expected non-null") -> void:
	asserts += 1
	if v == null:
		fail(msg)


func assert_has(container, key, msg := "") -> void:
	asserts += 1
	if not container.has(key):
		fail("%s: %s missing" % [msg, str(key)])


func _is_num(v) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT
