extends GutTest
## O ritmo dos cadernos no maestro: BPM, durações e pausas na repetição. As melodias, nota por
## nota contra as partituras, estão em test_cadernos.

const ConductorScript := preload("res://scripts/Conductor.gd")

func test_conductor_applies_level_bpm_and_rhythm():
	var c = ConductorScript.new()
	add_child_autofree(c)
	# Canção do Vento, parte 1: colcheias, e uma pausa no fim.
	var fase = LevelCatalog.by_id("arcade_suzuki_1_3_1")
	c.load_preset(fase)

	assert_eq(c.bpm, 100.0, "Conductor deve herdar o BPM do nível")
	var expected_beat_sec := 60.0 / 100.0
	assert_almost_eq(c.beat_sec(), expected_beat_sec, 0.001)

	for i in fase.notes.size():
		var dura: float = fase.note_durations[i] * expected_beat_sec
		var cala: float = fase.note_rests[i] * expected_beat_sec
		assert_almost_eq(c.get_replay_note_duration_sec(i), dura, 0.001, "nota %d" % i)
		assert_almost_eq(c.get_replay_note_rest_sec(i), cala, 0.001, "pausa %d" % i)
		assert_almost_eq(c.get_replay_step_sec(i), dura + cala, 0.001, "passo %d" % i)
	assert_eq(fase.note_durations[0], 0.5, "Primeira nota é colcheia")

func test_rest_handling_in_notemapping_and_audio():
	assert_true(NoteMapping.is_rest("REST"))
	assert_true(NoteMapping.is_rest("PAUSE"))
	assert_false(NoteMapping.is_rest("D4"))
	
	assert_eq(NoteMapping.direction_for("REST"), Vector2i.ZERO)
	assert_false(NoteMapping.is_movement_note("REST"))
	assert_false(NoteMapping.is_action_note("REST"))
	assert_eq(NoteMapping.label_for("REST"), "Pausa")
	
	# AudioManager deve produzir silêncio (retornar null) para notas de pausa
	var p = AudioManager.play_note("REST", 0.5)
	assert_null(p, "Pausa não deve instanciar AudioStreamPlayer sonoro")

func test_suzuki_replay_progression_with_rhythm():
	var c = ConductorScript.new()
	add_child_autofree(c)
	var s1_1 = LevelCatalog.by_id("arcade_suzuki_1_1_1")
	c.load_preset(s1_1)
	
	watch_signals(c)
	# Transiciona para CALL completando PREVIEW
	c.start()
	for i in range(s1_1.notes.size() + 1):
		c._advance()
	assert_eq(c.phase, c.Phase.CALL)
	
	# Completa o CALL submetendo as notas corretas
	for note in s1_1.notes:
		c.submit_note(note)
	
	assert_eq(c.phase, c.Phase.REPLAY)
	
	# Avança pelo REPLAY
	for i in range(s1_1.notes.size()):
		c._advance()
	assert_signal_emit_count(c, "replay_note", s1_1.notes.size())
	
	# Último avanço conclui para DONE
	c._advance()
	assert_eq(c.phase, c.Phase.DONE)
	assert_signal_emitted(c, "sequence_complete")
