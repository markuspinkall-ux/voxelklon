"""Restore the compressed player-provided art before Godot imports it."""
from pathlib import Path
import hashlib, io, zipfile
root = Path(__file__).resolve().parents[1]
parts = sorted((root / "assets/new_assets_v1").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "758048175ac4b9f9d9986956375a14e27450ed549a2a69119c70d636d295cb9e", "Asset archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert sorted(archive.namelist()) == sorted(['models/tavern_counter.glb', 'models/tavern_chair.glb', 'models/tavern_table.glb', 'models/tavern_glasses.glb', 'models/tavern_torch.glb', 'models/pirate_woman.glb', 'models/goat.glb', 'models/komodo.glb', 'models/doberman.glb', 'textures/tavern_floor.webp'])
    for name in archive.namelist():
        target = root / name
        contents = archive.read(name)
        if not target.exists() or target.read_bytes() != contents:
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(contents)
parts = sorted((root / "assets/bar_decor_v1").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "e7b6a353cea401261bd2e4e60d15b9f56e33921a31bc1a11585a403f21b8c622", "Bar decor archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert sorted(archive.namelist()) == sorted(['models/tavern_side_table.glb', 'models/tavern_chandelier.glb', 'models/tavern_carpet.glb', 'models/tavern_cue.glb'])
    for name in archive.namelist():
        target = root / name
        contents = archive.read(name)
        if not target.exists() or target.read_bytes() != contents:
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(contents)
print("New assets restored.")

parts = sorted((root / "assets/cabin_stove_v1").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "392a03c300cf04047b5f45c09c2cbd13774fe193ed3a52547604496e20f0141b", "Cabin stove archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert archive.namelist() == ["models/cabin_stove.glb"]
    target = root / "models/cabin_stove.glb"
    contents = archive.read("models/cabin_stove.glb")
    if not target.exists() or target.read_bytes() != contents:
        target.write_bytes(contents)

parts = sorted((root / "assets/night_skeleton_v1").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "183f81fbef1d0a3e1c58e8fe610719164bb2aeda47c5d8a3f5544c4c886e7458", "Night skeleton archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert archive.namelist() == ["models/skeleton_animated.glb"]
    target = root / "models/skeleton_animated.glb"
    contents = archive.read("models/skeleton_animated.glb")
    if not target.exists() or target.read_bytes() != contents:
        target.write_bytes(contents)

parts = sorted((root / "assets/salt_giant_v1").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "63a35302bb1739a76bbc683626753fec6865568431c31671fdb8eff55c9a722c", "Salt giant archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert archive.namelist() == ["models/salt_giant.glb"]
    target = root / "models/salt_giant.glb"
    contents = archive.read("models/salt_giant.glb")
    if not target.exists() or target.read_bytes() != contents:
        target.write_bytes(contents)

parts = sorted((root / "assets/backpack_v1").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "d62bfaf467d1f647235f2200f977f3f75506398a316e76f5fc7131d1e4175590", "Asset archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert archive.namelist() == ["models/leather_backpack.glb"]
    target = root / "models/leather_backpack.glb"
    contents = archive.read("models/leather_backpack.glb")
    if not target.exists() or target.read_bytes() != contents:
        target.write_bytes(contents)

parts = sorted((root / "assets/ruin_v1").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "f2ef0e96ec4097b0bc5ba2ab8f5822eb20b2db9d32c345483b4205aab4895a9a", "Asset archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert archive.namelist() == ["models/abandoned_house.glb"]
    target = root / "models/abandoned_house.glb"
    contents = archive.read("models/abandoned_house.glb")
    if not target.exists() or target.read_bytes() != contents:
        target.write_bytes(contents)

parts = sorted((root / "assets/crystal_sword_v1").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "7bb950439ddad539b99a7c97b63a4ed33842121cce1ada525daf9c81bb987c28", "Crystal sword archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert archive.namelist() == ["models/crystal_sword.glb"]
    target = root / "models/crystal_sword.glb"
    contents = archive.read("models/crystal_sword.glb")
    if not target.exists() or target.read_bytes() != contents:
        target.write_bytes(contents)

parts = sorted((root / "assets/spike_trap_v1").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "6c5912a3941f4b300ab0727b69ee63affa93403886692011af46a5ed25312ad0", "Spike trap archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert archive.namelist() == ["models/spike_trap.glb"]
    target = root / "models/spike_trap.glb"
    contents = archive.read("models/spike_trap.glb")
    if not target.exists() or target.read_bytes() != contents:
        target.write_bytes(contents)

parts = sorted((root / "assets/crab_pot_v1").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "c6412e22e4a030e4dd048999e8629f28d67c6d3417a42cf053fdadc340d79e75", "Crab pot archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert archive.namelist() == ["models/crab_pot.glb"]
    target = root / "models/crab_pot.glb"
    contents = archive.read("models/crab_pot.glb")
    if not target.exists() or target.read_bytes() != contents:
        target.write_bytes(contents)

parts = sorted((root / "assets/komodo_v2").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "089b20316cde861d935bb6d77cbf415f6c63efc1974b679bc6d6cbe9de03e6ad", "Komodo animation archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert archive.namelist() == ["models/komodo_v2.glb"]
    target = root / "models/komodo_v2.glb"
    contents = archive.read("models/komodo_v2.glb")
    if not target.exists() or target.read_bytes() != contents:
        target.write_bytes(contents)

parts = sorted((root / "assets/megalodon_v1").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "28ba500ad0815fef7a326e779c76e1a250ef17f0ee16ab0f1b24a7c53b698649", "Megalodon archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert archive.namelist() == ["models/megalodon.glb"]
    target = root / "models/megalodon.glb"
    contents = archive.read("models/megalodon.glb")
    if not target.exists() or target.read_bytes() != contents:
        target.write_bytes(contents)

parts = sorted((root / "assets/ship_pinnace_v1").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "92673a73741744dd1f4120f68f0c458bbacf2d9b971a5fbf6a1c1690a5d516ed", "Ship pinnace asset archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert archive.namelist() == ["models/ship_pinnace.glb"]
    target = root / "models/ship_pinnace.glb"
    contents = archive.read("models/ship_pinnace.glb")
    if not target.exists() or target.read_bytes() != contents:
        target.write_bytes(contents)

parts = sorted((root / "assets/ship_voc_v1").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "3f3b08a7dcd2a9c3cb53a765d0a98a157ddea13d00522d7fc47a8389e3f5a4b4", "Ship voc asset archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert archive.namelist() == ["models/ship_voc.glb"]
    target = root / "models/ship_voc.glb"
    contents = archive.read("models/ship_voc.glb")
    if not target.exists() or target.read_bytes() != contents:
        target.write_bytes(contents)

parts = sorted((root / "assets/test_houses_v1").glob("part-*"))
data = b"".join(p.read_bytes() for p in parts)
assert hashlib.sha256(data).hexdigest() == "1aa56caed9668536c8f2d49ceb3785918581f36d71ffd74a193eab937feb9a4c", "Test house archive damaged or incomplete"
with zipfile.ZipFile(io.BytesIO(data)) as archive:
    assert archive.namelist() == ['models/test_house_house.glb', 'models/test_house_round.glb', 'models/test_house_shelter.glb']
    for path in archive.namelist():
        target = root / path
        contents = archive.read(path)
        if not target.exists() or target.read_bytes() != contents:
            target.write_bytes(contents)
