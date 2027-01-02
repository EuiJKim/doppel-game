# whale.luau 가 적은 떠오르는 글과 화면 단추의 자리를 그림에 얹는다(글꼴은 실제와 다르다).
#   python docs/preview/src/marks.py <장면.json> <그림.jpg> <결과.jpg>
import json, os, sys
from PIL import Image, ImageDraw, ImageFont

data, image = json.load(open(sys.argv[1])), Image.open(sys.argv[2]).convert("RGB")
k = image.height / data["high"]
fonts = ("/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc", "/usr/share/fonts/truetype/nanum/NanumGothicBold.ttf", "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc")
path = next((p for p in fonts if os.path.exists(p)), None)
font = lambda size: ImageFont.truetype(path, max(8, int(size))) if path else ImageFont.load_default(size)
over = Image.new("RGBA", image.size, (0, 0, 0, 0))
draw = ImageDraw.Draw(over)
for x, y, w, h, words in data["boxes"]:
    draw.rectangle((x * k, y * k, (x + w) * k, (y + h) * k), outline=(255, 255, 255, 120))
    draw.text((x * k + 2, y * k), words[:24], font=font(min(11, h * 0.7) * k), fill=(255, 255, 255, 190))
for m in data["marks"]:
    f = font(m["size"] * k)
    wide = draw.textlength(m["text"], font=f)
    fade = int(255 * (1 - m["clear"]))
    x, y = image.width / 2 + m["x"] * k - wide / 2, image.height / 2 + m["y"] * k - m["size"] * k * 0.6
    draw.text((x, y), m["text"], font=f, fill=(*(int(v * 255) for v in m["c"]), fade), stroke_width=max(1, int(2 * k)), stroke_fill=(0, 0, 0, fade))
Image.alpha_composite(image.convert("RGBA"), over).convert("RGB").save(sys.argv[3], quality=88)
