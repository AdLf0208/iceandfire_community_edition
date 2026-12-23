#!/usr/bin/env bash
# In-game check for the Ice and Fire fire dragon: the egg chain and the bite.
#
# **The game must be a launcher-built one** (`ports/tools/gh-slice.sh prepare (hosted) iceandfire`),
# because this is a native package: the code is compiled into the client and no `--dev-mod`
# leg loads it. `GAME=` names that binary (every variable comes from
# `eval "$(ports/tools/hosted workflow env (gh-slice.sh) iceandfire)"`).
#
# The End, in the void at x=200 (away from the central island, its dragon egg and the
# ambient item entities a generated level grows), on a stone floor at y=100.
#
# Legs:
#  A  the dragon BITES a player it hunts: a wild `iceandfire:fire_dragon` six blocks away
#     closes to its hold distance, and the first health change is exactly -1.0 (the jar's
#     `ATTACK_DAMAGE` 1 at age 0, `IafDragonLogic.updateDragonAttack`), every later step 1.0
#     too, and at least two hits land inside 35-tick bites;
#  B  the TAMED control: a dragon carrying `{iceandfire:Tamed:1b}` three blocks away keeps the
#     player's health unchanged over the same window — upstream's player target goal is
#     wild-only (`DragonAITargetNonTamedGoal.canUse`);
#  T  the ICE dragon, the second kind: a wild `iceandfire:ice_dragon` closes on the player
#     and its first health change is exactly -1.0, a tamed one at 3 blocks leaves the player
#     alone, and its own carried model and blue skin draw (a screenshot differential, the
#     changed-pixel count only: the skin is blue);
#  C  the carried content: the egg item is given and read back, an unknown id is refused, the
#     item places `iceandfire:dragon_egg[age=0]` and `ctl block` reads the age back;
#  D  the flame differential: an egg on stone keeps `age=0` over the window in which an egg on
#     magma reaches `age>=2` (`DragonEggEntity.updateEggCondition`);
#  E  the hatch: the magma egg reaches its last age and becomes one `iceandfire:fire_dragon`,
#     7,200 ticks of flame after placement, with `Tamed 1b`, an `Owner` and 20.0 health;
#  F  the egg block's own loot table drops the egg item when mined by hand;
#  R  every egg colour: each `dragonegg_<colour>` gives one, places the one egg
#     block and reads an age back, and an unregistered colour is refused
#     (`IafItems.DRAGONEGG_*`, one item per `IafDragonColors` colour);
#  G  the dragon's OWN MODEL draws: a screenshot before and after summoning one
#     in front of a fixed camera, and the red pixels of the carried skin counted
#     (the dragon's own model replaces the wandering trader's; `shot_stats.py`);
#  H  the dragon GROWS: at 50 days its ATTACK_DAMAGE attribute (8) is what its
#     bite takes, against the age-0 dragon's 1.0 in leg A;
#  I  the age lives in `AgeTicks`: a dragon summoned at 23995 reads 24000 back
#     after the day boundary refreshes and saves it;
#  J  the BREATH weapon: at 50 days the dragon's breath turns the ring around its
#     target into fire and burns the leaves there to air, while a newborn dragon at
#     the same distance changes nothing (its cap is 0 ticks: `IafDragonLogic.java:284`);
#  K  the breath's ENTITY half: at 50 days it deals 6.0 damage and ignites a player it
#     can see, a player behind a wall takes neither (`hasLineOfSight`), and a newborn
#     dragon does neither; the ICE dragon's half deals its 7.5 (stage x attackDamageIce
#     2.5) and leaves its seen target unburnt (`IafDragonDestructionManager.java:86-103`);
#  U  the ice breath FREEZES: the ring's water becomes ice under a 50-day ice dragon,
#     while the same ring under a 50-day fire dragon keeps its water and gains fire
#     (`transformBlockIce` vs `transformBlockFire`; the ice transform keeps fire);
#  V  the FROZEN FAMILY: every frozen block and dragon ice gives and places; a
#     ground row (stone, dirt, grass, gravel, sand, oak log) under a 50-day ice
#     dragon's breath becomes its frozen block (sand -> frozen gravel, logs ->
#     frozen splinters) and at least one dragon_ice_spikes is capped above it,
#     while the fire dragon's breath leaves the same row vanilla; a placed
#     frozen_stone drops itself;
#  L  HUNGER: a dragon summoned at 2 still reads 2 at ~2800 ticks and 1 after the
#     3000th (`hungerTickRate`), and one summoned at 0 stays 0 (the 0..100 clamp);
#  M  the corpse's HARVEST stages: a 50-day body is kept after death and ten
#     harvest clicks walk its branches - four female-table rolls, the heart, four
#     skeleton-table rolls, then the skull, which discards the body
#     (`DragonBaseEntity.java:623-628,1291-1317`); a newborn corpse (last stage 0)
#     is removed at once;
#  Mi the ice dragon's HARVEST: the same ten stages on an ice corpse give the ice
#     family (blue scales / ice flesh, the ice heart, dragonbone, the ice skull
#     that discards it), a mature ice female's halfway click drops its egg, the
#     placed ice skull trophy reads back its stage and age and returns the item
#     when hit, and a newborn ice corpse is removed at once;
#  N  the BOTTLE and the EGG: six bottle clicks fill six `fire_dragon_blood`, the
#     halfway empty-hand click drops the heart and a mature female's egg, and a
#     bottle past half the stages fills nothing (`:1297-1312`);
#  O  the RIDER: an owned 50-day dragon is mounted only by an empty-hand click
#     (a saddle in hand is not a mount: the jar has none), the rider's forward key
#     moves it, and a sneak dismounts (`:1197-1207`, `travel:2080-2168`); a
#     riderless dragon does not move horizontally. The saved `RootVehicle` tree
#     is printed as a diagnostic: `data get` does not expose it at this pin.
#  P  the rider's FIRE CHARGE: a strike while mounted starts the jar's 20-tick
#     fuse, and the charge (a fireball owned by the dragon) leaves along the
#     rider's look at the 20th tick, read back from its Motion; its impact deals
#     `attackDamageFire * stage` = 6.0 to the cow it hits and spends it; a
#     riderless strike starts none (`FireDragonEntity.riderShootFire:155-176`,
#     `DragonBaseEntity.travel:2376-2380`, `DragonChargeEntity.onHit`);
#  Q  the charge's AREA: a mounted rider fires a charge at a stone platform and
#     the box around it is read: stone falls, fire appears above it and the
#     bedrock in the platform stays (blast resistance), while the same strike
#     with no rider starts no charge and changes nothing
#     (`IafDragonDestructionManager.destroyAreaCharge:107-153`);
#  Pi the ICE rider's charge: a mounted 50-day ice dragon's charge takes
#     `attackDamageIce * stage` = 7.5 from its target (on the jar's 15th
#     animation tick, not the fire dragon's 20th), and on a water basin its
#     area runs the ice transform (water -> ice) where the fire charge keeps
#     the water and sets fire (`IceDragonEntity.riderShootFire:206-235`,
#     `IceDragonChargeEntity.getDamage`,
#     `IafDragonDestructionManager.attackBlock:196-227`);
#  S  the SKULL trophy and its stage component: a 50-day corpse one stage
#     short of its skull harvest gives the skull item, placing it on a wall
#     spawns one `iceandfire:dragon_skull` reading back the harvest's stage and
#     age, breaking it returns the item, and a plain wall lists none
#     (`DragonBaseEntity.java:1304-1306`, `DragonSkullItem.useOn`,
#     `DragonSkullEntity.hurtServer`).
#
# The game runs `--offscreen` (rendered without a window): legs G and T need frames,
# and the hosted runner draws them under Xvfb/lavapipe.
#
# SELFTEST=1 inverts G, B, T, H, J, K, L, M, Mi, N, O, P, Pi, Q, R, S, U and V: each inverted
# assertion must FAIL, the run continues past each one so all of them are exercised, and
# the last line fails the run as a whole (its EXIT:1 is the proof they can fail).
#
# CONTROL_ONLY=1 with GAME=<a game WITHOUT the package> is the control leg: the ids must be
# unknown there and the run must FAIL. It is the only difference between the two games.
#
# Every reply is parsed JSON; a `PASS:` line alone is not evidence, the cleanup trap prints
# the `EXIT:<status>` the log ends with.
set -Eeuo pipefail
export LC_ALL=C
[ -z "${IF_DEBUG:-}" ] || set -x

CLONE=${CLONE:-$(cd "$(dirname "$0")/../../.." && pwd)}
# The port root is the parent of this tools/ dir in both layouts: the campaign's
# ports/<mod>/tools/ and the hosted branch, whose root IS the port. Deriving it
# from CLONE broke hosted (the branch is not the campaign tree).
PORT=$(cd "$(dirname "$0")/.." && pwd)
CTL=${CTL:-}
GAME=${GAME:-}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-/tmp/opencode/iceandfire-e2e.sock}
KEEP=${KEEP:-0}
SELFTEST=${SELFTEST:-0}
CONTROL_ONLY=${CONTROL_ONLY:-0}
WORLD=IceAndFireE2E
HMOD=${HMOD:-$PORT/iceandfire.hmod}

EGG_ITEM=iceandfire:dragonegg_red
EGG_BLOCK=iceandfire:dragon_egg
DRAGON=iceandfire:fire_dragon
ICE=iceandfire:ice_dragon
SKULL=iceandfire:dragon_skull
ICE_SKULL=iceandfire:dragon_skull_ice

# The End void: a stone floor at y=100, the arena at 200.
X0=200
FLOOR=100
EGG_Z=2          # the incubating egg (magma under it)
STONE_Z=4        # an egg on stone: the differential
LOOT_Z=6         # a third egg, mined for its drop

guard() { echo "EXIT:1"; exit 1; }
command -v jq >/dev/null || { echo "missing jq (every assertion parses a ctl reply)" >&2; guard; }
[ -n "$CTL" ] || { echo "CTL= is required (eval \"\$(ports/tools/hosted workflow env (gh-slice.sh) iceandfire)\")" >&2; guard; }
[ -n "$GAME" ] || {
    echo "GAME= is required: this package is native, so the game must be launcher-built" >&2
    echo "  ports/tools/gh-slice.sh prepare (hosted) iceandfire" >&2
    echo "  eval \"\$(ports/tools/hosted workflow env (gh-slice.sh) iceandfire)\" && tools/e2e.sh" >&2
    guard
}
[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; guard; }
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; guard; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; guard; }

SCRATCH=$(mktemp -d /tmp/opencode/iceandfire-home.XXXXXX)
SHOTS=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOTS"
export HORIZON_HOME=$SCRATCH/game
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
export HORIZON_NO_AUDIO=1
export HORIZON_LAUNCHER_NO_SELF_UPDATE=1
mkdir -p "$(dirname "$SOCK")" "$XDG_CONFIG_HOME"
rm -f "$SOCK"

ctl() { "$CTL" --socket "$SOCK" "$@"; }
fail() { echo "FAIL: $*" >&2; ctl logs --lines 60 >&2 || true; exit 1; }
on_error() { echo "FAIL: line $1: '$2' exited $?" >&2; ctl logs --lines 40 >&2 || true; }
trap 'on_error "$LINENO" "$BASH_COMMAND"' ERR

cleanup() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    if [ "$KEEP" = 1 ]; then
        echo "kept scratch: $SCRATCH" >&2
    else
        rm -rf "$SCRATCH" 2>/dev/null || true
    fi
    # A failed run's verdict must be readable from the tail (check-e2e-logs.py
    # reads the last lines): the FAIL line and then the exit status.
    [ "$status" = 0 ] || echo "FAIL: the run exited $status"
    # Last line of every run: `check-e2e-logs.py` reads it as the verdict.
    echo "EXIT:$status"
}
trap cleanup EXIT

launch() { # launch BINARY [WORLD]
    local game=$1 world=${2:-$WORLD}
    rm -f "$SOCK"
    cd "$SCRATCH"
    "$CTL" --socket "$SOCK" launch \
        --game "$game" --world "$world" --seed 20261105 --creative --offscreen --wait \
        --resources "$RES" >/dev/null
    ctl wait-ready 180 >/dev/null
    ctl wait 40
}

health() { ctl effects | jq -r '.health'; }
block_of() { ctl block "$1" "$2" "$3" | jq -r '.block // .name // empty'; }
block_state() { ctl block "$1" "$2" "$3" | jq -r '.state // empty'; }
age_of() { block_state "$1" "$2" "$3" | sed -n 's/.*age=\([0-9][0-9]*\).*/\1/p'; }

# Dragon health by type filter; `ctl entities` reports mobs as `kind: "mob"` with `.type`.
# Every helper takes an optional entity type (default: the fire dragon), so a leg can
# read the ice dragon with the same code.
dragon_health() {
    local type=${1:-$DRAGON}
    ctl entities 32 "$type" \
        | jq -r --arg d "$type" '[.entities[] | select(.type == $d)][0].health // "none"'
}
dragon_count() {
    local type=${1:-$DRAGON}
    ctl entities 48 "$type" | jq -r --arg d "$type" '[.entities[] | select(.type == $d)] | length'
}
# Remove every dragon of one type, corpse included: a grown dragon's body is kept for
# harvesting (upstream's model-dead corpse), so its death stage is moved past
# the last one *while it is alive* (a dead body's compound does not keep a
# merged tag at this pin) and the kill then hands it to the game's death tick,
# which removes it.
kill_dragons() {
    local type=${1:-$DRAGON}
    ctl command "execute as @e[type=$type] run data merge entity @s {DeathStage:2147483647}" >/dev/null 2>&1 || true
    ctl command "kill @e[type=$type]" >/dev/null
    ctl wait 30 >/dev/null
}
# The nearest dragon's entity id, for `ctl interact-entity`.
dragon_id() {
    local type=${1:-$DRAGON}
    ctl entities 32 "$type" | jq -r --arg d "$type" '[.entities[] | select(.type == $d)][0].id // empty'
}
# The skull trophy's count and nearest id.
skull_count() {
    local type=${1:-$SKULL}
    ctl entities 48 "$type" | jq -r --arg d "$type" '[.entities[] | select(.type == $d)] | length'
}
skull_id() {
    local type=${1:-$SKULL}
    ctl entities 32 "$type" | jq -r --arg d "$type" '[.entities[] | select(.type == $d)][0].id // empty'
}
# The nearest item entity's stack: "<id> <count>", or `none`.
item_drop() {
    ctl entities 8 minecraft:item | jq -r '(.entities[0].item // {}) | if .item then "\(.item) \(.count)" else "none" end'
}
# Every item entity's id near the player, one per line, sorted: a stage may drop
# two items (the heart and a mature female's egg).
item_drops() {
    ctl entities 8 minecraft:item \
        | jq -r '[.entities[] | select(.item != null) | .item.item] | sort | .[]'
}
# Every item id in the player's inventory with its total count ("id count"),
# sorted: the `counts` map of `ctl inventory` (hotbar+main+armor+offhand+carried).
inventory_totals() {
    ctl inventory | jq -r '.counts | to_entries[] | "\(.key) \(.value)"' | sort
}
# What rose in the player's inventory since a BEFORE snapshot: "id delta"
# lines, one per id. The harvest drops spawn at the corpse ~1.4 blocks from
# the player and are picked up before the client's item list can show them
# (measured: a failed read's dump had the dropped dragonbone in the hotbar),
# so the inventory is the reliable read and the item entity the fast one.
inventory_delta() { # inventory_delta BEFORE
    local before=$1 after
    after=$(inventory_totals)
    awk 'NR==FNR { old[$1]=$2; next } { if ($2 > (old[$1]+0)) print $1, $2-(old[$1]+0) }' \
        <(printf '%s\n' "$before") <(printf '%s\n' "$after")
}
# One harvest's drop, retried: the item entity reaches the client a tick or two
# after the click, so a single read can race it; BEFORE is the inventory
# snapshot taken right before the click, so a drop the player swallowed is
# found too. Sets DROP_ID / DROP_COUNT. READ_ATTEMPTS (default 15) tunes the
# patience; READ_VERBOSE=1 echoes every read.
read_drop() { # read_drop [BEFORE]
    local i reply before=${1:-} new
    for i in $(seq 1 "${READ_ATTEMPTS:-15}"); do
        reply=$(item_drop)
        case "$reply" in
            none)
                # The inventory delta runs even with an empty BEFORE: an empty
                # inventory is a real snapshot (the first harvest starts with
                # one), and skipping it made a picked-up drop invisible.
                new=$(inventory_delta "$before" | head -1)
                if [ -n "$new" ]; then
                    [ "${READ_VERBOSE:-0}" = 1 ] && echo "    [read $i] inventory: $new" >&2
                    DROP_ID=${new%% *}
                    DROP_COUNT=${new##* }
                    return 0
                fi
                [ "${READ_VERBOSE:-0}" = 1 ] && echo "    [read $i] none" >&2
                ctl wait 2 >/dev/null ;;
            *)
                [ "${READ_VERBOSE:-0}" = 1 ] && echo "    [read $i] $reply" >&2
                DROP_ID=${reply%% *}
                DROP_COUNT=${reply##* }
                return 0
                ;;
        esac
    done
    return 1
}

# The newest `data get` reply for the nearest dragon, from the game log: a chat
# reply is not synchronous with its command, and a whole-compound reply is too
# long to read back from chat reliably (measured), while the log keeps it on one
# line. With a PATH it waits for a short value; without, for the whole compound.
data_reply() { # data_reply [PATH]
    local path=${1:-} reply="" i
    for i in $(seq 1 12); do
        ctl command "data get entity @e[type=$DRAGON,limit=1,sort=nearest]${path:+ $path}" >/dev/null 2>&1 || true
        ctl wait 3 >/dev/null
        reply=$(ctl logs --lines 200 | sed -n 's/.*\[CHAT\] Fire Dragon has the following entity data: //p' | tail -1)
        if [ -n "$path" ]; then
            case "$reply" in "" | *'{'*) ;; *) break ;; esac
        else
            case "$reply" in *'attributes:'*) break ;; esac
        fi
    done
    printf '%s\n' "$reply"
}

# The nearest dragon's whole saved compound, as the game prints it: the hatch's
# Tamed and Owner tags ride there.
dragon_nbt() { data_reply; }

# One short data-get path's value (e.g. AgeTicks).
data_value() { data_reply "$1"; }

# The player's own data-get value (the dragon helper above is filtered by type).
self_data() { # self_data PATH -> the @s value, "" when the game has no such path
    local path=$1 reply="" i
    for i in $(seq 1 12); do
        ctl command "data get entity @s $path" >/dev/null 2>&1 || true
        ctl wait 2 >/dev/null
        reply=$(ctl logs --lines 200 | grep ' has the following entity data: ' \
            | grep -v 'Fire Dragon has' \
            | sed -n 's/.* has the following entity data: //p' | tail -1)
        case "$reply" in "" | *'{'*) ;; *) break ;; esac
    done
    printf '%s\n' "$reply"
}

# The nearest dragon's position ("x,y,z"), for the rider leg.
dragon_pos() {
    ctl entities 32 "$DRAGON" | jq -r --arg d "$DRAGON" '[.entities[] | select(.type == $d)][0].pos // empty | @csv'
}

# The player's own UUID in vanilla's four-int NBT form ("[I; a, b, c, d]").
player_uuid() { self_data UUID; }

