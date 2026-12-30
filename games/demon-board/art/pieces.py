"""마왕의 판의 3D 조각: 왕좌의 방과 3D 마왕의 몸 조각. 모두 로블록스 기본 파트(상자·쐐기·원기둥)의 조합이다.

실행 (저장소 뿌리에서):
    PYTHONPATH=asset-studio asset-studio/.venv/bin/python games/demon-board/art/pieces.py

만드는 것:
    games/demon-board/src/shared/Pieces/<이름>.luau   partkit 자료 (조각마다 하나)
    games/demon-board/art/pieces.json                  목록 [{name, size, parts, solid, ...}]

약속:
    왕좌의 방 조각의 원점은 바닥 가운데(y=0 이 바닥), +Y 가 위. 앞면은 -Z (마왕 골격 biped-creature 가 -Z 를 본다).
    마왕 몸 조각(Demon*)의 원점은 그 조각이 붙는 관절이다. 쉬는 자세에서 축은 골격과 같다(앞이 -Z).
    딛는 조각에서는 이름이 "Solid" 로 시작하는 파트만 canCollide=true. 그 밖은 모두 false.
    불빛 파트의 이름은 "Glow". 마왕의 눈은 "Eye", 입 안은 "Mouth" (게임이 Neon 으로 바꾸거나 빛을 달 때 이 이름으로 찾는다).
    재질은 모두 SmoothPlastic. CornerWedge 는 쓰지 않는다(엔진에서 방향을 확인하지 못한 도형이다).
색은 그림체 키트(art/kits/demon-kit.json)의 팔레트에서만 고른다. 2D 초상과 같은 색이다.
"""

from __future__ import annotations

import json
import os
import sys

import numpy as np

from mesh import export
from mesh.parts import Kit

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.dirname(HERE)
PIECES_DIR = os.path.join(GAME, "src", "shared", "Pieces")

_KIT = json.load(open(os.path.join(HERE, "kits", "demon-kit.json"), encoding="utf-8"))
COL = {p[0]: tuple(p[1:4]) for p in _KIT["palette"]}
INK, VIO_D, VIO, LAV = COL["ink"], COL["violet_deep"], COL["violet"], COL["lavender"]
NAVY, SLATE = COL["navy"], COL["slate"]
CRIM_D, CRIM, EMBER, GOLD, GOLD_P = COL["crimson_dark"], COL["crimson"], COL["ember"], COL["gold"], COL["gold_pale"]
TEAL_D, TEAL, MINT, CREAM, PARCH = COL["teal_dark"], COL["teal"], COL["mint"], COL["cream"], COL["parchment"]
STONE_D, STONE, WOOD_D, WOOD = COL["stone_dark"], COL["stone"], COL["wood_dark"], COL["wood"]

SP = "SmoothPlastic"


class B:
    """Kit 위의 짧은 그리기 도구. 모든 파트는 SmoothPlastic, 이름이 Solid 로 시작할 때만 충돌한다."""

    def __init__(self, name):
        self.k = Kit(name)

    def box(self, size, pos, c, name=None, rot=(0, 0, 0)):
        self.k.block(size, pos, rot, color=c, material=SP, name=name, collide=bool(name and name.startswith("Solid")))
        return self

    def wedge(self, size, pos, c, rot=(0, 0, 0), name=None):
        self.k.wedge(size, pos, rot, color=c, material=SP, name=name, collide=False)
        return self

    def cyl(self, length, dia, pos, c, axis="y", name=None, rot=(0, 0, 0)):
        self.k.cylinder(length, dia, pos, axis, rot, color=c, material=SP, name=name, collide=False)
        return self

    def tri(self, a, b, c_, t, c, name=None):
        """세 점(3차원)을 잇는 삼각형 판. 두께 t."""
        self.k.tri(a, b, c_, t, color=c, material=SP, name=name, collide=False)
        return self

    def spike(self, x, y, z, w, h, t, c, lean=0.0):
        """xy 평면에 선 뾰족한 삼각형(밑변 w, 높이 h, 두께 t). lean: 꼭대기를 x 로 미는 거리."""
        return self.tri((x - w / 2, y, z), (x + w / 2, y, z), (x + lean, y + h, z), t, c)

    def spike_z(self, x, y, z, w, h, t, c, lean=0.0):
        """zy 평면에 선 뾰족한 삼각형."""
        return self.tri((x, y, z - w / 2), (x, y, z + w / 2), (x, y + h, z + lean), t, c)


