extends "res://client/vehicles/sport_mesh.gd"
## Jakarta public transport, shrunk to fit the racing grid. The BRT coach
## has raised doors and a big route board. Its electric sibling has a
## dropped centre step, roof battery and distinctive swept windscreen.
const Sign := preload("res://client/vehicles/lettering.gd")
const OCEAN := Color("#124ba1")
const POOL := Color("#38deee")
const ARCTIC := Color("#ecfaff")
const MELON := Color("#ff6232")
const CANVAS := Color("#25213b")
const LIME := Color("#e0f556")
const RED := Color(1., .075, .197, 4.)
const BLUE := Color(.115, .493, 1., 4.)


func make(spec: Spec) -> ArrayMesh:
	d = spec
	if d.id == "bajaj":
		_trike()
		return build()
	shell()
	_bumper(d.sections[0].y, d.nose, -1.)
	_bumper(d.sections[-1].y, d.tail, 1.)
	match d.id:
		"trans", "metro":
			_coach(d.id == "metro")
		"angkot":
			_minibus()
		"medic":
			_rescue()
	return build()


func _board(text: String, p: Vector3, size: float, facing := -1.) -> void:
	box(p, Vector3((text.length() * 6 + 2) * size, .064 + 7 * size, .057), BLACK)
	Sign.draw(self, text, p + Vector3.BACK * (.032 * facing), size, AMBER, facing)


