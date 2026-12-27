# Solitario de Puter para PortMaster

El solitario libre de Puter, rehecho nativo para consola y en español:
Klondike robando 1 o 3, puntuación Vegas con banca que se arrastra
entre partidas y Spider de 1, 2 y 4 palos. Todo con mando, sin
cuentas ni nube.

## Cómo se juega

- **Cruceta o stick**: mover el cursor entre mazo, descarte,
  fundaciones y columnas (arriba/abajo recorre las cartas de una
  columna).
- **A**: coger la carta o secuencia y soltarla; los destinos válidos
  se marcan en verde. Sobre el mazo, A roba (Klondike) o reparte una
  fila (Spider).
- **X**: movimiento automático (a la fundación o al mejor destino).
- **Y**: pista.
- **B**: cancelar la cogida o deshacer.
- **Start**: pausa (continuar, nueva partida, menú, salir).
- **Select+Start**: salir guardando la partida.
- En el menú, **L/R** cambia el tapete y el dorso de las cartas.

La partida se guarda sola y se puede continuar desde el menú. Hay
estadísticas por modo (jugadas, ganadas, mejor marca) y cascada de
cartas al ganar.

## Instalación

Copia el zip en `ports/autoinstall` y abre PortMaster para que lo
instale. Listo para jugar, sin datos externos.

## Créditos

Lógica de HeyPuter/everything (MIT) traducida a Lua; interfaz nueva
de Smok. Original:
https://github.com/HeyPuter/everything/tree/main/src/solitaire