# ------------------------------------------------------------------ 왕좌의 방


def throne_room_floor(b: B):
    """80×1×60. 어두운 돌바닥, 가운데로 진홍 융단, 금 테두리."""
    b.box((80, 1, 60), (0, 0.5, 0), VIO_D, "SolidFloor")
    # 돌판 무늬: 조금 밝은 판을 바둑판처럼 얹는다(0.04 올려 면이 겹치지 않게)
    n = 0
    for ix in range(-4, 4):
        for iz in range(-3, 3):
            if (ix + iz) % 2 == 0 and not (-1 <= ix <= 0):
                n += 1
                b.box((9.6, 0.08, 9.6), (ix * 10 + 5, 1.04 + 0.002 * (n % 3), iz * 10 + 5), VIO)
    b.box((14, 0.1, 59.9), (0, 1.05, 0), CRIM_D, "Carpet")
    b.box((11, 0.1, 59.6), (0, 1.12, 0), CRIM)
    for s in (-1, 1):
        b.box((0.8, 0.14, 59.8), (s * 6.4, 1.1, 0), GOLD)
        b.box((1.2, 0.5, 59.96), (s * 39.4, 1.25, 0), STONE_D)
    b.box((77.6, 0.46, 1.2), (0, 1.24, 29.38), STONE_D)


def throne_pillar(b: B):
    """6×30×6. 돌기둥. 금 띠와 진홍 눈 무늬."""
    b.box((6, 1.5, 6), (0, 0.75, 0), STONE_D)
    b.box((5, 1.2, 5), (0, 2.1, 0), STONE)
    b.cyl(23.2, 3.8, (0, 14.3, 0), VIO, "y")
    for y in (5.0, 23.6):
        b.cyl(0.8, 4.4, (0, y, 0), GOLD, "y")
    b.cyl(0.5, 4.2, (0, 14.3, 0), CRIM_D, "y")
    b.box((5, 1.2, 5), (0, 26.5, 0), STONE)
    b.box((6, 1.5, 6), (0, 27.85, 0), STONE_D)
    for s in (-1, 1):  # 꼭대기의 작은 뿔 장식
        b.spike(s * 1.8, 28.6, 0, 1.4, 1.4, 1.4, GOLD, lean=s * 0.5)
    b.box((1.6, 1.0, 1.6), (0, 29.1, 0), CRIM_D)
    b.spike(0, 29.6, 0, 1.0, 0.4, 1.0, GOLD)


def throne(b: B):
    """16×22×12. 마왕의 왕좌. 등받이 위에 금 뿔 한 쌍(마왕의 뿔과 같은 모양)."""
    b.box((16, 1.4, 12), (0, 0.7, 0), STONE_D)  # 단
    b.box((13, 1.2, 10), (0, 2.0, 0.6), STONE)
    b.box((9, 3.0, 7.5), (0, 4.1, 1.2), VIO)  # 앉는 자리
    b.box((8, 0.5, 6.6), (0, 5.85, 0.7), CRIM)  # 방석
    b.box((10, 13.0, 2.0), (0, 11.1, 4.8), VIO_D)  # 등받이
    b.box((7.6, 10.6, 0.3), (0, 11.5, 3.7), CRIM_D)
    b.box((6.2, 0.6, 0.2), (0, 16.2, 3.5), GOLD)
    for s in (-1, 1):
        b.box((2.2, 4.2, 8.0), (s * 5.6, 4.7, 1.0), VIO_D)  # 팔걸이
        b.box((2.6, 0.7, 8.4), (s * 5.6, 7.15, 1.0), GOLD)
        b.box((1.6, 1.6, 1.6), (s * 5.6, 8.3, -2.6), CRIM_D)
        b.box((0.8, 0.5, 0.2), (s * 5.6, 8.4, -3.5), GOLD_P, "Glow")
        b.box((1.6, 14.9, 1.6), (s * 5.8, 10.15, 5.0), STONE_D)  # 등받이 옆 기둥
        b.spike(s * 5.8, 17.6, 5.0, 1.6, 2.4, 1.6, GOLD)
        # 뿔: 바깥으로 벌어졌다가 안으로 굽는다
        b.box((1.4, 2.6, 1.4), (s * 3.9, 18.4, 4.8), GOLD, rot=(0, 0, -s * 38))
        b.box((1.15, 2.2, 1.15), (s * 4.95, 20.1, 4.8), GOLD, rot=(0, 0, -s * 4))
        b.tri((s * 4.45, 21.0, 4.8), (s * 5.5, 21.0, 4.8), (s * 3.9, 22.0, 4.8), 1.0, GOLD_P)
    for i, (x, h) in enumerate(((-3.2, 1.6), (-1.6, 2.4), (0, 3.4), (1.6, 2.4), (3.2, 1.6))):  # 등받이 꼭대기의 왕관 모양
        b.spike(x, 17.6, 4.8, 1.6, h, 1.9 - 0.02 * i, VIO_D if i % 2 else CRIM_D)
    b.box((1.4, 1.4, 0.3), (0, 14.2, 3.45), GOLD)  # 등받이의 눈 무늬
    b.box((0.5, 0.9, 0.12), (0, 14.2, 3.26), CRIM, "Glow")


