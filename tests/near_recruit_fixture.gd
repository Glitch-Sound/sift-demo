extends RefCounted
## ノードの操作と加入通知の検査に限り、観測ノードを開始地点の近くに置く。

static func apply(data: Dictionary) -> Dictionary:
	var source := "21,8"
	var nearby := "6,1"
	var map: Array = data.map
	var observatory: Dictionary = data.facilities[source]
	data.facilities.erase(source)
	data.facilities[nearby] = observatory
	map[8] = map[8].substr(0,21)+"."+map[8].substr(22)
	map[1] = map[1].substr(0,6)+"F"+map[1].substr(7)
	return data
