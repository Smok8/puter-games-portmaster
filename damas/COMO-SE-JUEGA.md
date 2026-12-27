# Damas de HeyPuter — cómo se juega

Dos variantes en un solo paquete, en español y todo con mando:
**damas inglesas**, fieles a las de HeyPuter, y **damas españolas**,
las de toda la vida. Contra la máquina en tres niveles, dos
jugadores en la misma consola o LAN entre dos consolas.

## Controles (rótulos de la consola)

- **Cruceta o stick**: mover el cursor por el tablero.
- **A**: elegir ficha y destino. Los destinos válidos se marcan en
  verde; en los saltos múltiples eliges cada aterrizaje.
- **B**: cancelar la elección o retroceder un salto.
- **X**: deshacer.
- **Y**: girar el tablero.
- **L/R** en los menús: cambiar opción —variante, nivel, reloj,
  temas de tablero y fichas—.
- **Start**: pausa. En LAN, desde la pausa: **Y** ofrecer tablas,
  **X** rendirse, **A** abandonar.
- **Select+Start**: salir.

La partida se guarda para continuarla, por separado en cada
variante. Hay historial, fichas capturadas, reloj configurable con
incremento —de sin reloj a 15+10— y exportación de la partida en
notación PDN a `putercheckers/partidas/`, con reproducción jugada a
jugada.

## Lo común a las dos variantes

Tablero 8×8, doce fichas por bando y **captura obligatoria**: si
puedes capturar, tienes que capturar, y si al aterrizar puedes
seguir capturando con la misma ficha, la jugada continúa. Gana
quien deja al rival sin fichas o sin jugada legal. Al llegar a la
última fila, la ficha corona y el turno termina ahí.

## Damas inglesas

- Salen las **negras**.
- El peón captura solo hacia delante.
- La dama mueve y captura **una casilla** en diagonal, como un peón
  que también puede ir hacia atrás.
- Si hay varias capturas posibles, eliges tú el camino.
- Tablas por triple repetición y por la regla de las 40 jugadas.

## Damas españolas

- Salen las **blancas**.
- El peón captura solo hacia delante.
- La dama es **voladora**: recorre toda la diagonal, como el alfil
  del ajedrez, y captura a distancia eligiendo en qué casilla
  aterriza tras saltar la ficha rival.
- **Ley de la cantidad y luego de la calidad**: si puedes capturar
  más fichas por un camino, es obligatorio coger ese; a igualdad de
  cantidad, el que se lleve más damas.
- Las fichas capturadas se quedan en el tablero hasta el fin de la
  jugada: no se pueden saltar dos veces ni atravesarlas.

## LAN entre dos consolas

Una consola crea la partida y la otra se une, en la misma Wi-Fi.
El juego busca partidas automáticamente; si no la encuentra,
introduce la **IP de la otra consola** a mano —queda guardada para
la próxima vez—. La variante se negocia al crear la partida, los
relojes van sincronizados y hay oferta de tablas, rendición,
abandono y revancha con los colores cambiados.

Nota honesta: la LAN está probada entre dos instancias y el patrón
es el del Ajedrez de HeyPuter, donde la IP manual funcionó en
consola real; en damas aún no está confirmada entre dos consolas.

## Consejos

- Piensa en los saltos encadenados: a veces conviene regalar una
  ficha para llevarte tres en la respuesta.
- Corona pronto en inglesas, pero en españolas una dama voladora
  vale oro: protégela y úsala para barrer diagonales.
- En españolas, antes de capturar mira si hay un camino que se
  lleve más: la ley de la cantidad no perdona.
