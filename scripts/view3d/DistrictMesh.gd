extends RefCounted
## One indexed surface for an entire architectural module. Local XY pivots
## live in UV, motion channel and lamp intensity in UV2. Z is up.
const STATIC := 0
const SPIN := 1
const FLOATING := 2
const FLASH := 3
const TRAIN := 4
const PISTON := 5
const STEAM := 6
const REVERSE := 7
const WINDOW := 8

const INK := "160f2c"
const GOLD := "f8be56"
const BRASS := "a46124"
const IVORY := "ffe4a4"
const JADE := "123032"
const STEEL := "566375"
const DARK := "182339"
const CYAN := "32deff"
const PINK := "ff399e"
const AMBER := "ff8522"
const LEMON := "ffd128"
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()
var _fx := PackedVector2Array()
var _idx := PackedInt32Array()
var motion := STATIC
var pivot := Vector2.ZERO
var rng := RandomNumberGenerator.new()
var detailed := true

func finish() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_TEX_UV2] = _fx
	a[Mesh.ARRAY_INDEX] = _idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: String, lamp := 0.0) -> void:
	var base := _v.size()
	var normal := (b-a).cross(c-a).normalized()
	var col := Color(tint)
	_v.append_array(PackedVector3Array([a,b,c,d]))
	for i in 4:
		_n.append(normal)
		_c.append(col)
		_uv.append(pivot)
		_fx.append(Vector2(motion, lamp))
	_idx.append_array(PackedInt32Array([base,base+2,base+1,base,base+3,base+2]))

func box(p: Vector3, size: Vector3, tint: String, lamp := 0.0, angle := 0.0) -> void:
	var x := Vector3(cos(angle), sin(angle), 0) * size.x * 0.5
	var y := Vector3(-sin(angle), cos(angle), 0) * size.y * 0.5
	var z := Vector3.BACK * size.z * 0.5
	quad(p-x-y+z,p+x-y+z,p+x+y+z,p-x+y+z,tint,lamp)
	quad(p-x-y-z,p+x-y-z,p+x-y+z,p-x-y+z,tint,lamp)
	quad(p+x-y-z,p+x+y-z,p+x+y+z,p+x-y+z,tint,lamp)
	quad(p-x+y-z,p-x-y-z,p-x-y+z,p-x+y+z,tint,lamp)
	quad(p+x+y-z,p-x+y-z,p-x+y+z,p+x+y+z,tint,lamp)

func beam(a: Vector3, b: Vector3, w: float, tint: String, light := 0.0) -> void:
	var v := b-a
	box((a+b)*0.5,Vector3(v.length(),w,w),tint,light,atan2(v.y,v.x))

func ring(p: Vector3, r: float, width: float, depth: float, tint: String, count := 20, light := 0.0, star := 1.0) -> void:
	var dz := Vector3.BACK * depth
	for j in count:
		var a := TAU*j/count
		var b := TAU*(j+1)/count
		var u := Vector3(cos(a),sin(a),0)
		var v := Vector3(cos(b),sin(b),0)
		var l := p+u*r*(star if j%2 else 1.0)
		var h := p+v*r*(1.0 if j%2 else star)
		var i := p+u*(r-width)
		var k := p+v*(r-width)
		quad(l,h,k,i,tint,light)
		quad(l-dz,h-dz,h,l,tint,light)

func wheel(p: Vector3, r: float, industrial := false) -> void:
	pivot = Vector2(p.x,p.y)
	motion = SPIN if p.x>0 else REVERSE
	var rim := STEEL if industrial else GOLD
	var face := DARK if industrial else BRASS
	ring(p,r*0.86,r*0.16,0.28,face,24)
	ring(p+Vector3.BACK*0.016,r*0.82,r*0.055,0.04,rim,24,0.15)
	for i in 12:
		var a := i*TAU/12
		var d := Vector3(cos(a),sin(a),0)
		box(p+d*r*0.91-Vector3.BACK*0.1,Vector3(0.19,0.21,0.22)*r,rim,0,a)
		if i%2 == 0:
			box(p+d*r*0.4-Vector3.BACK*0.06,Vector3(0.7,0.1,0.13)*r,rim,0,a)
	ring(p+Vector3.BACK*0.08,r*0.28,r*0.23,0.2,rim,12)
	ring(p+Vector3.BACK*0.10,r*0.13,r*0.12,0.03,AMBER if industrial else IVORY,10,0.65)
	motion = STATIC

