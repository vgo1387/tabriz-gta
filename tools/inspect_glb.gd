extends SceneTree

func _init():
    for slug in ["supercar.glb","black-suv.glb","white-delivery-van.glb"]:
        var path = "res://assets/vehicles/real/mint/" + slug
        var doc = GLTFDocument.new()
        var state = GLTFState.new()
        if doc.append_from_file(path, state) != OK:
            print(slug + " FAIL load")
            continue
        var scene = doc.generate_scene(state)
        if scene == null:
            print(slug + " FAIL scene")
            continue
        var aabb = _aabb(scene)
        print("%s AABB size=%s" % [slug, aabb.size])
    quit()

func _aabb(root):
    var aabb = AABB()
    var first = true
    var stack = [root]
    while stack.size() > 0:
        var n = stack.pop_back()
        if n is MeshInstance3D:
            var mi = n as MeshInstance3D
            if mi.mesh != null:
                var la = mi.mesh.get_aabb()
                var t = mi.transform
                var mn = la.position
                var mx = la.position + la.size
                var corners = [
                    Vector3(mn.x, mn.y, mn.z), Vector3(mx.x, mn.y, mn.z),
                    Vector3(mn.x, mx.y, mn.z), Vector3(mx.x, mx.y, mn.z),
                    Vector3(mn.x, mn.y, mx.z), Vector3(mx.x, mn.y, mx.z),
                    Vector3(mn.x, mx.y, mx.z), Vector3(mx.x, mx.y, mx.z),
                ]
                for cc in corners:
                    var wc = t * cc
                    if first:
                        aabb.position = wc
                        aabb.size = Vector3.ZERO
                        first = false
                    else:
                        var cur_min = aabb.position
                        var cur_max = aabb.position + aabb.size
                        cur_min.x = min(cur_min.x, wc.x); cur_min.y = min(cur_min.y, wc.y); cur_min.z = min(cur_min.z, wc.z)
                        cur_max.x = max(cur_max.x, wc.x); cur_max.y = max(cur_max.y, wc.y); cur_max.z = max(cur_max.z, wc.z)
                        aabb.position = cur_min
                        aabb.size = cur_max - cur_min
        for ch in n.get_children():
            stack.append(ch)
    if first:
        aabb = AABB(Vector3.ZERO, Vector3(1,1,1))
    return aabb