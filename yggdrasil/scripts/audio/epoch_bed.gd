extends Node
## Two independent decoders keep the outgoing landscape audible during changes.
const TRACKS := {
	"fire": preload("res://assets/audio/epochs/fire.ogg"),
	"roots": preload("res://assets/audio/epochs/roots.ogg"),
	"frost": preload("res://assets/audio/epochs/frost.ogg"),
	"charge": preload("res://assets/audio/epochs/charge.ogg"),
	"gold": preload("res://assets/audio/epochs/gold.ogg"),
	"venom": preload("res://assets/audio/epochs/venom.ogg"),
	"loop": preload("res://assets/audio/epochs/loop.ogg"),
	"beam": preload("res://assets/audio/epochs/beam.ogg"),
}
var _players: Array[AudioStreamPlayer] = []
var _gains := Vector2.ZERO
var _epoch := ""
var _current := -1

func setup(bus: StringName) -> void:
	for i in 2:
		var voice := AudioStreamPlayer.new()
		voice.bus = bus
		voice.volume_db = -80
		add_child(voice)
		_players.append(voice)

func mix(epoch: String, level: float, delta: float) -> void:
	if epoch != _epoch:
		_epoch = epoch
		_current = -1
		if TRACKS.has(epoch):
			var track: AudioStreamOggVorbis = TRACKS[epoch]
			track.loop = true
			_current = 0 if _gains.x <= _gains.y else 1
			for i in 2:
				if _players[i].stream == track:
					_current = i
			var voice := _players[_current]
			if voice.stream != track or not voice.playing:
				_gains[_current] = 0
				voice.volume_db = -80
				voice.stream = track
				voice.play()
	var blend := 1.0 - exp(-delta * 1.3)
	for i in 2:
		var player := _players[i]
		if not player.playing:
			continue
		var target := level * .48 if i == _current else 0.0
		_gains[i] = lerpf(_gains[i], target, blend)
		player.volume_db = linear_to_db(maxf(.0001, _gains[i]))
		if i != _current and _gains[i] < .0002:
			player.stop()
			_gains[i] = 0

func stop() -> void:
	for voice in _players:
		voice.stop()
	_epoch = ""
	_current = -1
	_gains = Vector2.ZERO