func city(s: float, y: float, variant: int) -> void:
	# Suspended monorail and two depths of windowed towers.
	var x := s*4.04
	box(Vector3(x,y+8,-0.96),Vector3(0.34,16,0.42),DARK)
	box(Vector3(x,y+8,-0.74),Vector3(0.045,16,0.035),CYAN,0.72)
	for i in (8 if detailed else 5):
		var far := i>=5
		var px := s*(rng.randf_range(6.2,7.8) if far else rng.randf_range(4.78,5.16))
		var py := y+(i-5)*5.2+2.6 if far else y+i*3.2+1.5
		var z := rng.randf_range(-2.65,1.9)
		var w := rng.randf_range(0.96,1.7)
		var tint := [CYAN,PINK,"a978ff","36ffca"][(variant+i+int(s+1))%4] as String
		motion = WINDOW
		box(Vector3(px,py,z-3),Vector3(w,2.15,6),"243660")
		motion = STATIC
		box(Vector3(px,py,z),Vector3(w+0.06,2.2,0.11),tint,0.8)
		box(Vector3(px,py,z+0.13),Vector3(w-0.14,1.98,0.2),"111a39")
		if i%2 == variant%2:
			box(Vector3(px,py,z+0.37),Vector3(w*0.66,1.4,0.38),"344276")
			box(Vector3(px,py,z+0.6),Vector3(w*0.66,1.4,0.065),tint,0.7)
			box(Vector3(px,py,z+1.12),Vector3(0.04,0.04,1.03),tint,1.0)
		else:
			motion = FLASH
			for j in 3:
				beam(Vector3(px-0.42,py-0.62+j*0.44,z+0.26),Vector3(px+0.42,py-0.28+j*0.44,z+0.26),0.12,tint,1.4)
			motion = STATIC
		if detailed:
			box(Vector3(px-s*w*0.49,py-1.08,z-1.92),Vector3(0.065,0.07,3.9),tint,0.68)
			beam(Vector3(s*3.65,py,-0.6),Vector3(px,py,-0.6),0.16,"6775b1")
	if detailed:
		# Twin thrusters below the elevated lane.
		motion = TRAIN
		var car := Vector3(s*4.12,y+8,0.87)
		box(car,Vector3(0.36,0.91,0.19),"766aa2")
		box(car+Vector3.BACK*0.14,Vector3(0.28,0.48,0.12),DARK)
		for k in [-1,1]:
			box(car+Vector3(0.15*k,-0.54,0),Vector3(0.07,0.4,0.055),CYAN,1.4)
	motion = TRAIN
	box(Vector3(x,y+8,-0.42),Vector3(0.3,1.22,0.28),"becfff")
	box(Vector3(x,y+8.18,-0.25),Vector3(0.25,0.52,0.1),"18265a")
	box(Vector3(x,y+7.1,-0.37),Vector3(0.14,0.65,0.055),PINK,1.5)
	motion = STATIC

