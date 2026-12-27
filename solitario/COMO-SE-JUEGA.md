# Solitario de Puter — cómo se juega

Siete modos en un solo paquete: Klondike robando 1 o 3 cartas,
puntuación Vegas y Spider de 1, 2 y 4 palos. Todo con mando, en
español y sin conexión.

## Controles (rótulos de la consola)

- **Cruceta o stick**: mover el cursor entre el mazo, el descarte,
  las fundaciones y las columnas. Arriba/abajo recorre las cartas
  dentro de una columna para elegir desde qué carta coges la
  secuencia.
- **A**: coger la carta o secuencia marcada y soltarla en el destino;
  los destinos válidos se marcan en verde. Sobre el mazo, A roba
  cartas (Klondike/Vegas) o reparte una fila nueva (Spider).
- **X**: movimiento automático — manda la carta a la fundación si
  puede, o al mejor destino disponible.
- **Y**: pista, resalta un movimiento posible.
- **B**: cancelar la cogida; sin nada cogido, deshacer el último
  movimiento.
- **Start**: pausa (continuar, nueva partida, menú, salir).
- **Select+Start**: salir guardando la partida.
- En el menú principal, **L/R** cambia el tapete y el dorso de las
  cartas; el ajuste se guarda.

La partida se guarda sola: al volver puedes continuarla desde el
menú. Hay estadísticas por modo (partidas jugadas, ganadas y mejor
marca) y cascada de cartas al ganar.

## Klondike robar 1 — el de toda la vida

El solitario clásico de Windows. Siete columnas con la última carta
descubierta, mazo para robar de una en una y cuatro fundaciones
arriba.

**Objetivo:** subir las 52 cartas a las fundaciones, cada una de un
palo, en orden ascendente del as al rey.

**Reglas:**

- En las columnas se apila en orden descendente alternando colores:
  sobre un 8 negro va un 7 rojo, y así.
- Puedes mover secuencias ya ordenadas de una columna a otra.
- Al descubrir la última carta tapada de una columna, se voltea.
- En una columna vacía solo puede entrar un rey (con su secuencia).
- Del mazo robas de una en una al descarte; cuando se acaba, puedes
  darle la vuelta y seguir robando.
- A las fundaciones suben las cartas por palo, del as al rey.

**Consejos:** destapa columnas antes que subir cartas a la
fundación; no muevas un rey a una columna vacía si no destapa nada;
guarda los ases y doses para subirlos en cuanto puedas sin bloquear
colores que necesites abajo.

## Klondike robar 3

El mismo Klondike, pero del mazo salen tres cartas de golpe y solo
puedes jugar la de arriba del descarte. Es bastante más duro: muchas
cartas quedan enterradas en el descarte y hay que planear cuándo
robar para que la carta que necesitas caiga arriba en la siguiente
pasada. Las pasadas por el mazo son ilimitadas, como en robar 1.

**Consejo:** cuenta las cartas del descarte de tres en tres; a veces
conviene jugar una carta «innecesaria» solo para cambiar el ritmo de
la siguiente pasada.

## Vegas robar 1 y Vegas robar 3

Klondike con dinero ficticio y banca que se arrastra entre partidas,
como en los casinos de Las Vegas:

- Cada partida apuestas **52 $** (un dólar por carta).
- Ganas **5 $** por cada carta que subes a la fundación.
- Solo tienes **una pasada** por el mazo robando 1, y **tres
  pasadas** robando 3. Cuando se acaban, no hay más robos.
- La banca se guarda entre partidas: el reto es acabar en positivo a
  la larga. Subir 11 cartas ya cubre la apuesta (55 $).

**Consejo:** en Vegas cada carta a la fundación vale dinero, así que
prioriza destapar y subir sin miedo; y no desperdicies la única
pasada robando sin mirar qué columnas puedes liberar antes.

## Spider 1, 2 y 4 palos

Otro solitario distinto: diez columnas, dos barajas (104 cartas) y
sin fundaciones arriba.

**Objetivo:** formar ocho escaleras completas del mismo palo, del
rey al as, dentro de las columnas. Cada escalera completa se recoge
sola y desaparece del tablero.

**Reglas:**

- En las columnas se apila en orden descendente **sin importar el
  color**: sobre un 8 puede ir cualquier 7.
- Pero solo puedes **mover** secuencias que sean del mismo palo y
  estén ordenadas; una secuencia mezclada se queda clavada.
- En una columna vacía puede entrar cualquier carta o secuencia.
- Cuando no veas movimientos, pulsa A sobre el mazo para repartir
  una fila nueva: una carta boca arriba sobre cada columna. Ojo: no
  se puede repartir si alguna columna está vacía.
- Hay cinco repartos en total (50 cartas de reserva).

**Niveles:** con **1 palo** (todo picas) es el modo de aprender y se
gana a menudo; con **2 palos** ya hay que pensar; con **4 palos** es
de los solitarios más duros que hay, y ganar es todo un logro.

**Consejos:** mantén secuencias del mismo palo siempre que puedas,
aunque puedas apilar mezclado; una columna vacía vale oro, úsala
para reordenar; y no repartas fila nueva hasta agotar los
movimientos, porque cada reparto tapa lo que hay debajo.

## Créditos

Lógica de HeyPuter/everything (MIT) traducida a Lua; interfaz nueva
de Smok. Original:
https://github.com/HeyPuter/everything/tree/main/src/solitaire
