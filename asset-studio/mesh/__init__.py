"""스튜디오 없이 로블록스용 3D 모델을 만들고 검사하고 내보내는 도구 모음.

좌표 규칙: 이 패키지 안의 모든 좌표는 로블록스 기준이다 (스터드 단위, Y 가 위, 오른손 좌표계).
블렌더(Z 가 위)와 오갈 때만 core.py 가 축을 바꾼다.
"""

from .core import MeshData  # noqa: F401
from .parts import Kit  # noqa: F401