func _coach(electric: bool) -> void:
	var z := d.nose
	var rear := d.tail
	var h := d.roof_y
	var w := d.roof_width
	var depth := rear - z - .13
	var bottom := .927 if electric else 1.005
	var top := h - .138
	var start := z + .073
	# Roof chamfers, climate unit and the screened motor compartment.
	prism([
		Vector2(-w, top-.085), Vector2(w, top-.085), Vector2(w, h-.047),
		Vector2(w-.096, h), Vector2(-w+.096, h), Vector2(-w, h-.047),
	], start, depth, ARCTIC)
	box(Vector3(0, (bottom+top)*.5, .01), Vector3(2*w,top-bottom,depth), TRIM)
	box(Vector3(0., h+.067, 1.12), Vector3(1.402,.135,1.17), ARCTIC)
	for i in 6:
		box(Vector3(0.,h+.137,.848+.107*i),Vector3(1.078,.014,.052),EDGE)
	box(Vector3(0.,1.362,rear-.025),Vector3(1.568,.503,.09),GLASS)
	box(Vector3(0.,.761,rear+.043),Vector3(1.263,.33,.098),TRIM)
	for i in 5:
		box(Vector3(0.,.642+i*.059,rear+.093),Vector3(1.236,.018,.024),EDGE)
	_plate(Vector3(0.,.427,rear+.045))
	_board("6M  BLOK M" if electric else "1  KOTA", Vector3(0.,h-.286,z-.061),.027)
	_board("6M" if electric else "1",Vector3(-.512,h-.32,rear+.019),.031,1.)
	# Panoramic black mask and raked windscreen on the low-floor model.
	var windshield := Vector3(0.,1.326,z-.039)
	var tilt := Basis(Vector3.RIGHT,.105 if electric else .033)
	box(windshield, Vector3(w*1.871,1.262,.116),BLACK,tilt)
	box(windshield + Vector3.FORWARD*.064,Vector3(w*1.764,.913,.044),GLASS,tilt)
	box(Vector3(0.,.758,z-.093),Vector3(1.554,.211,.182),PAINT)
	box(Vector3(0.,.419,z-.139),Vector3(.79,.137,.096),BLACK)
	box(Vector3(0.,.458,z-.193),Vector3(.357,.112,.025),Color("#ffd343"))
	var panes := 7 if electric else 8
	var pitch := (depth-.12)/panes
	for s: float in [-1.,1.]:
		var out := Vector3.RIGHT*s
		var band := Vector3(s*(w+.018),1.521 if electric else 1.583,.036)
		box(band, Vector3(.06,.945,depth-.086),BLACK)
		for j in panes:
			var p := Vector3(s*(w+.05),band.y,start+.06+pitch*(.5+j))
			box(p,Vector3(.032,.83,pitch-.044),GLASS)
			box(p + out*.019 + Vector3.UP*.226,Vector3(.02,.035,pitch-.044),TRIM)
			box(p + out*.018 + Vector3.DOWN*.385,Vector3(.021,.026,pitch-.044),POOL)
		var under := Vector3(s*(w+.039),1.056,.019)
		box(under,Vector3(.038,.095,depth-.16),OCEAN if electric else ARCTIC)
		if electric:
			# Blue wave band running up from the rear arch.
			var a := Vector3(s*.983,.422,.299)
			var b := Vector3(s*.978,.945,1.378)
			var c := Vector3(s*.961,.989,1.921)
			beam(a,b,.057,.144,OCEAN)
			beam(b,c,.053,.144,OCEAN)
			beam(a+Vector3.UP*.121,b+Vector3.UP*.121,.068,.063,POOL)
			beam(Vector3(.852*s,h+.003,-1.417),Vector3(.852*s,h+.003,1.669),.108,.108,OCEAN)
		else:
			for j in 3:
				var stripe := Vector3(s*1.022,.401+.116*j,.058)
				beam(stripe,stripe+Vector3(0,.333,.948),.054,.066,POOL if j == 1 else ARCTIC)
		# Both panes swing with the folding doors.
		joint = door_joint(s)
		var low := .205 if electric else .618
		var span := top-low-.048
		var center := .5*(d.hinge.y+d.door_end)
		var width := .5*(d.door_end-d.hinge.y)
		for j in 2:
			var p := Vector3((w+.073)*s,low+span*.5,center + (j-.5)*width)
			box(p,Vector3(.086,span,width-.014),BLACK)
			box(p+out*.042,Vector3(.036,span-.144,width-.084),GLASS)
			box(p+out*.059+Vector3.DOWN*(span*.5-.068), Vector3(.026,.05,width-.074),LIME)
		joint = Joint.FIXED
		var arm := Vector3(s*(w+.236),1.512,z-.153)
		beam(Vector3(.786*s,h-.285,z-.054),arm+Vector3.UP*.13,.064,.059,BLACK)
		box(arm,Vector3(.186,.397,.127),OCEAN if electric else PAINT)
		box(arm+Vector3.BACK*.069,Vector3(.163,.341,.026),METAL)
		var blade := Vector3(.73*s,.922,z-.191)
		beam(blade,blade+Vector3(-.537*s,.09,0.),.019,.024,TRIM)
		if electric:
			var p := Vector3(.613*s,.61,z-.169)
			beam(p,Vector3(s*.815,.644,z+.027),.09,.197,BLACK)
			beam(p+Vector3.FORWARD*.031,Vector3(s*.821,.696,z-.02),.077,.045,LAMP)
			beam(p,Vector3(.525*s,.397,z-.126),.055,.041,LAMP)
		else:
			box(Vector3(.663*s,.551,z-.064),Vector3(.42,.214,.119),TRIM)
			for j in 2:
				_lamp(Vector3(s*(.564+.192*j),.556,z-.135),.086,LAMP if not j else AMBER)
		# Red stacked markers up the rear.
		for j in 4:
			var lamp := Vector3(s*(w-.142),.613+j*.197,rear+.077)
			box(lamp,Vector3(.142,.209,.084),TRIM)
			box(lamp+Vector3.BACK*.045,Vector3(.107,.144,.041),AMBER if j == 1 else TAIL)
		box(Vector3(s*(w-.166),h-.187,rear+.026),Vector3(.194,.072,.081),TAIL)
	_lamp(Vector3(0,.745,z-.189),.066,BLUE,PALE)


