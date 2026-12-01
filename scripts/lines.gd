extends RefCounted
## Barks and notice text, in the house broken-translation voice.
## The full template library now lives in data/voice/barks.json (see scripts/voice/voice.gd);
## pick() uses it when a kind exists there and falls back to the table below otherwise.

const Voice = preload("res://scripts/voice/voice.gd")

const BARKS := {
	"wake": ["Bell is ring. Bones is not agree.", "Morning already? Who allow this.", "Up! The Way is not wait."],
	"pray": ["{focus}, please make congee have more salt.", "Ommm... (is thinking about lunch)", "Mind is empty. Stomach also."],
	"fortune": ["Today {focus} is look at me specially.", "Something good is follow me today. I feel it in elbow."],
	"dust": ["Dust, you are defeat!", "Sweep, sweep. The mind also is sweep.", "Why dust come back every day. Is it love me?"],
	"dust_done": ["Room is clean like a monk head.", "Finish! Dust is go home."],
	"slack": ["Small rest. Only small.", "Woodshed is very good for think about nothing.", "Chores will still be there. Is loyal."],
	"eat_friend": ["Your congee look better than mine.", "Eat together, digest together!", "Pass the pickle, friend."],
	"eat_alone": ["Quiet. Good. Rice is enough friend.", "Nobody talk. Perfect breakfast."],
	"elder_near": ["(sitting very straight)", "Elder is watch me eat. Throat is forget how."],
	"spill": ["Aiya! Congee is escape!", "Robe is now also breakfast."],
	"mock": ["Ha! Congee is jump from your bowl like frog!", "Look, look! New robe pattern!"],
	"help": ["Here, take my cloth.", "Is nothing. Congee is slippery today."],
	"seat_taken": ["That is MY seat. Since three winters.", "Somebody is sit in my seat. I will remember the face."],
	"jealous": ["Hm. Storm. Is only dust.", "Everybody love {target}. Very boring."],
	"excuse": ["Stomach is make noise. Excuse.", "I forget something. Small thing. Back soon."],
	"hide": ["Log, you keep secret, yes?", "Nobody look in log. Log is boring."],
	"loss": ["My {item}! Chest is feel lighter than heart.", "Where is my {item}?! It was here this morning!"],
	"suspect": ["These footprints... I know these sandals.", "Somebody walk here who is not live here."],
	"witness": ["Eh? Why {thief} open {victim} chest?", "...I did not see this. Or I did."],
	"chat": ["Did you hear? Wind is very gossip today.", "Last night I dream of a giant turnip.", "Elder's eyebrows is very serious today."],
	"chat_missed": ["Where is {friend} go?", "{friend} walk away from me. Rude."],
	"train": ["Hya! Hya!", "Horse stance. Legs is crying.", "One day I break stone with my head. Not today."],
	"board": ["Notice board say many thing.", "Hm. Duty again. Life is duty."],
	"well": ["Water is calm. I am try to copy.", "Well, you are good listener."],
	"cook": ["Congee! Congee for everybody!", "Who want extra pickle? Too bad."],
	"incense": ["Fresh incense. {focus} is happy.", "Smoke go up, wishes go up."],
	"post": ["Notice is pin. Everybody read, please.", "Paper is up. Excuses is down."],
	"nap": ["Zzz... five more breath...", "(snoring politely)"],
	"praised": ["Is only dust. But thank you, thank you.", "My broom and I are very honour."],
	"heard_rumour": ["{thief}?! At my chest? I knew it!", "So it was {thief}. Face is now very hot."],
}

const CATCHPHRASES := [
	"This is very fate!", "Hm. No.", "Aiya, aiya.", "Is fine. Everything is fine.",
	"My grandmother say this would happen.", "Heaven is watch.", "Ha! Of course.",
	"Small problem. Big lesson.", "Who is ask you?", "Tea first. Thinking later.",
]

static func pick(rng: RandomNumberGenerator, kind: String, subs: Dictionary = {}) -> String:
	if Voice.has("barks." + kind):
		return Voice.bark(rng, kind, subs)
	var options: Array = BARKS.get(kind, ["..."])
	var line: String = options[rng.randi_range(0, options.size() - 1)]
	for k in subs.keys():
		line = line.replace("{" + str(k) + "}", str(subs[k]))
	return line
