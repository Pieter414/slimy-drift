extends "res://client/vehicles/car_mesh.gd"
## Machines from three different eras of questionable engineering.
const STONE := Color("#968573")
const SLATE := Color("#564862")
const CORD := Color("#ffd58a")
const BARK := Color("#915034")
const BONE := Color("#fff2cc")
const TUSK := Color("#ffdca7")
const HIDE := Color("#ef8650")
const TURQUOISE := Color("#31e2da")
const ENAMEL := Color("#edfaf7")
const INDIGO := Color("#664dba")


func make(spec: Spec) -> ArrayMesh:
	d = spec
	match d.id:
		"flint":
			_cart()
		"fridge":
			_freezer()
		"loo":
			_porcelain()
	return build()


func _cart() -> void:
	# Two log runners crossed by exposed axles. A woolly, tusked
	# radiator mascot and a tied-hide canopy mounted on four poles.
	for axle: float in [d.wheel_z.x, d.wheel_z.y]:
		box(Vector3(0.,.491,axle),Vector3(1.793,.154,.179),BARK)
	for i in 6:
		box(Vector3(0.,.497,-.675+.265*i),Vector3(1.707,.158,.249),
			BARK if i%2 else Color("#b8693a"), Basis(Vector3.BACK,.01*cos(i)))
	for s: float in [-1.,1.]:
		var runner := Vector3(s*.571,.673,0.)
		box(runner,Vector3(.224,.231,3.795),BARK)
		for axle: float in [-1.693,-1.339,.851,1.462]:
			box(runner + Vector3.BACK*axle,Vector3(.247,.271,.074),CORD)
		var p := Vector3(s*.736,.726,0.)
		beam(p+Vector3.FORWARD*.667, Vector3(.701*s,1.817,-.864),.085,.097,BARK)
		beam(p+Vector3.BACK*.678, Vector3(.732*s,1.824,.973),.096,.103,BARK)
		beam(p+Vector3.FORWARD*.643, p+Vector3.BACK*.624,.121,.256,PAINT)
		joint = door_joint(s)
		box(Vector3(.821*s,.845,0.), Vector3(.119,.383,1.422),PAINT)
		box(Vector3(.821*s,1.036,0.), Vector3(.136,.077,1.457),BARK)
		for j in [-1,1]:
			box(Vector3(.821*s,1.027,.531*j),Vector3(.158,.132,.06),CORD)
		joint = Joint.FIXED
		# Wrap the ivory tips around glowing amber headlights.
		var cheek := Vector3(s*.33,.941,-1.731)
		var knee := Vector3(s*.464,.828,-1.956)
		beam(cheek, knee,.135,.13,TUSK)
		beam(knee,Vector3(s*.508,1.055,-2.197),.078,.075,BONE)
		_lamp(Vector3(.567*s,1.053,-1.758),.129,AMBER,SLATE)
		box(Vector3(.411*s,.959,1.562),Vector3(.119,.133,.30),BARK)
		oval(Vector3(.414*s,1.051,1.687),Vector3(.142,.151,.126),TAIL,8,4)
		for j in 4:
			var p1 := Vector3(.835*s,1.821,.531*j-.999)
			var p2 := p1 + Vector3.BACK*(.514 if j != 3 else .406)
			var p3 := p1.lerp(p2,.528)+Vector3.DOWN*(.175+.061*cos(2*j))
			face([p1,p2,p3],Vector3.RIGHT*s,PAINT)
			face([p1,p2,p3],Vector3.LEFT*s,HIDE)
		for end: float in [-.917,.936]:
			box(Vector3(.723*s,1.745,end),Vector3(.153,.104,.147),CORD)
		# A cut-stone comb above each roller, matching the irregular wheel facets.
		for z: float in [-1.361,1.316]:
			oval(Vector3(.716*s,1.037,z),Vector3(.292,.087,.424),STONE,9,4)
	box(Vector3(0.,.971,-1.458),Vector3(1.291,.133,.394),BARK)
	joint = Joint.HOOD
	oval(Vector3(0.,1.022,-1.648),Vector3(.419,.355,.309),PAINT,10,5)
	oval(Vector3(0.,.998,-1.903),Vector3(.242,.222,.129),HIDE,9,5)
	for s: float in [-1.,1.]:
		oval(Vector3(.109*s,1.021,-2.011),Vector3(.048,.071,.027),SLATE,7,4)
		oval(Vector3(.154*s,1.215,-1.883),Vector3(.062,.056,.031),BLACK,8,4)
		oval(Vector3(.159*s,1.233,-1.907),Vector3(.017,.019,.011),LAMP,6,3)
	joint = Joint.BUMPER
	box(Vector3(0.,.539,1.831),Vector3(1.563,.225,.176),BARK)
	for s: float in [-1.,1.]:
		oval(Vector3(.821*s,.537,1.828),Vector3(.139,.163,.134),STONE,7,4)
	joint = Joint.FIXED
	prism([Vector2(-.879,1.796),Vector2(.879,1.796),Vector2(.794,1.881),
		Vector2(.17,1.961),Vector2(-.08,1.972),Vector2(-.797,1.867)],-.999,2.011,PAINT)
	box(Vector3(0.,.819,.691),Vector3(1.357,.417,.228),HIDE)
	box(Vector3(0.,1.511,.809),Vector3(.456,.246,.134),GLASS)
	for s: float in [-1.,1.]:
		beam(Vector3(.204*s,1.562,.818),Vector3(.283*s,1.824,.856),.034,.031,CORD)
	# Jagged tooth fringe under the sunshade.
	for j in 9:
		var p := Vector3((j-4)*.178,1.837,-1.003)
		face([p+Vector3.LEFT*.085,p+Vector3.RIGHT*.085,p+Vector3.DOWN*(.117+.054*sin(j))],
			Vector3.FORWARD,BONE if j%2 else TUSK)
	_plate(Vector3(0.,.583,1.965))


