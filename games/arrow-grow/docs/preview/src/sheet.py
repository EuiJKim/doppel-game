# 그림 여러 장을 한 장으로 모으고 이름을 적는다.
#   python docs/preview/src/sheet.py <결과.jpg> <칸 수> <그림.jpg>=<이름> ...
import os, sys
from PIL import Image, ImageDraw, ImageFont

out, columns = sys.argv[1], int(sys.argv[2])
items = [a.split("=", 1) for a in sys.argv[3:]]
images = [Image.open(path) for path, _ in items]
w, h = images[0].size
sheet = Image.new("RGB", (w * columns, h * ((len(items) + columns - 1) // columns)), (20, 24, 34))
draw = ImageDraw.Draw(sheet)
fonts = ("/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc", "/usr/share/fonts/truetype/nanum/NanumGothicBold.ttf", "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc")
font = next((ImageFont.truetype(p, w // 26) for p in fonts if os.path.exists(p)), ImageFont.load_default(w // 26))
for n, image in enumerate(images):
    x, y = n % columns * w, n // columns * h
    sheet.paste(image, (x, y))
    draw.text((x + 14, y + h - w // 16), items[n][1], font=font, fill=(255, 255, 255), stroke_width=3, stroke_fill=(20, 24, 34))
quality = 88
while True:
    sheet.save(out, quality=quality, optimize=True)
    if os.path.getsize(out) < 290_000 or quality < 50:
        break
    quality -= 5
print(out, os.path.getsize(out) // 1024, "KB")