# The dragon under the player's RootVehicle ("iceandfire:fire_dragon"), or nothing
# when the player rides nothing. A marker chat line before each query keeps an older
# reply from answering for a missing path (measured: the player's UUID line answered
# an empty RootVehicle read). A missing short path falls back to the whole wrapper,
# printed for the log.
root_vehicle() {
    local marker reply full
    marker="IAF-RV-$RANDOM$RANDOM"
    ctl command "say $marker" >/dev/null 2>&1 || true
    ctl command "data get entity @s RootVehicle.Entity.id" >/dev/null 2>&1 || true
    ctl wait 3 >/dev/null
    reply=$(ctl logs --lines 300 | sed -n "/$marker/,\$p" \
        | grep ' has the following entity data: ' \
        | sed -n 's/.* has the following entity data: //p' | tail -1) || true
    if [ -z "$reply" ]; then
        marker="IAF-RV-$RANDOM$RANDOM"
        ctl command "say $marker" >/dev/null 2>&1 || true
        ctl command "data get entity @s RootVehicle" >/dev/null 2>&1 || true
        ctl wait 3 >/dev/null
        full=$(ctl logs --lines 300 | sed -n "/$marker/,\$p" \
            | grep ' has the following entity data: ' \
            | sed -n 's/.* has the following entity data: //p' | tail -1) || true
        echo "  RootVehicle: '${full:0:200}'" >&2
        case "$full" in
            *iceandfire:fire_dragon*) reply='iceandfire:fire_dragon' ;;
        esac
    fi
    echo "  RootVehicle.Entity.id: '$reply'" >&2
    case "$reply" in
        *iceandfire:fire_dragon*) printf 'iceandfire:fire_dragon' ;;
        *) printf '' ;;
    esac
}

# The horizontal distance between two `ctl entities` positions ("x,y,z").
horizontal_distance() {
    awk -F, -v a="$1" -v b="$2" 'BEGIN {
        split(a, p, ","); split(b, q, ",");
        printf "%.2f", sqrt((p[1] - q[1]) ^ 2 + (p[3] - q[3]) ^ 2)
    }'
}

# The nearest mob of a type and one mob's health by id (`ctl entities`
# reports mobs with their health).
mob_id() { # mob_id TYPE
    ctl entities 16 "$1" | jq -r '.entities[0].id // empty'
}
mob_health_by() { # mob_health_by TYPE ID
    ctl entities 32 "$1" \
        | jq -r --argjson id "$2" '[.entities[] | select(.id == $id)][0].health // "none"'
}
cow_id() { mob_id minecraft:cow; }
cow_health_by() { mob_health_by minecraft:cow "$1"; }

# Whether any entity matches a selector, from `execute if entity`'s feedback
# (the chat reply is read after a marker, as the data helpers do).
selector_exists() { # selector_exists SELECTOR -> 1/0
    local marker="IAF-X-$RANDOM$RANDOM" line
    ctl command "say $marker" >/dev/null 2>&1 || true
    ctl command "execute if entity $1" >/dev/null 2>&1 || true
    ctl wait 2 >/dev/null
    line=$(ctl logs --lines 120 | sed -n "/$marker/,\$p" \
        | grep -E '\[CHAT\] (Test passed|Test failed)' | tail -1) || true
    case "$line" in
        *'Test passed'*) echo 1 ;;
        *) echo 0 ;;
    esac
}

# One short data-get path for a selector, read back from the game log after a
# fresh chat marker (a chat reply is not synchronous with its command).
selector_data() { # selector_data SELECTOR PATH
    local selector=$1 path=$2 marker reply="" i
    for i in $(seq 1 6); do
        marker="IAF-D-$RANDOM$RANDOM"
        ctl command "say $marker" >/dev/null 2>&1 || true
        ctl command "data get entity $selector $path" >/dev/null 2>&1 || true
        ctl wait 2 >/dev/null
        reply=$(ctl logs --lines 200 | sed -n "/$marker/,\$p" \
            | grep ' has the following entity data: ' \
            | sed -n 's/.* has the following entity data: //p' | tail -1) || true
        case "$reply" in "" | *'{'*) ;; *) break ;; esac
    done
    printf '%s\n' "$reply"
}

# The fireball's motion, polled until one exists: the charge lives only a few
# ticks, so the read races its flight.
fireball_motion() {
    local i motion
    for i in $(seq 1 12); do
        motion=$(selector_data "@e[type=minecraft:fireball,limit=1]" Motion)
        if [ -n "$motion" ]; then
            printf '%s\n' "$motion"
            return 0
        fi
    done
    return 1
}

# "[x d, y d, z d]" (a Motion/Rotation reply) as "x y z".
nbt_numbers() { sed -e 's/^\[//' -e 's/\]$//' -e 's/[df]//g' -e 's/,/ /g' <<<"$1"; }

# Whether a motion ("x y z") points along the look of YAW PITCH within 0.03 per
# component: the jar's 0.0075 gaussian inaccuracy is far under it.
motion_matches_look() { # motion_matches_look MOTION YAW PITCH
    awk -v m="$1" -v yaw="$2" -v pitch="$3" 'BEGIN {
        split(m, v, /[ ,]+/);
        n = sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3]);
        if (n == 0) exit 1;
        y = yaw * 3.141592653589793 / 180;
        p = pitch * 3.141592653589793 / 180;
        ex = -sin(y) * cos(p); ey = -sin(p); ez = cos(y) * cos(p);
        dx = v[1] / n - ex; dy = v[2] / n - ey; dz = v[3] / n - ez;
        exit !((dx * dx + dy * dy + dz * dz) < 0.03 * 0.03)
    }'
}

# The player's remaining fire ticks (`Entity.setRemainingFireTicks`), 0 when not burning.
# A negative count is vanilla's fire-immunity countdown after being extinguished: not burning.
fire_ticks() {
    local reply value
    reply=$(self_data Fire)
    value=${reply%s}
    if [ -n "$value" ] && [ "$value" -gt 0 ] 2>/dev/null; then
        printf '%s\n' "$value"
    else
        printf '0\n'
    fi
}

# The player's position, from the @s Pos tag ("[200.5d, 101.0d, 0.5d]").
player_pos() { self_data Pos; }

# A round's premise is that the player stayed in the arena: a fall or a death would
# silently break every later read, so it fails loudly with the events that explain it.
in_arena() { # in_arena LABEL POS
    local label=$1 pos=$2 y
    y=$(printf '%s\n' "$pos" | sed -n 's/^\[[^,]*, \([0-9.-]*\)d, [0-9.-]*d\]$/\1/p')
    if [ -z "$y" ] || ! awk -v y="$y" 'BEGIN { exit !(y > 90) }'; then
        echo "  events at '$label':" >&2
        ctl events --limit 30 >&2 2>&1 || true
        fail "the player left the arena during the '$label' round (Pos '$pos')"
    fi
}

# How many blocks a /fill wrote, from the command feedback in the game log
# (`Successfully filled N block(s)` / `No blocks were filled`): the count and the
# write come from one command, so a count also clears what it counted.
fill_count() { # fill_count X1 Y1 Z1 X2 Y2 Z2 BLOCK [REPLACE]
    local line filter=${8:+replace $8}
    # shellcheck disable=SC2086
    ctl command "execute in minecraft:the_end run fill $1 $2 $3 $4 $5 $6 $7 $filter" >/dev/null
    ctl wait 2 >/dev/null
    # The newest fill feedback, of either kind: an older "Successfully filled N"
    # still in the window must not answer for a fill that replaced nothing.
    line=$(ctl logs --lines 40 | grep -E '\[CHAT\] (Successfully filled [0-9]+ block\(s\)|No blocks were filled)' | tail -1)
    case "$line" in
        *"Successfully filled"*)
            echo "$line" | sed -n 's/.*Successfully filled \([0-9][0-9]*\) block(s).*/\1/p'
            ;;
        *) echo 0 ;;
    esac
}

# The End arena: a stone floor, clear air above it, no ambient items, the player on it.
arena() {
    ctl command "execute in minecraft:the_end run tp @s $X0.5 $FLOOR 0.5" >/dev/null
    local loaded=false
    for _ in $(seq 1 120); do
        ctl wait 5 >/dev/null
        if [ "$(ctl block "$X0" "$FLOOR" 0 | jq -r '.loaded // false')" = true ]; then
            loaded=true
            break
        fi
    done
    [ "$loaded" = true ] || fail "the End arena chunk never loaded"
    ctl command "execute in minecraft:the_end run fill $((X0 - 12)) $FLOOR -10 $((X0 + 12)) $FLOOR 14 minecraft:stone" >/dev/null
    ctl wait 4 >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 - 12)) $((FLOOR + 1)) -10 $((X0 + 12)) $((FLOOR + 10)) 14 minecraft:air" >/dev/null
    ctl wait 4 >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=!player]" >/dev/null
    ctl command "execute in minecraft:the_end run tp @s $X0.5 $((FLOOR + 1)) 0.5" >/dev/null
    ctl wait 12
    [ "$(block_of "$X0" "$FLOOR" 0)" = "minecraft:stone" ] || fail "the arena floor is not stone"
    [ "$(block_of "$X0" "$((FLOOR + 1))" 0)" = "minecraft:air" ] || fail "the arena air above the floor is not air"
}

# One player health reading series while `ticks` ticks pass in `step`-tick slices.
# `read_health_series TICKS STEP` sets `SERIES` (space separated) and `DROPS` (one
# "from->to" per change, newest last).
read_health_series() { # read_health_series TICKS STEP
    local ticks=$1 step=$2 waited=0 prev series="" drops=""
    prev=$(health)
    series=$prev
    while [ "$waited" -lt "$ticks" ]; do
        ctl wait "$step" >/dev/null
        waited=$((waited + step))
        local now
        now=$(health)
        series="$series $now"
        if [ "$now" != "$prev" ]; then
            drops="$drops $prev->$now"
            prev=$now
        fi
    done
    SERIES=$series
    DROPS=$drops
}

