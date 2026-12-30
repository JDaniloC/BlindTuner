extends RefCounted
## A confiança do Arthur e a ajuda de quem travou: só as regras, sem tela. O Conductor conta
## aqui cada erro e cada acerto. Sem class_name (usar por preload).

const NovaHistoria := preload("res://scripts/NovaHistoria.gd")

## LIVRE: como era (Prática Livre). ESTUDO: ajuda, teste e dica, sem medidor e sem perder
## (cadernos, aulas da infância e o treino do trecho). HISTORIA: tudo.
enum Regra { LIVRE, ESTUDO, HISTORIA }

## Números de partida, para ajustar depois de jogar.
const MAXIMO := 5
const ACERTOS_PARA_VOLTAR := 4
const ERROS_PARA_TESTAR := 3
const DERROTAS_PARA_PULAR := 3

const HUMORES: Array[String] = ["sem confiança", "abatido", "triste", "em dúvida", "tranquilo", "confiante"]
const PRIMEIRO_CAPITULO_DE_CADERNO := 101
## As aulas da infância são o tutorial; a bengala aparece no cabide nesta fase.
const AULAS_DA_INFANCIA := "T00"
const FASE_DA_BENGALA := "T04-040"

var regra: int = Regra.LIVRE
var valor := MAXIMO
var erros_na_nota := 0
## No teste, a última nota que o jogador ouviu: é a que o passo confirma.
var nota_testada := ""
var tem_dica := true
## Índices das notas erradas nesta tentativa, sem repetir: o trecho do treino.
var notas_erradas: Array[int] = []
var _seguidos := 0

func reiniciar() -> void:
	valor = MAXIMO
	erros_na_nota = 0
	nota_testada = ""
	tem_dica = true
	notas_erradas = []
	_seguidos = 0

func ajuda() -> bool:
	return regra != Regra.LIVRE

func tem_medidor() -> bool:
	return regra == Regra.HISTORIA

## Testar antes de pisar: no 3º erro da mesma nota, ou em qualquer nota com a confiança em um.
func testando() -> bool:
	return ajuda() and (erros_na_nota >= ERROS_PARA_TESTAR or (tem_medidor() and valor == 1))

## No 2º erro a voz diz o sentido em todas as fases.
func diz_o_sentido() -> bool:
	return ajuda() and erros_na_nota == 2

## Um erro fora do teste. Sozinho ele nunca passa de um.
func errar(indice: int) -> void:
	_anotar(indice)
	if tem_medidor():
		valor = maxi(1, valor - 1)

func acertar(de_primeira: bool) -> void:
	erros_na_nota = 0
	nota_testada = ""
	if not de_primeira:
		_seguidos = 0
		return
	_seguidos += 1
	if _seguidos >= ACERTOS_PARA_VOLTAR:
		_seguidos = 0
		if tem_medidor():
			valor = mini(MAXIMO, valor + 1)

## O passo testado estava errado. Devolve se a fase acabou: só a história se perde.
func errar_o_passo(indice: int) -> bool:
	_anotar(indice)
	if not tem_medidor():
		return false
	valor = 0
	return true

func usar_dica() -> bool:
	if not (tem_dica and testando()):
		return false
	tem_dica = false
	return true

func _anotar(indice: int) -> void:
	erros_na_nota += 1
	_seguidos = 0
	if not indice in notas_erradas:
		notas_erradas.append(indice)
		notas_erradas.sort()

static func humor(de: int) -> String:
	return HUMORES[clampi(de, 0, MAXIMO)]

static func frase_do_humor(de: int) -> String:
	return "Arthur está %s." % humor(de)

static func pode_pular(derrotas: int) -> bool:
	return derrotas >= DERROTAS_PARA_PULAR

## Qual regra vale na fase. `livre`: Prática Livre.
static func regra_para(preset, livre: bool) -> int:
	if livre or preset == null or preset.get("chapter") == null:
		return Regra.LIVRE
	if int(preset.get("chapter")) >= PRIMEIRO_CAPITULO_DE_CADERNO \
			or fase_da_historia(preset).begins_with(AULAS_DA_INFANCIA):
		return Regra.ESTUDO
	return Regra.HISTORIA

## "T04-040" nas fases da história nova; vazio nas outras.
static func fase_da_historia(preset) -> String:
	if preset == null:
		return ""
	var id := str(preset.get("id"))
	for cena: Dictionary in NovaHistoria.CENAS:
		if cena.id == id:
			return cena.fase
	return ""

## Antes de a bengala aparecer no cabide, o Arthur aponta com a mão.
static func com_bengala(preset) -> bool:
	var fase := fase_da_historia(preset)
	return fase == "" or fase >= FASE_DA_BENGALA

## A fase reduzida às notas dos `indices`, para treinar o trecho: sem relógio.
static func trecho(nivel: Resource, indices: Array) -> Resource:
	var copia = nivel.duplicate()
	var notas: Array = []
	var oitavas: Array[int] = []
	var duracoes: Array[float] = []
	var pausas: Array[float] = []
	for i: int in indices:
		notas.append(nivel.notes[i])
		if not nivel.note_octaves.is_empty():
			oitavas.append(nivel.octave_of(i))
		if i < nivel.note_durations.size():
			duracoes.append(nivel.note_durations[i])
		if i < nivel.note_rests.size():
			pausas.append(nivel.note_rests[i])
	copia.notes = notas
	copia.note_octaves = oitavas
	copia.note_durations = duracoes
	copia.note_rests = pausas
	copia.time_limit_sec = 0.0
	return copia