func _minibus() -> void:
	cabin()
	_intake(.388,.438,.263,.401,4)
	_board("JAK 24",Vector3(0.,1.786,-1.317),.024)
	_plate(Vector3(0.,.621,d.tail+.066))
	box(Vector3(0.,.919,d.tail+.036),Vector3(1.555,.112,.119),OCEAN)
	box(Vector3(0.,.889,d.nose-.063),Vector3(.847,.069,.133),OCEAN)
	box(Vector3(0.,.715,d.nose-.057),Vector3(.888,.122,.128),METAL)
	for s: float in [-1.,1.]:
		var head := Vector3(.546*s,.742,d.nose-.086)
		box(head,Vector3(.349,.275,.141),TRIM)
		box(head+Vector3.FORWARD*.076,Vector3(.291,.213,.033),LAMP)
		var end := Vector3(.649*s,.758,d.tail+.053)
		box(end,Vector3(.182,.542,.086),TAIL)
		box(end+Vector3.BACK*.052,Vector3(.147,.082,.027),AMBER)
		# Low belt stripe and a squared sliding door.
		box(Vector3(.894*s,1.021,0.),Vector3(.06,.054,3.531),POOL)
		beam(Vector3(.898*s,1.118,.822),Vector3(.756*s,1.723,.851),.09,.064,TRIM)
		box(Vector3(.897*s,.609,.799),Vector3(.044,.817,.023),TRIM)
		_handle(s,.663,1.048)
		joint = door_joint(s)
		var start := Vector3(.883*s,.342,-.539)
		beam(start,start+Vector3(0,.433,.879),.057,.177,OCEAN)
		beam(start+Vector3.BACK*.202,start+Vector3(0,.326,1.082),.052,.093,POOL)
		joint = Joint.FIXED
	_exhaust(Vector3(.471,.284,d.tail+.068),.798)


func _trike() -> void:
	# Canvas cab, passenger bench and an exposed steering fork.
	var front := d.nose
	var rear := d.tail
	box(Vector3(0.,.336,.164),Vector3(1.268,.174,2.013),BLACK)
	box(Vector3(0.,.472,-.098),Vector3(1.34,.109,1.053),PAINT)
	box(Vector3(0.,.668,.863),Vector3(1.421,.611,1.034),PAINT)
	box(Vector3(0.,.999,.836),Vector3(1.377,.116,.662),TRIM)
	box(Vector3(0.,1.141,1.131),Vector3(1.315,.446,.141),TRIM)
	# Arched tarpaulin with an oval rear window.
	prism([Vector2(-.79,1.716),Vector2(.79,1.716),Vector2(.735,1.821),
		Vector2(.559,1.884),Vector2(-.559,1.884),Vector2(-.735,1.821)],-.941,2.33,CANVAS)
	box(Vector3(0.,1.325,1.332),Vector3(1.461,.901,.12),CANVAS)
	oval(Vector3(0.,1.409,rear-.016),Vector3(.521,.192,.029),GLASS)
	var upright := Basis(Vector3.RIGHT,.302)
	box(Vector3(0.,1.283,-1.033),Vector3(1.169,.911,.074),BLACK,upright)
	box(Vector3(0.,1.309,-1.073),Vector3(1.071,.726,.039),GLASS,upright)
	beam(Vector3(.475,1.021,-1.216),Vector3(-.241,1.20,-1.16),.033,.033,TRIM)
	# Rounded nose and amber markers.
	oval(Vector3(0.,.804,-1.098),Vector3(.612,.301,.326),PAINT,12,6)
	joint = Joint.HOOD
	oval(Vector3(0.,.816,-1.319),Vector3(.397,.197,.152),PAINT)
	_lamp(Vector3(0.,.822,front-.033),.168,LAMP,TRIM)
	joint = Joint.FIXED
	box(Vector3(0.,.878,-.611),Vector3(.715,.078,.085),TRIM)
	beam(Vector3(0.,.383,-.892),Vector3(0.,.875,-.633),.068,.068,METAL)
	for s: float in [-1.,1.]:
		var p := Vector3(.613*s,.514,-.78)
		beam(p,Vector3(.679*s,1.773,-.84),.064,.044,TRIM)
		beam(Vector3(.719*s,.646,1.176),Vector3(.756*s,1.789,.926),.078,.115,CANVAS)
		beam(Vector3(.188*s,.307,-1.026),Vector3(.211*s,.661,-.954),.055,.071,METAL)
		beam(Vector3(.476*s,.919,-1.19),Vector3(.779*s,1.178,-1.013),.031,.034,BLACK)
		oval(Vector3(.781*s,1.186,-1.017),Vector3(.11,.122,.045),TRIM)
		_lamp(Vector3(.428*s,.856,-1.328),.084,AMBER)
		_lamp(Vector3(.562*s,.675,rear-.019),.126,TAIL,BLACK)
		box(Vector3(.721*s,.819,.9),Vector3(.145,.107,.738),PAINT)
		joint = door_joint(s)
		box(Vector3(.624*s,.686,-.111),Vector3(.048,.314,.84),PAINT)
		box(Vector3(.628*s,.822,-.111),Vector3(.053,.065,.84),METAL)
		joint = Joint.FIXED
	for j in 3:
		box(Vector3(0.,.787+.06*j,rear-.019),Vector3(.643,.027,.026),TRIM)
	joint = Joint.BUMPER
	box(Vector3(0.,.428,rear),Vector3(1.508,.164,.127),METAL)
	joint = Joint.FIXED
	_plate(Vector3(0.,.581,rear+.041))


