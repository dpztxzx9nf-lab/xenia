extends RefCounted
## The measures and the coats of every wild animal, for wild_body.gd to draw and wild_rig.gd to move.
## All of them are shares of the height at the withers, `tall`, which is in metres, as a field guide
## gives it. An animal faces -z with its feet on y = 0. "like" takes over whatever is not named again.

const PLAIN := {
	"tall": 0.95, "long": 1.08, "deep": 0.46, "wide": 0.165, "tuck": 0.86, "loin": 0.92, "croup": 1.0, "hump": 0.0, "sag": 0.0,
	"neck": 0.42, "neck_up": 0.95, "neck_wide": 0.100, "neck_deep": 0.165, "throat": 0.066, "throat_deep": 0.085, "neck_low": 0.0,
	"head": &"deer", "head_long": 0.31, "nod": 0.42, "ear": &"leaf", "ear_long": 0.20, "ear_wide": 0.060,
	"tail": &"short", "tail_long": 0.20, "tail_thick": 0.034, "foot": &"hoof", "bone": 1.0, "meat": 1.0,
	"fore_y": 0.80, "hind_y": 0.84, "back": 0.06, "horns": &"", "shag": 0.0, "mane": 0.0, "reach": 5.2,
}

const SHAPES := {
	"doe": {"tall": 0.92},
	"buck": {"like": "doe", "tall": 1.02, "neck_wide": 0.115, "horns": &"buck"},
	"fawn": {"like": "doe", "tall": 0.56, "head_long": 0.35, "neck": 0.36, "ear_long": 0.25, "deep": 0.40, "bone": 1.05},
	"elk_cow": {"tall": 1.30, "long": 1.12, "deep": 0.48, "wide": 0.170, "neck": 0.43, "neck_up": 0.86, "neck_wide": 0.105, "neck_deep": 0.185, "throat": 0.070, "throat_deep": 0.100, "head_long": 0.315, "ear_long": 0.17, "ear_wide": 0.050, "tail_long": 0.10, "tail_thick": 0.032, "hump": 0.02},
	"elk_bull": {"like": "elk_cow", "tall": 1.48, "neck_wide": 0.125, "neck_deep": 0.215, "throat_deep": 0.120, "shag": 0.03, "mane": 0.30, "horns": &"elk"},
	"elk_calf": {"like": "elk_cow", "tall": 0.80, "head_long": 0.33, "neck": 0.36, "deep": 0.42},
	"moose_cow": {"tall": 1.75, "long": 0.98, "deep": 0.44, "wide": 0.150, "tuck": 0.80, "croup": 0.94, "hump": 0.075, "neck": 0.25, "neck_up": 0.42, "neck_wide": 0.105, "neck_deep": 0.175, "throat": 0.082, "throat_deep": 0.115, "head": &"moose", "head_long": 0.355, "nod": 0.52, "ear_long": 0.145, "ear_wide": 0.040, "tail_long": 0.07, "tail_thick": 0.022, "bone": 0.88, "shag": 0.03, "mane": 0.12, "bell": 0.10, "reach": 4.6},
	"moose_bull": {"like": "moose_cow", "tall": 1.95, "neck_deep": 0.195, "bell": 0.16, "horns": &"moose"},
	"bison_cow": {"tall": 1.52, "long": 1.22, "deep": 0.56, "wide": 0.185, "tuck": 0.76, "loin": 0.84, "croup": 0.82, "hump": 0.11, "neck": 0.25, "neck_up": -0.16, "neck_low": 0.15, "neck_wide": 0.165, "neck_deep": 0.255, "throat": 0.140, "throat_deep": 0.195, "head": &"bison", "head_long": 0.41, "nod": 0.86, "ear": &"small", "ear_long": 0.085, "ear_wide": 0.030, "tail": &"tuft", "tail_long": 0.36, "tail_thick": 0.020, "fore_y": 0.62, "hind_y": 0.66, "bone": 0.98, "shag": 0.05, "mane": 0.45, "beard": 0.13, "horns": &"bison", "reach": 5.0},
	"bison_bull": {"like": "bison_cow", "tall": 1.78, "hump": 0.15, "wide": 0.195, "beard": 0.17, "mane": 0.60},
	"bison_calf": {"like": "bison_cow", "tall": 0.86, "hump": 0.05, "croup": 0.92, "neck_up": 0.25, "neck_low": 0.08, "nod": 0.60, "beard": 0.0, "mane": 0.1, "horns": &"", "bone": 1.2, "shag": 0.02, "deep": 0.50, "wide": 0.165, "neck_deep": 0.2, "fore_y": 0.70, "hind_y": 0.74},
	"pronghorn": {"tall": 0.90, "long": 1.08, "deep": 0.49, "wide": 0.175, "neck": 0.38, "neck_up": 0.98, "neck_wide": 0.100, "neck_deep": 0.160, "head_long": 0.325, "ear_long": 0.17, "ear_wide": 0.042, "bone": 0.86, "tail_long": 0.10, "horns": &"prong", "reach": 6.4},
	"ewe": {"tall": 0.86, "long": 1.18, "deep": 0.50, "wide": 0.190, "tuck": 0.92, "loin": 1.0, "neck": 0.33, "neck_up": 0.80, "neck_wide": 0.115, "neck_deep": 0.175, "throat": 0.078, "throat_deep": 0.105, "head": &"sheep", "head_long": 0.29, "ear": &"small", "ear_long": 0.11, "ear_wide": 0.032, "tail_long": 0.10, "tail_thick": 0.022, "bone": 1.06, "horns": &"ewe", "reach": 4.4},
	"ram": {"like": "ewe", "tall": 1.00, "neck_wide": 0.140, "neck_deep": 0.205, "bone": 1.12, "horns": &"ram"},
	"horse": {"tall": 1.45, "long": 1.08, "deep": 0.45, "wide": 0.160, "tuck": 0.90, "loin": 0.96, "croup": 1.0, "neck": 0.47, "neck_up": 0.80, "neck_wide": 0.080, "neck_deep": 0.190, "throat": 0.060, "throat_deep": 0.105, "head": &"horse", "head_long": 0.385, "nod": 0.62, "ear": &"prick", "ear_long": 0.105, "ear_wide": 0.030, "tail": &"horse", "tail_long": 0.62, "tail_thick": 0.050, "crest": 1.0, "bone": 1.06, "meat": 1.10, "hoof": 1.35, "reach": 5.8},
	"cow": {"tall": 1.38, "long": 1.30, "deep": 0.55, "wide": 0.205, "tuck": 1.02, "loin": 1.06, "croup": 1.0, "sag": 0.02, "neck": 0.32, "neck_up": 0.36, "neck_wide": 0.105, "neck_deep": 0.215, "throat": 0.082, "throat_deep": 0.130, "head": &"cow", "head_long": 0.345, "nod": 0.58, "ear": &"side", "ear_long": 0.145, "ear_wide": 0.046, "tail": &"tuft", "tail_long": 0.66, "tail_thick": 0.018, "fore_y": 0.68, "hind_y": 0.74, "bone": 1.0, "horns": &"cow", "udder": 1.0, "reach": 3.9},
	"boar": {"tall": 0.84, "long": 1.34, "deep": 0.57, "wide": 0.185, "tuck": 0.86, "loin": 0.86, "croup": 0.86, "hump": 0.05, "neck": 0.22, "neck_up": -0.02, "neck_low": 0.14, "neck_wide": 0.145, "neck_deep": 0.245, "throat": 0.115, "throat_deep": 0.170, "head": &"pig", "head_long": 0.46, "nod": 0.46, "ear": &"prick", "ear_long": 0.135, "ear_wide": 0.044, "tail": &"cord", "tail_long": 0.28, "tail_thick": 0.014, "fore_y": 0.56, "hind_y": 0.64, "bone": 1.0, "shag": 0.06, "bristle": 1.0, "tusks": 1.0, "reach": 5.4},
	"piglet": {"like": "boar", "tall": 0.36, "hump": 0.0, "head_long": 0.44, "bristle": 0.0, "tusks": 0.0, "shag": 0.0, "croup": 0.96, "ear_long": 0.17},
	"bear": {"tall": 0.92, "long": 1.36, "deep": 0.60, "wide": 0.235, "tuck": 0.94, "loin": 1.02, "croup": 1.03, "neck": 0.27, "neck_up": 0.24, "neck_low": 0.07, "neck_wide": 0.185, "neck_deep": 0.235, "throat": 0.145, "throat_deep": 0.165, "head": &"bear", "head_long": 0.37, "nod": 0.26, "ear": &"round", "ear_long": 0.11, "ear_wide": 0.062, "tail_long": 0.10, "tail_thick": 0.040, "foot": &"flat", "fore_y": 0.58, "hind_y": 0.62, "back": 0.02, "bone": 1.75, "shag": 0.05, "mane": 0.10, "reach": 4.8},
	"grizzly": {"like": "bear", "tall": 1.12, "hump": 0.12, "croup": 0.93, "neck_up": 0.12, "head_long": 0.35, "bone": 1.85, "shag": 0.07, "mane": 0.20, "ear_long": 0.095},
	"wolf": {"tall": 0.80, "long": 1.12, "deep": 0.44, "wide": 0.135, "tuck": 0.76, "loin": 0.84, "croup": 0.96, "neck": 0.29, "neck_up": 0.48, "neck_wide": 0.125, "neck_deep": 0.170, "throat": 0.105, "throat_deep": 0.125, "head": &"canid", "head_long": 0.38, "nod": 0.20, "ear": &"prick", "ear_long": 0.150, "ear_wide": 0.056, "tail": &"brush", "tail_long": 0.56, "tail_thick": 0.070, "foot": &"paw", "fore_y": 0.70, "hind_y": 0.74, "back": 0.12, "bone": 0.96, "shag": 0.07, "mane": 0.28, "reach": 5.8},
	"coyote": {"like": "wolf", "tall": 0.58, "wide": 0.120, "neck_wide": 0.110, "neck_deep": 0.150, "throat": 0.090, "head_long": 0.385, "ear_long": 0.205, "ear_wide": 0.066, "bone": 0.82, "tail_thick": 0.078, "mane": 0.18},
	"fox": {"like": "wolf", "tall": 0.39, "long": 1.34, "deep": 0.42, "wide": 0.130, "neck": 0.28, "neck_wide": 0.125, "neck_deep": 0.150, "head_long": 0.42, "ear_long": 0.255, "ear_wide": 0.090, "tail_long": 0.98, "tail_thick": 0.130, "bone": 0.88, "mane": 0.16},
	"cougar": {"tall": 0.70, "long": 1.42, "deep": 0.44, "wide": 0.145, "tuck": 0.84, "loin": 0.92, "croup": 1.02, "neck": 0.27, "neck_up": 0.40, "neck_wide": 0.115, "neck_deep": 0.150, "throat": 0.098, "throat_deep": 0.115, "head": &"cat", "head_long": 0.345, "nod": 0.24, "ear": &"round", "ear_long": 0.110, "ear_wide": 0.054, "tail": &"cat", "tail_long": 1.02, "tail_thick": 0.050, "foot": &"paw", "fore_y": 0.68, "hind_y": 0.74, "back": 0.10, "bone": 1.22, "meat": 1.12, "reach": 6.2},
	"raccoon": {"tall": 0.27, "long": 1.60, "deep": 0.62, "wide": 0.255, "tuck": 1.0, "loin": 1.10, "croup": 1.12, "neck": 0.22, "neck_up": 0.10, "neck_wide": 0.205, "neck_deep": 0.230, "throat": 0.170, "throat_deep": 0.180, "head": &"coon", "head_long": 0.50, "nod": 0.24, "ear": &"round", "ear_long": 0.20, "ear_wide": 0.085, "tail": &"brush", "tail_long": 0.98, "tail_thick": 0.130, "foot": &"flat", "fore_y": 0.58, "hind_y": 0.64, "back": 0.06, "bone": 1.35, "shag": 0.07, "mane": 0.12, "reach": 5.0},
	"rabbit": {"tall": 0.17, "long": 1.55, "deep": 0.70, "wide": 0.290, "tuck": 1.10, "loin": 1.12, "croup": 1.06, "neck": 0.24, "neck_up": 0.55, "neck_wide": 0.200, "neck_deep": 0.230, "throat": 0.170, "throat_deep": 0.180, "head": &"hare", "head_long": 0.56, "nod": 0.30, "ear": &"hare", "ear_long": 0.52, "ear_wide": 0.095, "tail": &"puff", "tail_long": 0.12, "tail_thick": 0.120, "foot": &"flat", "fore_y": 0.50, "hind_y": 0.52, "back": -0.02, "bone": 1.25, "meat": 1.12, "shag": 0.03, "reach": 14.0},
	"jackrabbit": {"like": "rabbit", "tall": 0.27, "long": 1.40, "deep": 0.54, "wide": 0.215, "foot": &"paw", "fore_y": 0.60, "hind_y": 0.66, "neck": 0.26, "neck_wide": 0.150, "neck_deep": 0.180, "throat": 0.130, "throat_deep": 0.140, "head_long": 0.42, "ear_long": 0.66, "ear_wide": 0.095, "bone": 1.05, "tail_thick": 0.075, "reach": 12.0},
	"blight": {"like": "wolf", "tall": 0.79, "deep": 0.43, "tuck": 0.58, "loin": 0.62, "mane": 0.05, "shag": 0.10, "tail_thick": 0.036, "wide": 0.122, "ribs": 1.0},
	"hound": {"like": "wolf", "tall": 0.62, "tuck": 0.60, "loin": 0.64, "neck_wide": 0.100, "neck_deep": 0.130, "ear": &"drop", "ear_long": 0.17, "tail": &"cord", "tail_thick": 0.026, "mane": 0.0, "shag": 0.03, "ribs": 1.0},
	"blight_stag": {"like": "buck", "tall": 1.02, "deep": 0.44, "tuck": 0.62, "loin": 0.62, "wide": 0.148, "neck_wide": 0.080, "neck_deep": 0.130, "neck_up": 0.62, "horns": &"broken", "shag": 0.04, "ribs": 1.0},
	"blight_bear": {"like": "grizzly", "tall": 1.10, "tuck": 0.76, "loin": 0.78, "wide": 0.215, "shag": 0.10, "mane": 0.05, "ribs": 1.0},
	"blight_boar": {"like": "boar", "tall": 0.84, "tuck": 0.66, "loin": 0.68, "shag": 0.08, "ribs": 1.0},
	"blight_coyote": {"like": "coyote", "tall": 0.57, "tuck": 0.56, "loin": 0.60, "mane": 0.0, "shag": 0.09, "tail_thick": 0.030, "ribs": 1.0},
}