# Every step of a health series must be exactly one bite's worth (the jar's ATTACK_DAMAGE 1):
# a port that damaged nine times inside the bite window would show it here.
assert_bites_of_one() { # assert_bites_of_one DROPS
    local from to step
    for pair in $1; do
        from=${pair%%->*}
        to=${pair##*->}
        step=$(awk -v a="$from" -v b="$to" 'BEGIN { printf "%.2f", a - b }')
        [ "$step" = "1.00" ] \
            || fail "a bite took $step health ($pair), expected exactly 1.0 (ATTACK_DAMAGE at age 0)"
    done
}

echo "== package under test =="
if [ -f "$HMOD" ]; then
    echo "  $HMOD $(stat -c %s "$HMOD") B sha256 $(sha256sum "$HMOD" | cut -d' ' -f1)"
fi
echo "  game $GAME"
echo "  game version $(sha256sum "$GAME" | cut -d' ' -f1)"

if [ "$CONTROL_ONLY" = 1 ]; then
    echo "== control: a game WITHOUT this package =="
    launch "$GAME" IceAndFireControl
    ctl give "$EGG_ITEM" 1 >/dev/null 2>&1 || true
    ctl wait 4 >/dev/null
    got=$(ctl inventory | jq --arg i "$EGG_ITEM" '[.hotbar[], .main[] | select(.item == $i) | .count] | add // 0')
    [ "$got" = 0 ] \
        || fail "the control game holds $got $EGG_ITEM, so the id does not come from this package"
    ctl command "execute in minecraft:the_end run setblock $X0 $((FLOOR + 1)) 0 $EGG_BLOCK" >/dev/null 2>&1 || true
    ctl wait 4 >/dev/null
    got_block=$(ctl command "execute in minecraft:the_end run setblock $X0 $((FLOOR + 1)) 0 $EGG_BLOCK" 2>&1 || true)
    echo "  control setblock: $got_block"
    fail "control: $EGG_ITEM is unknown to the game, so it comes from this package (this run must fail)"
fi

echo "== launch (The End arena, launcher-built game) =="
launch "$GAME"
# No natural spawns in the arena: an Enderman that wandered in killed the player
# mid-run (run 50666317800, leg F: "was slain by Enderman"). Every mob this
# harness needs is summoned or hatched, which a gamerule does not stop.
ctl command "gamerule do_mob_spawning false" >/dev/null
arena

echo "== C: the carried egg item and block are in this package =="
ctl command "clear @s" >/dev/null
ctl wait 2 >/dev/null
ctl give "$EGG_ITEM" 3
ctl wait 6 >/dev/null
held=$(ctl inventory | jq --arg i "$EGG_ITEM" '[.hotbar[], .main[] | select(.item == $i) | .count] | add // 0')
[ "$held" = 3 ] || fail "the inventory holds $held $EGG_ITEM after giving 3: $(ctl inventory | jq -c '"'"'{hotbar,main}'"'"')"
echo "  $EGG_ITEM: $held in the inventory"
if ctl give iceandfire:no_such_item 1 >/dev/null 2>&1; then
    fail "the game accepted the unknown item iceandfire:no_such_item"
fi
echo "  iceandfire:no_such_item: refused"

# The magma egg first, so it incubates while the rest of the run happens.
ctl command "execute in minecraft:the_end run setblock $X0 $FLOOR $EGG_Z minecraft:magma_block" >/dev/null
ctl wait 4 >/dev/null
# `ctl place` refuses a cell the player stands in, so stand in the cell beside each egg.
place_egg() { # place_egg Z STAND_Z
    ctl command "tp @s $((X0)).5 $((FLOOR + 1)) $2.5" >/dev/null
    ctl wait 4 >/dev/null
    local reply
    reply=$(ctl place "$X0" "$((FLOOR + 1))" "$1" --item "$EGG_ITEM") \
        || fail "the egg item did not place at $X0,$((FLOOR + 1)),$1: ${reply:-no reply}"
    ctl wait 2 >/dev/null
    [ "$(block_of "$X0" "$((FLOOR + 1))" "$1")" = "$EGG_BLOCK" ] \
        || fail "the placed block at z=$1 is $(block_of "$X0" "$((FLOOR + 1))" "$1"), expected $EGG_BLOCK"
    # The egg's first look may already have run by the time the placement replies (measured:
    # a magma egg reads age 1, a stone egg age 0), so placement asserts "fresh", not "0".
    local age
    age=$(age_of "$X0" "$((FLOOR + 1))" "$1")
    [ -n "$age" ] && [ "$age" -le 1 ] \
        || fail "a placed egg starts at age '$age', expected 0 or 1"
}
place_egg "$EGG_Z" $((EGG_Z - 1))
place_egg "$STONE_Z" $((STONE_Z - 1))
place_egg "$LOOT_Z" $((LOOT_Z - 1))
ctl wait 6 >/dev/null
[ "$(age_of "$X0" "$((FLOOR + 1))" "$STONE_Z")" = 0 ] \
    || fail "the egg on stone is at age $(age_of "$X0" "$((FLOOR + 1))" "$STONE_Z") right after placement"
echo "  placed: $EGG_BLOCK on magma (z=$EGG_Z, age $(age_of "$X0" "$((FLOOR + 1))" "$EGG_Z")) and on stone (z=$STONE_Z, z=$LOOT_Z, age 0)"

echo "== R: every egg colour is carried, gives, and places the same egg block =="
ctl command "clear @s" >/dev/null
ctl wait 2 >/dev/null
colour_x=$((X0 - 8))
last_colour_block=
for colour in red green bronze gray blue white sapphire silver electric amethyst copper black; do
    item=iceandfire:dragonegg_$colour
    # A creative placement does not consume the egg, so the hotbar fills after nine
    # colours and the next give lands in the main inventory, where `place --item`
    # cannot select it (measured: the amethyst egg). Clear before every give.
    ctl command "clear @s" >/dev/null
    ctl wait 2 >/dev/null
    ctl give "$item" 1
    ctl wait 4 >/dev/null
    held=$(ctl inventory | jq --arg i "$item" '[.hotbar[], .main[] | select(.item == $i) | .count] | add // 0')
    [ "$held" = 1 ] || fail "the inventory holds $held $item after giving 1"
    ctl command "tp @s $((colour_x)).5 $((FLOOR + 1)) 9.5" >/dev/null
    ctl wait 3 >/dev/null
    reply=$(ctl place "$colour_x" "$((FLOOR + 1))" 10 --item "$item") \
        || fail "the $colour egg did not place: ${reply:-no reply}"
    ctl wait 2 >/dev/null
    last_colour_block=$(block_of "$colour_x" "$((FLOOR + 1))" 10)
    [ "$last_colour_block" = "$EGG_BLOCK" ] \
        || fail "the $colour egg placed $last_colour_block, expected $EGG_BLOCK"
    age=$(age_of "$colour_x" "$((FLOOR + 1))" 10)
    [ -n "$age" ] || fail "the placed $colour egg reads no age state"
    # Remove it: a kept egg would incubate and hatch a dragon during the later legs.
    ctl command "execute in minecraft:the_end run setblock $colour_x $((FLOOR + 1)) 10 air" >/dev/null
    colour_x=$((colour_x + 1))
done
echo "  12 egg colours: each gave one, placed $EGG_BLOCK and read an age"
if ctl give iceandfire:dragonegg_no_such_colour 1 >/dev/null 2>&1; then
    fail "the game accepted the unknown egg colour iceandfire:dragonegg_no_such_colour"
fi
echo "  iceandfire:dragonegg_no_such_colour: refused"
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: the last colour placed something else. It must fail.
    if [ "$last_colour_block" != "$EGG_BLOCK" ]; then
        fail "SELFTEST: the inverted egg-colour read passed; it must fail"
    fi
    echo "  (selftest, must fail) (selftest: the inverted egg-colour read failed, as required)"
fi

echo "== G: the dragon's own model draws (screenshot differential) =="
# The same camera for both frames: the chat is given its 10-second fade
# (200 ticks), the dragon is summoned and let close to its hold distance,
# the camera is aimed at its measured position, the frame is taken, then the
# dragon is killed and the frame at the same camera is the baseline. The
# dragon is small (age 0 draws at the jar's render size 1.0 / 3).
LANE_X=$((X0 + 8))
ctl command "tp @s $LANE_X.5 $((FLOOR + 1)) 0.5" >/dev/null
ctl wait 200 >/dev/null
ctl command "summon $DRAGON $LANE_X.5 $((FLOOR + 1)) 6.5" >/dev/null
ctl wait 10 >/dev/null
dragon_at=$(ctl entities 32 "$DRAGON" | jq -r --arg d "$DRAGON" '[.entities[] | select(.type == $d)][0].pos // empty | @csv')
[ -n "$dragon_at" ] || fail "the summoned $DRAGON is not in the world: $(ctl entities 32 "$DRAGON" | jq -c '.entities')"
IFS=, read -r dx dy dz <<< "$dragon_at"
ctl look-at "$dx" "$dy" "$dz" >/dev/null
ctl wait 3 >/dev/null
ctl screenshot "$SHOTS/g-after.png" >/dev/null
echo "  the summoned dragon is at $dragon_at; the camera is aimed at it"
kill_dragons
ctl wait 10 >/dev/null
ctl screenshot "$SHOTS/g-before.png" >/dev/null
shot_stats() { python3 "$PORT/tools/shot_stats.py" compare "$SHOTS/g-before.png" "$SHOTS/g-after.png" --min 1000 --wide "$@"; }
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: a dragon in view adds no red pixels. It must
    # fail; the run continues so the other inversions (B, H) are exercised too, and the
    # script's last line fails the selftest run as a whole.
    if shot_stats --invert; then
        fail "SELFTEST: the inverted model assertion passed; it must fail"
    fi
    echo "  (selftest, must fail) (selftest: the inverted model assertion failed, as required)"
else
    shot_stats
fi

echo "== A: a wild dragon bites the player it hunts, one ATTACK_DAMAGE per bite =="
ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null 2>&1 || true
ctl command "gamemode survival @s" >/dev/null
ctl command "gamerule natural_health_regeneration false" >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl wait 6 >/dev/null
before=$(health)
[ "$before" = "20.0" ] || fail "the player starts at $before health, expected 20.0 (a fresh survival player)"
ctl command "summon $DRAGON $((X0)).5 $((FLOOR + 1)) 6.5" >/dev/null
ctl wait 2 >/dev/null
count=$(dragon_count)
[ "$count" -ge 1 ] || fail "the summoned $DRAGON is not there: $(ctl entities 32 "$DRAGON" | jq -c '.entities')"
echo "  dragon health: $(dragon_health) (the content's max_health 20.0)"
read_health_series 90 5
echo "  health series: $SERIES"
echo "  drops:${DROPS:- none}"
[ -n "$DROPS" ] || fail "the wild dragon never hurt the player over 90 ticks (health $SERIES)"
assert_bites_of_one "$DROPS"
first_drop=$(echo "$DROPS" | awk '{print $1}')
[ "$first_drop" = "$before->$(awk -v b="$before" 'BEGIN { printf "%.1f", b - 1 }')" ] \
    || fail "the first health change was $first_drop, expected $before->$before-1"
after_bite=$(health)
awk -v h="$after_bite" 'BEGIN { exit !(h <= 19.0) }' \
    || fail "the player is at $after_bite after 90 ticks of biting, expected at most 19.0"

echo "== B: the tamed control — a dragon that is not wild leaves the player alone =="
kill_dragons
ctl wait 10 >/dev/null
gone=$(dragon_count)
[ "$gone" = 0 ] || fail "a /kill'ed dragon is still in the world ($(ctl entities 48 "$DRAGON" | jq -c '.entities'))"
echo "  a killed dragon is removed by the game"
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl wait 2 >/dev/null
# The pin's SNBT parser refuses an unquoted key that carries a namespace (`Expected literal ,`
# at `iceandfire:Tamed:1b}`); a quoted key is the shape it takes.
ctl command "summon $DRAGON $((X0)).5 $((FLOOR + 1)) 3.5 {\"iceandfire:Tamed\":1b}" >/dev/null
ctl wait 4 >/dev/null
count=$(dragon_count)
[ "$count" -ge 1 ] || fail "the tamed $DRAGON did not summon: $(ctl entities 32 "$DRAGON" | jq -c '.entities')"
tamed_before=$(health)
read_health_series 90 5
echo "  tamed dragon at 3 blocks: health $SERIES (before $tamed_before)"
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: a tamed dragon MUST hurt its owner. It does
    # not, so this inversion fails, as required; the run continues to the next one.
    if [ -z "$DROPS" ]; then
        echo "  (selftest, must fail) (selftest: the inverted tamed control failed, as required)"
    else
        fail "SELFTEST: the tamed control did not trip (the tamed dragon hurt the player)"
    fi
fi
[ -z "$DROPS" ] \
    || fail "the tamed dragon hurt the player ($DROPS); upstream's player target goal is wild-only"
echo "  the tamed dragon did not bite"

echo "== T: the ice dragon, from its entity type to its bite =="
# The second half of "Ice and Fire": `iceandfire:ice_dragon` is the jar's
# `IceDragonEntity`, the same `DragonBaseEntity` rules under `IafDragonTypes.ICE`.
# This leg proves the shared code drives the second type: a wild one closes on a
# survival player and bites for exactly the age-0 ATTACK_DAMAGE 1.0; a tamed one at
# 3 blocks leaves them alone; and its own carried model and blue skin draw (a
# screenshot differential against the same camera after `/kill`).
kill_dragons
kill_dragons "$ICE"
ctl wait 10 >/dev/null
ctl command "gamemode survival @s" >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl command "effect clear @s" >/dev/null 2>&1 || true
ctl command "attribute @s minecraft:max_health base set 20" >/dev/null
ctl command "effect give @s minecraft:instant_health 1 10 true" >/dev/null
ctl wait 6 >/dev/null
before=$(health)
[ "$before" = "20.0" ] \
    || fail "the player starts at $before health for the ice leg, expected 20.0"
ctl command "summon $ICE $((X0)).5 $((FLOOR + 1)) 6.5" >/dev/null
ctl wait 2 >/dev/null
count=$(dragon_count "$ICE")
[ "$count" -ge 1 ] \
    || fail "the summoned $ICE is not there: $(ctl entities 32 "$ICE" | jq -c '.entities')"
echo "  ice dragon health: $(dragon_health "$ICE") (the content's max_health 20.0)"
read_health_series 90 5
echo "  ice dragon health series: $SERIES"
echo "  ice dragon drops:${DROPS:- none}"
[ -n "$DROPS" ] || fail "the wild ice dragon never hurt the player over 90 ticks (health $SERIES)"
assert_bites_of_one "$DROPS"
first_drop=$(echo "$DROPS" | awk '{print $1}')
[ "$first_drop" = "$before->$(awk -v b="$before" 'BEGIN { printf "%.1f", b - 1 }')" ] \
    || fail "the ice dragon's first health change was $first_drop, expected a 1.0 drop from $before"

kill_dragons "$ICE"
ctl wait 10 >/dev/null
gone=$(dragon_count "$ICE")
[ "$gone" = 0 ] \
    || fail "the killed ice dragon is still in the world ($(ctl entities 48 "$ICE" | jq -c '.entities'))"
echo "  a killed ice dragon is removed"
# The tamed control, as leg B: the same type with the tamed tag leaves the player alone.
ctl command "summon $ICE $((X0)).5 $((FLOOR + 1)) 3.5 {\"iceandfire:Tamed\":1b}" >/dev/null
ctl wait 4 >/dev/null
count=$(dragon_count "$ICE")
[ "$count" -ge 1 ] \
    || fail "the tamed $ICE did not summon: $(ctl entities 32 "$ICE" | jq -c '.entities')"
tamed_before=$(health)
read_health_series 90 5
echo "  tamed ice dragon at 3 blocks: health $SERIES (before $tamed_before)"
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: a tamed ice dragon MUST hurt its owner.
    if [ -z "$DROPS" ]; then
        echo "  (selftest, must fail) (selftest: the inverted ice tamed control failed, as required)"
    else
        fail "SELFTEST: the ice tamed control did not trip (the tamed ice dragon hurt the player)"
    fi
fi
[ -z "$DROPS" ] \
    || fail "the tamed ice dragon hurt the player ($DROPS); upstream's player target goal is wild-only"
echo "  the tamed ice dragon did not bite"

# The ice dragon's own model: the same camera before and after a summon, as leg G
# (a frame with a TAMED ice dragon hovering, then the same camera after /kill with
# the death poof faded), so the frames differ by the dragon alone. A tamed one
# holds its place; a wild one closes to its hold distance, 2 blocks, where its
# wings cross the near plane and tint the whole frame (measured: changed 230400,
# the full window). The dragon is summoned at ground level; the skin is pale blue
# and only ~11% opaque, so the changed-pixel count is the assertion and there is no
# red-pixel one (`--min-red 0`).
kill_dragons "$ICE"
ctl command "gamemode creative @s" >/dev/null
ctl command "tp @s $((X0 - 8)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl command "execute in minecraft:the_end run fill $((X0 - 14)) $((FLOOR + 1)) -6 $((X0 - 2)) $((FLOOR + 6)) 12 minecraft:air" >/dev/null
# A stone backdrop behind the dragon: against the pale, slowly scrolling End sky an
# unlucky angle read changed 20 (measured 2026-12-21) where the same leg read 84113
# against the ground. The wall makes the silhouette's contrast independent of the
# angle and the aim. z=5 keeps it off the carried eggs at z=2, 4 and 6.
ctl command "execute in minecraft:the_end run fill $((X0 - 20)) $((FLOOR + 1)) 5 $((X0 + 10)) $((FLOOR + 12)) 5 minecraft:stone" >/dev/null
ctl wait 200 >/dev/null
# 1.2 blocks away: the carried model is a sparse, mostly transparent silhouette
# (measured 2026-12-21: ~200 px span with a handful of opaque texels at 3.5 blocks),
# so the frame is taken close enough that its own texels are the count.
ctl command "summon $ICE $((X0 - 8)).5 $((FLOOR + 1)) 1.7 {\"iceandfire:Tamed\":1b}" >/dev/null
ctl wait 8 >/dev/null
# The hovering dragon rises 0.08 a tick, so its position is read again right
# before every frame: aiming at where it was leaves it out of the view.
# The SELFTEST leg runs the same leg after the default one in the same job: a
# suffix keeps both legs' frames in the uploaded artifact instead of the last
# write winning (measured: the default pair was lost that way).
SHOT_TAG=
[ "$SELFTEST" = 1 ] && SHOT_TAG=-selftest
# Three aims - the feet, the body's middle and its top - because the visible extent
# of the flat-winged, mostly transparent model depends on the view angle; the best
# pair of the three is the assertion. Each aim's camera is recorded so the
# dragon-less frames replay exactly the same views.
T_AIMS="0.0 0.3 0.6"
T_AIM_FILE=$SCRATCH/t-aims.txt
: > "$T_AIM_FILE"
t_try=0
for aim in $T_AIMS; do
    t_try=$((t_try + 1))
    ice_at=$(ctl entities 32 "$ICE" | jq -r --arg d "$ICE" '[.entities[] | select(.type == $d)][0].pos // empty | @csv')
    [ -n "$ice_at" ] \
        || fail "the summoned $ICE is not in the world: $(ctl entities 32 "$ICE" | jq -c '.entities')"
    IFS=, read -r ix iy iz <<< "$ice_at"
    aimy=$(awk -v y="$iy" -v a="$aim" 'BEGIN { printf "%.2f", y + a }')
    echo "$ix $aimy $iz" >> "$T_AIM_FILE"
    ctl look-at "$ix" "$aimy" "$iz" >/dev/null
    ctl wait 1 >/dev/null
    ctl screenshot "$SHOTS/t-after-$t_try$SHOT_TAG.png" >/dev/null
done
echo "  the summoned ice dragon is at $ice_at; the camera is aimed at it"
kill_dragons "$ICE"
# Long enough for the death poof to fade: the frames then differ by the dragon alone.
ctl wait 60 >/dev/null
t_try=0
while read -r ax ay az; do
    t_try=$((t_try + 1))
    ctl look-at "$ax" "$ay" "$az" >/dev/null
    ctl wait 1 >/dev/null
    ctl screenshot "$SHOTS/t-before-$t_try$SHOT_TAG.png" >/dev/null
done < "$T_AIM_FILE"
t_changed() { # t_changed AIM_INDEX -> the changed-pixel count of that aim's pair
    python3 "$PORT/tools/shot_stats.py" compare \
        "$SHOTS/t-before-$1$SHOT_TAG.png" "$SHOTS/t-after-$1$SHOT_TAG.png" \
        --min 0 --min-red 0 --min-delta 10 --window 440,200,840,460 2>/dev/null \
        | jq -r '.changed'
}
t_counts=""
t_best=0
for i in 1 2 3; do
    t_count=$(t_changed "$i")
    t_counts="$t_counts $t_count"
    [ "$t_count" -gt "$t_best" ] && t_best=$t_count
done
echo "  the ice model's changed pixels at the three aims:$t_counts (best $t_best, need 100)"
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: the ice dragon in view changes nothing. It
    # must fail; the run continues so the other inversions are exercised too.
    if [ "$t_best" -lt 100 ]; then
        fail "SELFTEST: the inverted ice model assertion passed; it must fail"
    fi
    echo "  (selftest, must fail) (selftest: the inverted ice model assertion failed, as required)"
else
    [ "$t_best" -ge 100 ] \
        || fail "the ice dragon's model did not draw at any of the three aims (best $t_best < 100)"
fi
ctl command "execute in minecraft:the_end run fill $((X0 - 20)) $((FLOOR + 1)) 5 $((X0 + 10)) $((FLOOR + 12)) 5 minecraft:air" >/dev/null
kill_dragons "$ICE"
ctl wait 10 >/dev/null
# The bite legs leave the player hurt: heal before the next leg reads drops.
ctl command "effect give @s minecraft:instant_health 1 10 true" >/dev/null

echo "== M: a dead dragon's corpse is harvested stage by stage =="
# DragonBaseEntity.java:623-628 keeps the model-dead body until its death stages
# (min(ageDays/5, 25)) are harvested, and :1291-1317 decides each click: a loot-table
# roll, the heart at halfway, the skull (which discards the body) at the last stage.
# A newborn corpse is the differential: its last stage is 0, so it is removed at
# once. This leg runs before any other grown dragon exists, so the reads below are
# about this leg's dragon only.
MX=$X0
kill_dragons
echo "  dragons before the M summon: $(ctl entities 48 "$DRAGON" | jq -c '[.entities[] | {type, distance}]')"
ctl command "gamemode creative @s" >/dev/null
ctl command "clear @s" >/dev/null
ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:item]" >/dev/null 2>&1 || true
ctl wait 4 >/dev/null
ctl command "summon $DRAGON $MX.5 $((FLOOR + 1)) 3.5 {AgeTicks:1200000,Gender:0b}" >/dev/null
ctl wait 4 >/dev/null
[ "$(dragon_count)" -ge 1 ] || fail "the loot dragon did not summon"
ctl command "kill @e[type=$DRAGON]" >/dev/null
ctl wait 6 >/dev/null
kept=$(dragon_count)
[ "$kept" = 1 ] || fail "the corpse count is $kept, expected exactly 1: $(ctl entities 48 "$DRAGON" | jq -c '[.entities[] | {type, distance, health}]')"
echo "  the 50-day corpse is kept (last stage 10)"
harvested=0
bone_from=0
heart_seen=0
pre=$(item_drop)
echo "  item entities before the first harvest: '$pre'"
[ "$pre" = none ] || fail "the dragon dropped an item on death ('$pre'); upstream drops nothing"
for i in $(seq 1 10); do
    id=$(dragon_id)
    [ -n "$id" ] || fail "the corpse vanished before harvest $i"
    # The previous drop was picked up into the selected hotbar slot, i.e. the
    # main hand (measured: the hand held the dropped scales on the next click),
    # so the hand is emptied again before every empty-hand click.
    ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
    ctl wait 2 >/dev/null
    inv_before=$(inventory_totals)
    reply=$(ctl interact-entity "$id" 2>&1) || fail "interact-entity $id failed: $reply"
    ctl wait 4 >/dev/null
    if read_drop "$inv_before"; then
        drop_id=$DROP_ID
        drop_count=$DROP_COUNT
    else
        drop_id=""
        echo "  dragon compound after the click: $(dragon_nbt | cut -c1-500)" >&2
        echo "  entities: $(ctl entities 32 | jq -c '[.entities[] | {type, distance}]')" >&2
        echo "  inventory: $(ctl inventory | jq -c '{hotbar: [.hotbar[] | select(.item != null) | .item], main: [.main[] | select(.item != null) | .item]}')" >&2
        fail "harvest $i dropped no item"
    fi
    echo "  harvest $i: click '$(printf '%s' "$reply" | tr '\n' ' ' | cut -c1-100)' drop '$drop_id x$drop_count'"
    # The stage decides the branch (`DragonBaseEntity.java:1291-1317`): the female
    # table for the first half, the heart at the halfway click, the skeleton table
    # after it, and the skull (which discards the body) at the last stage.
    case "$i" in
        1 | 2 | 3 | 4)
            case "$drop_id" in
                iceandfire:dragonscales_red | iceandfire:fire_dragon_flesh | iceandfire:dragonegg_red) ;;
                *) fail "harvest $i dropped '$drop_id', not an entry of the female table" ;;
            esac
            ;;
        5)
            if [ "$SELFTEST" = 1 ]; then
                # The deliberately wrong expectation: the halfway click is a plain
                # loot roll, not the heart. It must fail.
                if [ "$drop_id" = iceandfire:fire_dragon_heart ]; then
                    echo "  (selftest, must fail) (selftest: the inverted heart-stage expectation failed, as required)"
                else
                    fail "SELFTEST: the halfway click did not give the heart; the stage assertion cannot fail"
                fi
            fi
            [ "$drop_id" = iceandfire:fire_dragon_heart ] \
                || fail "the halfway harvest dropped '$drop_id', expected the heart"
            heart_seen=1
            ;;
        6 | 7 | 8 | 9)
            [ "$drop_id" = iceandfire:dragonbone ] \
                || fail "harvest $i dropped '$drop_id', expected dragonbone from the skeleton table"
            bone_from=$((bone_from + 1))
            ;;
        10)
            [ "$drop_id" = iceandfire:dragon_skull_fire ] \
                || fail "the last harvest dropped '$drop_id', expected the skull"
            ;;
    esac
    harvested=$((harvested + 1))
    ctl command "execute in minecraft:the_end run kill @e[type=minecraft:item]" >/dev/null 2>&1 || true
    ctl wait 2 >/dev/null
done
[ "$harvested" = 10 ] || fail "only $harvested of 10 harvests dropped an item"
[ "$bone_from" = 4 ] || fail "only $bone_from of the four skeleton-table harvests were dragonbone"
[ "$heart_seen" = 1 ] || fail "the heart stage was never reached"
ctl wait 10 >/dev/null
[ "$(dragon_count)" = 0 ] || fail "the corpse is still there after its skull harvest"
echo "  10 harvests emptied the corpse (4 female-table, the heart, 4 skeleton-table, the skull)"
kill_dragons
ctl command "summon $DRAGON $MX.5 $((FLOOR + 1)) 3.5" >/dev/null
ctl wait 4 >/dev/null
ctl command "kill @e[type=$DRAGON]" >/dev/null
ctl wait 30 >/dev/null
newborn_corpse=$(dragon_count)
[ "$newborn_corpse" = 0 ] || fail "a newborn dragon's corpse was kept (its last stage is 0)"
echo "  a newborn corpse is removed at once (last stage 0)"
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: a newborn corpse is harvestable. It must fail.
    if [ "$newborn_corpse" = 0 ]; then
        echo "  (selftest, must fail) (selftest: the inverted newborn-corpse expectation failed, as required)"
    else
        fail "SELFTEST: the newborn corpse was kept; the death-stage control cannot fail"
    fi
fi

