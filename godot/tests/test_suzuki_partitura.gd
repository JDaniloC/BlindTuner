extends GutTest
## O caderno Suzuki Vol. 1 contra a partitura (PDF "Suzuki Violin Method - Vol 01", lida e conferida
## em 2026-12-16, 17 peças). `real` são as notas como estão escritas, para violino, com a oitava;
## `dur` são as durações em batidas da frase que a fase toca. No jogo as notas ficam numa oitava só
## (C4..B4): vale a CLASSE da nota real. A oitava real fica registrada aqui para a janela de registro
## (docs/superpowers/specs/2026-12-15-oitavas-opcoes.md) e para quem conferir o catálogo de novo.
##
## Onde a frase do catálogo é mais curta que a da partitura, o recorte é o das primeiras notas:
## a fase termina na nota em que o catálogo termina (nota final, com pausa de 1 batida).

const H := 0.5

const PARTITURA := {
	"arcade_suzuki_1_1": {
		"real": "A4 A4 E5 E5 F#5 F#5 E5 D5 D5 C#5 C#5 B4 B4 A4",
		"dur": [1, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 1, 2],
	},
	"arcade_suzuki_1_2": {
		"real": "E5 C#5 C#5 D5 B4 B4 A4 B4 C#5 D5 E5 E5 E5",
		"dur": [1, 1, 2, 1, 1, 2, 1, 1, 1, 1, 1, 1, 2],
	},
	"arcade_suzuki_1_3": {
		"real": "A4 B4 C#5 D5 E5 E5 E5 E5 F#5 D5 A5 F#5 E5",
		"dur": [H, H, H, H, H, H, H, H, H, H, H, H, 1],
	},
	"arcade_suzuki_1_4": {
		"real": "C#5 C#5 B4 A4 A4 B4 B4 C#5 B4 A4 E5 E5 D5 C#5 C#5 B4 A4 B4 C#5 A4",
		"dur": [1, H, H, 1, 1, 1, 1, H, H, 1, 1, H, H, 1, 1, H, H, H, H, 2],
	},
	"arcade_suzuki_1_5": {
		"real": "E5 C#5 E5 E5 C#5 E5 D5 B4 B4 C#5 E5",
		"dur": [1, H, H, 1, H, H, 1, H, H, 1, H],
	},
	"arcade_suzuki_1_6": {
		"real": "A4 C#5 E5 A5 F#5 A5 F#5 E5 D5 E5 C#5 A4 B4 A4",
		"dur": [1.5, H, 1, 1, 1, H, H, 2, 1.5, H, 1, 1, 2, 2],
	},
	"arcade_suzuki_1_7": {
		"real": "A4 A4 B4 C#5 C#5 D5 E5 F#5 E5 C#5 E5 D5 C#5 B4 D5 C#5 B4 A4",
		"dur": [1, H, H, 1, H, H, 1, H, H, 2, 1, H, H, 2, 1, H, H, 2],
	},
	"arcade_suzuki_1_8": {
		"real": "A5 A5 E5 E5 F#5 G#5 A5 F#5 E5 E5 D5 D5 C#5 C#5 B4 A4 B4 C#5 A4",
		"dur": [1, 1, 1, 1, H, H, H, H, 1, 1, 1, 1, 1, 1, H, H, H, H, 2],
	},
	# O catálogo funde o par final E5 E5 numa nota só (semínima).
	"arcade_suzuki_1_9": {
		"real": "A4 B4 C#5 C#5 B4 C#5 D5 D5 C#5 D5 E5 C#5 D5 B4 E5",
		"dur": [H, H, H, H, H, H, H, H, H, H, H, H, H, H, 1],
	},
	# Em Ré maior (2 sustenidos): a partitura toda cabe em D4..B4.
	"arcade_suzuki_1_10": {
		"real": "D4 E4 F#4 F#4 A4 G4 G4 B4 A4 A4 G4",
		"dur": [H, H, 1, H, H, 1, H, H, 1, H, H],
	},
	"arcade_suzuki_1_11": {
		"real": "F#4 G4 A4 G4 F#4 E4 F#4 E4 D4 E4",
		"dur": [H, H, 1, H, H, 1, H, H, 1, 2],
	},
	"arcade_suzuki_1_12": {
		"real": "B4 D4 G4 A4 B4 D4 G4 A4 B4 D5 C5 B4 A4 D4",
		"dur": [H, H, H, H, H, H, H, H, H, H, H, H, H, H],
	},
	"arcade_suzuki_1_13": {
		"real": "D5 D5 D5 B4 A4 B4 G4 A4 D5 C5 B4 A4",
		"dur": [1, 1, 1, 1, H, H, 1, 1, 1, 1, 2, 1],
	},
	"arcade_suzuki_1_14": {
		"real": "G4 B4 D5 G5 A4 F#5 G5 G4 G4 G4 B4 D5 G5",
		"dur": [H, H, H, H, H, H, 1, 1, 1, H, H, H, H],
	},
	# A partitura tem 16 notas na frase; o catálogo para na penúltima (G4, G4 do compasso 4).
	"arcade_suzuki_1_15": {
		"real": "D5 G4 A4 B4 C5 D5 G4 G4 E5 C5 D5 E5 F#5 G5 G4",
		"dur": [1, H, H, H, H, 1, 1, 1, 1, H, H, H, H, 1, 1],
	},
	"arcade_suzuki_1_16": {
		"real": "D4 G4 B4 D5 G4 C5 E5 G5 E5 D5",
		"dur": [H, 1.5, H, 1.5, H, H, H, H, H, 1.5],
	},
	# Sem as apojaturas (F#5 antes do G5, C#5 antes do D5).
	"arcade_suzuki_1_17": {
		"real": "D5 E5 D5 B4 C5 D5 C5 A4 G4 G5 G4",
		"dur": [H, H, H, H, H, H, H, H, 1, 1, 1],
	},
}

