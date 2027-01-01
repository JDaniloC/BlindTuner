extends Control
## Cena animada entre fases: ilustrações, a luz que fecha, adesivos soltos e a melodia, quadro a quadro. O plano de cada
## uma está em docs/campanha/backlog-assets.md; aqui ela é dado, em CENAS.
##
## Cada quadro toca a sua melodia e espera: um toque na tela, "Continuar" ou Enter passa para o próximo, e no último
## encerra. "Pular" sai da cena inteira. Com os efeitos visuais desligados (Ajustes) não há zoom nem transição: a luz
## muda de uma vez a cada quadro. Esc e voltar sobem até o Playground, que pausa.

signal finished  ## o último quadro foi dispensado, ou o jogador pulou

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const SHADER := preload("res://shaders/cena.gdshader")
const TouchButtonScript := preload("res://scripts/TouchButton.gd")
const FolhaInferior := preload("res://scripts/FolhaInferior.gd")

## Do começo do quadro: o toque da última nota da fase não leva a cena, e o toque repetido não pula um quadro.
const GUARDA_SEG := 0.6
const TRANSICAO_SEG := 0.7  ## a luz de um quadro para o outro
const SOME_SEG := 0.22
const BOCA_ABERTA := 0.7  ## fração de cada nota em que a boca fica aberta
## Com a voz do narrador, as notas esperam a fala: a descida de oitavas é o que diz que a luz desce.
const FALA_SEG := 1.1
const AVISO_SEG := 1.6  ## o tempo a mais do aviso, antes da primeira legenda
const AVISO := "Toque na tela para continuar."
const AVISO_NO_ESCURO_SEG := 1.2  ## no quadro sem legenda, o aviso vem depois do papel
const SEG_POR_LETRA := 0.07  ## a fala comprida leva mais que FALA_SEG
const ACESA := {"dentro": 1.2, "fora": 1.6, "forca": 0.0, "altura": 1.0}  ## o quadro que não escurece
const COLORIDA := {"dentro": 1.0, "fora": 1.0}  ## o quadro com todas as cores
## Os sons que um quadro pede em "sons": [nome, quando].
const SONS := {"miado": "play_meow_sfx", "apito": "play_whistle_sfx", "telefone": "play_phone_sfx",
	"toim": "play_clang_sfx", "clac": "play_peel_sfx", "passo": "play_cane_step_sfx", "papel": "play_paper_fold_sfx"}
const GOTAS := 90  ## numa tela de celular; mais na tela larga
const QUEDA_PX := 260.0  ## por segundo, em px de arte
const ANEL_PX := 30.0  ## o raio do anel aberto, em px de arte
const ANEL_ABRE_SEG := 0.6
const ANEL_SOME_SEG := 0.6
const FIGURA_SEG := 0.5  ## a silhueta aparecendo
const LINHA_DA_SILHUETA := 0.14  ## a diferença de luz que vira linha dentro dela
const NOTA_NO_AR_SEG := 1.5
const NOTA_SOBE_PX := 34.0
const NOTA_NO_AR_PX := 9
const ADESIVO_PX := 13  ## lado do adesivo, em px de arte
const DESCOLA_SEG := 0.25  ## o adesivo subindo e sumindo
const SOBE_PX := 10.0  ## quanto ele sobe enquanto sai, em px de arte
const TREMOR_SEG := 0.35  ## a tela balançando na batida
const TREMOR_PX := 18.0  ## o balanço no começo, em px de tela
const BEIRADA := 0.12  ## fração da arte que se desfaz embaixo, quando ela sobe
## O desenho de cada quadro é 570 x 320: no meio, o que um celular mostra; os lados aparecem em tablet e desktop.
const MIOLO := Vector2(180, 320)
const BEIRADA_LADOS := 0.08  ## numa tela mais larga que a arte, a fração de cada lado que se desfaz
const COLUNA := 720  ## a legenda e o "Continuar" não ficam mais largos que num celular

