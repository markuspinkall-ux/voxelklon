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