func space(s: float, y: float, variant: int) -> void:
	for i in 3:
		var p := Vector3(s*rng.randf_range(4.8,5.6),y+2.6+i*5.3,rng.randf_range(-1.5,0.3))
		pivot = Vector2(p.x,p.y)
		motion = FLOATING
		var tint := CYAN if (variant+i)%2 else "c17bff"
		for j in 5:
			var a := TAU*j/5
			var b := TAU*(j+1)/5
			var l := p+Vector3(cos(a),sin(a),0)*0.59
			var h := p+Vector3(cos(b),sin(b),0)*0.59
			var tip := p+Vector3(0.29*s,0.28*(i-1),0.86+0.5*((variant+i)%3))
			quad(l,h,tip,tip,tint if j%2 else "7048dd",0.25)
			quad(h,l,p-Vector3.BACK,p-Vector3.BACK,"392899")
		motion = SPIN
		ring(p,1.06,0.07,0.12,"af86ff",6,0.8)
		if detailed:
			ring(p-Vector3.BACK*0.36,0.82,0.05,0.05,CYAN,3,0.7)
			for j in 3:
				var a := TAU*j/3
				box(p+Vector3(cos(a),sin(a),0)*1.07,Vector3(0.16,0.16,0.19),"edffff",1.1,a)
		motion = STATIC
		if detailed:
			for j in 2:
				ring(Vector3(s*6.3,p.y,-2-j*0.48),2.5-j*0.24,0.085,0.16,"623caa",24,0.25)
	for j in (25 if detailed else 9):
		motion = FLOATING
		pivot.y = float(j)
		box(Vector3(s*rng.randf_range(3.95,7.5),y+rng.randf()*16,-rng.randf()*3),Vector3(0.04,0.04,0.12),"bcffff",0.9)
	motion = STATIC

func comic(s: float, y: float, variant: int) -> void:
	for i in 4:
		var p := Vector3(s*4.97,y+i*4+2,-0.52)
		var tint := ["ff3650","1185ff","ff4897",LEMON][(i+variant+int(s+1))%4] as String
		var a := s*rng.randf_range(-0.19,0.19)
		box(p-Vector3.BACK*0.6,Vector3(2.14,3.72,1.18),INK,0,a)
		box(p,Vector3(1.9,3.49,0.17),tint,0.45,a)
		pivot = Vector2(p.x,p.y)
		motion = FLASH
		if (i+variant)%3==0:
			ring(p+Vector3.BACK*0.25,1.09,1.08,0.17,INK,16,0,0.57)
			ring(p+Vector3.BACK*0.28,0.94,0.93,0.05,LEMON,16,0.64,0.54)
			box(p+Vector3.BACK*0.42+Vector3.UP*0.14,Vector3(0.19,0.68,0.19),INK,0,-0.2)
			box(p+Vector3.BACK*0.42-Vector3.UP*0.39,Vector3(0.2,0.2,0.18),INK)
		elif (i+variant)%3==1:
			for j in 3:
				var v := p+Vector3(0,-0.6+j*0.58,0.33)
				for k in [-1,1]:
					beam(v+Vector3(k*0.54,0,0),v+Vector3.UP*0.34,0.24,INK)
					beam(v+Vector3(k*0.54,0,0.1),v+Vector3(0,0.34,0.1),0.14,"fffdd0",0.5)
		else:
			ring(p+Vector3.BACK*0.22,1.04,1.03,0.25,INK,10,0,0.51)
			ring(p+Vector3.BACK*0.26,0.87,0.86,0.11,"fff8ce",10,0.5,0.5)
			ring(p+Vector3.BACK*0.31,0.55,0.54,0.07,"ff422b",10,0.42,0.5)
		motion = STATIC
		if detailed:
			for j in 4:
				box(p+Vector3(0.18*s,-1.42+0.91*j,0.12),Vector3(1.32,0.065,0.04),INK,0,-s*0.45)
			for j in 5:
				box(p+Vector3(s*rng.randf_range(1.2,2.5),rng.randf_range(-1.6,1.6),0.45),Vector3(0.36,0.54,0.35),tint,0.32,j)