## Cada quadro: em quanto tempo a câmera chega ("dura"), a legenda, a luz e o zoom em que termina e as notas
## [nota, oitava, começo, duração]. Na luz, "dentro" e "fora" são raios em volta do foco em fração da largura do desenho no celular
## (até "dentro" fica aceso, de "fora" em diante é o máximo), "altura" achata a elipse e "forca" é o quanto escurece.
##
## "imagem", "falando" e "foco" valem para a cena toda; o quadro pode ter os seus. "narracao" só é falada, para quem não
## vê a ilustração. "foco" e o "em" dos adesivos são frações do miolo. A arte ocupa a altura da tela; "inteira" não deixa
## o miolo passar da largura; "sobe" a desloca para cima, em fração da altura, quando o que importa está embaixo, onde
## ficam a legenda e o botão. Cada item de "adesivos" é desenhado por
## cima, na cor da nota no esquema do jogador, com o centro "em" (fração do miolo); "sai" é quando ele é arrancado.
## "batida" é o momento de um baque: ouve-se e a ilustração balança. "rodas" é quando a mala começa a ser arrastada.
## "sons" são os outros ruídos, [nome de SONS, quando].
##
## "cor" é quanto de cor sobra "dentro" e "fora" dos raios da luz (0 é sépia); "de" diz com que luz, cor ou zoom o
## quadro começa, e "transicao" em quanto tempo chega. "funde" é o tempo da fusão com a ilustração anterior. Por cima
## vêm "chuva", "aneis" de som ({em, t, cor, some, raio}), "figuras" em silhueta ({textura, em, t, cor, escala}) e, com
## "sai_de", as notas subindo de onde são cantadas. "imagem": "" é a tela preta.
const CENAS := {
	"luz_desce": {
		"imagem": "res://assets/sprites/pipeline/scene/luz_desce_570x320.png",
		"falando": "res://assets/sprites/pipeline/scene/luz_desce_falando_570x320.png",
		"foco": Vector2(0.464, 0.421),  # a boca, em fração do miolo
		"quadros": [
			{
				"dura": 2.0, "legenda": "Vê a luz?", "zoom": 1.08,
				"luz": {"dentro": 1.2, "fora": 1.6, "forca": 0.0, "altura": 1.15},
				"notas": [["C4", 5, 0.0, 0.5], ["C4", 5, 0.5, 0.5], ["C4", 5, 1.0, 1.0]],
			},
			{
				"dura": 2.0, "legenda": "Não volta.", "zoom": 1.2,
				"luz": {"dentro": 0.27, "fora": 0.58, "forca": 0.97, "altura": 1.15},
				"notas": [["C4", 4, 0.0, 0.5], ["C4", 4, 0.5, 0.5], ["C4", 4, 1.0, 1.0]],
			},
			{
				"dura": 2.0, "legenda": "Vai sumir.", "zoom": 1.42,
				"luz": {"dentro": 0.09, "fora": 0.16, "forca": 1.0, "altura": 0.62},
				"notas": [["C4", 3, 0.0, 0.5], ["C4", 3, 0.5, 0.5], ["C4", 3, 1.0, 1.0]],
			},
			{
				"dura": 2.0, "legenda": "", "zoom": 1.42, "som": "papel",
				"luz": {"dentro": -0.2, "fora": -0.1, "forca": 1.0, "altura": 0.62},
				"notas": [],
			},
		],
	},
	"adesivos": {
		"quadros": [
			{
				"imagem": "res://assets/sprites/pipeline/scene/teclas_helena_570x320.png",
				"foco": Vector2(0.5, 0.66), "inteira": true, "dura": 2.2, "zoom": 1.05,
				"legenda": "Coloquei uma cor em cada uma, pai!",
				"narracao": "Nas teclas do piano, um adesivo de cada cor.",
				"notas": [["C4", 4, 0.0, 0.3], ["D4", 4, 0.3, 0.3], ["E4", 4, 0.6, 0.3], ["F4", 4, 0.9, 0.3], ["G4", 4, 1.2, 0.8]],
				"adesivos": [
					{"nota": "C4", "em": Vector2(0.072, 0.665)}, {"nota": "D4", "em": Vector2(0.205, 0.665)},
					{"nota": "E4", "em": Vector2(0.36, 0.665)}, {"nota": "F4", "em": Vector2(0.515, 0.665)},
					{"nota": "G4", "em": Vector2(0.62, 0.655)},
				],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/teclas_arthur_570x320.png",
				"foco": Vector2(0.5, 0.66), "inteira": true, "dura": 2.8, "zoom": 1.05,
				"legenda": "A cor não toca nada.",
				"narracao": "A mão de Arthur arranca os adesivos, um por um.",
				"notas": [],
				"adesivos": [
					{"nota": "C4", "em": Vector2(0.072, 0.665), "sai": 0.9}, {"nota": "D4", "em": Vector2(0.205, 0.665), "sai": 0.4},
					{"nota": "E4", "em": Vector2(0.36, 0.665), "sai": 1.4}, {"nota": "F4", "em": Vector2(0.515, 0.665), "sai": 1.9},
					{"nota": "G4", "em": Vector2(0.62, 0.655), "sai": 2.4},
				],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/helena_murcha_570x320.png",
				"foco": Vector2(0.42, 0.45), "dura": 3.0, "zoom": 1.15,
				"legenda": "",
				"narracao": "Helena murcha, com um adesivo grudado no nariz.",
				"notas": [["E4", 4, 0.0, 0.6], ["D4", 4, 0.6, 0.6], ["C4", 4, 1.2, 1.4]],
				"adesivos": [{"nota": "E4", "em": Vector2(0.412, 0.518), "tam": 9}],
			},
		],
	},
	"amarra_venda": {
		"foco": Vector2(0.5, 0.4), "sobe": 0.15,  # o que sobra em cima é teto
		"quadros": [
			{
				"imagem": "res://assets/sprites/pipeline/scene/quarto_pano_570x320.png",
				"dura": 2.5, "zoom": 1.08, "legenda": "Primeira noite.",
				"narracao": "No quarto, Arthur olha para a porta, depois para o pano de prato.",
				"notas": [["C4", 3, 0.0, 1.6]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/quarto_no_570x320.png",
				"dura": 2.0, "zoom": 1.12, "legenda": "",
				"narracao": "Ele amarra o pano nos olhos, com um nó enorme.",
				"notas": [["C4", 4, 0.2, 0.3], ["C4", 4, 0.6, 0.9]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/quarto_passo_570x320.png",
				"foco": Vector2(0.82, 0.4),  # tela comprida corta os lados: as mãos esticadas ficam
				"dura": 2.6, "zoom": 1.06, "legenda": "Um, dois, três.",
				"narracao": "De braços abertos, ele dá o primeiro passo e bate o joelho.",
				"notas": [["C4", 4, 0.0, 0.4], ["C4", 4, 0.5, 0.4], ["C4", 4, 1.0, 0.5]], "batida": 1.6,
			},
		],
	},
	# A música da fase de novo, uma frase por quadro: ele no grave, ela no agudo. A legenda diz quem canta, porque nos
	# dois últimos a frase é de quem não está no desenho.
	"batuta": {
		"quadros": [
			{
				"imagem": "res://assets/sprites/pipeline/scene/batuta_ar_570x320.png",
				"foco": Vector2(0.5, 0.33), "dura": 2.3, "zoom": 1.08, "legenda": "Arthur:\nCorre demais!",
				"narracao": "Na sala, Arthur rege de batuta erguida, bravo.",
				"notas": [["C4", 3, 0.0, 0.45], ["D4", 3, 0.5, 0.45], ["D4", 3, 1.0, 0.45], ["C4", 3, 1.5, 0.6]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/batuta_mao_570x320.png",
				"foco": Vector2(0.55, 0.28), "dura": 2.3, "zoom": 1.1, "legenda": "Helena:\nVou na turnê!",
				"narracao": "Sem olhar para ele, Helena tira a batuta da mão dele.",
				"notas": [["C4", 5, 0.0, 0.45], ["C4", 5, 0.5, 0.45], ["D4", 5, 1.0, 0.45], ["D4", 5, 1.5, 0.6]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/batuta_gaveta_570x320.png",
				"foco": Vector2(0.55, 0.5), "dura": 2.8, "zoom": 1.1, "legenda": "Arthur:\nDe novo, vai!",
				"narracao": "Ela deixa a batuta na gaveta e fecha.",
				"notas": [["D4", 3, 0.0, 0.45], ["D4", 3, 0.5, 0.45], ["C4", 3, 1.0, 0.45], ["C4", 3, 1.5, 0.6]],
				"batida": 2.2,
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/batuta_vazio_570x320.png",
				"foco": Vector2(0.45, 0.32), "dura": 3.0, "zoom": 1.18, "legenda": "Helena:\nNão vou voltar!",
				"narracao": "Arthur continua regendo, com a mão vazia.",
				"luz": {"dentro": 0.45, "fora": 1.1, "forca": 0.55, "altura": 1.3},
				"notas": [["D4", 5, 0.0, 0.45], ["C4", 5, 0.5, 0.45], ["D4", 5, 1.0, 0.45], ["D4", 5, 1.5, 0.9]],
			},
		],
	},
	# A música do cancelamento, uma frase por quadro. A mala sai da porta e o Ato I fecha no rosto dele.
	"mala": {
		"sobe": 0.12,  # o que sobra em cima é teto, e as rodas estão embaixo
		"quadros": [
			{
				"imagem": "res://assets/sprites/pipeline/scene/mala_laudo_570x320.png",
				"foco": Vector2(0.85, 0.45), "dura": 3.0, "zoom": 1.06, "legenda": "Helena:\nVi o laudo.",
				"narracao": "Na cozinha, Helena lê o laudo. A mala da turnê está na porta.",
				"notas": [["C4", 4, 0.0, 0.55], ["D4", 4, 0.6, 0.55], ["E4", 4, 1.2, 0.55], ["C4", 4, 1.8, 0.7]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/mala_telefone_570x320.png",
				"foco": Vector2(0.85, 0.42), "dura": 3.0, "zoom": 1.1, "legenda": "Helena:\nJá cancelei.",
				"narracao": "Chorando, ela liga e cancela a passagem.",
				"notas": [["C4", 4, 0.0, 0.55], ["D4", 4, 0.6, 0.55], ["E4", 4, 1.2, 0.55], ["C4", 4, 1.8, 0.7]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/mala_arrasta_570x320.png",
				"foco": Vector2(0.65, 0.5), "dura": 3.0, "zoom": 1.05, "legenda": "Helena:\nEu não vou.",
				"narracao": "Helena arrasta a mala de volta, devagar. As rodas arranham o piso.",
				"notas": [["E4", 4, 0.0, 0.55], ["D4", 4, 0.6, 0.55], ["C4", 4, 1.2, 1.2]], "rodas": 0.2,
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/mala_vazia_570x320.png",
				"foco": Vector2(0.55, 0.32), "dura": 2.6, "zoom": 1.06, "legenda": "Arthur:\nNão pedi!",
				"narracao": "Arthur fica sozinho diante da porta vazia.",
				"notas": [["C4", 3, 0.0, 0.55], ["D4", 3, 0.6, 0.55], ["E4", 3, 1.2, 1.0]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/mala_vazia_570x320.png",
				"foco": Vector2(0.55, 0.32), "dura": 3.0, "zoom": 1.12, "legenda": "Helena:\nNem eu, pai.",
				"narracao": "A mão dele continua no ar.",
				"luz": {"dentro": 0.4, "fora": 1.0, "forca": 0.7, "altura": 1.3},
				"notas": [["E4", 4, 0.0, 0.55], ["C4", 4, 0.6, 0.55], ["D4", 4, 1.2, 1.4]],
			},
		],
	},
	# No escuro total, cada som desenha um pedaço do caminho até o trem.
	"mapa": {
		"imagem": "",
		"foco": Vector2(0.5, 0.45),
		"quadros": [
			{
				"dura": 2.8, "zoom": 1.0, "legenda": "Arthur:\nRua, trilho, apito.", "narracao": "Tudo escuro. Cada som desenha um pedaço do caminho: o portão, o poste, o sinal.",
				
				"notas": [["C4", 4, 0.0, 0.25], ["C4", 4, 0.3, 0.25], ["E4", 4, 0.6, 0.25], ["E4", 4, 0.9, 0.25], ["F4", 4, 1.2, 0.25], ["F4", 4, 1.5, 0.25], ["G4", 4, 1.8, 0.55]],
				"figuras": [{"textura": "res://assets/sprites/pipeline/furniture/portao_casa_52x58.png", "em": Vector2(0.22, 0.56), "t": 0.0, "cor": "C4", "escala": 1.0}, {"textura": "res://assets/sprites/pipeline/furniture/poste_rua_27x94.png", "em": Vector2(0.5, 0.37), "t": 0.6, "cor": "E4", "escala": 1.0}, {"textura": "res://assets/sprites/pipeline/furniture/poste_altofalante_55x86.png", "em": Vector2(0.8, 0.5), "t": 1.2, "cor": "F4", "escala": 0.8}],
				"aneis": [{"em": Vector2(0.22, 0.56), "t": 0.0, "cor": "C4", "raio": 36}, {"em": Vector2(0.5, 0.37), "t": 0.6, "cor": "E4", "raio": 52}, {"em": Vector2(0.8, 0.5), "t": 1.2, "cor": "F4", "raio": 40}, {"em": Vector2(0.8, 0.5), "t": 1.8, "cor": "G4", "raio": 56, "some": 2.2}],
			},
			{
				"dura": 2.8, "zoom": 1.0, "legenda": "Arthur:\nSem ver nada,\neu vou já!", "narracao": "Os anéis viram um caminho até um trem pequenino.",
				
				"notas": [["F4", 4, 0.0, 0.25], ["F4", 4, 0.3, 0.25], ["E4", 4, 0.6, 0.25], ["E4", 4, 0.9, 0.25], ["D4", 4, 1.2, 0.25], ["D4", 4, 1.5, 0.25], ["C4", 4, 1.8, 0.55]],
				"figuras": [{"textura": "res://assets/sprites/pipeline/furniture/portao_casa_52x58.png", "em": Vector2(0.22, 0.56), "t": -99.0, "cor": "C4", "escala": 1.0}, {"textura": "res://assets/sprites/pipeline/furniture/poste_rua_27x94.png", "em": Vector2(0.5, 0.37), "t": -99.0, "cor": "E4", "escala": 1.0}, {"textura": "res://assets/sprites/pipeline/furniture/poste_altofalante_55x86.png", "em": Vector2(0.8, 0.5), "t": -99.0, "cor": "F4", "escala": 0.8}, {"textura": "res://assets/sprites/pipeline/furniture/vagao_porta_111x114.png", "em": Vector2(0.5, 0.16), "t": 1.8, "cor": "C4", "escala": 0.5}],
				"aneis": [{"em": Vector2(0.3, 0.62), "t": 0.0, "cor": "F4", "raio": 7}, {"em": Vector2(0.42, 0.56), "t": 0.3, "cor": "F4", "raio": 7}, {"em": Vector2(0.52, 0.5), "t": 0.6, "cor": "E4", "raio": 7}, {"em": Vector2(0.6, 0.42), "t": 0.8999999999999999, "cor": "E4", "raio": 7}, {"em": Vector2(0.62, 0.34), "t": 1.2, "cor": "D4", "raio": 7}, {"em": Vector2(0.57, 0.26), "t": 1.5, "cor": "D4", "raio": 7}, {"em": Vector2(0.5, 0.16), "t": 1.8, "cor": "C4", "raio": 40}],
			},
			{
				"dura": 3.0, "zoom": 1.0, "legenda": "Arthur:\nBom dia, poste.", "narracao": "Pelo caminho, ele cumprimenta o poste.",
				
				"notas": [],
				"sons": [["toim", 0.3]],
				"figuras": [{"textura": "res://assets/sprites/pipeline/furniture/portao_casa_52x58.png", "em": Vector2(0.22, 0.56), "t": -99.0, "cor": "C4", "escala": 1.0}, {"textura": "res://assets/sprites/pipeline/furniture/poste_rua_27x94.png", "em": Vector2(0.5, 0.37), "t": -99.0, "cor": "E4", "escala": 1.0}, {"textura": "res://assets/sprites/pipeline/furniture/poste_altofalante_55x86.png", "em": Vector2(0.8, 0.5), "t": -99.0, "cor": "F4", "escala": 0.8}, {"textura": "res://assets/sprites/pipeline/furniture/vagao_porta_111x114.png", "em": Vector2(0.5, 0.16), "t": -99.0, "cor": "C4", "escala": 0.5}],
				"aneis": [{"em": Vector2(0.5, 0.37), "t": 0.3, "cor": "E4", "raio": 56}, {"em": Vector2(0.5, 0.37), "t": 0.8, "cor": "C4", "raio": 34}],
			},
		],
	},
	# No meio do barulho, um violoncelo.
	"saguao": {
		"imagem": "res://assets/sprites/pipeline/scene/saguao_a_570x320.png",
		"foco": Vector2(0.5, 0.45),
		"quadros": [
			{
				"dura": 3.0, "zoom": 1.0, "legenda": "Alto-falante:\nÚltima chamada\npara o expresso\ninternacional.", "narracao": "O saguão da estação é um monte de sons embolados.",
				
				"notas": [],
				"luz": {"dentro": 0.35, "fora": 0.9, "forca": 0.55, "altura": 1.1},
				"cor": {"dentro": 0.15, "fora": 0.15},
				"aneis": [{"em": Vector2(0.15, 0.2), "t": 0.0, "cor": "C4", "raio": 30}, {"em": Vector2(0.85, 0.25), "t": 0.15, "cor": "E4", "raio": 36}, {"em": Vector2(0.1, 0.55), "t": 0.3, "cor": "G4", "raio": 26}, {"em": Vector2(0.9, 0.62), "t": 0.45, "cor": "D4", "raio": 32}, {"em": Vector2(0.35, 0.12), "t": 0.6, "cor": "F4", "raio": 24}, {"em": Vector2(0.68, 0.1), "t": 0.75, "cor": "A4", "raio": 28}, {"em": Vector2(0.25, 0.78), "t": 0.9, "cor": "B4", "raio": 34}, {"em": Vector2(0.75, 0.8), "t": 1.05, "cor": "Ds4", "raio": 30}, {"em": Vector2(0.5, 0.45), "t": 1.2, "cor": "E4", "raio": 44}],
			},
			{
				"dura": 5.2, "zoom": 1.08, "legenda": "Helena:\nO papai vai escutar.", "narracao": "Os outros sons somem um a um. Só o violoncelo continua.",
				
				"notas": [["E4", 3, 0.0, 0.55], ["F4", 3, 0.6, 0.55], ["G4", 3, 1.2, 0.55], ["F4", 3, 1.8, 0.55], ["G4", 3, 2.4, 0.55], ["E4", 3, 3.0, 0.55], ["C4", 3, 3.6, 1.15]],
				"luz": {"dentro": 0.35, "fora": 0.9, "forca": 0.55, "altura": 1.1},
				"cor": {"dentro": 0.5, "fora": 0.15},
				"aneis": [{"em": Vector2(0.15, 0.2), "t": 0.0, "cor": "C4", "raio": 30, "some": 0.4}, {"em": Vector2(0.85, 0.25), "t": 0.0, "cor": "E4", "raio": 36, "some": 1.0}, {"em": Vector2(0.1, 0.55), "t": 0.0, "cor": "G4", "raio": 26, "some": 1.6}, {"em": Vector2(0.9, 0.62), "t": 0.0, "cor": "D4", "raio": 32, "some": 2.2}, {"em": Vector2(0.35, 0.12), "t": 0.0, "cor": "F4", "raio": 24, "some": 2.6}, {"em": Vector2(0.68, 0.1), "t": 0.0, "cor": "A4", "raio": 28, "some": 3.0}, {"em": Vector2(0.25, 0.78), "t": 0.0, "cor": "B4", "raio": 34, "some": 3.4}, {"em": Vector2(0.75, 0.8), "t": 0.0, "cor": "Ds4", "raio": 30, "some": 3.8}, {"em": Vector2(0.5, 0.45), "t": 0.0, "cor": "D4", "raio": 44}],
			},
			{
				"dura": 3.2, "zoom": 1.14, "legenda": "Arthur:\nÉ ela.", "narracao": "Sobra um anel âmbar. Dentro dele, Helena tocando.",
				
				"notas": [],
				"luz": {"dentro": 0.34, "fora": 0.75, "forca": 0.75, "altura": 1.1},
				"cor": {"dentro": 1.0, "fora": 0.0},
				"aneis": [{"em": Vector2(0.5, 0.45), "t": 0.0, "cor": "D4", "raio": 70}],
			},
		],
	},
	# A brincadeira do sapo e do passarinho, e os anos passando por cima dela.
	"sapo": {
		"quadros": [
			{
				"imagem": "res://assets/sprites/pipeline/scene/sapo_a_570x320.png", "foco": Vector2(0.3, 0.5), "dura": 2.8, "zoom": 1.12,
				"legenda": "Arthur:\nSapo ronca.", "narracao": "Anos atrás, na sala, Arthur faz voz de sapo para Helena.",
				"notas": [["C4", 3, 0.0, 0.55], ["C4", 3, 0.6, 0.55], ["C4", 3, 1.2, 0.55], ["C4", 3, 1.8, 0.55]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/sapo_a_570x320.png", "foco": Vector2(0.7, 0.5), "dura": 2.8, "zoom": 1.12,
				"legenda": "Helena:\nPassarinho!", "narracao": "Helena, aos sete anos, ri e responde no agudo.",
				"notas": [["C4", 5, 0.0, 0.55], ["C4", 5, 0.6, 0.55], ["C4", 5, 1.2, 0.55], ["C4", 5, 1.8, 0.55]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/sapo_b_570x320.png", "foco": Vector2(0.5, 0.42), "dura": 2.7, "zoom": 1.05,
				"legenda": "Arthur:\nSapo...", "narracao": "Os anos passam. O sapo de pelúcia fica sozinho no piano, desbotado.",
				"notas": [["C4", 3, 0.0, 1.15], ["C4", 3, 1.2, 1.15]],
				"funde": 1.6,
				"luz": {"dentro": 0.55, "fora": 1.2, "forca": 0.4, "altura": 1.1},
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/sapo_b_570x320.png", "foco": Vector2(0.5, 0.42), "dura": 2.7, "zoom": 1.2,
				"legenda": "Helena:\nDe novo!", "narracao": "A tampa do piano está fechada.",
				"notas": [["C4", 4, 0.0, 0.55], ["C4", 4, 0.6, 0.55], ["C4", 4, 1.2, 1.15]],
				"luz": {"dentro": 0.3, "fora": 0.9, "forca": 0.75, "altura": 1.1},
			},
		],
	},
	# A fita sem etiqueta: a lembrança volta sem cor e ganha cor.
	"fita": {
		"quadros": [
			{
				"imagem": "res://assets/sprites/pipeline/scene/fita_a_570x320.png", "foco": Vector2(0.5, 0.45), "dura": 2.8, "zoom": 1.04,
				"legenda": "Helena:\nPai, tá ouvindo?", "narracao": "No quarto dos fundos, em dia de chuva, Arthur põe para tocar a fita com um sapo desenhado.",
				"notas": [],
				"chuva": false,
				"sons": [["clac", 0.0]],
				"luz": {"dentro": 0.7, "fora": 1.4, "forca": 0.3, "altura": 1.1},
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/fita_b_570x320.png", "foco": Vector2(0.5, 0.45), "dura": 5.2, "zoom": 1.08,
				"legenda": "Helena:\nSombra, sombra,\nsem a cor.", "narracao": "A lembrança volta sem cor: Helena, aos sete anos, toca piano com a língua de fora.",
				"notas": [["C4", 4, 0.0, 0.55], ["Ds4", 4, 0.6, 0.55], ["G4", 4, 1.2, 0.55], ["Ds4", 4, 1.8, 0.55], ["F4", 4, 2.4, 0.55], ["D4", 4, 3.0, 0.55], ["C4", 4, 3.6, 1.15]],
				"funde": 0.9,
				"cor": {"dentro": 0.0, "fora": 0.0},
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/sapo_a_570x320.png", "foco": Vector2(0.5, 0.45), "dura": 5.2, "zoom": 1.08,
				"legenda": "Helena:\nCanta, canta,\nsem temor.", "narracao": "A cor volta. O pai, ainda moço, faz o sapo com as bochechas e ela gargalha.",
				"notas": [["C4", 4, 0.0, 0.55], ["E4", 4, 0.6, 0.55], ["G4", 4, 1.2, 0.55], ["E4", 4, 1.8, 0.55], ["F4", 4, 2.4, 0.55], ["D4", 4, 3.0, 0.55], ["C4", 4, 3.6, 1.15]],
				"de": {"cor_dentro": 0.0, "cor_fora": 0.0},
				"transicao": 3.0,
				"funde": 0.9,
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/fita_a_570x320.png", "foco": Vector2(0.5, 0.3), "dura": 3.0, "zoom": 1.2,
				"legenda": "Arthur:\nEstou, filha.\nAgora estou.", "narracao": "Arthur ri e chora ao mesmo tempo.",
				"notas": [],
				"funde": 0.9,
				"luz": {"dentro": 0.45, "fora": 1.1, "forca": 0.5, "altura": 1.1},
			},
		],
	},
	# A educação em cima, o susto lá embaixo.
	"poste": {
		"quadros": [
			{
				"imagem": "res://assets/sprites/pipeline/scene/poste_a_570x320.png", "foco": Vector2(0.4, 0.4), "dura": 3.9, "zoom": 1.06,
				"legenda": "Arthur:\nDesculpe, senhor!", "narracao": "Na calçada, Arthur tira a boina e pede licença a um poste.",
				"notas": [["F4", 4, 0.0, 0.55], ["E4", 4, 0.6, 0.55], ["D4", 4, 1.2, 0.55], ["E4", 4, 1.8, 0.55], ["C4", 4, 2.4, 1.15]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/poste_a_570x320.png", "foco": Vector2(0.75, 0.35), "dura": 2.4, "zoom": 1.14,
				"legenda": "Arthur:\nPasse!", "narracao": "Ele espera o poste sair da frente.",
				"notas": [["D4", 4, 0.0, 0.55], ["C4", 4, 0.6, 0.55]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/poste_b_570x320.png", "foco": Vector2(0.6, 0.45), "dura": 3.9, "zoom": 1.06,
				"legenda": "Arthur:\nUé... é um poste.", "narracao": "Ele toca com a bengala: toim.",
				"notas": [["F4", 3, 0.0, 1.15], ["E4", 4, 1.2, 0.55], ["D4", 4, 1.8, 0.55], ["C4", 4, 2.4, 1.15]],
				"batida": 0.1,
				"sons": [["toim", 0.1]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/poste_c_570x320.png", "foco": Vector2(0.6, 0.45), "dura": 2.4, "zoom": 1.0,
				"legenda": "Arthur:\nTá bom.", "narracao": "Na esquina, um homem de avental, de costas, ri até sacudir os ombros.",
				"notas": [["D4", 4, 0.0, 0.55], ["C4", 4, 0.6, 0.55]],
			},
		],
	},
	# O laudo no chão, a gata em cima dele e quem o pega.
	"papel": {
		"quadros": [
			{
				"imagem": "res://assets/sprites/pipeline/scene/papel_a_570x320.png", "foco": Vector2(0.47, 0.6), "dura": 5.2, "zoom": 1.16,
				"legenda": "Arthur:\nUm papel\nno chão está,", "narracao": "Arthur tateia o chão atrás do laudo. A gata Mimi sentou em cima dele.",
				"notas": [["E4", 4, 0.0, 0.55], ["D4", 4, 0.6, 0.55], ["C4", 4, 1.2, 1.15], ["C4", 4, 2.4, 0.55], ["D4", 4, 3.0, 0.55], ["E4", 4, 3.6, 0.55], ["E4", 4, 4.2, 0.55]],
				"sons": [["papel", 0.0]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/papel_b_570x320.png", "foco": Vector2(0.5, 0.55), "dura": 5.2, "zoom": 1.06,
				"legenda": "Helena:\npulei, vi, peguei lá.", "narracao": "Mimi sai. Quem pega o papel é Helena.",
				"notas": [["B4", 3, 0.0, 0.55], ["C4", 4, 0.6, 0.55], ["D4", 4, 1.2, 1.15], ["D4", 4, 2.4, 0.55], ["A4", 3, 3.0, 0.55], ["C4", 4, 3.6, 1.15]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/papel_b_570x320.png", "foco": Vector2(0.5, 0.3), "dura": 2.8, "zoom": 1.2,
				"legenda": "Helena:\nQue papel é esse?", "narracao": "Ela olha o papel dobrado, desconfiada.",
				"notas": [],
				"sons": [["papel", 0.2]],
			},
		],
	},
	# A janela clara de sempre, vista pelos olhos dele.
	"janela": {
		"imagem": "res://assets/sprites/pipeline/scene/janela_a_570x320.png",
		"foco": Vector2(0.5, 0.38),
		"quadros": [
			{
				"dura": 3.9, "zoom": 1.03, "legenda": "Arthur:\nVem o sol bem cedo", "narracao": "A janela clara, como na primeira aula.",
				
				"notas": [["C4", 4, 0.0, 0.55], ["D4", 4, 0.6, 0.55], ["E4", 4, 1.2, 0.55], ["C4", 5, 1.8, 0.55], ["D4", 5, 2.4, 0.55], ["E4", 5, 3.0, 0.55]],
			},
			{
				"dura": 3.9, "zoom": 1.09, "legenda": "Arthur:\nna janela.", "narracao": "Vista pelos olhos dele, a luz vai fechando como um túnel.",
				
				"notas": [["C4", 3, 0.0, 0.55], ["D4", 3, 0.6, 0.55], ["E4", 3, 1.2, 0.55], ["C4", 4, 1.8, 1.75]],
				"transicao": 2.4,
				"luz": {"dentro": 0.55, "fora": 1.0, "forca": 0.75, "altura": 1.2},
			},
			{
				"dura": 3.2, "zoom": 1.16, "legenda": "Arthur:\nEstá tão... fraco.", "narracao": "Só um círculo pequeno no meio continua claro.",
				
				"notas": [],
				"transicao": 2.0,
				"luz": {"dentro": 0.24, "fora": 0.58, "forca": 0.97, "altura": 1.2},
				"cor": {"dentro": 0.35, "fora": 0.35},
			},
		],
	},
	# Dois quartos, uma parede no meio, uma canção repartida.
	"boa_noite": {
		"imagem": "res://assets/sprites/pipeline/scene/casa_a_570x320.png",
		"foco": Vector2(0.5, 0.58),
		"quadros": [
			{
				"dura": 5.8, "zoom": 1.05, "legenda": "Helena:\nDorme, Mimi,\ndorme, chão.", "narracao": "Noite. Do quarto ao lado, Helena cantarola baixinho.",
				
				"notas": [["E4", 4, 0.0, 1.15], ["C4", 4, 1.2, 0.55], ["F4", 4, 1.8, 1.15], ["D4", 4, 3.0, 0.55], ["G4", 4, 3.6, 0.55], ["E4", 4, 4.2, 0.55], ["C4", 4, 4.8, 0.55]],
				"sai_de": Vector2(0.74, 0.5),
			},
			{
				"dura": 5.8, "zoom": 1.05, "legenda": "Arthur:\nDorme o\nmeu violoncelo.", "narracao": "Arthur assovia o resto.",
				
				"notas": [["E4", 4, 0.0, 0.55], ["D4", 4, 0.6, 0.55], ["E4", 4, 1.2, 0.55], ["F4", 4, 1.8, 0.55], ["D4", 4, 2.4, 0.55], ["E4", 4, 3.0, 0.55], ["C4", 4, 3.6, 1.75]],
				"sai_de": Vector2(0.26, 0.5),
			},
			{
				"dura": 2.6, "zoom": 1.05, "legenda": "Helena:\nBoa noite, pai.", "narracao": "Silêncio.",
				
				"notas": [],
				"luz": {"dentro": 0.45, "fora": 0.9, "forca": 0.6, "altura": 1.1},
			},
			{
				"dura": 3.6, "zoom": 1.05, "legenda": "Arthur:\nBoa noite,\nminha menina.", "narracao": "As duas luzes apagam.",
				
				"notas": [],
				"transicao": 3.0,
				"luz": {"dentro": 0.0, "fora": 0.5, "forca": 0.94, "altura": 1.1},
				"cor": {"dentro": 0.2, "fora": 0.2},
			},
		],
	},
	# A primeira vez que ele pede em vez de mandar.
	"ligacao": {
		"quadros": [
			{
				"imagem": "res://assets/sprites/pipeline/scene/ligacao_a_570x320.png", "foco": Vector2(0.5, 0.35), "dura": 2.8, "zoom": 1.06,
				"legenda": "Arthur:\nSou eu, Arthur.", "narracao": "Na mercearia, Arthur liga para o antigo regente.",
				"notas": [["C4", 4, 0.0, 0.55], ["E4", 4, 0.6, 0.55], ["G4", 4, 1.2, 0.55], ["G4", 4, 1.8, 0.55]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/ligacao_b_570x320.png", "foco": Vector2(0.5, 0.35), "dura": 2.8, "zoom": 1.08,
				"legenda": "Arthur:\nPeço por ela.", "narracao": "Ele tira a boina para falar.",
				"notas": [["F4", 4, 0.0, 0.55], ["E4", 4, 0.6, 0.55], ["D4", 4, 1.2, 0.55], ["C4", 4, 1.8, 0.25], ["D4", 4, 2.1, 0.25]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/ligacao_b_570x320.png", "foco": Vector2(0.5, 0.25), "dura": 5.2, "zoom": 1.22,
				"legenda": "Arthur:\nSó mais um dia,\npor favor.", "narracao": "Ele engole o orgulho.",
				"notas": [["E4", 4, 0.0, 0.55], ["F4", 4, 0.6, 0.55], ["G4", 4, 1.2, 0.55], ["E4", 4, 1.8, 0.25], ["F4", 4, 2.1, 0.25], ["G4", 4, 2.4, 0.55], ["E4", 4, 3.0, 0.55], ["C4", 5, 3.6, 1.15]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/ligacao_c_570x320.png", "foco": Vector2(0.5, 0.35), "dura": 3.2, "zoom": 1.06,
				"legenda": "Regente:\nA cadeira espera\naté o apito.", "narracao": "Do outro lado da linha, o maestro Benício, na sala de ensaio.",
				"notas": [],
				"funde": 0.9,
			},
		],
	},
	# O primeiro passo fora, sem babá.
	"escada": {
		"quadros": [
			{
				"imagem": "res://assets/sprites/pipeline/scene/escada_a_570x320.png", "foco": Vector2(0.5, 0.35), "dura": 2.4, "zoom": 1.04,
				"legenda": "Arthur:\nUm degrau,", "narracao": "De boina, um chinelo e um sapato, Arthur desce a escada da entrada. Helena segura o braço dele.",
				"notas": [["C4", 4, 0.0, 0.55], ["D4", 4, 0.6, 0.55], ["E4", 4, 1.2, 0.55]],
				"sons": [["passo", 0.0]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/escada_a_570x320.png", "foco": Vector2(0.46, 0.98), "dura": 2.4, "zoom": 1.9,
				"legenda": "Arthur:\nmais um só,", "narracao": "Um chinelo num pé, um sapato no outro.",
				"notas": [["D4", 4, 0.0, 0.55], ["E4", 4, 0.6, 0.55], ["F4", 4, 1.2, 0.55]],
				"sons": [["passo", 0.0], ["passo", 0.6], ["passo", 1.2]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/escada_b_570x320.png", "foco": Vector2(0.5, 0.5), "dura": 3.9, "zoom": 1.3,
				"legenda": "Arthur:\neu desço já.", "narracao": "Na calçada, ele para sozinho.",
				"notas": [["F4", 4, 0.0, 0.55], ["E4", 4, 0.6, 0.55], ["D4", 4, 1.2, 0.55], ["C4", 4, 1.8, 1.75]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/escada_b_570x320.png", "foco": Vector2(0.5, 0.5), "dura": 3.4, "zoom": 1.0,
				"legenda": "Arthur:\nQuatro.\nEra para ter acabado.", "narracao": "Os degraus acabaram antes da conta, e ele não sabe para que lado fica nada.",
				"notas": [],
				"transicao": 2.0,
				"luz": {"dentro": 0.4, "fora": 0.95, "forca": 0.6, "altura": 1.4},
			},
		],
	},
	# O lugar vago no banco, e a chuva nos dois.
	"banco": {
		"quadros": [
			{
				"imagem": "res://assets/sprites/pipeline/scene/banco_a_570x320.png", "foco": Vector2(0.5, 0.45), "dura": 3.9, "zoom": 1.08,
				"legenda": "Arthur:\nEu sei que é você.", "narracao": "Arthur senta num banco da praça e deixa um lugar vago. Atrás da árvore aparece um estojo de violoncelo.",
				"notas": [["E4", 4, 0.0, 0.55], ["G4", 4, 0.6, 0.55], ["E4", 4, 1.2, 0.55], ["F4", 4, 1.8, 1.15], ["D4", 4, 3.0, 0.55]],
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/banco_b_570x320.png", "foco": Vector2(0.5, 0.45), "dura": 5.8, "zoom": 1.06,
				"legenda": "Arthur:\nPode ficar, filha.", "narracao": "Helena sai de trás da árvore e senta ao lado dele.",
				"notas": [["E4", 4, 0.0, 0.55], ["F4", 4, 0.6, 0.55], ["Cs4", 4, 1.2, 0.55], ["D4", 4, 1.8, 1.15], ["E4", 4, 3.0, 0.55], ["C4", 4, 3.6, 1.75]],
				"funde": 0.9,
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/banco_b_570x320.png", "foco": Vector2(0.5, 0.45), "dura": 2.6, "zoom": 1.1,
				"legenda": "Helena:\nNão vai brigar?", "narracao": "Começa a chover.",
				"notas": [],
				"chuva": true,
				"luz": {"dentro": 0.6, "fora": 1.2, "forca": 0.35, "altura": 1.1},
			},
			{
				"imagem": "res://assets/sprites/pipeline/scene/banco_b_570x320.png", "foco": Vector2(0.5, 0.4), "dura": 3.2, "zoom": 1.18,
				"legenda": "Arthur:\nHoje não.", "narracao": "Os dois encolhem os ombros do mesmo jeito, debaixo da chuva.",
				"notas": [],
				"chuva": true,
				"luz": {"dentro": 0.5, "fora": 1.1, "forca": 0.45, "altura": 1.1},
			},
		],
	},
}

## Com o menu de pausa por cima, o tempo da cena não anda. Na volta, a legenda se repete.
var paused := false:
	set(valor):
		var voltando := paused and not valor
		paused = valor
		for som: AudioStreamPlayer in _sons_compridos():
			som.stream_paused = valor
		var q: Dictionary = _dados["quadros"][_quadro] if voltando else {}
		var falado: String = q.get("falado", "")
		if falado != "" and not _fechando:
			AccessibleAnnouncer.speak(falado)
			if AccessibleAnnouncer.is_tts_enabled():
				# As notas não tocam por cima da fala repetida; o que já ia ser esperado conta junto.
				var falta := maxf(0.0, float(q.get("fim_da_fala", 0.0)) - _t)
				_espera = maxf(0.0, _tempo_da_fala(falado) - falta)

var _dados: Dictionary = {}
var _eventos: Array = []  ## um Array por quadro, com o tempo contado do começo dele
var _quadro := 0
var _t := 0.0  ## desde o começo do quadro
var _ultimo := -1.0  ## até onde os eventos do quadro já saíram
var _de: Dictionary = {}  ## a luz e o zoom com que o quadro começou
var _espera := 0.0  ## o relógio parado enquanto a legenda repetida é falada
var _fechando := false
var _apertou := false

var _arte: ColorRect
var _camada: Control  ## onde os adesivos são desenhados
var _artes: Array = []  ## [fechada, aberta] de cada quadro
var _rodape: MarginContainer
var _fechada: Texture2D
var _aberta: Texture2D
var _legenda: Label
var _continuar_btn: Button
var _pular_btn: Button
var _papel: AudioStreamPlayer
var _plec: AudioStreamPlayer
var _baque: AudioStreamPlayer
var _rodas: AudioStreamPlayer
var _soltos: Array = []  ## os tocadores dos "sons" do quadro
var _arte_antes: ColorRect  ## o quadro anterior como ele ficou, por baixo do novo na fusão
var _relogio := 0.0  ## não para no fim do quadro: a chuva continua
var _relogio_do_quadro := 0.0  ## quanto o relógio marcava quando o quadro começou
var _figuras: Dictionary = {}  ## a textura do adesivo, por cor e tamanho, e as silhuetas

static func existe(id: String) -> bool:
	return CENAS.has(id)

## Antes de entrar na árvore.
func setup(id: String) -> void:
	montar(CENAS[id])

## Como setup, com os quadros dados na mão.
func montar(dados: Dictionary) -> void:
	_dados = dados.duplicate(true)  # a espera da fala mexe nos tempos
	_eventos = []
	var com_voz := AccessibleAnnouncer.is_tts_enabled()
	for q: Dictionary in _dados["quadros"]:
		var eventos: Array = []
		var espera := 0.0
		var fala := " ".join([q.get("narracao", ""), q["legenda"]].filter(func(s: String): return s != ""))
		q["falado"] = fala
		if fala != "":
			if com_voz:
				espera = _tempo_da_fala(fala)
				if _eventos.is_empty():
					fala = "%s %s" % [AVISO, fala]
					espera += AVISO_SEG
			eventos.append({"t": 0.0, "tipo": "legenda", "texto": fala})
		elif com_voz:
			# Tela escura e sem legenda: só a voz diz que a cena espera.
			eventos.append({"t": AVISO_NO_ESCURO_SEG, "tipo": "legenda", "texto": AVISO})
		if q.get("som", "") == "papel":
			eventos.append({"t": 0.0, "tipo": "papel"})
		q["dura"] += espera
		q["fim_da_fala"] = espera
		if q.has("batida"):
			q["batida"] += espera
			eventos.append({"t": q["batida"], "tipo": "batida"})
		if q.has("rodas"):
			eventos.append({"t": q["rodas"] + espera, "tipo": "rodas"})
		for som: Array in q.get("sons", []):
			eventos.append({"t": som[1] + espera, "tipo": "sfx", "nome": som[0]})
		for lista in ["aneis", "figuras"]:
			for item: Dictionary in q.get(lista, []):
				item["t"] += espera
				if item.has("some"):
					item["some"] += espera
		for a: Dictionary in q.get("adesivos", []):
			if a.has("sai"):
				a["sai"] += espera
				eventos.append({"t": a["sai"], "tipo": "plec"})
		for n: Array in q["notas"]:
			n[2] += espera
			eventos.append({"t": n[2], "tipo": "nota", "nota": n[0], "oitava": n[1], "dura": n[3]})
		_eventos.append(eventos)
	_de = _comeco_do_quadro(0)

func _tempo_da_fala(fala: String) -> float:
	return maxf(FALA_SEG, fala.length() * SEG_POR_LETRA)

## A luz e a cor já no lugar e sem zoom, salvo o que o "de" do quadro disser: é como começa uma ilustração nova.
func _comeco_do_quadro(i: int) -> Dictionary:
	var q: Dictionary = _dados["quadros"][i]
	var de: Dictionary = q.get("luz", ACESA).duplicate()
	var cor: Dictionary = q.get("cor", COLORIDA)
	de["cor_dentro"] = cor["dentro"]
	de["cor_fora"] = cor["fora"]
	de["zoom"] = 1.0
	de.merge(q.get("de", {}), true)
	return de

## O campo do quadro ou, na falta dele, o da cena.
func _do_quadro(i: int, chave: String, padrao = null):
	return _dados["quadros"][i].get(chave, _dados.get(chave, padrao))

func _ready() -> void:
	theme = UI_THEME
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # já na árvore: só as âncoras deixariam tamanho zero
	mouse_filter = Control.MOUSE_FILTER_STOP

	for i in _eventos.size():
		var imagem: String = _do_quadro(i, "imagem")
		_artes.append([_textura(imagem), _textura(_do_quadro(i, "falando", imagem))])
	_trocar_arte()

	_arte_antes = ColorRect.new()
	_arte_antes.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arte_antes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arte_antes.visible = false
	add_child(_arte_antes)

	_arte = ColorRect.new()
	_arte.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material_da_arte := ShaderMaterial.new()
	material_da_arte.shader = SHADER
	_arte.material = material_da_arte
	add_child(_arte)

	_camada = Control.new()
	_camada.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_camada.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camada.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_camada.draw.connect(_desenhar_por_cima)
	add_child(_camada)

	var recuos := FolhaInferior.recuos(get_viewport_rect().size)  # a câmera e a barra do celular

	# Embaixo, numa coluna só: a legenda (a letra da música, para quem ouve pouco) e o "Continuar".
	var rodape := MarginContainer.new()
	rodape.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	rodape.grow_vertical = Control.GROW_DIRECTION_BEGIN
	rodape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rodape.add_theme_constant_override("margin_bottom", 40 + int(recuos.y))
	add_child(rodape)
	_rodape = rodape
	_ajustar_coluna()
	resized.connect(_ajustar_coluna)
	var coluna := VBoxContainer.new()
	coluna.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coluna.add_theme_constant_override("separation", 32)
	rodape.add_child(coluna)

	_legenda = Label.new()
	_legenda.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legenda.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_legenda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_legenda.add_theme_font_size_override("font_size", 56)
	_legenda.add_theme_color_override("font_color", Color8(246, 239, 228))
	_legenda.add_theme_color_override("font_outline_color", Color8(16, 12, 14))
	_legenda.add_theme_constant_override("outline_size", 14)
	coluna.add_child(_legenda)

	_continuar_btn = TouchButtonScript.new()
	_continuar_btn.text = "Continuar"
	_continuar_btn.theme_type_variation = &"BotaoPrincipalNoturno"  # o claro: o fundo escurece
	_continuar_btn.custom_minimum_size = Vector2(0, 112)
	_continuar_btn.pressed.connect(continuar)
	coluna.add_child(_continuar_btn)

	var topo := MarginContainer.new()
	topo.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	topo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	topo.add_theme_constant_override("margin_top", 48 + int(recuos.x))
	topo.add_theme_constant_override("margin_right", 24)
	add_child(topo)
	_pular_btn = TouchButtonScript.new()
	_pular_btn.text = "Pular"
	_pular_btn.theme_type_variation = &"BotaoNoturno"
	_pular_btn.custom_minimum_size = Vector2(176, 96)
	_pular_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_pular_btn.pressed.connect(pular)
	topo.add_child(_pular_btn)

	_continuar_btn.grab_focus()
	# Ligados depois do foco inicial, para não falar por cima da primeira legenda.
	for botao: Button in [_continuar_btn, _pular_btn]:
		var falado: String = botao.text
		botao.focus_entered.connect(func(): AccessibleAnnouncer.announce("focus", falado + ". Botão."))

	resized.connect(_aplicar)
	_aplicar()

func _ajustar_coluna() -> void:
	var lado := int(maxf(40.0, (size.x - COLUNA) / 2.0 + 40.0))
	_rodape.add_theme_constant_override("margin_left", lado)
	_rodape.add_theme_constant_override("margin_right", lado)

## Os sons que duram o bastante para a pausa os alcançar no meio.
func _sons_compridos() -> Array:
	return ([_papel, _rodas] + _soltos).filter(func(som): return is_instance_valid(som))

## Recomeçar pela pausa leva a cena com o som parado no meio: sem isto o tocador ficaria preso.
func _exit_tree() -> void:
	if paused:
		for som: AudioStreamPlayer in _sons_compridos():
			som.queue_free()

func _process(delta: float) -> void:
	if paused or _fechando:
		return
	if _espera > 0.0:
		_espera -= delta
		return
	avancar(delta)

func quadro() -> int:
	return _quadro

## O tempo desde o começo do quadro.
func tempo() -> float:
	return _t

## O que a cena mostra agora.
func estado() -> Dictionary:
	var q: Dictionary = _dados["quadros"][_quadro]
	var zoom := 1.0
	var quanto := 1.0
	if CueSettings.vision_effects_enabled:
		zoom = lerpf(_de["zoom"], q["zoom"], clampf(_t / q["dura"], 0.0, 1.0))
		quanto = smoothstep(0.0, q.get("transicao", TRANSICAO_SEG), _t)
	var aberta := false
	for n: Array in q["notas"]:
		if _t >= n[2] and _t < n[2] + n[3] * BOCA_ABERTA:
			aberta = true
	var saida := {"zoom": zoom, "legenda": q["legenda"], "boca_aberta": aberta}
	var luz: Dictionary = q.get("luz", ACESA)
	for chave in ["dentro", "fora", "forca", "altura"]:
		saida[chave] = lerpf(_de[chave], luz[chave], quanto)
	var cor: Dictionary = q.get("cor", COLORIDA)
	for lado in ["dentro", "fora"]:
		saida["cor_" + lado] = lerpf(_de["cor_" + lado], cor[lado], quanto)
	saida["mistura"] = 1.0
	if CueSettings.vision_effects_enabled and q.has("funde") and _quadro > 0:
		saida["mistura"] = clampf(_t / q["funde"], 0.0, 1.0)
	return saida

## Anda o tempo dentro do quadro. No fim dele, para e espera o toque.
func avancar(delta: float) -> void:
	if _fechando:
		return
	_t = minf(_t + delta, _dados["quadros"][_quadro]["dura"])
	_relogio += delta
	for evento: Dictionary in _eventos[_quadro]:
		if evento.t > _ultimo and evento.t <= _t:
			_soltar(evento)
	_ultimo = _t
	_aplicar()

## Passa para o próximo quadro; no último, encerra a cena.
func continuar() -> void:
	if _fechando or paused or _t < GUARDA_SEG:
		return
	if _quadro == _eventos.size() - 1:
		_fechar()
		return
	# Na mesma ilustração, a luz segue de onde está, mesmo com o toque no meio da transição.
	var proximo: Dictionary = _dados["quadros"][_quadro + 1]
	if _do_quadro(_quadro, "imagem") == _do_quadro(_quadro + 1, "imagem"):
		_de = estado()
		_de.merge(proximo.get("de", {}), true)
	else:
		_de = _comeco_do_quadro(_quadro + 1)
	if _arte != null and proximo.has("funde") and CueSettings.vision_effects_enabled:
		_arte_antes.material = _arte.material.duplicate()  # congelado: o enquadramento e a luz são os dele
		_arte_antes.visible = true
	else:
		if _arte_antes != null:
			_arte_antes.visible = false
	_relogio_do_quadro = _relogio
	_quadro += 1
	_trocar_arte()
	_t = 0.0
	_ultimo = -1.0
	_espera = 0.0
	_apertou = false  # um dedo que ficou encostado não vale para o quadro seguinte
	avancar(0.0)

## Sai da cena inteira.
func pular() -> void:
	if not _fechando and not paused and (_quadro > 0 or _t >= GUARDA_SEG):
		_fechar()

func _soltar(evento: Dictionary) -> void:
	match evento.tipo:
		"nota":
			AudioManager.play_note(evento.nota, evento.dura, evento.oitava)
		"papel":
			_papel = AudioManager.play_paper_fold_sfx()
		"plec":
			_plec = AudioManager.play_peel_sfx()
		"batida":
			_baque = AudioManager.play_collision_sfx()
		"rodas":
			_rodas = AudioManager.play_wheels_sfx()
		"sfx":
			_soltos.append(AudioManager.call(SONS[evento.nome]))
		"legenda":
			AccessibleAnnouncer.speak(evento.texto)

func _trocar_arte() -> void:
	_fechada = _artes[_quadro][0]
	_aberta = _artes[_quadro][1]

## Onde o miolo (o que o celular mostra) fica na tela, sem o zoom. Ele ocupa a altura e o foco fica no mesmo ponto
## relativo; numa tela mais larga que ele, fica no meio e a arte continua para os lados.
func miolo_na_tela() -> Rect2:
	var razao := size / MIOLO
	var tamanho := MIOLO * (minf(razao.x, razao.y) if _do_quadro(_quadro, "inteira", false) else razao.y)
	var foco: Vector2 = _do_quadro(_quadro, "foco")
	var origem := foco * (size - tamanho)
	if tamanho.x < size.x:
		origem.x = (size.x - tamanho.x) / 2.0  # o desenho no meio em todo quadro
	origem.y -= float(_do_quadro(_quadro, "sobe", 0.0)) * size.y
	return Rect2(origem, tamanho)

## A arte inteira, com os lados, sem o zoom.
func arte_na_tela() -> Rect2:
	var miolo := miolo_na_tela()
	var tamanho := _fechada.get_size() * (miolo.size.x / MIOLO.x)
	return Rect2(miolo.position - Vector2((tamanho.x - miolo.size.x) / 2.0, 0.0), tamanho)

## Onde um ponto do miolo (em fração dele) aparece na tela agora, com o zoom.
func ponto_na_tela(em: Vector2) -> Vector2:
	var miolo := miolo_na_tela()
	var foco: Vector2 = miolo.position + _do_quadro(_quadro, "foco") * miolo.size
	return foco + (miolo.position + em * miolo.size - foco) * float(estado().zoom)

func _aplicar() -> void:
	if _arte == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var agora := estado()
	var miolo := miolo_na_tela()
	var lugar := arte_na_tela()
	# o foco é uma fração do miolo, e o shader conta na arte inteira
	var foco: Vector2 = (miolo.position - lugar.position + _do_quadro(_quadro, "foco") * miolo.size) / lugar.size
	lugar.position += tremor()
	var m := _arte.material as ShaderMaterial
	m.set_shader_parameter("arte", _aberta if agora.boca_aberta else _fechada)
	for chave in ["cor_dentro", "cor_fora"]:
		m.set_shader_parameter(chave, agora[chave])
	_arte.self_modulate.a = agora.mistura
	# A anterior foi congelada para o tamanho de antes: se a janela mudou no meio da fusão, ela sai.
	if _arte_antes.visible and (agora.mistura >= 1.0
			or (_arte_antes.material as ShaderMaterial).get_shader_parameter("quadro") != size):
		_arte_antes.visible = false
	m.set_shader_parameter("quadro", size)
	m.set_shader_parameter("arte_origem", lugar.position)
	m.set_shader_parameter("arte_tamanho", lugar.size)
	m.set_shader_parameter("foco", foco)
	m.set_shader_parameter("base_da_luz", minf(size.x, miolo.size.x))
	m.set_shader_parameter("beirada_lados", BEIRADA_LADOS if miolo.size.x < size.x and arte_na_tela().position.x > 0.0 else 0.0)
	m.set_shader_parameter("beirada", BEIRADA if float(_do_quadro(_quadro, "sobe", 0.0)) > 0.0 else 0.0)
	for chave in ["zoom", "dentro", "fora", "forca", "altura"]:
		m.set_shader_parameter(chave, agora[chave])
	_legenda.text = agora.legenda
	_camada.queue_redraw()

## O quanto a ilustração está fora do lugar, na batida. Sem efeitos visuais, ela não balança.
func tremor() -> Vector2:
	var q: Dictionary = _dados["quadros"][_quadro]
	if not q.has("batida") or not CueSettings.vision_effects_enabled:
		return Vector2.ZERO
	var desde: float = _t - q["batida"]
	if desde < 0.0 or desde >= TREMOR_SEG:
		return Vector2.ZERO
	return Vector2(cos(desde * 70.0), sin(desde * 53.0)) * TREMOR_PX * (1.0 - desde / TREMOR_SEG)

## Os adesivos ainda na tela: nota, cor, centro e lado em px de tela, e o quanto aparecem.
func adesivos() -> Array:
	var saida: Array = []
	if _fechada == null:
		return saida
	var efeitos := CueSettings.vision_effects_enabled
	var zoom: float = estado().zoom
	var bloco := miolo_na_tela().size.x / MIOLO.x * zoom  # um px de arte na tela
	var q: Dictionary = _dados["quadros"][_quadro]
	for a: Dictionary in q.get("adesivos", []):
		var saindo := 0.0
		if a.has("sai") and _t >= a["sai"]:
			saindo = (_t - a["sai"]) / DESCOLA_SEG
			if saindo >= 1.0 or not efeitos:
				continue
		var px: int = a.get("tam", ADESIVO_PX)
		var lado := px * bloco
		if efeitos:
			for n: Array in q["notas"]:  # o adesivo salta quando a nota dele soa
				if n[0] == a["nota"] and _t >= n[2] and _t < n[2] + n[3]:
					lado *= 1.25
		var em := ponto_na_tela(a["em"])
		em.y -= saindo * SOBE_PX * bloco
		saida.append({"nota": a["nota"], "cor": NoteMapping.color_for(a["nota"]), "em": em, "lado": lado, "px": px,
			"alfa": 1.0 - saindo})
	return saida

func _textura(caminho: String) -> Texture2D:
	if caminho != "":
		return load(caminho) as Texture2D
	var preta := Image.create_empty(570, 320, false, Image.FORMAT_RGB8)
	preta.fill(Color.BLACK)
	return ImageTexture.create_from_image(preta)

## Um px de arte na tela, sem o zoom.
func _bloco() -> float:
	return miolo_na_tela().size.x / MIOLO.x

## Os riscos da chuva na tela; vazio no quadro seco. Sem efeitos visuais, ela para no ar.
func gotas() -> Array:
	var saida: Array = []
	if not _dados["quadros"][_quadro].get("chuva", false):
		return saida
	var bloco := _bloco()
	var caminho := size.y + 12.0 * bloco
	var desce := _relogio * QUEDA_PX * bloco if CueSettings.vision_effects_enabled else 0.0
	for i in int(GOTAS * maxf(1.0, size.x / COLUNA)):
		var x := fposmod(i * 0.6180339887, 1.0) * size.x
		var y := fposmod(fposmod(i * 0.7548776662, 1.0) * caminho + desce, caminho) - 8.0 * bloco
		saida.append(Rect2(floorf(x / bloco) * bloco, floorf(y / bloco) * bloco, bloco, (4 + i % 3) * bloco))
	return saida

## Os anéis de som abertos agora: centro, raio, cor e o quanto aparecem.
func aneis() -> Array:
	var saida: Array = []
	var efeitos := CueSettings.vision_effects_enabled
	for a: Dictionary in _dados["quadros"][_quadro].get("aneis", []):
		if _t < a["t"]:
			continue
		var alfa := 1.0
		if a.has("some") and _t >= a["some"]:
			alfa = 1.0 - (_t - a["some"]) / ANEL_SOME_SEG if efeitos else 0.0
		if alfa <= 0.0:
			continue
		var aberto := clampf((_t - a["t"]) / ANEL_ABRE_SEG, 0.0, 1.0) if efeitos else 1.0
		var raio: float = a.get("raio", ANEL_PX) * _bloco() * (0.2 + 0.8 * aberto)
		saida.append({"em": ponto_na_tela(a["em"]), "raio": raio, "cor": NoteMapping.color_for(a["cor"]), "alfa": alfa})
	return saida

## As silhuetas que o som já desenhou.
func figuras() -> Array:
	var saida: Array = []
	for f: Dictionary in _dados["quadros"][_quadro].get("figuras", []):
		if _t < f["t"]:
			continue
		var alfa := clampf((_t - f["t"]) / FIGURA_SEG, 0.0, 1.0) if CueSettings.vision_effects_enabled else 1.0
		saida.append({"textura": _silhueta(f["textura"], NoteMapping.color_for(f["cor"])), "em": ponto_na_tela(f["em"]),
			"alfa": alfa, "escala": float(f.get("escala", 1.0))})
	return saida

## O contorno do sprite na cor dada, com o miolo fraco: um desenho feito de som.
func _silhueta(caminho: String, cor: Color) -> ImageTexture:
	var chave := "%s %s" % [caminho, cor.to_html()]
	if not _figuras.has(chave):
		var origem := (load(caminho) as Texture2D).get_image()
		if origem.is_compressed():
			origem.decompress()
		var largo := origem.get_width()
		var alto := origem.get_height()
		var imagem := Image.create_empty(largo, alto, false, Image.FORMAT_RGBA8)
		for y in alto:
			for x in largo:
				var aqui := origem.get_pixel(x, y)
				if aqui.a < 0.5:
					continue
				var borda := false
				for viz: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var p := Vector2i(x, y) + viz
					if p.x < 0 or p.y < 0 or p.x >= largo or p.y >= alto or origem.get_pixelv(p).a < 0.5:
						borda = true
					elif aqui.get_luminance() - origem.get_pixelv(p).get_luminance() > LINHA_DA_SILHUETA:
						borda = true  # as linhas de dentro: janelas, porta, grades
				imagem.set_pixel(x, y, Color(cor, 1.0 if borda else 0.3))
		_figuras[chave] = ImageTexture.create_from_image(imagem)
	return _figuras[chave]

## As notas que sobem de "sai_de" enquanto a música do quadro toca.
func notas_no_ar() -> Array:
	var saida: Array = []
	var q: Dictionary = _dados["quadros"][_quadro]
	if not q.has("sai_de") or not CueSettings.vision_effects_enabled:
		return saida
	for i in q["notas"].size():
		var n: Array = q["notas"][i]
		var desde: float = _relogio - _relogio_do_quadro - n[2]  # segue subindo com o quadro já no fim
		if desde < 0.0 or desde >= NOTA_NO_AR_SEG:
			continue
		var parte := desde / NOTA_NO_AR_SEG
		var em := ponto_na_tela(q["sai_de"]) + Vector2(sin(parte * PI * 3.0 + i) * 4.0, -NOTA_SOBE_PX * parte) * _bloco()
		saida.append({"em": em, "cor": NoteMapping.color_for(n[0]), "alfa": 1.0 - parte * parte})
	return saida

func _desenhar_por_cima() -> void:
	var bloco := _bloco()
	for f: Dictionary in figuras():
		var tamanho: Vector2 = f.textura.get_size() * bloco * f.escala
		_camada.draw_texture_rect(f.textura, Rect2(f.em - tamanho / 2.0, tamanho), false, Color(1, 1, 1, f.alfa))
	for a: Dictionary in aneis():
		_camada.draw_arc(a.em, a.raio, 0.0, TAU, 48, Color(a.cor, a.alfa), bloco * 1.5)
		_camada.draw_arc(a.em, a.raio * 0.62, 0.0, TAU, 36, Color(a.cor, a.alfa * 0.45), bloco)
	for gota: Rect2 in gotas():
		_camada.draw_rect(gota, Color(0.75, 0.82, 0.92, 0.55))
	for n: Dictionary in notas_no_ar():
		var lado := NOTA_NO_AR_PX * bloco
		_camada.draw_texture_rect(_figura(n.cor, NOTA_NO_AR_PX), Rect2(n.em - Vector2.ONE * lado / 2.0, Vector2.ONE * lado), false,
			Color(1, 1, 1, n.alfa))
	for a: Dictionary in adesivos():
		var canto: Vector2 = a.em - Vector2.ONE * a.lado / 2.0
		_camada.draw_texture_rect(_figura(a.cor, a.px), Rect2(canto, Vector2.ONE * a.lado), false, Color(1, 1, 1, a.alfa))

## Um adesivo redondo em pixel art: contorno escuro, brilho no alto e sombra embaixo.
func _figura(cor: Color, px: int) -> ImageTexture:
	var chave := "%s %d" % [cor.to_html(), px]
	if not _figuras.has(chave):
		var imagem := Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
		var raio := px / 2.0
		for y in px:
			for x in px:
				var p := Vector2(x + 0.5 - raio, y + 0.5 - raio)
				if p.length() > raio:
					continue
				var tinta := cor
				if p.length() > raio - 1.1:
					tinta = Color8(24, 16, 20)
				elif p.distance_to(Vector2(-raio, -raio) * 0.3) < raio * 0.26:
					tinta = cor.lightened(0.5)
				elif p.x + p.y > raio * 0.55:
					tinta = cor.darkened(0.22)
				imagem.set_pixel(x, y, tinta)
		_figuras[chave] = ImageTexture.create_from_image(imagem)
	return _figuras[chave]

func _fechar() -> void:
	_fechando = true
	AccessibleAnnouncer.stop_speech()
	for som: AudioStreamPlayer in _sons_compridos():  # "Pular" no meio do som não o deixa tocando na tela seguinte
		som.stop()
		som.queue_free()
	finished.emit()
	# Quem ouve `finished` abre a próxima tela. Esta fica por cima, sumindo, para o toque repetido não apertar um
	# botão que o jogador ainda nem viu.
	move_to_front()
	var tw := create_tween()
	if CueSettings.vision_effects_enabled:
		tw.tween_property(self, "modulate:a", 0.0, SOME_SEG)
	else:
		modulate.a = 0.0
		tw.tween_interval(SOME_SEG)
	tw.tween_interval(GUARDA_SEG - SOME_SEG)
	tw.tween_callback(queue_free)

func _input(event: InputEvent) -> void:
	if _fechando and (event.is_action("ui_accept") or event.is_action("ui_select")):
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	# Esc e P não são consumidos: sobem até o Playground, que abre a pausa.
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_select"):
		get_viewport().set_input_as_handled()
		# O botão em foco age sozinho, ao soltar. Agir também aqui, no aperto, faria a tecla segurada valer duas vezes.
		if not get_viewport().gui_get_focus_owner() in [_continuar_btn, _pular_btn]:
			continuar()

## Vale ao levantar o dedo, e só o toque que começou depois da guarda.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			_apertou = _t >= GUARDA_SEG
		elif _apertou:
			_apertou = false
			# O gesto de voltar e a barra de notificações cancelam o toque: aí ninguém quis passar o quadro.
			if not event.is_canceled():
				continuar()
