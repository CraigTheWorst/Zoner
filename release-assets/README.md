# Zoner listing artwork

`zoner-curseforge-avatar.png` is a 512×512 RGBA PNG with transparent padding, made from `assets-src/zoner-icon-master.png`. It is the project avatar for add-on listing sites, not a game screenshot, and is not part of the install ZIP. The artwork's origin is described in [PROVENANCE.md](../docs/PROVENANCE.md#artwork).

To rebuild it from the repository root (needs Pillow):

```sh
python3 - <<'PY'
from PIL import Image
im = Image.open("assets-src/zoner-icon-master.png").convert("RGBA")
im = im.crop(im.getbbox())
im.thumbnail((480, 480), Image.LANCZOS)
out = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
out.paste(im, ((512 - im.width) // 2, (512 - im.height) // 2), im)
out.save("release-assets/zoner-curseforge-avatar.png")
PY
```
