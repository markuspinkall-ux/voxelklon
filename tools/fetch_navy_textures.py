#!/usr/bin/env python3
"""Fetch the original CC0 Poly Haven PBR maps for the Navy buildings.
Color maps: 4096x4096; normal and roughness: 2048x2048 to limit VRAM.
Source/license: https://polyhaven.com/license
Assets: rustic_stone_wall, roof_tiles, roof_slates_03, weathered_planks.
Pinned URLs, sizes and SHA-256 digests; downloads occur at build time only.
"""
import concurrent.futures
import hashlib
import pathlib
import time
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[1]
DEST = ROOT / "textures" / "navy"
MAPS = [
    ('stone_albedo.jpg', 'https://dl.polyhaven.org/file/ph-assets/Textures/jpg/4k/rustic_stone_wall/rustic_stone_wall_diff_4k.jpg', 13527604, '3ac24e4e331d8e48dbc300663b5a7574ea31014e5d0a31d95abd5c0e37a5849c'),
    ('stone_normal.jpg', 'https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/rustic_stone_wall/rustic_stone_wall_nor_gl_2k.jpg', 4739942, '9367541088efd9e60752f9de400a719fa811bb7bb6334e6be2df3e9af7534847'),
    ('stone_roughness.jpg', 'https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/rustic_stone_wall/rustic_stone_wall_rough_2k.jpg', 2649266, '517a3d1bc589313b849e8ddf46c0256f17edde11f81d553bbd46f8bbd345b3c7'),
    ('roof_albedo.jpg', 'https://dl.polyhaven.org/file/ph-assets/Textures/jpg/4k/roof_tiles/roof_tiles_diff_4k.jpg', 17378837, 'accad55fa8473f7ae9a7b49101d1c077824a4e428e9a553398599efd43755945'),
    ('roof_normal.jpg', 'https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/roof_tiles/roof_tiles_nor_gl_2k.jpg', 3695438, '35e06336354d047ec422f499a68ecd9e0d0fe0acb24453fb76eccd3006c72bcf'),
    ('roof_roughness.jpg', 'https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/roof_tiles/roof_tiles_rough_2k.jpg', 3739177, '6c29fd6569769b00572d1439ed29a6c61074195cb145958bcc28c206efa7dacb'),
    ('wood_albedo.jpg', 'https://dl.polyhaven.org/file/ph-assets/Textures/jpg/4k/weathered_planks/weathered_planks_diff_4k.jpg', 9162106, 'e270daa7ac5aed9d8c0f55e1bdccb219405ec581d4fabce9eda8785acf5df484'),
    ('wood_normal.jpg', 'https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/weathered_planks/weathered_planks_nor_gl_2k.jpg', 3184832, 'd851c42bb0dbcf21012e9ca1ac308b04bc9071a4e87118ccd79eec762fd030dc'),
    ('wood_roughness.jpg', 'https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/weathered_planks/weathered_planks_rough_2k.jpg', 989704, '964c154545e1ac4e1cb4b2ba60960a1effa2c56c31a2c300bf78fcc499b17c52'),
    ('slate_albedo.jpg', 'https://dl.polyhaven.org/file/ph-assets/Textures/jpg/4k/roof_slates_03/roof_slates_03_diff_4k.jpg', 5877117, '40f364964ab6ca99c45a8080f0458354d4977433fb72d0c08404951a492ae298'),
    ('slate_normal.jpg', 'https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/roof_slates_03/roof_slates_03_nor_gl_2k.jpg', 2741713, 'f797ad9756e6584736831cf07f79872440a6a4811c80f9bcedd3b20b05c7596d'),
    ('slate_roughness.jpg', 'https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/roof_slates_03/roof_slates_03_rough_2k.jpg', 49508, 'bd583b73aa9c496f0d8012c2d6acaa704d6acce912d7de1d5af723bbeffa9942'),
]

def verified(path, size, digest):
    if not path.is_file() or path.stat().st_size != size:
        return False
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest() == digest

def fetch(item):
    filename, url, size, digest = item
    target = DEST / filename
    if verified(target, size, digest):
        return filename + " (verified, cached)"
    temp = target.with_suffix(".part")
    for attempt in range(3):
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "Hijacked Ship asset build"})
            with urllib.request.urlopen(request, timeout=120) as source, temp.open("wb") as out:
                while True:
                    data = source.read(1024 * 1024)
                    if not data:
                        break
                    out.write(data)
                    if out.tell() > size:
                        raise ValueError(f"{filename}: download exceeds expected size")
            if not verified(temp, size, digest):
                raise ValueError(f"{filename}: checksum or size mismatch")
            temp.replace(target)
            return filename + " (downloaded, verified)"
        except Exception:
            temp.unlink(missing_ok=True)
            if attempt == 2:
                raise
            time.sleep(2 ** attempt)

if __name__ == "__main__":
    DEST.mkdir(parents=True, exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        for line in pool.map(fetch, MAPS):
            print(line, flush=True)
