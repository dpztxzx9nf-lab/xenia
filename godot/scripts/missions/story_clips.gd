extends RefCounted
## Where each line of the story missions is in res://audio/story/story.ogg, and what is said when.
## Written by radio/story.py.

## Line -> [starts, seconds, who speaks, [[seconds into it, words]]].
const CLIPS := {
	"relief_call": [0.000, 9.254, "Dispatch", [
		[0.00, "All stations."],
		[1.25, "The beacon of Relief Two is sending again, from Checkpoint One."],
		[4.86, "That convoy has been missing since the first week."],
		[7.61, "If anybody is near, have a look."],
	]],
	"relief_tape": [9.604, 19.371, "Sergeant Vega", [
		[0.00, "Sergeant Vega, Relief Two."],
		[2.20, "We got the fan going too late."],
		[4.14, "Marcus was bitten at the tunnel mouth, and he never said a word about it."],
		[8.65, "So was I."],
		[9.78, "The medicine is all right. It stayed cold down here."],
		[13.21, "It was meant for Doctor Reyes, at the hospital in Kelp Bay."],
		[17.12, "Somebody take it to her."],
		[18.71, "Please."],
	]],
	"relief_reyes": [29.326, 19.371, "Dr. Reyes", [
		[0.00, "Who is that in my basement?"],
		[2.07, "Relief Two?"],
		[3.48, "No. No, you are not."],
		[5.22, "But that is their case."],
		[7.01, "I moved my patients out of the city, and I kept this line open, in case."],
		[11.78, "I had stopped listening for it."],
		[13.82, "Leave it in the cabinet, and take what is in there. I have no more use for guns."],
		[18.47, "Thank you."],
	]],
	"reyes_call": [49.047, 15.508, "Dr. Reyes", [
		[0.00, "This is Doctor Reyes, for whoever brought me that case."],
		[3.31, "My patients are away safe. Somebody had to stay behind and hold the door."],
		[8.03, "I am in the church in Millbrook, and they are all around it."],
		[11.57, "I have water for one more day."],
		[13.77, "If you can hear this, please come."],
	]],
}