func _porcelain() -> void:
	# Shaped ceramic bowl with a raised lid behind the co-driver.
	box(Vector3(0.,.303,0.),Vector3(1.208,.231,1.882),INDIGO)
	oval(Vector3(0.,.537,-.079),Vector3(.497,.381,.675),ENAMEL)
	oval(Vector3(0.,.758,-.16),Vector3(.647,.234,.85),PAINT,14,6)
	oval(Vector3(0.,.927,-.186),Vector3(.673,.101,.866),ENAMEL,16,6)
	oval(Vector3(0.,.973,-.185),Vector3(.494,.062,.669),TURQUOISE,14,6)
	box(Vector3(0.,1.261,.844),Vector3(1.087,.882,.416),PAINT)
	box(Vector3(0.,1.717,.844),Vector3(1.155,.112,.463),ENAMEL)
	box(Vector3(.396,1.59,1.074),Vector3(.187,.059,.081),METAL)
	oval(Vector3(0.,1.853,.871),Vector3(.108,.077,.104),METAL)
	# Dual exhausts doubling as plumbing, and a pair of toilet paper wings.
	for s: float in [-1.,1.]:
		var p := Vector3(s*.49,.532,.757)
		beam(p,Vector3(s*.436,.368,.973),.129,.142,METAL)
		_exhaust(Vector3(s*.436,.334,1.018))
		box(Vector3(s*.635,.432,-.056),Vector3(.062,.124,.862),PAINT)
		joint = door_joint(s)
		box(Vector3(s*.625,.621,-.027),Vector3(.091,.212,.593),PAINT)
		var roll := Vector3(s*.713,.716,.022)
		oval(roll,Vector3(.146,.18,.169),ENAMEL,12,6)
		ring(roll+Vector3.RIGHT*.149*s,Vector3.UP*.076,Vector3.BACK*(.073*s),0.,TRIM)
		box(roll+Vector3(0.,-.186,.127),Vector3(.17,.274,.026),ENAMEL,Basis(Vector3.RIGHT,-.235))
		joint = Joint.FIXED
		_lamp(Vector3(s*.388,.646,-.871),.132,LAMP,TRIM)
		_lamp(Vector3(s*.382,1.036,1.056),.111,TAIL,TRIM)
	joint = Joint.HOOD
	box(Vector3(0.,.711,-1.048),Vector3(.605,.164,.204),PAINT)
	box(Vector3(0.,.727,-1.157),Vector3(.454,.105,.031),GLASS)
	joint = Joint.BUMPER
	box(Vector3(0.,.256,1.043),Vector3(1.264,.182,.151),INDIGO)
	joint = Joint.FIXED
	_plate(Vector3(0.,.633,1.081))


