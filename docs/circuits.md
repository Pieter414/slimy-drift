# Circuit guide

[![The drone approaches the starting grid on Midnight Bayshore](media/bayshore.png)](#watch-the-circuit-tour)

## Watch the circuit tour

https://github.com/user-attachments/assets/f504748b-eb9c-4618-87f8-3fdf17f4fab8

[Download the full circuit tour (MP4)](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.5.0/Circuit-Tour-v0.5.0.mp4) ·
[Download the twelve-song sampler (M4A)](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.5.0/Soundtrack-v0.5.0.m4a)
· [Player guide](play.md)

**First time on ice?** Start with Tidepool Bay. For a group that likes
bumper fights, try Bali Breakers. It has 17 turns sharper than a right
angle. For the toughest jumps, go straight to the last two circuits in
the tour.

| **1:02 · Aurora Fjord** | **1:08 · Caldera Run** |
| :---: | :---: |
| [![Red lighthouse, fishing village and aurora](media/aurora-fjord-v05.jpg)](media/aurora-fjord-v05.jpg) | [![Raised road around the volcano](media/caldera-run-v05.jpg)](media/caldera-run-v05.jpg) |

- **Aurora Fjord** climbs 238 m over the lap. There are five gaps in
  2.69 km. Line up early on the cliff road so the downhill turn after
  the first landing stays in reach.
- **Caldera Run** packs five jumps into 2.59 km. It has the narrowest
  pavement and biggest elevation range. An 8.2 m stretch can feel
  surprisingly small with a tow truck alongside you.

## Compare the routes

Open **Race rules → Reverse Circuit** for a second version of each
circuit. All 12 have ramps facing the new direction of travel, landing
zones and checkpoints in the new order. A jump warning shows the speed
needed for your current car. Brake before the bend and start building
speed again before the climb.

| **Reverse Circuit** · Sakura Ridge | **Unstable Weather** · Caldera Run |
| :---: | :---: |
| [![The return jump over the cherry blossom road](media/reverse-sakura-v05.jpg)](media/reverse-sakura-v05.jpg) | [![Rain above the lava](media/rain-v05.jpg)](media/rain-v05.jpg) |

| Circuit | Paved width | Gaps | Elevation range | Total climb | Turns | Turns over 90° |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| [Tidepool Bay](../client/world/previews/tide.png) | 11.0 m | 2 | 55 m | 134 m | 19 | 6 |
| [Soda Mesa](../client/world/previews/mesa.png) | 10.4 m | 3 | 51 m | 136 m | 18 | 4 |
| [Moonlight Pines](../client/world/previews/grove.png) | 10.0 m | 3 | 56 m | 160 m | 23 | 9 |
| [Midnight Bayshore](../client/world/previews/neon.png) | 9.1 m | 4 | 72 m | 208 m | 28 | 12 |
| [Sakura Ridge](../client/world/previews/sakura.png) | 8.9 m | 4 | 79 m | 210 m | 29 | 15 |
| [Seine Sprint](../client/world/previews/paris.png) | 8.8 m | 4 | 66 m | 167 m | 27 | 12 |
| [Fuji Frost](../client/world/previews/fuji.png) | 8.5 m | 4 | 97 m | 235 m | 28 | 13 |
| [Bali Breakers](../client/world/previews/bali.png) | 8.7 m | 4 | 72 m | 191 m | 29 | 17 |
| [Monaco Rush](../client/world/previews/monaco.png) | 8.6 m | 4 | 67 m | 195 m | 27 | 11 |
| [Amalfi Dive](../client/world/previews/amalfi.png) | 8.3 m | 4 | 95 m | 212 m | 30 | 14 |
| [Aurora Fjord](../client/world/previews/aurora.png) | 8.5 m | 5 | 101 m | 238 m | 33 | 14 |
| [Caldera Run](../client/world/previews/caldera.png) | 8.2 m | 5 | 117 m | 225 m | 33 | 17 |

The [track generator](../tools/generate_tracks.py) compares each of the
nine later circuits against all three originals. It measures paved width
without the shoulders, elevation without ramp lips and individual corner
arcs before smoothing. It also checks the approach, landing, distance from
checkpoints and clearance between neighboring stretches of road. These
numbers describe the route. Your lap time will depend on the car, how
early you brake and who shoves you off the road.

## Music and scenery

Each circuit has its own original stereo loop. The flyover shows the
song title when music is enabled. Listen to the full tracks below or use
the [composer](../tools/compose.py) to regenerate them.

| Circuit | Song | Listen for |
| --- | --- | --- |
| Tidepool Bay | [Saltwater Spin](../client/audio/tide.ogg) | A steel pan melody above the harbor |
| Soda Mesa | [Cactus Kick](../client/audio/mesa.ogg) | Overdriven guitar in the canyons |
| Moonlight Pines | [Afterglow](../client/audio/grove.ogg) | An airy lead over a night drive |
| Midnight Bayshore | [Bayside Voltage](../client/audio/neon.ogg) | Fast, detuned synths and a plucked backing figure |
| Sakura Ridge | [Petal Rush](../client/audio/sakura.ogg) | Koto-style plucks and rolling festival drums |
| Seine Sprint | [Minuit sur la Seine](../client/audio/paris.ogg) | A swinging accordion and alternating bass |
| Fuji Frost | [Snow Lanterns](../client/audio/fuji.ogg) | A breathy flute and ringing bells |
| Bali Breakers | [Sunlit Bronze](../client/audio/bali.ogg) | Interlocking bronze tones moving left and right |
| Monaco Rush | [Pole Position](../client/audio/monaco.ogg) | Brass stabs and a fast bass line |
| Amalfi Dive | [Limone](../client/audio/amalfi.ogg) | A mandolin playing repeated notes |
| Aurora Fjord | [Northern Lights](../client/audio/aurora.ogg) | A high fiddle melody over a low two-note drone |
| Caldera Run | [Lava Rush](../client/audio/caldera.ogg) | Fuzz guitar and a fast, syncopated riff |

### Visual references

The circuits, buildings, vehicles and music are original. These references
guided the landmarks, silhouettes and atmosphere.

- **Midnight Bayshore** pairs a lit tower with a suspended highway, inspired
  by the [Tokyo skyline](https://wanganmaxi-official.com/wanganmaxi6/en/system/course/c11.html)
  and [bay crossings](https://wanganmaxi-official.com/wanganmaxi6/en/system/course/shinkanjo1.html)
  in Maximum Tune 6.
- **Sakura Ridge** runs under a cableway between banks of cherry blossom,
  inspired by [Mount Yoshino](https://www.japan.travel/en/spot/988/).
- **Seine Sprint** frames the Eiffel Tower between riverbanks and bridges
  like [Pont Alexandre III](https://parisjetaime.com/eng/transport/pont-alexandre-iii-p1875).
- **Fuji Frost** sets a red pagoda against the distant mountain, inspired by
  [Arakurayama Sengen Park](https://www.japan.travel/en/spot/1334/).
- **Bali Breakers** brings [beaches and coastal temples](https://www.indonesia.travel/gb/en/destination/bali-nusa-tenggara/bali)
  to a series of hilltop switchbacks.
- **Monaco Rush** draws on the [harbor and tight changes of direction](https://www.formula1.com/en/latest/article/the-risk-perspective-how-f1-drivers-engineers-and-strategists-tackle-the-monaco-grand-prix.2GImf5MWJqGNRgUx7ZhNh8)
  of the Monaco Grand Prix.
- **Amalfi Dive** takes its palette and hillside houses from
  [Positano on the Amalfi Coast](https://www.italia.it/en/campania/salerno/positano).
