--!nonstrict
-- AssetKit: 스튜디오 없이 만든 모델을 게임 안에서 조립하는 공용 라이브러리.
--   local AssetKit = require(ReplicatedStorage.AssetKit)
--   local model = AssetKit.PartKit.build(require(Assets.CrateParts), { cframe = CFrame.new(0, 0, 0) })
--   local thing, kind = AssetKit.MeshKit.build(require(Assets.RockMesh))

return {
	PartKit = require(script.PartKit),
	MeshKit = require(script.MeshKit),
	ImageKit = require(script.ImageKit),
	Codec = require(script.Codec),
	Xform = require(script.Xform),
}
