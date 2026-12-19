# Ice and Fire Community Edition for Horizon — the fire dragon: its egg, bite, growth, breath, hunger, loot, harvest and rider

One dragon, end to end: the **red fire dragon's egg** (the jar's own spawn mechanism),
its flame-gated incubation, the **tamed, owned fire dragon** it hatches, that dragon's
**flight and pursuit**, the **bite** it lands on a player it hunts, its **growth**:
the dragon ages and its attributes grow with it, and the **breath weapon** it aims at
the player it hunts: a cone of fire that burns plants, sets fire to the ground, damages
the living it can see and sets them burning, its **hunger**, its **corpse**: the body
it leaves is harvested stage by stage - its loot tables, the blood a bottle fills, the
heart (and a mature female's egg) at halfway, and the skull that ends it - and the
**rider** it carries: an owned grown dragon is mounted by its player, steered by
their keys, and its rider's strike hurls a **fire charge**.

Ported from **Ice And Fire Community Edition** `2.0-beta.17` (`iceandfire`) by
**IAFEnvoy, xiaowu, uoay** — <https://github.com/IAFEnvoy/IceAndFire-CE>.
Licence **LGPL-3.0**; this port is a derivative under the same licence and its
complete source is published with it. See `LICENSE` and `LICENSE-NOTICE.md`.

This is the **SDK-format package** (mod API 0.2, Horizon build `7ec3f5b`, the campaign
pin): one flat `.hmod` holding the manifest, the Rust crate and the carried content. The `.hnmod` it replaces is kept for reading at
`ports/_shared/evidence/iceandfire/pre-sdk/`.

## What it does

* `iceandfire:dragonegg_red` (the jar's item id) places `iceandfire:dragon_egg`.
* The egg **incubates only in a flame** — fire, soul fire, lava, magma block, campfire —
  for the jar's `eggBornTime` of **7,200 ticks** (6 minutes), one `age` step per 100
  ticks of flame; leaving the flame pauses it (it never cools).
* At its last age the egg becomes air and hatches one **`iceandfire:fire_dragon`**,
  tamed, owned by the **nearest player** (upstream's own promise: "The dragon will bond
  with the closest player") and homed where it hatched.
* A **wild** dragon (one `/summon`ed with no taming tags) looks for a player within its
  jar-configured `FOLLOW_RANGE` of 128 blocks, **flies at them** at the jar's flight
  speed, holds at the 2-block tackle reach — and **bites**: inside its inflated box it
  starts the jar's 35-tick bite animation and lands one hit for `ATTACK_DAMAGE` (1.0 at
  age 0) on the animation's 16th tick, once per bite.
* A **tamed** dragon does not hunt players and never bites; it hovers (**+0.08
  blocks/tick**, the jar's hover lift) and flies back when it strays more than 40 blocks
  from its home.
* A killed dragon is removed (before this it stayed in the world at 0 health).
* The dragon **ages**: `AgeTicks` accrues every tick, and each 24,000-tick day runs the
  jar's attribute refresh (health, attack damage, movement speed, follow range - 20/1/0.15
  at birth, 404/15/0.35 at 100 days) and saves the age back. Its bite takes the grown
  `ATTACK_DAMAGE`: 8 at 50 days where a newborn bites 1.
* The dragon **draws its own carried Tabula model and skin** (104 boxes, `red_1.png`)
  through a code-defined entity renderer, at the jar's age-0 render scale.
* A dragon with a target **breathes fire**: the breath fills to the jar's progress 40
  over 40 ticks and its length is capped by the age (`age in days × 2` ticks, so a
  newborn's is 0); full progress burns a 3×3×3 area around the target: leaves, flowers,
  crops and snow become air, and fire is placed above solid ground on the jar's coin
  flip. The area radius grows with the dragon's stage (`IafDragonDestructionManager`).
* The breath also **hurts and ignites**: every living entity inside the area's damage
  radius that the dragon can see (and that is not the dragon or its owner) takes
  `stage × 2` damage (`attackDamageFire`) and burns for `5 + stage×5` seconds - 6.0 and
  20 s at 50 days. A player behind a wall is spared (`hasLineOfSight`), and a newborn
  dragon's breath never reaches the world.
* The dragon has **hunger** (0..100): a hatched dragon starts at the jar's 50, and it
  loses one point every 3,000 ticks, saved back as it falls.
* A dead dragon leaves a **corpse** that is harvested by hand, stage by stage: an empty-hand
  click rolls its carried loot table (the female or male table, the skeleton one from half its
  death stages), applies the jar's age-scaled counts - an egg from an immature dragon
  becomes scales - and drops one item; a **glass bottle** before half the stages fills a
  `fire_dragon_blood`; the **halfway** click gives the `fire_dragon_heart` and, for a mature
  female, an egg; the **last** click gives the `dragon_skull_fire` and discards the body. It
  drops nothing on death itself.
* The **sounds** the jar plays around those stages are played: the egg's hatch and fire
  extinguish, and the harvest's skeleton rattle (bone) or armour rustle (anything else).
  The `egg_hatch` sound event and its ogg are carried.
* A grown dragon **carries its owner as a rider**: an empty-hand click on an owned dragon
  of stage 3 or more mounts the player (`RootVehicle` names it), and the rider's keys
  steer it - forward and back in the rider's yaw at the jar's flight speed (halved
  astern), strafe at 0.4, jump to climb - while a sneak gets off. The jar has no saddle
  item; a non-empty hand is not a mount. A riderless dragon does not move horizontally.
* A rider's **strike hurls a fire charge**: attacking while mounted on a grown dragon
  starts the jar's 20-tick fire-charge animation, and at its 20th tick a fireball
  leaves the dragon ahead of its eye along the rider's look, with the jar's gaussian
  spread. Its impact deals `attackDamageFire × stage` (6.0 at 50 days) to the cow it
  hits and is spent; a riderless strike hurls none. The jar's charge is its own
  `Fireball` subclass; the pin declares no mod projectile type, so the body is the
  fireball family, owned by the dragon (see `notes.md`).

## What it does not do

The other 21 entity types, the ice and lightning eggs and their frozen-egg block,
dragon roosts and their worldgen, the charge's block-area destruction, the other
sounds (the dragon's ambient/hurt/breath voices), the other 11 egg
colours, the scale/armour/weapon families and the bestiary are **not** in this port.
The skull is a plain item: its placeable trophy needs the jar's skull entity, which the
port does not carry, and the skull's stage/age component is not carried either. `notes.md`
lists every gap with the reason each is out, and `FINDINGS.md` records what the jar contains.

The drawn model does not grow with the age yet (the renderer is client-side; the age is
server data), and the hitbox stays its template's. The dragon's AI is the port's own — the template's tick is cancelled in
`entity_tick_pre` — because a mob type's Part (`register_goals`/`register_behaviors`) ticks
inside the mob but its context has no position or velocity write, and the one per-entity
Part hook with a write host is for mod *general* entity types, which are not mobs and have
no renderer yet (`notes.md`, gap 2).

## Building and installing

```sh
cargo horizon-mod build          # target/horizon-mod/iceandfire.hmod
cargo horizon-mod check iceandfire.hmod
cargo horizon-mod fits  iceandfire.hmod --build 7ec3f5b
```

The launcher installs a `.hmod` (content and code in one file) with `horizon-launcher
native-build . --trust-native-code`; there is no separate content package to install any
more, and no `.hnmod`.

## Checking it

The campaign runs the ladder and the in-game leg hosted (`Tier G primary`) on
`test/github-actions-<mod>` through `ports/tools/gh-slice.sh`: fmt, 82 unit tests
(clippy `-D warnings`), the native build, `tools/e2e.sh` under Xvfb/lavapipe and the
inverted `SELFTEST=1` leg. Local runs are a fallback only.

`tools/e2e.sh` runs the in-game legs (The End arena, offscreen): the bite and its tamed
control, the egg item and block, the flame differential, the 7,200-tick hatch, the loot
table, the dragon's own model, the grown dragon's bite and the breath (a grown dragon
places fire and burns leaves where a newborn changes nothing; its breath deals 6.0 and
ignites a seen player, while a walled one takes neither; a dragon's hunger falls only
at its 3,000th tick; a 50-day corpse walks its harvest stages - tables, heart, skull - and
a 75-day female's bottle clicks fill blood before her heart click drops an egg; a 50-day
owned dragon is mounted by an empty-hand click, moves under the rider's forward key and
dismounts on a sneak, while a saddle in hand does not mount it and a riderless one does
not move horizontally), with a
`SELFTEST=1` and a `CONTROL_ONLY=1` leg that must fail. `VALIDATION.md` holds the counts and the evidence
paths.