echo "== Mi: the ice dragon's corpse is harvested with its own family =="
# The same harvest rules on the second kind (`DragonBaseEntity.java:1291-1317`
# through `IceDragonEntity`'s own `getBloodItem`, `getHeartItem` and `getSkull`):
# a 50-day female ice corpse walks the ice female table, the ice heart, the ice
# skeleton table and the ice skull, which discards the body; the placed ice
# skull trophy reads its stage and age back and returns the item when hit.
# `ctl interact-entity` clicks what is under the crosshair, so a stray mob in the
# arena is cleared before every click (measured: an Enderman wandered onto the
# player and blocked harvest 7).
clear_strays() {
    ctl command "execute in minecraft:the_end run kill @e[type=minecraft:enderman]" >/dev/null 2>&1 || true
}
clear_strays
kill_dragons "$ICE"
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:item]" >/dev/null 2>&1 || true
ctl command "gamemode creative @s" >/dev/null
ctl command "clear @s" >/dev/null
ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl wait 6 >/dev/null
ctl command "summon $ICE $((X0)).5 $((FLOOR + 1)) 3.5 {AgeTicks:1200000,Gender:0b}" >/dev/null
ctl wait 4 >/dev/null
[ "$(dragon_count "$ICE")" -ge 1 ] || fail "the ice loot dragon did not summon"
ctl command "kill @e[type=$ICE]" >/dev/null
ctl wait 6 >/dev/null
kept=$(dragon_count "$ICE")
[ "$kept" = 1 ] || fail "the ice corpse count is $kept, expected exactly 1: $(ctl entities 48 "$ICE" | jq -c '[.entities[] | {type, distance, health}]')"
echo "  the 50-day ice corpse is kept (last stage 10)"
ice_harvested=0
ice_bone=0
ice_heart=0
for i in $(seq 1 10); do
    id=$(dragon_id "$ICE")
    [ -n "$id" ] || fail "the ice corpse vanished before harvest $i"
    # The previous drop was picked up into the main hand, so it is emptied again.
    ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
    ctl wait 2 >/dev/null
    clear_strays
    inv_before=$(inventory_totals)
    reply=$(ctl interact-entity "$id" 2>&1) || fail "ice interact-entity $id failed: $reply"
    ctl wait 4 >/dev/null
    if read_drop "$inv_before"; then
        drop_id=$DROP_ID
        drop_count=$DROP_COUNT
    else
        echo "  ice entities: $(ctl entities 32 | jq -c '[.entities[] | {type, distance}]')" >&2
        echo "  ice inventory: $(ctl inventory | jq -c '{hotbar: [.hotbar[] | select(.item != null) | .item], main: [.main[] | select(.item != null) | .item]}')" >&2
        fail "ice harvest $i dropped no item"
    fi
    echo "  ice harvest $i: drop '$drop_id x$drop_count'"
    # The stage decides the branch as for the fire dragon: the female table for
    # the first half, the heart at halfway, the skeleton table after it, and the
    # skull (which discards the body) at the last stage.
    case "$i" in
        1 | 2 | 3 | 4)
            case "$drop_id" in
                iceandfire:dragonscales_blue | iceandfire:ice_dragon_flesh | iceandfire:dragonegg_blue) ;;
                *) fail "ice harvest $i dropped '$drop_id', not an entry of the ice female table" ;;
            esac
            ;;
        5)
            if [ "$SELFTEST" = 1 ]; then
                # The deliberately wrong expectation: the ice halfway click is a
                # plain loot roll, not the ice heart. It must fail.
                if [ "$drop_id" = iceandfire:ice_dragon_heart ]; then
                    echo "  (selftest, must fail) (selftest: the inverted ice-heart expectation failed, as required)"
                else
                    fail "SELFTEST: the ice halfway click did not give the heart; the assertion cannot fail"
                fi
            fi
            [ "$drop_id" = iceandfire:ice_dragon_heart ] \
                || fail "the ice halfway harvest dropped '$drop_id', expected the ice heart"
            ice_heart=1
            ;;
        6 | 7 | 8 | 9)
            [ "$drop_id" = iceandfire:dragonbone ] \
                || fail "ice harvest $i dropped '$drop_id', expected dragonbone from the ice skeleton table"
            ice_bone=$((ice_bone + 1))
            ;;
        10)
            [ "$drop_id" = iceandfire:dragon_skull_ice ] \
                || fail "the last ice harvest dropped '$drop_id', expected the ice skull"
            ;;
    esac
    ice_harvested=$((ice_harvested + 1))
    # The last drop is the skull the trophy round below places: keep it.
    if [ "$i" -lt 10 ]; then
        ctl command "execute in minecraft:the_end run kill @e[type=minecraft:item]" >/dev/null 2>&1 || true
    fi
    ctl wait 2 >/dev/null
done
[ "$ice_harvested" = 10 ] || fail "only $ice_harvested of 10 ice harvests dropped an item"
[ "$ice_bone" = 4 ] || fail "only $ice_bone of the four ice skeleton-table harvests were dragonbone"
[ "$ice_heart" = 1 ] || fail "the ice heart stage was never reached"
ctl wait 10 >/dev/null
[ "$(dragon_count "$ICE")" = 0 ] || fail "the ice corpse is still there after its skull harvest"
echo "  10 ice harvests emptied the corpse (4 ice female-table, the heart, 4 ice skeleton-table, the skull)"
# The ice skull item places its own trophy type; a hit returns the item.
ctl collect 8 >/dev/null 2>&1 || true
ctl select iceandfire:dragon_skull_ice >/dev/null 2>&1 || true
ctl command "execute in minecraft:the_end run setblock $((X0)) $((FLOOR + 1)) -2 minecraft:stone" >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl wait 4 >/dev/null
[ "$(skull_count "$ICE_SKULL")" = 0 ] || fail "a plain wall lists an ice skull before one was placed"
clear_strays
reply=$(ctl interact $((X0)) $((FLOOR + 1)) -2 south --sneak 2>&1) \
    || fail "the ice skull did not place: $reply"
ctl wait 4 >/dev/null
ice_skulls=$(skull_count "$ICE_SKULL")
[ "$ice_skulls" = 1 ] || fail "the wall lists $ice_skulls ice skull(s) after placing one, expected 1"
ice_stage=$(selector_data "@e[type=$ICE_SKULL,limit=1]" DragonStage)
ice_age=$(selector_data "@e[type=$ICE_SKULL,limit=1]" DragonAge)
echo "  the placed ice trophy reads DragonStage '$ice_stage', DragonAge '$ice_age'"
[ "$ice_stage" = 3 ] \
    || fail "the placed ice skull reads DragonStage '$ice_stage', expected the harvest's 3"
[ "$ice_age" = 50 ] || fail "the placed ice skull reads DragonAge '$ice_age', expected 50"
ctl look-at $((X0)).5 $((FLOOR + 1)).35 -0.5 >/dev/null
ctl wait 3 >/dev/null
ice_tag=""
[ "$SELFTEST" = 1 ] && ice_tag=-selftest
ctl screenshot "$SHOTS/mi-ice-skull$ice_tag.png" >/dev/null
id=$(skull_id "$ICE_SKULL")
[ -n "$id" ] || fail "the placed ice skull has no entity id"
inv_before=$(inventory_totals)
ctl attack "$id" >/dev/null
ctl wait 4 >/dev/null
read_drop "$inv_before" || fail "the broken ice skull returned no item"
[ "$DROP_ID" = iceandfire:dragon_skull_ice ] \
    || fail "the broken ice skull returned '$DROP_ID', expected the ice skull item"
[ "$(skull_count "$ICE_SKULL")" = 0 ] || fail "the ice skull is still in the world after the break"
echo "  the broken ice trophy returned '$DROP_ID x$DROP_COUNT' and left no entity"
# A 75-day female ice corpse (stage 4: mature): its halfway click drops the ice
# heart and one egg.
kill_dragons "$ICE"
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:item]" >/dev/null 2>&1 || true
ctl command "summon $ICE $((X0)).5 $((FLOOR + 1)) 3.5 {AgeTicks:1800000,Gender:0b,DeathStage:6}" >/dev/null
ctl wait 4 >/dev/null
ctl command "kill @e[type=$ICE]" >/dev/null
ctl wait 6 >/dev/null
[ "$(dragon_count "$ICE")" = 1 ] || fail "the 75-day ice corpse was not kept"
ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
ctl wait 2 >/dev/null
id=$(dragon_id "$ICE")
inv_before=$(inventory_totals)
clear_strays
reply=$(ctl interact-entity "$id" 2>&1) || fail "the ice heart interact-entity failed: $reply"
ice_heart_seen=0
ice_egg_seen=0
for i in $(seq 1 15); do
    drops=$( { item_drops; inventory_delta "$inv_before" | cut -d' ' -f1; } | sort -u )
    printf '%s\n' "$drops" | grep -qx iceandfire:ice_dragon_heart && ice_heart_seen=1
    printf '%s\n' "$drops" | grep -qx iceandfire:dragonegg_blue && ice_egg_seen=1
    [ "$ice_heart_seen" = 1 ] && [ "$ice_egg_seen" = 1 ] && break
    ctl wait 2 >/dev/null
done
echo "  the ice halfway click dropped: $(printf '%s' "$drops" | tr '\n' ' ')"
[ "$ice_heart_seen" = 1 ] || fail "the ice halfway click dropped no heart ('$drops')"
[ "$ice_egg_seen" = 1 ] || fail "a mature ice female's heart click dropped no egg ('$drops')"
# A half-harvested corpse cannot be removed by the kill command: a dead body
# does not keep a merged DeathStage at this pin, so kill_dragons' pre-kill
# merge no longer applies (measured: the 75-day body survived it and was
# counted as the newborn's). Harvest it out instead: the skull click discards it.
for i in $(seq 1 9); do
    id=$(dragon_id "$ICE")
    [ -n "$id" ] || break
    ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
    clear_strays
    ctl interact-entity "$id" >/dev/null 2>&1 || true
    ctl wait 3 >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=minecraft:item]" >/dev/null 2>&1 || true
done
ctl wait 10 >/dev/null
[ "$(dragon_count "$ICE")" = 0 ] || fail "the half-harvested ice corpse was not emptied"
# The newborn ice corpse is the differential: last stage 0, removed at once.
ctl command "summon $ICE $((X0)).5 $((FLOOR + 1)) 3.5" >/dev/null
ctl wait 4 >/dev/null
ctl command "kill @e[type=$ICE]" >/dev/null
ctl wait 30 >/dev/null
ice_newborn=$(dragon_count "$ICE")
[ "$ice_newborn" = 0 ] || fail "a newborn ice dragon's corpse was kept (its last stage is 0)"
echo "  a newborn ice corpse is removed at once (last stage 0)"
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: a newborn ice corpse is harvestable.
    if [ "$ice_newborn" = 0 ]; then
        echo "  (selftest, must fail) (selftest: the inverted ice newborn-corpse expectation failed, as required)"
    else
        fail "SELFTEST: the newborn ice corpse was kept; the death-stage control cannot fail"
    fi
fi

echo "== N: the bottle fills the blood, and the heart stage drops a mature female's egg =="
# DragonBaseEntity.java:1297-1301: a glass bottle before half the death stages fills
# the blood item (one stage per bottle). :1308-1312: the empty-hand click at the
# halfway stage is the heart, and a mature female's is joined by an egg
# (`!isMale() && getDragonStage() > 3`). The 75-day corpse has 15 stages: 7 of them
# bottle-able, and the heart at stage 6 (75 days is dragon stage 4: mature).
kill_dragons
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:item]" >/dev/null 2>&1 || true
ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
ctl command "summon $DRAGON $MX.5 $((FLOOR + 1)) 3.5 {AgeTicks:1800000,Gender:0b}" >/dev/null
ctl wait 4 >/dev/null
[ "$(dragon_count)" -ge 1 ] || fail "the 75-day female did not summon"
ctl command "kill @e[type=$DRAGON]" >/dev/null
ctl wait 6 >/dev/null
[ "$(dragon_count)" = 1 ] || fail "the 75-day corpse was not kept"
ctl command "item replace entity @s weapon.mainhand with minecraft:glass_bottle 64" >/dev/null
ctl wait 2 >/dev/null
blood=0
for i in $(seq 1 6); do
    id=$(dragon_id)
    [ -n "$id" ] || fail "the corpse vanished before bottle $i"
    inv_before=$(inventory_totals)
    reply=$(ctl interact-entity "$id" 2>&1) || fail "bottle interact-entity $id failed: $reply"
    ctl wait 4 >/dev/null
    read_drop "$inv_before" || fail "bottle $i dropped no item"
    [ "$DROP_ID" = iceandfire:fire_dragon_blood ] \
        || fail "bottle $i dropped '$DROP_ID', expected fire_dragon_blood"
    blood=$((blood + 1))
    ctl command "execute in minecraft:the_end run kill @e[type=minecraft:item]" >/dev/null 2>&1 || true
    ctl wait 2 >/dev/null
done
[ "$blood" = 6 ] || fail "only $blood of 6 bottle clicks filled blood"
echo "  6 bottle clicks filled 6 blood items (stage 6 of 15)"
# The empty-hand click at stage 6 is the heart, and this female is mature (stage 4).
ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
ctl wait 2 >/dev/null
id=$(dragon_id)
inv_before=$(inventory_totals)
reply=$(ctl interact-entity "$id" 2>&1) || fail "the heart interact-entity failed: $reply"
heart_seen=0
egg_seen=0
for i in $(seq 1 15); do
    drops=$( { item_drops; inventory_delta "$inv_before" | cut -d' ' -f1; } | sort -u )
    printf '%s\n' "$drops" | grep -qx iceandfire:fire_dragon_heart && heart_seen=1
    printf '%s\n' "$drops" | grep -qx iceandfire:dragonegg_red && egg_seen=1
    [ "$heart_seen" = 1 ] && [ "$egg_seen" = 1 ] && break
    ctl wait 2 >/dev/null
done
echo "  the halfway click dropped: $(printf '%s' "$drops" | tr '\n' ' ')"
[ "$heart_seen" = 1 ] || fail "the halfway click dropped no heart ('$drops')"
[ "$egg_seen" = 1 ] || fail "a mature female's heart click dropped no egg ('$drops')"
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:item]" >/dev/null 2>&1 || true
ctl wait 2 >/dev/null
# Past half the stages a bottle no longer fills blood (:1297 needs stage < half).
ctl command "item replace entity @s weapon.mainhand with minecraft:glass_bottle 64" >/dev/null
ctl wait 2 >/dev/null
id=$(dragon_id)
reply=$(ctl interact-entity "$id" 2>&1) || fail "the past-half bottle interact-entity failed: $reply"
ctl wait 6 >/dev/null
late=$(item_drops)
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: the bottle keeps filling blood past half.
    if [ -z "$late" ]; then
        echo "  (selftest, must fail) (selftest: the inverted bottle-stop expectation failed, as required)"
    else
        fail "SELFTEST: the bottle dropped '$late' past half the stages"
    fi
fi
[ -z "$late" ] || fail "a bottle past half the stages dropped '$late', expected nothing"
echo "  a bottle past half the stages dropped nothing"
# Finish the corpse: the remaining skeleton-table stages and the skull, which
# discards it. A kept corpse is frozen by the port (its tick is cancelled), so
# it would sit in every later leg's nearest-dragon read.
ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
ctl wait 2 >/dev/null
for i in $(seq 8 15); do
    id=$(dragon_id)
    [ -n "$id" ] || fail "the corpse vanished before the closing harvest $i"
    # Same pickup-into-the-hand race as leg M: empty the hand again.
    ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
    ctl wait 2 >/dev/null
    inv_before=$(inventory_totals)
    reply=$(ctl interact-entity "$id" 2>&1) || fail "closing interact-entity $id failed: $reply"
    ctl wait 4 >/dev/null
    if ! READ_VERBOSE=1 READ_ATTEMPTS=30 read_drop "$inv_before"; then
        retry_log=""
        for r in 1 2 3; do
            inv_r=$(inventory_totals)
            reply_r=$(ctl interact-entity "$id" 2>&1) || reply_r="ERR $reply_r"
            ctl wait 8 >/dev/null
            retry_log="$retry_log [retry $r click '$reply_r' items '$(item_drops | tr '\n' ' ')' inv '$(inventory_delta "$inv_r" | tr '\n' ' ')' ]"
        done
        echo "  retries after the failure:$retry_log" >&2
        echo "  dragon compound after the click: $(dragon_nbt | cut -c1-600)" >&2
        echo "  inventory totals: $(inventory_totals | tr '\n' ' ')" >&2
        echo "  entities: $(ctl entities 32 | jq -c '[.entities[] | {type, distance, item}]')" >&2
        echo "  inventory: $(ctl inventory | jq -c '{hotbar: [.hotbar[] | select(.item != null) | .item], main: [.main[] | select(.item != null) | .item]}')" >&2
        fail "the closing harvest $i dropped no item"
    fi
    if [ "$i" -lt 15 ]; then
        [ "$DROP_ID" = iceandfire:dragonbone ] \
            || fail "the closing harvest $i dropped '$DROP_ID', expected dragonbone"
    else
        [ "$DROP_ID" = iceandfire:dragon_skull_fire ] \
            || fail "the last harvest dropped '$DROP_ID', expected the skull"
    fi
    ctl command "execute in minecraft:the_end run kill @e[type=minecraft:item]" >/dev/null 2>&1 || true
    ctl wait 2 >/dev/null
done
ctl wait 10 >/dev/null
[ "$(dragon_count)" = 0 ] || fail "the 75-day corpse is still there after its skull"
echo "  the 75-day corpse was emptied to its skull (stage 15 of 15)"
kill_dragons

echo "== S: the skull trophy and its stage component =="
# DragonBaseEntity.java:1304-1306 puts the dragon's stage and age on the skull
# item; DragonSkullItem.useOn places the DragonSkullEntity carrying them, and
# its hurtServer turns it back into the item. The corpse is summoned one stage
# short of its skull harvest, so one empty-hand click gives it.
kill_dragons
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:item]" >/dev/null 2>&1 || true
ctl command "gamemode creative @s" >/dev/null
ctl command "clear @s" >/dev/null
ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl wait 6 >/dev/null
ctl command "summon $DRAGON $((X0)).5 $((FLOOR + 1)) 3.5 {AgeTicks:1200000,DeathStage:9}" >/dev/null
ctl wait 4 >/dev/null
[ "$(dragon_count)" -ge 1 ] || fail "the 50-day skull dragon did not summon"
ctl command "kill @e[type=$DRAGON]" >/dev/null
ctl wait 6 >/dev/null
[ "$(dragon_count)" = 1 ] || fail "the 50-day corpse was not kept for its skull"
id=$(dragon_id)
inv_before=$(inventory_totals)
reply=$(ctl interact-entity "$id" 2>&1) || fail "the skull harvest interact-entity failed: $reply"
ctl wait 4 >/dev/null
read_drop "$inv_before" || fail "the skull harvest dropped no item"
[ "$DROP_ID" = iceandfire:dragon_skull_fire ] \
    || fail "the skull harvest dropped '$DROP_ID', expected the skull"
echo "  the skull harvest: '$DROP_ID x$DROP_COUNT' (the 50-day corpse's last stage)"
ctl collect 8 >/dev/null 2>&1 || true
ctl select iceandfire:dragon_skull_fire >/dev/null 2>&1 || true
# A wall two blocks ahead: a plain wall lists no skull, the placed one does.
ctl command "execute in minecraft:the_end run setblock $((X0)) $((FLOOR + 1)) -2 minecraft:stone" >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl wait 4 >/dev/null
[ "$(skull_count)" = 0 ] || fail "a plain wall lists a skull before one was placed"
reply=$(ctl interact $((X0)) $((FLOOR + 1)) -2 south --sneak 2>&1) \
    || fail "the skull did not place: $reply"
ctl wait 4 >/dev/null
count=$(skull_count)
[ "$count" = 1 ] || fail "the wall lists $count skull(s) after placing one, expected 1"
placed_stage=$(selector_data "@e[type=$SKULL,limit=1]" DragonStage)
placed_age=$(selector_data "@e[type=$SKULL,limit=1]" DragonAge)
placed_rotation=$(selector_data "@e[type=$SKULL,limit=1]" Rotation)
placed_yaw=$(sed -e 's/^\[//' -e 's/,.*//' -e 's/[df]//g' <<<"$placed_rotation")
echo "  the placed trophy reads DragonStage '$placed_stage', DragonAge '$placed_age', Rotation '$placed_rotation'"
[ "$placed_stage" = 3 ] \
    || fail "the placed skull reads DragonStage '$placed_stage', expected the harvest's 3"
[ "$placed_age" = 50 ] || fail "the placed skull reads DragonAge '$placed_age', expected 50"
ctl look-at $((X0)).5 $((FLOOR + 1)).35 -0.5 >/dev/null
ctl wait 3 >/dev/null
ctl screenshot "$SHOTS/s-skull.png" >/dev/null
# A sneak click turns it to the player's yaw (DragonSkullEntity.mobInteract).
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5 45 0" >/dev/null
ctl wait 2 >/dev/null
ctl key shift down >/dev/null
ctl wait 2 >/dev/null
id=$(skull_id)
[ -n "$id" ] || fail "the placed skull has no entity id"
ctl interact-entity "$id" >/dev/null 2>&1 || true
ctl key shift up >/dev/null
ctl wait 2 >/dev/null
turned=$(selector_data "@e[type=$SKULL,limit=1]" Rotation)
turned_yaw=$(sed -e 's/^\[//' -e 's/,.*//' -e 's/[df]//g' <<<"$turned")
player_rotation=$(self_data Rotation)
player_yaw=$(sed -e 's/^\[//' -e 's/,.*//' -e 's/[df]//g' <<<"$player_rotation")
echo "  the trophy's rotation after a sneak click: '$turned' (the player's yaw '$player_yaw')"
[ -n "$turned_yaw" ] && [ -n "$player_yaw" ] \
    || fail "no rotation read (trophy '$turned', player '$player_rotation')"
