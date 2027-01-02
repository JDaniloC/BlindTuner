extends RefCounted
## Escolhas em teste (Ajustes > Laboratório), para o dono comparar no aparelho. Nada daqui é
## regra do jogo: "Como hoje" é o padrão, e a campanha e a Prática Livre nunca mudam.
## Sem class_name (usar por preload).

const PREFERENCIA := "lab_cadernos"
## Para testar a história sem ter de jogar até a cena.
const TUDO_ABERTO := "lab_tudo_aberto"
const HOJE := "hoje"
const SO_SOAM := "so_soam"
const EM_DO := "em_do"
const MODOS: Array = [HOJE, SO_SOAM, EM_DO]
const NOMES: Array = ["Como hoje", "Só soam", "C1.1 em Dó"]
## O que se ouve ao escolher: o que muda e o que não muda.
const FALAS: Array = [
	"Como hoje: nos cadernos, Sol sustenido, Lá, Lá sustenido e Si fazem o gesto e armam a corrida e o salto.",
	"Só soam: nos cadernos, as notas de ação tocam, mas Arthur não faz o gesto nem arma nada.",
	"Brilha, Brilha em Dó: a primeira parte do primeiro caderno é tocada em Dó maior, que cabe numa oitava, e só os dois Lás são notas de ação. O resto dos cadernos fica como hoje.",
]
## Uma linha para ler na tela, sob a escolha.
const LEGENDA := "Só vale para os cadernos, e na próxima vez que uma sequência começar. A campanha e a Prática Livre não mudam."

## Os cadernos são os capítulos 101 em diante.
const PRIMEIRO_CAPITULO_DE_CADERNO := 101

## A sequência que ganha versão em Dó: a melodia (todas as notas dentro de C4..B4) e o mapa
## dela (o caminho que essa melodia desenha tem de caber no cômodo).
const VERSAO_EM_DO := {
	"arcade_suzuki_1_1_1": {
		"mapa": "arcade_s1_twinkle_do",
		"notas": ["C4", "C4", "G4", "G4", "A4", "A4", "G4", "F4", "F4", "E4", "E4", "D4", "D4", "C4"],
	},
}

static func tudo_aberto() -> bool:
	return SaveManager.get_preference(TUDO_ABERTO, false) == true

static func modo() -> String:
	var salvo = SaveManager.get_preference(PREFERENCIA, HOJE)
	return salvo if salvo is String and MODOS.has(salvo) else HOJE

## Um valor que não é um dos modos não troca a escolha.
static func definir(novo: String) -> void:
	if MODOS.has(novo):
		SaveManager.set_preference(PREFERENCIA, novo)

static func e_caderno(nivel) -> bool:
	if nivel == null:
		return false
	var capitulo = nivel.get("chapter")
	return capitulo != null and int(capitulo) >= PRIMEIRO_CAPITULO_DE_CADERNO

## As notas de ação deste nível só soam (sem gesto, sem armar)?
static func acoes_so_soam(nivel) -> bool:
	return modo() == SO_SOAM and e_caderno(nivel)

## O nível que a partida toca: o próprio, ou uma cópia com a melodia e o mapa em Dó. O
## catálogo nunca muda, e o id é o mesmo (progresso e estrelas seguem sendo da sequência).
static func variante(nivel):
	if nivel == null or modo() != EM_DO:
		return nivel
	var versao: Dictionary = VERSAO_EM_DO.get(nivel.id, {})
	if versao.is_empty():
		return nivel
	var copia = nivel.duplicate()
	copia.notes = (versao["notas"] as Array).duplicate()
	var sem_oitavas: Array[int] = []  # a versão em Dó cabe numa oitava
	copia.note_octaves = sem_oitavas
	copia.map_id = versao["mapa"]
	return copia
