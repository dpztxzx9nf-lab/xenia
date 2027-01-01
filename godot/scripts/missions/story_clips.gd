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
	"air_call": [64.905, 14.982, "Dispatch", [
		[0.00, "All stations."],
		[1.25, "There is a voice on the old county band, and it says the same thing every time."],
		[5.97, "Nobody knows where it comes from."],
		[7.77, "A county radio man was looking for it, out of the ranger post north of Main Town."],
		[13.06, "If you pass there, see how far he got."],
	]],
	"air_ada": [80.237, 12.901, "Ada Okafor", [
		[0.00, "This is Ada, at county emergency radio."],
		[3.12, "Do not drink the water in Kelp Bay unless you have boiled it."],
		[6.91, "Keep off the highway after dark."],
		[9.09, "If you are alone, you are not the only one."],
		[11.69, "I will say this again."],
	]],
	"water_call": [93.489, 15.086, "Dispatch", [
		[0.00, "All stations."],
		[1.25, "A trader on the coast road saw a light far out at sea, two nights running."],
		[5.79, "It blinks, and it waits, and then it blinks again."],
		[8.49, "The keeper at the lighthouse used to talk to the boats. His signal lamp should still be there."],
		[13.81, "Somebody ought to answer them."],
	]],
	"water_boat": [108.925, 21.571, "The Marguerite", [
		[0.00, "That is close enough. You stay on the pier, and we stay on the boat."],
		[4.34, "Every night we have asked that light, and you are the first to answer."],
		[8.48, "There are fourteen of us. We do not need anything."],
		[11.99, "We only wanted to know that somebody was still there."],
		[15.70, "The crate is yours. It is what we can spare."],
		[18.93, "Look after the lamp. We will ask again."],
	]],
}
