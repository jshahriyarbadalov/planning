## Звуки «Планировки», синтезированные кодом (без аудиофайлов), как в «Давлении».
## 16 бит, моно, 22 050 Гц. Громкий и яркий звук — только у выполненного желания
## и победы; остальное тихое (docs/GAME_DESIGN.md, макет «от чертежа к уюту»).
extends RefCounted

const RATE := 22050
const SeededRng = preload("res://addons/master_core/rng/seeded_rng.gd")
const NAMES: Array[String] = ["pick", "snap", "wish", "unhappy", "win", "star", "undo", "twist"]

static var _cache := {}


static func get_stream(name: String) -> AudioStreamWAV:
	if _cache.has(name):
		return _cache[name]
	var s: PackedFloat32Array
	match name:
		"pick": s = _pick()
		"snap": s = _snap()
		"wish": s = _wish()
		"unhappy": s = _unhappy()
		"win": s = _win()
		"star": s = _star()
		"undo": s = _undo()
		"twist": s = _twist()
		_: s = PackedFloat32Array([0.0])
	var st := _to_wav(s)
	_cache[name] = st
	return st


static func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, clampi(int(samples[i] * 32767.0), -32768, 32767))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = RATE
	st.stereo = false
	st.data = data
	return st


static func _buf(sec: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sec * RATE))
	return out


## Лёгкий щелчок: взял комнату.
static func _pick() -> PackedFloat32Array:
	var out := _buf(0.05)
	for i in out.size():
		var t := float(i) / RATE
		out[i] = 0.25 * sin(TAU * 1500.0 * t) * exp(-t * 90.0)
	return out


## Деревянный «тук»: комната встала. Высоту тона меняет игра (pitch_scale по размеру).
static func _snap() -> PackedFloat32Array:
	var rng := SeededRng.new(11)
	var out := _buf(0.14)
	for i in out.size():
		var t := float(i) / RATE
		var body := sin(TAU * 180.0 * t + 2.0 * sin(TAU * 90.0 * t)) * exp(-t * 32.0)
		var click := (rng.rand_float() * 2.0 - 1.0) * exp(-t * 260.0)
		out[i] = 0.55 * body + 0.25 * click
	return out


## Звон: желание клиента выполнено — две ноты вверх.
static func _wish() -> PackedFloat32Array:
	var out := _buf(0.42)
	for i in out.size():
		var t := float(i) / RATE
		var f := 880.0 if t < 0.12 else 1318.5
		var t2 := t if t < 0.12 else t - 0.12
		var env := exp(-t2 * 9.0) * minf(1.0, t2 * 400.0)
		out[i] = 0.32 * env * (sin(TAU * f * t) + 0.35 * sin(TAU * f * 2.0 * t))
	return out


## Недовольное «хм»: низкий тон, который сползает вниз, с лёгкой хрипотцой.
static func _unhappy() -> PackedFloat32Array:
	var out := _buf(0.38)
	var ph := 0.0
	for i in out.size():
		var t := float(i) / RATE
		var f := 220.0 - 90.0 * t
		ph += TAU * f / RATE
		var env := minf(1.0, t * 40.0) * exp(-t * 4.5)
		var tone := sin(ph) + 0.4 * sin(2.0 * ph) + 0.2 * signf(sin(ph))
		out[i] = 0.22 * env * tone * (0.8 + 0.2 * sin(TAU * 18.0 * t))
	return out


## Победа: восходящее арпеджио до-ми-соль-до.
static func _win() -> PackedFloat32Array:
	var notes := [523.25, 659.25, 783.99, 1046.5]
	var out := _buf(0.9)
	for i in out.size():
		var t := float(i) / RATE
		var v := 0.0
		for k in notes.size():
			var start := k * 0.11
			if t >= start:
				var tt := t - start
				v += sin(TAU * notes[k] * tt) * exp(-tt * 4.0) * minf(1.0, tt * 300.0)
		out[i] = 0.18 * v
	return out


## Звезда: яркий «пинг».
static func _star() -> PackedFloat32Array:
	var out := _buf(0.25)
	for i in out.size():
		var t := float(i) / RATE
		out[i] = 0.3 * (sin(TAU * 1760.0 * t) + 0.5 * sin(TAU * 2637.0 * t)) * exp(-t * 14.0)
	return out


## Отмена: мягкий короткий тон вниз.
static func _undo() -> PackedFloat32Array:
	var out := _buf(0.12)
	var ph := 0.0
	for i in out.size():
		var t := float(i) / RATE
		ph += TAU * (600.0 - 1800.0 * t) / RATE
		out[i] = 0.2 * sin(ph) * exp(-t * 25.0)
	return out


## Клиент передумал: «хм?» — две ноты вниз и вопросительная вверх.
static func _twist() -> PackedFloat32Array:
	var notes := [[0.0, 440.0], [0.16, 392.0], [0.34, 587.33]]
	var out := _buf(0.75)
	for i in out.size():
		var t := float(i) / RATE
		var v := 0.0
		for nt in notes:
			var tt: float = t - float(nt[0])
			if tt >= 0.0:
				var f: float = nt[1] * (1.0 + (0.04 * tt if nt[1] > 500.0 else 0.0))
				v += (sin(TAU * f * tt) + 0.3 * sin(TAU * 2.0 * f * tt)) * exp(-tt * 6.0) * minf(1.0, tt * 200.0)
		out[i] = 0.16 * v
	return out
