class_name Icons
# Line icons drawn for Tile Home (24x24, white; tinted when drawn).
const P := {
	"apps": '<rect x="4" y="4" width="6" height="6" rx="1.5"/><rect x="14" y="4" width="6" height="6" rx="1.5"/><rect x="4" y="14" width="6" height="6" rx="1.5"/><rect x="14" y="14" width="6" height="6" rx="1.5"/>',
	"tasks": '<rect x="3.5" y="8" width="13" height="11.500" rx="1.800"/><path d="M7.500 8V6.300A1.800 1.800 0 0 1 9.300 4.500h9.400a1.800 1.800 0 0 1 1.800 1.800v7.900a1.800 1.800 0 0 1-1.800 1.800h-2.200"/>',
	"split": '<rect x="3.5" y="5" width="7.500" height="14" rx="1.500"/><rect x="13" y="5" width="7.500" height="14" rx="1.500"/>',
	"single": '<rect x="3.500" y="5" width="17" height="14" rx="1.800"/>',
	"max": '<path d="M14 4h6v6M20 4l-7 7M10 20H4v-6M4 20l7-7"/>',
	"close": '<path d="M6 6l12 12M18 6L6 18"/>',
	"web": '<circle cx="12" cy="12" r="8.5"/><path d="M3.5 12h17M12 3.5c5 5 5 12 0 17M12 3.5c-5 5-5 12 0 17"/>',
	"files": '<path d="M3.5 7v11a1.5 1.5 0 0 0 1.5 1.5h14a1.5 1.5 0 0 0 1.5-1.5V9A1.5 1.5 0 0 0 19 7.500h-7L10 5H5A1.500 1.500 0 0 0 3.500 6.500z"/>',
	"photo": '<rect x="3.5" y="5" width="17" height="14" rx="2"/><circle cx="8.500" cy="9.500" r="1.500"/><path d="M4 17l5-4 3 2.500 4-4.500 4.500 5"/>',
	"settings": '<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2.200"/><circle cx="9" cy="17" r="2.200"/>',
	"desktop": '<rect x="3.500" y="4.500" width="17" height="11.500" rx="1.500"/><path d="M12 16v3.500M8 19.500h8"/>',
	"power": '<path d="M12 3.500v8M7 6.500a7.500 7.500 0 1 0 10 0"/>',
	"display": '<circle cx="12" cy="12" r="4"/><path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.600 5.600l1.400 1.400M17 17l1.400 1.400M5.600 18.400l1.400-1.400M17 7l1.400-1.400"/>',
	"sound": '<path d="M4 9.500v5h3.500l4.500 4v-13l-4.500 4zM15.500 9c1.500 1.800 1.500 4.200 0 6M18 6.500c3 3.200 3 7.800 0 11"/>',
	"mute": '<path d="M4 9.500v5h3.500l4.500 4v-13l-4.500 4zM16 9.500l5 5M21 9.500l-5 5"/>',
	"net": '<rect x="9" y="3.500" width="6" height="5" rx="1"/><rect x="3.500" y="15.500" width="6" height="5" rx="1"/><rect x="14.500" y="15.500" width="6" height="5" rx="1"/><path d="M12 8.500v3.500M6.500 15.500V12h11v3.500"/>',
	"wifi": '<path d="M3 9.500c5-5 13-5 18 0M6 13c3.400-3.400 8.600-3.400 12 0M9 16.200c1.700-1.700 4.300-1.700 6 0M12 19.300v.1"/>',
	"offline": '<circle cx="12" cy="12" r="8.500"/><path d="M6 6l12 12"/>',
	"bluetooth": '<path d="M7 7.500l10 9L12 21V3l5 4.500-10 9"/>',
	"home": '<path d="M4 11l8-7 8 7v8.500h-5.500V14h-5v5.500H4z"/>',
	"look": '<path d="M12 3.500a8.500 8.500 0 1 0 0 17c1.600 0 2.200-1 1.800-2.200-.500-1.500.400-2.800 2-2.800h2.200c1.500 0 2.500-1.200 2.500-3C20.500 7.200 16.700 3.500 12 3.500z"/><path d="M8 9.500v.1M12.500 7.500v.1M7.500 14v.1M16.500 10v.1"/>',
	"share": '<circle cx="6.500" cy="12" r="2.500"/><circle cx="17" cy="6" r="2.500"/><circle cx="17" cy="18" r="2.500"/><path d="M8.700 10.800l6.100-3.500M8.700 13.200l6.100 3.500"/>',
	"gamepad": '<path d="M7.500 7h9a4.500 4.500 0 0 1 4.400 3.600l.900 4.700a2.600 2.600 0 0 1-4.600 2.100l-1.700-2.400h-7l-1.700 2.400a2.600 2.600 0 0 1-4.600-2.100l.900-4.700a4.500 4.500 0 0 1 4.400-3.600zM8.500 9.500v3.500M6.750 11.250h3.500M15 10v.1M17 12.200v.1"/>',
	"keyboard": '<rect x="3" y="6" width="18" height="12" rx="2"/><path d="M6.500 9.500v.1M10 9.500v.1M14 9.500v.1M17.500 9.500v.1M6.500 12v.1M17.500 12v.1M8.500 15h7"/>',
	"plus": '<path d="M12 5v14M5 12h14"/>',
	"clip": '<rect x="5" y="5" width="14" height="15.500" rx="2"/><path d="M9 5.500V4.500A1.500 1.500 0 0 1 10.500 3h3A1.500 1.500 0 0 1 15 4.500v1zM8.500 11h7M8.500 15h5"/>',
	"find": '<circle cx="10.5" cy="10.5" r="6"/><path d="M15 15l5 5"/>',
	"info": '<circle cx="12" cy="12" r="8.500"/><path d="M12 11v5.500M12 7.500v.1"/>',
}
static var cache := {}
static func tex(n: String) -> Texture2D:
	if not cache.has(n):
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">%s</svg>' % P[n]
		var im := Image.new()
		im.load_svg_from_string(svg, 4.0)
		im.generate_mipmaps()
		cache[n] = ImageTexture.create_from_image(im)
	return cache[n]