def brazier(b: B):
    """4×8×4. 화로. 불빛 파트 이름은 Glow."""
    b.box((3.2, 0.5, 3.2), (0, 0.25, 0), INK)
    b.cyl(4.4, 0.9, (0, 2.7, 0), STONE_D, "y")
    b.cyl(0.4, 1.6, (0, 2.6, 0), GOLD, "y")
    b.box((3.0, 0.7, 3.0), (0, 5.2, 0), STONE_D)
    b.box((4.0, 1.0, 4.0), (0, 6.0, 0), INK)
    b.box((3.4, 0.5, 3.4), (0, 6.35, 0), EMBER, "Glow")
    b.spike(0, 6.6, 0, 2.0, 1.4, 2.0, GOLD)
    b.spike(-0.9, 6.6, 0.5, 1.2, 0.9, 0.9, EMBER, lean=-0.2)
    b.spike(0.9, 6.6, -0.5, 1.2, 1.0, 0.9, EMBER, lean=0.2)


def banner(b: B):
    """6×18×~1. 벽에 거는 깃발. 진홍 천에 금 뿔 문장. 원점은 바닥 가운데(천의 꼬리 끝이 y=0)."""
    b.box((6.0, 0.6, 0.6), (0, 17.7, 0), GOLD)
    for s in (-1, 1):
        b.box((0.9, 0.9, 0.8), (s * 2.53, 17.5, 0.0), GOLD_P)
    b.box((5.0, 13.4, 0.3), (0, 10.7, 0), CRIM)
    b.box((5.2, 1.0, 0.34), (0, 16.95, 0), CRIM_D)
    for s in (-1, 1):  # 갈라진 꼬리
        b.tri((s * 2.5, 4.0, 0), (0, 4.0, 0), (s * 2.5, 0.0, 0), 0.3, CRIM)
        b.box((0.5, 13.3, 0.38), (s * 2.3, 10.72, 0), CRIM_D)
        # 문장: 뿔 한 쌍
        b.box((0.7, 1.6, 0.2), (s * 1.0, 11.6, -0.2), GOLD, rot=(0, 0, -s * 35))
        b.tri((s * 1.15, 12.2, -0.2), (s * 1.8, 12.2, -0.2), (s * 0.9, 13.5, -0.2), 0.18, GOLD)
    b.box((1.6, 1.4, 0.22), (0, 10.2, -0.2), GOLD)  # 문장: 얼굴
    b.tri((-0.8, 9.5, -0.2), (0.8, 9.5, -0.2), (0, 8.5, -0.2), 0.16, GOLD)
    for s in (-1, 1):
        b.box((0.4, 0.25, 0.1), (s * 0.4, 10.4, -0.33), CRIM_D)


