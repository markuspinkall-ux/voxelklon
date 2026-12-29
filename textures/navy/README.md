# Royal Navy PBR materials

Four CC0 photographic textures by [Poly Haven](https://polyhaven.com/license):

- [Rustic Stone Wall](https://polyhaven.com/a/rustic_stone_wall)
- [Roof Tiles](https://polyhaven.com/a/roof_tiles)
- [Roof Slates 03](https://polyhaven.com/a/roof_slates_03)
- [Weathered Planks](https://polyhaven.com/a/weathered_planks)

Color images are 4096×4096; GL normal and roughness images are 2048×2048. The build obtains them with `python3 tools/fetch_navy_textures.py` before importing the project. SHA-256 and exact sizes are checked. Godot loads them from `res://textures/navy/`; no download occurs at runtime. The architecture kit still falls back to solid colors if someone develops locally without first running the downloader.

This is the material pipeline for the Navy architecture kit, not activation of the two new islands yet.
