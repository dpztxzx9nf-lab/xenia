#!/usr/bin/env python3
"""Speaks the lines of the story missions: calls over the radio and what people left on tape.

Needs what voices.py needs. Clips are kept in --work, so only new or changed lines are spoken.

  python3 radio/story.py --model DIR --work DIR

Writes godot/audio/story/story.ogg and godot/scripts/missions/story_clips.gd. To add a line, put it in
LINES and run this again. Each line is a list of sentences, which are also what is shown on the screen.
"""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path

import numpy as np
import soundfile

GAME = Path(__file__).resolve().parent.parent / "godot"
RATE = 24000
SPACE = 0.35
BREATH = 0.32  # Between two sentences.
LOUD = 0.13
RADIO = "highpass=f=330,lowpass=f=3300,acompressor=threshold=0.08:ratio=5:attack=4:release=90"
TAPE = "highpass=f=180,lowpass=f=4600,vibrato=f=4.2:d=0.035,acompressor=threshold=0.1:ratio=3:attack=6:release=120"
HAILER = "highpass=f=420,lowpass=f=3000,acompressor=threshold=0.06:ratio=6:attack=3:release=80,aecho=0.8:0.5:90|170:0.22|0.12"
NEAR = "highpass=f=70"  # In the same room.
# Who speaks: voice, speed, and what it goes through.
WHO = {
    "Dispatch": ("af_kore", 1.04, RADIO),
    "Sergeant Vega": ("af_bella", 0.9, TAPE),
    "Dr. Reyes": ("bf_isabella", 0.95, RADIO),
    "Ada Okafor": ("af_sarah", 0.92, RADIO),
    "The Marguerite": ("bm_george", 0.95, HAILER),
    "Ruth Calder": ("bf_emma", 0.9, RADIO),
    "Henry Okafor": ("am_michael", 0.86, TAPE),
    "Wren Adair": ("af_heart", 0.94, NEAR),
    "M. Brandt": ("bm_lewis", 0.9, TAPE),
    "Brandt": ("bm_lewis", 0.92, RADIO),
    "Ada": ("af_sarah", 0.92, NEAR),
    "June Hale": ("af_nova", 0.94, RADIO),
}
LINES = {
    "relief_call": ("Dispatch", [
        "All stations.",
        "The beacon of Relief Two is sending again, from Checkpoint One.",
        "That convoy has been missing since the first week.",
        "If anybody is near, have a look.",
    ]),
    "relief_tape": ("Sergeant Vega", [
        "Sergeant Vega, Relief Two.",
        "We got the fan going too late.",
        "Marcus was bitten at the tunnel mouth, and he never said a word about it.",
        "So was I.",
        "The medicine is all right. It stayed cold down here.",
        "It was meant for Doctor Reyes, at the hospital in Kelp Bay.",
        "Somebody take it to her.",
        "Please.",
    ]),
    "relief_reyes": ("Dr. Reyes", [
        "Who is that in my basement?",
        "Relief Two?",
        "No. No, you are not.",
        "But that is their case.",
        "I moved my patients out of the city, and I kept this line open, in case.",
        "I had stopped listening for it.",
        "Leave it in the cabinet, and take what is in there. I have no more use for guns.",
        "Thank you.",
    ]),
    "reyes_call": ("Dr. Reyes", [
        "This is Doctor Reyes, for whoever brought me that case.",
        "My patients are away safe. Somebody had to stay behind and hold the door.",
        "I am in the church in Millbrook, and they are all around it.",
        "I have water for one more day.",
        "If you can hear this, please come.",
    ]),
    "air_call": ("Dispatch", [
        "All stations.",
        "There is a voice on the old county band, and it says the same thing every time.",
        "Nobody knows where it comes from.",
        "A county radio man was looking for it, out of the ranger post north of Main Town.",
        "If you pass there, see how far he got.",
    ]),
    "air_ada": ("Ada Okafor", [
        "This is Ada, at county emergency radio.",
        "Do not drink the water in Kelp Bay unless you have boiled it.",
        "Keep off the highway after dark.",
        "If you are alone, you are not the only one.",
        "I will say this again.",
    ]),
    "water_call": ("Dispatch", [
        "All stations.",
        "A trader on the coast road saw a light far out at sea, two nights running.",
        "It blinks, and it waits, and then it blinks again.",
        "The keeper at the lighthouse used to talk to the boats. His signal lamp should still be there.",
        "Somebody ought to answer them.",
    ]),
    "water_boat": ("The Marguerite", [
        "That is close enough. You stay on the pier, and we stay on the boat.",
        "Every night we have asked that light, and you are the first to answer.",
        "There are fourteen of us. We do not need anything.",
        "We only wanted to know that somebody was still there.",
        "The crate is yours. It is what we can spare.",
        "Look after the lamp. We will ask again.",
    ]),
    "tape_call": ("Dispatch", [
        "All stations.",
        "Ruth Calder at the Fire Lookout has missed four morning calls.",
        "In eleven years she never missed one.",
        "If you are up in the mountains, go and see if she is all right.",
    ]),
    "tape_fire": ("Ruth Calder", [
        "I see it. I see your fire.",
        "Every last one of them went up that hill to you. There is nobody left down here but us.",
        "We are out on the valley road. Pell is complaining about his foot, so he will live.",
        "I sent three trucks into that mountain. It is not much, to bring back two.",
        "But it is two.",
        "What I kept up there is yours. I will not be needing it where we are going.",
    ]),
    "night_call": ("Ada Okafor", [
        "This is Ada Okafor, on the Marguerite. This is for whoever lit the lamp.",
        "My father used to say, if we lose each other, go up the control tower at Red Mesa, and stay the night.",
        "The set up there runs on a clock. He said he would leave word on it.",
        "I can not come ashore.",
        "Would you go and listen for me? Please.",
    ]),
    "night_tape": ("Henry Okafor", [
        "Ada, this is your dad.",
        "If you can hear this, then you did what I told you, for once.",
        "I have gone to look for you, so do not wait for me at the house.",
        "There is a blue box on the bench in the shed. You know the number. It is our frequency.",
        "It is painted on everything the county ever gave me.",
        "And if this is somebody else, up there in the dark, then take it to her.",
        "Look near the water. She always liked the water.",
    ]),
    "night_pier": ("Ada Okafor", [
        "You came. We have let a basket down on the pier for you.",
        "Is it from him?",
    ]),
    "night_ada": ("Ada Okafor", [
        "That is his tin. He kept it beside the bed.",
        "He would have brought it himself, if he could. So I know.",
        "You do not have to tell me where.",
        "I talked to an empty room for eleven days. I thought nobody was there.",
        "And he was listening.",
        "Then I will go on. Every night, at the same hour. Somebody might be sitting alone with a set in their hands.",
        "Thank you for staying the night.",
    ]),
    "names_call": ("Dispatch", [
        "All stations.",
        "On the last day, people in Kelp Bay stood in line at the bank, to leave what they could not carry.",
        "A guard by the name of Osei wrote all of it down, and promised to look after it.",
        "I would like to know what became of that.",
        "So would some others.",
    ]),
    "names_end": ("Dispatch", [
        "Forty-one envelopes. I can see the box from here.",
        "Somebody will put them up on that board tonight, one for each name.",
        "I have read you that list of names before, in a way. I read it to myself, most nights.",
        "Number seventeen is my mother.",
        "It is only her reading glasses. She said she would need them when she came back for the rest.",
        "Thank you.",
        "All stations. That is all.",
    ]),
    "clean_call": ("Ada Okafor", [
        "This is Ada, on the Marguerite, at the same hour as every night.",
        "I told all of you not to drink the water in Kelp Bay. I have said it a thousand times.",
        "A woman at the water works thought that she could make it clean again.",
        "She had set up in the basement of the unfinished tower, in the middle of the city.",
        "If anybody can get down there, I would love to have to change my notice.",
    ]),
    "clean_end": ("Ada Okafor", [
        "This is Ada, with a change to an old notice.",
        "The water in Kelp Bay is running clear.",
        "Let it run for a minute first. Then fill everything you have.",
        "Her name was Lena Marsh, and she knew where every pipe in that city goes.",
        "I have waited a long time to say something good on this set.",
        "I will say this again.",
    ]),
    "horn_call": ("Ada Okafor", [
        "This is Ada, on the Marguerite. We have not seen land since Thursday. It is all fog.",
        "There are rocks on both sides of us, and the light is no use in this.",
        "There used to be a horn on the headland. You could hear it for ten miles.",
        "The keeper took something out of it, so that nobody could sound it. I do not know what, or why.",
        "But he talked to his recorder at five every morning, and the machine still runs.",
        "Would you be there at five, and listen?",
    ]),
    "horn_tape": ("M. Brandt", [
        "Kelp Bay Light. Five in the morning. This is Brandt.",
        "Wind from the west, and fog behind it.",
        "If anybody asks about the horn, it does not work, and I made sure of that.",
        "Every time I sounded it, they came out of the trees. All of them.",
        "So I took out the reed, and I carried it to the far end of the breakwater, down at the port.",
        "If I ever want it back, I will have that whole walk to think about it.",
        "The light is on. That is all from the light.",
    ]),
    "horn_end": ("Ada Okafor", [
        "We hear it. We can hear you!",
        "There. We are past the rocks.",
        "You will not believe this. There was a rowing boat, right under our bow.",
        "An old man, with one oar left. He says that somebody is sounding his horn, and that they are doing it all wrong.",
        "He has a blanket round him now, and he is telling our skipper how to steer.",
        "He says that what is in the horn house is yours. And that you should put the reed back where you found it.",
        "I do not think that he means it.",
    ]),
    "marble_call": ("Dispatch", [
        "All stations.",
        "Somebody pinned a note to the board in Main Town last night, under all those envelopes.",
        "It is in pencil, and the letters are very big.",
        "They tell me that it is about number forty-one.",
        "I can not leave this desk. Would somebody go and read it?",
    ]),
    "marble_end": ("Dispatch", [
        "This one is not for all stations. It is only for you.",
        "There is a boy on my line. He has a little radio, and he has been listening to me this whole time.",
        "He says that he is behind the big pipe, and that he can see you right now. Please do not look.",
        "There is one line in that book that was never finished. Forty-one. A boy, would not say his name.",
        "He has just told me. It is Theo.",
        "Ruth Calder is on her way down there to fetch him.",
        "He says that you can have his treasure. And he says that you still snore.",
    ]),
    "gate_call": ("Dispatch", [
        "All stations.",
        "There are people living on the farm north of Main Town, and one of them is asking about Relief Two.",
        "Her name is Adair.",
        "There was an Adair on that convoy.",
        "If you are the one who found it, she should hear it from you.",
    ]),
    "gate_wren": ("Wren Adair", [
        "You found Relief Two.",
        "Then you found Tom.",
        "At the checkpoint. With his leg. And they left him.",
        "No. No, I know they had to.",
        "He is my brother. He kept a picture in his helmet, from when we were small.",
        "If it is still there, look on the back. He wrote everything on the back of things.",
        "And would you bring me his tags?",
    ]),
    "gate_end": ("Wren Adair", [
        "That is Dad's bag.",
        "He was the vet out there for thirty years. I thought it went with the house.",
        "I told Tom I would never be one. Not now. Not with everything.",
        "And he went and buried it for me anyway.",
        "All right, Tom. All right.",
        "Take what we can spare. And if you are ever hurt, you come here. You hear me?",
    ]),
    "listen_call": ("Ada Okafor", [
        "This is Ada. This one is for whoever brought me the tin.",
        "I said that you do not have to tell me where he is.",
        "I have changed my mind. I want him in the ground, with his name on it.",
        "They will put me ashore for one night, and I know where I have to be. So I can not get to him. But you can.",
        "He always kept a book in the lid of his case. Read that first, please.",
        "And would you bring me his headset?",
    ]),
    "listen_here": ("Ada", [
        "It is only me. It is Ada.",
        "I have only ever seen you from a boat.",
    ]),
    "listen_ada": ("Ada", [
        "He mended this himself. Look, that is my hair band.",
        "So this is how far he still had to go. He never saw it. He only heard it.",
        "You have read his book. Four people called, and his set could not answer them. Mine can.",
        "The switches are outside. Put them through to me in the order that they called. He would be fussy about that.",
        "It is going to be loud. You keep them off me, and I will do the talking.",
    ]),
    "listen_calls": ("Ada Okafor", [
        "This is Ada Okafor, for four people who called in the first weeks, and never got an answer.",
        "My father heard you. He wrote every one of you down. He just had no way to tell you.",
        "So I am calling you back. Is anybody there?",
    ]),
    "listen_brandt": ("Brandt", [
        "Forty-two. That is me. This is Brandt.",
        "I read the weather to nobody, every morning at five, for two months.",
        "And he had it all written down?",
        "Well. It was mostly fog.",
    ]),
    "listen_ruth": ("Ruth Calder", [
        "This is Ruth Calder. I used to count headlights out loud, so that I would not hear the wind.",
        "I thought that I was talking to the wall.",
        "Somebody was listening to that? Good.",
        "Good.",
    ]),
    "listen_child": ("Ada Okafor", [
        "Twenty-seven two. You do not have to say anything.",
        "If you are there, just press the button.",
        "One. Two.",
        "I heard that. Hello to you too.",
    ]),
    "listen_june": ("June Hale", [
        "June Hale, at the farm. We left the set on? That night?",
        "Then the whole county heard me and my brother go on about that cow.",
        "She is still out there, by the way. And I was right.",
    ]),
    "listen_end": ("Ada Okafor", [
        "That is all four. There is one more number, at the very bottom of the page.",
        "Forty-six eight. Mine. Nobody has called it yet.",
        "This is Ada, on forty-six eight, for Henry Okafor.",
        "I was listening too, Dad.",
        "I think that I will stay. Somebody has to pick up.",
        "So if you are alone tonight, call. I will write you down.",
    ]),
}