def balcony(b: B):
    """40×2×14 (난간까지 높이 5.4). 사람이 서는 발코니. 우리 쪽 색(청록·크림). 난간은 -Z(판 쪽)와 양옆."""
    b.box((40, 2, 14), (0, 1, 0), STONE, "SolidDeck")
    b.box((36, 0.1, 10), (0, 2.05, 0.6), TEAL_D)  # 융단
    b.box((33, 0.1, 7.6), (0, 2.12, 0.6), TEAL)
    b.box((40.6, 0.5, 0.9), (0, 0.45, -7.2), STONE_D)
    for i in range(9):  # 앞 난간 기둥
        x = -18 + i * 4.5
        b.box((1.0, 2.6, 1.0), (x, 3.3, -6.3), CREAM, "SolidPost")
    b.box((38.2, 0.7, 1.4), (0, 4.95, -6.3), CREAM, "SolidRail")
    for s in (-1, 1):
        for z in (-2.2, 2.2):
            b.box((1.0, 2.6, 1.0), (s * 19.3, 3.3, z), CREAM, "SolidPost")
        b.box((1.3, 0.64, 11.2), (s * 19.3, 4.95, -1.25), CREAM, "SolidRail")
        b.box((1.6, 1.0, 1.6), (s * 19.1, 5.8, -6.2), TEAL_D)
        b.spike(s * 19.1, 6.3, -6.2, 1.2, 1.1, 1.2, MINT)
    b.box((6, 0.5, 0.3), (0, 3.3, -6.95), TEAL)  # 난간에 건 작은 깃발
    b.tri((-3, 3.05, -6.95), (3, 3.05, -6.95), (0, 1.2, -6.95), 0.3, TEAL)
    b.box((1.2, 1.2, 0.2), (0, 2.9, -7.15), MINT)


FRAME_W, FRAME_H = 48.0, 28.0  # 액자 안쪽 구멍(24×14 칸을 한 칸 2 스터드로 볼 때)


def board_frame(b: B):
    """판을 두르는 액자(선택). 안쪽 구멍 48×28, 테 두께 2, xy 평면에 서 있다. 원점은 아래 테의 바닥 가운데.

    판의 크기가 다르면 scale 로 맞춘다(구멍의 비율은 24:14).
    """
    t, d = 2.0, 1.6
    w, h = FRAME_W, FRAME_H
    b.box((w + 2 * t, t, d), (0, t / 2, 0), VIO_D)
    b.box((w + 2 * t, t, d), (0, t + h + t / 2, 0), VIO_D)
    for s in (-1, 1):
        b.box((t, h, d - 0.02), (s * (w / 2 + t / 2), t + h / 2, 0), VIO_D)
        b.box((0.4, h - 0.2, 0.3), (s * (w / 2 + 0.25), t + h / 2, -d / 2 - 0.1), GOLD)
        for y in (1.17, t + h + 0.85):  # 귀퉁이 금 장식
            b.box((2.3, 2.3, d + 0.56), (s * (w / 2 + t / 2), y + 0.01 * s, 0), GOLD)
            b.box((1.2, 1.2, d + 0.9), (s * (w / 2 + t / 2), y, 0), CRIM)
        # 위 테의 뿔
        b.box((1.5, 3.0, 1.2), (s * 5.0, t + h + t + 1.0, 0), GOLD, rot=(0, 0, -s * 38))
        b.tri((s * 5.3, 33.9, 0), (s * 6.6, 33.9, 0), (s * 4.6, 35.6, 0), 1.0, GOLD_P)
    b.box((w, 0.4, 0.3), (0, t - 0.25, -d / 2 - 0.1), GOLD)
    b.box((w, 0.4, 0.3), (0, t + h + 0.25, -d / 2 - 0.1), GOLD)
    b.box((5.0, 2.4, d + 0.6), (0, t + h + t + 0.6, 0), CRIM_D)  # 위 가운데의 눈
    b.box((2.4, 0.9, 0.2), (0, t + h + t + 0.7, -d / 2 - 0.4), GOLD_P, "Glow")
    b.box((0.5, 0.8, 0.1), (0, t + h + t + 0.7, -d / 2 - 0.52), INK)


