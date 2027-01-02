extends RefCounted
## Uma fala da campanha: { "quem", "texto", "expressao" (opcional) }. Daqui saem o retrato e o
## nome do arquivo de voz. Sem class_name (usar por preload).
##
## Dublagem: o arquivo de uma fala é res://assets/voz/<quem>/<resumo do texto>.mp3. Gravar é
## pôr o arquivo ali; mudar o texto muda o nome, então gravação velha nunca toca em fala nova.

const NovaHistoria := preload("res://scripts/NovaHistoria.gd")

const EXPRESSAO_PADRAO := "neutro"
## Os rostos feitos pelo pipeline, um por expressão. Os do Arthur (os de conversa e os do HUD) não
## levam o nome; os dos outros são <quem>_<expressao>.
const RETRATO_DO_PIPELINE := "res://assets/sprites/pipeline/character/portrait_%s_98x98.png"
## Retrato grande (receita bust), de quem tem o conjunto: <quem>_<expressao>.
const RETRATO_GRANDE := "res://assets/sprites/pipeline/character/bust_%s_%s_160x200.png"
## Retratos do HUD que servem ao Arthur nas expressões cujo retrato de conversa ainda não chegou.
const ARTHUR_DO_HUD := {
	"neutro": "idle", "feliz": "happy", "serio": "listening",
	"bravo": "bump", "teimoso": "bump", "triste": "confused", "assustado": "confused",
}

## Expressão sem desenho próprio usa a mais próxima que a pessoa tem.
const PARECIDA := { "arthur": { "neutro": "calmo" }, "helena": { "neutro": "calmo", "feliz": "rindo" },
	"medica": { "neutro": "calmo" } }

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

## O retrato de conversa (res://assets/retratos/<quem>_<expressao>.png), o grande ou o do
## pipeline; para o Arthur, o do HUD mais próximo cobre o que falta; ou null: a tela desenha então
## um rosto provisório.
static func retrato(quem: String, qual: String) -> Texture2D:
	var pasta := pasta_de(quem)
	var path := "res://assets/retratos/%s_%s.png" % [pasta, qual]
	if ResourceLoader.exists(path):
		return load(path)
	var nomes := [qual, PARECIDA.get(pasta, {}).get(qual, qual)]
	for nome: String in nomes:
		var grande := RETRATO_GRANDE % [pasta, nome]
		if ResourceLoader.exists(grande):
			return load(grande)
	if quem == "Arthur":
		var desenhado := RETRATO_DO_PIPELINE % qual
		if ResourceLoader.exists(desenhado):
			return load(desenhado)
		return load(RETRATO_DO_PIPELINE % ARTHUR_DO_HUD.get(qual, "idle"))
	for nome: String in nomes:
		var rosto := RETRATO_DO_PIPELINE % ("%s_%s" % [pasta, nome])
		if ResourceLoader.exists(rosto):
			return load(rosto)
	return null

## Todas as falas do jogo, para gravar: [{ arquivo, quem, expressao, texto }], sem repetição.
static func todas() -> Array:
	var grupos: Array = []
	for lvl in LevelCatalog.ALL:
		grupos.append(lvl.dialogue_before)
		grupos.append(lvl.dialogue_after)
		grupos.append(lvl.aula.filter(func(p): return p.has("quem") and not p.has("pede")))
	var vistas := {}
	for grupo: Array in grupos:
		for fala: Dictionary in grupo:
			var arquivo := caminho_da_voz(fala)
			vistas[arquivo] = { "arquivo": arquivo, "quem": fala.quem,
				"expressao": expressao(fala), "texto": fala.texto }
	return vistas.values()
