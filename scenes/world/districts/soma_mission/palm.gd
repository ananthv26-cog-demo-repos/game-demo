extends RefCounted
## Curved rachises with paired, drooping leaflets. All palms share one crown mesh.
static func crown() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1618
	for i in 42:
		var ray := Vector3.RIGHT.rotated(Vector3.UP,2.4*i)
		var side := ray.cross(Vector3.UP)
		var age := i/42.0
		var span := 2.1 + sin(age*PI)*2.5
		var lift := 2.7 - 1.6*age
		var droop := age*4.1
		var color := Color("9abe4f").lerp(Color("28603b"),age).darkened(rng.randf_range(0,0.23))
		for j in 28:
			var t := j/28.0
			var a := ray*span*t + Vector3.UP*(lift*t-droop*t*t)
			var b := a + ray*span/28.0 + Vector3.UP*(lift-droop*(2*t+1.0/28))/28.0
			for sign_x in [-1,1]:
				var width := 0.07 + 0.57*sin(t*PI)*rng.randf_range(0.8,1.1)
				var tip: Vector3 = b + (side*sign_x + ray*0.63 - Vector3.UP*(0.24+age*0.48))*width
				st.set_color(color.lightened(0.07) if sign_x > 0 else color)
				for p in [a,b,tip]:
					st.set_uv(Vector2(p.x,p.z)*0.46)
					st.add_vertex(p)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()