## `back`, `side`, `belly`, `leg`, `face`, `muzzle`, `ear`, `tail`, and where it differs `neck`, `rump`,
## `foot`, `nose`, `eye`. `how` names the markings that wild_body.gd knows.
const COATS := {
	"doe": {"back": Color("8E6A48"), "side": Color("A27B54"), "belly": Color("DCCBAE"), "leg": Color("94714D"), "face": Color("8A6846"), "muzzle": Color("4A3A2E"), "ear": Color("7D6148"), "tail": Color("8E6A48"), "rump": Color("E9DFCB"), "how": &"deer"},
	"buck": {"back": Color("75583C"), "side": Color("8D6A48"), "belly": Color("D2C0A2"), "leg": Color("7F6143"), "face": Color("6F5439"), "muzzle": Color("3E3128"), "ear": Color("6B533D"), "tail": Color("75583C"), "rump": Color("E9DFCB"), "how": &"deer"},
	"fawn": {"back": Color("A2683A"), "side": Color("B27A48"), "belly": Color("E6D6B8"), "leg": Color("AD7B4C"), "face": Color("A56F41"), "muzzle": Color("50392B"), "ear": Color("8F6541"), "tail": Color("A2683A"), "rump": Color("EFE6D4"), "how": &"fawn"},
	"elk_cow": {"back": Color("9A7550"), "side": Color("AC875F"), "belly": Color("8D6B4B"), "leg": Color("5A4230"), "face": Color("5D4431"), "muzzle": Color("3A2C22"), "ear": Color("6E5139"), "tail": Color("D8BE93"), "rump": Color("DCC49B"), "neck": Color("604633"), "how": &"elk"},
	"elk_bull": {"back": Color("A17E58"), "side": Color("B79369"), "belly": Color("7A5B40"), "leg": Color("4A3527"), "face": Color("4A3527"), "muzzle": Color("2E231C"), "ear": Color("5B432F"), "tail": Color("DCC49B"), "rump": Color("DEC79F"), "neck": Color("46322A"), "how": &"elk"},
	"elk_calf": {"back": Color("A9784B"), "side": Color("B78757"), "belly": Color("C9AC80"), "leg": Color("9A7148"), "face": Color("8E6843"), "muzzle": Color("4A3729"), "ear": Color("84613F"), "tail": Color("D8BE93"), "rump": Color("DCC49B"), "how": &"fawn"},
	"moose_cow": {"back": Color("4A392C"), "side": Color("3F3027"), "belly": Color("382B23"), "leg": Color("8C7C69"), "face": Color("5A4636"), "muzzle": Color("6B5746"), "ear": Color("4E3D30"), "tail": Color("4A392C"), "how": &"moose"},
	"moose_bull": {"back": Color("3B2D24"), "side": Color("30251F"), "belly": Color("2A211C"), "leg": Color("857663"), "face": Color("463629"), "muzzle": Color("5C4A3B"), "ear": Color("41332A"), "tail": Color("3B2D24"), "how": &"moose"},
	"bison_cow": {"back": Color("7A5A3D"), "side": Color("6A4C34"), "belly": Color("4A3527"), "leg": Color("2F231C"), "face": Color("33261F"), "muzzle": Color("241C18"), "ear": Color("3A2B22"), "tail": Color("4A3527"), "neck": Color("4A3527"), "how": &"bison"},
	"bison_bull": {"back": Color("80603F"), "side": Color("6B4D34"), "belly": Color("412F23"), "leg": Color("271D18"), "face": Color("281E19"), "muzzle": Color("1D1714"), "ear": Color("30241D"), "tail": Color("3B2B21"), "neck": Color("3D2C21"), "how": &"bison"},
	"bison_calf": {"back": Color("B87A45"), "side": Color("B4753F"), "belly": Color("C08B58"), "leg": Color("AC7341"), "face": Color("A56C3C"), "muzzle": Color("5B402D"), "ear": Color("A06A3C"), "tail": Color("B4753F"), "how": &"plain"},
	"pronghorn": {"back": Color("B07B48"), "side": Color("BA8650"), "belly": Color("EFE6D4"), "leg": Color("C39560"), "face": Color("A77445"), "muzzle": Color("2B2320"), "ear": Color("A8794B"), "tail": Color("C9A677"), "rump": Color("F3EDE0"), "neck": Color("B07B48"), "how": &"pronghorn"},
	"ewe": {"back": Color("8B7359"), "side": Color("977F64"), "belly": Color("D9CEBB"), "leg": Color("6B5747"), "face": Color("8D775F"), "muzzle": Color("D5C9B5"), "ear": Color("84705A"), "tail": Color("5A483B"), "rump": Color("EBE4D7"), "how": &"sheep"},
	"ram": {"back": Color("6E5641"), "side": Color("7E654D"), "belly": Color("D3C6B1"), "leg": Color("54433A"), "face": Color("725C47"), "muzzle": Color("D5C9B5"), "ear": Color("6A5644"), "tail": Color("44362D"), "rump": Color("EBE4D7"), "how": &"sheep"},
	"bay": {"like": "horse", "back": Color("6E4128"), "side": Color("7B4A2D"), "belly": Color("7E5033"), "leg": Color("231C1A"), "face": Color("6B3F27"), "muzzle": Color("2C2220"), "ear": Color("5E3823"), "tail": Color("1C1817"), "crest": Color("1C1817"), "how": &"horse"},
	"buckskin": {"like": "horse", "back": Color("B58F58"), "side": Color("C39C63"), "belly": Color("CDAA76"), "leg": Color("2E2622"), "face": Color("B58F58"), "muzzle": Color("3B302A"), "ear": Color("A68250"), "tail": Color("241E1B"), "crest": Color("241E1B"), "how": &"horse"},
	"pinto": {"like": "horse", "back": Color("7A4A2C"), "side": Color("7A4A2C"), "belly": Color("EAE4D8"), "leg": Color("EDE7DC"), "face": Color("744629"), "muzzle": Color("5A463C"), "ear": Color("6B4026"), "tail": Color("3A2A20"), "crest": Color("3A2A20"), "patch": Color("ECE6DA"), "how": &"pinto"},
	"grey": {"like": "horse", "back": Color("8F9093"), "side": Color("A3A3A3"), "belly": Color("B7B5B1"), "leg": Color("55565A"), "face": Color("AEADAB"), "muzzle": Color("5B5A5C"), "ear": Color("8E8E90"), "tail": Color("C9C7C2"), "crest": Color("6A6B6F"), "patch": Color("BEBDBA"), "how": &"dapple"},
	"hereford": {"like": "cow", "back": Color("7C3F26"), "side": Color("85452A"), "belly": Color("EDE4D6"), "leg": Color("7C3F26"), "face": Color("EFE8DC"), "muzzle": Color("C99C8A"), "ear": Color("85452A"), "tail": Color("85452A"), "foot": Color("E6DCCB"), "nose": Color("B98A7B"), "how": &"hereford"},
	"angus": {"like": "cow", "back": Color("211D1D"), "side": Color("27221F"), "belly": Color("241F1E"), "leg": Color("1E1A1A"), "face": Color("231F1E"), "muzzle": Color("191616"), "ear": Color("211D1D"), "tail": Color("1E1A1A"), "how": &"plain"},
	"holstein": {"like": "cow", "back": Color("EEE9E0"), "side": Color("EEE9E0"), "belly": Color("F0EBE3"), "leg": Color("EEE9E0"), "face": Color("26221F"), "muzzle": Color("C9A294"), "ear": Color("26221F"), "tail": Color("EEE9E0"), "patch": Color("26221F"), "how": &"holstein"},
	"boar": {"back": Color("3A3029"), "side": Color("4B3E34"), "belly": Color("594A3D"), "leg": Color("29221E"), "face": Color("463A31"), "muzzle": Color("6A584C"), "ear": Color("352B25"), "tail": Color("29221E"), "nose": Color("7B6459"), "how": &"grizzled"},
	"piglet": {"back": Color("7B5636"), "side": Color("8E6843"), "belly": Color("B6966F"), "leg": Color("7F5D3E"), "face": Color("85613F"), "muzzle": Color("5F4634"), "ear": Color("7A5839"), "tail": Color("6E5036"), "patch": Color("CDB083"), "nose": Color("6A5043"), "how": &"striped"},
	"bear": {"back": Color("242021"), "side": Color("292425"), "belly": Color("221E1F"), "leg": Color("201C1D"), "face": Color("2A2526"), "muzzle": Color("8D6C4E"), "ear": Color("2B2627"), "tail": Color("242021"), "how": &"bear"},
	"cinnamon": {"like": "bear", "back": Color("6B4429"), "side": Color("754C2F"), "belly": Color("5A3A26"), "leg": Color("4A3022"), "face": Color("7B5235"), "muzzle": Color("A88560"), "ear": Color("63402A"), "tail": Color("6B4429"), "how": &"bear"},
	"grizzly": {"back": Color("8B6A48"), "side": Color("6D4F37"), "belly": Color("4B3628"), "leg": Color("3A2A21"), "face": Color("7D5F43"), "muzzle": Color("8B7056"), "ear": Color("5A4331"), "tail": Color("6D4F37"), "how": &"bear"},
	"wolf": {"back": Color("4F4E4F"), "side": Color("85807A"), "belly": Color("CFC7B8"), "leg": Color("B3A793"), "face": Color("77716B"), "muzzle": Color("CFC7B9"), "ear": Color("6E5F50"), "tail": Color("6F6B68"), "how": &"wolf", "eye": Color("C59A3E")},
	"wolf_black": {"like": "wolf", "back": Color("1F1E20"), "side": Color("2C2A2C"), "belly": Color("4D4844"), "leg": Color("2E2B2B"), "face": Color("2B292A"), "muzzle": Color("5B544E"), "ear": Color("252324"), "tail": Color("232223"), "how": &"wolf", "eye": Color("C9A13F")},
	"coyote": {"back": Color("6E6353"), "side": Color("9C8767"), "belly": Color("DACDB4"), "leg": Color("B08A5C"), "face": Color("93795A"), "muzzle": Color("CDBEA3"), "ear": Color("A47B4F"), "tail": Color("7E6F5A"), "how": &"wolf", "eye": Color("C29A45")},
	"fox": {"back": Color("A9552A"), "side": Color("C06A35"), "belly": Color("EFE8DC"), "leg": Color("231E1D"), "face": Color("BC6632"), "muzzle": Color("F1EBE0"), "ear": Color("231E1D"), "tail": Color("B4602F"), "tip": Color("F3EEE4"), "how": &"fox", "eye": Color("BF8F3A")},
	"cougar": {"back": Color("A67E54"), "side": Color("B78E62"), "belly": Color("E6D8C0"), "leg": Color("B38A60"), "face": Color("AF875D"), "muzzle": Color("EADFCC"), "ear": Color("5B4636"), "tail": Color("A67E54"), "tip": Color("33291F"), "nose": Color("A5746A"), "how": &"cougar", "eye": Color("B7A35A")},
	"raccoon": {"back": Color("56534F"), "side": Color("7B766E"), "belly": Color("9C958A"), "leg": Color("4B4742"), "face": Color("9A948A"), "muzzle": Color("DAD4C8"), "ear": Color("B9B2A6"), "tail": Color("A39A8A"), "tip": Color("262321"), "how": &"raccoon"},
	"rabbit": {"back": Color("7C6A53"), "side": Color("94805F"), "belly": Color("DDD2BE"), "leg": Color("97815F"), "face": Color("8B775A"), "muzzle": Color("B3A083"), "ear": Color("7E6B52"), "tail": Color("F0EBE0"), "nose": Color("8D6C5F"), "how": &"grizzled"},
	"jackrabbit": {"back": Color("8A7C68"), "side": Color("A69377"), "belly": Color("E6DDCB"), "leg": Color("A8967B"), "face": Color("9A886D"), "muzzle": Color("BFB096"), "ear": Color("9B8769"), "tail": Color("2B2724"), "tip": Color("211D1B"), "nose": Color("7D6456"), "how": &"grizzled"},
	"blight": {"back": Color("3A3B3E"), "side": Color("55534F"), "belly": Color("6E6961"), "leg": Color("4E4A45"), "face": Color("4C4A47"), "muzzle": Color("5B534C"), "ear": Color("2F3033"), "tail": Color("3A3B3E"), "how": &"blight"},
	"hound": {"back": Color("46392F"), "side": Color("5B4B3E"), "belly": Color("6B5B4D"), "leg": Color("43372E"), "face": Color("544539"), "muzzle": Color("3B302A"), "ear": Color("3C312A"), "tail": Color("46392F"), "how": &"blight"},
	"blight_stag": {"back": Color("57493C"), "side": Color("6A5A4A"), "belly": Color("8A7C69"), "leg": Color("51453A"), "face": Color("564A3E"), "muzzle": Color("3A322C"), "ear": Color("4E4338"), "tail": Color("57493C"), "how": &"blight"},
	"blight_bear": {"back": Color("3A332E"), "side": Color("3E3731"), "belly": Color("37302B"), "leg": Color("2D2825"), "face": Color("443C36"), "muzzle": Color("5C5046"), "ear": Color("2F2A26"), "tail": Color("3A332E"), "how": &"blight"},
	"blight_boar": {"back": Color("322C28"), "side": Color("423A34"), "belly": Color("4D443C"), "leg": Color("292420"), "face": Color("3D3630"), "muzzle": Color("5A4C44"), "ear": Color("2E2824"), "tail": Color("292420"), "how": &"blight"},
	"blight_coyote": {"back": Color("51493F"), "side": Color("6A5F50"), "belly": Color("81766A"), "leg": Color("5C5145"), "face": Color("5E5346"), "muzzle": Color("6B6055"), "ear": Color("4A4037"), "tail": Color("51493F"), "how": &"blight"},
}

