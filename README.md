# Hitboxes and Reach

<!-- drh:show -->
- Blue: the reach of the weapon you used last. Shown for the Heavy Hammer, Muramasa, scrolls, dragon
  charms, Flame Pulse Runes and Meteor Orbs.
- Blue, traps: the throw, growing while you charge it.
- Green dot: where an attack that moves you would take you. It estimates a dash until you have done it
  once, then uses the distance you really covered. The Light Katana (Kusanagi) and Long Sword use a set
  distance.
- Purple: what an enemy can hit.
  Faint while it is not attacking (all those attacks together, where it faces), brighter on the attack
  in progress.
- Purple rectangles: where standard enemies' arrows and magic will go, from the start of their attack,
  then ahead of the shot while it flies (8 cm on screen, adjustable). Not for minibosses, bosses or traps.
- Yellow: the fart cloud ahead of the Jungle, Cave and Devil Brutes, with its own color and opacity. The
  circle around them stays purple.
- Charge outline: the edge of your reach fills while you charge, in a slightly paler shade of your reach
  color, and gets a little thicker when full.
- Hitboxes: you are green, other players yellow, enemies gray. A player turns red inside a purple reach.
- An enemy inside your reach turns red.
- Minibosses and bosses get a bar that empties until their attack's first hit.

Settings (the game's settings menu, MODS tab): turn each part on or off, pick its color among ten,
and set the opacity of your reach, the enemy reach and the hitboxes. F6 hides or shows everything
(rebind it under CONTROLS). The colors above are the defaults.

Meteor Orb: its normal attack is shown in a darker blue. Heal and speed scrolls turn allies in reach green.

Limits: your reach stops at walls (not Flame Pulse's or Meteor Orb's), enemy reach ignores them (shots in flight
do stop there) and is read from the game's animation data (the server decides real
hits), and spawned creatures are not drawn.
<!-- /drh:show -->