# ------------------------------------------------------------------ 3D 마왕의 몸 조각 (원점 = 관절, 앞이 -Z)


def demon_hips(b: B):
    b.box((4.6, 2.0, 3.1), (0, 0.5, 0), CRIM_D)
    b.box((4.9, 0.7, 3.4), (0, 1.2, 0), GOLD)
    b.box((1.3, 1.3, 0.3), (0, 1.1, -1.8), GOLD_P)
    b.box((2.4, 2.8, 0.3), (0, -0.7, -1.75), VIO_D)
    b.tri((-1.2, -2.1, -1.75), (1.2, -2.1, -1.75), (0, -3.2, -1.75), 0.3, VIO_D)
    b.box((2.4, 2.4, 0.3), (0, -0.5, 1.75), VIO_D)


def demon_belly(b: B):
    b.box((5.0, 2.7, 3.2), (0, 1.25, 0), CRIM)
    b.box((2.6, 1.8, 0.2), (0, 1.2, -1.66), CRIM_D)


def demon_chest(b: B):
    """가슴. 금 어깨 갑옷, 높은 보라 깃, 금 걸쇠. 초상(2D)의 어깨선과 맞춘다."""
    b.box((7.0, 3.6, 4.0), (0, 1.7, -0.2), CRIM)
    b.box((7.3, 1.1, 4.3), (0, 3.2, -0.2), VIO_D)  # 어깨를 덮는 망토 자락
    b.box((1.5, 1.2, 0.4), (0, 3.0, -2.45), GOLD)  # 걸쇠
    b.box((7.6, 3.4, 0.5), (0, 4.9, 2.05), VIO)  # 뒤 깃
    b.box((7.0, 3.0, 0.1), (0, 4.9, 1.74), CRIM_D)
    for s in (-1, 1):
        b.box((0.5, 3.0, 2.2), (s * 3.5, 4.65, 0.8), VIO)  # 옆 깃
        b.tri((s * 3.5, 3.15, -0.3), (s * 3.5, 6.15, -0.3), (s * 3.5, 3.15, -1.9), 0.5, VIO)
        b.box((3.0, 1.3, 3.4), (s * 4.3, 3.75, -0.1), GOLD)  # 어깨 갑옷
        b.spike(s * 4.6, 4.4, -0.1, 1.6, 1.8, 1.6, GOLD_P, lean=s * 0.6)


def demon_neck(b: B):
    b.box((1.9, 1.2, 1.9), (0, 0.4, 0), CRIM_D)


def demon_head(b: B):
    """머리. 위로 굽어 안쪽을 향하는 금 뿔 한 쌍, 뾰족한 금 왕관, 빛나는 금 눈, 뾰족한 귀."""
    b.box((3.2, 2.6, 3.0), (0, 1.2, -0.3), CRIM)
    b.box((3.3, 0.45, 0.4), (0, 1.95, -1.75), CRIM_D)  # 눈썹뼈
    b.box((0.5, 0.7, 0.3), (0, 1.05, -1.9), CRIM_D)  # 코
    b.box((1.9, 0.3, 1.3), (0, 0.06, -1.1), EMBER, "Mouth")
    for s in (-1, 1):
        b.box((0.85, 0.36, 0.2), (s * 0.8, 1.5, -1.86), GOLD_P, "Eye")
        b.tri((s * 1.6, 0.9, -0.3), (s * 1.6, 1.9, -0.3), (s * 2.7, 2.2, -0.3), 0.5, CRIM)  # 귀
        # 뿔: 밑동은 바깥 위로, 가운데는 곧게, 끝은 안으로
        b.box((1.05, 1.8, 1.05), (s * 2.0, 2.9, -0.3), GOLD, rot=(0, 0, -s * 40))
        b.box((0.9, 1.7, 0.9), (s * 2.85, 4.25, -0.3), GOLD, rot=(0, 0, -s * 4))
        b.tri((s * 2.45, 5.0, -0.3), (s * 3.3, 5.0, -0.3), (s * 2.1, 6.5, -0.3), 0.8, GOLD_P)
        b.spike_z(s * 1.15, 3.0, -0.3, 0.9, 0.8, 0.3, GOLD)  # 왕관 옆 가시
    b.box((2.7, 0.55, 2.7), (0, 2.78, -0.3), GOLD)  # 왕관 띠
    for i, (x, h) in enumerate(((-0.9, 0.9), (0, 1.4), (0.9, 0.9))):
        b.spike(x, 3.0, -1.45, 0.85, h, 0.3, GOLD)
    b.box((0.4, 0.4, 0.15), (0, 2.78, -1.7), CRIM, "Gem")