def spoken(speaker, work, who, text):
    voice, speed, through = WHO[who]
    kept = work / (hashlib.sha1(f"{voice}{speed}{through}{text}".encode()).hexdigest()[:16] + ".wav")
    if not kept.exists():
        sound, rate = speaker.create(text, voice=voice, speed=speed, lang="en-gb" if voice[0] == "b" else "en-us")
        assert rate == RATE
        raw = kept.with_suffix(".raw.wav")
        soundfile.write(raw, sound, RATE)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", raw, "-af", through, "-ar", str(RATE), "-ac", "1", kept], check=True)
        raw.unlink()
    clip, _ = soundfile.read(kept, dtype="float32")
    heard = np.abs(clip) > 0.01
    clip = clip[max(0, heard.argmax() - 600):len(clip) - max(0, heard[::-1].argmax() - 1600)]
    return clip * (LOUD / np.sqrt(np.mean(clip[np.abs(clip) > 0.01] ** 2)))


def main():
    ask = argparse.ArgumentParser()
    ask.add_argument("--model", type=Path, required=True)
    ask.add_argument("--work", type=Path, required=True)
    args = ask.parse_args()
    args.work.mkdir(parents=True, exist_ok=True)
    from kokoro_onnx import Kokoro
    speaker = Kokoro(str(args.model / "k1.onnx"), str(args.model / "v1.bin"))
    parts, rows, at = [], [], 0.0
    for name, (who, said) in LINES.items():
        begun, words = at, []
        for k, text in enumerate(said):
            clip = spoken(speaker, args.work, who, text)
            words.append(f"[{at - begun:.2f}, {json.dumps(text)}]")
            pause = BREATH if k < len(said) - 1 else SPACE
            parts += [clip, np.zeros(int(pause * RATE), dtype="float32")]
            at += len(clip) / RATE + int(pause * RATE) / RATE
        rows.append(f'\t"{name}": [{begun:.3f}, {at - SPACE - begun:.3f}, {json.dumps(who)}, [\n\t\t' + ",\n\t\t".join(words) + ",\n\t]],")
    sound = np.clip(np.concatenate(parts), -0.98, 0.98)
    whole = args.work / "story.wav"
    soundfile.write(whole, sound, RATE)
    out = GAME / "audio/story/story.ogg"
    out.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", whole, "-c:a", "libvorbis", "-q:a", "3", "-map_metadata", "-1", out], check=True)
    (GAME / "scripts/missions/story_clips.gd").write_text(
        "extends RefCounted\n## Where each line of the story missions is in res://audio/story/story.ogg, and what is said when.\n"
        "## Written by radio/story.py.\n\n## Line -> [starts, seconds, who speaks, [[seconds into it, words]]].\nconst CLIPS := {\n" + "\n".join(rows) + "\n}\n")
    print(f"{at:.1f} s in {len(LINES)} lines")


if __name__ == "__main__":
    main()
