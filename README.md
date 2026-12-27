# 🎲 Juegos de HeyPuter para PortMaster

Dos clásicos libres de [HeyPuter/everything](https://github.com/HeyPuter/everything)
(MIT), rehechos nativos en LÖVE para consolas PortMaster: interfaz
nueva en español a 640×480, todo con mando, offline, sin cuentas ni
nube. La lógica de cada juego está traducida a Lua desde el original
y validada contra sus tests.

| ♟️ Ajedrez de HeyPuter v1.2 |  |  |
|---|---|---|
| [![Portada ajedrez](screenshots/ajedrez-portada.png)](screenshots/ajedrez-portada.png) | [![Partida ajedrez](screenshots/ajedrez-partida.png)](screenshots/ajedrez-partida.png) | [![Menú ajedrez](screenshots/ajedrez-menu.png)](screenshots/ajedrez-menu.png) |
| 🃏 Solitario de HeyPuter v1 |  |  |
| [![Portada solitario](screenshots/solitario-portada.png)](screenshots/solitario-portada.png) | [![Klondike](screenshots/solitario-klondike.png)](screenshots/solitario-klondike.png) | [![Spider](screenshots/solitario-spider.png)](screenshots/solitario-spider.png) |

Capturas reales de los ports en ejecución.

## ♟️ Ajedrez de HeyPuter v1.2

Contra la máquina en tres niveles (fácil, medio y difícil), dos
jugadores en la misma consola o **LAN entre dos consolas** en la
misma Wi-Fi (descubrimiento automático o por IP, tablas, rendición y
revancha). Reloj configurable con incremento —sin reloj, 1+0 a
15+10—, historial en notación, piezas capturadas, guardado
automático, exportación PGN a `puterchess/partidas/`, reproducción de
partidas guardadas, 6 temas de tablero y 5 estilos de piezas.

- 📥 Descarga directa: [puterchess-portmaster-v1.2.zip](https://github.com/Smok8/puter-games-portmaster/releases/download/ajedrez-v1.2/puterchess-portmaster-v1.2.zip)
  (MD5 `656eaabbd8dd217bcbf69b738047a8ec`)
- Código y documentación: [`ajedrez/`](ajedrez/) ·
  [cómo se hizo](ajedrez/COMO-SE-HIZO.md)
- Original: https://github.com/HeyPuter/everything/tree/main/src/chess

Controles: cruceta/stick cursor · **A** elegir y mover · **B**
cancelar · **X** deshacer · **Y** girar tablero · **L/R** opción en
menús · **Start** pausa · **Select+Start** salir.

## 🃏 Solitario de HeyPuter v1

Siete modos: Klondike robando 1 —el de toda la vida— y robando 3,
puntuación Vegas con banca persistente y Spider de 1, 2 y 4 palos.
Destinos válidos marcados, movimiento automático, pista, deshacer,
continuar partida, estadísticas por modo, cascada de victoria y
tapete y dorso elegibles.

- 📥 Descarga directa: [putersolitaire-portmaster-v1.zip](https://github.com/Smok8/puter-games-portmaster/releases/download/solitario-v1/putersolitaire-portmaster-v1.zip)
  (MD5 `f01302594ae10c42eb4ba7541b8ff6f6`)
- Código y documentación: [`solitario/`](solitario/) ·
  [cómo se juega](solitario/COMO-SE-JUEGA.md) ·
  [cómo se hizo](solitario/COMO-SE-HIZO.md)
- Original: https://github.com/HeyPuter/everything/tree/main/src/solitaire

Controles: cruceta/stick cursor · **A** coger y soltar (sobre el
mazo, robar o repartir) · **B** cancelar/deshacer · **X** automático
· **Y** pista · **L/R** tapete y dorso · **Start** pausa ·
**Select+Start** salir guardando.

## 📦 Instalación

Copia el zip del juego en `ports/autoinstall` y abre PortMaster para
que lo instale. Listos para jugar, sin datos externos. Confirmados
en RG40XX H con Knulli; ROCKNIX sin probar todavía.

## 📜 Licencias

Código de HeyPuter/everything bajo MIT, traducido a Lua; piezas de
ajedrez Cburnett CC BY-SA 3.0; cartas del solitario dibujadas por
código. Interfaces nuevas de Smok.