def demon_jaw(b: B):
    b.box((2.7, 0.7, 2.5), (0, -0.32, -0.8), CRIM_D)
    b.tri((-0.5, -0.67, -2.05), (0.5, -0.67, -2.05), (0, -1.3, -2.05), 0.5, CRIM_D)  # 뾰족한 턱
    for s in (-1, 1):
        b.spike(s * 0.85, 0.03, -1.9, 0.45, 0.6, 0.3, CREAM)  # 송곳니


def demon_upper_arm(b: B):
    b.box((2.2, 4.2, 2.2), (0, -1.9, 0), CRIM)


def demon_lower_arm(b: B):
    b.box((2.6, 4.4, 2.6), (0, -2.0, 0), CRIM)
    b.box((2.9, 1.5, 2.9), (0, -3.0, 0), GOLD)


def demon_fist(b: B):
    """큰 손. 발톱 셋."""
    b.box((3.5, 2.5, 3.5), (0, -1.3, 0), CRIM_D)
    for x in (-1.1, 0, 1.1):
        b.tri((x - 0.4, -2.55, -1.3), (x + 0.4, -2.55, -1.3), (x, -3.7, -1.6), 0.6, INK)


def demon_upper_leg(b: B):
    b.box((2.2, 3.2, 2.4), (0, -1.4, 0), CRIM_D)


def demon_lower_leg(b: B):
    b.box((2.0, 2.5, 2.0), (0, -1.15, 0), CRIM)
    b.box((2.3, 0.6, 2.3), (0, -0.4, 0), GOLD)


def demon_foot(b: B):
    b.box((2.4, 0.7, 3.4), (0, -0.3, -0.5), INK)
    for x in (-0.7, 0.7):
        b.tri((x, -0.6, -2.2), (x, 0.0, -2.2), (x, -0.6, -3.0), 0.5, GOLD)


def _cape(b: B, w, h, y0=0.0, hem=False):
    b.box((w, h, 0.4), (0, y0 - h / 2, 0), VIO)
    b.box((w - 0.5, h - 0.1, 0.1), (0, y0 - h / 2, -0.26), CRIM_D)
    if hem:
        n = 4
        for i in range(n):
            x = -w / 2 + (i + 0.5) * w / n
            b.tri((x - w / n / 2, y0 - h, 0), (x + w / n / 2, y0 - h, 0), (x, y0 - h - 1.2, 0), 0.4, VIO)


def demon_cape_a(b: B):
    _cape(b, 7.0, 4.1)


def demon_cape_b(b: B):
    _cape(b, 8.2, 4.1)


def demon_cape_c(b: B):
    _cape(b, 9.4, 3.4, hem=True)


# ------------------------------------------------------------------ 목록

