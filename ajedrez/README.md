# Ajedrez de Puter para PortMaster (v1)

Ajedrez libre de Puter con interfaz nativa LÖVE en español para consola
640×480. Motor e IA de Chess de Puter (HeyPuter/everything, MIT)
traducidos a Lua; piezas Cburnett CC BY-SA 3.0.

- Contra la máquina en tres niveles (fácil, medio, difícil) con
  blancas o negras, dos jugadores en la misma consola, o **LAN entre
  dos consolas en la misma Wi-Fi** (crear partida y unirse por
  descubrimiento automático o por IP, con oferta de tablas,
  rendición y revancha cambiando colores).
- **Reloj configurable**: sin reloj, 1+0, 3+0, 3+2, 5+0, 5+3, 10+0,
  10+5 o 15+10, con incremento Fischer. El ajuste se guarda.
- Historial SAN, piezas capturadas, diferencia de material y partida
  que se guarda sola con todo el historial (Continuar partida).
- Al terminar, la partida se exporta en **PGN** a
  `ports/puterchess/partidas/` y se puede reproducir jugada a jugada
  desde «Partidas guardadas».
- Reglas completas: enroque, captura al paso, coronación, jaque mate,
  rey ahogado, triple repetición, regla de los cincuenta y material
  insuficiente.

## LAN paso a paso

1. Las dos consolas en la misma Wi-Fi, con el mismo zip instalado.
2. En una: ajusta tu color y el reloj, y entra en **LAN: crear
   partida**. Verás tu IP y quedará esperando.
3. En la otra: **LAN: unirse**. La partida aparece sola en la lista;
   elige con A. Si no aparece (red con aislamiento), usa
   «Conectar a IP guardada» o «Editar IP» con la IP del anfitrión.
4. El invitado juega con el color contrario y el ritmo del anfitrión.
   En pausa (Start): Y ofrece tablas, X se rinde, A abandona.
   Al acabar, A pide revancha (colores cambiados).

## Controles (rótulos físicos H700)

- Cruceta/stick: mover cursor (en menús, elegir; en reproducción,
  jugada anterior/siguiente)
- **A**: elegir pieza / mover a destino marcado / confirmar
- **B**: cancelar / atrás
- **X**: deshacer (contra la máquina deshace tu jugada y su respuesta;
  en pausa LAN, rendirse)
- **Y**: girar tablero (en pausa LAN, ofrecer tablas)
- **L/R**: cambiar opción en menús
- **Start**: pausa · **Select+Start**: salir

## Instalación

Copia el zip en `ports/autoinstall` y abre PortMaster.

## Créditos y licencias

Motor e IA de Chess de Puter (HeyPuter/everything, MIT) traducidos a
Lua; piezas de Colin M.L. Burnett (Cburnett), CC BY-SA 3.0,
rasterizadas a PNG. Interfaz, LAN, PGN y relojes nuevos de Smok.
Detalle en `puterchess/gamedata/LICENSE.md`.

Port de Smok.


v1.2: menú principal sin solapes (sin descripción superior, controles en pie fijo), 6 temas de tablero (Madera, Verde clásico, Azul, Gris oscuro, Alto contraste, Arena y coral) y 5 estilos de piezas (Clásico, Dorado, Hielo, Carmesí, Sombra; variantes de paleta/sombra sobre Cburnett CC BY-SA 3.0) elegibles con L/R en el menú, con vista previa y ajustes persistentes.
