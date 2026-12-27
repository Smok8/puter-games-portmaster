# Solitario de Puter para PortMaster — cómo se hizo

Fecha: 2026-12-27. Porter: Smok. Sin publicar hasta veredicto en
hardware de Smok.

## Origen

- HeyPuter/everything `src/solitaire` (MIT): Klondike robar 1/3,
  Vegas (ante 52$, +5$ por carta a fundación, pasadas limitadas),
  Spider 1/2/4 palos, deshacer, guardado, estadísticas, cascada.
- Estudio previo en el chat: la web es Vite/JS con arrastre de
  ratón y nube Puter; se descarta navegador/WestonPack y se hace
  interfaz nativa LÖVE reutilizando la lógica, patrón Ajedrez de
  Puter.

## Qué se tradujo y qué es nuevo

- `logic.lua`: traducción fiel de `src/game/deck.js`, `rules.js`,
  `state.js`, `spider.js` y `modes.js` (repartos, reglas, historial
  con límite 200, redeals Vegas, secuencias Spider, recogida de
  escaleras K-A, reparto de fila sin huecos). Serialización propia
  en texto para continuar partida.
- `main.lua`: interfaz nueva en español 640×480. Menú con continuar,
  7 modos, estadísticas, tapete (5) y dorso (5) persistentes.
  Cursor por zonas (mazo/descarte/fundaciones/columnas y cartas
  dentro de columna), A coger/soltar con destinos válidos en verde,
  X movimiento automático (fundación primero; en Spider orden
  mismo palo → otro palo → hueco, como `autoTargets` upstream),
  Y pista (busca movimiento útil o recomienda robar/repartir),
  B cancelar/deshacer, Start pausa, Select+Start salir guardando.
  Estadísticas por modo + banca Vegas persistentes; cascada de
  victoria con física simple; sonidos sintetizados con fallback
  (pcall, nunca tumban el juego).
- Cartas dibujadas por código (índice de esquina grande, palos por
  formas, figuras con marco, pips clásicos), sin assets externos:
  en Spider (56×78) el índice se lee en la franja visible. La
  baraja SVG cardmeister del original (Unlicense/CC0) no se incluye.
- Una sola fuente de botones raw (BTN A=4 B=5 Y=6 X=7 L1=8 R1=9
  Select=10 Start=11, tabla probada en RG40XX H; rótulos físicos
  H700: B al sur, X/Y intercambiados respecto a Xbox). Cruceta y
  stick con repetición. Sin shaders propios (solo primitivas LÖVE).

## Fallos encontrados en pruebas

- Primera regresión: al repartir fila en Spider saltaba victoria
  falsa. Causa doble: precedencia `and/or` en `checkWin` y
  `isWonKlondike` devolviendo true con foundations vacías (Spider).
  Corregido con rama explícita y exigencia de 4 fundaciones.

## Pruebas

- `tests.lua` (lua local): 68 PASS / 0 FAIL. Adaptados de los tests
  upstream: mazos 52/104 y palos Spider, reglas de colocación,
  repartos Klondike/Spider, robar 1/3, redeals Vegas, ante y +5$,
  mover/voltear/deshacer, victoria, isRun, autoTargets mismo palo
  primero, completar escalera K-A y deshacerla, repartir fila y
  bloqueo con hueco, 7 modos reparten, serialización ida/vuelta
  Klondike y Spider.
- Regresión mando falso (`harness.lua`, LÖVE 11.5/Xvfb local):
  32 PASS / 0 FAIL recorriendo menú, cambio de tapete con L/R,
  estadísticas, Klondike (robar, pista, auto X, deshacer), pausa/
  reanudar, salir a menú, continuar partida guardada, Spider 4
  palos (repartir fila, coger secuencia, cancelar) y cascada de
  victoria forzada. Capturas 640×480 revisadas en `shots/`
  (menú, klondike, spider4, spider-reparto, cascada, estadísticas,
  pausa): legibilidad Spider correcta por índice de esquina.
- Validador autoinstall OK; `port.json` versión 4; porter Smok;
  zip sin menciones internas ajenas al port.

## Paquete

- `putersolitaire-portmaster-v1.zip`: 129.934 bytes,
  MD5 `f01302594ae10c42eb4ba7541b8ff6f6`,
  SHA-256 `ced99a026a4dc960d4f4851f6a557205979ae410f12ff240258e4c47c9936b2a`.
- Portada = menú real; screenshot = partida Klondike real.
- Lanzador patrón Ajedrez de Puter (runtime love_11.5 de
  PortMaster, gamedata resuelto desde el script, log.txt).

## Pendientes honestos

- Instalación/portada, rótulos físicos, audio Knulli y legibilidad
  Spider en la RG40XX H real: por confirmar por Smok.
- ROCKNIX sin probar.
- Sin publicar en canal ni GitHub hasta su veredicto; valorar si va
  junto al Ajedrez de Puter en un repo de juegos de Puter.