## [along the head, top, bottom, half width], all in shares of its length, from the nape to the nose.
const HEADS := {
	&"deer": [[-0.07, 0.10, -0.17, 0.12], [0.05, 0.20, -0.25, 0.19], [0.20, 0.245, -0.27, 0.235], [0.36, 0.215, -0.25, 0.225], [0.52, 0.145, -0.205, 0.165], [0.70, 0.100, -0.155, 0.120], [0.86, 0.080, -0.125, 0.112], [0.96, 0.050, -0.100, 0.090]],
	&"moose": [[-0.07, 0.10, -0.16, 0.12], [0.05, 0.18, -0.23, 0.17], [0.20, 0.205, -0.24, 0.190], [0.38, 0.150, -0.215, 0.165], [0.55, 0.120, -0.175, 0.125], [0.72, 0.140, -0.180, 0.128], [0.86, 0.135, -0.215, 0.145], [0.96, 0.060, -0.205, 0.115]],
	&"bison": [[-0.10, 0.20, -0.30, 0.24], [0.04, 0.33, -0.38, 0.34], [0.20, 0.36, -0.37, 0.36], [0.38, 0.29, -0.31, 0.31], [0.56, 0.19, -0.245, 0.225], [0.74, 0.135, -0.200, 0.180], [0.89, 0.110, -0.165, 0.172], [0.98, 0.070, -0.125, 0.130]],
	&"sheep": [[-0.07, 0.12, -0.17, 0.14], [0.06, 0.25, -0.25, 0.23], [0.22, 0.29, -0.26, 0.265], [0.40, 0.235, -0.25, 0.235], [0.58, 0.155, -0.205, 0.165], [0.76, 0.105, -0.155, 0.128], [0.90, 0.075, -0.125, 0.112], [0.98, 0.040, -0.090, 0.075]],
	&"horse": [[-0.07, 0.10, -0.13, 0.10], [0.05, 0.165, -0.25, 0.150], [0.20, 0.175, -0.295, 0.175], [0.37, 0.150, -0.250, 0.168], [0.54, 0.115, -0.185, 0.125], [0.72, 0.092, -0.150, 0.104], [0.87, 0.088, -0.150, 0.115], [0.97, 0.045, -0.125, 0.088]],
	&"cow": [[-0.08, 0.13, -0.17, 0.15], [0.05, 0.215, -0.265, 0.220], [0.20, 0.220, -0.290, 0.240], [0.38, 0.185, -0.255, 0.225], [0.56, 0.140, -0.205, 0.165], [0.74, 0.110, -0.170, 0.145], [0.89, 0.100, -0.150, 0.158], [0.98, 0.060, -0.120, 0.125]],
	&"pig": [[-0.10, 0.18, -0.27, 0.18], [0.06, 0.255, -0.33, 0.235], [0.22, 0.250, -0.335, 0.250], [0.40, 0.195, -0.300, 0.215], [0.58, 0.135, -0.240, 0.160], [0.76, 0.095, -0.175, 0.122], [0.91, 0.085, -0.140, 0.110], [1.0, 0.085, -0.130, 0.110]],
	&"bear": [[-0.10, 0.17, -0.20, 0.22], [0.05, 0.275, -0.255, 0.310], [0.22, 0.320, -0.265, 0.355], [0.40, 0.280, -0.240, 0.325], [0.54, 0.165, -0.185, 0.215], [0.70, 0.115, -0.105, 0.160], [0.86, 0.100, -0.095, 0.148], [0.97, 0.060, -0.070, 0.105]],
	&"canid": [[-0.08, 0.14, -0.17, 0.17], [0.06, 0.240, -0.230, 0.255], [0.22, 0.280, -0.245, 0.295], [0.40, 0.245, -0.220, 0.265], [0.52, 0.140, -0.165, 0.165], [0.68, 0.095, -0.080, 0.118], [0.85, 0.080, -0.075, 0.100], [0.97, 0.045, -0.055, 0.066]],
	&"cat": [[-0.10, 0.18, -0.20, 0.22], [0.08, 0.310, -0.285, 0.330], [0.28, 0.375, -0.310, 0.385], [0.48, 0.330, -0.290, 0.365], [0.64, 0.200, -0.215, 0.275], [0.78, 0.125, -0.130, 0.215], [0.91, 0.060, -0.120, 0.175], [0.99, 0.010, -0.080, 0.095]],
	&"coon": [[-0.10, 0.15, -0.18, 0.22], [0.06, 0.260, -0.250, 0.320], [0.22, 0.300, -0.265, 0.375], [0.40, 0.255, -0.225, 0.340], [0.54, 0.145, -0.170, 0.195], [0.70, 0.090, -0.090, 0.118], [0.86, 0.070, -0.075, 0.090], [0.97, 0.040, -0.050, 0.060]],
	&"hare": [[-0.10, 0.17, -0.18, 0.19], [0.08, 0.300, -0.245, 0.255], [0.28, 0.345, -0.265, 0.290], [0.48, 0.295, -0.250, 0.270], [0.68, 0.190, -0.215, 0.205], [0.85, 0.095, -0.160, 0.140], [0.97, 0.020, -0.100, 0.080]],
}
## How far along the head the eyes sit, how high, how large (a share of the head), and how much they
## look ahead: 1 is a hunter, 0 is prey.
const EYES := {
	&"deer": [0.36, 0.075, 0.062, 0.25], &"moose": [0.30, 0.075, 0.036, 0.25], &"bison": [0.42, 0.02, 0.040, 0.30], &"sheep": [0.36, 0.090, 0.056, 0.20], &"horse": [0.32, 0.055, 0.045, 0.25], &"cow": [0.36, 0.050, 0.046, 0.25],
	&"pig": [0.36, 0.075, 0.034, 0.45], &"bear": [0.47, 0.095, 0.036, 0.80], &"canid": [0.45, 0.075, 0.048, 0.80], &"cat": [0.55, 0.105, 0.062, 0.90], &"coon": [0.47, 0.070, 0.058, 0.80], &"hare": [0.46, 0.085, 0.090, 0.10],
}
## Jaws that open. All others keep their mouths shut.
const BITERS: Array[StringName] = [&"bear", &"canid", &"cat", &"coon"]

static var _shapes: Dictionary[String, Dictionary] = {}


## Which shape a coat is laid over: some animals come in several colours.
static func shape_of(coat: String) -> String:
	return coat if SHAPES.has(coat) else String(COATS[coat]["like"])


static func shape(coat: String) -> Dictionary:
	var name := shape_of(coat)
	if not _shapes.has(name):
		var rows: Array[Dictionary] = []
		var at := name
		while at != "":
			rows.append(SHAPES[at])
			at = SHAPES[at].get("like", "")
		var made := PLAIN.duplicate()
		rows.reverse()
		for row in rows:
			made.merge(row, true)
		_shapes[name] = made
	return _shapes[name]


static func known(coat: String) -> bool:
	return COATS.has(coat)