[ "$turned_yaw" != "$placed_yaw" ] \
    || fail "the sneak click left the trophy's saved yaw unchanged ('$turned_yaw')"
awk -v a="$turned_yaw" -v b="$player_yaw" 'BEGIN { d=(a-b)%360; if (d<0) d=-d; if (d>180) d=360-d; exit !(d<1) }' \
    || fail "the trophy's yaw '$turned_yaw' is not the player's '$player_yaw'"
inv_before=$(inventory_totals)
ctl attack "$id" >/dev/null
ctl wait 4 >/dev/null
read_drop "$inv_before" || fail "the broken skull returned no item"
[ "$DROP_ID" = iceandfire:dragon_skull_fire ] \
    || fail "the broken skull returned '$DROP_ID', expected the skull item"
[ "$(skull_count)" = 0 ] || fail "the skull is still in the world after the break"
echo "  the broken trophy returned '$DROP_ID x$DROP_COUNT' and left no entity"
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: the trophy does not carry the
    # harvest's stage. It must fail; the run continues to the next inversion.
    if [ "$placed_stage" = 3 ]; then
        echo "  (selftest, must fail) (selftest: the inverted skull-stage expectation failed, as required)"
    else
        fail "SELFTEST: the placed skull did not carry the harvest's stage; the assertion cannot tell"
    fi
fi

echo "== O: a grown owned dragon is mounted by its player and steered =="
# DragonBaseEntity.java:1197-1207: an owned dragon with an EMPTY hand and no sneaking
# is mounted by its player once its stage is above 2 (stage 3 at 50 days). The jar has
# no saddle item, so a saddle in hand is the differential, not the mount. The rider's
# keys then drive it (travel:2080-2168). The mount is proven behaviourally: the same
# forward key moves a ridden dragon and no riderless one.
kill_dragons
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:item]" >/dev/null 2>&1 || true
ctl command "gamemode creative @s" >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
ctl wait 6 >/dev/null
uuid=$(player_uuid)
uuid=${uuid// /}
echo "  the player's uuid: $uuid"
[ -n "$uuid" ] || fail "could not read the player's UUID"
ctl command "summon $DRAGON $((X0)).5 $((FLOOR + 1)) 3.0 {AgeTicks:1200000,\"iceandfire:Tamed\":1b,\"iceandfire:Owner\":$uuid}" >/dev/null
ctl wait 2 >/dev/null
[ "$(dragon_count)" -ge 1 ] \
    || fail "the 50-day owned dragon did not summon: $(ctl entities 32 "$DRAGON" | jq -c '.entities')"
echo "  the 50-day owned dragon is at $(dragon_pos)"
# A non-empty hand is not the mount (upstream's stack.isEmpty()).
ctl command "item replace entity @s weapon.mainhand with minecraft:saddle 1" >/dev/null
ctl wait 2 >/dev/null
id=$(dragon_id)
ctl interact-entity "$id" >/dev/null 2>&1 || true
ctl wait 2 >/dev/null
ctl close >/dev/null 2>&1 || true
ctl wait 2 >/dev/null
echo "  after the saddle click: screen '$(ctl screen 2>/dev/null | jq -c '.name // .screen // .' 2>/dev/null | head -c 120)' RootVehicle '$(root_vehicle)'"
ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
ctl wait 2 >/dev/null
echo "  with a saddle in hand: not mounted"
# The empty-hand mount.
id=$(dragon_id)
reply=$(ctl interact-entity "$id" 2>&1) || fail "the mount interact-entity $id failed: $reply"
echo "  the mount click: $reply"
ctl wait 5 >/dev/null
mounted=$(root_vehicle)
echo "  after the mount click: screen '$(ctl screen 2>/dev/null | jq -c '.name // .screen // .' 2>/dev/null | head -c 120)' RootVehicle '$mounted' (the saved vehicle tree is a diagnostic, not the proof)"
# The proof: the rider's forward key moves the dragon.
at_before=$(dragon_pos)
ctl move forward 0.25 >/dev/null
ctl wait 2 >/dev/null
at_after=$(dragon_pos)
moved=$(horizontal_distance "$at_before" "$at_after")
awk -v d="$moved" 'BEGIN { exit !(d > 2) }' \
    || fail "the forward key moved the dragon only $moved blocks ($at_before -> $at_after): the mount did not take (try: ride @s mount @e[type=$DRAGON,limit=1])"
echo "  ridden forward 0.25 s: $at_before -> $at_after ($moved blocks)"
# Sneaking gets the rider off (Player.rideTick's wantsToStopRiding), and the same
# forward key then leaves the dragon where it was.
ctl move back 0.2 --sneak >/dev/null || true
ctl wait 4 >/dev/null
at_before=$(dragon_pos)
ctl move forward 0.25 >/dev/null
ctl wait 2 >/dev/null
at_after=$(dragon_pos)
still=$(horizontal_distance "$at_before" "$at_after")
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: the sneaking rider stays mounted and the
    # dragon keeps moving.
    if awk -v d="$still" 'BEGIN { exit !(d < 0.5) }'; then
        echo "  (selftest, must fail) (selftest: the inverted sneak-dismount expectation failed, as required)"
    else
        fail "SELFTEST: the dragon still moved ($still) after the sneak; the inversion cannot fail"
    fi
fi
awk -v d="$still" 'BEGIN { exit !(d < 0.5) }' \
    || fail "the dragon still moved $still blocks after the sneak-dismount"
echo "  after the sneak: the same forward key moved it $still blocks (dismounted)"
kill_dragons
ctl wait 6 >/dev/null

echo "== P: the rider's fire charge =="
# DragonBaseEntity.travel:2376-2380 with FireDragonEntity.riderShootFire:155-176:
# a strike while the player rides a grown fire dragon starts the jar's fire-charge
# animation, and the charge leaves on its 20th tick along the rider's look with a
# 0.0075 gaussian spread. The pin declares no mod projectile type, and a general
# entity has no renderer route, no motion and no projectile impact, so the charge
# is a fireball owned by the dragon (the jar's charge is a Fireball subclass
# anyway); the impact hook spends it for `attackDamageFire * stage` (2 x 3 = 6.0
# at 50 days).
kill_dragons
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:fireball]" >/dev/null 2>&1 || true
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:cow]" >/dev/null 2>&1 || true
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:iron_golem]" >/dev/null 2>&1 || true
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:pig]" >/dev/null 2>&1 || true
ctl command "gamemode creative @s" >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
ctl wait 6 >/dev/null
uuid=$(player_uuid); uuid=${uuid// /}
[ -n "$uuid" ] || fail "could not read the player's UUID"
ctl command "summon $DRAGON $((X0)).5 $((FLOOR + 1)) 3.0 {AgeTicks:1200000,\"iceandfire:Tamed\":1b,\"iceandfire:Owner\":$uuid}" >/dev/null
ctl wait 2 >/dev/null
ridden=$(dragon_id)
[ -n "$ridden" ] || fail "the ridden dragon did not summon: $(ctl entities 32 "$DRAGON" | jq -c '.entities')"
reply=$(ctl interact-entity "$ridden" 2>&1) || fail "the mount click failed: $reply"
ctl wait 4 >/dev/null
# The target golem, within reach and at the rider's height (its 2.7-block box
# covers the eye wherever the dragon's seat sits), frozen so it stays put: the
# strike that starts the second fuse lands on it. Behind the rider (-z), not
# ahead: the charge's area destruction (slice 12) would otherwise reach the
# egg row placed beside the arena at z 2-6.
ctl command "execute at @s run summon minecraft:iron_golem ~ ~ ~-2.5 {NoAI:1b,NoGravity:1b}" >/dev/null
ctl wait 2 >/dev/null
target=$(mob_id minecraft:iron_golem)
[ -n "$target" ] || fail "the target golem did not summon"
# The pig decoy, inside the strike's reach: the melee is spent on it.
ctl command "execute at @s run summon minecraft:pig ~2 ~ ~ {NoAI:1b,NoGravity:1b}" >/dev/null
ctl wait 4 >/dev/null
decoy=$(ctl entities 16 minecraft:pig | jq -r '.entities[0].id // empty')
[ -n "$decoy" ] || fail "the pig decoy did not summon"
echo "  dragon $ridden mounted; pig $decoy, target golem $target at $(mob_health_by minecraft:iron_golem "$target") health"
ctl look-at-entity "$decoy" >/dev/null
ctl wait 2 >/dev/null
ctl screenshot "$SHOTS/p-mount.png" >/dev/null

# P1: the launch vector is the rider's look at the shot tick, not the struck
# target's direction: strike the pig, then turn before the 20th tick.
ctl attack "$decoy" >/dev/null
ctl look 90 -45 >/dev/null
ctl wait 6 >/dev/null
rotation=$(selector_data "@s" Rotation)
yaw=$(printf '%s' "$rotation" | sed -n 's/^\[\([-0-9.]*\)f,.*/\1/p')
pitch=$(printf '%s' "$rotation" | sed -n 's/^\[[^,]*, *\([-0-9.]*\)f\]$/\1/p')
echo "  the rider's rotation: '$rotation' (yaw '$yaw', pitch '$pitch')"
motion=$(fireball_motion) || fail "no fireball appeared after the rider's strike"
echo "  the charge's motion: '$motion'"
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: the charge does not follow the look.
    if motion_matches_look "$(nbt_numbers "$motion")" "$yaw" "$pitch"; then
        echo "  (selftest, must fail) (selftest: the inverted charge-velocity expectation failed, as required)"
    else
        fail "SELFTEST: the charge's motion did not follow the rider's look; the inversion cannot tell"
    fi
fi
motion_matches_look "$(nbt_numbers "$motion")" "$yaw" "$pitch" \
    || fail "the charge's motion '$motion' does not point along the rider's look (yaw $yaw, pitch $pitch)"
ctl screenshot "$SHOTS/p-charge.png" >/dev/null
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:fireball]" >/dev/null 2>&1 || true
ctl wait 4 >/dev/null

# P2: the impact deals the jar's stage damage. The strike starts the fuse and
# hurts the golem once by the melee (1.0); the charge lands on it 20 ticks
# later, after the hurt cooldown, for the jar's 6.0: 100.0 -> 93.0.
prev=$(mob_health_by minecraft:iron_golem "$target")
ctl attack "$target" >/dev/null
drops=""
charge_seen=0
for i in $(seq 1 15); do
    ctl wait 1 >/dev/null
    now=$(mob_health_by minecraft:iron_golem "$target")
    if [ "$now" != "$prev" ]; then
        drops="$drops $(awk -v a="$prev" -v b="$now" 'BEGIN { printf "%.1f", a - b }')"
        prev=$now
    fi
    if [ "$(selector_exists "@e[type=minecraft:fireball]")" = 1 ]; then charge_seen=1; fi
done
echo "  the target's health steps after the strike:$drops (from 100.0); fireball seen in the window: $charge_seen"
charge_hits=$(printf '%s\n' "$drops" | tr ' ' '\n' | grep -cx '6.0' || true)
if [ "$SELFTEST" = 1 ]; then
    if [ "$charge_hits" = 1 ]; then
        echo "  (selftest, must fail) (selftest: the inverted charge-damage expectation failed, as required)"
    else
        fail "SELFTEST: no 6.0 charge step (drops:$drops); the inversion cannot tell"
    fi
fi
[ "$charge_hits" = 1 ] || fail "the charge dealt no 6.0 hit (drops:$drops)"
ctl wait 5 >/dev/null
[ "$(selector_exists "@e[type=minecraft:fireball]")" = 0 ] \
    || fail "the fireball is still in the world after its impact"
echo "  the charge was spent on the impact"

# P3: the differential - a strike with no rider starts no charge.
ctl move back 0.2 --sneak >/dev/null || true
ctl wait 6 >/dev/null
ctl command "execute at @s run tp @e[type=minecraft:pig,limit=1] ~2 ~ ~" >/dev/null
ctl wait 2 >/dev/null
reply=$(ctl attack "$decoy" 2>&1) || fail "the riderless strike failed: $reply"
ctl wait 25 >/dev/null
spawned=$(selector_exists "@e[type=minecraft:fireball]")
if [ "$SELFTEST" = 1 ]; then
    if [ "$spawned" = 0 ]; then
        echo "  (selftest, must fail) (selftest: the inverted riderless-strike expectation failed, as required)"
    else
        fail "SELFTEST: a riderless strike spawned a charge; the inversion cannot tell"
    fi
fi
[ "$spawned" = 0 ] || fail "a riderless strike spawned a charge"
echo "  a riderless strike spawned no charge"
kill_dragons
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:cow]" >/dev/null 2>&1 || true
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:pig]" >/dev/null 2>&1 || true
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:fireball]" >/dev/null 2>&1 || true
ctl wait 6 >/dev/null

echo "== Q: the charge's block-area destruction and fire =="
# DragonChargeEntity.onHit calls destroyAreaCharge on any impact
# (IafDragonDestructionManager.java:107-153): with mob griefing on, the cells around the
# impact are destroyed on a distance roll and then attacked with their PRE-destroy state
# (the jar passes the old BlockState), so a floor cell can be cleared and fire set above
# it on the jar's coin. The rider's charge is the port's own projectile (its engine
# owner is set at launch), so the leg mounts an owned 50-day dragon, fires one at a stone
# platform and reads the box around it: stone falls, fire appears, and the bedrock in the
# platform (one block from the impact, where the roll does reach) stays.
# The impact point lies on a block face, so the charge's exact cell at the hit is not
# stable to a block; the parsed counts of the box are the assertion.
region_counts() { # region_counts X1 Y1 Z1 X2 Y2 Z2 -> "stone<TAB>fire<TAB>bedrock"
    ctl blocks "$1" "$2" "$3" "$4" "$5" "$6" \
        | jq -r '[.counts["minecraft:stone"] // 0, .counts["minecraft:fire"] // 0, .counts["minecraft:bedrock"] // 0] | @tsv'
}
kill_dragons
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:fireball]" >/dev/null 2>&1 || true
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:pig]" >/dev/null 2>&1 || true
ctl command "gamemode creative @s" >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) -7.5" >/dev/null
ctl wait 6 >/dev/null
QX1=$((X0 + 1)); QX2=$((X0 + 11)); QY1=$((FLOOR - 1)); QY2=$((FLOOR + 4)); QZ1=-12; QZ2=-4
ctl command "execute in minecraft:the_end run fill $((X0 + 3)) $((FLOOR + 1)) $QZ1 $((X0 + 9)) $((FLOOR + 1)) $QZ2 minecraft:stone" >/dev/null
ctl command "execute in minecraft:the_end run setblock $((X0 + 4)) $((FLOOR + 1)) -8 minecraft:bedrock" >/dev/null
ctl wait 2 >/dev/null
uuid=$(player_uuid); uuid=${uuid// /}
[ -n "$uuid" ] || fail "could not read the player's UUID"
ctl command "summon $DRAGON $((X0)).5 $((FLOOR + 1)) -7.5 {AgeTicks:1200000,\"iceandfire:Tamed\":1b,\"iceandfire:Owner\":$uuid}" >/dev/null
ctl wait 2 >/dev/null
ridden=$(dragon_id)
[ -n "$ridden" ] || fail "the ridden dragon did not summon: $(ctl entities 32 "$DRAGON" | jq -c '.entities')"
reply=$(ctl interact-entity "$ridden" 2>&1) || fail "the mount click failed: $reply"
ctl wait 4 >/dev/null
ctl command "execute at @s run summon minecraft:pig ~-2 ~ ~ {NoAI:1b,NoGravity:1b}" >/dev/null
ctl wait 4 >/dev/null
decoy=$(ctl entities 16 minecraft:pig | jq -r '.entities[0].id // empty')
[ -n "$decoy" ] || fail "the pig decoy did not summon"
q_before=$(region_counts "$QX1" "$QY1" "$QZ1" "$QX2" "$QY2" "$QZ2")
q_stone_before=$(printf '%s\n' "$q_before" | cut -f1)
q_egg_before=$(block_of "$X0" "$((FLOOR + 1))" "$STONE_Z")
echo "  the stone egg before the charge: '$q_egg_before'"
# The strike needs the decoy under the crosshair: the mounted dragon hovers upward, so
# the decoy is put back beside the rider and aimed at right before the attack (the
# proven P-leg pattern). The error is captured, not discarded.
ctl command "execute at @s run tp @e[type=minecraft:pig,limit=1] ~-2 ~ ~" >/dev/null
ctl wait 2 >/dev/null
ctl look-at-entity "$decoy" >/dev/null
ctl wait 2 >/dev/null
reply=$(ctl attack "$decoy" 2>&1) || fail "the decoy strike failed: $reply"
# The strike turns the player toward the decoy; the shot uses the look at its
# 20th tick, so the platform is aimed at after the strike (the P1 pattern).
ctl look-at $((X0 + 5)).5 $((FLOOR + 1)) -7.5 >/dev/null
ctl wait 40 >/dev/null
q_after=$(region_counts "$QX1" "$QY1" "$QZ1" "$QX2" "$QY2" "$QZ2")
q_stone_after=$(printf '%s\n' "$q_after" | cut -f1)
q_fire=$(printf '%s\n' "$q_after" | cut -f2)
q_bedrock=$(printf '%s\n' "$q_after" | cut -f3)
echo "  the box around the platform: stone $q_stone_before -> $q_stone_after, fire $q_fire, bedrock $q_bedrock"
q_egg=$(block_of "$X0" "$((FLOOR + 1))" "$STONE_Z")
echo "  the stone egg beside the arena after the charge: '$q_egg'"
[ "$q_egg" = "$EGG_BLOCK" ] \
    || fail "the charge's area destroyed the stone egg at $X0,$((FLOOR + 1)),$STONE_Z ('$q_egg')"
ctl screenshot "$SHOTS/q-charge-area.png" >/dev/null
# The differential: the same strike with no rider starts no charge, so the box's stone
# is unchanged (the fire count is not compared: fire burns out on its own).
ctl move back 0.2 --sneak >/dev/null || true
ctl wait 6 >/dev/null
ctl command "execute at @s run tp @e[type=minecraft:pig,limit=1] ~2 ~ ~" >/dev/null
ctl wait 2 >/dev/null
q_diff_before=$(region_counts "$QX1" "$QY1" "$QZ1" "$QX2" "$QY2" "$QZ2" | cut -f1)
reply=$(ctl attack "$decoy" 2>&1) || fail "the riderless strike failed: $reply"
ctl wait 40 >/dev/null
q_diff_after=$(region_counts "$QX1" "$QY1" "$QZ1" "$QX2" "$QY2" "$QZ2" | cut -f1)
echo "  a riderless strike: stone $q_diff_before -> $q_diff_after"
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: the charge changed nothing. It must fail.
    if [ "$q_fire" -gt 0 ] && [ "$q_stone_after" -lt "$q_stone_before" ]; then
        echo "  (selftest, must fail) (selftest: the inverted charge-area expectation failed, as required)"
    else
        fail "SELFTEST: the charge changed nothing; the inversion cannot tell"
    fi
fi
[ "$q_stone_after" -lt "$q_stone_before" ] \
    || fail "the charge destroyed no stone ($q_stone_before -> $q_stone_after): the distance roll or the break check did not run"
[ "$q_fire" -gt 0 ] \
    || fail "the charge placed no fire above the platform (the jar sets it on a coin)"
[ "$q_bedrock" = 1 ] \
    || fail "the bedrock in the platform reads $q_bedrock, expected 1: blast resistance must spare it"
[ "$q_diff_after" = "$q_diff_before" ] \
    || fail "a riderless strike destroyed stone ($q_diff_before -> $q_diff_after); only the charge does"
echo "  the charge cleared stone in the box, set fire above it, spared the bedrock, and a riderless strike changed nothing"
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:fireball]" >/dev/null 2>&1 || true
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:pig]" >/dev/null 2>&1 || true
ctl command "execute in minecraft:the_end run fill $QX1 $((FLOOR + 1)) $QZ1 $QX2 $QY2 $QZ2 minecraft:air" >/dev/null
kill_dragons
ctl wait 6 >/dev/null

