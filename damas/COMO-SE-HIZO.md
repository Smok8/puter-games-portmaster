# Damas de HeyPuter — cómo se ha hecho (v1, 2026-12-27)

Port nativo LÖVE 11.5 en español 640×480 desde Checkers de HeyPuter
(HeyPuter/everything `src/checkers`, MIT © Puter Technologies Inc.),
con ampliación a damas españolas el mismo día.

## Qué se tradujo y qué es nuevo

- `game/engine.lua`: motor inglés traducido fielmente de
  `src/engine/checkers.js` + `geometry.js` (casillas 1–32, turnos
  completos, captura obligatoria, coronación termina turno, triple
  repetición, regla de 40). Variante española propia sobre el mismo
  tablero abstracto: salen blancas, dama voladora que mueve y captura
  a distancia con aterrizajes a elegir, peón captura solo hacia
  delante, capturadas quedan en el tablero hasta el fin de la jugada
  (no se saltan dos veces ni se atraviesan), ley de la cantidad y
  luego de la calidad (más damas capturadas), coronación termina turno.
  El tablero oficial español va en espejo; en abstracto es isomorfo y
  no cambia las reglas.
- `game/ai.lua`: negamax alfa-beta + quiescencia exacta traducidos de
  `src/engine/ai.js` (niveles profundidad 2/6/8 con ventana). En
  españolas la dama vale 300 en vez de 175 por ser voladora.
  Medido en LuaJIT (VM): difícil apertura inglesa 2,5 s; en H700
  pensará más, pendiente de hardware.
- `game/lan.lua`: patrón del Ajedrez de HeyPuter (descubrimiento UDP
  24245 + IP manual guardada, TCP 24244), jugada = camino PDN atómico
  validado por el motor en ambos lados, relojes sincronizados,
  tablas/rendirse/abandonar/revancha con colores cambiados. El anuncio
  y el START negocian la variante.
- `game/pdn.lua`: exportación PDN traducida (GameType 21 inglesas;
  españolas con etiqueta Variant), partidas en
  `putercheckers/partidas/` y reproducción jugada a jugada.
- `game/main.lua`: interfaz nueva en español, selector de variante,
  temas de tablero/fichas con vista previa, relojes configurables
  (sin reloj a 15+10 con incremento), historial, capturadas,
  deshacer, girar, guardar/continuar por variante
  (`partida-inglesa.txt` / `partida-espanola.txt`), sonidos sintetizados.
- Fichas dibujadas por código; sin assets del original.

## Controles (rótulos físicos H700)

Cruceta/stick cursor, A elegir ficha y destino (destinos en verde;
en saltos múltiples se elige cada aterrizaje), B cancelar/retroceder
un salto, X deshacer, Y girar tablero, Start pausa (en LAN: Y tablas,
X rendirse, A abandonar), Select+Start salir, L/R en menús cambiar.

## Pruebas

- `tests.lua` (lua5.1): 44 PASS — perft publicado 7/49/302/1469/
  7361/36768, reglas inglesas, IA captura, protocolo LAN, PDN, y
  españolas: salen blancas, dama vuela, captura a distancia con
  aterrizajes, peón no captura atrás, cantidad máxima (22x15x8),
  calidad (come la dama), corona termina turno, IA española.
- Harness mando falso LÖVE 11.5: 33 PASS (menú, temas, reloj, IA
  inglesa y española, captura, deshacer, pausa, guardadas).
- LAN localhost dos instancias: inglesas host 10 PASS / guest 9 PASS
  (captura, relojes, tablas, PDN, revancha); españolas 2+3 PASS
  (negociación de variante y jugadas validadas).
- Validador autoinstall OK, `port.json` versión 4.

## Sin probar

Confirmado en RG40XX H/Knulli por Smok (2026-12-27), a falta de la LAN.
descubrimiento UDP en Wi-Fi real (en ajedrez falló y funcionó la IP
manual), ROCKNIX sin probar.
