#!/usr/bin/env python3
"""Carry the frozen block family and the dragon ice from the pack jar.

Reads the LGPL jar at ``ports/_shared/licence-cache/iceandfire-2.0-beta.17.jar``
(never the upstream clone) and writes the port's content files for the nine
blocks: the jar's blockstates, block models, item models and textures
byte-identical, plus the 26.3 item definitions and loot tables and the
``horizon/block`` + ``horizon/item`` declarations. Re-runnable: ``--check``
reports drift and exits 1 instead of writing.

The block declarations are the port's own mapping of the jar's Java classes to
vanilla templates (``horizon-mod.toml`` content schema):

  * ``ReturningStateBlock`` (the seven ``frozen_*``) -> ``minecraft:stone`` (or
    ``minecraft:gravel`` for the falling one, ``minecraft:dirt_path`` for the
    path), with the jar's hardness/resistance and its ``SoundType.GLASS``;
  * ``GenericBlock`` (``dragon_ice``) -> ``minecraft:packed_ice`` (the jar sets
    friction 0.98);
  * ``IceSpikesBlock`` (``dragon_ice_spikes``) -> ``minecraft:stone`` with the
    jar's 1..15 x 0..8 x 1..15 shape (a partial outline is not a solid render)
    and no survival rule.

The jar's ``revert`` state property and its random-tick melt-back are not
carried (recorded in notes.md); the blockstates are single-variant, as the jar
ships them.
"""

import argparse
import json
import sys
import zipfile
from pathlib import Path

CAMPAIGN = Path(__file__).resolve().parents[3]
DEFAULT_JAR = CAMPAIGN / "ports/_shared/licence-cache/iceandfire-2.0-beta.17.jar"
DEFAULT_PORT = CAMPAIGN / "ports/iceandfire"

# The jar's nine blocks (IafBlocks.java: FROZEN_* and DRAGON_ICE*), with the
# port's template mapping. `raw` names the jar files copied byte-identical.
RAW = {
    "frozen_grass": [
        "assets/iceandfire/blockstates/frozen_grass.json",
        "assets/iceandfire/models/block/frozen_grass.json",
        "assets/iceandfire/models/item/frozen_grass.json",
    ],
    "frozen_dirt": [
        "assets/iceandfire/blockstates/frozen_dirt.json",
        "assets/iceandfire/models/block/frozen_dirt.json",
        "assets/iceandfire/models/item/frozen_dirt.json",
    ],
    "frozen_stone": [
        "assets/iceandfire/blockstates/frozen_stone.json",
        "assets/iceandfire/models/block/frozen_stone.json",
        "assets/iceandfire/models/item/frozen_stone.json",
    ],
    "frozen_cobblestone": [
        "assets/iceandfire/blockstates/frozen_cobblestone.json",
        "assets/iceandfire/models/block/frozen_cobblestone.json",
        "assets/iceandfire/models/item/frozen_cobblestone.json",
    ],
    "frozen_gravel": [
        "assets/iceandfire/blockstates/frozen_gravel.json",
        "assets/iceandfire/models/block/frozen_gravel.json",
        "assets/iceandfire/models/item/frozen_gravel.json",
    ],
    "frozen_dirt_path": [
        "assets/iceandfire/blockstates/frozen_dirt_path.json",
        "assets/iceandfire/models/block/frozen_dirt_path.json",
        "assets/iceandfire/models/item/frozen_dirt_path.json",
    ],
    "frozen_splinters": [
        "assets/iceandfire/blockstates/frozen_splinters.json",
        "assets/iceandfire/models/block/frozen_splinters.json",
        "assets/iceandfire/models/item/frozen_splinters.json",
    ],
    "dragon_ice": [
        "assets/iceandfire/blockstates/dragon_ice.json",
        "assets/iceandfire/models/block/dragon_ice.json",
        "assets/iceandfire/models/item/dragon_ice.json",
    ],
    "dragon_ice_spikes": [
        "assets/iceandfire/blockstates/dragon_ice_spikes.json",
        "assets/iceandfire/models/block/dragon_ice_spikes.json",
        "assets/iceandfire/models/item/dragon_ice_spikes.json",
    ],
}

# The port's block declarations: template + the jar's own numbers.
GLASS = "minecraft:glass"
SPIKE_SHAPE = [[0.0625, 0.0, 0.0625, 0.9375, 0.5, 0.9375]]
BLOCKS = {
    "frozen_grass": {
        "template": "minecraft:stone",
        "properties": {
            "hardness": 0.6,
            "explosion_resistance": 0.0,
            "sounds": GLASS,
            "requires_tool": False,
        },
    },
    "frozen_dirt": {
        "template": "minecraft:stone",
        "properties": {
            "hardness": 0.5,
            "explosion_resistance": 0.0,
            "sounds": GLASS,
            "requires_tool": False,
        },
    },
    "frozen_stone": {
        "template": "minecraft:stone",
        "properties": {
            "hardness": 1.5,
            "explosion_resistance": 1.0,
            "sounds": GLASS,
            "requires_tool": False,
        },
    },
    "frozen_cobblestone": {
        "template": "minecraft:stone",
        "properties": {
            "hardness": 2.0,
            "explosion_resistance": 2.0,
            "sounds": GLASS,
            "requires_tool": False,
        },
    },
    "frozen_gravel": {
        "template": "minecraft:gravel",
        "properties": {
            "hardness": 0.6,
            "explosion_resistance": 0.0,
            "sounds": GLASS,
            "requires_tool": False,
        },
    },
    "frozen_dirt_path": {
        "template": "minecraft:dirt_path",
        "properties": {
            "hardness": 0.6,
            "explosion_resistance": 0.0,
            "sounds": GLASS,
            "requires_tool": True,
        },
    },
    "frozen_splinters": {
        "template": "minecraft:stone",
        "properties": {
            "hardness": 2.0,
            "explosion_resistance": 1.0,
            "sounds": GLASS,
            "requires_tool": False,
        },
    },
    "dragon_ice": {
        "template": "minecraft:packed_ice",
        "properties": {
            "hardness": 0.5,
            "explosion_resistance": 0.0,
            "sounds": GLASS,
            "requires_tool": False,
        },
    },
    "dragon_ice_spikes": {
        "template": "minecraft:stone",
        "properties": {
            "hardness": 2.5,
            "explosion_resistance": 2.5,
            "sounds": GLASS,
            "requires_tool": True,
        },
        "shapes": {"default": SPIKE_SHAPE},
        "collision_shapes": {"default": SPIKE_SHAPE},
    },
}