func empire(s: float, y: float, variant: int) -> void:
	box(Vector3(s*5.95,y+8,-1.83),Vector3(4.6,16,0.55),"462c26")
	for j in 3:
		box(Vector3(s*(3.79+j*0.12),y+8,-0.53),Vector3(0.055,16,0.45),GOLD,0.13)
	for i in 2:
		var p := Vector3(s*5.03,y+2+i*8,-0.34)
		var r := 1.25 if (variant+i)%2 else 1.48
		wheel(p,r)
		if detailed:
			wheel(p+Vector3(s*1.18,1.49,-0.32),0.7)
		var z := 0.75+0.62*((variant+i)%3)
		var x := 4.74*s
		var py := p.y+4
		box(Vector3(x,py,z-2.8),Vector3(1.53,1.86,5.6),JADE)
		for j in 5:
			box(Vector3(x+(j-2)*0.32,py-0.95,z-2.15),Vector3(0.105,0.115,4.32),GOLD if j%2==0 else BRASS,0.13)
		for j in 4:
			var w := 1.92-0.36*j
			box(Vector3(x,py,z+j*0.2),Vector3(w,w,0.21),BRASS)
			box(Vector3(x,py,z+j*0.2+0.096),Vector3(w+0.06,w+0.06,0.045),IVORY,0.25)
		ring(Vector3(x,py,z+0.82),0.43,0.42,0.14,GOLD,4,0.28)
		if detailed:
			for j in 7:
				var a := (j-3)*0.35
				var base := Vector3(x,py+0.66,z-0.3)
				beam(base,base+Vector3(sin(a),cos(a),0)*1.85,0.09,GOLD,0.2)
			for j in 8:
				motion = FLOATING
				pivot.y = float(j)
				box(Vector3(s*rng.randf_range(3.88,5.2),py+rng.randf_range(-3,3),0.72),Vector3.ONE*0.048,IVORY,1.2,0.7)
			motion = STATIC

func factory(s: float, y: float, variant: int) -> void:
	box(Vector3(s*7.8,y+8,-1.7),Vector3(8.4,16,0.7),"221d24")
	for j in 3:
		var x := s*(3.94+0.34*j)
		box(Vector3(x,y+8,-0.85),Vector3(0.27,16,0.38),["bd5120",STEEL,"975638"][j])
		box(Vector3(x-0.05,y+8,-0.65),Vector3(0.038,16,0.02),"ffa063",0.3)
	for i in 4:
		var p := Vector3(s*4.94,y+i*4+2,0)
		if detailed:
			beam(p+Vector3(1.26*s,-1.64,-0.62),p+Vector3(3.2*s,1.64,-0.62),0.23,STEEL)
			box(p+Vector3(1.56*s,0,-0.88),Vector3(0.17,4,0.16),AMBER,0.7)
		if (i+variant)%3!=0:
			box(p-Vector3.BACK*0.52,Vector3(2.03,2.94,0.88),STEEL)
			ring(p,0.95,0.94,0.17,"111724",20)
			wheel(p+Vector3.BACK*0.085,0.88,true)
			if detailed:
				motion = STEAM
				for j in 5:
					pivot = Vector2(p.x+0.51*s,p.y+1.12)
					ring(p+Vector3(0.51*s,1.12,0.15+0.25*j),0.22,0.21,0.04,"a0adbb",7,0.18)
				motion = STATIC
		else:
			box(p-Vector3.BACK*0.6,Vector3(1.84,3.0,0.92),DARK)
			for j in [-1,1]:
				box(p+Vector3(s*0.58,j*0.66,0.72),Vector3(0.52,0.43,2.45),STEEL)
				beam(p+Vector3(-s*0.91,j*0.94,0.1),p+Vector3(s*1.2,j*1.64,0.1),0.23,"965336")
			motion = PISTON
			pivot.y = p.y
			box(p+Vector3.BACK*0.88,Vector3(1.53,1.16,0.65),"cc7019")
			for j in 5:
				box(p+Vector3(0.26*(j-2),0,1.216),Vector3(0.14,0.96,0.038),DARK,0,0.38)
			box(p+Vector3.BACK*1.68,Vector3(0.39,0.45,0.9),"9fa7b4")
			motion = STATIC
		motion = FLASH
		box(p+Vector3(-0.86*s,-1.35,0.22),Vector3(0.18,0.49,0.21),AMBER,1.35)
		motion = STATIC

func district(kind: String, variant: int, hq: bool) -> ArrayMesh:
	detailed = hq
	rng.seed = 8527+variant*537
	for side in [-1.0,1.0]:
		match kind:
			"neon": city(side,0,variant)
			"space": space(side,0,variant)
			"toon": comic(side,0,variant)
			"deco": empire(side,0,variant)
			"plastic": factory(side,0,variant)
	return finish()