echo "== I: the age lives in AgeTicks, and a day boundary refreshes it =="
# Upstream keeps AgeTicks on the mob and refreshes its attributes every 24000 ticks
# (IafDragonLogic.java:196-199). Summoned just under a day, the 24000th tick must
# write the age back: the tag reads 24000, not the summoned 23995.
kill_dragons
ctl wait 10 >/dev/null
ctl command "gamemode creative @s" >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl wait 2 >/dev/null
ctl command "summon $DRAGON $((X0)).5 $((FLOOR + 1)) 3.5 {AgeTicks:23995}" >/dev/null
ctl wait 20 >/dev/null
[ "$(dragon_count)" -ge 1 ] \
    || fail "the summoned age dragon is gone: $(ctl entities 32 "$DRAGON" | jq -c '.entities')"
saved_age=$(data_value AgeTicks)
echo "  AgeTicks read back after crossing a day: '$saved_age' (summoned 23995, boundary 24000)"
[ "$saved_age" = 24000 ] \
    || fail "AgeTicks reads '$saved_age' after the day boundary, expected 24000: the age is not saved at the boundary"
# The same boundary must refresh the attribute bases (refreshDirtyAttributes:
# max_health round(20 + 3.84 * 1) = 24 at day 1).
grown_nbt=$(dragon_nbt)
case "$grown_nbt" in
    *'id: "minecraft:max_health", base: 24.0d'*) echo "  max_health refreshed to 24.0 at day 1" ;;
    *) fail "the day boundary did not refresh max_health to 24.0: '${grown_nbt:0:400}'" ;;
esac
kill_dragons
ctl wait 10 >/dev/null

echo "== D: the flame differential — stone does not incubate, magma does =="
kill_dragons
ctl command "gamemode creative @s" >/dev/null
ctl wait 4 >/dev/null
# The magma egg was placed at the start and ages while the run goes on, so a
# long run can find it already hatched (the hatch consumes the block): a fresh
# one is placed when the cell no longer holds an egg, or holds one near its
# hatch, so the differential is about the flame and not about how many ticks
# the earlier legs took.
age_now=$(age_of "$X0" "$((FLOOR + 1))" "$EGG_Z")
echo "  the magma egg before the differential: '$(block_of "$X0" "$((FLOOR + 1))" "$EGG_Z")' age '${age_now}'"
if [ -z "$age_now" ] || [ "$age_now" -gt 40 ]; then
    # An egg at 40+ is still there (only the hatch consumes it): clear the cell
    # first, or the placement is refused (`holds iceandfire:dragon_egg; break
    # it first`, measured in run 51004005506 at age 41).
    ctl command "execute in minecraft:the_end run setblock $X0 $((FLOOR + 1)) $EGG_Z minecraft:air" >/dev/null
    ctl command "clear @s" >/dev/null
    ctl give "$EGG_ITEM" 1 >/dev/null
    ctl wait 4 >/dev/null
    place_egg "$EGG_Z" $((EGG_Z - 1))
    echo "  a fresh magma egg was placed (the earlier one was gone or near its hatch)"
fi
ctl wait 300 >/dev/null
stone_age=$(age_of "$X0" "$((FLOOR + 1))" "$STONE_Z")
magma_age=$(age_of "$X0" "$((FLOOR + 1))" "$EGG_Z")
echo "  after ~300 more ticks: egg on stone age $stone_age, egg on magma age $magma_age"
[ "$stone_age" = 0 ] || fail "the egg on stone aged to $stone_age; only a flame incubates an egg"
[ -n "$magma_age" ] && [ "$magma_age" -ge 2 ] \
    || fail "the egg on magma is at age '$magma_age' after 300 ticks, expected at least 2"

echo "== F: the egg block's loot table drops the egg item, with a vanilla block as the control =="
# A broken block's drop is its loot table, and a table that rolls nothing shows only when it is
# used: the vanilla barrel broken beside the egg proves the harness can drop anything at all.
ctl command "gamemode survival @s" >/dev/null
ctl command "clear @s" >/dev/null
ctl wait 4 >/dev/null
ctl command "execute in minecraft:the_end run setblock $X0 $((FLOOR + 1)) $((LOOT_Z + 2)) minecraft:barrel" >/dev/null
ctl wait 6 >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) $((LOOT_Z + 1)).5" >/dev/null
ctl wait 4 >/dev/null
# The break needs the block under the crosshair (a later leg may have turned the view).
ctl look-at "$((X0)).5" "$((FLOOR + 1)).5" "$((LOOT_Z + 2)).5" >/dev/null
ctl wait 2 >/dev/null
reply=$(ctl break "$X0" "$((FLOOR + 1))" $((LOOT_Z + 2))) || fail "cannot break the control barrel: $reply"
echo "  vanilla barrel: $(jq -c '.drops' <<<"$reply")"
got=$(jq -r '.drops["minecraft:barrel"] // 0' <<<"$reply")
[ "$got" -ge 1 ] || fail "the vanilla control block dropped $got of itself: $reply"
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) $((LOOT_Z + 2)).5" >/dev/null
ctl wait 4 >/dev/null
ctl look-at "$((X0)).5" "$((FLOOR + 1)).5" "$LOOT_Z.5" >/dev/null
ctl wait 2 >/dev/null
reply=$(ctl break "$X0" "$((FLOOR + 1))" "$LOOT_Z") || fail "cannot break the egg block: $reply"
echo "  $EGG_BLOCK: $(jq -c '.drops' <<<"$reply")"
[ "$(block_of "$X0" "$((FLOOR + 1))" "$LOOT_Z")" = "minecraft:air" ] \
    || fail "the mined egg block is still there: $(ctl block "$X0" "$((FLOOR + 1))" "$LOOT_Z")"
drops=$(jq -r --arg d "$EGG_ITEM" '.drops[$d] // 0' <<<"$reply")
[ "$drops" -ge 1 ] || fail "the egg block dropped $drops $EGG_ITEM, expected one (its 26.3 loot table)"
# The static half of the same claim: no carried recipe or loot table is in the 1.21.1 dialect.
# Checked from the port's data/ tree, not the .hmod: the hosted branch carries the source
# (the package is built by the launcher, not shipped in the repo).
python3 "$PORT/tools/data_shape.py" --data "$PORT/data" || fail "a carried table is in the 1.21.1 dialect (see above)"
ctl command "gamemode creative @s" >/dev/null
ctl wait 4 >/dev/null

echo "== E: the magma egg hatches into one tamed, owned fire dragon =="
# 7,200 ticks of flame: the port's own chain (20-tick arming + 72 steps of 100 ticks).
waited=0
while [ "$waited" -lt 7800 ]; do
    ctl wait 200 >/dev/null
    waited=$((waited + 200))
    age=$(age_of "$X0" "$((FLOOR + 1))" "$EGG_Z")
    if [ -z "$age" ]; then
        break
    fi
    if [ $((waited % 2000)) -eq 0 ]; then
        echo "  $waited ticks: egg age $age"
    fi
done
hatched_block=$(block_of "$X0" "$((FLOOR + 1))" "$EGG_Z")
[ "$hatched_block" = "minecraft:air" ] \
    || fail "the egg block is '$hatched_block' after $waited ticks, expected air (hatched)"
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl wait 10 >/dev/null
echo "  dragons at the hatch: $(ctl entities 48 "$DRAGON" | jq -c '[.entities[] | select(.type == "iceandfire:fire_dragon") | {id, distance, health}]')"
count=$(dragon_count)
[ "$count" -ge 1 ] || fail "no $DRAGON at the hatched egg: $(ctl entities 48 "$DRAGON" | jq -c '.entities')"
hp=$(dragon_health)
echo "  hatched dragon health: $hp"
awk -v h="$hp" 'BEGIN { exit !(h > 19.9 && h < 20.1) }' \
    || fail "the hatched dragon has $hp health, expected 20.0 (the jar's age-0 attribute)"
nbt=$(dragon_nbt)
case "$nbt" in
    *'"iceandfire:Tamed": 1b'*) echo "  iceandfire:Tamed: 1b" ;;
    *) fail "the hatched dragon is not tamed (no iceandfire:Tamed 1b): '${nbt:0:600}'" ;;
esac
case "$nbt" in
    *'"iceandfire:Owner": [I;'*) echo "  iceandfire:Owner: [I; ...]" ;;
    *) fail "the hatched dragon has no iceandfire:Owner int-array tag: '${nbt:0:600}'" ;;
esac
case "$nbt" in
    *'Hunger: 50'*) echo "  Hunger: 50 (the hatch's setHunger(50))" ;;
    *) fail "the hatched dragon does not carry Hunger 50: '${nbt:0:600}'" ;;
esac

echo "== L: the dragon's hunger falls one point per hungerTickRate and clamps at 0 =="
# IafDragonLogic.java:202-205: every 3000 ticks (hungerTickRate) a dragon above 0
# loses one point; DragonBaseEntity.setHunger clamps to 0..100. The 2800-tick read is
# the differential before the boundary, the fresh 0-hunger dragon the clamp control.
kill_dragons
ctl command "gamemode creative @s" >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl wait 2 >/dev/null
ctl command "summon $DRAGON $((X0)).5 $((FLOOR + 1)) 3.5 {Hunger:2}" >/dev/null
ctl wait 5 >/dev/null
[ "$(dragon_count)" -ge 1 ] || fail "the hunger dragon did not summon: $(ctl entities 32 "$DRAGON" | jq -c '.entities')"
start=$(data_value Hunger)
echo "  Hunger read back: '$start' (summoned 2)"
[ "$start" = 2 ] || fail "the summoned dragon reads Hunger '$start', expected 2"
ctl wait 2800 >/dev/null
mid=$(data_value Hunger)
echo "  Hunger at ~2800 ticks: '$mid' (nothing yet: the loss is on the 3000th)"
[ "$mid" = 2 ] || fail "Hunger fell to '$mid' before the 3000th tick"
ctl wait 400 >/dev/null
low=$(data_value Hunger)
echo "  Hunger after ~3200 ticks: '$low' (one loss)"
[ "$low" = 1 ] || fail "Hunger is '$low' after 3200 ticks, expected 1 (one loss)"
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: hunger falls before its 3000th tick. It must
    # fail; the run continues so the other inversions are exercised too.
    if [ "$mid" = 2 ]; then
        echo "  (selftest, must fail) (selftest: the inverted early-hunger expectation failed, as required)"
    else
        fail "SELFTEST: Hunger already read '$mid' at ~2800 ticks; the boundary assertion cannot tell"
    fi
fi
kill_dragons
ctl command "summon $DRAGON $((X0)).5 $((FLOOR + 1)) 3.5 {Hunger:0}" >/dev/null
ctl wait 5 >/dev/null
[ "$(dragon_count)" -ge 1 ] || fail "the zero-hunger dragon did not summon"
ctl wait 3200 >/dev/null
empty=$(data_value Hunger)
echo "  Hunger after 3200 ticks from 0: '$empty' (clamped)"
[ "$empty" = 0 ] || fail "Hunger went to '$empty' below zero"
kill_dragons

echo "== H: a grown dragon bites for its grown ATTACK_DAMAGE =="
# The differential to leg A: the same bite from the same dragon type, one at age 0
# (ATTACK_DAMAGE 1) and one at 50 days (round(1 + 17/125*50) = 8). A port that ignores
# the age takes 1.0 from both.
kill_dragons
ctl wait 10 >/dev/null
# The summon's seed is read while the player is creative: a bite during the slow
# data reads cannot change the health series below.
ctl command "gamemode creative @s" >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
# A wall between them keeps the breath's entity half (line-of-sight gated, leg K) out of
# this series; the bite is distance-only, so it still lands through it.
ctl command "execute in minecraft:the_end run fill $((X0 - 2)) $((FLOOR + 1)) 1 $((X0 + 2)) $((FLOOR + 4)) 1 minecraft:stone" >/dev/null
ctl wait 6 >/dev/null
ctl command "summon $DRAGON $((X0)).5 $((FLOOR + 1)) 6.5 {AgeTicks:1200000}" >/dev/null
ctl wait 2 >/dev/null
[ "$(dragon_count)" -ge 1 ] \
    || fail "the grown dragon did not summon: $(ctl entities 32 "$DRAGON" | jq -c '.entities')"
# What the summon was seeded with: the tag the port read, and the refreshed
# max_health attribute (round(20 + 3.84 * 50) = 212 at 50 days).
grown_age=$(data_value AgeTicks)
grown_max=$(data_reply | grep -o 'max_health", base: [0-9.]*d' | head -1)
echo "  the grown summon: AgeTicks '$grown_age' (>= 1200000), $grown_max (expect 212.0d)"
ctl command "gamemode survival @s" >/dev/null
ctl command "gamerule natural_health_regeneration false" >/dev/null
# The 50-day dragon also breathes (leg J), and its fire would read as 1.0 health
# steps between the bites: fire resistance keeps this leg about the bite alone.
ctl command "effect give @s minecraft:fire_resistance 600 0 true" >/dev/null
# The data reads above take long enough for bites to land: start the series from
# full health so the measured drop is one whole bite, not a killing blow.
ctl command "effect give @s minecraft:instant_health 1 5 true" >/dev/null
ctl wait 2 >/dev/null
before=$(health)
# A bite may land between the heal and this read: the series only needs a
# survivable start, so the next measured drop is one whole bite.
awk -v h="$before" 'BEGIN { exit !(h > 8.0) }' \
    || fail "the player is at $before before the grown series, expected a healed start above 8.0"
grown_first=""
grown_series=$before
prev=$before
for _ in $(seq 1 18); do
    ctl wait 5 >/dev/null
    now=$(health)
    grown_series="$grown_series $now"
    if [ "$now" != "$prev" ]; then grown_first="$prev->$now"; break; fi
done
echo "  grown health series: $grown_series"
kill_dragons
ctl command "execute in minecraft:the_end run fill $((X0 - 2)) $((FLOOR + 1)) 1 $((X0 + 2)) $((FLOOR + 4)) 1 minecraft:air" >/dev/null
ctl wait 5 >/dev/null
echo "  grown (50 days) first bite: '${grown_first:- none}' (the age-0 dragon's was 1.0)"
[ -n "$grown_first" ] || fail "the grown dragon never bit the player"
grown_step=$(awk -v f="$grown_first" 'BEGIN { split(f, a, "->"); printf "%.1f", a[1] - a[2] }')
[ "$grown_step" = "8.0" ] \
    || fail "the grown dragon's first bite was $grown_first, expected exactly 8.0 (round(1 + 17/125*50))"
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: the grown dragon bites for the age-0 1.0.
    if [ "$grown_step" = "1.0" ]; then
        fail "SELFTEST: the grown dragon's bite was the age-0 1.0; the age assertion cannot tell grown from newborn"
    fi
    echo "  (selftest, must fail) (selftest: the inverted grown-damage expectation failed, as required)"
fi

echo "== J: the breath weapon burns a grown dragon's cone, a newborn's does not =="
# The breath is capped at getAgeInDays() * maxBreathTimeMul ticks (IafDragonLogic.java:284):
# 0 for a newborn (it never gets past the 20 ticks a breath needs to reach the world,
# isActuallyBreathingFire) and 100 at 50 days. The dragon bites the player meanwhile, so
# the player wears resistance; the assertions are the blocks, not the health.
kill_dragons
ctl wait 10 >/dev/null
ctl command "gamemode survival @s" >/dev/null
ctl command "effect give @s minecraft:resistance 600 255 true" >/dev/null
# The breath now also hits the player: give the room to survive two long rounds
# (the assertions here are the blocks, not the health).
ctl command "attribute @s minecraft:max_health base set 500" >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl wait 4 >/dev/null
# The leaves around the player: two columns at x ± 1 (10 leaves), beside the
# dragon→player line so the target stays visible (a ring between them would block
# the sight the full-progress breath needs) and inside the 3x3x3 the breath attacks even
# at the smallest jitter (the target x is jittered ±1.5, so ±2 was often outside).
ring_fill() { # ring_fill BLOCK [REPLACE] -> the total blocks the two fills wrote
    local total=0 part
    for part in \
        "$((X0 - 1)) $((FLOOR + 1)) -2 $((X0 - 1)) $((FLOOR + 1)) 2" \
        "$((X0 + 1)) $((FLOOR + 1)) -2 $((X0 + 1)) $((FLOOR + 1)) 2"; do
        # shellcheck disable=SC2086
        total=$((total + $(fill_count $part "$1" ${2:-})))
    done
    echo "$total"
}
# One breath round: a fresh leaves ring around the player, the dragon summoned at 6.5,
# 200 ticks (two cap windows: 100 ticks each plus the 40-tick refill), then the fires and
# the remaining leaves counted. The count boxes cover the breath's 3x3x3 around a target
# jittered by ±1.5.
breath_round() { # breath_round SUMMON_NBT LABEL -> sets FIRES, LEAVES_LEFT
    local label=$2
    kill_dragons
    ctl wait 10 >/dev/null
    fill_count $((X0 - 6)) $((FLOOR + 1)) -6 $((X0 + 6)) $((FLOOR + 6)) 10 minecraft:air minecraft:fire >/dev/null
    # persistent leaves: plain /fill leaves decay on random ticks, which would read
    # as burned ones
    ring_fill "minecraft:oak_leaves[persistent=true]" >/dev/null
    ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
    ctl command "effect give @s minecraft:instant_health 1 5 true" >/dev/null
    ctl command "effect give @s minecraft:resistance 600 255 true" >/dev/null
    ctl command "effect give @s minecraft:fire_resistance 600 0 true" >/dev/null
    ctl command "summon $DRAGON $((X0)).5 $((FLOOR + 1)) 6.5 $1" >/dev/null
    # Hits knock the player back; a re-anchor each second keeps them (and the ring)
    # where the breath aims.
    local i
    for i in $(seq 1 20); do
        ctl wait 10 >/dev/null
        ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
    done
    in_arena "$label" "$(player_pos)"
    FIRES=$(fill_count $((X0 - 6)) $((FLOOR + 1)) -6 $((X0 + 6)) $((FLOOR + 6)) 10 minecraft:air minecraft:fire)
    LEAVES_LEFT=$(ring_fill minecraft:air minecraft:oak_leaves)
    echo "  $label: fires $FIRES, leaves left $LEAVES_LEFT of 10"
}
# The newborn first: its round must see a clean arena (a grown round's late fires
# could otherwise ignite one of its leaves after the round's own fire clear).
breath_round "" "newborn"
newborn_fires=$FIRES
newborn_leaves=$LEAVES_LEFT
[ "$newborn_fires" -eq 0 ] \
    || fail "the newborn dragon's breath placed $newborn_fires fire(s); its cap is 0 ticks"
[ "$newborn_leaves" -eq 10 ] \
    || fail "the newborn dragon burned $((10 - newborn_leaves)) leaves; its cap is 0 ticks"
breath_round "{AgeTicks:1200000}" "grown (50 days)"
grown_fires=$FIRES
grown_leaves=$LEAVES_LEFT
[ "$grown_fires" -gt 0 ] \
    || fail "the 50-day dragon's breath placed no fire in 130 ticks (the breath never reached the world)"
[ "$grown_leaves" -lt 10 ] \
    || fail "the 50-day dragon's breath burned no leaves (all 10 are left)"
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: a newborn dragon's breath burns too. It must
    # fail; the run continues so the other inversions are exercised as well.
    if [ "$newborn_fires" -eq 0 ] && [ "$newborn_leaves" -eq 10 ]; then
        echo "  (selftest, must fail) (selftest: the inverted newborn assertion failed, as required)"
    else
        fail "SELFTEST: the newborn differential did not trip (fires $newborn_fires, leaves $newborn_leaves)"
    fi
