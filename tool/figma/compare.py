# Side by side: the app's picture of a screen (build/figma/<size>/ref/, taken with its dump) and the Figma frame's,
# with how far apart they are. python3 tool/figma/compare.py <ref.png> <figma.png> <out.png>
import sys
from PIL import Image, ImageChops, ImageStat

ref, fig, out = sys.argv[1:4]
a = Image.open(ref).convert('RGB')
b = Image.open(fig).convert('RGB').resize(a.size, Image.LANCZOS)
w, h = a.size
diff = ImageChops.difference(a, b)
score = sum(ImageStat.Stat(diff).mean) / 3
canvas = Image.new('RGB', (w * 3 + 20, h), (255, 0, 0))
canvas.paste(a, (0, 0))
canvas.paste(b, (w + 10, 0))
canvas.paste(diff.point(lambda v: min(255, v * 4)), (2 * w + 20, 0))
canvas.thumbnail((1800, 1800))
canvas.save(out)
print(f'{score:.2f}')
