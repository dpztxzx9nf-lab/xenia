extends RefCounted
## What a clan calls itself on its banner.

const LONGEST := 5
const SHORTEST := 2
## For a controller, which has no keys to type a tag with.
const READY_MADE: Array[String] = ["CLAN", "WOLF", "HAWK", "IRON", "DUSK", "NOVA", "RUST", "ONYX", "BOLT", "ECHO"]


## Letters and digits only, in capitals, and "" if too few of them are left.
static func clean_tag(text: String) -> String:
	var kept := ""
	for letter in text.to_upper():
		if letter >= "A" and letter <= "Z" or letter >= "0" and letter <= "9":
			kept += letter
	kept = kept.left(LONGEST)
	return kept if kept.length() >= SHORTEST else ""
