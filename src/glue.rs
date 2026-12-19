//! Game-side glue for the fire dragon: the egg block's chain, the hatch queue and the
//! dragon's flight.
//!
//! Every rule lives in [`crate::runtime`]; this file only reads the world, calls it and
//! writes the result back. The facts are cited in `../FINDINGS.md` §2 and `notes.md`:
//!
//! * the egg incubates while the block it stands in or on is a flame and hatches after
//!   `eggBornTime` 7,200 ticks (`DragonEggEntity.java:134-225`);
//! * the hatched dragon is tamed and owned by "the closest player"
//!   (`item.iceandfire.dragonegg.jei_desc`), home at the egg;
//! * a wild dragon looks for a player within `FOLLOW_RANGE` (128) and flies at them; a
//!   tamed one does not (`DragonAITargetNonTamedGoal.java`);
//! * movement is the jar's hover lift and flight formula (`IafDragonLogic:143`,
//!   `DragonBaseEntity:2090-2165`).
//!
//! The pin gives a mod no goal surface for its own mob type's tick that can also move
//! the mob, and its own model is not data yet, so the dragon is a `wandering_trader`
//! template mob whose tick the port cancels in `entity_tick_pre`: the port is its AI,
//! the template gives the hitbox, saving and drawn model. See `notes.md` §Migration.

use std::collections::HashMap;
use std::sync::{LazyLock, Mutex};

use mod_api::{
    AttackEntityEvent, BlockUpdateFlags, ClipBlock, ClipFluid, Compound, EntityInteractEvent,
    EntityRef, EntityTickPreEvent, Flow, GameRuleValue, Hand, HearsProjectileImpactsEvent,
    HostBlockStates, HostSide, Identifier, InteractionResult, ItemKey, ItemStack, LevelHost,
    LevelRef, LevelWriteHost, LivingDropsEvent, OnBlockPlacedByEvent, PlayerInputEvent, PlayerRef,
    ProjectileImpactEvent, RandomSource, ServerHost, SoundSource, Tag, TickBlockEvent,
};

use crate::runtime::{
    Age, BREATH_FULL_PROGRESS, Bite, Breath, CHARGE_INACCURACY, CHARGE_SPAWN_OFFSET, ChargeFuse,
    DRAGON_BLOOD, DRAGON_FLIGHT_CEILING, DRAGON_HEART, DRAGON_SKULL, EGG_HATCH_SOUND,
    EGG_SCHEDULE_DELAY, FIRE_EXTINGUISH_SOUND, FirePlants, FireTransform, GLASS_BOTTLE, Harvest,
    Held, Hunger, MountRequest, RiderInput, age_days, aggro_inflate, bite_damage, breath_area,
    breath_attacks, breath_cap, breath_damage, breath_damage_box, breath_damages_target,
    breath_fire_ticks, breath_samples, can_breath_break, can_charge, can_mount, charge_damage,
    charge_damages_target, choose_target, dead_loot_table, death_stage_max, dragon_loot,
    dragon_stage, dragon_step, egg_step, fire_above, fire_transform, grown, harvest_action,
    harvest_sound, intersects, is_flame, look_vector, refresh, render_size, rider_step,
    within_reach,
};

/// The incubated egg block this port's content adds.
pub const EGG_BLOCK: &str = "iceandfire:dragon_egg";
/// The red dragon egg item that places it (the jar's `iceandfire:dragonegg_red`).
pub const EGG_ITEM: &str = "iceandfire:dragonegg_red";
/// The fire dragon entity type (`entity.iceandfire.fire_dragon`).
pub const DRAGON: &str = "iceandfire:fire_dragon";
/// The projectile body of the rider's fire charge: the jar's
/// `iceandfire:fire_dragon_charge` is a `Fireball` subclass and the pin declares
/// no mod projectile type, so the charge is the fireball family, told apart by
/// its owner (the shooting dragon). See `notes.md` for the measured route.
pub const CHARGE: &str = "minecraft:fireball";
/// The damage type of the charge's hit. The jar's own `iceandfire:dragon_fire`
/// is a data-pack damage type the pin's mod surface cannot register; a vanilla
/// entity attack stands in, as it does for the bite and the breath.
const CHARGE_DAMAGE_TYPE: &str = "minecraft:mob_attack";
/// The `age` state value of an egg that has just been placed.
const AGE_PROPERTY: &str = "age";
/// The dragon's saved age in ticks and its ageing switch
/// (`DragonBaseEntity.java:857,874`: `AgeTicks`, `AgingDisabled`).
const AGE_TICKS_TAG: &str = "AgeTicks";
const AGING_DISABLED_TAG: &str = "AgingDisabled";
/// The attribute ids the jar's refresh writes that this entity type has
/// (`refreshDirtyAttributes`). A mod type may only override its template's own
/// attributes (measured: `attribute minecraft:attack_damage is not one of
/// minecraft:wandering_trader's`), so the dragon's `attack_damage` and `armor`
/// bases cannot be written here; the bite takes the same rule's damage value.
const MAX_HEALTH: &str = "minecraft:max_health";
const MOVEMENT_SPEED: &str = "minecraft:movement_speed";
const FOLLOW_RANGE: &str = "minecraft:follow_range";
/// The first look at a freshly placed egg comes this many ticks after the placement, as
/// it did before the migration: the placement's hook cannot schedule a block tick, so the
/// level's next tick arms it and waits one second.
const FIRST_TICK_DELAY: i32 = 20;
/// The tamed flag the hatch writes. The jar saves `Color`, `DragonAge` and `OwnerUUID` on
/// its dragon (`DragonEggEntity.java:71-73`); the port keeps the bond as tags of its own,
/// because it has no mob entity type of its own to declare a field on.
const TAMED_TAG: &str = "iceandfire:Tamed";
const OWNER_TAG: &str = "iceandfire:Owner";
const HOME_TAGS: [&str; 3] = ["iceandfire:HomeX", "iceandfire:HomeY", "iceandfire:HomeZ"];
/// The dragon's saved hunger and corpse progress (`DragonBaseEntity.java:825,835`) and
/// its gender (`:831`), the switch between the male and female loot tables.
const HUNGER_TAG: &str = "Hunger";
const DEATH_STAGE_TAG: &str = "DeathStage";
const GENDER_TAG: &str = "Gender";
/// The carried items the dragon's loot tables name: the fire dragon's scales and flesh
/// and the bone of its skeleton table, beside the egg.
const LOOT_ITEMS: [&str; 4] = [
    "iceandfire:dragonbone",
    "iceandfire:dragonscales_red",
    "iceandfire:fire_dragon_flesh",
    "iceandfire:dragonegg_red",
];

/// An egg that reached its last age: it is air, and the dragon is summoned at the next
/// level tick (a block part's tick holds the level, not the game).
struct Hatch {
    dimension: &'static str,
    at: [f64; 3],
}

