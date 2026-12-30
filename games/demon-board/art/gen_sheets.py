"""스프라이트 시트를 뽑는다(API 호출). 캐시가 있어 같은 주문은 다시 호출하지 않는다.

실행: asset-studio/.venv/bin/python games/demon-board/art/gen_sheets.py [시트이름 ...]
결과: art/out/sheets/<이름>.png (+ .json 매니페스트), 확인용 art/out/sheets/<이름>_view.jpg
"""
import io, json, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "asset-studio", "image"))
import imagegen as ig
from PIL import Image

spec = json.load(open(os.path.join(HERE, "sheets.json"), encoding="utf-8"))
kit = ig.load_kit(os.path.join(HERE, "kits", "demon-kit.json"))
want = sys.argv[1:] or list(spec["sheets"])
out = os.path.join(HERE, "out", "sheets")
os.makedirs(out, exist_ok=True)
c = ig.ImageClient(max_concurrency=8, max_calls=12)


def job(name):
    s = spec["sheets"][name]
    prompt = s["prompt"] if s.get("no_suffix") else s["prompt"] + "\n" + s.get("suffix", spec["common_suffix"])
    r = ig.styled(c, prompt, None, kit, model=s["model"], quality=s["quality"], size=s["size"], output_format="png",
                  background=None if s.get("opaque") else "transparent", variant=s.get("variant"))
    r.save(os.path.join(out, name))
    im = Image.open(io.BytesIO(r.images[0])).convert("RGBA")
    bg = Image.new("RGBA", im.size, (90, 90, 100, 255))
    bg.alpha_composite(im)
    bg.convert("RGB").resize((im.width * 3 // 4, im.height * 3 // 4)).save(os.path.join(out, name + "_view.jpg"), quality=85)
    return name


for n, r in zip(want, c.run_many([lambda n=n: job(n) for n in want])):
    print(n, "->", r)
print("새 호출", c.calls_done)