## "F#5" -> "Fs4": a classe da nota, na oitava única do jogo.
func _game_key(real: String) -> String:
	var name := real.substr(0, real.length() - 1).replace("#", "s")
	return name + "4"

func test_all_17_pieces_are_here():
	for n in range(1, 18):
		assert_true(PARTITURA.has("arcade_suzuki_1_%d" % n), "S1.%d" % n)
	assert_eq(PARTITURA.size(), 17)

func test_every_melody_has_the_pitch_classes_of_the_score():
	for id: String in PARTITURA:
		var level = LevelCatalog.by_id(id)
		assert_not_null(level, id)
		var expected: Array = []
		for real: String in PARTITURA[id]["real"].split(" "):
			expected.append(_game_key(real))
		assert_eq(level.notes, expected, "%s: as notas da fase não são as da partitura" % id)

func test_every_rhythm_has_the_durations_of_the_score():
	for id: String in PARTITURA:
		var level = LevelCatalog.by_id(id)
		var expected: Array = []
		for beats in PARTITURA[id]["dur"]:
			expected.append(float(beats))
		assert_eq(Array(level.note_durations), expected, "%s: as durações da fase não são as da partitura" % id)
		assert_eq(level.note_rests.size(), level.notes.size(), "%s: uma pausa por nota" % id)
		assert_eq(level.note_rests[level.notes.size() - 1], 1.0, "%s: pausa de 1 batida no fim da frase" % id)

func test_the_key_conversion():
	assert_eq(_game_key("F#5"), "Fs4")
	assert_eq(_game_key("A5"), "A4")
	assert_eq(_game_key("C#4"), "Cs4")
	assert_eq(_game_key("B4"), "B4")

func test_the_real_notes_are_inside_the_violin_range_of_the_book():
	# Violino: o livro 1 vai do G3 (corda Sol solta) ao A5; nenhuma nota fora disso.
	var order := ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
	for id: String in PARTITURA:
		for real: String in PARTITURA[id]["real"].split(" "):
			var octave := int(real.substr(real.length() - 1))
			var midi: int = 12 * (octave + 1) + order.find(real.substr(0, real.length() - 1))
			assert_true(midi >= 55 and midi <= 81, "%s: %s fora do violino" % [id, real])

func test_every_note_sounds_in_the_octave_of_the_score():
	for id: String in PARTITURA:
		var level = LevelCatalog.by_id(id)
		var expected: Array = []
		for real: String in PARTITURA[id]["real"].split(" "):
			expected.append(int(real.substr(real.length() - 1)))
		assert_eq(Array(level.note_octaves), expected, "%s: as oitavas não são as da partitura" % id)