/// Eggs whose placement is waiting for the level's next tick to start their chain.
///
/// A placement's hook holds the server, which cannot schedule a block tick; the level's
/// own tick can (`LevelRef::block_tick`), and this list carries the position across that
/// one tick. An entry is dropped when it is armed, or when the egg is gone.
static ARMING: Mutex<Vec<(&'static str, [i32; 3])>> = Mutex::new(Vec::new());
static HATCHES: Mutex<Vec<Hatch>> = Mutex::new(Vec::new());
/// Pending fire charges by the shooting dragon's UUID: a rider's strike starts
/// the jar's fire-charge animation and the charge leaves on its 20th tick
/// (`FireDragonEntity.riderShootFire:155-176`). Like the bite's state, the
/// template mob has no field a port may write, so it lives here.
static CHARGES: LazyLock<Mutex<HashMap<u128, ChargeFuse>>> =
    LazyLock::new(|| Mutex::new(HashMap::new()));

/// A red dragon egg was placed: remember where, so the level's next tick starts its
/// incubation, with the dimension the placer's level names.
pub(crate) fn egg_placed(host: &mut dyn ServerHost, event: &mut OnBlockPlacedByEvent<'_>) {
    let Some(dimension) = event
        .placer
        .and_then(|placer| placer.entity().level(host))
        .map(LevelRef::dimension_id)
    else {
        // A dispenser has no placer and its level is not in the event: the egg stays
        // inert, which is the pre-migration port's own limit (`notes.md`, gap 6).
        return;
    };
    let mut arming = ARMING.lock().expect("iceandfire arming lock poisoned");
    if arming.len() > 1024 {
        arming.clear();
    }
    arming.push((dimension, [event.pos[0], event.pos[1], event.pos[2]]));
}

/// One scheduled tick of an egg: the first look only schedules the next one, every later
/// look ages the egg one step in flame, and the last one hatches it.
pub(crate) fn egg_tick(level: &mut dyn LevelWriteHost, event: &mut TickBlockEvent) -> Flow {
    let at = [event.pos.x, event.pos.y, event.pos.z];
    let dimension = event.dimension.key().id();
    {
        let mut arming = ARMING.lock().expect("iceandfire arming lock poisoned");
        if let Some(first) = arming.iter().position(|entry| *entry == (dimension, at)) {
            arming.swap_remove(first);
            // The placement's own tick: wait a second before the first look, as the
            // pre-migration port did.
            level.schedule_block_tick(at, event.state.block(), FIRST_TICK_DELAY);
            return Flow::Cancel;
        }
    }
    let age = age_of(&level.state_string(event.state).unwrap_or_default());
    let burning = flame_at(level, at) || flame_at(level, [at[0], at[1] - 1, at[2]]);
    let step = egg_step(age, burning);
    if step.hatch {
        // The jar plays both at the hatch (`DragonEggEntity.java:151,223`): the egg
        // hatch event at the discard and the fire extinguish from the fire ticker.
        let at_sound = [
            f64::from(at[0]) + 0.5,
            f64::from(at[1]) + 0.5,
            f64::from(at[2]) + 0.5,
        ];
        level.play_sound(
            EGG_HATCH_SOUND,
            at_sound,
            SoundSource::Neutral.index(),
            2.5,
            1.0,
        );
        level.play_sound(
            FIRE_EXTINGUISH_SOUND,
            at_sound,
            SoundSource::Neutral.index(),
            2.5,
            1.0,
        );
        // The egg is replaced by air, and the dragon is summoned at the next level tick
        // (the jar's `DragonEggEntity.java:144` sets the block to air).
        level.remove_block(at, false);
        let mut pending = HATCHES
            .lock()
            .expect("iceandfire hatch queue lock poisoned");
        pending.push(Hatch {
            dimension,
            at: [
                f64::from(at[0]) + 0.5,
                f64::from(at[1]),
                f64::from(at[2]) + 0.5,
            ],
        });
        return Flow::Cancel;
    }
    if step.age != age {
        level.set_block_property(
            at,
            AGE_PROPERTY,
            &step.age.to_string(),
            BlockUpdateFlags::CLIENTS.bits(),
        );
    }
    if step.again {
        level.schedule_block_tick(at, event.state.block(), EGG_SCHEDULE_DELAY);
    }
    Flow::Cancel
}

/// A level finished its tick: arm the eggs placed in it, then summon the dragons whose
/// eggs hatched in it, each bonded to the closest player.
pub(crate) fn level_tick(host: &mut dyn ServerHost, level: LevelRef) {
    let dimension = level.dimension_id();
    let arming: Vec<[i32; 3]> = {
        let mut arming = ARMING.lock().expect("iceandfire arming lock poisoned");
        let mut mine = Vec::new();
        arming.retain(|(at_dimension, at)| {
            let is_mine = *at_dimension == dimension;
            if is_mine {
                mine.push(*at);
            }
            !is_mine
        });
        mine
    };
    for at in arming {
        // The egg block's part runs now and schedules the chain. A position whose chunk is
        // not ticking is dropped: the egg stays inert, as a `/setblock` egg does.
        level.block_tick(host, at);
    }

    let pending: Vec<Hatch> = {
        let mut queue = HATCHES
            .lock()
            .expect("iceandfire hatch queue lock poisoned");
        let mut mine = Vec::new();
        queue.retain(|hatch| {
            let is_mine = hatch.dimension == dimension;
            if is_mine {
                mine.push(Hatch {
                    dimension: hatch.dimension,
                    at: hatch.at,
                });
            }
            !is_mine
        });
        mine
    };
    if pending.is_empty() {
        return;
    }
    for hatch in pending {
        let owner = nearest_player(host, level, hatch.at);
        let mut nbt = Compound::new();
        nbt.insert(TAMED_TAG.into(), Tag::Byte(1));
        if let Some(uuid) = owner {
            // The API does not let a mod build a String tag (`JavaString` is not part of
            // its surface), so the owner is written in vanilla's own UUID form, the 4-int
            // array `NbtUtils.loadUUID` reads (`notes.md`, the API gap).
            nbt.insert(OWNER_TAG.into(), Tag::IntArray(uuid_ints(uuid)));
        }
        for (i, key) in HOME_TAGS.into_iter().enumerate() {
            nbt.insert(key.into(), Tag::Int(hatch.at[i].floor() as i32));
        }
        // A hatched dragon starts at half hunger (`DragonEggEntity.java:146`:
        // `dragon.setHunger(50)`).
        nbt.insert(HUNGER_TAG.into(), Tag::Int(50));
        host.summon(dimension, DRAGON, hatch.at, nbt);
    }
}

/// A fire dragon is about to tick: the port replaces the template's AI with its own
/// flight and targeting, then cancels the vanilla tick.
pub(crate) fn dragon_tick(host: &mut dyn ServerHost, event: &mut EntityTickPreEvent<'_>) -> Flow {
    if event.kind != DRAGON {
        return Flow::Continue;
    }
    let Some(entity) = host.entity(event.entity) else {
        return Flow::Continue;
    };
    let Some(position) = entity.position(host) else {
        return Flow::Continue;
    };
    // A dead dragon is kept as its corpse, like upstream's model-dead body: `tickDeath`
    // holds `deathTime` at 0 and only removes it once its death stages are used up
    // (`DragonBaseEntity.java:623-628`), which a player raises by harvesting the loot
    // table off it (`:1290-1317`). The port replaces the template's tick, so without this
    // the corpse would keep flying (measured in game, slice 2); freezing it keeps the
    // death tick from running and the body where it died.
    if host.living(entity).is_some_and(|living| {
        living.alive(host) == Some(false) || living.health(host).is_some_and(|health| health <= 0.0)
    }) {
        let (stage, days) = corpse_state(host, entity);
        if stage >= death_stage_max(days) {
            // A used-up corpse: let the game's own death tick remove it (20 ticks,
            // with the client told), as upstream's `tickDeath` does. Discarding it
            // from inside its cancelled tick leaves a client-side ghost (measured).
            if let Some(uuid) = entity.uuid(host) {
                CORPSES
                    .lock()
                    .expect("iceandfire corpse state lock poisoned")
                    .remove(&uuid);
            }
            return Flow::Continue;
        }
        return Flow::Cancel;
    }
    // The dragon's age this tick (`IafDragonLogic.java:196-199`), in days: it sizes the
    // bite's aggro box and reach.
    let days = age_tick(host, entity).map_or(0, age_days);
    // Its hunger loses a point every `hungerTickRate` ticks (`IafDragonLogic.java:202-205`).
    hunger_tick(host, entity);
    // A ridden dragon is steered by its rider instead of the AI: upstream's `canMove()`
    // is false with a controlling passenger and `travel` reads the rider's keys
    // (`DragonBaseEntity.java:2067-2168`).
    if let Some((rider, uuid)) = ridden_by(host, entity) {
        steer(host, entity, position, rider, uuid, days);
        charge_tick(host, entity, rider);
        return Flow::Cancel;
    }
    // The template is a wandering trader; its own AI never runs here.
    let (tamed, home) = bond(host, entity, position);
    let players = if tamed {
        Vec::new()
    } else {
        entity
            .level(host)
            .map(|level| players_in(host, level))
            .unwrap_or_default()
    };
    let positions: Vec<[f64; 3]> = players.iter().map(|player| player.at).collect();
    let target = choose_target(position, &positions).map(|nearest| &players[nearest]);
    let motion = dragon_step(
        position,
        home,
        target.map(|player| player.at),
        tamed,
        DRAGON_FLIGHT_CEILING,
    );
    if motion.to != position {
        entity.teleport_to(host, motion.to, None);
    }
    bite(host, entity, position, target, days);
    breath(host, entity, position, target, days);
    Flow::Cancel
}

/// The last `ServerboundPlayerInputPacket` flags of each player, by UUID: the
/// ridden dragon's key read (`player_input`).
static INPUTS: LazyLock<Mutex<HashMap<u128, i32>>> = LazyLock::new(|| Mutex::new(HashMap::new()));

/// A player's key packet, kept for the dragon they ride. `flags` is the packet's
/// bit field, decoded by [`RiderInput::from_flags`].
pub(crate) fn player_input(event: &PlayerInputEvent<'_>) {
    let mut inputs = INPUTS.lock().expect("iceandfire rider input lock poisoned");
    if inputs.len() > 64 {
        inputs.clear();
    }
    inputs.insert(event.player, event.flags);
}

/// The player riding `dragon`, with their UUID: the pin's
/// `Entity.getControllingPassenger` asks the template's species (a wandering
/// trader has no rider seat), so the port reads the passenger list and matches
/// it against the server's players.
fn ridden_by(host: &mut dyn ServerHost, dragon: EntityRef) -> Option<(EntityRef, u128)> {
    let players: Vec<(u128, u32)> = host
        .players()
        .server_players()
        .into_iter()
        .map(|player| (player.uuid(), player.entity().id()))
        .collect();
    let passengers = dragon.passengers(host)?;
    passengers.into_iter().find_map(|passenger| {
        let id = passenger.id();
        let found = players.iter().find(|(_, player)| *player == id);
        let uuid = found.map(|(uuid, _)| *uuid)?;
        Some((passenger, uuid))
    })
}

/// One tick of a ridden dragon (`DragonBaseEntity.travel():2080-2168`): the
/// rider's keys move it in their yaw frame; sneaking gets off, as
/// `Player.rideTick`'s `wantsToStopRiding` does.
fn steer(
    host: &mut dyn ServerHost,
    dragon: EntityRef,
    position: [f64; 3],
    rider: EntityRef,
    uuid: u128,
    days: i32,
) {
    let flags = INPUTS
        .lock()
        .expect("iceandfire rider input lock poisoned")
        .get(&uuid)
        .copied()
        .unwrap_or(0);
    let input = RiderInput::from_flags(flags);
    if input.sneak {
        rider.stop_riding(host);
        return;
    }
    let yaw = rider.rotation(host).map_or(0.0, |rotation| rotation[0]);
    let to = rider_step(position, yaw, input, days, DRAGON_FLIGHT_CEILING);
    if to != position {
        dragon.teleport_to(host, to, None);
    }
}

/// A player attacked an entity: if they ride a grown fire dragon, the strike
/// starts the jar's fire-charge fuse (`DragonBaseEntity.travel:2376-2380`).
pub(crate) fn rider_attack(host: &mut dyn ServerHost, _event: &mut AttackEntityEvent<'_>) {
    let Some(player) = host.players().acting_player() else {
        return;
    };
    let Some(dragon) = player.entity().vehicle(host) else {
        return;
    };
    if kind_of(host, dragon).as_deref() != Some(DRAGON) {
        return;
    }
    if !can_charge(dragon_stage(days_of(host, dragon))) {
        return;
    }
    let Some(uuid) = dragon.uuid(host) else {
        return;
    };
    let mut charges = CHARGES.lock().expect("iceandfire charge lock poisoned");
    if charges.len() > 1024 {
        charges.clear();
    }
    charges.entry(uuid).or_insert_with(ChargeFuse::start);
}

/// One tick of a ridden dragon's charge fuse: on the 20th tick after a strike
/// the charge leaves the dragon's head along the rider's look
/// (`FireDragonEntity.riderShootFire:155-176`).
fn charge_tick(host: &mut dyn ServerHost, dragon: EntityRef, rider: EntityRef) {
    let Some(uuid) = dragon.uuid(host) else {
        return;
    };
    let fires = {
        let mut charges = CHARGES.lock().expect("iceandfire charge lock poisoned");
        let fires = charges
            .get_mut(&uuid)
            .map(ChargeFuse::step)
            .unwrap_or(false);
        if fires {
            charges.remove(&uuid);
        }
        fires
    };
    if fires {
        shoot_charge(host, dragon, rider);
    }
}

/// The charge's shot: one fireball ahead of the dragon's eye, its motion the
/// rider's look with the jar's gaussian inaccuracy, owned by the dragon so the
/// impact can tell it apart (`FireDragonEntity.riderShootFire:166-176`).
fn shoot_charge(host: &mut dyn ServerHost, dragon: EntityRef, rider: EntityRef) {
    let Some(eye) = dragon.eye_position(host) else {
        return;
    };
    let Some(uuid) = dragon.uuid(host) else {
        return;
    };
    let Some(rotation) = rider.rotation(host) else {
        return;
    };
    let Some(level) = dragon.level(host) else {
        return;
    };
    let look = look_vector(rotation[0], rotation[1]);
    let draws = level.with_random(host, |random| {
        [
            random.next_gaussian(),
            random.next_gaussian(),
            random.next_gaussian(),
        ]
    });
    let jitter = draws.unwrap_or([0.0; 3]);
    let motion = [
        look[0] + jitter[0] * CHARGE_INACCURACY,
        look[1] + jitter[1] * CHARGE_INACCURACY,
        look[2] + jitter[2] * CHARGE_INACCURACY,
    ];
    let at = [
        eye[0] + look[0] * CHARGE_SPAWN_OFFSET,
        eye[1] + look[1] * CHARGE_SPAWN_OFFSET,
        eye[2] + look[2] * CHARGE_SPAWN_OFFSET,
    ];
    let doubles: Vec<Tag> = motion.iter().map(|c| Tag::Double(c.to_bits())).collect();
    let mut nbt = Compound::new();
    nbt.insert("Motion".into(), Tag::List(doubles));
    nbt.insert("Owner".into(), Tag::IntArray(uuid_ints(uuid)));
    // The jar's charge is no explosion: its area destruction is its own
    // (`destroyAreaCharge`), not the fireball's.
    nbt.insert("ExplosionPower".into(), Tag::Byte(0));
    let Some(id) = host.summon(level.dimension_id(), CHARGE, at, nbt) else {
        return;
    };
    // The summon's saved `Owner` alone leaves the engine's owner unresolved
    // (`Who` is set from `Projectile.setOwner`, not from a loaded compound), so
    // the projectile is told its owner too: the impact then reports it and
    // vanilla's own owner exclusion applies.
    let Some(entity) = host.entity(id) else {
        return;
    };
    if let Some(projectile) = host.projectile(entity) {
        let _ = projectile.set_owner(host, Some(dragon));
    }
}

/// The port wants every projectile impact: without a listener the tick keeps no
/// copy of a flying projectile to tell (`Hooks::hears_projectile_impacts`).
pub(crate) fn hears_impacts(event: &mut HearsProjectileImpactsEvent) {
    event.hears = true;
}

/// A projectile hit something: this port's fire charge hurts what it hit for
/// the jar's stage-scaled damage and is spent (`DragonChargeEntity.onHit`); an
/// ally is passed through and any other projectile is left alone.
pub(crate) fn projectile_impact(
    host: &mut dyn ServerHost,
    event: &mut ProjectileImpactEvent<'_>,
) -> Flow {
    if event.kind != CHARGE {
        return Flow::Continue;
    }
    let Some(projectile) = host.entity(event.projectile) else {
        return Flow::Continue;
    };
    let Some(owner) = charge_owner(host, event.owner, projectile) else {
        return Flow::Continue;
    };
    if kind_of(host, owner).as_deref() != Some(DRAGON) {
        return Flow::Continue;
    }
    if let Some(target) = event.entity.and_then(|id| host.entity(id)) {
        let same_team =
            owner_of(host, owner).is_some_and(|owner_uuid| Some(owner_uuid) == target.uuid(host));
        if !charge_damages_target(target.id() == owner.id(), same_team) {
            // An ally: the jar's charge flies on. Cancelling the hit keeps the
            // projectile (the pin's own contract) and stops the vanilla burst.
            return Flow::Cancel;
        }
        let stage = dragon_stage(days_of(host, owner));
        let _ = target.hurt(
            host,
            CHARGE_DAMAGE_TYPE,
            charge_damage(stage),
            Some(projectile),
            Some(owner),
        );
    }
    let _ = projectile.discard(host);
    Flow::Cancel
}

/// The dragon a charge belongs to: the impact's owner when the engine resolved
/// it, else the `Owner` its compound saved.
fn charge_owner(host: &mut dyn ServerHost, owner: u32, projectile: EntityRef) -> Option<EntityRef> {
    if let Some(entity) = host.entity(owner) {
        return Some(entity);
    }
    let nbt = projectile.nbt(host)?;
    let Tag::IntArray(parts) = Tag::Compound(nbt).get("Owner")?.clone() else {
        return None;
    };
    let uuid = ints_uuid(&parts)?;
    host.entity_by_uuid(mod_api::EntityUuid(uuid))
}

/// An entity's type id (`minecraft:cow`).
fn kind_of(host: &mut dyn ServerHost, entity: EntityRef) -> Option<String> {
    entity.kind(host).map(|kind| kind.id(host))
}

/// The dragon's age in days right now: the tracked age (advanced every tick),
/// else its saved `AgeTicks`.
fn days_of(host: &mut dyn ServerHost, dragon: EntityRef) -> i32 {
    let tracked = dragon.uuid(host).and_then(|uuid| {
        GROWING
            .lock()
            .expect("iceandfire age state lock poisoned")
            .get(&uuid)
            .map(|state| age_days(state.age.ticks()))
    });
    if let Some(days) = tracked {
        return days;
    }
    let Some(nbt) = dragon.nbt(host) else {
        return 0;
    };
    match Tag::Compound(nbt).get(AGE_TICKS_TAG) {
        Some(Tag::Int(ticks)) => age_days(*ticks),
        _ => 0,
    }
}

/// A dragon's ageing state between ticks: upstream keeps `AgeTicks` in the mob's
/// synched data and `AgingDisabled` beside it.
struct Growing {
    age: Age,
    disabled: bool,
}

/// Every dragon's age in memory by UUID, seeded from its `AgeTicks` tag on first
/// sight (the `BITES` pattern). The tag is written back at each day boundary, so a
/// reload loses at most the current day's fraction.
static GROWING: LazyLock<Mutex<HashMap<u128, Growing>>> =
    LazyLock::new(|| Mutex::new(HashMap::new()));

/// What one tick of ageing decided, acted on after the lock is released.
struct AgePlan {
    ticks: i32,
    refresh: bool,
    save: bool,
}

/// One tick of the dragon's age: seed on first sight, advance, and on a day boundary
/// refresh the attributes and save the age (`IafDragonLogic.java:196-199`).
fn age_tick(host: &mut dyn ServerHost, dragon: EntityRef) -> Option<i32> {
    let uuid = dragon.uuid(host)?;
    let known = GROWING
        .lock()
        .expect("iceandfire age state lock poisoned")
        .contains_key(&uuid);
    let seed = if known {
        None
    } else {
        Some(seed_of(dragon.nbt(host)?))
    };
    let (plan, ticks) = {
        let mut growing = GROWING.lock().expect("iceandfire age state lock poisoned");
        if growing.len() > 1024 {
            growing.clear();
        }
        let mut plan = None;
        if let Some((ticks, disabled)) = seed {
            growing.insert(
                uuid,
                Growing {
                    age: Age::seed(ticks),
                    disabled,
                },
            );
            // The spawn refresh: upstream refreshes a new dragon's attributes at finalizeSpawn.
            plan = Some(AgePlan {
                ticks,
                refresh: true,
                save: false,
            });
        }
        let mut ticks = None;
        if let Some(state) = growing.get_mut(&uuid) {
            if !state.disabled {
                let step = state.age.advance();
                if step.day {
                    plan = Some(AgePlan {
                        ticks: step.ticks,
                        refresh: true,
                        save: true,
                    });
                }
            }
            // Every tick reports the current age, not only the ticks that act: the bite
            // reads it on every hit (returning `None` here once read as age 0).
            ticks = Some(state.age.ticks());
        }
        (plan, ticks)
    };
    if let Some(plan) = plan {
        if plan.refresh {
            set_attributes(host, dragon, age_days(plan.ticks));
        }
        if plan.save {
            let mut nbt = Compound::new();
            nbt.insert(AGE_TICKS_TAG.into(), Tag::Int(plan.ticks));
            dragon.merge_nbt(host, nbt);
        }
    }
    ticks
}

/// A dragon's saved age and ageing switch from its own compound
/// (`DragonBaseEntity.java:857,874`).
fn seed_of(nbt: Compound) -> (i32, bool) {
    let data = Tag::Compound(nbt);
    let ticks = match data.get(AGE_TICKS_TAG) {
        Some(Tag::Int(ticks)) => *ticks,
        _ => 0,
    };
    let disabled = matches!(data.get(AGING_DISABLED_TAG), Some(Tag::Byte(1)));
    (ticks, disabled)
}

/// Every dragon's hunger in memory by UUID, seeded from its `Hunger` tag on first
/// sight (the `GROWING` pattern).
static HUNGER: LazyLock<Mutex<HashMap<u128, Hunger>>> =
    LazyLock::new(|| Mutex::new(HashMap::new()));

/// The `Hunger` a dragon's compound carries, clamped by `setHunger`'s own rule
/// (`DragonBaseEntity.java:856,974-976`).
fn hunger_of(nbt: Compound) -> i32 {
    match Tag::Compound(nbt).get(HUNGER_TAG) {
        Some(Tag::Int(points)) => *points,
        _ => 0,
    }
}

/// One tick of a dragon's hunger (`IafDragonLogic.java:202-205`): seed on first
/// sight, then one point per `hungerTickRate`, saved when it falls.
fn hunger_tick(host: &mut dyn ServerHost, dragon: EntityRef) {
    let Some(uuid) = dragon.uuid(host) else {
        return;
    };
    let known = HUNGER
        .lock()
        .expect("iceandfire hunger lock poisoned")
        .contains_key(&uuid);
    if !known {
        let Some(nbt) = dragon.nbt(host) else {
            return;
        };
        let points = hunger_of(nbt);
        HUNGER
            .lock()
            .expect("iceandfire hunger lock poisoned")
            .insert(uuid, Hunger::seed(points));
    }
    let dropped = {
        let mut hunger = HUNGER.lock().expect("iceandfire hunger lock poisoned");
        if hunger.len() > 1024 {
            hunger.clear();
        }
        hunger.get_mut(&uuid).and_then(Hunger::advance)
    };
    if let Some(points) = dropped {
        let mut nbt = Compound::new();
        nbt.insert(HUNGER_TAG.into(), Tag::Int(points));
        dragon.merge_nbt(host, nbt);
    }
}

/// Every corpse's death stage in memory by UUID, seeded from its `DeathStage` tag
/// (the `BITES` pattern). A dead body's compound does not keep a merged tag at this
/// pin (measured: the harvest's `merge_nbt` left no `DeathStage` while its loot drop
/// landed), so the stage lives here; a higher saved tag (a cleanup or a reload) wins.
/// A corpse's harvest state, kept in memory by UUID (the `BITES` pattern): a dead
/// body's compound does not keep a merged tag at this pin, and a transient read
/// failure must not restart the harvest.
#[derive(Clone, Copy)]
struct Corpse {
    stage: i32,
    days: i32,
}

/// Every corpse's state by UUID, seeded from its `DeathStage`/`AgeTicks` tags.
static CORPSES: LazyLock<Mutex<HashMap<u128, Corpse>>> =
    LazyLock::new(|| Mutex::new(HashMap::new()));

/// A corpse's death stage and age in days (`DragonBaseEntity.java:835,857`): the
/// saved facts when the compound reads, the tracked age always, kept in memory.
fn corpse_state(host: &mut dyn ServerHost, dragon: EntityRef) -> (i32, i32) {
    let Some(uuid) = dragon.uuid(host) else {
        return (0, 0);
    };
    let saved = dragon.nbt(host).map(|nbt| {
        let data = Tag::Compound(nbt);
        let stage = match data.get(DEATH_STAGE_TAG) {
            Some(Tag::Int(stage)) => *stage,
            _ => 0,
        };
        let days = match data.get(AGE_TICKS_TAG) {
            Some(Tag::Int(ticks)) => age_days(*ticks),
            _ => 0,
        };
        (stage, days)
    });
    let grown = {
        let growing = GROWING.lock().expect("iceandfire age state lock poisoned");
        growing.get(&uuid).map(|state| age_days(state.age.ticks()))
    };
    let mut corpses = CORPSES
        .lock()
        .expect("iceandfire corpse state lock poisoned");
    if corpses.len() > 1024 {
        corpses.clear();
    }
    let entry = corpses.entry(uuid).or_insert(Corpse { stage: 0, days: 0 });
    if let Some((stage, days)) = saved {
        entry.stage = entry.stage.max(stage);
        entry.days = entry.days.max(days);
    }
    if let Some(days) = grown {
        entry.days = entry.days.max(days);
    }
    (entry.stage, entry.days)
}

/// A dying fire dragon drops nothing on its own: upstream's `dropFromLootTable` is a
/// no-op and its body is harvested by hand instead
/// (`DragonBaseEntity.java:2603,1290-1317`). The template mob's own table is dropped.
pub(crate) fn dragon_drops(event: &mut LivingDropsEvent<'_>) -> Flow {
    if event.kind != DRAGON {
        return Flow::Continue;
    }
    event.drops.clear();
    Flow::Cancel
}

/// A player right-clicks a dragon: a live one is mounted by its owner
/// (`DragonBaseEntity.java:1197-1207`); a corpse is harvested for its death stage
/// (`:1291-1317`). A glass bottle before half the stages
/// fills the blood, an empty hand takes the heart at the halfway stage, the skull
/// at the last one (which discards the body), and one roll of the carried table
/// otherwise. Only the empty-hand random drop is a table roll: the other stages
/// name their items directly.
pub(crate) fn entity_interact(
    host: HostSide<'_>,
    event: &mut EntityInteractEvent<'_>,
) -> Option<InteractionResult> {
    let HostSide::Server(host) = host else {
        return None;
    };
    if event.kind != DRAGON {
        return None;
    }
    // Once per hand: the main hand acts, the off hand is left to the game.
    if event.hand != Hand::Main {
        return None;
    }
    let dragon = host.entity(u32::try_from(event.entity).ok()?)?;
    let dead = host.living(dragon).is_some_and(|living| {
        living.alive(host) == Some(false) || living.health(host).is_some_and(|health| health <= 0.0)
    });
    if !dead {
        return mount_click(host, dragon, event);
    }
    let held = match event.stack {
        None => Held::Empty,
        Some(stack) if key(host, GLASS_BOTTLE) == Some(stack.item()) => Held::Bottle,
        Some(_) => Held::Other,
    };
    let (stage, days) = corpse_state(host, dragon);
    let action = harvest_action(
        held,
        stage,
        death_stage_max(days),
        is_male(host, dragon),
        dragon_stage(days),
    );
    match action {
        Harvest::Nothing => None,
        Harvest::Blood => {
            spawn_at(host, dragon, DRAGON_BLOOD);
            advance_stage(host, dragon, stage, days);
            Some(InteractionResult::SuccessServer)
        }
        Harvest::Heart { egg } => {
            spawn_at(host, dragon, DRAGON_HEART);
            if egg {
                spawn_at(host, dragon, EGG_ITEM);
            }
            advance_stage(host, dragon, stage, days);
            Some(InteractionResult::SuccessServer)
        }
        Harvest::Skull => {
            spawn_at(host, dragon, DRAGON_SKULL);
            dragon.discard(host);
            Some(InteractionResult::SuccessServer)
        }
        Harvest::Loot => {
            harvest(host, dragon);
            Some(InteractionResult::SuccessServer)
        }
    }
}

/// The click on a live dragon: its owner mounts it with an empty hand and no
/// sneaking (`DragonBaseEntity.java:1197-1207`). The jar has no saddle item; a
/// non-empty hand falls through to the game, as upstream's `PASS` does.
fn mount_click(
    host: &mut dyn ServerHost,
    dragon: EntityRef,
    event: &EntityInteractEvent<'_>,
) -> Option<InteractionResult> {
    let player = host.players().acting_player()?;
    let rider = player.entity();
    let request = MountRequest {
        owned: owner_of(host, dragon) == Some(player.uuid()),
        empty_hand: event.stack.is_none(),
        sneaking: rider.is_shift_key_down(host) == Some(true),
        stage: dragon_stage(days_of(host, dragon)),
        player_is_passenger: rider.vehicle(host).is_some(),
        dragon_has_rider: ridden_by(host, dragon).is_some(),
    };
    if !can_mount(request) {
        return None;
    }
    if !rider.start_riding(host, dragon, true) {
        return None;
    }
    Some(InteractionResult::SuccessServer)
}

/// One item spawned at the corpse (`DragonBaseEntity.spawnAtLocation`), by id.
fn spawn_at(host: &mut dyn ServerHost, dragon: EntityRef, id: &str) {
    let (Some(position), Some(level)) = (dragon.position(host), dragon.level(host)) else {
        return;
    };
    let Some(item) = key(host, id) else {
        return;
    };
    let Some(stack) = ItemStack::new(item, 1) else {
        return;
    };
    let at = [
        position[0].floor() as i32,
        position[1].floor() as i32,
        position[2].floor() as i32,
    ];
    let _ = level.pop_resource(host, at, stack);
}

/// The next death stage, kept in memory and saved back (`:1317`).
fn advance_stage(host: &mut dyn ServerHost, dragon: EntityRef, stage: i32, days: i32) {
    if let Some(uuid) = dragon.uuid(host) {
        CORPSES
            .lock()
            .expect("iceandfire corpse state lock poisoned")
            .insert(
                uuid,
                Corpse {
                    stage: stage + 1,
                    days,
                },
            );
    }
    let mut save = Compound::new();
    save.insert(DEATH_STAGE_TAG.into(), Tag::Int(stage + 1));
    dragon.merge_nbt(host, save);
}

/// Whether the dragon is male (`Gender` 1, `DragonBaseEntity.java:831`).
fn is_male(host: &mut dyn ServerHost, dragon: EntityRef) -> bool {
    let Some(nbt) = dragon.nbt(host) else {
        return false;
    };
    matches!(Tag::Compound(nbt).get(GENDER_TAG), Some(Tag::Byte(1)))
}

/// One harvest click: roll the corpse's loot table, run the jar's `dragon_loot`
/// transform on the first stack and drop it, then advance the death stage
/// (`DragonBaseEntity.java:1314-1317`).
fn harvest(host: &mut dyn ServerHost, dragon: EntityRef) {
    let (stage, days) = corpse_state(host, dragon);
    if stage >= death_stage_max(days) {
        return;
    }
    let Some(nbt) = dragon.nbt(host) else {
        return;
    };
    let male = matches!(Tag::Compound(nbt).get(GENDER_TAG), Some(Tag::Byte(1)));
    let table = dead_loot_table(male, stage, days);
    let (Some(position), Some(level)) = (dragon.position(host), dragon.level(host)) else {
        return;
    };
    let rolled = level
        .roll_loot(host, table, position, None, Some(dragon))
        .ok()
        .flatten()
        .unwrap_or_default();
    if let Some(stack) = rolled.into_iter().next() {
        // The jar's function draws from the dragon's own random; this port has the
        // level's stream (the breath's deviation).
        let roll = level
            .with_random(host, |random| random.next_int_bound(1_000_000).unwrap_or(0))
            .unwrap_or(0);
        if let Some(drop) = transformed(host, stack, days, roll as u32) {
            let at = [
                position[0].floor() as i32,
                position[1].floor() as i32,
                position[2].floor() as i32,
            ];
            let dropped = drop.item();
            let _ = level.pop_resource(host, at, drop);
            // The jar's drop sound (`getRandomDrop:1338-1345`): bone rattles like a
            // skeleton, everything else rustles like armour.
            if let Some(id) = LOOT_ITEMS
                .into_iter()
                .find(|id| key(host, id) == Some(dropped))
            {
                level.play_sound(
                    host,
                    harvest_sound(id),
                    position,
                    SoundSource::Hostile,
                    1.0,
                    1.0,
                );
            }
        }
    }
    advance_stage(host, dragon, stage, days);
}

/// The jar's `dragon_loot` transform on one rolled stack (`DragonLootFunction.run`):
/// the item and count [`dragon_loot`] decides, as a new stack.
fn transformed(
    host: &mut dyn ServerHost,
    stack: ItemStack,
    days: i32,
    roll: u32,
) -> Option<ItemStack> {
    let item = stack.item();
    let id = LOOT_ITEMS
        .into_iter()
        .find(|id| key(host, id) == Some(item))?;
    let (wanted, count) = dragon_loot(id, days, roll)?;
    if count <= 0 {
        return None;
    }
    let key = key(host, wanted)?;
    let mut drop = if key == item {
        stack
    } else {
        ItemStack::new(key, 1)?
    };
    drop.set_count(count as u32).ok()?;
    Some(drop)
}

/// A carried item's key in this process (`ItemsHost::item_key`).
fn key(host: &mut dyn ServerHost, id: &str) -> Option<ItemKey> {
    host.item_key(&Identifier::parse_namespaced(id)?)
}

/// Write the jar's attribute bases for `days`
/// (`DragonBaseEntity.refreshDirtyAttributes():951-968`).
fn set_attributes(host: &mut dyn ServerHost, dragon: EntityRef, days: i32) {
    let Some(living) = host.living(dragon) else {
        return;
    };
    let attributes = refresh(days);
    living.set_attribute_base(host, MAX_HEALTH, attributes.max_health);
    living.set_attribute_base(host, MOVEMENT_SPEED, attributes.movement_speed);
    living.set_attribute_base(host, FOLLOW_RANGE, attributes.follow_range);
}

/// The bite's damage at `days`: the jar's attack-damage interpolation, truncated as
/// its cast does (`IafDragonLogic.java:408`). The jar reads the `ATTACK_DAMAGE`
/// attribute, whose base `refreshDirtyAttributes` writes; the template has no such
/// attribute to write (see [`MAX_HEALTH`]), so the same rule is applied directly.
fn grown_bite_damage(days: i32) -> f32 {
    bite_damage(refresh(days).attack_damage)
}

/// A player the dragon can see, as the tick needs it.
struct Nearby {
    uuid: u128,
    player: PlayerRef,
    at: [f64; 3],
}

/// One dragon's bite: the player it aims at and the animation's state. Upstream
/// keeps the target on the mob; a template mob has no field a port may write, so
/// the state lives here, keyed by the dragon's UUID (the `ARMING` pattern).
struct Attack {
    target: u128,
    bite: Bite,
}

/// Bites in progress, by dragon UUID. An animation is 35 ticks of presentation and
/// nothing saved depends on it: a world reload restarts it (recorded deviation).
static BITES: LazyLock<Mutex<HashMap<u128, Attack>>> = LazyLock::new(|| Mutex::new(HashMap::new()));

/// What the melee state machine decided this tick, decided under the lock and acted
/// on after it is released (a host call inside the lock would be a hazard).
enum Melee {
    Land(PlayerRef),
    Forget,
    Idle,
}

/// The fire dragon's bite: upstream's `FireDragonEntity.aiStep` starts a bite when
/// the target is inside the dragon's inflated box, and `IafDragonLogic.updateDragonAttack`
/// lands it inside the window and the reach. A tamed dragon is not given a target
/// (`DragonAITargetNonTamedGoal.canUse` is false when tamed), so it never bites.
/// The dragon's age sizes its aggro box, its reach and its bite
/// (`FireDragonEntity.java:107`, `IafDragonLogic.java:405-408`).
fn bite(
    host: &mut dyn ServerHost,
    dragon: EntityRef,
    position: [f64; 3],
    target: Option<&Nearby>,
    days: i32,
) {
    let render_size = f64::from(render_size(days));
    let (Some(uuid), Some(dragon_box)) = (dragon.uuid(host), dragon.bounding_box(host)) else {
        return;
    };
    let plan = {
        let mut bites = BITES.lock().expect("iceandfire bite state lock poisoned");
        if bites.len() > 1024 {
            bites.clear();
        }
        let Some(target) = target else {
            // No target (tamed, or nobody in range): the bite in progress is dropped,
            // as upstream clears its target.
            bites.remove(&uuid);
            return;
        };
        let Some(attack) = bites.get_mut(&uuid) else {
            let reachable = target
                .player
                .entity()
                .bounding_box(host)
                .is_some_and(|player| {
                    intersects(grown(dragon_box, aggro_inflate(render_size)), player)
                });
            if reachable {
                bites.insert(
                    uuid,
                    Attack {
                        target: target.uuid,
                        bite: Bite::start(),
                    },
                );
                return;
            }
            return;
        };
        if attack.target != target.uuid {
            // Upstream bites the target it has; a changed target restarts the animation.
            Melee::Forget
        } else {
            let step = attack.bite.step();
            let plan = if step.hit && within_reach(distance(position, target.at), render_size) {
                Melee::Land(target.player)
            } else {
                Melee::Idle
            };
            if step.over {
                bites.remove(&uuid);
            }
            plan
        }
    };
    match plan {
        Melee::Land(player) => {
            // `IafDragonLogic.attackTarget`: `damageSources().mobAttack(this.dragon)`, so
            // the dragon is both the direct and the causing source, for the damage its
            // `ATTACK_DAMAGE` attribute holds upstream (grown with its age).
            let damage = grown_bite_damage(days);
            let _ = player.entity().hurt(
                host,
                "minecraft:mob_attack",
                damage,
                Some(dragon),
                Some(dragon),
            );
        }
        Melee::Forget => {
            BITES
                .lock()
                .expect("iceandfire bite state lock poisoned")
                .remove(&uuid);
        }
        Melee::Idle => {}
    }
}

/// Every dragon's breath between ticks (`fireBreathTicks`, `burnProgress`), by UUID, like
/// the bite's state: upstream keeps them on the mob, a template mob has no field a port may
/// write. A breath is presentation and nothing saved depends on it.
static BREATHS: LazyLock<Mutex<HashMap<u128, Breath>>> =
    LazyLock::new(|| Mutex::new(HashMap::new()));

/// The fire dragon's breath: upstream's `tryScorchTarget` (`DragonBaseEntity.java:2855-2868`)
/// and `performNormalBreathAttack` (`:2778-2815`), with the progress rules of
/// `IafDragonLogic.updateDragonCommon` (`:283-292`). The entity damage, ignition, particles
/// and sound are not carried (the breath's stated gaps in `notes.md`).
fn breath(
    host: &mut dyn ServerHost,
    dragon: EntityRef,
    position: [f64; 3],
    target: Option<&Nearby>,
    days: i32,
) {
    let Some(uuid) = dragon.uuid(host) else {
        return;
    };
    let Some(level) = dragon.level(host) else {
        return;
    };
    let Some(target) = target else {
        // No target: upstream clears the breath's state.
        BREATHS
            .lock()
            .expect("iceandfire breath state lock poisoned")
            .remove(&uuid);
        return;
    };
    let (tick, ticks) = {
        let mut breaths = BREATHS
            .lock()
            .expect("iceandfire breath state lock poisoned");
        if breaths.len() > 1024 {
            breaths.clear();
        }
        let state = breaths.entry(uuid).or_default();
        let tick = state.step(breath_cap(days), true);
        (tick, state.ticks())
    };
    // `isActuallyBreathingFire` (`DragonBaseEntity.java:1575-1577`): the breath only reaches
    // the world once it has run past 20 ticks; a capped one is reset by the step above.
    if tick.stopped || ticks <= 20 {
        return;
    }
    let Some(eye) = dragon.eye_position(host) else {
        return;
    };
    // `tryScorchTarget`: the target's own height, led toward it by the breath's progress
    // (`Mth.clamp(fireBreathTicks, 0, 40)` of the way from the dragon).
    let lead = f64::from(ticks.clamp(0, 40)) / 40.0;
    let point = [
        position[0] + (target.at[0] - position[0]) * lead,
        target.at[1],
        position[2] + (target.at[2] - position[2]) * lead,
    ];
    for sample in breath_samples(eye, point, tick.progress) {
        if position_seen(host, level, eye, sample) {
            continue;
        }
        // The jar clips from the eye to the sample and destroys where the ray stops
        // (`DragonBaseEntity.java:2799-2806`).
        if let Some(hit) = level.clip(host, eye, sample, ClipBlock::Collider, ClipFluid::None) {
            let center = if hit.miss {
                [
                    hit.location[0].floor() as i32,
                    hit.location[1].floor() as i32,
                    hit.location[2].floor() as i32,
                ]
            } else {
                hit.block
            };
            destroy_area(host, level, dragon, days, center);
        }
    }
    // A full breath attacks a random area within ±1.5 of the target when it can be seen
    // (`DragonBaseEntity.java:2808-2814`).
    if tick.progress >= BREATH_FULL_PROGRESS && position_seen(host, level, eye, point) {
        let spawn = level
            .with_random(host, |random| {
                [
                    point[0] + f64::from(random.next_float()) * 3.0 - 1.5,
                    point[1] + f64::from(random.next_float()) * 3.0 - 1.5,
                    point[2] + f64::from(random.next_float()) * 3.0 - 1.5,
                ]
            })
            .unwrap_or(point);
        destroy_area(
            host,
            level,
            dragon,
            days,
            [
                spawn[0].floor() as i32,
                spawn[1].floor() as i32,
                spawn[2].floor() as i32,
            ],
        );
    }
}

/// `DragonBaseEntity.canPositionBeSeen` (`:1347-1351`): the ray from the eye to the point
/// either misses or stops within one block of it.
fn position_seen(
    host: &mut dyn ServerHost,
    level: LevelRef,
    from: [f64; 3],
    point: [f64; 3],
) -> bool {
    match level.clip(host, from, point, ClipBlock::Collider, ClipFluid::None) {
        Some(hit) => hit.miss || squared_distance(hit.location, point) <= 1.0,
        None => false,
    }
}

/// `IafDragonDestructionManager.destroyAreaBreath`'s block half (`:35-86`): every cell of
/// the breath's area whose coin (or distance roll) passes is attacked.
fn destroy_area(
    host: &mut dyn ServerHost,
    level: LevelRef,
    dragon: EntityRef,
    days: i32,
    center: [i32; 3],
) {
    let area = breath_area(dragon_stage(days), center);
    // Vanilla's default when the rule cannot be read: a failed read must not silently
    // disarm the breath.
    let griefing = match host.game_rule("mob_griefing") {
        Ok(GameRuleValue::Bool(value)) => value,
        _ => true,
    };
    if griefing {
        let center_at = [
            f64::from(center[0]),
            f64::from(center[1]),
            f64::from(center[2]),
        ];
        for x in area.min[0]..=area.max[0] {
            for y in area.min[1]..=area.max[1] {
                for z in area.min[2]..=area.max[2] {
                    let dist_sqr =
                        squared_distance([f64::from(x), f64::from(y), f64::from(z)], center_at);
                    let draws = level
                        .with_random(host, |random| (random.next_boolean(), random.next_float()));
                    let Some((coin, roll)) = draws else {
                        continue;
                    };
                    if breath_attacks(area.falloff, dist_sqr, coin, roll) {
                        attack_block(host, level, [x, y, z], griefing);
                    }
                }
            }
        }
    }
    // The entity half is not gated on mob griefing (upstream's damage loop runs after
    // the block loop, whatever `canMobGrief` said).
    damage_breath_targets(host, level, dragon, days, center, area.damage_radius);
}

/// The damage type of the breath's entity attack. The jar's own
/// `iceandfire:dragon_fire` damage type is a data-pack registry entry the pin's mod
/// surface cannot register; a vanilla entity attack stands in, and the jar's ignition
/// is applied explicitly below (a stated deviation in `notes.md`).
const BREATH_DAMAGE_TYPE: &str = "minecraft:mob_attack";

/// The entity half of `destroyAreaBreath` (`IafDragonDestructionManager.java:86-103`):
/// every living entity inside `AABB(center ± damageRadius)` that is not the dragon, not
/// on its team and in its line of sight takes `stage * attackDamageFire` and, being a
/// fire dragon's target, is ignited for `5 + stage*5` seconds.
fn damage_breath_targets(
    host: &mut dyn ServerHost,
    level: LevelRef,
    dragon: EntityRef,
    days: i32,
    center: [i32; 3],
    radius: f64,
) {
    let (min, max) = breath_damage_box(center, radius);
    let Some(entities) = level.entities_in(host, min, max) else {
        return;
    };
    let Some(dragon_uuid) = dragon.uuid(host) else {
        return;
    };
    let Some(dragon_living) = host.living(dragon) else {
        return;
    };
    let owner = owner_of(host, dragon);
    let stage = dragon_stage(days);
    let damage = breath_damage(stage);
    let fire_ticks = breath_fire_ticks(stage);
    for entity in entities {
        if host.living(entity).is_none() {
            continue;
        }
        let uuid = entity.uuid(host);
        // `DragonUtils.onSameTeam` for the surface this port carries: the dragon's
        // owner tag names the player it must never hurt (scoreboard teams are out).
        let same_team = owner.is_some() && owner == uuid;
        let seen = dragon_living
            .has_line_of_sight(host, entity)
            .unwrap_or(false);
        if !breath_damages_target(uuid == Some(dragon_uuid), same_team, seen) {
            continue;
        }
        let _ = entity.hurt(host, BREATH_DAMAGE_TYPE, damage, Some(dragon), Some(dragon));
        let _ = entity.set_remaining_fire_ticks(host, fire_ticks);
    }
}

/// The owner a dragon's `iceandfire:Owner` tag names, in vanilla's 4-int UUID form
/// (`NbtUtils.loadUUID`): the hatch's bond.
fn owner_of(host: &mut dyn ServerHost, entity: EntityRef) -> Option<u128> {
    let data = Tag::Compound(entity.nbt(host)?);
    let Tag::IntArray(parts) = data.get(OWNER_TAG)? else {
        return None;
    };
    ints_uuid(parts)
}

/// The UUID vanilla's four-int array form reads back (`NbtUtils.loadUUID`).
fn ints_uuid(parts: &[i32]) -> Option<u128> {
    let [a, b, c, d] = <[i32; 4]>::try_from(parts).ok()?;
    let hi = (u64::from(a as u32) << 32) | u64::from(b as u32);
    let lo = (u64::from(c as u32) << 32) | u64::from(d as u32);
    Some(u128::from(hi) << 64 | u128::from(lo))
}

/// `IafDragonDestructionManager.attackBlock` (`:196-227`) for the fire dragon, as far as
/// the port carries its results: leaves, flowers, crops and snow burn to air; other blocks
/// keep their state; and on a coin flip fire is placed above a solid occluding block with
/// room above it. The charred family and ash are not carried.
fn attack_block(host: &mut dyn ServerHost, level: LevelRef, pos: [i32; 3], griefing: bool) {
    let Some(state) = level.block_state(host, pos) else {
        return;
    };
    let resistance = host
        .block_states()
        .explosion_resistance(state)
        .map_or(f64::INFINITY, f64::from);
    if !can_breath_break(griefing, resistance) {
        return;
    }
    let block = state.block();
    let plants = FirePlants {
        leaves: host
            .block_in_tag(block, "minecraft:leaves")
            .unwrap_or(false),
        flowers: host
            .block_in_tag(block, "minecraft:flowers")
            .unwrap_or(false),
        crops: host.block_in_tag(block, "minecraft:crops").unwrap_or(false),
        snow: host
            .block_state_id("minecraft:snow")
            .is_some_and(|snow| snow.block() == block),
    };
    let transform = fire_transform(plants);
    if transform == FireTransform::Burn {
        level.remove_block(host, pos, false);
    }
    // The transformed state is air when burned and the block itself otherwise
    // (`transformBlockFire`): only a kept block can be solid.
    let solid = transform == FireTransform::Keep
        && host.block_states().is_solid_render(state).unwrap_or(false);
    let above = [pos[0], pos[1] + 1, pos[2]];
    let above_replaceable = level
        .block_state(host, above)
        .and_then(|above| host.block_states().replaceable(above))
        .unwrap_or(false);
    // The pin reads `isSolidRender`, not `canOcclude`; the full-cube render test stands
    // for both (recorded deviation).
    let occludes = host.block_states().is_solid_render(state).unwrap_or(false);
    let coin = level
        .with_random(host, |random| random.next_boolean())
        .unwrap_or(false);
    if !(coin && fire_above(solid, above_replaceable, occludes)) {
        return;
    }
    let Some(fire) = host.block_state_id("minecraft:fire") else {
        return;
    };
    let _ = level.set_block(
        host,
        above,
        fire,
        BlockUpdateFlags::NEIGHBORS | BlockUpdateFlags::CLIENTS,
    );
}

/// The dragon's tamed flag and home, from the tags the hatch wrote. A dragon
/// `/summon`ed by hand carries neither: it is wild and its home is where it is.
fn bond(host: &mut dyn ServerHost, entity: EntityRef, position: [f64; 3]) -> (bool, [f64; 3]) {
    let Some(data) = entity.nbt(host) else {
        return (false, position);
    };
    // `Tag::get` takes the key as a `&str` and looks it up without allocating a key; the
    // compound is a plain map keyed by Java strings, which a mod cannot name.
    let data = Tag::Compound(data);
    let tamed = matches!(data.get(TAMED_TAG), Some(Tag::Byte(1)));
    let mut home = position;
    for (i, key) in HOME_TAGS.into_iter().enumerate() {
        if let Some(Tag::Int(value)) = data.get(key) {
            home[i] = f64::from(*value);
        }
    }
    (tamed, home)
}

/// The living, non-spectator players of `level`.
fn players_in(host: &mut dyn ServerHost, level: LevelRef) -> Vec<Nearby> {
    let Some(players) = level.online_players(host) else {
        return Vec::new();
    };
    players
        .into_iter()
        .filter(|player| {
            let entity = player.entity();
            entity.spectator(host) != Some(true)
                && host
                    .living(entity)
                    .is_some_and(|living| living.alive(host) == Some(true))
        })
        .filter_map(|player| {
            let uuid = player.uuid();
            let at = player.entity().position(host)?;
            Some(Nearby { uuid, player, at })
        })
        .collect()
}

/// The UUID of the closest living, non-spectator player in `level` to `from`: the
/// hatch's owner. The egg bonds with the player nearest the *egg*
/// (`item.iceandfire.dragonegg.jei_desc`); the pre-migration port measured to the world
/// origin instead, which is fixed here.
fn nearest_player(host: &mut dyn ServerHost, level: LevelRef, from: [f64; 3]) -> Option<u128> {
    players_in(host, level)
        .into_iter()
        .min_by(|a, b| squared_distance(a.at, from).total_cmp(&squared_distance(b.at, from)))
        .map(|nearby| nearby.uuid)
}

/// `uuid` in vanilla's UUID NBT form: four ints, most significant half first
/// (`NbtUtils.createUUID`).
fn uuid_ints(uuid: u128) -> Vec<i32> {
    let hi = (uuid >> 64) as u64;
    let lo = uuid as u64;
    vec![(hi >> 32) as i32, hi as i32, (lo >> 32) as i32, lo as i32]
}

fn squared_distance(a: [f64; 3], b: [f64; 3]) -> f64 {
    let (dx, dy, dz) = (a[0] - b[0], a[1] - b[1], a[2] - b[2]);
    dx * dx + dy * dy + dz * dz
}

/// The straight-line distance between two positions, as upstream's `distanceTo`.
fn distance(a: [f64; 3], b: [f64; 3]) -> f64 {
    squared_distance(a, b).sqrt()
}

/// Whether the block at `pos` is a flame an egg incubates in.
fn flame_at(level: &dyn LevelHost, pos: [i32; 3]) -> bool {
    level
        .block_state(pos)
        .and_then(|state| level.state_block(state))
        .is_some_and(is_flame)
}

/// The `age` of an egg, from the state's serialized form
/// (`iceandfire:dragon_egg[age=12]`). The API hands a block part no property reader, and
/// the value is the only property this block has.
fn age_of(serialized: &str) -> u8 {
    serialized
        .split_once('[')
        .and_then(|(_, properties)| {
            properties
                .trim_end_matches(']')
                .split(',')
                .find_map(parse_age)
        })
        .unwrap_or(0)
}

fn parse_age(property: &str) -> Option<u8> {
    let (key, value) = property.split_once('=')?;
    if key.trim() != AGE_PROPERTY {
        return None;
    }
    value.trim().parse().ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_age_is_read_from_the_serialized_state() {
        assert_eq!(age_of("iceandfire:dragon_egg[age=0]"), 0);
        assert_eq!(age_of("iceandfire:dragon_egg[age=71]"), 71);
        assert_eq!(age_of("iceandfire:dragon_egg[age=12,other=x]"), 12);
        assert_eq!(age_of("iceandfire:dragon_egg[other=x,age=7]"), 7);
    }

    #[test]
    fn a_state_without_an_age_is_age_zero() {
        assert_eq!(age_of("iceandfire:dragon_egg"), 0);
        assert_eq!(age_of("minecraft:stone"), 0);
        assert_eq!(age_of("iceandfire:dragon_egg[age=nonsense]"), 0);
    }

    #[test]
    fn an_owner_uuid_is_vanillas_four_ints() {
        assert_eq!(
            uuid_ints(0x1234_5678_9abc_def0_1122_3344_5566_7788),
            [0x1234_5678, 0x9abc_def0u32 as i32, 0x1122_3344, 0x5566_7788]
        );
        assert_eq!(uuid_ints(1), [0, 0, 0, 1]);
    }
}
