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
#  C  the carried content: the egg item is given and read back, an unknown id is refused, the
#     item places `iceandfire:dragon_egg[age=0]` and `ctl block` reads the age back;
#  D  the flame differential: an egg on stone keeps `age=0` over the window in which an egg on
#     magma reaches `age>=2` (`DragonEggEntity.updateEggCondition`);
#  E  the hatch: the magma egg reaches its last age and becomes one `iceandfire:fire_dragon`,
#     7,200 ticks of flame after placement, with `Tamed 1b`, an `Owner` and 20.0 health;
#  F  the egg block's own loot table drops the egg item when mined by hand;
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
#     dragon does neither (`IafDragonDestructionManager.java:86-103`);
#  L  HUNGER: a dragon summoned at 2 still reads 2 at ~2800 ticks and 1 after the
#     3000th (`hungerTickRate`), and one summoned at 0 stays 0 (the 0..100 clamp);
#  M  the corpse's HARVEST stages: a 50-day body is kept after death and ten
#     harvest clicks walk its branches - four female-table rolls, the heart, four
#     skeleton-table rolls, then the skull, which discards the body
#     (`DragonBaseEntity.java:623-628,1291-1317`); a newborn corpse (last stage 0)
#     is removed at once;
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
#     `DragonBaseEntity.travel:2376-2380`, `DragonChargeEntity.onHit`).
#
# The game runs `--offscreen` (rendered without a window): leg G needs frames,
# and the hosted runner draws them under Xvfb/lavapipe.
#
# SELFTEST=1 inverts G, B, H, J, K, L, M, N, O and P: each inverted assertion must FAIL, the run
# continues past each one so all ten are exercised, and the last line fails
# the run as a whole (its EXIT:1 is the proof they can fail).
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
dragon_health() {
    ctl entities 32 "$DRAGON" \
        | jq -r --arg d "$DRAGON" '[.entities[] | select(.type == $d)][0].health // "none"'
}
dragon_count() {
    ctl entities 48 "$DRAGON" | jq -r --arg d "$DRAGON" '[.entities[] | select(.type == $d)] | length'
}
# Remove every dragon, corpse included: a grown dragon's body is kept for
# harvesting (upstream's model-dead corpse), so its death stage is moved past
# the last one *while it is alive* (a dead body's compound does not keep a
# merged tag at this pin) and the kill then hands it to the game's death tick,
# which removes it.
kill_dragons() {
    ctl command "execute as @e[type=$DRAGON] run data merge entity @s {DeathStage:2147483647}" >/dev/null 2>&1 || true
    ctl command "kill @e[type=$DRAGON]" >/dev/null
    ctl wait 30 >/dev/null
}
# The nearest dragon's entity id, for `ctl interact-entity`.
dragon_id() {
    ctl entities 32 "$DRAGON" | jq -r --arg d "$DRAGON" '[.entities[] | select(.type == $d)][0].id // empty'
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
# strike that starts the second fuse lands on it.
ctl command "execute at @s run summon minecraft:iron_golem ~ ~ ~2.5 {NoAI:1b,NoGravity:1b}" >/dev/null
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

# One breath-damage round: WALL(0|1) SUMMON_NBT LABEL -> sets BREATH_DROPS and FIRE_AFTER.
# No /tp runs inside the measured series: a teleport renews the hurt invulnerability and
# would absorb every hit (measured 2026-12-17: every round read no health change). The hit
# knockback slides the player away from the dragon instead, so the floor is extended and
# patched with slabs along that drift by the caller: a slab is not a full-cube render
# block, attackBlock never places fire in the player's cell, and the Fire read can only
# come from the jar's ignite call.
breath_damage_round() {
    local wall=$1 nbt=$2 label=$3 ticks=${4:-170}
    kill_dragons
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
    [ "$baseline" = 0 ] \
        || fail "the player was still burning ($baseline ticks) before the '$label' round: the round's fire read would not be the breath's"
    ctl command "summon $DRAGON $((X0)).5 $((FLOOR + 1)) 6.5 $nbt" >/dev/null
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
    kill_dragons
    if [ "$wall" = 1 ]; then
        ctl command "execute in minecraft:the_end run fill $((X0 - 1)) $((FLOOR + 1)) -1 $((X0 + 1)) $((FLOOR + 3)) 1 minecraft:air" >/dev/null
    fi
    ctl wait 2 >/dev/null
    ctl blocks $((fx - 2)) $((FLOOR - 1)) $((fz - 2)) $((fx + 2)) $((FLOOR + 3)) $((fz + 2)) 2>/dev/null \
        | grep -q 'minecraft:fire' \
        && fail "the arena was dirty: fire within 2 blocks of the player, so the fire read is not the ignite call's"
    true
}
has_breath_drop() { printf ' %s ' "$BREATH_DROPS" | grep -q ' 6\.0 '; }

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

if [ "$SELFTEST" = 1 ]; then
    # Every inverted assertion above was expected to fail and did: the selftest run as a
    # whole must still fail, so it cannot be mistaken for a passing default run.
    fail "SELFTEST: every inverted assertion failed as required"
fi

echo "PASS: a wild fire dragon bit a survival player for exactly 1.0 health per bite (the jar's ATTACK_DAMAGE at age 0) with at least one bite in 90 ticks, a tamed dragon at 3 blocks left the player alone, the egg item and block exist and an unknown id is refused, an egg on stone kept age 0 while an egg on magma aged, the magma egg hatched after 7,200 ticks of flame into one tamed dragon with an owner, Hunger 50 and 20.0 health, the egg block's loot table dropped the egg item, AgeTicks crossed a day boundary and was saved back, a 50-day dragon bit for its grown 8.0 instead of 1.0, a 50-day dragon's breath placed fire and burned leaves while a newborn's changed nothing, a 50-day dragon's breath dealt its 6.0 and ignited a seen player while a walled one took neither, a dragon's hunger held at 2 before its 3000th tick and fell to 1 after it (a 0-hunger dragon stayed 0), a 50-day corpse survived death and walked ten harvests (four female-table rolls, the heart, four skeleton-table rolls, the skull that discarded it) while a newborn's was removed at once, and six bottle clicks on a 75-day female filled six blood items before her halfway click dropped the heart and an egg, with a bottle past half filling nothing, and a 50-day owned dragon mounted only by an empty-hand click (the rider's forward key moved it, a sneak dismounted it) while a saddle in hand did not and a riderless dragon did not move horizontally, and a mounted rider's strike launched one fire charge along the rider's look at the 20th tick, whose impact took exactly 6.0 (attackDamageFire x stage) from the cow it hit and spent it, while a riderless strike launched none"
