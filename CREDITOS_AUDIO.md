# Créditos de audio — Server Flow 2D

Todos los sonidos y la música del juego son **CC0 (dominio público)**: se pueden usar, modificar y publicar sin pedir permiso ni pagar. CC0 no obliga a dar crédito, pero lo damos igual.

- Licencia CC0 1.0: https://creativecommons.org/publicdomain/zero/1.0/
- Los archivos del juego están en `assets/audio/sfx/` y `assets/audio/music/`. Se convirtieron a `.ogg` (efectos en mono, normalizados al pico de −3 dB; ambientes y música del cuarto con un fundido cruzado en el punto de repetición; música con volumen parejo). El catálogo de ids está en `data/audio/sonidos.json`.
- Revisado el 30-nov-2026: licencia CC0 confirmada en la página de cada fuente.

## Efectos

| Archivo del juego | Original | Autor | Fuente |
|---|---|---|---|
| `sfx/ui_click.ogg` | `click_001.ogg` (Interface Sounds) | Kenney | https://opengameart.org/content/interface-sounds · https://kenney.nl/assets/interface-sounds |
| `sfx/ui_window.ogg` | `open_001.ogg` (Interface Sounds) | Kenney | (mismo paquete) |
| `sfx/ui_confirm.ogg` | `confirmation_001.ogg` (Interface Sounds) | Kenney | (mismo paquete) |
| `sfx/traffic.ogg` | `select_002.ogg` (Interface Sounds) | Kenney | (mismo paquete) |
| `sfx/place.ogg` | `drop_002.ogg` (Interface Sounds) | Kenney | (mismo paquete) |
| `sfx/byte_talk.ogg` | `pepSound3` (Digital SFX Set) | Kenney | https://opengameart.org/content/63-digital-sound-effects-lasers-phasers-space-etc |
| `sfx/upgrade.ogg` | `powerUp1` (Digital SFX Set) | Kenney | (mismo paquete) |
| `sfx/buy.ogg` | `handleCoins.ogg` (RPG Audio) | Kenney | https://opengameart.org/content/50-rpg-sound-effects |
| `sfx/unlock.ogg` | `jingles_PIZZA07.ogg` (Music Jingles) | Kenney | https://opengameart.org/content/85-short-music-jingles |
| `sfx/alarm_ddos.ogg` | Notification Alarm | MKzing | https://freesound.org/s/635031/ |

## Ambientes (en loop)

| Archivo del juego | Original | Autor | Fuente |
|---|---|---|---|
| `sfx/amb_garage.ogg` | Computer Hum Noise | qubodup | https://freesound.org/s/211994/ |
| `sfx/amb_oficina.ogg` | Room Ambience in a huge Skyscraper | florianreichelt | https://freesound.org/s/457567/ |
| `sfx/amb_datacenter.ogg` | Server Room Ambience | SoundDesignForYou | https://freesound.org/s/646682/ |

## Mascotas (al acariciarlas)

| Archivo del juego | Original | Autor | Fuente |
|---|---|---|---|
| `sfx/pet_cat.ogg` | Kitten Mew (`kitten_mew-1.ogg`) | AntumDeluge | https://opengameart.org/content/kitten-mew |
| `sfx/pet_dog.ogg` | Single bark of a dog | exe2be | https://freesound.org/s/535457/ |
| `sfx/pet_chick.ogg` | Baby Chicks Chirp (recortado a 1.2 s) | BOAAY | https://freesound.org/s/519193/ |
| `sfx/pet_pig.ogg` | oink.wav | krzpia | https://freesound.org/s/510974/ |
| `sfx/pet_duck.ogg` | quack | Mari0411 | https://freesound.org/s/791152/ |
| `sfx/pet_penguin.ogg` | Penguin Sounds (`penguin_01.ogg`) | AntumDeluge | https://opengameart.org/content/penguin-sounds |

El conejo y la tortuga no tienen sonido a propósito (plan de audio del equipo).

## Música

| Archivo del juego | Pista | Autor | Fuente |
|---|---|---|---|
| `music/menu.ogg` | Loading screen loop | HaelDB | https://opengameart.org/content/loading-screen-loop |
| `music/room.ogg` | Chill lofi inspired | omfgdude | https://opengameart.org/content/chill-lofi-inspired |
| `music/ddos.ogg` | Hunter-class Lifeform | vitalezzz | https://opengameart.org/content/hunter-class-lifeform |
| `music/victory.ogg` | `jingles_NES00.ogg` (Music Jingles) | Kenney | https://opengameart.org/content/85-short-music-jingles |

## Agregar o cambiar un sonido
1. Usa solo CC0 (si es CC-BY, anota autor, título y enlace aquí y en los créditos del juego; evita CC-BY-NC).
2. Conviértelo a `.ogg` con el nombre de la tabla y reemplaza el archivo en `assets/audio/`.
3. Si es un id nuevo, agrégalo a `data/audio/sonidos.json` (y a `tests/test_audio.gd`).
4. Actualiza esta tabla.
