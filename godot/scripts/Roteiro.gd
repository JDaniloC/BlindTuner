extends RefCounted
## Roteiro da campanha (docs/story.md): título, bilhetes e falas de cada cena.
## É o único lugar desses textos; o LevelCatalog lê daqui.
##
## Como mexer:
## - A chave é o id do nível no LevelCatalog.
## - "titulo", "abertura" e "fechamento" são o nome e os dois bilhetes da cena.
##   Sem aspas: a tela já põe.
## - "antes" e "depois" são as falas, uma por tela, na ordem escrita. "antes" vem
##   entre o bilhete de abertura e a melodia; "depois", entre o fim da cena e a tela
##   de vitória. Cena sem falas simplesmente não tem essas chaves.
## - Cada fala é { "quem": ..., "texto": ... }. Personagem novo entra em QUEM_FALA.
## - Cena nova: o _make dela no LevelCatalog (mapa, melodia, som) e a entrada aqui.

const QUEM_FALA := ["Arthur", "Helena", "Seu Alberto", "Dona Rosa"]

const CENAS := {
	# --- Ato I: A Casa Pesada ---
	"ch1_tempo_partitura": {  # 1.1
		"titulo": "O Tempo da Partitura",
		"abertura": "Seis horas de ensaio e o lá ainda está baixo.",
		"fechamento": "Na terça a orquestra embarca. Desta vez eu vou.",
		"antes": [
			{ "quem": "Arthur", "texto": "Você apressou o compasso de novo, Helena." },
			{ "quem": "Helena", "texto": "Eu fui chamada para tocar fora do país, pai. Não preciso da sua batuta." },
		],
	},
	"ch1_gaveta_trancada": {  # 1.2
		"titulo": "A Gaveta Trancada",
		"abertura": "Não preciso de ninguém me dizendo onde pisar.",
		"fechamento": "A receita fica na gaveta. O assunto acaba aqui.",
		"antes": [
			{ "quem": "Arthur", "texto": "Sempre resolvi tudo sozinho. Cuide da sua viagem." },
		],
	},
	"ch1_cancelamento": {  # 1.3
		"titulo": "O Cancelamento",
		"abertura": "Você achou mesmo que eu não ia ver o papel?",
		"fechamento": "Liguei para a produção. Eu não vou mais.",
		"antes": [
			{ "quem": "Arthur", "texto": "Eu não pedi seu sacrifício!" },
			{ "quem": "Helena", "texto": "E você acha que eu conseguiria subir num trem sabendo disso?" },
		],
	},

	# --- Ato II: O Bairro ---
	"ch2_sem_baba": {  # 2.1
		"titulo": "Sem Babá",
		"abertura": "Fique na sua sala. Eu sei o caminho do portão.",
		"fechamento": "Não vou virar peso morto na minha própria rua.",
		"antes": [
			{ "quem": "Arthur", "texto": "Não preciso de babá, Helena. Sei contar os degraus." },
		],
	},
	"ch2_gravacao_esquecida": {  # 2.2
		"titulo": "A Gravação Esquecida",
		"abertura": "A mesma música, só que sem medo de errar.",
		"fechamento": "Quando foi que eu parei de ouvir você?",
		"depois": [
			{ "quem": "Arthur", "texto": "Eu cobrei tanto que esqueci de escutar." },
		],
	},
	"ch2_treino_bairro": {  # 2.3
		"titulo": "O Treino no Bairro",
		"abertura": "Seu Arthur, o ouvido enxerga antes do pé.",
		"fechamento": "Se eu não aprender a andar só, ela nunca parte.",
		"antes": [
			{ "quem": "Seu Alberto", "texto": "O senhor sempre regeu os outros, maestro. Agora escute o cruzamento." },
		],
	},
	"ch2_ligacao_maestro": {  # 2.4
		"titulo": "A Ligação do Maestro",
		"abertura": "É o velho Arthur. Não peço por mim, peço por ela.",
		"fechamento": "O lugar dela na orquestra continua sendo dela.",
		"depois": [
			{ "quem": "Arthur", "texto": "Ela desistiu por minha causa. Segure a cadeira dela até o apito de partida." },
		],
	},

	# --- Ato III: A Estação de Trem ---
	"ch3_rumo_estacao": {  # 3.1
		"titulo": "Rumo à Estação",
		"abertura": "O trem da orquestra sai às sete em ponto.",
		"fechamento": "Sem olho, sem desculpa. Só o som até ela.",
	},
	"ch3_saguao_embarque": {  # 3.2
		"titulo": "O Saguão do Embarque",
		"abertura": "Última chamada para o expresso internacional.",
		"fechamento": "No meio de tanta gente, só uma nota me guia.",
	},
	"ch3_porta_vagao": {  # 3.3
		"titulo": "A Porta do Vagão",
		"abertura": "Eu vim só dar tchau para a orquestra, pai…",
		"fechamento": "Então suba, filha. O seu lugar já está esperando.",
		"depois": [
			{ "quem": "Helena", "texto": "Pai? Como você chegou até aqui sozinho?" },
			{ "quem": "Arthur", "texto": "Aprendi a escutar. O regente confirmou sua vaga. Vai viver a sua música." },
			{ "quem": "Helena", "texto": "E você?" },
			{ "quem": "Arthur", "texto": "Eu vou ficar bem. Agora eu sei andar." },
		],
	},
}
