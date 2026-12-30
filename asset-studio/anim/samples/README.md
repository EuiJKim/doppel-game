# 견본 목록

`python -m anim samples` 가 만든다. 손으로 고치지 않는다.

| 이름 | 골격 | 프레임 | 길이(초) | 검사 점수 | 구운 크기 | 지적 |
|---|---|---|---|---|---|---|
| [r15_idle](r15_idle.luau) ![](r15_idle.gif) | r15 | 121 | 4.00 | 100 | 4.4 KB | 없음 |
| [r15_walk](r15_walk.luau) ![](r15_walk.gif) | r15 | 25 | 0.80 | 100 | 7.6 KB | 없음 |
| [r15_run](r15_run.luau) ![](r15_run.gif) | r15 | 13 | 0.40 | 97 | 5.5 KB | joint_limit(info) |
| [r15_jump](r15_jump.luau) ![](r15_jump.gif) | r15 | 40 | 1.30 | 97 | 10.6 KB | twinning(info) |
| [r15_bow_shot](r15_bow_shot.luau) ![](r15_bow_shot.gif) | r15 | 46 | 1.50 | 97 | 8.5 KB | joint_limit(info) |
| [r15_hit](r15_hit.luau) ![](r15_hit.gif) | r15 | 16 | 0.50 | 100 | 4.5 KB | 없음 |
| [r15_melee](r15_melee.luau) ![](r15_melee.gif) | r15 | 26 | 0.83 | 100 | 8.6 KB | 없음 |
| [r15_death](r15_death.luau) ![](r15_death.gif) | r15 | 46 | 1.50 | 100 | 9.7 KB | 없음 |
| [boss_idle](boss_idle.luau) ![](boss_idle.gif) | biped-creature | 215 | 7.13 | 100 | 6.4 KB | 없음 |
| [boss_walk](boss_walk.luau) ![](boss_walk.gif) | biped-creature | 43 | 1.40 | 100 | 9.4 KB | 없음 |
| [boss_slam](boss_slam.luau) ![](boss_slam.gif) | biped-creature | 94 | 3.10 | 91 | 16.8 KB | joint_limit(info); twinning(info); no_follow(info) |
| [boss_roar](boss_roar.luau) ![](boss_roar.gif) | biped-creature | 110 | 3.63 | 94 | 16.3 KB | joint_limit(info); twinning(info) |
| [boss_death](boss_death.luau) ![](boss_death.gif) | biped-creature | 81 | 2.67 | 97 | 14.9 KB | joint_limit(info) |
| [wolf_walk](wolf_walk.luau) ![](wolf_walk.gif) | quadruped | 21 | 0.67 | 100 | 9.0 KB | 없음 |
| [door_open](door_open.luau) ![](door_open.gif) | prop-door | 25 | 0.80 | 88 | 0.9 KB | no_anticipation(warn) |

골격 자료(런타임용): `rigs/*.luau` — RigBuilder 와 cframe 모드 재생이 읽는다.
