class_name StoryGlobeLand
extends RefCounted
## Coarse continent outlines for the story map's low-poly globe
## (StoryMapView): each a polygon of (longitude, latitude) points in
## degrees, a few dozen points per continent, so the globe reads as Earth at
## a glance without detail it couldn't draw anyway. Hand-approximated,
## presentation only. Past ±StoryMapView's ice latitude is ice. The globe
## draws them from a baked map: rerun tools/generate_story_globe.tscn after
## changing one.

const OUTLINES := [
	# North America (Alaska to Panama).
	[Vector2(-168, 66), Vector2(-156, 71), Vector2(-140, 70), Vector2(-120, 70), Vector2(-95, 72),
		Vector2(-80, 73), Vector2(-75, 63), Vector2(-62, 59), Vector2(-56, 52), Vector2(-60, 46),
		Vector2(-66, 44), Vector2(-70, 42), Vector2(-74, 40), Vector2(-76, 35), Vector2(-81, 31),
		Vector2(-80, 26), Vector2(-81, 25), Vector2(-83, 29), Vector2(-90, 30), Vector2(-97, 27),
		Vector2(-97, 21), Vector2(-91, 19), Vector2(-90.4, 21.2), Vector2(-86.6, 21.6), Vector2(-87.5, 18),
		Vector2(-88, 16), Vector2(-83, 15),
		Vector2(-83, 10), Vector2(-79, 9), Vector2(-77, 8), Vector2(-80, 7), Vector2(-86, 11),
		Vector2(-92, 14), Vector2(-105, 20), Vector2(-110, 24), Vector2(-112, 30), Vector2(-117, 32),
		Vector2(-121, 35), Vector2(-124, 40), Vector2(-124, 48), Vector2(-130, 55), Vector2(-140, 60),
		Vector2(-150, 61), Vector2(-158, 58), Vector2(-165, 61)],
	# Greenland.
	[Vector2(-52, 60), Vector2(-43, 60), Vector2(-22, 70), Vector2(-18, 77), Vector2(-25, 82),
		Vector2(-45, 83), Vector2(-62, 81), Vector2(-70, 77), Vector2(-56, 70)],
	# Cuba and Hispaniola.
	[Vector2(-85, 21.8), Vector2(-84.5, 22.4), Vector2(-82.3, 23.3), Vector2(-80, 23.3), Vector2(-74, 20),
		Vector2(-77, 19.8), Vector2(-82, 21.5)],
	# Cape Verde.
	[Vector2(-25.5, 17.2), Vector2(-22.6, 16.8), Vector2(-22.6, 14.6), Vector2(-24.6, 14.6)],
	[Vector2(-74.5, 19.8), Vector2(-69, 19.8), Vector2(-68.5, 18.4), Vector2(-74.5, 18.2)],
	# South America.
	[Vector2(-77, 8), Vector2(-72, 12), Vector2(-62, 11), Vector2(-52, 5), Vector2(-50, 0),
		Vector2(-44, -2), Vector2(-35, -5), Vector2(-34.7, -7.2), Vector2(-37, -12), Vector2(-39, -15), Vector2(-40, -20),
		Vector2(-42, -23.5), Vector2(-48, -26), Vector2(-53, -34), Vector2(-58, -38), Vector2(-62, -39),
		Vector2(-65, -42), Vector2(-68, -50), Vector2(-68, -55), Vector2(-74, -53), Vector2(-75, -46),
		Vector2(-73, -37), Vector2(-71, -30), Vector2(-70, -18), Vector2(-76, -14), Vector2(-81, -6),
		Vector2(-80, -1), Vector2(-78, 2)],
	# Africa.
	[Vector2(-17, 21), Vector2(-13, 28), Vector2(-10, 30), Vector2(-6, 35.8), Vector2(0, 35.8),
		Vector2(10, 37), Vector2(11, 33), Vector2(20, 31), Vector2(25, 32), Vector2(32, 31.5),
		Vector2(34, 28), Vector2(38, 18), Vector2(43, 12), Vector2(51, 11.5), Vector2(48, 5),
		Vector2(40, -3), Vector2(40, -15), Vector2(35, -24), Vector2(32, -29), Vector2(27, -34),
		Vector2(20, -35), Vector2(18, -32), Vector2(12, -17), Vector2(13, -6), Vector2(9, 1),
		Vector2(9, 4), Vector2(4, 6), Vector2(-4, 5), Vector2(-8, 4.5), Vector2(-13, 8), Vector2(-17, 14)],
	# The Dragon Clan's island, where Crete is (drawn a little bigger).
	[Vector2(23.4, 35.6), Vector2(24.9, 36.1), Vector2(26.4, 35.6), Vector2(26.2, 34.6), Vector2(24.8, 34.3),
		Vector2(23.5, 34.7)],
	# Madagascar.
	[Vector2(44, -25), Vector2(47, -16), Vector2(50, -12), Vector2(50, -16), Vector2(47, -25.5)],
	# Eurasia (Iberia round to Siberia, India and South-East Asia).
	[Vector2(-9.5, 37), Vector2(-9.5, 43), Vector2(-2, 43.5), Vector2(-1.5, 46), Vector2(-4.5, 48.5),
		Vector2(2, 51), Vector2(5, 53), Vector2(8, 54), Vector2(8, 57), Vector2(10.5, 57.5),
		Vector2(10, 54.5), Vector2(14, 54), Vector2(21, 55), Vector2(23, 59.5), Vector2(29, 60),
		Vector2(22, 60.5), Vector2(25, 65.5), Vector2(21, 63), Vector2(17.5, 60.5), Vector2(19, 59.5),
		Vector2(16, 56), Vector2(12.5, 56), Vector2(11, 59), Vector2(5, 59), Vector2(5, 62),
		Vector2(14, 67.5), Vector2(25, 71), Vector2(41, 67), Vector2(44, 68.5), Vector2(60, 69.5),
		Vector2(70, 73), Vector2(80, 73), Vector2(100, 77), Vector2(115, 74), Vector2(140, 72),
		Vector2(160, 70), Vector2(180, 69), Vector2(180, 65), Vector2(163, 60), Vector2(156, 51),
		Vector2(155, 57), Vector2(141, 59), Vector2(137, 54), Vector2(141, 52), Vector2(135, 43),
		Vector2(129, 41), Vector2(129, 35), Vector2(126, 34.5), Vector2(126, 38), Vector2(121, 40),
		Vector2(118, 39), Vector2(122, 37), Vector2(119, 35), Vector2(122, 31), Vector2(121, 28),
		Vector2(117, 23.5), Vector2(110, 21), Vector2(108, 21.5), Vector2(106, 18), Vector2(109, 12),
		Vector2(105, 9), Vector2(101, 13), Vector2(100, 9), Vector2(103.5, 1.5), Vector2(100, 4),
		Vector2(98.5, 8), Vector2(98, 15), Vector2(94, 17), Vector2(92, 22), Vector2(88, 22),
		Vector2(86, 20), Vector2(80, 15), Vector2(80, 10), Vector2(77, 8), Vector2(74, 14),
		Vector2(72.5, 21), Vector2(68, 23.5), Vector2(66, 25), Vector2(57, 25.5), Vector2(56.5, 27),
		Vector2(51, 29.5), Vector2(48, 30), Vector2(51, 25), Vector2(56, 26.5), Vector2(57, 23),
		Vector2(59.5, 22.5), Vector2(55, 17), Vector2(52, 16), Vector2(45, 13), Vector2(43, 13),
		Vector2(39, 21), Vector2(35, 28), Vector2(34.5, 31.5), Vector2(36, 36), Vector2(30, 36.5),
		Vector2(26.5, 38.5), Vector2(26, 40.5), Vector2(23, 40), Vector2(22, 37), Vector2(21, 39),
		Vector2(19.5, 42), Vector2(13.5, 45.5), Vector2(12.5, 44), Vector2(16, 41.5), Vector2(18.5, 40),
		Vector2(16, 38), Vector2(15.5, 40), Vector2(12, 42), Vector2(10, 44), Vector2(6, 43),
		Vector2(3, 43), Vector2(3, 41.5), Vector2(0, 39.5), Vector2(-0.5, 38), Vector2(-2, 36.7),
		Vector2(-5.5, 36)],
	# Great Britain and Ireland.
	[Vector2(-5.5, 50), Vector2(1.5, 51), Vector2(1.7, 52.7), Vector2(0, 53.5), Vector2(-1.5, 55.5),
		Vector2(-2, 57.5), Vector2(-3, 58.6), Vector2(-5, 58.5), Vector2(-6, 56.5), Vector2(-5, 55),
		Vector2(-3, 54), Vector2(-4.5, 53.3), Vector2(-4, 52), Vector2(-5.2, 51.7)],
	[Vector2(-6, 52), Vector2(-6, 54.5), Vector2(-8, 55.2), Vector2(-10, 54), Vector2(-10, 51.6)],
	# Japan.
	[Vector2(130, 31), Vector2(132, 33.5), Vector2(135, 33.5), Vector2(140, 35), Vector2(141, 38),
		Vector2(142, 40), Vector2(141.5, 41.5), Vector2(140, 40.5), Vector2(139.5, 38), Vector2(136.5, 36.5),
		Vector2(133, 35.5), Vector2(130.5, 34)],
	# Borneo, Sumatra, New Guinea (the big islands only).
	[Vector2(109, 1.5), Vector2(111, 3), Vector2(117, 7), Vector2(119, 5), Vector2(116, -3.5), Vector2(110, -3)],
	[Vector2(95, 5.5), Vector2(98, 4), Vector2(104, -1), Vector2(106, -6), Vector2(102, -4), Vector2(96, 2)],
	[Vector2(131, -1), Vector2(141, -2.5), Vector2(150, -10), Vector2(141, -9), Vector2(137, -5)],
	# Australia.
	[Vector2(114, -22), Vector2(122, -17), Vector2(126, -14), Vector2(130, -12), Vector2(136, -12),
		Vector2(136, -15), Vector2(140, -17.5), Vector2(142, -10.7), Vector2(146, -19), Vector2(153, -25),
		Vector2(153, -29), Vector2(150, -37.5), Vector2(146, -39), Vector2(141, -38), Vector2(138, -35),
		Vector2(136, -35), Vector2(131, -31.5), Vector2(124, -33.5), Vector2(115, -34.5), Vector2(115, -30)],
]

