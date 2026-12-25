extends RefCounted
## O instrumento que quem joga escolhe: uma preferência só, que vale nos cadernos e na Prática
## Livre. Sem escolha, cada lugar segue o seu (os cadernos, o violino da fase; a Prática, o piano).
## A história não muda: cada cena toca no instrumento dela, e os menus ficam no piano.
## Sem class_name (usar por preload).

const Laboratorio := preload("res://scripts/Laboratorio.gd")

const PREFERENCIA := "instrumento"
const PADRAO := "piano"
## A ordem em que a folha os lista, e o nome de cada um (ids do AudioManager).
const ORDEM: Array[String] = ["piano", "violin", "cello", "flute", "guitar"]
const NOMES := {"piano": "Piano", "violin": "Violino", "cello": "Violoncelo", "flute": "Flauta",
	"guitar": "Violão"}
## O desenho de cada um no UiIcon.
const GLIFOS := {"piano": &"piano", "violin": &"violino", "cello": &"violoncelo",
	"flute": &"flauta", "guitar": &"violao"}

## O instrumento escolhido, ou "" para quem nunca escolheu.
static func escolhido() -> String:
	var salvo = SaveManager.get_preference(PREFERENCIA, "")
	return salvo if salvo is String and salvo in ORDEM else ""

static func escolher(id: String) -> void:
	if id in ORDEM:
		SaveManager.set_preference(PREFERENCIA, id)

## O que soa em `nivel`: uma fase do catálogo, uma sequência da Prática (que não diz instrumento)
## ou null, a Prática sem sequência.
static func para(nivel) -> String:
	var da_fase = nivel.get("instrument") if nivel != null else null
	if da_fase != null and not Laboratorio.e_caderno(nivel):
		return da_fase
	var escolha := escolhido()
	if escolha != "":
		return escolha
	return da_fase if da_fase != null else PADRAO

## O que os cadernos tocam agora (todos são escritos para o mesmo instrumento).
static func dos_cadernos() -> String:
	return para(LevelCatalog.by_chapter(Laboratorio.PRIMEIRO_CAPITULO_DE_CADERNO)[0])