fi

echo "== K: the breath damages and ignites a seen target; a walled one is spared =="
# The entity half of destroyAreaBreath (IafDragonDestructionManager.java:86-103): after the
# block loop and whatever mobGriefing says, every living entity in
# AABB(center +/- damageRadius) that is not the dragon or its team and that the dragon can
# see takes stage*attackDamageFire (3*2 = 6.0 at 50 days) and a fire dragon's target is
# ignited for 5 + stage*5 = 20 s (400 fire ticks). The walled player is the
# hasLineOfSight differential, the newborn dragon (cap 0 ticks) the breath differential.
kill_dragons
ctl wait 10 >/dev/null
# Clear leg J's fire blocks FIRST, then burn off the fire they left on the player: standing
# in one re-ignites, so a wait with the fires still there never clears the tag.
fill_count $((X0 - 6)) $((FLOOR + 1)) -6 $((X0 + 6)) $((FLOOR + 6)) 10 minecraft:air minecraft:fire >/dev/null
ctl command "effect give @s minecraft:fire_resistance 600 0 true" >/dev/null
ctl wait 420 >/dev/null
# The breath takes 6.0 from a grown dragon many times over one window: give the player the
# room to survive it, so the series reads drops, not a death.
ctl command "attribute @s minecraft:max_health base set 2000" >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
# The hit knockback slides the player away from the dragon (measured ~20 blocks in one
# round): extend the arena along that drift and patch it with slabs, so nothing can fall
# off the floor edge and no block fire can sit in the player's cell (see the round below).
ctl command "execute in minecraft:the_end run fill $((X0 - 6)) $FLOOR -34 $((X0 + 6)) $FLOOR -10 minecraft:stone" >/dev/null
ctl command "execute in minecraft:the_end run fill $((X0 - 6)) $((FLOOR + 1)) -34 $((X0 + 6)) $((FLOOR + 6)) 10 minecraft:air" >/dev/null
ctl command "execute in minecraft:the_end run fill $((X0 - 4)) $FLOOR -32 $((X0 + 4)) $FLOOR 4 minecraft:stone_slab[type=bottom]" >/dev/null
# The hits knock the player back hard (measured 2026-12-21: a 50-day ice dragon's
# 7.5 hit slid one 52 blocks off the floor's edge into the void); a back wall
# bounds the drift. The dragon stays on the +z side, so no sight line crosses it.
ctl command "execute in minecraft:the_end run fill $((X0 - 4)) $((FLOOR + 1)) -8 $((X0 + 4)) $((FLOOR + 6)) -8 minecraft:stone" >/dev/null

# One breath-damage round: WALL(0|1) SUMMON_NBT LABEL [TICKS] [TYPE] [PRE_BURN(0|1)]
# -> sets BREATH_DROPS and FIRE_AFTER. The type is the dragon's id (the ice dragon's
# breath is the same geometry with its own damage), and pre_burn sets the player alight
# first: the jar's ice FROZEN effect clears that fire (the port clears it once), so a
# pre-burned round must end unburnt.
# No /tp runs inside the measured series: a teleport renews the hurt invulnerability and
# would absorb every hit (measured 2026-12-17: every round read no health change). The hit
# knockback slides the player away from the dragon instead, so the floor is extended and
# patched with slabs along that drift by the caller: a slab is not a full-cube render
# block, attackBlock never places fire in the player's cell, and the Fire read can only
# come from the jar's ignite call.
breath_damage_round() {
    local wall=$1 nbt=$2 label=$3 ticks=${4:-170} type=${5:-$DRAGON}
    local pre_burn=${6:-0}
    kill_dragons "$type"
    ctl wait 10 >/dev/null
    fill_count $((X0 - 6)) $((FLOOR + 1)) -34 $((X0 + 6)) $((FLOOR + 6)) 10 minecraft:air minecraft:fire >/dev/null
    if [ "$wall" = 1 ]; then
        # A one-cell pocket around the player: the line of sight is blocked from every
        # direction (the hurt knockback cannot slide them out of it either), while the
        # distance-only bite still lands.
        ctl command "execute in minecraft:the_end run fill $((X0 - 1)) $((FLOOR + 1)) -1 $((X0 + 1)) $((FLOOR + 3)) 1 minecraft:stone" >/dev/null
        ctl command "execute in minecraft:the_end run fill $X0 $((FLOOR + 1)) 0 $X0 $((FLOOR + 2)) 0 minecraft:air" >/dev/null
    fi
    ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
    # A creative or dead player refuses every hurt (the API answers false): pin survival.
    ctl command "gamemode survival @s" >/dev/null
    ctl command "effect clear @s" >/dev/null
    ctl command "effect give @s minecraft:instant_health 1 10 true" >/dev/null
    # The tp's own invulnerability window (if any) must be over before the series starts.
    ctl wait 25 >/dev/null
    local baseline mode hp
    mode=$(self_data playerGameType)
    hp=$(self_data Health)
    case "$hp" in 0.0f | 0f) fail "the player is dead (Health '$hp') before the '$label' round" ;; esac
    [ "$mode" = 0 ] || fail "the player is not in survival (playerGameType '$mode') before the '$label' round"
    baseline=$(fire_ticks)
    if [ "$pre_burn" = 1 ]; then
        [ "$baseline" -gt 0 ] \
            || fail "the player was not burning ($baseline ticks) before the '$label' round: the extinguish read would be vacuous"
    else
        [ "$baseline" = 0 ] \
            || fail "the player was still burning ($baseline ticks) before the '$label' round: the round's fire read would not be the breath's"
    fi
    ctl command "summon $type $((X0)).5 $((FLOOR + 1)) 6.5 $nbt" >/dev/null
    # One read per tick, so a hit is never merged with the burning tick.
    DROPS=""
    local prev now drop i
    prev=$(health)
    for i in $(seq 1 "$ticks"); do
        ctl wait 1 >/dev/null
        now=$(health)
        if [ "$now" != "$prev" ]; then
            drop=$(awk -v a="$prev" -v b="$now" 'BEGIN { printf "%.1f", a - b }')
            case "$drop" in -*) ;; *) DROPS="$DROPS $drop" ;; esac
            prev=$now
        fi
    done
    in_arena "$label" "$(player_pos)"
    FIRE_AFTER=$(fire_ticks)
    BREATH_DROPS=$(printf '%s\n' "$DROPS" | tr ' ' '\n' \
        | awk 'NF == 1 { printf "%.1f ", $1 }')
    local pos fx fz
    pos=$(player_pos)
    fx=$(printf '%s\n' "$pos" | sed -n 's/^\[\([0-9.-]*\)d,.*/\1/p')
    fz=$(printf '%s\n' "$pos" | sed -n 's/^\[[^,]*, [^,]*, \([0-9.-]*\)d\]$/\1/p')
    fx=$(awk -v x="$fx" 'BEGIN { printf "%d", (x >= 0 ? int(x) : int(x) - 1) }')
    fz=$(awk -v z="$fz" 'BEGIN { printf "%d", (z >= 0 ? int(z) : int(z) - 1) }')
    echo "  $label: drops ${BREATH_DROPS:-none}, fire $FIRE_AFTER, mode $mode, health $hp -> $(health), at $pos"
    kill_dragons "$type"
    if [ "$wall" = 1 ]; then
        ctl command "execute in minecraft:the_end run fill $((X0 - 1)) $((FLOOR + 1)) -1 $((X0 + 1)) $((FLOOR + 3)) 1 minecraft:air" >/dev/null
    fi
    ctl wait 2 >/dev/null
    ctl blocks $((fx - 2)) $((FLOOR - 1)) $((fz - 2)) $((fx + 2)) $((FLOOR + 3)) $((fz + 2)) 2>/dev/null \
        | grep -q 'minecraft:fire' \
        && fail "the arena was dirty: fire within 2 blocks of the player, so the fire read is not the ignite call's"
    true
}
has_breath_drop() { printf ' %s ' "$BREATH_DROPS" | grep -q " ${1:-6\.0} "; }

breath_damage_round 0 "" "newborn"
newborn_drops=$BREATH_DROPS
newborn_fire=$FIRE_AFTER
if has_breath_drop; then newborn_hit=1; else newborn_hit=0; fi
[ "$newborn_hit" = 0 ] \
    || fail "the newborn dragon's breath dealt its 6.0 ($newborn_drops); its cap is 0 ticks"
[ "$newborn_fire" = 0 ] \
    || fail "the newborn dragon ignited the player ($newborn_fire ticks); its cap is 0 ticks"

breath_damage_round 1 "{AgeTicks:1200000}" "grown (50 days), walled" 120
walled_drops=$BREATH_DROPS
walled_fire=$FIRE_AFTER
if has_breath_drop; then walled_hit=1; else walled_hit=0; fi
[ "$walled_hit" = 0 ] \
    || fail "the 50-day dragon's breath reached through a wall ($walled_drops); hasLineOfSight must stop it"
[ "$walled_fire" = 0 ] \
    || fail "the 50-day dragon ignited a player behind a wall ($walled_fire ticks)"

# The ice half of the same entity rule: the ice dragon's breath takes
# stage * attackDamageIce (3 * 2.5 = 7.5 at 50 days) from a seen player.
breath_damage_round 0 "{AgeTicks:1200000}" "grown (50 days), ice, seen" 170 "$ICE"
ice_drops=$BREATH_DROPS
if ! has_breath_drop 7.5; then
    fail "the 50-day ice dragon's breath never dealt its 7.5 to a seen player (drops ${ice_drops:-none})"
fi
# And the ice breath clears the seen target's fire: the jar's FROZEN effect does it each
# tick (FrozenStatusEffect.applyEffectTick); this pin cannot register a new mob effect, so
# the port clears it once. The pin refuses a player data write ("Unable to modify player
# data"), so the player is set alight the game's own way - standing in a fire block on
# a full floor block (a fire on the round's slab floor does not survive) - and the round
# (which clears fire blocks first) must end unburnt; the fire dragon's round below ends
# ignited, the differential between the two elements. The earlier round's knockback
# leaves the player at the drift wall, so they are moved first.
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 5.5" >/dev/null
ctl command "execute in minecraft:the_end run setblock $X0 $((FLOOR + 1)) 5 minecraft:fire" >/dev/null
ctl wait 20 >/dev/null
ctl command "execute in minecraft:the_end run setblock $X0 $((FLOOR + 1)) 5 minecraft:air" >/dev/null
breath_damage_round 0 "{AgeTicks:1200000}" "grown (50 days), ice, pre-burned" 120 "$ICE" 1
[ "$FIRE_AFTER" = 0 ] \
    || fail "the ice dragon left its seen target burning ($FIRE_AFTER ticks); the jar's FROZEN effect clears it"

breath_damage_round 0 "{AgeTicks:1200000}" "grown (50 days), seen"
grown_drops=$BREATH_DROPS
grown_fire=$FIRE_AFTER
if ! has_breath_drop; then
    # The one question this leaves: why did the jar's hurt not land? The compound says
    # whether the player was hurtable (mode, Health, HurtTime, Invulnerable) at all.
    self_data "" >&2 || true
    fail "the 50-day dragon's breath never dealt its 6.0 to a seen player (drops ${grown_drops:-none})"
fi
[ "$grown_fire" -gt 0 ] \
    || fail "the 50-day dragon's breath did not ignite the seen player (fire $grown_fire)"

if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: the walled player is damaged too. It must fail.
    if [ "$walled_hit" = 0 ]; then
        echo "  (selftest, must fail)"
        echo "  (selftest, must fail) (selftest: the inverted walled-breath assertion failed, as required)"
    else
        fail "SELFTEST: the walled player was damaged through the wall; the inversion cannot fail"
    fi
fi
# The damage rounds are over: clear the drift wall before the ring rounds.
ctl command "execute in minecraft:the_end run fill $((X0 - 4)) $((FLOOR + 1)) -8 $((X0 + 4)) $((FLOOR + 6)) -8 minecraft:air" >/dev/null

echo "== U: the ice breath freezes water while the fire breath keeps it and burns =="
# destroyAreaBreath's block half branches on the dragon's type
# (IafDragonDestructionManager.attackBlock): transformBlockIce turns water into ice
# (:308-309), burns the same plants to air and keeps fire (fire is not in its
# transform); transformBlockFire leaves water alone and places fire. The ring: a water
# row in the floor at x-1, fire on netherrack at x+1, both inside the breath's 3x3x3
# around the target. Netherrack keeps the fire alight, so the fire count is the
# breath's, not the fire's own burnout.
count_cells() { # count_cells X Y Z1 Z2 BLOCK -> cells of BLOCK in the row
    local x=$1 y=$2 z1=$3 z2=$4 want=$5 z n=0
    for z in $(seq "$z1" "$z2"); do
        [ "$(block_of "$x" "$y" "$z")" = "$want" ] && n=$((n + 1))
    done
    echo "$n"
}
ring_reset() {
    ctl command "execute in minecraft:the_end run fill $((X0 - 6)) $FLOOR -6 $((X0 + 6)) $FLOOR 6 minecraft:stone" >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 - 6)) $((FLOOR + 1)) -6 $((X0 + 6)) $((FLOOR + 6)) 6 minecraft:air" >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 - 1)) $FLOOR -1 $((X0 - 1)) $FLOOR 1 minecraft:water" >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 + 1)) $FLOOR -1 $((X0 + 1)) $FLOOR 1 minecraft:netherrack" >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 + 1)) $((FLOOR + 1)) -1 $((X0 + 1)) $((FLOOR + 1)) 1 minecraft:fire" >/dev/null
    ctl wait 4 >/dev/null
}
# One ring round: TYPE SUMMON_NBT LABEL -> sets RING_WATER, RING_ICE, RING_FIRE
ring_round() {
    local type=$1 nbt=$2 label=$3 i water_before fire_before
    kill_dragons
    kill_dragons "$ICE"
    ctl wait 10 >/dev/null
    ring_reset
    water_before=$(count_cells $((X0 - 1)) $FLOOR -1 1 minecraft:water)
    fire_before=$(count_cells $((X0 + 1)) $((FLOOR + 1)) -1 1 minecraft:fire)
    [ "$water_before" = 3 ] || fail "the ring's water is $water_before cells, expected 3"
    [ "$fire_before" = 3 ] || fail "the ring's fire is $fire_before cells, expected 3"
    ctl command "gamemode survival @s" >/dev/null
    ctl command "attribute @s minecraft:max_health base set 2000" >/dev/null
    ctl command "effect clear @s" >/dev/null 2>&1 || true
    ctl command "effect give @s minecraft:instant_health 1 10 true" >/dev/null
    ctl command "effect give @s minecraft:resistance 600 255 true" >/dev/null
    ctl command "effect give @s minecraft:fire_resistance 600 0 true" >/dev/null
    ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
    ctl command "summon $type $((X0)).5 $((FLOOR + 1)) 6.5 $nbt" >/dev/null
    for i in $(seq 1 20); do
        ctl wait 10 >/dev/null
        ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
    done
    in_arena "$label" "$(player_pos)"
    RING_WATER=$(count_cells $((X0 - 1)) $FLOOR -1 1 minecraft:water)
    RING_ICE=$(count_cells $((X0 - 1)) $FLOOR -1 1 minecraft:ice)
    # The ice breath may cap a fire cell with its elemental block (attackBlock places
    # it above a solid cell on one roll in nine), so count those before clearing fire.
    RING_SPIKES=0
    local z
    for z in -1 0 1; do
        [ "$(block_of $((X0 + 1)) $((FLOOR + 1)) "$z")" = "iceandfire:dragon_ice_spikes" ] \
            && RING_SPIKES=$((RING_SPIKES + 1))
    done
    # Counts and clears every fire of the arena, as leg J does.
    RING_FIRE=$(fill_count $((X0 - 6)) $((FLOOR + 1)) -6 $((X0 + 6)) $((FLOOR + 6)) 10 minecraft:air minecraft:fire)
    echo "  $label ring: water $water_before->$RING_WATER, ice ->$RING_ICE, fire $fire_before->$RING_FIRE, spikes ->$RING_SPIKES"
}

ring_round "$ICE" "{AgeTicks:1200000}" "ice dragon (50 days)"
ice_ring_water=$RING_WATER
[ "$RING_ICE" = 3 ] || fail "the ice breath froze $RING_ICE of the ring's 3 water cells"
[ "$ice_ring_water" = 0 ] || fail "the ice breath left $ice_ring_water water cells"
# The jar's ice transform does not extinguish fire (`transformBlockIce` keeps it):
# each of the three pre-placed fires is still there (or was capped by the ice spike the
# same attackBlock placed above it) and none was added.
[ "$((RING_FIRE + RING_SPIKES))" = 3 ] \
    || fail "the ice breath changed the fire ring to $RING_FIRE fire + $RING_SPIKES spikes (expected the 3 placed ones: the ice transform keeps fire)"
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: the ice breath leaves the water. It must fail.
    if [ "$ice_ring_water" = 0 ]; then
        echo "  (selftest, must fail) (selftest: the inverted ice-freeze expectation failed, as required)"
    else
        fail "SELFTEST: the ice-freeze inversion did not trip (water $ice_ring_water)"
    fi
fi

ring_round "$DRAGON" "{AgeTicks:1200000}" "fire dragon (50 days)"
[ "$RING_WATER" = 3 ] \
    || fail "the fire breath changed the ring's water to $RING_WATER water / $RING_ICE ice (the jar's fire transform keeps water)"
[ "$RING_FIRE" -gt 3 ] || fail "the fire breath placed no fire ($RING_FIRE, the 3 pre-placed)"

echo "== V: the frozen family: the ice breath rewrites the ground row, the fire breath keeps it =="
# No random ticks during the row rounds: a grass block beside the dirt cell spreads
# onto it on a random tick (measured: the dirt cell read frozen_grass - i.e. it had
# become grass_block - in run 50926766338, and the fire round's vanilla-row check
# would fail the same way). The arena must stay exactly as row_reset wrote it.
ctl command "gamerule random_tick_speed 0" >/dev/null
# transformBlockIce (:293-313) rewrites the ground families into the frozen ones
# (grass -> frozen_grass, dirt -> frozen_dirt, stone -> frozen_stone, gravel and sand
# -> frozen_gravel, logs -> frozen_splinters); attackBlock (:219-221) caps a solid
# attacked cell with dragon_ice_spikes on one roll in nine. The fire transform leaves
# the same row vanilla (its charred family is not carried).
ROW_X1=$((X0 - 1))
ROW_X2=$((X0 + 1))
VANILLA_ROW="minecraft:stone minecraft:dirt minecraft:grass_block minecraft:gravel minecraft:sand minecraft:oak_log"
row_reset() {
    ctl command "execute in minecraft:the_end run fill $((X0 - 4)) $FLOOR -4 $((X0 + 4)) $FLOOR 4 minecraft:stone" >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 - 4)) $((FLOOR + 1)) -4 $((X0 + 4)) $((FLOOR + 6)) 4 minecraft:air" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $ROW_X1 $((FLOOR + 1)) -1 minecraft:stone" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $ROW_X1 $((FLOOR + 1)) 0 minecraft:dirt" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $ROW_X1 $((FLOOR + 1)) 1 minecraft:grass_block" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $ROW_X2 $((FLOOR + 1)) -1 minecraft:gravel" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $ROW_X2 $((FLOOR + 1)) 0 minecraft:sand" >/dev/null
    ctl command "execute in minecraft:the_end run setblock $ROW_X2 $((FLOOR + 1)) 1 minecraft:oak_log" >/dev/null
    ctl wait 4 >/dev/null
}
row_read() { # row_read -> the six cell ids, space separated, X1 z=-1..1 then X2
    local z out=""
    for z in -1 0 1; do out+="$(block_of "$ROW_X1" $((FLOOR + 1)) "$z") "; done
    for z in -1 0 1; do out+="$(block_of "$ROW_X2" $((FLOOR + 1)) "$z") "; done
    echo "${out% }"
}
spike_count() { # spike_count -> dragon_ice_spikes over the row area and one cell above it
    local x z n=0
    for x in "$ROW_X1" "$X0" "$ROW_X2"; do
        for z in -1 0 1; do
            [ "$(block_of "$x" $((FLOOR + 1)) "$z")" = "iceandfire:dragon_ice_spikes" ] && n=$((n + 1))
            [ "$(block_of "$x" $((FLOOR + 2)) "$z")" = "iceandfire:dragon_ice_spikes" ] && n=$((n + 1))
        done
    done
    echo "$n"
}
row_round() { # row_round TYPE NBT LABEL -> sets ROW (six ids) and ROW_SPIKES
    local type=$1 nbt=$2 label=$3 i
    kill_dragons
    kill_dragons "$ICE"
    ctl wait 10 >/dev/null
    row_reset
    [ "$(row_read)" = "$VANILLA_ROW" ] || fail "the row did not start vanilla: $(row_read)"
    ctl command "gamemode survival @s" >/dev/null
    ctl command "attribute @s minecraft:max_health base set 2000" >/dev/null
    ctl command "effect clear @s" >/dev/null 2>&1 || true
    ctl command "effect give @s minecraft:instant_health 1 10 true" >/dev/null
    ctl command "effect give @s minecraft:resistance 600 255 true" >/dev/null
    ctl command "effect give @s minecraft:fire_resistance 600 0 true" >/dev/null
    ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
    ctl command "summon $type $((X0)).5 $((FLOOR + 1)) 6.5 $nbt" >/dev/null
    for i in $(seq 1 20); do
        ctl wait 10 >/dev/null
        ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
    done
    in_arena "$label" "$(player_pos)"
    ROW=$(row_read)
    ROW_SPIKES=$(spike_count)
    echo "  $label row: $ROW; spikes $ROW_SPIKES"
}

