# GPL-3.0; uses original Save Garage engine.
import json
import struct
from pathlib import Path
import money

MAX_FILE = 16 * 1024 * 1024
ALLOWED = {"cash", "bank", "savings"}

def checked(data):
    if not 36 <= len(data) <= MAX_FILE or data[:4] != b"JSAV":
        raise ValueError("A decrypted JSAV file is required")
    n = sum(struct.unpack_from("<II", data, 8))
    if not 1 <= n <= 4096 or 16 + 20*n > len(data):
        raise ValueError("Invalid JSAV section table")
    end = 16 + 20*n
    for i in range(n):
        _, _, _, offset, size = struct.unpack_from("<IIIII", data, 16 + 20*i)
        if offset < end or size > len(data) - offset:
            raise ValueError("Invalid JSAV section bounds")
        end = offset + size
    return data

def editable(data):
    return [x for x in money.scan(checked(data))["items"]
            if x.get("kind") in ALLOWED and x.get("src", "inv") == "inv"
            and type(x.get("value")) is int and type(x.get("max")) is int
            and 0 <= x["value"] <= 2147483647 and 0 <= x["max"] <= 2147483647]

def scan_file():
    return json.dumps(editable(Path("/input.jsav").read_bytes()))

def apply_bytes(data, changes):
    allowed = {(x["inv"], x["idx"]): x for x in editable(data)}
    safe = []
    seen = set()
    if not isinstance(changes, list):
        raise ValueError("Invalid changes")
    for ch in changes:
        key = (ch["inv"], ch["idx"])
        item = allowed.get(key)
        value = ch["newValue"]
        if not item or key in seen or type(value) is not int or not 0 <= value <= item["max"]:
            raise ValueError("Invalid amount or item")
        seen.add(key)
        if value != item["value"]:
            safe.append(dict(inv=key[0], idx=key[1], value=item["value"], newValue=value))
    if not safe:
        return data, []
    result, log = money.patch(data, safe)
    checked(result)
    updated = {(x["inv"], x["idx"]): x for x in editable(result)}
    # The original editor can shift row indexes; verify that output remains readable.
    if not updated:
        raise ValueError("Edited save failed verification")
    return result, log

def apply_file(changes_json):
    result, log = apply_bytes(Path("/input.jsav").read_bytes(), json.loads(changes_json))
    Path("/result.jsav").write_bytes(result)
    return json.dumps(log, ensure_ascii=False)

import importlib
import savedit
TOOLS = {"guns":"guns","items":"items","garage":"garage","outfits":"outfits","barber":"barber","tattoos":"tattoos","consumables":"consumables","world":"world","player":"player","levels":"levels","growth":"growth","fog":"fog","teleport":"teleport","radio":"radio","contacts":"phonecontacts","compendium":"compendium","discovery":"discovery","challenges":"challenges","gyms":"gyms","activities":"activities","checklist":"checklist","robberies":"robberies","fencing":"fencing","activities2":"activities2","hoops":"hoops","vehicles":"vehicles_compendium","missedEvents":"socialposts","storyFixes":"storyfixes","tasks":"tasks","gangs":"gangs","sidemissions":"sidemissions","hideoutWatches":"hideoutwatches","heistPrep":"heistprep","collectibles":"collectibles2"}
DIRECT = set("money ammo stats guns items removeItems gunGear removeClothing fixVariants consumables missingAmmo outfits outfitEditor equip storyHair barber tattoos nails fixInventory garage completion world raw".split())

def inspect_tool(name):
    b = checked(Path("/input.jsav").read_bytes())
    if name == "money":
        value = money.scan(b)
    elif name == "ammo":
        value = savedit.ammo(savedit.section(b, money.SEC_INV))
    elif name == "stats":
        value = savedit.stats_table(savedit.section(b, money.SEC_STAT))
    elif name in TOOLS:
        module = importlib.import_module(TOOLS[name])
        reader = getattr(module, "read", None)
        if not callable(reader):
            raise ValueError("Reader needs an iOS adapter: " + name)
        value = reader(b)
    else:
        raise ValueError("Unsupported reader")
    return json.dumps(value, ensure_ascii=False, default=str)

def apply_full_file(payload):
    edits = json.loads(payload)
    if not isinstance(edits, dict) or not edits or set(edits) - DIRECT:
        raise ValueError("Unsupported edit keys")
    if "completion" in edits and (not isinstance(edits["completion"], dict) or set(edits["completion"]) - set(savedit.COMPLETION_KEYS)):
        raise ValueError("Unsupported completion keys")
    b = checked(Path("/input.jsav").read_bytes())
    result, log = savedit.apply(b, edits)
    checked(result)
    if result == b:
        raise ValueError("No changes produced")
    Path("/result.jsav").write_bytes(result)
    return json.dumps(log, ensure_ascii=False, default=str)