def jar_files(jar, names):
    """The jar entries `names`, by path."""
    with zipfile.ZipFile(jar) as archive:
        return {name: archive.read(name) for name in names}


def texture_refs(jar, model_path):
    """Every iceandfire:block/<tex> a model references, directly or by parent."""
    with zipfile.ZipFile(jar) as archive:
        seen, textures, todo = set(), set(), [model_path]
        while todo:
            path = todo.pop()
            if path in seen:
                continue
            seen.add(path)
            try:
                model = json.loads(archive.read(path))
            except KeyError:
                continue
            for value in model.get("textures", {}).values():
                if value.startswith("iceandfire:block/"):
                    textures.add("assets/iceandfire/textures/block/" + value.split("/", 1)[1] + ".png")
            parent = model.get("parent")
            if parent:
                todo.append(
                    "assets/minecraft/models/" + parent + ".json"
                    if parent.startswith("block/") or parent.startswith("item/")
                    else "assets/" + parent.replace(":", "/models/") + ".json"
                )
        return sorted(textures)


def item_definition(name):
    return {"model": {"type": "minecraft:model", "model": f"iceandfire:item/{name}"}}


def block_declaration(name):
    return BLOCKS[name]


def convert_conditions(value):
    """1.21.1's plural `conditions` list -> 26.3's singular `condition` object.

    26.3 also names a condition's own kind `type`, not `condition`.
    """
    if isinstance(value, dict):
        out = {}
        for key, inner in value.items():
            if key == "conditions" and isinstance(inner, list) and len(inner) == 1:
                out["condition"] = convert_conditions(inner[0])
            elif key == "condition" and isinstance(inner, str):
                out["type"] = inner
            else:
                out[key] = convert_conditions(inner)
        return out
    if isinstance(value, list):
        return [convert_conditions(inner) for inner in value]
    return value


def loot_table(jar, name):
    # The spikes drop only under silk touch. The jar tests the enchantment through a
    # match_tool component predicate; 26.3's own `minecraft:tool/can_silk_touch`
    # predicate is exactly that test in the pin's dialect, so the one table is written
    # natively instead of converted (its component-predicate shape is 1.21.1's).
    if name == "dragon_ice_spikes":
        return {
            "type": "minecraft:block",
            "pools": [
                {
                    "rolls": 1,
                    "entries": [
                        {
                            "type": "minecraft:alternatives",
                            "children": [
                                {
                                    "type": "minecraft:item",
                                    "condition": {
                                        "type": "minecraft:any_of",
                                        "terms": ["minecraft:tool/can_silk_touch"],
                                    },
                                    "name": "iceandfire:dragon_ice_spikes",
                                }
                            ],
                        }
                    ],
                }
            ],
            "random_sequence": "iceandfire:blocks/dragon_ice_spikes",
        }
    with zipfile.ZipFile(jar) as archive:
        table = json.loads(archive.read(f"data/iceandfire/loot_table/blocks/{name}.json"))
    table = convert_conditions(table)
    table["random_sequence"] = f"iceandfire:blocks/{name}"
    return table


def json_bytes(value):
    return (json.dumps(value, indent=2) + "\n").encode()


def expected_files(jar):
    """Every file this carry owns, as path -> bytes."""
    files = {}
    raw = []
    for name in RAW:
        raw.extend(RAW[name])
        files.update(
            {
                f"assets/iceandfire/items/{name}.json": json_bytes(item_definition(name)),
                f"data/iceandfire/horizon/block/{name}.json": json_bytes(block_declaration(name)),
                f"data/iceandfire/loot_table/blocks/{name}.json": json_bytes(loot_table(jar, name)),
            }
        )
    files.update(jar_files(jar, raw))
    textures = set()
    for name in RAW:
        for path in RAW[name]:
            if "/models/block/" in path:
                textures.update(texture_refs(jar, path))
    files.update(jar_files(jar, sorted(textures)))
    return files


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--jar", type=Path, default=DEFAULT_JAR)
    parser.add_argument("--port", type=Path, default=DEFAULT_PORT)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    if not args.jar.is_file():
        print(f"missing jar: {args.jar}", file=sys.stderr)
        return 2
    files = expected_files(args.jar)
    drift = []
    for path, wanted in sorted(files.items()):
        target = args.port / path
        if args.check:
            if not target.is_file() or target.read_bytes() != wanted:
                drift.append(path)
            continue
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(wanted)
    if args.check:
        for path in drift:
            print(f"drift: {path}")
        print(f"{len(files) - len(drift)}/{len(files)} carried files match")
        return 1 if drift else 0
    print(f"carried {len(files)} files into {args.port}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
