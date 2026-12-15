extends RefCounted
## O nome de uma peça pode quebrar em duas linhas, mas o que está entre parênteses não se
## parte. Só muda o que vai para a tela, nunca o dado. Sem class_name (usar por preload).

const NAO_QUEBRA := " "

static func sem_quebra(texto: String) -> String:
	var out := texto
	var abertos: Array[int] = []
	for i in texto.length():
		if texto[i] == "(":
			abertos.append(i)
		elif texto[i] == ")" and not abertos.is_empty():
			var inicio: int = abertos.pop_back()
			for k in range(inicio, i):
				if out[k] == " ":
					out[k] = NAO_QUEBRA
	return out
