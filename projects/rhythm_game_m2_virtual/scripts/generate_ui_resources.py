"""640x480 layout placeholders, not final art. Requires Pillow; never writes a TF card.

Layout coordinates are read from the production compositor, not duplicated here.
Run from any directory: python generate_ui_resources.py [--output DIRECTORY]
"""
import argparse
import re
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

PROJECT = Path(__file__).resolve().parents[1]
RTL = PROJECT / "src/hdl/m2v_ui_compositor.v"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=PROJECT / "assets/ui")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    source = RTL.read_text(encoding="utf-8")
    block = source.split("localparam integer SCREEN_W=", 1)[1].split(";", 1)[0]
    layout = dict((k, int(v)) for k, v in re.findall(r"(\w+)\s*=\s*(\d+)", "SCREEN_W=" + block))
    font_path = Path("C:/Windows/Fonts/msyh.ttc")
    if not font_path.exists():
        raise SystemExit("Chinese reference labels require Microsoft YaHei (msyh.ttc).")
    font = ImageFont.truetype(str(font_path), 22)
    small = ImageFont.truetype(str(font_path), 14)
    common = Image.new("RGB", (layout["SCREEN_W"], layout["SCREEN_H"]), "#091120")
    draw = ImageDraw.Draw(common)
    # Low-contrast edge decoration; all dynamic text/notes sit on dark surfaces.
    for x in range(-480, 640, 80):
        draw.line((x, 480, x + 480, 0), fill="#101b2e", width=1)
    draw.line((16, 48, 16, 424), fill="#294763", width=2)
    draw.line((624, 16, 624, 40), fill="#6ef5ff", width=2)
    draw.text((508, 440), "四键节奏", font=small, fill="#7e91b5")
    draw.text((508, 460), "HX4S20C", font=small, fill="#7e91b5")
    common.save(args.output / "ui_common_bg.bmp")

    def box(image, prefix, color="#7e91b5"):
        d = ImageDraw.Draw(image)
        bounds = tuple(layout[prefix + suffix] for suffix in ("_X0", "_Y0", "_X1", "_Y1"))
        d.rectangle((bounds[0], bounds[1], bounds[2] - 1, bounds[3] - 1), fill="#101a2d", outline=color, width=2)

    refs = []
    for page, title in (("title", "四键节奏"), ("select", "选择曲目"), ("play", "四键练习"), ("result", "本局结算")):
        image = common.copy()
        d = ImageDraw.Draw(image)
        d.text((layout["HEADER_X"], layout["HEADER_Y"]), title, font=font, fill="#e8faff")
        if page == "title":
            box(image, "TITLE")
            box(image, "TITLE_START", "#6ef5ff")
            d.text((layout["TITLE_NAME_X"], layout["TITLE_NAME_Y"]), title, font=font, fill="#e8faff")
            d.text((layout["TITLE_START_X"], layout["TITLE_START_Y"]), "KEY2 开始", font=small, fill="#6ef5ff")
        elif page == "select":
            for which, text in (("A", "曲目 A"), ("B", "曲目 B")):
                x0, x1 = layout[f"SONG_{which}_X0"], layout[f"SONG_{which}_X1"]
                d.rectangle((x0, layout["SONG_Y0"], x1 - 1, layout["SONG_Y1"] - 1), fill="#101a2d", outline="#7e91b5", width=2)
                d.text((layout[f"SONG_{which}_TEXT_X"], layout["SONG_TEXT_Y"]), text, font=font, fill="#e8faff")
                d.text((x0 + 20, layout["SONG_CURSOR_Y"] + 40), "保留选中箭头区域", font=small, fill="#7e91b5")
            d.text((layout["MENU_HINT_X"], layout["MENU_HINT_Y"]), "KEY2 开始    KEY4 切换", font=small, fill="#e8faff")
        elif page == "play":
            box(image, "PLAY")
            box(image, "HUD")
            d.text((layout["PLAY_X0"] + 24, layout["PLAY_Y0"] + 32), "音符 / 轨道安全区", font=font, fill="#7e91b5")
            d.text((layout["HUD_X0"] + 6, 208), "动态 HUD", font=small, fill="#7e91b5")
        else:
            box(image, "RESULT")
            for key, text in (("P", "PERFECT"), ("G", "GOOD"), ("M", "MISS"), ("MAX", "最大连击")):
                y = layout[f"RESULT_{key}_Y"]
                d.text((layout["RESULT_LABEL_X"], y), text, font=small, fill="#e8faff")
                d.rectangle((layout["RESULT_NUMBER_X"], y, layout["RESULT_NUMBER_X"] + 95, y + 31), outline="#294763")
            d.text((layout["RESULT_HINT_X"], layout["RESULT_HINT_Y"]), "KEY2 再玩一次", font=small, fill="#e8faff")
        image.save(args.output / f"ui_{page}_bg.bmp")
        refs.append(image)
    sheet = Image.new("RGB", (1280, 960))
    for n, image in enumerate(refs):
        sheet.paste(image, ((n % 2) * 640, (n // 2) * 480))
    sheet.save(args.output / "layout_reference.png")
    # Optional mask references derived from the actual RTL glyph constants.
    # These PNGs are not runtime SD sprites; the compositor uses the same bits
    # as synthesis constants. White = foreground, black = transparent.
    glyphs = {int(a): int(b, 16) for a, b in re.findall(r"8'd(\d+): glyph_bits=64'h([0-9a-f]+)", source)}
    fixed = args.output / "fixed"
    fixed.mkdir(exist_ok=True)
    for name, word, scale in (("perfect", "PERFECT", 2), ("good", "GOOD", 2),
                              ("miss", "MISS", 2), ("result", "RESULT", 4),
                              ("pause", "PAUSE", 4), ("combo", "COMBO", 2),
                              ("digits_0_9", "0123456789", 4), ("cursor", ">", 4)):
        mask = Image.new("L", (len(word) * 8, 8))
        for n, char in enumerate(word):
            bits = glyphs.get(ord(char), 0)
            for y in range(8):
                for x in range(8):
                    if bits & (1 << (63 - y * 8 - x)):
                        mask.putpixel((n * 8 + x, y), 255)
        mask.resize((mask.width * scale, mask.height * scale), Image.Resampling.NEAREST).save(fixed / (name + ".png"))
    # Confirm the strict format accepted by prepare_board_bmp_image.ps1.
    for file in args.output.glob("ui_*_bg.bmp"):
        data = file.read_bytes()
        assert data[:2] == b"BM" and len(data) == 921654
        assert int.from_bytes(data[10:14], "little") == 54
        assert int.from_bytes(data[22:26], "little", signed=True) == 480
        assert int.from_bytes(data[28:30], "little") == 24
        assert int.from_bytes(data[30:34], "little") == 0
    print(f"Validated RGB888 bottom-up placeholders: {args.output}")


if __name__ == "__main__":
    main()