## Carved back out (inland seas big enough to see): Hudson Bay, the Black
## Sea, the Caspian.
const HOLES := [
	[Vector2(-95, 59), Vector2(-87, 55), Vector2(-80, 51.5), Vector2(-77, 56), Vector2(-78, 62),
		Vector2(-86, 64), Vector2(-94, 62)],
	[Vector2(28, 41.5), Vector2(28, 46), Vector2(33, 46), Vector2(39, 47), Vector2(41.5, 41.5), Vector2(35, 42)],
	[Vector2(47, 37), Vector2(49, 46.5), Vector2(53, 47), Vector2(54, 40), Vector2(53, 37)],
]


static var _outlines: Array[PackedVector2Array] = []
static var _holes: Array[PackedVector2Array] = []


## Is (lat, lon) in degrees on land?
static func is_land(lat: float, lon: float) -> bool:
	if _outlines.is_empty():
		for o: Array in OUTLINES:
			_outlines.append(PackedVector2Array(o))
		for h: Array in HOLES:
			_holes.append(PackedVector2Array(h))
	var p := Vector2(lon, lat)
	for h in _holes:
		if Geometry2D.is_point_in_polygon(p, h):
			return false
	for o in _outlines:
		if Geometry2D.is_point_in_polygon(p, o):
			return true
	return false