# Each family member exists as a block and an item before the breath proves the rewrite.
frozen_i=0
for id in iceandfire:frozen_grass iceandfire:frozen_dirt iceandfire:frozen_stone \
    iceandfire:frozen_cobblestone iceandfire:frozen_gravel iceandfire:frozen_dirt_path \
    iceandfire:frozen_splinters iceandfire:dragon_ice iceandfire:dragon_ice_spikes; do
    x=$((X0 - 8 + frozen_i))
    ctl command "clear @s" >/dev/null
    ctl wait 2 >/dev/null
    ctl give "$id" 1
    ctl wait 4 >/dev/null
    held=$(ctl inventory | jq --arg i "$id" '[.hotbar[], .main[] | select(.item == $i) | .count] | add // 0')
    [ "$held" = 1 ] || fail "the inventory holds $held $id after giving 1"
    ctl command "execute in minecraft:the_end run setblock $x $((FLOOR + 1)) 10 $id" >/dev/null
    ctl wait 2 >/dev/null
    placed=$(block_of "$x" $((FLOOR + 1)) 10)
    [ "$placed" = "$id" ] || fail "setblock placed '$placed', expected $id"
    frozen_i=$((frozen_i + 1))
done
echo "  9 frozen-family blocks: each gave one and placed its id"

row_round "$ICE" "{AgeTicks:1200000}" "ice dragon (50 days)"
ice_row_stone=$(awk '{print $1}' <<<"$ROW")
ice_row_spikes=$ROW_SPIKES
expected_row="iceandfire:frozen_stone iceandfire:frozen_dirt iceandfire:frozen_grass iceandfire:frozen_gravel iceandfire:frozen_gravel iceandfire:frozen_splinters"
[ "$ROW" = "$expected_row" ] || fail "the ice breath left '$ROW', expected '$expected_row'"
[ "$ROW_SPIKES" -ge 1 ] || fail "the ice breath placed no dragon ice spikes over the row"
# A frozen cell drops itself: its carried loot table rolls in game. The dragon is
# cleared first (its bites knock the player around) and the player is put back on a
# known cell facing the row, so the aim is deterministic.
kill_dragons
kill_dragons "$ICE"
ctl command "gamemode survival @s" >/dev/null
ctl wait 4 >/dev/null
ctl command "tp @s $((ROW_X1 - 2)).5 $((FLOOR + 1)) 0.5" >/dev/null
ctl wait 4 >/dev/null
echo "  before the frozen break: $(player_pos)"
ctl look-at "$ROW_X1.5" $((FLOOR + 1)).5 0.5 >/dev/null
ctl wait 2 >/dev/null
reply=$(ctl break "$ROW_X1" $((FLOOR + 1)) 0) || fail "cannot break the frozen row cell: $reply"
loot_got=$(jq -r '.drops["iceandfire:frozen_dirt"] // 0' <<<"$reply")
echo "  iceandfire:frozen_dirt: $(jq -c '.drops' <<<"$reply")"
[ "$loot_got" -ge 1 ] || fail "the frozen_dirt dropped $loot_got of itself: $reply"
ctl command "gamemode creative @s" >/dev/null
ctl wait 4 >/dev/null
ctl command "tp @s $((X0)).5 $((FLOOR + 1)) -3.5" >/dev/null
ctl wait 4 >/dev/null
ctl look-at "$((X0)).5" $((FLOOR + 1)).5 0.5 >/dev/null
ctl wait 2 >/dev/null
ctl screenshot "$SHOTS/v-frozen-row.png" >/dev/null
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: the stone cell is not frozen. It must fail.
    if [ "$ice_row_stone" = "iceandfire:frozen_stone" ]; then
        echo "  (selftest, must fail) (selftest: the inverted frozen-row expectation failed, as required)"
    else
        fail "SELFTEST: the frozen-row inversion did not trip ($ice_row_stone)"
    fi
fi

row_round "$DRAGON" "{AgeTicks:1200000}" "fire dragon (50 days)"
# The fire breath sets fire above the solid row, and vanilla fire spread may
# then burn the oak log (measured: the log cell read minecraft:fire in run
# 50998617422) - that is the fire's own behaviour, not the transform. Every
# non-flammable cell must stay vanilla and no spikes are capped: the fire
# transform rewrites nothing.
fire_row_rest=$(awk '{print $1, $2, $3, $4, $5}' <<<"$ROW")
vanilla_row_rest=$(awk '{print $1, $2, $3, $4, $5}' <<<"$VANILLA_ROW")
[ "$fire_row_rest" = "$vanilla_row_rest" ] || fail "the fire breath changed the row: $ROW"
fire_row_log=$(awk '{print $6}' <<<"$ROW")
case "$fire_row_log" in
    minecraft:oak_log | minecraft:fire | minecraft:air) ;;
    *) fail "the fire breath left the log cell '$fire_row_log'" ;;
esac
echo "  the fire row's log cell: '$fire_row_log'"
[ "$ROW_SPIKES" = 0 ] || fail "the fire breath placed $ROW_SPIKES dragon ice spikes"
ctl command "gamerule random_tick_speed 3" >/dev/null

echo "== Pi: the ice rider's charge: attackDamageIce and the ice area =="
# IceDragonEntity.riderShootFire:206-235: a mounted ice rider's strike starts the
# same charge fuse as the fire dragon's, but the ice charge leaves on the animation's
# 15th tick (the fire dragon's on its 20th). Its impact takes
# `attackDamageIce * stage` (2.5 x 3 = 7.5 at 50 days, IceDragonChargeEntity.getDamage)
# and its destroyAreaCharge runs attackBlock with the ice type: water becomes ice
# (transformBlockIce), where the fire charge keeps water and sets fire.
pi_uuid=$(player_uuid); pi_uuid=${pi_uuid// /}
[ -n "$pi_uuid" ] || fail "could not read the player's UUID"
# A mounted 50-day dragon of TYPE, with a fresh pig decoy in reach: sets ridden, decoy.
mount_dragon() { # mount_dragon TYPE
    local type=$1 reply
    kill_dragons
    kill_dragons "$ICE"
    ctl command "execute in minecraft:the_end run kill @e[type=minecraft:fireball]" >/dev/null 2>&1 || true
    ctl command "execute in minecraft:the_end run kill @e[type=minecraft:pig]" >/dev/null 2>&1 || true
    ctl command "execute in minecraft:the_end run kill @e[type=minecraft:iron_golem]" >/dev/null 2>&1 || true
    ctl wait 10 >/dev/null
    ctl command "gamemode creative @s" >/dev/null
    ctl command "tp @s $((X0)).5 $((FLOOR + 1)) 0.5" >/dev/null
    ctl command "item replace entity @s weapon.mainhand with minecraft:air" >/dev/null
    ctl wait 6 >/dev/null
    ctl command "summon $type $((X0)).5 $((FLOOR + 1)) 3.0 {AgeTicks:1200000,\"iceandfire:Tamed\":1b,\"iceandfire:Owner\":$pi_uuid}" >/dev/null
    ctl wait 2 >/dev/null
    ridden=$(dragon_id "$type")
    [ -n "$ridden" ] || fail "the ridden $type did not summon: $(ctl entities 32 "$type" | jq -c '.entities')"
    reply=$(ctl interact-entity "$ridden" 2>&1) || fail "the mount click failed: $reply"
    ctl wait 4 >/dev/null
    ctl command "execute at @s run summon minecraft:pig ~2 ~ ~ {NoAI:1b,NoGravity:1b}" >/dev/null
    ctl wait 4 >/dev/null
    decoy=$(ctl entities 16 minecraft:pig | jq -r '.entities[0].id // empty')
    [ -n "$decoy" ] || fail "the pig decoy did not summon"
    ctl look-at-entity "$decoy" >/dev/null
    ctl wait 2 >/dev/null
}

# Pi1: the ice charge's damage. The decoy strike starts the fuse and spends the melee
# on the pig, so the golem carries no hurt cooldown when the charge lands 15 ticks
# later: its step is exactly attackDamageIce x stage (7.5), not the cooldown-shortened
# difference a direct strike would leave.
mount_dragon "$ICE"
ctl command "execute at @s run summon minecraft:iron_golem ~ ~ ~-2.5 {NoAI:1b,NoGravity:1b}" >/dev/null
ctl wait 2 >/dev/null
target=$(mob_id minecraft:iron_golem)
[ -n "$target" ] || fail "the ice round's target golem did not summon"
echo "  ice dragon $ridden mounted; pig $decoy, target golem $target at $(mob_health_by minecraft:iron_golem "$target") health"
ctl attack "$decoy" >/dev/null
ctl look-at-entity "$target" >/dev/null
prev=$(mob_health_by minecraft:iron_golem "$target")
drops=""
for i in $(seq 1 18); do
    ctl wait 1 >/dev/null
    now=$(mob_health_by minecraft:iron_golem "$target")
    if [ "$now" != "$prev" ]; then
        drops="$drops $(awk -v a="$prev" -v b="$now" 'BEGIN { printf "%.1f", a - b }')"
        prev=$now
    fi
done
echo "  the ice charge's health steps:$drops (from 100.0)"
ice_charge_hits=$(printf '%s\n' "$drops" | tr ' ' '\n' | grep -cx '7.5' || true)
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: the ice charge deals no 7.5. It must fail.
    if [ "$ice_charge_hits" = 1 ]; then
        echo "  (selftest, must fail) (selftest: the inverted ice-charge-damage expectation failed, as required)"
    else
        fail "SELFTEST: no 7.5 ice charge step (drops:$drops); the inversion cannot tell"
    fi
fi
[ "$ice_charge_hits" = 1 ] || fail "the ice charge dealt no 7.5 hit (drops:$drops)"

# Pi2: the ice area against the fire area on one water basin (a walled 5x3 water
# pool over a stone pad): the ice charge runs transformBlockIce, the fire charge
# transformBlockFire, on the same box.
charge_ring_reset() {
    ctl command "execute in minecraft:the_end run fill $((X0 + 2)) $((FLOOR + 1)) -11 $((X0 + 10)) $((FLOOR + 6)) -5 minecraft:air" >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 + 3)) $((FLOOR + 1)) -10 $((X0 + 9)) $((FLOOR + 1)) -6 minecraft:stone" >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 + 3)) $((FLOOR + 2)) -10 $((X0 + 9)) $((FLOOR + 2)) -10 minecraft:stone" >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 + 3)) $((FLOOR + 2)) -6 $((X0 + 9)) $((FLOOR + 2)) -6 minecraft:stone" >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 + 3)) $((FLOOR + 2)) -10 $((X0 + 3)) $((FLOOR + 2)) -6 minecraft:stone" >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 + 9)) $((FLOOR + 2)) -10 $((X0 + 9)) $((FLOOR + 2)) -6 minecraft:stone" >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 + 4)) $((FLOOR + 2)) -9 $((X0 + 8)) $((FLOOR + 2)) -7 minecraft:water" >/dev/null
    ctl wait 4 >/dev/null
}
charge_ring_counts() { # -> "water<TAB>ice<TAB>fire"
    ctl blocks $((X0 + 2)) $((FLOOR + 1)) -11 $((X0 + 10)) $((FLOOR + 6)) -5 \
        | jq -r '[.counts["minecraft:water"] // 0, .counts["minecraft:ice"] // 0, .counts["minecraft:fire"] // 0] | @tsv'
}
# One ring round: TYPE LABEL -> sets CH_WATER_BEFORE, CH_WATER, CH_ICE, CH_FIRE.
charge_ring_round() {
    local type=$1 label=$2 counts reply
    mount_dragon "$type"
    charge_ring_reset
    CH_WATER_BEFORE=$(charge_ring_counts | cut -f1)
    [ "$CH_WATER_BEFORE" = 15 ] || fail "the charge ring's water is $CH_WATER_BEFORE cells, expected 15"
    [ "$(charge_ring_counts | cut -f2)" = 0 ] || fail "the charge ring starts with ice"
    [ "$(charge_ring_counts | cut -f3)" = 0 ] || fail "the charge ring starts with fire"
    ctl command "execute at @s run tp @e[type=minecraft:pig,limit=1] ~2 ~ ~" >/dev/null
    ctl wait 2 >/dev/null
    ctl look-at-entity "$decoy" >/dev/null
    ctl wait 2 >/dev/null
    reply=$(ctl attack "$decoy" 2>&1) || fail "the $label decoy strike failed: $reply"
    # The strike turns the player toward the pig; the shot uses the look at its own
    # tick, so the basin is aimed at after the strike (the P1/Q pattern).
    ctl look-at $((X0 + 6)).5 $((FLOOR + 1)).5 -8.5 >/dev/null
    ctl wait 30 >/dev/null
    counts=$(charge_ring_counts)
    CH_WATER=$(printf '%s\n' "$counts" | cut -f1)
    CH_ICE=$(printf '%s\n' "$counts" | cut -f2)
    CH_FIRE=$(printf '%s\n' "$counts" | cut -f3)
    echo "  $label ring: water $CH_WATER_BEFORE->$CH_WATER, ice ->$CH_ICE, fire ->$CH_FIRE"
}

charge_ring_round "$ICE" "ice dragon (50 days)"
ice_ring_ice=$CH_ICE
if [ "$SELFTEST" = 1 ]; then
    # The deliberately wrong expectation: the ice charge leaves the ring's water. It must fail.
    if [ "$ice_ring_ice" -ge 1 ]; then
        echo "  (selftest, must fail) (selftest: the inverted ice-charge-freeze expectation failed, as required)"
    else
        fail "SELFTEST: the ice charge froze none of the ring's water; the inversion cannot tell"
    fi
fi
[ "$ice_ring_ice" -ge 1 ] || fail "the ice charge froze none of the ring's water"
[ "$CH_WATER" -lt "$CH_WATER_BEFORE" ] || fail "the ice charge left every water cell ($CH_WATER)"
ctl screenshot "$SHOTS/pi-ice-ring.png" >/dev/null

charge_ring_round "$DRAGON" "fire dragon (50 days)"
[ "$CH_ICE" = 0 ] \
    || fail "the fire charge turned the ring's water to $CH_ICE ice (the jar's fire transform keeps water)"
[ "$CH_FIRE" -gt 0 ] || fail "the fire charge placed no fire ($CH_FIRE)"
echo "  the ice charge froze the ring's water; the fire charge kept it and set fire"
ctl command "execute in minecraft:the_end run fill $((X0 + 2)) $((FLOOR + 1)) -11 $((X0 + 10)) $((FLOOR + 6)) -5 minecraft:air" >/dev/null
kill_dragons
kill_dragons "$ICE"
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:fireball]" >/dev/null 2>&1 || true
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:pig]" >/dev/null 2>&1 || true
ctl command "execute in minecraft:the_end run kill @e[type=minecraft:iron_golem]" >/dev/null 2>&1 || true
ctl wait 10 >/dev/null

if [ "$SELFTEST" = 1 ]; then
    # Every inverted assertion above was expected to fail and did: the selftest run as a
    # whole must still fail, so it cannot be mistaken for a passing default run.
    fail "SELFTEST: every inverted assertion failed as required"
fi

echo "PASS: a wild fire dragon bit a survival player for exactly 1.0 health per bite (the jar's ATTACK_DAMAGE at age 0) with at least one bite in 90 ticks, a tamed dragon at 3 blocks left the player alone, the egg item and block exist and an unknown id is refused, an egg on stone kept age 0 while an egg on magma aged, the magma egg hatched after 7,200 ticks of flame into one tamed dragon with an owner, Hunger 50 and 20.0 health, the egg block's loot table dropped the egg item, AgeTicks crossed a day boundary and was saved back, a 50-day dragon bit for its grown 8.0 instead of 1.0, a 50-day dragon's breath placed fire and burned leaves while a newborn's changed nothing, a 50-day dragon's breath dealt its 6.0 and ignited a seen player while a walled one took neither, a dragon's hunger held at 2 before its 3000th tick and fell to 1 after it (a 0-hunger dragon stayed 0), a 50-day corpse survived death and walked ten harvests (four female-table rolls, the heart, four skeleton-table rolls, the skull that discarded it) while a newborn's was removed at once, and six bottle clicks on a 75-day female filled six blood items before her halfway click dropped the heart and an egg, with a bottle past half filling nothing, and a 50-day owned dragon mounted only by an empty-hand click (the rider's forward key moved it, a sneak dismounted it) while a saddle in hand did not and a riderless dragon did not move horizontally, and a mounted rider's strike launched one fire charge along the rider's look at the 20th tick, whose impact took exactly 6.0 (attackDamageFire x stage) from the cow it hit and spent it, while a riderless strike launched none, and a mounted rider's charge at a stone platform cleared stone in the box around it and set fire above it (the platform's bedrock stayed, and a riderless strike changed nothing), and a 50-day corpse's skull harvest carried its stage and age: placed on a wall it spawned one iceandfire:dragon_skull reading the harvest's DragonStage 3 and DragonAge 50 (a plain wall listed none), and breaking it returned the skull item, and the ice dragon, the second kind, closed on a survival player and bit for exactly 1.0 (its age-0 ATTACK_DAMAGE) while a tamed ice dragon at 3 blocks left them alone, and its own carried model and blue skin drew in the frame differential, and the ice dragon's breath froze the ring's water to ice while the fire dragon's breath kept the water and placed fire (the jar's ice transform left the pre-placed fire alone), and a ground row of stone, dirt, grass, gravel, sand and oak logs under a 50-day ice dragon's breath became the frozen family (sand -> frozen gravel, logs -> frozen splinters) with dragon ice spikes capped above it, while the fire dragon's breath left the same row vanilla, and a placed frozen_stone dropped itself, and a mounted ice rider's charge took exactly 7.5 (attackDamageIce x stage) from its target and froze a water basin's water to ice, where the fire charge kept the water and set fire"
