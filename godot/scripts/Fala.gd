extends RefCounted
## Uma fala da campanha: { "quem", "texto", "expressao" (opcional) }. Daqui saem o retrato e o
## nome do arquivo de voz. Sem class_name (usar por preload).
##
## Dublagem: o arquivo de uma fala é res://assets/voz/<quem>/<resumo do texto>.mp3. Gravar é
## pôr o arquivo ali; mudar o texto muda o nome, então gravação velha nunca toca em fala nova.

const NovaHistoria := preload("res://scripts/NovaHistoria.gd")

const EXPRESSAO_PADRAO := "neutro"
## Os rostos do Arthur feitos pelo pipeline, um por expressão (os de conversa e os do HUD).
const RETRATO_DO_ARTHUR := "res://assets/sprites/pipeline/character/portrait_%s_98x98.png"
## Retratos do HUD que servem ao Arthur nas expressões cujo retrato de conversa ainda não chegou.
const ARTHUR_DO_HUD := {
	"neutro": "idle", "feliz": "happy", "serio": "listening",
	"bravo": "bump", "teimoso": "bump", "triste": "confused", "assustado": "confused",
}

static func expressao(fala: Dictionary) -> String:
	return str(fala.get("expressao", EXPRESSAO_PADRAO))

static func pasta_de(quem: String) -> String:
	var out := quem.to_lower().replace(" ", "_")
	for par in [["á", "a"], ["ã", "a"], ["é", "e"], ["ê", "e"], ["í", "i"], ["ó", "o"], ["ç", "c"],
			["(", ""], [")", ""], [".", ""]]:
		out = out.replace(par[0], par[1])
	return out

static func caminho_da_voz(fala: Dictionary) -> String:
	return "res://assets/voz/%s/%s.mp3" % [
		pasta_de(str(fala.get("quem", ""))), str(fala.get("texto", "")).md5_text().left(10)]

## O retrato de conversa (res://assets/retratos/<quem>_<expressao>.png); para o Arthur, o do
## pipeline com o nome da expressão ou o do HUD mais próximo; ou null: a tela desenha então um
## rosto provisório.
static func retrato(quem: String, qual: String) -> Texture2D:
	var path := "res://assets/retratos/%s_%s.png" % [pasta_de(quem), qual]
	if ResourceLoader.exists(path):
		return load(path)
	if quem != "Arthur":
		return null
	var desenhado := RETRATO_DO_ARTHUR % qual
	if ResourceLoader.exists(desenhado):
		return load(desenhado)
	return load(RETRATO_DO_ARTHUR % ARTHUR_DO_HUD.get(qual, "idle"))

## Todas as falas do jogo, para gravar: [{ arquivo, quem, expressao, texto }], sem repetição.
static func todas() -> Array:
	var grupos: Array = []
	for lvl in LevelCatalog.ALL:
		grupos.append(lvl.dialogue_before)
		grupos.append(lvl.dialogue_after)
	var vistas := {}
	for grupo: Array in grupos:
		for fala: Dictionary in grupo:
			var arquivo := caminho_da_voz(fala)
			vistas[arquivo] = { "arquivo": arquivo, "quem": fala.quem,
				"expressao": expressao(fala), "texto": fala.texto }
	return vistas.values()