## Gate sculpture in XY, tilted into XZ by Theme3D. Door movement is owned
## by the obstacle. Only the fixed lintel and exterior pylons are drawn here.
func arch(kind: String, width: float, h: float) -> ArrayMesh:
	for s in [-1.0,1.0]:
		var x: float = s*(width*0.5+0.09)
		var p := Vector3(x,h,0)
		var base := Vector3(x,h*0.5,0)
		match kind:
			"neon":
				var c := CYAN if s<0 else PINK
				box(base,Vector3(0.42,h,0.46),DARK)
				for j in 4:
					box(p-Vector3(0,h*(0.14+0.23*j),0),Vector3(0.5,0.07,0.5),c,0.8)
				ring(p+Vector3.BACK*0.31,0.38,0.12,0.52,c,12,0.9)
				beam(p,Vector3(x*0.62,h+0.21,0),0.14,c,1.15)
				beam(Vector3(x*0.62,h+0.21,0),Vector3(0,h+0.21,0),0.09,c,0.9)
			"space":
				ring(p+Vector3.BACK*0.3,0.48,0.12,0.51,"aa80ff",4,0.82)
				for j in 3:
					ring(Vector3(x,h*(0.17+j*0.31),0.17),0.27,0.26,0.35,"6473ff",4,0.55)
				beam(p,Vector3(0,h+0.55,0),0.095,CYAN,0.8)
				for j in 4:
					ring(Vector3(x*(0.22+j*0.19),h+0.12,0.15),0.14,0.13,0.22,"dafbff",4,0.95)
			"toon":
				box(base,Vector3(0.48,h,0.55),INK)
				box(base+Vector3.BACK*0.13,Vector3(0.27,h,0.41),"ff3355",0.4)
				beam(p,Vector3(0,h,0),0.33,INK)
				beam(p+Vector3.BACK*0.12,Vector3(0,h,0.12),0.21,LEMON,0.65)
				ring(p+Vector3.BACK*0.42,0.68,0.67,0.34,INK,10,0.0,0.55)
				ring(p+Vector3.BACK*0.45,0.55,0.54,0.04,LEMON,10,0.48,0.5)
			"deco":
				box(base,Vector3(0.48,h,0.55),JADE)
				for j in 3:
					box(base+Vector3((j-1)*0.16,0,0.29),Vector3(0.064,h,0.07),GOLD,0.26)
					box(p+Vector3(0,j*0.11,0),Vector3(0.56+j*0.1,0.11,0.66),GOLD if j!=1 else BRASS,0.13)
				for j in 3:
					beam(p+Vector3.UP*0.11*j,Vector3(0,h+0.11*j,0),0.086,GOLD if j!=1 else JADE,0.23)
				for j in 6:
					beam(Vector3(0,h,0.18),Vector3(s*(0.2+j*0.22),h+0.88-0.14*j,0.18),0.095,IVORY,0.25)
			"plastic":
				box(base,Vector3(0.69,h,0.57),STEEL)
				box(base+Vector3.BACK*0.28,Vector3(0.45,h,0.12),DARK)
				for j in 4:
					box(p+Vector3(0,-h*(0.16+0.23*j),0.36),Vector3(0.44,0.13,0.045),LEMON,0.3,0.4*s)
				box(p,Vector3(0.94,0.46,0.76),DARK)
				motion = FLASH
				box(p+Vector3.BACK*0.4,Vector3(0.57,0.17,0.07),AMBER,1.32)
				motion = STATIC
				for j in 2:
					beam(p+Vector3.UP*j*0.39,Vector3(0,h+j*0.39,0),0.13,STEEL)
				for j in 5:
					beam(Vector3(x*j/5,h,0),Vector3(x*(j+1)/5,h+0.38,0),0.09,AMBER,0.3)
	if kind=="deco":
		wheel(Vector3(0,h+0.18,0.33),0.39)
	return finish()
