extends RefCounted
## Toda vibração do jogo passa por aqui: a chave "Vibração" dos Ajustes a desliga.
## Sem class_name (usar por preload).

## Devolve se vibrou (o aparelho sem motor ignora o pedido).
static func vibrar(milissegundos: int) -> bool:
	if SaveManager.get_preference("vibration", true) == false:
		return false
	Input.vibrate_handheld(milissegundos)
	return true