PIECES = [
    dict(name="ThroneRoomFloor", fn=throne_room_floor, solid=True, size=(80, 1, 60), note="윗면 y=1(무늬는 1.2까지). 융단이 Z 방향"),
    dict(name="ThronePillar", fn=throne_pillar, solid=False, size=(6, 30, 6), note=""),
    dict(name="Throne", fn=throne, solid=False, size=(16, 22, 12), note="앞이 -Z. 팔걸이와 등받이의 Glow 는 눈"),
    dict(name="Brazier", fn=brazier, solid=False, size=(4, 8, 4), note="불빛 파트 Glow"),
    dict(name="Banner", fn=banner, solid=False, size=(6, 18, 1), note="문장이 -Z 를 본다"),
    dict(name="Balcony", fn=balcony, solid=True, size=(40, 2, 14), note="딛는 면 y=2. 난간(SolidPost, SolidRail)은 -Z 와 양옆, 높이 5.3"),
    dict(name="BoardFrame", fn=board_frame, solid=False, size=(52.3, 35.9, 2.6), note="뿔까지 높이 35.9. 안쪽 구멍 48×28(x -24~24, y 2~30). 앞이 -Z. 판 크기에 맞춰 scale"),
    dict(name="DemonHips", fn=demon_hips, solid=False, joint="Root", note="마왕 몸 조각. 원점 = 관절"),
    dict(name="DemonBelly", fn=demon_belly, solid=False, joint="Spine", note=""),
    dict(name="DemonChest", fn=demon_chest, solid=False, joint="Chest", note="어깨 갑옷과 깃"),
    dict(name="DemonNeck", fn=demon_neck, solid=False, joint="Neck", note=""),
    dict(name="DemonHead", fn=demon_head, solid=False, joint="Head", note="뿔, 왕관, 눈(Eye), 입 안(Mouth)"),
    dict(name="DemonJaw", fn=demon_jaw, solid=False, joint="Jaw", note="송곳니"),
    dict(name="DemonUpperArm", fn=demon_upper_arm, solid=False, joint="LeftShoulder,RightShoulder", note=""),
    dict(name="DemonLowerArm", fn=demon_lower_arm, solid=False, joint="LeftElbow,RightElbow", note="금 팔찌"),
    dict(name="DemonFist", fn=demon_fist, solid=False, joint="LeftWrist,RightWrist", note="큰 손. 좌우가 같은 모양이라 양손에 같은 조각을 쓴다"),
    dict(name="DemonUpperLeg", fn=demon_upper_leg, solid=False, joint="LeftHip,RightHip", note=""),
    dict(name="DemonLowerLeg", fn=demon_lower_leg, solid=False, joint="LeftKnee,RightKnee", note=""),
    dict(name="DemonFoot", fn=demon_foot, solid=False, joint="LeftAnkle,RightAnkle", note=""),
    dict(name="DemonCapeA", fn=demon_cape_a, solid=False, joint="Tail1", note="망토 위 마디"),
    dict(name="DemonCapeB", fn=demon_cape_b, solid=False, joint="Tail2", note="망토 가운데 마디"),
    dict(name="DemonCapeC", fn=demon_cape_c, solid=False, joint="Tail3", note="망토 끝 마디"),
]


def build(name: str) -> Kit:
    spec = next(s for s in PIECES if s["name"] == name)
    b = B(name)
    spec["fn"](b)
    return b.k


def build_all() -> dict:
    return {s["name"]: build(s["name"]) for s in PIECES}


def summary(kits: dict) -> list:
    rows = []
    for s in PIECES:
        k = kits[s["name"]]
        lo, hi = k.bounds()
        row = {"name": s["name"], "size": [round(float(x), 2) for x in hi - lo], "parts": len(k.parts), "solid": s["solid"],
               "boundsMin": [round(float(x), 2) for x in lo], "boundsMax": [round(float(x), 2) for x in hi]}
        if s.get("joint"):
            row["joint"] = s["joint"]
        if s["note"]:
            row["note"] = s["note"]
        rows.append(row)
    return rows


def module_text(kit: Kit) -> str:
    return "-- 자동으로 만든 파일이다. 손으로 고치지 않는다. (games/demon-board/art/pieces.py)\n-- stylua: ignore\nreturn " + export.to_luau(kit.to_dict()) + "\n"


def main():
    kits = build_all()
    os.makedirs(PIECES_DIR, exist_ok=True)
    for name, k in kits.items():
        with open(os.path.join(PIECES_DIR, f"{name}.luau"), "w", encoding="utf-8", newline="\n") as fh:
            fh.write(module_text(k))
    rows = summary(kits)
    with open(os.path.join(HERE, "pieces.json"), "w", encoding="utf-8") as fh:
        fh.write("[\n" + ",\n".join("  " + json.dumps(r, ensure_ascii=False) for r in rows) + "\n]\n")
    for r in rows:
        print(f"{r['name']:16s} {r['size']} 파트 {r['parts']}")
    print(f"조각 {len(rows)}종, 파트 {sum(r['parts'] for r in rows)}개 -> {PIECES_DIR}")


if __name__ == "__main__":
    sys.exit(main())