func _rescue() -> void:
	cabin()
	var z := d.nose
	var rear := d.tail
	_intake(.407,.523,.38,.521,5)
	_plate(Vector3(0.,.562,rear+.059))
	# A graphic heartbeat mark and a roof light bar.
	box(Vector3(0.,2.094,-1.182),Vector3(1.434,.144,.276),TRIM)
	box(Vector3(0.,1.443,rear+.037),Vector3(1.749,1.074,.114),PALE)
	box(Vector3(0.,1.073,rear+.092),Vector3(.028,1.844,.039),TRIM)
	box(Vector3(0.,.811,rear+.124),Vector3(1.773,.127,.026),MELON)
	for s: float in [-1.,1.]:
		var p := Vector3(s*.657,.742,z-.089)
		box(p,Vector3(.351,.303,.113),TRIM)
		box(p+Vector3.FORWARD*.059,Vector3(.296,.242,.031),LAMP)
		box(Vector3(.428*s,2.133,-1.196),Vector3(.553,.143,.326),RED if s > 0 else BLUE)
		box(Vector3(.445*s,1.416,rear+.106),Vector3(.709,.572,.084),GLASS)
		box(Vector3(.768*s,1.026,rear+.09),Vector3(.156,.522,.066),TAIL)
		box(Vector3(.459*s,1.855,rear+.098),Vector3(.508,.091,.048),BLUE if s > 0 else RED)
		var base := Vector3(.932*s,1.472,.74)
		box(base, Vector3(.089,.892,2.715),PALE)
		box(base+Vector3(.049*s,0.,0.),Vector3(.053,.651,2.409),OCEAN)
		var pulse := [Vector2(-1,0),Vector2(-.435,0),Vector2(-.205,.226),
			Vector2(.013,-.228),Vector2(.216,.104),Vector2(.339,0),Vector2(1,0)]
		for i in range(1,pulse.size()):
			var a := base+Vector3(.086*s,pulse[i-1].y,pulse[i-1].x)
			var b := base+Vector3(.086*s,pulse[i].y,pulse[i].x)
			beam(a,b,.028,.031,LAMP)
		box(Vector3(s*.953,.817,.38),Vector3(.077,.106,3.116),MELON)
