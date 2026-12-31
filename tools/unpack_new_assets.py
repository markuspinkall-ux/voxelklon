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
print("New assets restored.")
