# Ajedrez de Puter — POC nativa LÖVE para PortMaster: cómo se hizo

Fecha: 2026-12-27. Estado: POC v1 entregada por el privado del bot,
pendiente del veredicto en hardware de Smok (RG40XX H/Knulli).
No publicada en canal ni GitHub.

## Origen y decisión

Smok encontró el Chess de Puter
(https://github.com/HeyPuter/everything/tree/main/src/chess) y pidió
estudiar si se podía portar; eligió la POC nativa en LÖVE.

Es una app web JavaScript/Vite (MIT) con el motor separado de la interfaz:
`src/engine/chess.js` (reglas completas), `src/engine/ai.js` (negamax con
poda alfa-beta, ordenación MVV-LVA, búsqueda de quietud, tablas
posicionales y término de remate contra rey solo; 3 niveles por
profundidad + ventana de aleatoriedad), relojes, PGN y online vía nube de
Puter. Piezas SVG de Colin M.L. Burnett (Cburnett), CC BY-SA 3.0.

Vía descartada: navegador + WestonPack cargando la web (pesada para 1 GB,
dependiente de la nube, interfaz de ratón). Vía elegida: reimplementar la
interfaz nativa en LÖVE reutilizando la lógica del motor traducida a Lua,
offline y con mando entero.

## Qué se tradujo y qué es nuevo

- `game/engine.lua`: traducción fiel de `chess.js` (tablero 0..63, a8=0;
  generación pseudo-legal + filtro de rey atacado; enroque, captura al
  paso, coronación, SAN con desambiguación, FEN, triple repetición con
  clave de posición, regla de los cincuenta, material insuficiente,
  `hasMatingMaterial` para la caída de bandera, perft). Los AND de bits
  de enroque se hacen aritméticos (portable Lua 5.1/LuaJIT, sin depender
  de la librería `bit`).
- `game/ai.lua`: traducción fiel de `ai.js`. Las tablas posicionales se
  extrajeron del JS por script (regex) para no transcribir a mano; en Lua
  van 1..64 (casilla i del tablero = PST[i+1]) y el espejo de negras es
  (7-fila)*8+columna, equivalente a `i XOR 56`. Niveles upstream intactos:
  fácil profundidad 1/ventana 150 sin quietud, medio 2/40 con quietud,
  difícil 3/0 con quietud.
- `game/main.lua` + `conf.lua`: interfaz nueva en español 640×480.
  Tablero 448×448 a la izquierda (casilla 56 px) con coordenadas,
  destinos legales marcados (punto / anillo rojo de captura), última
  jugada resaltada, rey en jaque en rojo; panel lateral con bando,
  reloj, piezas capturadas, diferencia de material, nivel, historial SAN
  (últimas 7 filas) y mensaje de estado. Menú: Continuar partida (si hay
  guardada), Jugar contra la máquina, Dos jugadores (local), Tu color,
  Nivel, Reloj 10 min sí/no, Salir. Coronación con menú de 4 piezas,
  pausa con Start, fin de partida con motivo en español. Sonidos cortos
  sintetizados (clic/mover/capturar/error/fin) con fallback si el audio
  falla: nunca tumban el juego.
- Guardado: `partida.txt` en el directorio de guardado de LÖVE
  (FEN + modo/nivel/color/relojes). Se guarda tras cada jugada; al acabar
  la partida se borra. Limitación honesta: al continuar desde FEN el
  historial SAN y las capturadas empiezan vacíos (el FEN no los trae) y
  la triple repetición cuenta desde la continuación.
- Reloj: 10 minutos por bando, opcional; caída de bandera con la regla
  FIDE 6.9 simplificada del upstream (tablas si el rival no tiene
  material de mate).
- Fuera de la POC: online de Puter, exportación PGN, análisis, LAN
  (posible futuro entre consolas), ritmos de reloj distintos de 10 min.

## Piezas

Los 12 SVG Cburnett se rasterizaron a PNG 112×112 con resvg
(@resvg/resvg-js vía npm; no había cairosvg/rsvg en la VM). Dos SVG
(bQ, bR) fallaron al descargar con 503 de GitHub y se reintentaron.
Atribución MIT + CC BY-SA 3.0 en `game/LICENSE.md`, cabeceras de
engine/ai y README del paquete.

## Controles (una sola fuente: índices raw H700 probados)

A=4, B=5, Y=6, X=7, L1=8, R1=9, Select=10, Start=11, hat y ejes 1/2 con
repetición (0,35 s inicial, 0,14 s repitiendo). Sin mezclar API gamepad.

- Cruceta/stick: cursor (sigue la pantalla si el tablero está girado)
- A: elegir pieza / mover / confirmar · B: cancelar/atrás
- X: deshacer (contra IA, el par completo) · Y: girar tablero
- L/R: cambiar opción en menús · Start: pausa · Select+Start: salir

Rótulos físicos H700 tal cual (B al sur, X/Y intercambiados): el aviso en
pantalla nombra el rótulo que hace la acción.

## Pruebas

### Motor e IA contra tests upstream adaptados (`tests.lua`)

70 PASS / 0 FAIL, ejecutados con Fengari (VM Lua en Node) en local:
perft de las 5 posiciones upstream con valores de referencia
(inicial d4=197281, kiwipete d3=97862, posición 3 d4=43238,
posición 4 d3=9467, posición 5 d3=62379), FEN round-trip y rechazo de
FEN inválidos, SAN (capturas, enroques, desambiguación por columna y
fila, jaque/mate, coronación con jaque), reglas (ilegales, mate del
loco, rey ahogado, captura al paso, coronación a caballo, deshacer) e
IA (evaluación inicial 0, movimiento legal en los 3 niveles, mate en 1
con blancas y negras, captura de dama colgada, no altera la posición,
nil sin movimientos, determinista con rng fijo). Tiempo de IA difícil
tras 1.e4: ~1,5 s en Fengari; en LuaJIT de la consola debería ser menos,
pendiente de medir en hardware.

### Regresión mando falso en Oracle (contenedor contenedor-de-pruebas, LÖVE 11.5, Xvfb 640×480)

Harness (`harness.lua`, solo copia de prueba, no va en el zip) con mando
falso crudo recorriendo: menú y navegación, cambio de nivel con R1,
partida contra IA, elegir peón e2 (destinos marcados), mover e2-e4,
respuesta de la IA (1...Cc6 en difícil), pausa con Start y reanudar con
B, deshacer par con X, girar tablero con Y, guardar posición de
coronación y Continuar partida, cursor hasta a7, menú de coronación,
coronar a torre y volver a la partida. 18 PASS / 0 FAIL, EXIT=0,
capturas revisadas (menú, partida, elegido, tras e4, pausa, girado,
coronación, coronado) en `shots/`.

Fallo intermedio cazado en el harness (no en el juego): la navegación de
menú subía 8 veces y daba la vuelta hasta «Dos jugadores», así que la IA
nunca movía; corregida la navegación del harness.

Esto prueba la lógica y las transiciones de estado; NO prueba la Mali
(sin shaders propios: solo primitivas LÖVE, nada que la Mali rechace),
los rótulos físicos, el audio de Knulli ni ROCKNIX.

## Paquete

`puterchess-portmaster-v1.zip` (203.879 bytes,
MD5 `4baf23ba3247596a6fece4fe9dfe4677`,
SHA-256 `a5b5fc866d7a434f42c2b352a8df72b6626bbbec9c68c4e9ba8afe1f2ca94ea1`):
lanzador `PuterChess.sh` patrón Duck Marines (runtime love_11.5 de
PortMaster, GAMEDIR resuelto desde el script, log.txt, conf propia),
`puterchess/gamedata/` con el juego, portada (captura real tras 1.e4 Cc6
con banda de título) y screenshot, `gameinfo.xml`, README y
`port.json` versión 4 (porter Smok). Validador
`autoinstall-check.py`: OK.

## Pendientes

- Veredicto de Smok en RG40XX H/Knulli: instalación y portada,
  legibilidad, rótulos físicos, audio, tiempo de respuesta de la IA en
  difícil en la Mali/H700, guardado/continuar entre sesiones.
- ROCKNIX sin probar.
- Si va bien: publicar canal + GitHub (colección LÖVE o repo propio, a
  decidir), LAN entre consolas como posible ampliación, PGN si se pide.

## v1 completa (2026-12-27, fuera de POC)

Smok probó la POC («bastante bien») y pidió reloj configurable,
guardar partidas con notación y LAN entre dos consolas: «Mejora y
sacalo de poc ya». Paquete `puterchess-portmaster-v1.1.zip` (no se
reutiliza el nombre del zip POC probado): 228.716 bytes, MD5
`1719dd663065855d256a19027d990fa3`, SHA-256
`899d0b4ca69ba2620468c8a754ce2781a85f9ae492068aa5b2aac4b0af4591e2`,
port.json versión 4, validador autoinstall OK. Entregado por el
privado del bot para su prueba en dos consolas; sin publicar en canal
ni GitHub hasta que confirme la LAN en hardware.

### Qué se añadió

- `game/relojes.lua` (puro, testeable): ritmos como el original
  (sin reloj, 1+0, 3+0, 3+2, 5+0, 5+3, 10+0, 10+5, 15+10),
  incremento Fischer al mover, texto con décimas bajo 10 s.
  Ajustes persistentes en `ajustes.txt` (color, nivel, ritmo, IP
  rival guardada).
- Guardado v2: `partida.txt` guarda FEN + modo/nivel/color/ritmo/
  relojes + lista UCI; al continuar se repiten los UCI desde el
  inicio, así vuelven historial SAN, capturadas y triple repetición
  (la limitación de la POC desaparece). Se lee también el formato
  POC v1. La LAN no se guarda para continuar.
- `game/pgn.lua` (puro): construir/parsear PGN y SAN→UCI validando
  con el motor. Al terminar cualquier partida se exporta a
  `ports/puterchess/partidas/partida-<fecha-hora>.pgn` (cabeceras
  Event/Site/Date/White/Black/Result/TimeControl, movetext SAN) con
  espejo en el guardado de LÖVE; «Partidas guardadas» las lista y
  reproduce jugada a jugada (cruceta izq/der, Y girar, B atrás).
- `game/lan.lua` + integración en main: anfitrión anuncia por
  broadcast UDP 24243 cada segundo con su IP Wi-Fi real (socket UDP
  «conectado», sin resolver hostname: lección Zandronum, nada de
  127.x; los anuncios con IP 127.x se rechazan al descubrir).
  Partida TCP 24242, líneas HELLO/START/MOVE(uci+relojes)/RESIGN/
  DRAW/DRAWACCEPT/DRAWDECLINE/REMATCH/END. Cada lado valida el
  movimiento rival con su motor (ilegal = corte), relojes
  sincronizados en cada MOVE (con incremento ya aplicado), caída de
  bandera con END, desconexión detectada, revancha con colores
  cambiados. Unirse: lista por descubrimiento o IP guardada/editable
  con mando (octetos). En pausa LAN: Y tablas, X rendirse, A
  abandonar. Logs `[puterchess] LAN ...` en log.txt.
- Menú ampliado (10 filas): Continuar, Contra la máquina, Dos
  jugadores, LAN crear, LAN unirse, Partidas guardadas, Tu color,
  Nivel, Reloj, Salir.

### Pruebas v1

- Motor/IA: 70 PASS / 0 FAIL (`tests.lua`, sin cambios).
- Nuevos módulos puros: 49 PASS / 0 FAIL (`tests-v1.lua`): ritmos e
  incremento, texto de reloj, PGN ida y vuelta con mate del pastor,
  SAN→UCI (coronación incluida, ilegal detectada), protocolo LAN
  (anuncio, rechazo 127.x, MOVE/START/END/tablas/revancha, basura).
- Regresión mando falso local (LÖVE 11.5/Xvfb, `harness-v1.lua`):
  35 PASS / 0 FAIL — menú, ciclar reloj y persistencia en ajustes,
  pantallas LAN unirse/editar IP/crear y cancelar, continuar con
  historial 6 y relojes restaurados, Qxf7# mate, PGN exportado a
  partidas/ con cabeceras y movetext, lista y reproducción paso a
  paso, 2 jugadores con incremento +2 medido. Capturas en `shots-v1/`.
  Fallos intermedios del harness (envoltura de lista de 2 filas,
  menú sin reconstruir tras escribir el guardado, reloj corriendo
  durante los pasos) corregidos en el harness; un subtítulo que
  pisaba filas y glifos ←/→ ausentes en la fuente, corregidos en el
  juego.
- LAN dos instancias en localhost (`harness-lan.lua`, host+guest):
  host 9 PASS, guest 8 PASS — conexión, colores, ritmo del
  anfitrión, e4/e5 validados en ambos lados, relojes sincronizados,
  oferta y aceptación de tablas, PGN LAN exportado, revancha con
  colores cambiados en ambos.
- Broadcast de descubrimiento: NO probado de extremo a extremo. La
  VM local bloquea el envío UDP broadcast (refused) y en el Oracle
  el broadcast a sí mismo no se recibe; el patrón es el de
  Zandronum LAN (probado por Smok entre consolas) y queda el
  respaldo por IP manual. Lo confirma Smok con dos consolas en
  su Wi-Fi: si no aparece la partida, IP del anfitrión (se ve en su
  pantalla de espera) y log.txt de ambas.

### Pendientes v1

- Smok: instalar en dos consolas, LAN crear/unirse en su Wi-Fi
  (descubrimiento o IP), partida completa con reloj, tablas/
  rendición/revancha, PGN en puterchess/partidas/, reproducción,
  audio Knulli, rótulos físicos.
- ROCKNIX sin probar. Publicar canal + GitHub solo tras su OK LAN.

## v1.2 (2026-12-27): menú sin solapes + temas

Smok, antes de probar la LAN: el menú principal pisaba la
descripción de controles; pidió quitar la descripción superior para
dar hueco y luego más diseños de tableros y piezas.

- Menú rediseñado 640×480: título compacto en una línea, sin
  descripción superior, 12 filas de 28 px (y=66 a 402 con Continuar;
  11 sin ella) y controles en pie fijo con banda (y=436-480), sin
  solapes. A la derecha, vista previa en vivo del tema de tablero y
  estilo de piezas elegidos (sin coordenadas en miniatura).
- 6 temas de tablero (colores propios): Madera (el de antes), Verde
  clásico, Azul, Gris oscuro, Alto contraste, Arena y coral.
  Afectan a casillas, borde y coordenadas; resaltados intactos.
- 5 estilos de piezas: Clásico, Dorado, Hielo, Carmesí y Sombra.
  Son variantes de paleta/sombra sobre el set Cburnett CC BY-SA 3.0
  (sin set externo nuevo: no se encontró otro set libre verificado
  en el momento y así la licencia queda clara), aplicadas también a
  capturadas y menú de coronación.
- Ajuste en el menú principal: filas «Tablero: …» y «Piezas: …»,
  L/R o A para cambiar, persistentes en ajustes.txt
  (board_theme/piece_style, validados al cargar).
- Pruebas: motor/IA 70 PASS y módulos v1 49 PASS sin cambios;
  regresión mando falso (harness-v12.lua, LÖVE 11.5/Xvfb local)
  23 PASS: menú y filas, ciclar temas hasta contraste y volver,
  persistencia en ajustes, estilos dorado/hielo y vuelta a clásico,
  wrap Salir->primera fila, partida verde+dorado, e4, respuesta IA,
  pausa/reanudar. Capturas revisadas a tamaño real en shots-v12/
  (menú sin solapes, temas, partida). No prueba Mali/rótulos/audio
  Knulli ni la LAN entre consolas: eso sigue pendiente de Smok.
- Paquete puterchess-portmaster-v1.2.zip: 239.278 bytes, MD5
  656eaabbd8dd217bcbf69b738047a8ec, SHA-256
  17befe9755ee1cb724abeda48659b7c843bbc643f1a6d9fee91c07505004296d,
  port.json versión 4, validador autoinstall OK, misma estructura
  que v1.1, portada = menú v1.2 y screenshot = partida verde/dorado.
  Entregado por el privado del bot; sin publicar hasta su prueba
  LAN/hardware.
