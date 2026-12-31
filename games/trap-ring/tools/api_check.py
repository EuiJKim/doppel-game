"""소스에서 쓰는 엔진 이름을 로블록스 API 목록(API-Dump.json)과 견준다.

실행(게임 폴더에서):  python3 -I tools/api_check.py <API-Dump.json 의 경로>
API 목록은 저장소에 넣지 않는다(받은 파일은 저장소 밖에 둔다).

보는 것
  - Enum.종류.값                         : 그 종류와 값이 있는가, 폐기되지 않았는가
  - GetService("이름"), Instance.new("이름"), IsA("이름"), FindFirstChildOfClass("이름"), FindFirstChildWhichIsA("이름")
                                          : 그 클래스가 있는가. Instance.new 는 만들 수 있는 클래스인가
  - 아래 MEMBERS 에 손으로 적은 "클래스.멤버" : 있는가, 폐기되지 않았는가, 보안 제한이 없는가
"""
import json
import os
import re
import sys

SKIP = ()

# 이 게임의 코드가 쓰는 멤버를 손으로 고른 것(이름만으로는 어느 클래스의 것인지 알 수 없어서).
MEMBERS = """
Players.PlayerAdded Players.PlayerRemoving Players.LocalPlayer Players.GetPlayers Players.CharacterAutoLoads
Player.CharacterAdded Player.Character Player.UserId Player.DisplayName
Instance.GetPropertyChangedSignal Instance.WaitForChild Instance.FindFirstChild Instance.FindFirstChildOfClass Instance.GetDescendants
Humanoid.PlatformStand Humanoid.ChangeState Humanoid.WalkSpeed Humanoid.JumpHeight Humanoid.HipHeight Humanoid.MoveDirection
PVInstance.PivotTo BasePart.Anchored BasePart.CanCollide BasePart.CanTouch BasePart.CanQuery BasePart.CFrame Part.Shape
BasePart.AssemblyLinearVelocity BasePart.AssemblyAngularVelocity BasePart.CollisionGroup
PhysicsService.RegisterCollisionGroup PhysicsService.CollisionGroupSetCollidable
Workspace.GetServerTimeNow Workspace.CurrentCamera Workspace.Gravity Workspace.StreamingEnabled WorldRoot.BulkMoveTo
Camera.CFrame Camera.FieldOfView Camera.ViewportSize Camera.WorldToViewportPoint
RunService.Heartbeat RunService.RenderStepped RunService.BindToRenderStep
RemoteEvent.FireServer RemoteEvent.FireClient RemoteEvent.FireAllClients RemoteEvent.OnServerEvent RemoteEvent.OnClientEvent
StarterGui.SetCoreGuiEnabled GuiService.SelectedObject UserInputService.InputBegan UserInputService.GamepadEnabled
Sound.Play Sound.PlaybackSpeed Sound.Volume UIScale.Scale BillboardGui.StudsOffset BillboardGui.AlwaysOnTop
""".split()


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    dump = json.load(open(sys.argv[1], encoding="utf-8"))
    classes = {c["Name"]: c for c in dump["Classes"]}
    enums = {e["Name"]: {i["Name"]: i for i in e["Items"]} for e in dump["Enums"]}
    enum_tags = {e["Name"]: e.get("Tags", []) for e in dump["Enums"]}

    def member(cls: str, name: str):
        at = cls
        while at and at in classes:
            for m in classes[at]["Members"]:
                if m["Name"] == name:
                    return m
            at = classes[at].get("Superclass")
        return None

    problems = []
    counts = {"enum": 0, "class": 0, "member": 0}
    files = []
    for root, _dirs, names in os.walk("src"):
        for name in names:
            path = os.path.join(root, name).replace(os.sep, "/")
            if name.endswith(".luau") and not path.startswith(SKIP):
                files.append(path)
    files.sort()
    for path in files:
        text = open(path, encoding="utf-8").read()
        text = re.sub(r"--[^\n]*", "", text)
        for kind, item in re.findall(r"\bEnum\.(\w+)\.(\w+)", text):
            counts["enum"] += 1
            if kind not in enums:
                problems.append(f"{path}: Enum.{kind} 이 없다")
            elif item not in enums[kind]:
                problems.append(f"{path}: Enum.{kind}.{item} 이 없다")
            elif "Deprecated" in enums[kind][item].get("Tags", []) or "Deprecated" in enum_tags[kind]:
                problems.append(f"{path}: Enum.{kind}.{item} 은 폐기됐다")
        for call, cls in re.findall(r"(GetService|Instance\.new|IsA|FindFirstChildOfClass|FindFirstChildWhichIsA)\(\"(\w+)\"", text):
            counts["class"] += 1
            if cls not in classes:
                problems.append(f"{path}: {call}(\"{cls}\") — 그런 클래스가 없다")
                continue
            tags = classes[cls].get("Tags", [])
            if "Deprecated" in tags:
                problems.append(f"{path}: {cls} 는 폐기됐다")
            if call == "Instance.new" and "NotCreatable" in tags:
                problems.append(f"{path}: {cls} 는 Instance.new 로 만들 수 없다")
            if call == "GetService" and "Service" not in tags:
                problems.append(f"{path}: {cls} 는 서비스가 아니다")
    for entry in MEMBERS:
        counts["member"] += 1
        cls, name = entry.split(".")
        m = member(cls, name)
        if cls not in classes:
            problems.append(f"{entry}: 그런 클래스가 없다")
        elif not m:
            problems.append(f"{entry}: 그런 멤버가 없다")
        else:
            tags = m.get("Tags", [])
            if "Deprecated" in tags:
                problems.append(f"{entry}: 폐기됐다")
            sec = m.get("Security")
            levels = list(sec.values()) if isinstance(sec, dict) else [sec]
            if any(level not in (None, "None") for level in levels):
                problems.append(f"{entry}: 보안 제한 {sec}")
    print(f"파일 {len(files)}개: Enum {counts['enum']}곳, 클래스·서비스 {counts['class']}곳, 고른 멤버 {counts['member']}개")
    for line in problems:
        print("  문제: " + line)
    print(f"문제 {len(problems)}개")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