func _freezer() -> void:
	# Twin storage doors open outwards during slides, exposing the shelves.
	var front := Vector3(0.,1.136,-.772)
	var rear := Vector3(0.,1.181,.824)
	box(Vector3(0.,.375,0.),Vector3(1.408,.188,2.247),BLACK)
	box(Vector3(0.,1.162,.018),Vector3(.947,1.712,1.562),ENAMEL)
	box(Vector3(0.,2.016,.031),Vector3(1.451,.102,1.625),PAINT)
	box(front,Vector3(1.437,1.724,.166),PAINT)
	box(rear,Vector3(1.447,1.729,.139),PAINT)
	box(front+Vector3.FORWARD*.103,Vector3(1.275,.467,.127),TRIM)
	box(front+Vector3.FORWARD*.172,Vector3(1.189,.394,.032),GLASS)
	box(front+Vector3.UP*.344,Vector3(1.441,.041,.187),BLACK)
	# Rear condenser and a rounded retro pull handle.
	box(rear+Vector3.BACK*.082,Vector3(.724,1.29,.078),TRIM)
	for k in 9:
		box(rear+Vector3(0.,-.525+k*.132,.142),Vector3(.602,.034,.068),EDGE)
	for s: float in [-1.,1.]:
		var x := s*.579
		for j in 3:
			var y := .577+.441*j
			box(Vector3(x,y,0.),Vector3(.273,.055,1.388),METAL)
			for k in 3:
				var p := Vector3(x,y+.162,-.404+k*.407)
				box(p,Vector3(.226,.272,.24),[TURQUOISE,Color("#ff8553"),PALE][(k+j)%3])
				box(p+Vector3.UP*.146,Vector3(.183,.061,.164),PALE)
		joint = door_joint(s)
		box(Vector3(.739*s,1.262,0.),Vector3(.121,1.506,1.483),PAINT)
		box(Vector3(.679*s,1.263,0.),Vector3(.031,1.438,1.388),ENAMEL)
		box(Vector3(.805*s,1.43,0.),Vector3(.023,.047,1.489),TRIM)
		box(Vector3(.855*s,1.067,.541),Vector3(.064,.463,.063),METAL)
		for edge: float in [-1.,1.]:
			box(Vector3(.817*s,1.067+edge*.215,.541),Vector3(.104,.059,.068),METAL)
		# Notes pinned up with two different magnets.
		_note(Vector3(.802*s,1.747,-.331),s,Color("#ffde64"),.134)
		_note(Vector3(.802*s,1.657,.178),s,ENAMEL,-.328)
		joint = Joint.FIXED
		var p := Vector3(s*.475,.584,-1.158)
		_lamp(p,.121,LAMP,TRIM)
		_lamp(Vector3(s*.527,.615,.931),.137,TAIL,BLACK)
		beam(Vector3(.476*s,1.599,-.899),Vector3(.476*s,1.898,-.899),.081,.061,METAL)
	joint = Joint.HOOD
	box(Vector3(0.,.621,-.973),Vector3(1.347,.492,.401),PAINT)
	box(Vector3(0.,.685,-1.187),Vector3(.606,.178,.056),TRIM)
	for j in 4:
		box(Vector3(0.,.628+j*.039,-1.219),Vector3(.531,.018,.038),METAL)
	joint = Joint.BUMPER
	box(Vector3(0.,.393,1.123),Vector3(1.364,.177,.183),METAL)
	joint = Joint.FIXED
	_plate(Vector3(0.,.394,1.203))


func _note(p: Vector3, s: float, paper: Color, angle: float) -> void:
	var frame := Basis(Vector3.RIGHT,angle)
	box(p,Vector3(.025,.274,.254),paper,frame)
	for j in 3:
		box(p+frame*Vector3(.014*s,.036-.05*j,-.013),
			Vector3(.011,.017,.184-.016*j),SLATE,frame)
	oval(p + frame*Vector3(.025*s,.099,.027),Vector3(.021,.053,.053),INDIGO,7,4)
