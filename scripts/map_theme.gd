extends RefCounted

const GOLD := Color("edc984")
const IVORY := Color("f8ecd5")
const SAGE := Color("acd9bc")
const CORAL := Color("f0a07e")

static func create() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 17
	theme.set_color("font_color","Label",IVORY)
	for state in ["normal","hover","pressed","disabled","focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("2c403b") if state == "normal" else Color("415849")
		if state == "disabled": style.bg_color = Color("212f2b")
		style.border_color = Color("576a5e") if state in ["normal","disabled"] else GOLD
		style.set_border_width_all(1)
		style.set_corner_radius_all(3)
		style.set_content_margin_all(10)
		style.content_margin_left = 14
		style.content_margin_right = 14
		theme.set_stylebox(state,"Button",style)
		var tint := IVORY if state == "normal" else GOLD
		if state == "disabled": tint = Color("a6afa5")
		theme.set_color("font_color" if state == "normal" else "font_" + state + "_color","Button",tint)
	return theme
